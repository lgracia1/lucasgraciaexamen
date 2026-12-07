# Validación de la herramienta E3

Las pruebas se realizaron el 7 de diciembre de 2026 con la base del examen.

## Contrato y formato

Se ejecutó el verificador del profesor con el RUT 21668816-3 y con una segunda cartera. La herramienta terminó sin error en aproximadamente 5 segundos por ejecución. Generó las 30 métricas con los nombres y el orden exigidos, columnas `metrica,valor`, punto decimal y sin valores ausentes. Cumplió los controles de unidades, ES mayor o igual a VaR, probabilidades, delta de la put, duración, convexidad y estacionariedad del GARCH.

## Contraste de cifras

Se compararon las 30 métricas con ejecuciones separadas de los programas propios de D4, D5 y D6, adaptando sus entradas a la misma base y cartera. La comparación guardada no mostró diferencias materiales; se exigió una diferencia absoluta menor o igual a `1e-8 * max(1, abs(valor_previo))`. Este contraste comprueba consistencia entre implementaciones; no constituye una validación independiente de las reglas financieras compartidas.

## Controles adicionales

El script `verificar_E3.R` comprobó:

- Selección de 20 emisores, conservación de pesos y retorno total igual a precio más dividendo.
- Cambio de cartera y retornos al recibir otro RUT, conservando el benchmark de mercado.
- Ausencia de información futura en D5 y en los coeficientes estimados dentro de muestra de D6.
- Valores p finitos en los casos extremos de cero incumplimientos o incumplimientos todos los días.
- Paridad put-call y collar con prima neta cero.
- Error explícito ante un RUT inexistente.
- Conservación de los hashes de todos los archivos de entrada.

## Reproducción

Desde la carpeta del código, con los datos en una carpeta hermana llamada `base_E3`:

```sh
Rscript herramienta_E3.R ../base_E3 21668816-3 ../salida_E3
Rscript verificar_E3.R ../base_E3 21668816-3
```

El verificador del profesor se distribuye por separado con los materiales del curso. Aprobarlo no garantiza que las cifras sean correctas ni que el desempeño futuro de los modelos coincida con el observado.
