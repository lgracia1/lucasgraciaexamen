#!/usr/bin/env Rscript
# FIN443 E3 | Lucas Gracia. Reutiliza y refactoriza el trabajo propio de D4-D6.
# Dependencia única: data.table. Los datos se leen; solo se escribe en salida.
suppressPackageStartupMessages(library(data.table))

exigir <- function(condicion, mensaje) {
  if (!isTRUE(condicion)) stop(mensaje, call. = FALSE)
}
leer <- function(carpeta, nombre, ...) {
  ruta <- file.path(carpeta, nombre)
  exigir(file.exists(ruta), paste('Falta el archivo', nombre))
  fread(ruta, ...)
}
guardar <- function(x, salida, nombre) fwrite(x, file.path(salida, nombre), na = '')

# 1. Un lector compartido para retornos totales, de precio y dividendos.
leer_mercado <- function(datos, rut) {
  carteras <- leer(datos, 'carteras_E3.csv', colClasses = c(rut = 'character'))
  normalizar <- function(x) toupper(gsub('[.[:space:]]', '', x))
  rut_buscado <- normalizar(rut)
  cartera <- carteras[normalizar(carteras$rut) == rut_buscado, .(id, peso)]
  exigir(nrow(cartera) == 20L && !anyDuplicated(cartera$id), 'El RUT debe tener 20 emisores distintos.')
  exigir(all(is.finite(cartera$peso)) && all(cartera$peso >= 0) &&
           abs(sum(cartera$peso) - 1) < 1e-8, 'Pesos inválidos o suma distinta de uno.')
  maestro <- leer(datos, 'maestro_emisores.csv')
  maestro[, `:=`(desde = as.IDate(desde), hasta = as.IDate(hasta))]
  exigir(all(cartera$id %in% maestro$id), 'Hay emisores de la cartera ausentes del maestro.')
  setkey(maestro, ticker, desde)
  asignar <- function(x) {
    mapa <- maestro[x[, .(ticker, fecha)], on = .(ticker, desde = fecha),
                    roll = Inf, .(id, hasta)]
    exigir(nrow(mapa) == nrow(x), 'Vigencias ambiguas en el maestro.')
    ids <- mapa$id
    ids[!is.na(mapa$hasta) & x$fecha > mapa$hasta] <- NA_character_
    exigir(!anyNA(ids), 'Ticker sin vigencia válida para su fecha.')
    x[, id := ids]
    x
  }
  scl <- leer(datos, 'precios_SCL.csv', sep = ';', dec = ',')
  nyc <- leer(datos, 'precios_NYC.csv')
  setnames(nyc, c('date', 'close', 'volume'), c('fecha', 'cierre', 'volumen'))
  scl[, fecha := as.IDate(fecha, '%d/%m/%Y')]
  nyc[, fecha := as.IDate(fecha)]
  exigir(!anyNA(scl$fecha) && !anyNA(nyc$fecha), 'Fecha de precio inválida.')
  calendario <- sort(unique(c(scl$fecha, nyc$fecha)))
  filas <- c(nrow(scl), nrow(nyc))
  depurar <- function(x) {
    exigir(!anyNA(x$version), 'Precio sin versión.')
    setorder(x, ticker, fecha, -version)
    asignar(unique(x, by = c('ticker', 'fecha')))
  }
  scl <- depurar(scl); nyc <- depurar(nyc)
  duplicados <- sum(filas) - nrow(scl) - nrow(nyc)
  tc <- leer(datos, 'tipo_cambio.csv', sep = ';', dec = ',')
  tc[, fecha := as.IDate(fecha, '%d-%m-%Y')]
  exigir(!anyNA(tc$fecha) && !anyDuplicated(tc$fecha), 'Fechas inválidas o duplicadas en TC.')
  setkey(tc, fecha)
  tc_dia <- tc[data.table(fecha = calendario), on = 'fecha', roll = Inf]
  exigir(all(is.finite(tc_dia$clp_por_usd)) && all(tc_dia$clp_por_usd > 0), 'TC sin cobertura previa.')
  salidas <- leer(datos, 'salidas_de_bolsa.csv', sep = ';', dec = ',')
  salidas[, ultimo_dia := as.IDate(ultimo_dia)]
  exigir(!anyDuplicated(salidas$id) && !anyNA(salidas$ultimo_dia), 'Salidas inválidas.')
  salidas[, fecha_final := calendario[findInterval(ultimo_dia, calendario) + 1L]]
  eventos <- leer(datos, 'eventos_corporativos.csv')
  eventos[, fecha := as.IDate(fecha)]
  eventos <- asignar(eventos)
  exigir(all(eventos$tipo %in% c('SPLIT', 'DIVIDENDO')), 'Tipo de evento desconocido.')
  ev <- eventos[, .(split = prod(valor[tipo == 'SPLIT']),
                   dividendo = sum(valor[tipo == 'DIVIDENDO'])), by = .(id, fecha)]
  post <- 0L
  retornos_bolsa <- function(x, clp) {
    x[salidas, on = 'id', ultimo_dia := i.ultimo_dia]
    post <<- post + x[!is.na(ultimo_dia) & fecha > ultimo_dia, .N]
    x <- x[is.na(ultimo_dia) | fecha <= ultimo_dia]
    exigir(all(is.finite(x$cierre)) && all(x$cierre > 0), 'Precios no positivos o faltantes.')
    x[, `:=`(split = 1, dividendo = 0, tc = 1)]
    x[ev, on = .(id, fecha), `:=`(split = i.split, dividendo = i.dividendo)]
    if (clp) x[tc_dia, on = 'fecha', tc := i.clp_por_usd]
    setorder(x, id, fecha)
    x[, previo := shift(cierre / tc), by = id]
    x[!is.na(previo), .(id, fecha,
        precio = (cierre * split / tc) / previo - 1,
        dividendo = (dividendo / tc) / previo)]
  }
  retornos <- rbindlist(list(retornos_bolsa(scl, TRUE), retornos_bolsa(nyc, FALSE),
    salidas[!is.na(fecha_final), .(id, fecha = fecha_final, precio = retorno_final, dividendo = 0)]))
  exigir(!anyDuplicated(retornos[, .(id, fecha)]), 'Dos retornos para el mismo emisor y día.')
  retornos[, total := precio + dividendo]
  exigir(all(is.finite(retornos$total)), 'Retornos no finitos.')
  # El benchmark promedia solo retornos observados, incluidas salidas; no ceros de feriados.
  mercado <- retornos[, .(mercado = mean(total)), by = fecha]
  con_pesos <- retornos[cartera, on = 'id', nomatch = 0L]
  fondo <- con_pesos[, .(precio = sum(peso * precio), dividendo = sum(peso * dividendo),
                        total = sum(peso * total)), by = fecha]
  panel <- merge(data.table(fecha = calendario), mercado, by = 'fecha', all.x = TRUE)
  panel <- merge(panel, fondo, by = 'fecha', all.x = TRUE, sort = TRUE)
  for (col in c('mercado', 'precio', 'dividendo', 'total')) set(panel, which(is.na(panel[[col]])), col, 0)
  calidad <- data.table(indicador = c('FILAS_SCL','FILAS_NYC','DIAS_FONDO','PARES_DUPLICADOS',
     'EMISORES_CON_CAMBIO_TICKER','DIAS_FONDO_SIN_TC','FILAS_POST_SALIDA','SPLITS_CARTERA','DIVIDENDOS_CARTERA'),
    valor = c(filas, length(calendario), duplicados,
      maestro[, .(n = uniqueN(ticker)), by = id][n > 1, .N],
      sum(!calendario %in% tc$fecha), post,
      eventos[id %in% cartera$id & tipo == 'SPLIT', .N],
      eventos[id %in% cartera$id & tipo == 'DIVIDENDO', .N]))
  list(panel = panel, cartera = cartera, calidad = calidad)
}

