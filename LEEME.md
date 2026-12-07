# Herramienta de riesgo E3

Lucas Gracia · RUT 21668816-3 · FIN443, UAI · 7 de diciembre de 2026

## Qué preguntas responde

Integra los desafíos 4, 5 y 6: mide pérdidas diarias y valida modelos de VaR; valora una put y un collar, y el riesgo de tasas de los bonos; evalúa el exceso de retorno y el alfa con Newey-West; compara pronósticos de volatilidad fuera de muestra. Selecciona la cartera correspondiente al RUT recibido, sin editar el código.

## Instalación

Requiere R y el paquete `data.table`. Probado con R 4.5.2 en macOS arm64. Instalar una vez, desde una terminal:

```sh
Rscript -e 'install.packages("data.table", repos="https://cloud.r-project.org")'
```

Los demás paquetes son parte de R. No requiere Python ni acceso a internet durante el cálculo.

## Datos y ejecución

Descargar el código en una carpeta, por ejemplo `herramienta_E3`. Descomprimir la base del examen en otra carpeta, `base_E3`, al mismo nivel. No modificar los nombres de los CSV de la base. Desde la carpeta del código, ejecutar:

```sh
Rscript herramienta_E3.R ../base_E3 21668816-3 ../salida_E3
```

El contrato general es:

```sh
Rscript herramienta_E3.R <carpeta_datos> <RUT> <carpeta_salida>
```

Reemplazar el RUT permite ejecutar cualquier cartera de `carteras_E3.csv`. Las rutas pueden ser absolutas o relativas y deben ir entre comillas cuando tengan espacios. La herramienta crea la carpeta de salida. No permite escribir dentro de la carpeta de datos. Devuelve código de salida 1 si detecta un error.

Archivos requeridos en `base_E3`: `maestro_emisores.csv`, `precios_SCL.csv`, `precios_NYC.csv`, `tipo_cambio.csv`, `eventos_corporativos.csv`, `salidas_de_bolsa.csv`, `carteras_E3.csv`, `parametros_riesgo.csv`, `tasas_mercado.csv`, `bonos_fondo.csv`, `parametros_D5.csv`, `tbill_3m.csv` y `parametros_D6.csv`.

Los datos del curso no se incluyen en este repositorio.

## Archivos producidos

| Archivo | Contenido |
| --- | --- |
| `resultados_E3.csv` | Las 30 métricas exigidas, en orden, columnas `metrica,valor`, punto decimal y unidades del curso. |
| `cartera_usada.csv` | Los 20 emisores y pesos seleccionados. |
| `retornos_diarios.csv` | Retorno total, de precio y de dividendos del fondo; benchmark equiponderado. |
| `calidad_datos.csv` | Duplicados, cambios de ticker, huecos de TC, salidas y eventos. |
| `backtest.csv` | Pérdidas, VaR, ES e incumplimientos por día. |
| `comparacion_VaR.csv` | Histórico, normal, RiskMetrics, GARCH dado y FHS: observaciones, excepciones, Kupiec y cobertura condicional. |
| `tasas_limpias.csv` | Cotizaciones vigentes con tasas convertidas a continuas. |
| `flujos_bonos.csv` | Pagos futuros y tasas continuas de descuento. |
| `pronosticos_OOS.csv` | Varianzas históricas, EWMA y GARCH fuera de muestra. |
| `diagnosticos.csv` | Costo del collar, paridad, pérdida de bonos a 100 pb, muestra y controles complementarios. |

VaR, ES, retornos, tasas y cambios de valor se expresan como fracciones. `BS_PUT` y `COLLAR_K_CALL` se expresan por cuota con `S0=100`. `VALOR_BONOS` está en millones de USD; duración en años. `MEJOR_MODELO`: 1 histórica, 2 EWMA, 3 GARCH.

## Recorrido del cálculo

1. Lee ambos mercados y forma el calendario común antes de filtrar. Conserva la mayor versión de cada ticker-fecha. Asigna el emisor por la vigencia del ticker, incluso cuando cambia.
2. Elimina precios posteriores a la salida y aplica el retorno final el primer día hábil siguiente. Arrastra el último TC anterior; aplica splits y dividendos. Conserva los pesos de la cartera: un día sin retorno del emisor aporta cero.
3. Construye el benchmark con todos los emisores que tienen un retorno observado ese día, incluidas salidas. Los ceros de feriados no se agregan al denominador del benchmark.
4. Usa los parámetros propios de D4 para VaR, ES y backtesting. Cuantil lineal tipo 7; excepción estricta `L > VaR`; Christoffersen de cobertura condicional con 2 grados de libertad.
5. Para D5 usa únicamente información hasta `fecha_valoracion`. Las volatilidades son sobre retornos de precio; los dividendos entran en `q`. Ajusta NSS con la grilla del enunciado y OLS de los coeficientes. La prima usa la volatilidad GARCH promedio del horizonte. Excluye bonos vencidos y descuenta cupones desde el vencimiento hacia atrás.
6. Para D6 usa su propio inicio y corte. Convierte T-bill de porcentaje anual a fracción diaria, con última cotización válida anterior. Estima NW con Bartlett sin corrección adicional de grados de libertad. Estima GARCH por grilla únicamente dentro de muestra y compara QLIKE fuera de muestra: el menor valor gana.

## Verificación

Desde la carpeta de código:

```sh
Rscript verificar_E3.R ../base_E3 21668816-3
```

El verificador comprueba una segunda cartera, invariancia del benchmark entre RUT, ausencia de información futura en D5 y en estimación D6, paridad put-call, costo cero del collar, frecuencias extremas en los backtests, rechazo de un RUT inexistente y hashes de entradas antes/después. No sustituye la corrección de las cifras por el profesor.

Además se ejecutó `probar_mi_E3.R` del profesor con mi RUT y otro RUT en carpetas nuevas. Las 30 cifras de mi cartera se contrastaron con ejecuciones separadas de mis programas de D4, D5 y D6 sobre esta misma base. Ver `VALIDACION.md`.

## Limitaciones

- La histórica usa una ventana fija y puede reaccionar tarde a cambios de régimen; aprobar Kupiec o Christoffersen no garantiza cobertura futura ni valida el ES.
- Black-Scholes y el collar suponen negociación ideal: sin costos, liquidez ni saltos; la cobertura corresponde a la cuota sin dividendos a la fecha de valoración del archivo.
- NSS y el shock paralelo simplifican la estructura de tasas; no se valoran shocks no paralelos ni riesgo de crédito.
- El alfa se mide contra el benchmark interno del curso; no es prueba causal de habilidad. El GARCH usa una grilla acotada y puede caer en el borde.
- La escala de tasas sigue el criterio del proveedor usado en D5: valores absolutos mayores que uno se interpretan como porcentaje. Una nueva fuente con otra escala requiere metadatos explícitos.
- Se espera el esquema de datos del curso, precios positivos, 20 emisores por RUT, historia suficiente y al menos un bono vigente.

## Autoría y uso de IA

Refactoricé mis programas propios de los desafíos 4, 5 y 6 en funciones y un lector compartido. No utilicé la pauta comentada como código de partida. Usé ChatGPT/Codex para integrar el comando, redactar código y documentación, preparar pruebas y contrastar resultados. El detalle y los controles están en `prompts_E3.md`. El memo y la explicación final deben ser revisados y comprendidos por mí.
