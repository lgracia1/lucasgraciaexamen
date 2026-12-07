# Prompts principales y verificación de IA

Lucas Gracia · 21668816-3 · FIN443 · E3 Parte B

Se utilizó ChatGPT/Codex. Se entregaron el enunciado E3, la base del examen, el listado de métricas y el verificador del profesor. También se consultaron los enunciados D4-D6 y mis scripts anteriores. Los encargos siguientes resumen las instrucciones de trabajo; no son una transcripción literal de mensajes independientes.

## 1. Integrar los desafíos

**Encargo:** integrar D4, D5 y D6 en `Rscript herramienta_E3.R <carpeta_datos> <RUT> <carpeta_salida>`, seleccionando los 20 emisores del RUT recibido y generando las 30 métricas en el orden exigido, sin modificar datos ni usar rutas fijas.

**Verificación:** ejecución limpia con 21668816-3 y con una segunda cartera. Se comprobó que las carteras y retornos cambian y que el benchmark de todo el mercado se conserva. El verificador del profesor revisó el formato, las unidades y las propiedades numéricas. Los hashes de entrada se conservaron.

## 2. Conservar las reglas financieras

**Encargo:** usar versiones más altas, vigencias de ticker, retornos finales de salidas, TC anterior, splits y dividendos; separar precio/dividendo para D5; respetar los parámetros y las fechas particulares de cada bloque.

**Verificación:** se compararon las 30 métricas con ejecuciones separadas de mis scripts anteriores sobre la base E3. Las diferencias fueron inferiores a la tolerancia del examen. Se verificaron paridad put-call, costo cero del collar y casos sin incumplimientos o con todos los días incumpliendo. Cambiar los retornos posteriores al corte no alteró D5 ni los coeficientes estimados dentro de muestra de D6.

## 3. Error encontrado en la respuesta de IA

La primera selección se escribió como `carteras[normalizar(carteras$rut) == normalizar(rut), ...]`. Dentro de la expresión de `data.table`, `rut` se interpretaba como la columna, en vez del argumento de la función. Por ello comparaba la columna consigo misma y seleccionaba todas las carteras. El control de 20 emisores detuvo la ejecución antes de generar cifras.

Se corrigió calculando `rut_buscado <- normalizar(rut)` fuera del filtro y comparando la columna con `rut_buscado`. Se volvió a ejecutar con dos RUT y se verificaron tanto las filas elegidas como sus retornos. Esto muestra por qué no basta con que el código se vea razonable.

## 4. Interpretación y memo

**Encargo:** redactar un memo de una página con las cifras efectivas de mi cartera: riesgo diario y modelo recomendado, cobertura y shock de tasas, habilidad frente al mercado y mejor pronóstico de volatilidad, más una limitación.

**Verificación:** las cifras se tomaron de los CSV producidos. Se distinguió la significancia del exceso medio de retorno (`T_NW=2.6193`) de la del alfa (`T_ALFA_NW=-0.2664`). Se escogió el menor QLIKE, incluso cuando es negativo: histórica, con -8.53875. Aprobar un backtest no se presentó como garantía de pérdidas limitadas.

## 5. Documentación y video

**Encargo:** preparar instrucciones reproducibles y un guion de menos de cinco minutos que muestre el repositorio, la ejecución real y el recorrido de datos a decisiones.

**Verificación:** el comando del LEEME se probó desde la carpeta de código con rutas separadas para datos y salida. La grabación debe hacerla el estudiante, mostrando su cara y usando su voz. El enlace del repositorio y el del video deben verificarse antes de entregar.
