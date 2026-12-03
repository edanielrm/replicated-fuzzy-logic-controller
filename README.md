# Réplica del controlador difuso de Pappis y Mamdani

Informe de Ramos y Tunco para el curso de Trabajo de Investigación. [Informe final](informe_Ramos_Tunco.pdf) y [respuesta a la última auditoría](respuesta_al_revisor.pdf).

La documentación vigente está en [README.md](README.md), el registro final en [verificacion_final.txt](verificacion_final.txt) y las versiones de entrega en [versiones/](versiones/). [verificacion.txt](verificacion.txt) corresponde al cotejo del 29 de noviembre, y [historial/](historial/) conserva material de trabajo.

## Archivos de la entrega

- **final/** contiene el ciclo fijo de Webster, el controlador difuso inicial, la función de pertenencia y los cinco FIS.
- **informe_latex/** contiene el controlador principal con FIS, el auxiliar previo y las corridas publicadas. Se añade el diagnóstico tabulado simulacion_semaforo_4.m con verificar_reglas.m, su dependencia.
- **resultados_semaforo_v4/** contiene las salidas complementarias de MATLAB, el cotejo de reglas, el análisis pareado y los CSV y figuras de los dos diagnósticos.
- **resultados_lecturas_Q/** contiene los resultados por corrida y las consolas de la repetición limpia del controlador principal. Los SHA-256 identifican esos archivos.
- **versiones/** preserva los dos PDF de la última entrega y el informe inicial. Incluye la comparación de cambios de esta revisión.

## Repetir la simulación principal

Usa MATLAB R2026b con Fuzzy Logic Toolbox 26.2. Desde la carpeta informe_latex en una copia del paquete, ejecuta estos comandos. Las carpetas de salida nuevas preservan la evidencia publicada.

    addpath('../final')
    setenv('RAMOS_DIAGNOSTICO','')
    setenv('RAMOS_DETALLE','')
    setenv('RAMOS_COLA','')
    setenv('RAMOS_SALIDA','repeticion_con_cola')
    run('controlador_difuso_7.m')

    setenv('RAMOS_COLA','false')
    setenv('RAMOS_SALIDA','repeticion_sin_cola')
    run('controlador_difuso_7.m')

El caso de réplica incluye la cola acumulada. La segunda ejecución repite el análisis como variante experimental con las mismas semillas. Los datos publicados están en informe_latex/resultados_difuso_v7/detalle_1440_con_cola y detalle_1440_sin_cola. Compara cada fila de corridas.csv por flujo y semilla junto con la demora, las colas finales, el número de ciclos y el indicador de colapso.

## Repetir el diagnóstico complementario

Desde informe_latex, en una copia de trabajo separada, ejecuta:

    run('simulacion_semaforo_4.m')

Este auxiliar ejecuta ambas lecturas. Escribe sus resultados en resultados_semaforo dentro de la carpeta de trabajo. Las tablas internas permiten ejecutar el diagnóstico con MATLAB base. La comprobación opcional de los 10 725 grados agrega el cotejo con evalfis cuando está disponible Fuzzy Logic Toolbox. verificar_reglas.m coteja los FIS con el Apéndice del artículo.

La [verificación final](verificacion_final.txt) registra el resultado obtenido en MATLAB por el equipo. Las 640 corridas coinciden con la entrega a la precisión de sus CSV. Una reproducción por un tercero sigue pendiente.

Artículo de referencia. Pappis y Mamdani, IEEE Transactions on Systems, Man, and Cybernetics, 7(10), pp. 707–717, 1977. [DOI del artículo](https://doi.org/10.1109/TSMC.1977.4309605).