# 2. Riesgo y backtesting D4. Convención: L = -r; incumplimiento estricto.
log_bin <- function(n1, n0, p) {
  (if (n1 == 0) 0 else n1 * log(p)) + (if (n0 == 0) 0 else n0 * log1p(-p))
}
pruebas_var <- function(x, alfa) {
  x <- as.integer(x[!is.na(x)])
  n <- length(x); k <- sum(x)
  exigir(n > 1L, 'Backtest insuficiente.')
  lr <- max(0, 2 * (log_bin(k, n-k, k/n) - log_bin(k, n-k, 1-alfa)))
  anterior <- x[-n]; actual <- x[-1L]
  n00 <- sum(anterior == 0 & actual == 0); n01 <- sum(anterior == 0 & actual == 1)
  n10 <- sum(anterior == 1 & actual == 0); n11 <- sum(anterior == 1 & actual == 1)
  p01 <- if (n00+n01) n01/(n00+n01) else 0
  p11 <- if (n10+n11) n11/(n10+n11) else 0
  lind <- log_bin(n01+n11, n00+n10, (n01+n11)/(n-1))
  lmarkov <- log_bin(n01, n00, p01) + log_bin(n11, n10, p11)
  lrind <- max(0, 2 * (lmarkov-lind))
  c(incumplimientos = k, n = n, kupiec = pchisq(lr, 1, lower.tail = FALSE),
    cc = pchisq(lr+lrind, 2, lower.tail = FALSE))
}
var_recursiva <- function(r, inicial, omega, a, b) {
  h <- numeric(length(r)+1L); h[1] <- inicial
  for (t in seq_along(r)) h[t+1L] <- omega + a*r[t]^2 + b*h[t]
  h
}
riesgo_d4 <- function(panel, p) {
  x <- panel[fecha >= as.IDate(p$inicio)]
  r <- x$total; perdidas <- -r; n <- length(r); v <- as.integer(p$ventana)
  alfa <- p$alfa; z <- qnorm(alfa)
  exigir(n > 2*v && alfa > 0 && alfa < 1, 'Muestra D4 insuficiente o alfa inválido.')
  vh <- as.numeric(quantile(perdidas, alfa, type = 7)); eh <- mean(perdidas[perdidas >= vh])
  vn <- -mean(r)+sd(r)*z; en <- -mean(r)+sd(r)*dnorm(z)/(1-alfa)
  s0 <- var(r[seq_len(v)]); omega <- (1-p$garch_alfa-p$garch_beta)*s0
  idx <- seq.int(v+1L,n)
  # h[v+1] = s0: el primer pronóstico no actualiza con r[v].
  hrm <- hg <- rep(NA_real_, n+1L); hrm[v+1L] <- hg[v+1L] <- s0
  for (t in seq.int(v+2L,n+1L)) {
    hrm[t] <- p$lambda*hrm[t-1L]+(1-p$lambda)*r[t-1L]^2
    hg[t] <- omega+p$garch_alfa*r[t-1L]^2+p$garch_beta*hg[t-1L]
  }
  bt <- data.table(fecha = x$fecha[idx], perdida = perdidas[idx],
     var_hist = NA_real_, es_hist = NA_real_, var_normal = NA_real_,
     var_rm = z*sqrt(hrm[idx]), var_garch = z*sqrt(hg[idx]), var_fhs = NA_real_)
  estandar <- perdidas/sqrt(hrm[seq_len(n)])
  for (i in seq_along(idx)) {
    t <- idx[i]; w <- perdidas[seq.int(t-v,t-1L)]
    q <- as.numeric(quantile(w, alfa, type = 7))
    bt[i, `:=`(var_hist = q, es_hist = mean(w[w >= q]), var_normal = mean(w)+sd(w)*z)]
    if (t >= 2*v+1L) bt[i, var_fhs := sqrt(hrm[t])*as.numeric(quantile(estandar[seq.int(t-v,t-1L)], alfa))]
  }
  modelos <- c('hist','normal','rm','garch','fhs')
  comparacion <- rbindlist(lapply(modelos, function(m) {
    incumpl <- bt$perdida > bt[[paste0('var_',m)]]
    bt[, (paste0('incumpl_',m)) := as.integer(incumpl)]
    test <- pruebas_var(incumpl, alfa)
    data.table(modelo = m, observaciones = test['n'], incumplimientos = test['incumplimientos'],
               esperados = test['n']*(1-alfa), kupiec = test['kupiec'], christ_cc = test['cc'])
  }))
  ph <- comparacion[modelo == 'hist']
  valores <- c(N_DIAS=n, RET_ACUM=prod(1+r)-1, VAR_HIST=vh, ES_HIST=eh,
     VAR_NORMAL=vn, ES_NORMAL=en, BT_INCUMPL_HIST=ph$incumplimientos,
     KUPIEC_PVALOR=ph$kupiec, CHRIST_PVALOR_CC=ph$christ_cc,
     BETA_MERCADO=cov(r,x$mercado)/var(x$mercado))
  list(valores=valores, backtest=bt, comparacion=comparacion,
       extra=c(ALFA_D4=alfa, BT_N_OBS=nrow(bt), VAR_HIST_SIGUIENTE=as.numeric(quantile(tail(perdidas,v),alfa)),
               ES_BT_Z2=mean(bt$perdida*bt$incumpl_hist/bt$es_hist)/(1-alfa)-1))
}

