#!/usr/bin/env Rscript
# Pruebas adicionales: no reemplazan la comparación numérica del profesor.
suppressPackageStartupMessages(library(data.table))
a <- commandArgs(TRUE)
if (length(a)!=2L) stop('Uso: Rscript verificar_E3.R <carpeta_datos> <RUT>')
archivo <- sub('^--file=','',grep('^--file=',commandArgs(FALSE),value=TRUE)[1])
source(file.path(dirname(normalizePath(archivo)),'herramienta_E3.R'))
datos <- normalizePath(a[1]); rut <- a[2]
entradas <- list.files(datos,full.names=TRUE)
hash_antes <- tools::md5sum(entradas)
m <- leer_mercado(datos,rut)
stopifnot(nrow(m$cartera)==20L,abs(sum(m$cartera$peso)-1)<1e-8,
          max(abs(m$panel$total-m$panel$precio-m$panel$dividendo))<1e-12)
cat('[OK] Cartera de 20 emisores; pesos originales; retorno total = precio + dividendo.\n')
carteras <- leer(datos,'carteras_E3.csv')
otro <- setdiff(unique(carteras$rut),rut)[1]
m2 <- leer_mercado(datos,otro)
stopifnot(identical(m$panel$mercado,m2$panel$mercado),
          !isTRUE(all.equal(m$panel$total,m2$panel$total)),!identical(m$cartera,m2$cartera))
cat('[OK] Otro RUT cambia cartera y retornos; el benchmark de todo el mercado coincide.\n')
p5 <- leer(datos,'parametros_D5.csv'); p6 <- leer(datos,'parametros_D6.csv')
d5 <- cobertura_d5(m$panel,p5,datos)
d6 <- habilidad_d6(m$panel,p6,datos)
# Cambiar el futuro no debe cambiar la valoración D5 ni los coeficientes estimados IS.
modificado <- copy(m$panel)
modificado[fecha>as.IDate(p5$fecha_valoracion), `:=`(precio=precio*1.5,dividendo=dividendo*1.5,total=total*1.5)]
d5_futuro <- cobertura_d5(modificado,p5,datos)
stopifnot(isTRUE(all.equal(d5$valores,d5_futuro$valores,tolerance=1e-12)))
modificado <- copy(m$panel)
modificado[fecha>as.IDate(p6$fin_estimacion),total:=total*1.5]
d6_futuro <- habilidad_d6(modificado,p6,datos)
coeficientes <- c('T_CLASICO','T_NW','ALFA_ANUAL','T_ALFA_NW','GARCH_ALFA','GARCH_BETA')
stopifnot(isTRUE(all.equal(d6$valores[coeficientes],d6_futuro$valores[coeficientes],tolerance=1e-12)))
cat('[OK] Sin información futura en opciones ni en estimación IS.\n')
# Casos extremos: ninguno o todos los días incumplen; 0*log(0) se trata como cero.
for (inc in list(rep(FALSE,20),rep(TRUE,20),rep(c(TRUE,FALSE),10))) {
  t <- pruebas_var(inc,.975)
  stopifnot(all(is.finite(t)),all(t[c('kupiec','cc')]>=0),all(t[c('kupiec','cc')]<=1))
}
cat('[OK] Backtests con frecuencias cero y uno devuelven p-valores finitos.\n')
stopifnot(abs(d5$extra['PARIDAD'])<1e-10,abs(d5$extra['COLLAR_COSTO_NETO'])<1e-8)
cat('[OK] Paridad put-call y collar de costo cero.\n')
fallo <- tryCatch({leer_mercado(datos,'RUT-INEXISTENTE');FALSE},error=function(e) TRUE)
stopifnot(fallo)
cat('[OK] Un RUT inexistente produce un error explícito.\n')
stopifnot(identical(hash_antes,tools::md5sum(entradas)))
cat('[OK] Ningún archivo de entrada fue modificado.\n')