# 3. Curva NSS, cuota sin dividendos, opciones y bonos D5.
base_nss <- function(m,t1,t2) {
  f <- function(tau) {u <- m/tau; ifelse(u==0,1,-expm1(-u)/u)}
  cbind(1,f(t1),f(t1)-exp(-m/t1),f(t2)-exp(-m/t2))
}
restar_meses <- function(fecha,meses) {
  indice <- as.integer(format(fecha,'%Y'))*12+as.integer(format(fecha,'%m'))-1-meses
  primero <- as.Date(sprintf('%04d-%02d-01',indice%/%12,indice%%12+1))
  siguiente <- as.Date(sprintf('%04d-%02d-01',(indice+1)%/%12,(indice+1)%%12+1))
  primero+pmin(as.integer(format(fecha,'%d')),as.integer(siguiente-primero))-1
}
cobertura_d5 <- function(panel,p,datos) {
  tasas <- leer(datos,'tasas_mercado.csv',skip='instrumento')
  setorder(tasas,instrumento,-version)
  ultimas <- unique(tasas,by='instrumento')
  usadas <- copy(ultimas[tolower(trimws(estado))=='ok'])
  usadas[, tasa_fraccion := ifelse(abs(tasa)>1,tasa/100,tasa)]
  usadas[, m := plazo/ifelse(unidad=='dias',365,ifelse(unidad=='meses',12,1))]
  exigir(all(usadas$unidad %in% c('dias','meses','anos','anios')), 'Unidad de plazo desconocida.')
  exigir(all(usadas$convencion %in% c('continua','efectiva_anual','nominal_semestral')), 'Convención desconocida.')
  usadas[, z := tasa_fraccion]
  usadas[convencion=='efectiva_anual',z := log1p(tasa_fraccion)]
  usadas[convencion=='nominal_semestral',z := 2*log1p(tasa_fraccion/2)]
  setorder(usadas,m)
  mejor <- Inf; curva <- NULL
  for (t1 in seq(.25,5,.25)) for (t2 in seq(5.5,20,.5)) {
    fit <- lm.fit(base_nss(usadas$m,t1,t2),usadas$z)
    sse <- sum(fit$residuals^2)
    if (fit$rank==4L && sse < mejor) {
      mejor <- sse; curva <- list(beta=fit$coefficients,t1=t1,t2=t2)
    }
  }
  exigir(!is.null(curva),'No se pudo ajustar NSS.')
  tasa <- function(t) as.numeric(base_nss(t,curva$t1,curva$t2)%*%curva$beta)
  corte <- as.IDate(p$fecha_valoracion)
  x <- panel[fecha>=as.IDate(p$inicio) & fecha<=corte]
  rprecio <- x$precio; v <- as.integer(p$ventana); n <- nrow(x)
  exigir(n>v && n>=252L,'Historia insuficiente para opciones.')
  q <- log1p(sum(tail(x$dividendo,252)))
  shist <- sd(tail(rprecio,v))*sqrt(252)
  s0 <- var(rprecio[seq_len(v)]); omega <- (1-p$garch_alfa-p$garch_beta)*s0
  # La varianza inicial corresponde al día v+1; al usar r[v+1] pasamos a v+2.
  hg <- he <- s0
  for (t in seq.int(v+1L,n)) {
    hg <- omega+p$garch_alfa*rprecio[t]^2+p$garch_beta*hg
    he <- p$lambda*he+(1-p$lambda)*rprecio[t]^2
  }
  futuro <- numeric(p$horizonte_dias); futuro[1] <- hg
  if (length(futuro)>1L) for (j in 2:length(futuro)) futuro[j] <- omega+(p$garch_alfa+p$garch_beta)*futuro[j-1L]
  sigma <- sqrt(252*mean(futuro)); r <- tasa(p$T); S <- p$S0; K <- p$k_put*S; T <- p$T
  bs <- function(strike,vol=sigma) {
    d1 <- (log(S/strike)+(r-q+vol^2/2)*T)/(vol*sqrt(T)); d2 <- d1-vol*sqrt(T)
    c(put=strike*exp(-r*T)*pnorm(-d2)-S*exp(-q*T)*pnorm(-d1),
      call=S*exp(-q*T)*pnorm(d1)-strike*exp(-r*T)*pnorm(d2), delta=-exp(-q*T)*pnorm(-d1))
  }
  opcion <- bs(K); put <- unname(opcion['put'])
  exigir(bs(S)['call']>put,'No existe collar de costo cero con Kcall>S0.')
  superior <- 2*S
  while (bs(superior)['call']>put) superior <- superior*2
  kc <- uniroot(function(k) unname(bs(k)['call'])-put,c(S,superior),tol=1e-10)$root
  bonos <- leer(datos,'bonos_fondo.csv'); bonos[, vencimiento := as.IDate(vencimiento)]
  vigentes <- bonos[vencimiento>corte]
  exigir(nrow(vigentes)>0L,'No hay bonos vigentes.')
  flujos <- rbindlist(lapply(seq_len(nrow(vigentes)),function(i) {
    b <- vigentes[i]; paso <- 12/b$frecuencia
    exigir(paso>0 && paso==as.integer(paso),'Frecuencia de cupón inválida.')
    j <- 0:(ceiling(as.numeric(b$vencimiento-corte)/365.25*b$frecuencia)+3L)
    f <- as.IDate(restar_meses(as.Date(b$vencimiento),j*paso))
    data.table(bono=b$bono,fecha=f,flujo=b$nominal_usd_mm*(b$cupon_anual_pct/100/b$frecuencia+(j==0)))[fecha>corte]
  }))
  flujos[, t := as.numeric(fecha-corte)/365]
  flujos[, z := tasa(t)]
  valor <- function(dy) sum(flujos$flujo*exp(-(flujos$z+dy)*flujos$t))
  V <- valor(0); h <- 1e-4; vm <- valor(-h); vp <- valor(h)
  D <- (vm-vp)/(2*V*h); C <- (vp+vm-2*V)/(V*h^2)
  cambio <- valor(p$shock_pb/10000)/V-1
  valores <- c(R_T=r,Q_DIVIDENDOS=q,SIGMA_HIST=shist,BS_PUT=put,
     PUT_DELTA=unname(opcion['delta']),COLLAR_K_CALL=kc,VALOR_BONOS=V,
     DURACION_MOD=D,CONVEXIDAD=C,CAMBIO_SHOCK_REAL=cambio)
  extra <- c(SIGMA_GARCH_T=sigma,SIGMA_EWMA=sqrt(252*he),PERDIDA_MAX_CUBIERTA=(S-K+put*exp(r*T))/S,
    BS_PUT_SIGMA_HIST=unname(bs(K,shist)['put']),COLLAR_COSTO_NETO=put-unname(bs(kc)['call']),
    PARIDAD=unname(opcion['call'])-put-(S*exp(-q*T)-K*exp(-r*T)),
    NSS_RMSE_PB=sqrt(mejor/nrow(usadas))*1e4,NSS_TAU1=curva$t1,NSS_TAU2=curva$t2,
    N_BONOS_VIGENTES=nrow(vigentes),BONOS_VENCIDOS=nrow(bonos)-nrow(vigentes),
    CAMBIO_SHOCK_100PB=valor(.01)/V-1,PERDIDA_BONOS_100PB_MM=V-valor(.01),
    TASAS_ANTIGUAS=nrow(tasas)-nrow(ultimas),TASAS_STALE=nrow(ultimas)-nrow(usadas),
    TASAS_PORCENTAJE=sum(abs(usadas$tasa)>1),N_DIAS_D5=n)
  list(valores=valores,extra=extra,flujos=flujos,tasas=usadas)
}

# 4. Inferencia NW y validación temporal D6.
habilidad_d6 <- function(panel,p,datos) {
  x <- copy(panel[fecha>=as.IDate(p$inicio)])
  tb <- leer(datos,'tbill_3m.csv',colClasses='character',na.strings=NULL)
  tb[, fecha := as.IDate(trimws(DATE),'%m/%d/%Y')]
  texto <- trimws(tb$DTB3)
  tb[, tasa := suppressWarnings(as.numeric(texto))]
  exigir(!anyNA(tb$fecha) && !anyDuplicated(tb$fecha),'Fechas T-bill inválidas o duplicadas.')
  faltante <- is.na(texto) | texto %in% c('','.','NA','N/A')
  exigir(all(is.finite(tb$tasa[!faltante])),'T-bill no numérico no reconocido.')
  validas <- tb[is.finite(tasa),.(fecha,rf=tasa/100/252)]
  setkey(validas,fecha)
  x[, rf := validas[x[,.(fecha)],on='fecha',roll=Inf]$rf]
  exigir(all(is.finite(x$rf)),'T-bill sin cotización previa válida.')
  ins <- x$fecha<=as.IDate(p$fin_estimacion); oos <- which(!ins)
  r <- x$total; ri <- r[ins]; n <- length(ri); v <- as.integer(p$ventana)
  exigir(n>v && length(oos)>1L && min(oos)>v,'Muestras D6 insuficientes.')
  e <- ri-x$rf[ins]; em <- x$mercado[ins]-x$rf[ins]
  L <- floor(4*(n/100)^(2/9)); centrado <- e-mean(e)
  vlp <- sum(centrado^2)/n
  for (j in seq_len(L)) vlp <- vlp+2*(1-j/(L+1))*sum(centrado[(j+1):n]*centrado[1:(n-j)])/n
  tclasico <- mean(e)/(sd(e)/sqrt(n)); tnw <- mean(e)/sqrt(vlp/n)
  X <- cbind(1,em); fit <- lm.fit(X,e); coef <- fit$coefficients; u <- fit$residuals
  inv <- solve(crossprod(X)); Xu <- X*u; meat <- crossprod(Xu)
  for (j in seq_len(L)) {
    cruz <- crossprod(Xu[(j+1):n,,drop=FALSE],Xu[1:(n-j),,drop=FALSE])
    meat <- meat+(1-j/(L+1))*(cruz+t(cruz))
  }
  se <- sqrt(diag(inv%*%meat%*%inv))
  s0 <- var(ri); mejor <- -Inf; ae <- be <- NA_real_
  for (ai in 1:30) for (bi in 50:98) {
    a <- ai/100; b <- bi/100
    if (a+b>=.995) next
    h <- var_recursiva(ri,s0,(1-a-b)*s0,a,b)[seq_len(n)]
    ll <- -.5*sum(log(2*pi)+log(h)+ri^2/h)
    if (ll>mejor) {mejor <- ll; ae <- a; be <- b}
  }
  hg <- var_recursiva(r,s0,(1-ae-be)*s0,ae,be)
  he <- var_recursiva(r,s0,0,1-p$lambda,p$lambda)
  hh <- vapply(oos,function(t) var(r[seq.int(t-v,t-1L)]),numeric(1))
  qlike <- function(h) mean(log(h)+r[oos]^2/h)
  qs <- c(qlike(hh),qlike(he[oos]),qlike(hg[oos]))
  test <- pruebas_var(-r[oos]>qnorm(p$alfa)*sqrt(hg[oos]),p$alfa)
  valores <- c(T_CLASICO=tclasico,T_NW=tnw,ALFA_ANUAL=252*coef[1],T_ALFA_NW=coef[1]/se[1],
    GARCH_ALFA=ae,GARCH_BETA=be,QLIKE_HIST=qs[1],QLIKE_EWMA=qs[2],QLIKE_GARCH=qs[3],MEJOR_MODELO=which.min(qs))
  names(valores)[3:4] <- c('ALFA_ANUAL','T_ALFA_NW')
  list(valores=valores,extra=c(N_IS=n,N_OOS=length(oos),NW_LAGS=L,BETA_D6=unname(coef[2]),
      GARCH_LOGVER=mejor,GARCH_PERSISTENCIA=ae+be,GARCH_BORDE=as.integer(ae %in% c(.01,.30) || be %in% c(.50,.98)),
      INCUMPL_GARCH_OOS=unname(test['incumplimientos']),KUPIEC_GARCH_OOS=unname(test['kupiec']),
      TBILL_FALTANTES=sum(faltante),DIAS_SIN_TBILL=sum(!x$fecha %in% validas$fecha)),
    pronosticos=data.table(fecha=x$fecha[oos],retorno=r[oos],var_hist=hh,var_ewma=he[oos],var_garch=hg[oos]))
}

principal <- function(args) {
  exigir(length(args)==3L,'Uso: Rscript herramienta_E3.R <carpeta_datos> <RUT> <carpeta_salida>')
  datos <- normalizePath(args[1],mustWork=TRUE)
  dir.create(args[3],recursive=TRUE,showWarnings=FALSE)
  salida <- normalizePath(args[3],mustWork=TRUE)
  exigir(salida!=datos && !startsWith(salida,paste0(datos,.Platform$file.sep)), 'La salida debe estar fuera de los datos.')
  inicio <- Sys.time()
  message('Leyendo datos y seleccionando cartera...')
  m <- leer_mercado(datos,args[2])
  message('Calculando riesgo, cobertura y tasas...')
  d4 <- riesgo_d4(m$panel,leer(datos,'parametros_riesgo.csv'))
  d5 <- cobertura_d5(m$panel,leer(datos,'parametros_D5.csv'),datos)
  message('Estimando habilidad y modelos de volatilidad...')
  d6 <- habilidad_d6(m$panel,leer(datos,'parametros_D6.csv'),datos)
  valores <- c(d4$valores,d5$valores,d6$valores)
  exigir(length(valores)==30L && !anyDuplicated(names(valores)) && all(is.finite(valores)), 'Las 30 métricas deben ser únicas y finitas.')
  guardar(data.table(metrica=names(valores),valor=unname(valores)),salida,'resultados_E3.csv')
  guardar(m$cartera,salida,'cartera_usada.csv')
  guardar(m$panel,salida,'retornos_diarios.csv')
  guardar(m$calidad,salida,'calidad_datos.csv')
  guardar(d4$backtest,salida,'backtest.csv')
  guardar(d4$comparacion,salida,'comparacion_VaR.csv')
  guardar(d5$flujos,salida,'flujos_bonos.csv')
  guardar(d5$tasas,salida,'tasas_limpias.csv')
  guardar(d6$pronosticos,salida,'pronosticos_OOS.csv')
  extra <- c(d4$extra,d5$extra,d6$extra)
  guardar(data.table(metrica=names(extra),valor=unname(extra)),salida,'diagnosticos.csv')
  message(sprintf('Completado: 30 métricas en %.2f segundos. Salida: %s',as.numeric(difftime(Sys.time(),inicio,units='secs')),salida))
  invisible(valores)
}
if (sys.nframe()==0L) tryCatch(principal(commandArgs(TRUE)),error=function(e) {message('ERROR: ',conditionMessage(e)); quit(status=1L)})
