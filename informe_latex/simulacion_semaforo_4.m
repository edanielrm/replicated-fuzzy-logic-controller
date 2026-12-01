%% SIMULACION_SEMAFORO  Réplica de Pappis & Mamdani (1977) en un solo archivo, sin Fuzzy Logic Toolbox
% Ciclo fijo de Webster (Tabla I) y controlador difuso (Tabla VIII) con la misma simulación.
% Cada ciclo se simula en 4 fases: verde del brazo 1 | tiempo perdido | verde del brazo 2 | tiempo perdido.
% En cada fase se aplican las ecuaciones del artículo (ver la función 'fase'):
%   rojo : Q_n = Q_G + suma(q_n)             D_R = suma(Q_n)
%   verde: S_n = z*(Q_R + suma(q_n) - s*n)   D_G = suma(S_n)
%   D = D_R + D_G                            d_m = D / suma(q_n)
% Lo único que cambia entre los dos controladores es cómo se decide la duración del verde.
% Notación del artículo en el código: q_n (llegadas), Q_G, Q_R, Q_n, S_n, D_R, D_G, D, d_m, s, C0, g_i, L;
% mu_T, mu_A, mu_Q, mu_E, mu_R, mu_C (conjuntos y reglas); alfa, beta, alfa_p, beta_p (arreglos alfa, beta, alfa', beta').
% Versión 4: un solo archivo reproduce todo el informe. Simula las dos lecturas de la entrada Q con las mismas
% llegadas (lecturas_Q), compara una con otra semilla por semilla (IC, mediana, bootstrap, Wilcoxon), verifica las
% reglas de los .fis contra el Apéndice, guarda consola, CSV, MAT, figuras y huellas SHA-256 en carpeta_salida.
% Requiere: verificar_reglas.m junto a este archivo y, en final/ (o en el path), tblmf.m e interv_07/17/27/37/47.fis.
% No sustituye a controlador_difuso_4.m ni a ciclo_fijo_webster_4.m: los reproduce (ver comparar_con_original.m). (el Fuzzy Logic Toolbox solo hace falta
% para la comparación opcional con evalfis).
clear; clc; close all;
raiz = fileparts(mfilename('fullpath'));                  % los .fis y tblmf.m originales están en final/ (esta carpeta o la superior)
for d = {fullfile(raiz, 'final'), fullfile(raiz, '..', 'final'), fullfile(pwd, 'final')}
    if exist(d{1}, 'dir'), addpath(d{1}); end
end

%% 1. DATOS DEL ARTICULO Y OPCIONES
T_sim = 7200;   % s simulados por corrida
nRep  = 20;     % corridas con distinta semilla
L     = 10;     % tiempo perdido por ciclo: 5 s en cada cambio de fase
s     = 3600;   % flujo de saturación [veh/h]

ver_conjuntos    = true;   % graficar los conjuntos difusos
ver_detalle      = true;   % figuras y consola de una corrida (caso_detalle)
caso_detalle     = 16;     % fila de la tabla que se detalla (16 = 1440/1440)
ciclos_mostrados = 10;     % ciclos cuyas intervenciones se imprimen una por una
ver_reglas       = true;   % imprimir las 25 reglas en palabras (para compararlas con el Apéndice y la Tabla I del informe)
ver_ejemplo      = false;  % reproducir los ejemplos numéricos del artículo (and, else, alfa, beta, alfa', beta', Tabla VII)

% --- Evidencia estadística y diagnóstica ---
lecturas_Q         = [true false];      % lecturas de Q que se simulan con las mismas llegadas; la primera es el caso principal
                                        %   true : Q = cola actual del brazo en rojo + llegadas de los 10 s siguientes (literal del artículo)
                                        %   false: Q = solo las llegadas de los 10 s siguientes al brazo en rojo
cola_colapso       = 100;               % una corrida está colapsada si al final alguna cola supera este número de vehículos
ciclos_trazados    = 2;                 % ciclos de caso_detalle cuyas intervenciones se imprimen con T/A/Q y fuerza de cada regla
hacer_ablacion     = true;              % repetir la simulación variando umbral, saturación de Q y lectura de Q (sobre el caso principal)
nRep_ablacion      = 5;                 % corridas por variante en la ablación
filas_ablacion     = [1 8 12 15 16];    % filas usadas en la ablación: 360/360, 720/720, 720/2160, 1080/1800, 1440/1440
comparar_fis       = true;              % comparar la inferencia hecha a mano con evalfis (se omite solo si falta el toolbox)
hacer_analisis_colapso = true;         % diagnóstico de por qué colapsan los flujos altos: carga, decisiones, reglas y colas de TODOS los pares
archivos_fis       = {'interv_07.fis', 'interv_17.fis', 'interv_27.fis', 'interv_37.fis', 'interv_47.fis'};
guardar_resultados = true;              % guardar consola (diary), CSV, MAT, figuras y huellas SHA-256
carpeta_salida     = 'resultados_semaforo';

DIF.Q_incluye_cola  = lecturas_Q(1);   % se fija dentro del bucle de la sección 4
DIF.cambia_si_igual = false;  % false: sin extensión si todos los grados < 0.5 (literal del artículo)
                              % true : sin extensión si todos los grados <= 0.5
DIF.umbral          = 0.5;    % grado mínimo para extender (0.5 = literal del artículo)
DIF.Q_sat           = 32;     % la cola Q se satura en este valor al consultar los conjuntos (máximo 32 = universo de Queue)

%            N-S   E-W   Activado   d_t Webster   Difuso
%                        (Tabla I y VIII)  (Tabla I)   (Tabla VIII)
Tabla = [    360   360     7.2        7.4          5.7
             360   720     7.4        7.9          6.1
             360  1080     7.9        8.4          6.6
             360  1440     8.4        9.0          7.3
             360  1800     9.3       10.2          8.4
             360  2160    12.3       12.9         10.0
             360  2520    15.8       18.9         13.6
             720   720     9.7       10.0          7.4
             720  1080    10.8       11.6          8.8
             720  1440    12.7       13.8         10.9
             720  1800    15.9       17.3         14.1
             720  2160    21.8       24.9         18.5
            1080  1080    13.6       14.9         12.0
            1080  1440    17.9       19.7         15.4
            1080  1800    25.8       29.2         21.6
            1440  1440    27.3       30.7         22.9 ];

if guardar_resultados
    if ~exist(carpeta_salida, 'dir'), mkdir(carpeta_salida); end
    archivo_log = fullfile(carpeta_salida, 'consola.txt');
    if exist(archivo_log, 'file'), delete(archivo_log); end
    diary(archivo_log);                                  % copia de todo lo que sale por consola
end
entorno_texto(T_sim, nRep, s, DIF, lecturas_Q);          % versión de MATLAB, toolbox, commit, parámetros y semillas

%% 2. CONJUNTOS DIFUSOS DEL CONTROLADOR (solo las tablas que usan las reglas)
% Time y Extension (Tabla II), t = 1..10 s. Filas: very short, short, medium, long, very long
DIF.TE = [  1  .5   0   0   0   0   0   0   0   0;
            0  .5   1  .5   0   0   0   0   0   0;
            0   0   0  .5   1  .5   0   0   0   0;
            0   0   0   0   0  .5   1  .5   0   0;
            0   0   0   0   0   0   0  .5   1   1 ];

% Arrivals, operador mt (Tabla V), a = 0..10 vehículos que cruzan en el horizonte
% a =        0   1   2   3   4   5   6   7   8   9  10
DIF.MtA = [  0  .5  .8  .9   1   1   1   1   1   1   1;   % mt(none)
             0   0  .5  .8  .9   1   1   1   1   1   1;   % mt(a few)
             0   0   0  .5  .8  .9   1   1   1   1   1;   % mt(few)
             0   0   0   0  .5  .8  .9   1   1   1   1;   % mt(medium)
             0   0   0   0   0  .5  .8  .9   1   1   1;   % mt(many)
             0   0   0   0   0   0  .5  .8  .9   1   1 ];   % mt(too many)

% Queue, operador lt (Tabla VI), q = 4..32 vehículos en cola.
% Para q < 4 se usa la columna de q = 4 y para q > 32 la de q = 32. La última fila es 'any' (vale 1 siempre).
DIF.LtQ = [  1  .5  .3  .1   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0;   % lt(very small)
             1   1   1   1   1  .5  .3  .1   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0;   % lt(small)
             1   1   1   1   1   1   1   1   1  .5  .3  .1   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0;   % lt(small plus)
             1   1   1   1   1   1   1   1   1   1   1   1   1  .5  .3  .1   0   0   0   0   0   0   0   0   0   0   0   0   0;   % lt(medium)
             1   1   1   1   1   1   1   1   1   1   1   1   1   1   1   1   1  .5  .3  .1   0   0   0   0   0   0   0   0   0;   % lt(long)
             1   1   1   1   1   1   1   1   1   1   1   1   1   1   1   1   1   1   1   1   1  .5  .3  .1   0   0   0   0   0;   % lt(very long)
           ones(1, 29) ];                                                                                          % any

nombres_T = {'very short', 'short', 'medium', 'long', 'very long'};
nombres_A = {'mt(none)', 'mt(a few)', 'mt(few)', 'mt(medium)', 'mt(many)', 'mt(too many)'};
nombres_Q = {'lt(very small)', 'lt(small)', 'lt(small plus)', 'lt(medium)', 'lt(long)', 'lt(very long)', 'any'};

% Reglas del Apéndice. Cada fila = una regla: [conjunto de Arrivals, conjunto de Queue].
% La regla r usa el conjunto r de Time y el conjunto r de Extension.
% Arrivals: 1 none, 2 a few, 3 few, 4 medium, 5 many, 6 too many | Queue: 1 very small, 2 small, 3 small plus, 4 medium, 5 long, 6 very long, 7 any
DIF.REGLAS(:, :, 1) = [1 7; 2 1; 3 1; 4 1; 5 1];     % intervención en el segundo 7
DIF.REGLAS(:, :, 2) = [1 7; 2 1; 3 1; 4 1; 5 2];     % segundo 17
DIF.REGLAS(:, :, 3) = [1 7; 2 1; 3 1; 4 1; 5 2];     % segundo 27
DIF.REGLAS(:, :, 4) = [1 7; 2 3; 4 3; 5 4; 6 5];     % segundo 37
DIF.REGLAS(:, :, 5) = [1 7; 2 5; 4 5; 6 6; 6 6];     % segundo 47

if ver_conjuntos
    graficar_conjuntos(DIF, nombres_T, nombres_A, nombres_Q);
end
if ver_reglas
    imprimir_reglas(DIF, nombres_T, nombres_A, nombres_Q);
end
if ver_ejemplo
    ejemplo_articulo(DIF);
end
if comparar_fis
    try
        comparar_con_fis(DIF, archivos_fis);
    catch ME
        fprintf('comparar_fis omitido (%s). Las reglas de los .fis se verifican igualmente como texto.\n', ME.message);
    end
end


%% 2b. REGLAS DE LOS .fis FRENTE AL APENDICE (lectura como texto: no necesita el toolbox)
carpeta_fis = fileparts(which(archivos_fis{1}));
if isempty(carpeta_fis), carpeta_fis = pwd; end
if guardar_resultados, dir_verif = fullfile(carpeta_salida, 'verificacion'); else, dir_verif = tempname; end
[reglas_ok, reglas_art] = verificar_reglas(carpeta_fis, dir_verif);
assert(reglas_ok, 'Las reglas de los .fis no coinciden con el Apéndice del artículo.');
for k = 1:5      % las reglas con que simula este archivo deben ser las mismas que las de los .fis
    assert(isequal(DIF.REGLAS(:, :, k), reglas_art{k}(:, 2:3)), 'DIF.REGLAS difiere de los .fis en la intervención %d.', k);
end
fprintf('DIF.REGLAS (simulación) = reglas de los .fis = Apéndice del artículo: 25 de 25.\n');


%% 3. CICLO FIJO DE WEBSTER: Tabla I
n = size(Tabla, 1);
dt_form = zeros(n, 1);    % retardo medio según la fórmula de Webster d_t
G_tabla = zeros(n, 2);    % verdes enteros [G1 G2] de cada fila

for i = 1:n
    q = Tabla(i, 1:2)';                          % flujos [veh/h] de N-S y E-W

    % Ajustes óptimos de Webster
    Y  = q / s;
    C0 = (1.5*L + 5) / (1 - sum(Y));             % ciclo óptimo
    g  = Y / sum(Y) * (C0 - L);                  % verdes efectivos óptimos
    d_brazo    = [retardo_formula(C0, g(1), q(1)/s); retardo_formula(C0, g(2), q(2)/s)];
    dt_form(i) = sum(q .* d_brazo) / sum(q);     % promedio ponderado por flujo

    % El tiempo avanza de 1 s en 1 s: los verdes se redondean a segundos enteros
    G    = [round(g(1)), 0];
    G(2) = round(C0) - L - G(1);
    G_tabla(i, :) = G;
end

% nRep corridas de 7200 s por fila (semillas rng(1) a rng(nRep): las mismas para el ciclo fijo y el difuso)
[D_FIJO, COLA_FIJO, CICLOS_FIJO] = correr_tabla(Tabla, nRep, T_sim, s, 'fijo', G_tabla, DIF);
dm_fijo = mean(D_FIJO, 2);

dif    = dm_fijo - Tabla(:, 3);                  % simulación - artículo, sin redondear
cumple = abs(dif) <= 1;
fprintf('\nCICLO FIJO (Tabla I)\n');
fprintf(' N-S   E-W | d_m art  d_m sim     dif  cumple | d_t art  d_t form     dif\n');
fprintf('------------------------------------------------------------------------\n');
for i = 1:n
    fprintf('%5d %5d | %6.1f %7.2f %7.2f %5d    | %6.1f %8.2f %7.2f\n', Tabla(i,1), Tabla(i,2), ...
        Tabla(i,3), dm_fijo(i), dif(i), cumple(i), Tabla(i,4), dt_form(i), dt_form(i) - Tabla(i,4));
end
fprintf('\nCasos con |dif| <= 1 s: %d de %d (diferencias sin redondear)\n', sum(cumple), n);

[EST_FIJO, colapso_fijo] = imprimir_estadistica('CICLO FIJO', Tabla, Tabla(:, 3), D_FIJO, COLA_FIJO, cola_colapso);
graficar_comparacion(Tabla, Tabla(:, 3), {'Artículo (d_m)'}, dm_fijo, EST_FIJO, 'Ciclo fijo con ajustes óptimos: Tabla I');

cab      = 'NS,EW,articulo,media_sim,sd,mediana,min,max,ic95_inf,ic95_sup,pred95_inf,pred95_sup,dif,p_valor,corridas_colapsadas,nRep';
cab_corr = 'fila,NS,EW,semilla,d_m,cola_final_brazo1,cola_final_brazo2,ciclos,colapso';
if guardar_resultados
    carpeta_fijo = fullfile(carpeta_salida, 'ciclo_fijo');
    if ~exist(carpeta_fijo, 'dir'), mkdir(carpeta_fijo); end
    RES_FIJO = [Tabla(:, 1:2), Tabla(:, 3), EST_FIJO.media, EST_FIJO.sd, EST_FIJO.mediana, EST_FIJO.min, EST_FIJO.max, ...
                EST_FIJO.ic, EST_FIJO.pred, EST_FIJO.media - Tabla(:, 3), EST_FIJO.p, sum(colapso_fijo, 2), nRep * ones(n, 1)];
    escribir_csv(fullfile(carpeta_fijo, 'resumen_ciclo_fijo.csv'), cab, RES_FIJO);
    escribir_csv(fullfile(carpeta_fijo, 'corridas_ciclo_fijo.csv'), cab_corr, tabla_corridas(Tabla, D_FIJO, COLA_FIJO, CICLOS_FIJO, colapso_fijo));
    escribir_csv(fullfile(carpeta_salida, 'referencia_articulo.csv'), 'NS,EW,d_m_TablaI_actuado,d_t_TablaI,difuso_TablaVIII', Tabla);
end
if ver_detalle
    q = Tabla(caso_detalle, 1:2)';
    rng(1);                                      % semilla 1: las mismas llegadas para los dos controladores
    llegadas = rand(2, T_sim + 300) < q / s;
    [d_m, ciclos, reg] = simular(llegadas, 'fijo', G_tabla(caso_detalle, :), DIF, T_sim, s/3600);
    titulo = sprintf('ciclo fijo %d/%d veh/h (G = %d y %d s)', q(1), q(2), G_tabla(caso_detalle, 1), G_tabla(caso_detalle, 2));
    mostrar_detalle(reg, ciclos, d_m, titulo, []);
    if guardar_resultados
        escribir_csv(fullfile(carpeta_fijo, 'fases_detalle.csv'), 'segundo_fin,cola1,cola2,fase,duracion', reg);
        escribir_csv(fullfile(carpeta_fijo, 'ciclos_detalle.csv'), 'D1,D2,N1,N2,d_ciclo', ciclos);
    end
end

%% 4. CONTROLADOR DIFUSO: Tabla VIII, una vez por lectura de Q (mismas llegadas: rng(1) a rng(nRep))
RES = cell(1, numel(lecturas_Q));
for iq = 1:numel(lecturas_Q)
    DIF.Q_incluye_cola = lecturas_Q(iq);
    nombre = nombre_lectura(DIF.Q_incluye_cola);                 % 'con_cola' o 'sin_cola'
    fprintf('\n################ CONTROLADOR DIFUSO, Q_incluye_cola = %d (%s) ################\n', DIF.Q_incluye_cola, nombre);

    [D_DIF, COLA_DIF, CICLOS_DIF] = correr_tabla(Tabla, nRep, T_sim, s, 'difuso', [], DIF);
    dm_dif = mean(D_DIF, 2);

    dif        = dm_dif - Tabla(:, 5);                           % simulación - artículo (difuso), sin redondear
    cumple     = abs(dif) <= 1;
    mejora_art = 100 * (Tabla(:,3) - Tabla(:,5)) ./ Tabla(:,3);
    mejora_sim = 100 * (Tabla(:,3) - dm_dif)     ./ Tabla(:,3);
    fprintf('\nCONTROLADOR DIFUSO (Tabla VIII), Q_incluye_cola = %d\n', DIF.Q_incluye_cola);
    fprintf(' N-S   E-W | Activado  Difuso art  Difuso sim     dif  <=1s | mejora art  mejora sim\n');
    fprintf('--------------------------------------------------------------------------------\n');
    for i = 1:n
        fprintf('%5d %5d | %8.1f %11.1f %11.2f %7.2f %4d | %9.0f%% %10.0f%%\n', Tabla(i,1), Tabla(i,2), ...
            Tabla(i,3), Tabla(i,5), dm_dif(i), dif(i), cumple(i), mejora_art(i), mejora_sim(i));
    end
    fprintf('\nDifuso simulado dentro de 1 s del artículo: %d de %d (diferencias sin redondear)\n', sum(cumple), n);
    fprintf('Difuso simulado mejor que el activado:      %d de %d\n', sum(dm_dif < Tabla(:,3)), n);

    [EST_DIF, colapso] = imprimir_estadistica(sprintf('CONTROLADOR DIFUSO (Q_incluye_cola = %d)', DIF.Q_incluye_cola), ...
        Tabla, Tabla(:, 5), D_DIF, COLA_DIF, cola_colapso);
    graficar_comparacion(Tabla, Tabla(:, 3:2:5), {'Activado (artículo)', 'Difuso (artículo)'}, dm_dif, EST_DIF, ...
        sprintf('Controlador difuso vs activado: Tabla VIII (Q_incluye_cola = %d)', DIF.Q_incluye_cola));
    graficar_dispersion(Tabla, D_DIF, colapso);

    % ----- Ablación (una variable a la vez) sobre el caso principal -----
    ABL_media = [];  ABL_colapsos = [];  et_abl = {};
    if hacer_ablacion && iq == 1
        [et_abl, ABL_media, ABL_colapsos] = ablacion(Tabla, filas_ablacion, nRep_ablacion, T_sim, s, DIF, cola_colapso);
    end

    % ----- Detalle de una corrida (semilla 1) -----
    interv = [];
    if ver_detalle
        q = Tabla(caso_detalle, 1:2)';
        rng(1);
        llegadas = rand(2, T_sim + 300) < q / s;
        [d_m, ciclos, reg, interv] = simular(llegadas, 'difuso', [], DIF, T_sim, s/3600);
        titulo = sprintf('controlador difuso %d/%d veh/h, Q_incluye_cola = %d', q(1), q(2), DIF.Q_incluye_cola);
        mostrar_detalle(reg, ciclos, d_m, titulo, [7 57]);
        mostrar_difuso(reg, interv, ciclos_mostrados);
        mostrar_trazas(interv, DIF, ciclos_trazados);
    end

    % ----- Diagnóstico de saturación del caso_detalle con todas las semillas (respalda la discusión de flujos altos) -----
    [DIAG, DIAG_resumen] = diagnostico_saturacion(Tabla(caso_detalle, 1:2)', nRep, T_sim, s, DIF);
    mostrar_diagnostico(Tabla(caso_detalle, 1:2), DIAG_resumen, DIF.Q_incluye_cola);

    % ----- Análisis del colapso de todos los pares de flujos (solo lee la simulación; no cambia nada) -----
    AC = [];
    if hacer_analisis_colapso
        AC = analizar_colapso(Tabla, nRep, T_sim, s, DIF, colapso);
    end

    % ----- Guardar esta lectura -----
    if guardar_resultados
        carpeta = fullfile(carpeta_salida, nombre);
        if ~exist(carpeta, 'dir'), mkdir(carpeta); end
        RES_DIF = [Tabla(:, 1:2), Tabla(:, 5), EST_DIF.media, EST_DIF.sd, EST_DIF.mediana, EST_DIF.min, EST_DIF.max, ...
                   EST_DIF.ic, EST_DIF.pred, EST_DIF.media - Tabla(:, 5), EST_DIF.p, sum(colapso, 2), nRep * ones(n, 1)];
        escribir_csv(fullfile(carpeta, 'resumen_difuso.csv'), cab, RES_DIF);
        escribir_csv(fullfile(carpeta, 'corridas_difuso.csv'), cab_corr, tabla_corridas(Tabla, D_DIF, COLA_DIF, CICLOS_DIF, colapso));
        if ver_detalle
            nombres = [{'ciclo','t','brazo_verde','k','s_verde','cola_verde','cola_rojo','E'}, nombres_serie('alfa'), ...
                       nombres_serie('alfaR'), nombres_serie('beta'), nombres_serie('betaR'), nombres_serie('grado'), nombres_disparo()];
            escribir_csv(fullfile(carpeta, 'intervenciones_detalle.csv'), strjoin(nombres, ','), interv);
            escribir_csv(fullfile(carpeta, 'fases_detalle.csv'), 'segundo_fin,cola1,cola2,fase,duracion', reg);
            escribir_csv(fullfile(carpeta, 'ciclos_detalle.csv'), 'D1,D2,N1,N2,d_ciclo', ciclos);
        end
        if ~isempty(AC), escribir_colapso(carpeta, AC, Tabla); end
        escribir_csv(fullfile(carpeta, 'diagnostico_saturacion.csv'), ...
            'semilla,d_m,ciclos,ciclo_medio_s,llegadas_por_ciclo,verde_efectivo_s,frac_cola_roja_ge8_k1,frac_betaR1_ge8_k1,frac_E_le_2_k1,cola_final1,cola_final2', DIAG);
        if ~isempty(ABL_media)
            etiquetas_fila = strjoin(compose('fila%d', filas_ablacion), ',');
            escribir_csv(fullfile(carpeta, 'ablacion_media.csv'), etiquetas_fila, ABL_media);
            escribir_csv(fullfile(carpeta, 'ablacion_colapsos.csv'), etiquetas_fila, ABL_colapsos);
            fid = fopen(fullfile(carpeta, 'ablacion_variantes.txt'), 'w');  fprintf(fid, '%s\n', et_abl{:});  fclose(fid);
        end
    end
    RES{iq} = struct('Q_incluye_cola', DIF.Q_incluye_cola, 'nombre', nombre, 'D', D_DIF, 'COLA', COLA_DIF, ...
                     'CICLOS', CICLOS_DIF, 'EST', EST_DIF, 'colapso', colapso);
end

%% 5. COMPARACION ENTRE LECTURAS DE Q (mismas semillas) Y CAPACIDAD POR VERDE
if numel(lecturas_Q) >= 2
    PAR = comparacion_pareada(RES{1}.D, RES{2}.D);                 % diferencia = primera lectura - segunda
    mostrar_pareado(Tabla, PAR, RES);
    graficar_lecturas(Tabla, RES);
    if guardar_resultados
        cab_par = 'NS,EW,dif_media,sd,ic95_inf,ic95_sup,p_t,dif_mediana,boot_inf,boot_sup,p_wilcoxon,semillas_primera_mayor';
        M_par = [Tabla(:, 1:2), PAR.media, PAR.sd, PAR.ic, PAR.p_t, PAR.mediana, PAR.ic_boot, PAR.p_wilcoxon, PAR.n_pos];
        escribir_csv(fullfile(carpeta_salida, 'pareado_true_false.csv'), cab_par, M_par);
    end
end
[cap_g, cap_v] = mostrar_capacidad(s);
if guardar_resultados
    escribir_csv(fullfile(carpeta_salida, 'capacidad_verdes.csv'), 'verde_s,capacidad_veh_h', [cap_g(:), cap_v(:)]);
end

%% 6. GUARDAR MAT, FIGURAS Y HUELLAS
if guardar_resultados
    save(fullfile(carpeta_salida, 'resultados_semaforo.mat'), 'Tabla', 'D_FIJO', 'COLA_FIJO', 'CICLOS_FIJO', 'EST_FIJO', ...
        'RES', 'lecturas_Q', 'DIF', 'nRep', 'T_sim', 's', 'G_tabla');
    figuras = findall(0, 'type', 'figure');
    for k = 1:numel(figuras)
        saveas(figuras(k), fullfile(carpeta_salida, sprintf('figura_%02d.png', numel(figuras) - k + 1)));
    end
    fprintf('\nResultados guardados en la carpeta "%s" (consola.txt, CSV, MAT, figuras y checksums_sha256.txt).\n', carpeta_salida);
    diary off;
    escribir_huellas(carpeta_salida);
end

%% ======================= FUNCIONES =======================

function d = retardo_formula(C, g, q)
% Fórmula de Webster del artículo (q en veh/s, saturación 1 veh/s)
lam = g / C;                                     % lambda: proporción de verde efectivo
X   = q / lam;                                   % grado de saturación
d   = C*(1-lam)^2 / (2*(1-lam*X)) + X^2 / (2*q*(1-X)) - 0.65*(C/q^2)^(1/3) * X^(2+5*lam);
end

function [d_m, ciclos, reg, interv] = simular(llegadas, modo, G, DIF, T_sim, s)
% Simula ciclos completos de 4 fases hasta T_sim. modo = 'fijo' (verdes G) o 'difuso' (verdes del controlador).
Q = [0; 0];                                      % colas [brazo 1; brazo 2]
t = 0;                                           % segundo actual
ciclos = [];                                     % una fila por ciclo: [D1 D2 N1 N2 d_ciclo]
reg = [];                                        % una fila por fase, solo para las figuras
interv = [];                                     % una fila por intervención del controlador, solo para la consola

while true
    inicio = t;
    n_antes = size(interv, 1);                   % intervenciones guardadas antes de este ciclo
    D_R = [0; 0];                                % retardo del ciclo en rojo  de cada brazo
    D_G = [0; 0];                                % retardo del ciclo en verde de cada brazo

    % ===== FASE 1: VERDE del brazo 1. Brazo 2 en rojo =====
    [Q, dR, dG, n, r_int] = fase_verde(Q, llegadas, t, 1, modo, G, DIF, s);
    D_R = D_R + dR;  D_G = D_G + dG;  t = t + n;
    reg(end+1, :) = [t, Q', 1, n];               %#ok<AGROW>
    interv = [interv; repmat(size(ciclos, 1) + 1, size(r_int, 1), 1), r_int];   %#ok<AGROW>

    % ===== FASE 2: TIEMPO PERDIDO (5 s). Ambos brazos en rojo =====
    [Q, dR, dG] = fase(Q, llegadas, t, 5, 0, s);
    D_R = D_R + dR;  D_G = D_G + dG;  t = t + 5;
    reg(end+1, :) = [t, Q', 2, 5];               %#ok<AGROW>

    % ===== FASE 3: VERDE del brazo 2. Brazo 1 en rojo =====
    [Q, dR, dG, n, r_int] = fase_verde(Q, llegadas, t, 2, modo, G, DIF, s);
    D_R = D_R + dR;  D_G = D_G + dG;  t = t + n;
    reg(end+1, :) = [t, Q', 3, n];               %#ok<AGROW>
    interv = [interv; repmat(size(ciclos, 1) + 1, size(r_int, 1), 1), r_int];   %#ok<AGROW>

    % ===== FASE 4: TIEMPO PERDIDO (5 s). Ambos brazos en rojo =====
    [Q, dR, dG] = fase(Q, llegadas, t, 5, 0, s);
    D_R = D_R + dR;  D_G = D_G + dG;  t = t + 5;
    reg(end+1, :) = [t, Q', 4, 5];               %#ok<AGROW>

    if t > T_sim                                 % el ciclo que no cabe en T_sim no se cuenta
        reg(end-3:end, :) = [];
        interv = interv(1:n_antes, :);
        break
    end

    % ----- Retardo del ciclo -----
    D1 = D_R(1) + D_G(1);                        % D del brazo 1 = D_R + D_G
    D2 = D_R(2) + D_G(2);                        % D del brazo 2 = D_R + D_G
    D  = D1 + D2;                                % retardo total del ciclo (ambos brazos)
    N1 = sum(llegadas(1, inicio+1:t));           % vehículos del brazo 1 en el ciclo: suma(q_n)
    N2 = sum(llegadas(2, inicio+1:t));           % vehículos del brazo 2 en el ciclo
    N  = N1 + N2;
    d_ciclo = D / N;                             % retardo promedio por vehículo del ciclo
                                                 % (= (N1*d1 + N2*d2)/(N1 + N2): el brazo con más vehículos pesa más)
    ciclos(end+1, :) = [D1, D2, N1, N2, d_ciclo];  %#ok<AGROW>
end

% ----- Retardo de toda la simulación (todos los ciclos completos) -----
N1_total = sum(ciclos(:, 3));   N2_total = sum(ciclos(:, 4));     % vehículos de cada brazo
d1 = sum(ciclos(:, 1)) / N1_total;               % retardo promedio por vehículo del brazo 1
d2 = sum(ciclos(:, 2)) / N2_total;               % retardo promedio por vehículo del brazo 2
d_m = (N1_total*d1 + N2_total*d2) / (N1_total + N2_total);        % promedio ponderado por vehículos (= D total / N total)
end

function [Q, D_R, D_G, n, r_int] = fase_verde(Q, llegadas, t, b, modo, G, DIF, s)
% Verde del brazo b. Devuelve las colas, los retardos de la fase, su duración n y r_int (intervenciones, para la consola).
r_int = [];
if strcmp(modo, 'fijo')
    n = G(b);                                    % ciclo fijo: el verde dura G(b) s
    [Q, D_R, D_G] = fase(Q, llegadas, t, n, b, s);
else
    % Controlador difuso: 7 s sin decidir y hasta 5 intervenciones (segundos 7, 17, 27, 37, 47 -> verde máximo 57 s)
    [Q, D_R, D_G] = fase(Q, llegadas, t, 7, b, s);
    n = 7;
    for k = 1:5
        [E, alfa, beta, beta_p, mu_C, mu_R] = decidir_extension(k, Q(b), Q(3-b), ...
            llegadas(b, t+n+1 : t+n+10), llegadas(3-b, t+n+1 : t+n+10), DIF);
        r_int(end+1, :) = [t+n, b, k, n, Q(b), Q(3-b), E, alfa, llegadas(3-b, t+n+1 : t+n+10), beta, beta_p, mu_C, reshape(mu_R', 1, [])];   %#ok<AGROW>
        [Q, dR, dG] = fase(Q, llegadas, t+n, E, b, s);   % se extiende el verde E segundos (E = 0: no se extiende)
        D_R = D_R + dR;  D_G = D_G + dG;  n = n + E;
        if E < 10, break, end                    % E < 10: el verde termina al acabar la extensión
    end
end
end

function [E, alfa, beta, beta_p, mu_C, mu_R] = decidir_extension(k, cola_verde, cola_rojo, av, ar, DIF)
% Intervención k (1..5). av, ar: llegadas de los próximos 10 s al brazo en verde y al brazo en rojo (las informan los detectores).
% Arreglos del artículo: alfa y beta (brazo en verde); alfa_p y beta_p (brazo en rojo), es decir alfa' y beta'.

% Brazo en verde: alfa(i) = 1 si en el segundo i cruza un vehículo (de la cola o recién llegado)
alfa = zeros(1, 10);
q = cola_verde;
for i = 1:10
    q = q + av(i);
    if q >= 1
        alfa(i) = 1;
        q = q - 1;
    end
end
beta = cumsum(alfa);                             % b_i = suma(a_j, j = 1..i): vehículos que cruzan en los primeros i segundos

% Brazo en rojo: alfa_p(i) = vehículos que se añaden a la cola en el segundo i
alfa_p = ar;
Q = 0;                                           % cola actual del brazo en rojo (solo cuenta si Q_incluye_cola = true)
if DIF.Q_incluye_cola
    Q = cola_rojo;
end
beta_p = Q + cumsum(alfa_p);                     % b'_i = Q + suma(a'_j, j = 1..i): cola del rojo tras i segundos

% Grado mu_C de cada extensión t = 1..10 (mu_R: una fila por regla)
[mu_C, mu_R] = inferencia_difusa(DIF, k, beta, beta_p);

% Decisión: la extensión con mayor grado; si el mayor grado es < umbral (0.5 en el artículo), no se extiende
mx = max(mu_C);
if mx < DIF.umbral || (DIF.cambia_si_igual && mx == DIF.umbral)
    E = 0;
else
    E = find(mu_C == mx, 1, 'last');             % en empate, la extensión más larga
end
end

function [mu_C, mu_R] = inferencia_difusa(DIF, k, beta, beta_p)
% Inferencia del artículo para la intervención k. Las entradas no son difusas: a = beta(t) y q = beta_p(t).
%   mu_R(t,a,q,e) = min{ mu_T(t), mu_A(a), mu_Q(q), mu_E(e) }    cada regla: 'and' = mínimo
%   mu_C(t,a,q,e) = max{ mu_R1, mu_R2, ..., mu_R5 }              'else' entre reglas = máximo
% Se evalúa en e = t: es el grado con que la intervención propone la extensión t = 1..10.
reglas = DIF.REGLAS(:, :, k);                    % [conjunto de Arrivals, conjunto de Queue] de cada regla
col_q  = min(max(beta_p, 4), DIF.Q_sat) - 3;     % columna de la tabla lt: q < 4 usa q = 4, q > Q_sat usa Q_sat
mu_R = zeros(5, 10);                             % fila r = regla r, columna t = extensión t
for r = 1:5
    mu_T = DIF.TE(r, :);                         % Time = conjunto r, evaluado en t = 1..10
    mu_A = DIF.MtA(reglas(r, 1), beta + 1);      % Arrivals = mt(...), evaluado en beta(t)
    mu_Q = DIF.LtQ(reglas(r, 2), col_q);         % Queue = lt(...), evaluado en beta_p(t)
    mu_E = DIF.TE(r, :);                         % Extension = mismo conjunto que Time, evaluado en e = t
    mu_R(r, :) = min(min(mu_T, mu_A), min(mu_Q, mu_E));
end
mu_C = max(mu_R, [], 1);
end

function ejemplo_articulo(DIF)
% Reproduce los ejemplos numéricos que da el artículo para explicar 'and', 'else' y los arreglos alfa, beta, alfa' y beta'.
fprintf('\n=== EJEMPLOS DEL ARTICULO REPRODUCIDOS CON EL CODIGO ===\n');

% --- Ejemplo 1: arreglos alfa, alfa_p, beta y beta_p (segunda intervención, brazo N-S en verde, cola inicial Q = 5 en E-W) ---
Q       = 5;
alfa    = [0 1 0 1 1 1 1 0 0 1];                 % N-S (verde): vehículos que cruzan el punto crítico en cada segundo
alfa_p  = [0 1 0 0 1 0 0 1 0 0];                 % E-W (rojo): vehículos que se añaden a la cola en cada segundo
beta    = cumsum(alfa);                          % b_i  = suma(a_j)
beta_p  = Q + cumsum(alfa_p);                    % b'_i = Q + suma(a'_j)
fprintf('alfa   = %s\n', sprintf('%d ', alfa));
fprintf('beta   = %s (artículo: 0 1 1 2 3 4 5 5 5 6)\n', sprintf('%d ', beta));
fprintf('alfa_p = %s\n', sprintf('%d ', alfa_p));
fprintf('beta_p = %s (artículo: 5 6 6 6 7 7 7 8 8 8)\n', sprintf('%d ', beta_p));
ok1 = isequal(beta, [0 1 1 2 3 4 5 5 5 6]) && isequal(beta_p, [5 6 6 6 7 7 7 8 8 8]);
fprintf('Coincide con el artículo: %s\n', si_no(ok1));

% --- Ejemplo 2: una entrada de la matriz del algoritmo (t = 8, a = 4, q = 5, e = 8, segunda intervención) ---
t = 8;  a = 4;  q = 5;  e = 8;  k = 2;
fprintf('\nEntrada (t = %d, a = %d, q = %d, e = %d) de la intervención en el segundo 17:\n', t, a, q, e);
fprintf('  regla |  mu_T  mu_A  mu_Q  mu_E | mu_R = min{mu_T, mu_A, mu_Q, mu_E}\n');
mu_R = zeros(1, 5);
for r = 1:5
    mu_T = DIF.TE(r, t);
    mu_A = DIF.MtA(DIF.REGLAS(r, 1, k), a + 1);
    mu_Q = DIF.LtQ(DIF.REGLAS(r, 2, k), q - 3);
    mu_E = DIF.TE(r, e);
    mu_R(r) = min([mu_T, mu_A, mu_Q, mu_E]);
    fprintf('    R%d  | %5.1f %5.1f %5.1f %5.1f | %.1f\n', r, mu_T, mu_A, mu_Q, mu_E, mu_R(r));
end
fprintf('mu_C = max{mu_R1, ..., mu_R5} = %.1f (artículo: 0.5)\n', max(mu_R));
ok2 = isequal(mu_R, [0 0 0 0.5 0]) && max(mu_R) == 0.5;
fprintf('Coincide con el artículo: %s\n', si_no(ok2));

% --- Ejemplo 3: tabla de decisión (Tabla VII) de la segunda intervención con los arreglos del ejemplo 1 ---
[mu_C, mu_R] = inferencia_difusa(DIF, 2, beta, beta_p);
esperado_R = [0 .5 0 0 0 0 0 0 0 0; 0 0 0 .3 0 0 0 0 0 0; 0 0 0 0 .1 .1 0 0 0 0; 0 0 0 0 0 .1 .1 0 0 0; 0 0 0 0 0 0 0 .5 .5 .8];
esperado_C = [0 .5 0 .3 .1 .1 .1 .5 .5 .8];
fprintf('\nTabla de decisión (Tabla VII), extensión E = 1..10:\n');
for r = 1:5, fprintf('  regla %d : %s\n', r, sprintf('%4.1f', mu_R(r, :))); end
fprintf('  mu_C    : %s   (artículo: %s)\n', sprintf('%4.1f', mu_C), sprintf('%4.1f', esperado_C));
ok3 = max(abs(mu_R(:) - esperado_R(:))) < 1e-9 && max(abs(mu_C - esperado_C)) < 1e-9;
fprintf('Coincide con el artículo: %s\n', si_no(ok3));
E = find(mu_C == max(mu_C), 1, 'last');            % en empate, la extensión más larga
fprintf('Extensión elegida: E = %d s (mayor grado %.1f)\n', E, max(mu_C));
end

function txt = si_no(ok)
if ok, txt = 'sí'; else, txt = 'NO'; end
end

function [Q, D_R, D_G] = fase(Q, llegadas, t, n, verde, s)
% Avanza n segundos desde el segundo t. verde = brazo con derecho de paso (0 = ambos en rojo).
% Q = colas [brazo 1; brazo 2] al empezar la fase. Devuelve las colas al terminar y los retardos de la fase.
D_R = [0; 0];  D_G = [0; 0];
if n == 0, return, end
q_n = llegadas(:, t+1 : t+n);                    % q_n: llegadas (0 o 1) en cada segundo de la fase

for b = 1:2
    if b ~= verde
        % --- BRAZO EN ROJO: nadie sale, la cola solo crece ---
        Q_n    = Q(b) + cumsum(q_n(b, :));       % Q_n = Q_G + suma(q_n)   (Q_G = cola con la que empieza)
        D_R(b) = sum(Q_n);                       % D_R = suma de la cola de cada segundo
        Q(b)   = Q_n(end);                       % cola al terminar la fase (Q_R)
    else
        % --- BRAZO EN VERDE: salen s veh/s ---
        S_n    = max(Q(b) + cumsum(q_n(b, :)) - s*(1:n), 0);   % S_n = z*(Q_R + suma(q_n) - s*n)
        D_G(b) = sum(S_n);                       % D_G = suma de la cola de cada segundo
        Q(b)   = S_n(end);                       % cola que no se despejó (Q_G)
    end
end
end

function graficar_conjuntos(DIF, nombres_T, nombres_A, nombres_Q)
% Una figura por variable lingüística.
figure;                                          % Time y Extension (mismos conjuntos)
plot(1:10, DIF.TE', '-o', 'MarkerSize', 4);
xlabel('Time / Extension [s]');  ylabel('Grado de pertenencia');  ylim([0 1.1]);  grid on;
legend(nombres_T, 'Location', 'eastoutside');
title('Time y Extension (Tabla II)');

figure;                                          % Arrivals
plot(0:10, DIF.MtA', '-o', 'MarkerSize', 4);
xlabel('Arrivals: vehículos que cruzan en el horizonte');  ylabel('Grado de pertenencia');  ylim([0 1.1]);  grid on;
legend(nombres_A, 'Location', 'eastoutside');
title('Arrivals: operador mt (Tabla V)');

figure;                                          % Queue (para q < 4 se usa el valor de q = 4)
x = 0:32;
Y = DIF.LtQ(:, min(max(x, 4), 32) - 3);
plot(x, Y(1:6, :)', '-o', 'MarkerSize', 3);  hold on;
plot(x, Y(7, :), 'k--', 'LineWidth', 1.2);
xlabel('Queue: vehículos en cola');  ylabel('Grado de pertenencia');  ylim([0 1.1]);  grid on;
legend(nombres_Q, 'Location', 'eastoutside');
title('Queue: operador lt (Tabla VI)');
end

function mostrar_detalle(reg, ciclos, d_m, titulo, lineas)
% Explica una corrida con texto y figuras.
% reg: una fila por fase = [segundo en que termina, cola brazo 1, cola brazo 2, número de fase, duración de la fase]
% fases: 1 = verde brazo 1 | 2 = tiempo perdido | 3 = verde brazo 2 | 4 = tiempo perdido (cierra el ciclo)
fin_ciclo = reg(reg(:, 4) == 4, :);              % una fila por ciclo, con las colas al terminar el ciclo
verde1    = reg(reg(:, 4) == 1, 5);              % duración del verde del brazo 1 en cada ciclo
verde2    = reg(reg(:, 4) == 3, 5);              % duración del verde del brazo 2 en cada ciclo
dur_ciclo = diff([0; fin_ciclo(:, 1)]);          % duración de cada ciclo

% ----- Resumen en texto -----
fprintf('\n=== %s ===\n', titulo);
fprintf('Ciclos completos: %d | duración del ciclo: media %.1f s (mín %d, máx %d)\n', ...
    numel(dur_ciclo), mean(dur_ciclo), min(dur_ciclo), max(dur_ciclo));
fprintf('Verde brazo 1: media %.1f s (mín %d, máx %d) | Verde brazo 2: media %.1f s (mín %d, máx %d)\n', ...
    mean(verde1), min(verde1), max(verde1), mean(verde2), min(verde2), max(verde2));
fprintf('Cola al final de cada ciclo: brazo 1 media %.1f, máx %d | brazo 2 media %.1f, máx %d\n', ...
    mean(fin_ciclo(:, 2)), max(fin_ciclo(:, 2)), mean(fin_ciclo(:, 3)), max(fin_ciclo(:, 3)));
fprintf('Cola al final de la simulación: brazo 1 = %d, brazo 2 = %d\n', fin_ciclo(end, 2), fin_ciclo(end, 3));
fprintf('d_m de esta corrida = %.1f s/veh\n', d_m);

% ----- Figura 1: cola de cada brazo al final de cada ciclo -----
figure;
plot(fin_ciclo(:, 1), fin_ciclo(:, 2), '-o', 'MarkerSize', 3);  hold on;
plot(fin_ciclo(:, 1), fin_ciclo(:, 3), '-s', 'MarkerSize', 3);
xlabel('Tiempo [s]');  ylabel('Vehículos en cola');
legend('Brazo 1 (N-S)', 'Brazo 2 (E-W)', 'Location', 'northwest');
title(['Cola al final de cada ciclo: ' titulo]);  grid on;

% ----- Figura 2: cuándo cambia de fase (primeros 300 s) -----
figure;  hold on;
for k = 1:size(reg, 1)
    ini = reg(k, 1) - reg(k, 5);                 % segundo en que empieza la fase
    if ini >= 300, break, end
    switch reg(k, 4)
        case 1,  rectangle('Position', [ini, 1.6, reg(k, 5), 0.8], 'FaceColor', [0.30 0.75 0.35]);   % verde brazo 1
        case 3,  rectangle('Position', [ini, 0.6, reg(k, 5), 0.8], 'FaceColor', [0.30 0.55 0.90]);   % verde brazo 2
        otherwise, rectangle('Position', [ini, 0.6, reg(k, 5), 1.8], 'FaceColor', [0.75 0.75 0.75]); % tiempo perdido
    end
end
h = [patch(NaN, NaN, [0.30 0.75 0.35]), patch(NaN, NaN, [0.30 0.55 0.90]), patch(NaN, NaN, [0.75 0.75 0.75])];
legend(h, {'Verde brazo 1', 'Verde brazo 2', 'Tiempo perdido (ambos en rojo)'}, 'Location', 'northoutside', 'Orientation', 'horizontal');
xlim([0 300]);  ylim([0.4 2.6]);  yticks([1 2]);  yticklabels({'Brazo 2', 'Brazo 1'});
xlabel('Tiempo [s]');  title(['Fases del semáforo: ' titulo]);

% ----- Figura 3: duración del verde de cada brazo en cada ciclo -----
figure;
plot(verde1, '-o', 'MarkerSize', 3);  hold on;
plot(verde2, '-s', 'MarkerSize', 3);
for y = lineas, yline(y, '--'); end              % líneas de referencia (7 s y 57 s en el difuso)
xlabel('Ciclo');  ylabel('Duración del verde efectivo [s]');
legend('Brazo 1 (N-S)', 'Brazo 2 (E-W)', 'Location', 'northoutside', 'Orientation', 'horizontal');
title(['Duración del verde por ciclo: ' titulo]);  grid on;

% ----- Figura 4: retardo promedio por vehículo en cada ciclo -----
figure;
plot(ciclos(:, 5), '-o', 'MarkerSize', 3);  hold on;
yline(d_m, '--r', sprintf('d_m = %.1f s/veh', d_m));
xlabel('Ciclo');  ylabel('Retardo promedio por vehículo [s]');
title(['Retardo promedio por vehículo en cada ciclo: ' titulo]);  grid on;
end

function histograma_verdes(v)
% Una barra por cada segundo de verde posible (7 a 57 s) y, sobre cada barra no vacía, el número de ciclos.
seg    = 7:57;
v      = v(v >= 7 & v <= 57);
cuenta = accumarray(v(:) - 6, 1, [numel(seg), 1]);
bar(seg, cuenta, 1);
xlim([6 58]);
for k = find(cuenta' > 0)
    text(seg(k), cuenta(k), sprintf('%d', cuenta(k)), 'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom');
end
xlabel('Verde [s]');  ylabel('Ciclos');
end

function mostrar_difuso(reg, interv, ciclos_mostrados)
% Detalle del controlador difuso: histograma de verdes, intervenciones una por una y resumen.
% interv: una fila por intervención = [ciclo, segundo, brazo en verde, k, segundos de verde, cola verde, cola rojo, E,
%          alfa(10), alfa'(10), beta(10), beta'(10), grados(10)]
verde1 = reg(reg(:, 4) == 1, 5);
verde2 = reg(reg(:, 4) == 3, 5);
todos  = [verde1; verde2];
fprintf('Verdes que llegaron al máximo de 57 s: %d de %d | verdes de solo 7 s (sin extensión): %d de %d\n', ...
    sum(todos == 57), numel(todos), sum(todos == 7), numel(todos));

figure;
subplot(1, 2, 1);  histograma_verdes(verde1);  title('Brazo 1 (N-S)');
subplot(1, 2, 2);  histograma_verdes(verde2);  title('Brazo 2 (E-W)');

% ----- Intervenciones una por una (primeros ciclos) -----
fprintf('\n=== INTERVENCIONES DEL CONTROLADOR (primeros %d ciclos) ===\n', ciclos_mostrados);
for r = find(interv(:, 1) <= ciclos_mostrados)'
    c = interv(r, :);
    E = c(8);
    alfa = c(9:18);   alfa_p = c(19:28);   beta = c(29:38);   beta_p = c(39:48);   mu_C = c(49:58);
    fprintf('\nCiclo %d | brazo %d en verde | intervención %d en t = %d s (%d s de verde)\n', c(1), c(3), c(4), c(2), c(5));
    fprintf('  Cola del brazo en verde = %d | cola del brazo en rojo = %d\n', c(6), c(7));
    fprintf('  alfa  (cruzan, verde)    = %s\n', sprintf('%d ', alfa));
    fprintf('  beta  (acumulado, verde) = %s\n', sprintf('%d ', beta));
    fprintf('  alfa'' (llegan, rojo)     = %s\n', sprintf('%d ', alfa_p));
    fprintf('  beta'' (cola Q, rojo)     = %s\n', sprintf('%d ', beta_p));
    fprintf('  grado de E = 1..10       = %s\n', sprintf('%.1f ', mu_C));
    mx = max(mu_C);
    if E == 0
        fprintf('  -> SIN extensión (mayor grado %.1f): la fase cambia de inmediato\n', mx);
    elseif E < 10
        fprintf('  -> Extensión de %d s (mayor grado %.1f): el verde termina al acabar la extensión\n', E, mx);
    elseif c(4) < 5
        fprintf('  -> Extensión de 10 s (mayor grado %.1f): el verde continúa, habrá otra intervención\n', mx);
    else
        fprintf('  -> Extensión de 10 s (mayor grado %.1f): se alcanzó el verde máximo de 57 s\n', mx);
    end
end

% ----- Resumen de toda la corrida -----
mejor = max(interv(:, 49:58), [], 2);            % mayor grado de cada intervención
fprintf('\n=== RESUMEN DE LAS INTERVENCIONES (toda la corrida) ===\n');
fprintf('Intervenciones: %d | extensión media E = %.1f s | mayor grado medio = %.2f\n', size(interv, 1), mean(interv(:, 8)), mean(mejor));
fprintf('Intervenciones con mayor grado exactamente 0.5: %d (ahí importa si se decide con < 0.5 o <= 0.5)\n', sum(mejor == 0.5));
fprintf('Cola promedio al intervenir: brazo en verde %.1f | brazo en rojo %.1f\n', mean(interv(:, 6)), mean(interv(:, 7)));
fprintf('\n k | s de verde | intervenciones | sin ext. (E=0) | E entre 1 y 9 | E = 10\n');
for k = 1:5
    f = interv(interv(:, 4) == k, :);
    fprintf('%2d | %10d | %14d | %14d | %13d | %6d\n', k, 7 + 10*(k-1), size(f, 1), ...
        sum(f(:, 8) == 0), sum(f(:, 8) >= 1 & f(:, 8) <= 9), sum(f(:, 8) == 10));
end

% Por qué terminó cada verde: se mira la última intervención de cada verde (un verde por ciclo y brazo)
fprintf('\n');
for b = 1:2
    fb = interv(interv(:, 3) == b, :);
    ult = fb([diff(fb(:, 1)) ~= 0; true], :);
    fprintf('Brazo %d: %d verdes | terminan sin extensión: %d | con extensión corta (1 a 9 s): %d | al máximo de 57 s: %d\n', ...
        b, size(ult, 1), sum(ult(:, 8) == 0), sum(ult(:, 8) >= 1 & ult(:, 8) <= 9), sum(ult(:, 8) == 10));
end
end

function [d_rep, cola_fin, n_ciclos] = correr_fila(q, nRep, T_sim, s, modo, G, DIF)
% Simula nRep corridas de una fila de la tabla (semillas rng(1) a rng(nRep)).
% Devuelve el d_m de cada corrida, la cola de cada brazo al final del último ciclo y el número de ciclos.
d_rep    = zeros(nRep, 1);
cola_fin = zeros(nRep, 2);
n_ciclos = zeros(nRep, 1);
for r = 1:nRep
    rng(r);                                      % semilla r: las mismas llegadas para el ciclo fijo y el difuso
    llegadas = rand(2, T_sim + 300) < q / s;     % q_n: 1 si llega un vehículo en ese segundo
    [d_rep(r), ciclos, reg] = simular(llegadas, modo, G, DIF, T_sim, s/3600);
    cola_fin(r, :) = reg(end, 2:3);              % colas al terminar el último ciclo completo
    n_ciclos(r) = size(ciclos, 1);
end
end

function [D_REP, COLA_FIN, N_CICLOS] = correr_tabla(Tabla, nRep, T_sim, s, modo, G_tabla, DIF)
% Simula las 16 filas. D_REP(i, r) = d_m de la corrida r de la fila i; COLA_FIN(i, r, brazo); N_CICLOS(i, r).
n = size(Tabla, 1);
D_REP    = zeros(n, nRep);
COLA_FIN = zeros(n, nRep, 2);
N_CICLOS = zeros(n, nRep);
for i = 1:n
    q = Tabla(i, 1:2)';                          % flujos [veh/h] de N-S y E-W
    if strcmp(modo, 'fijo'), G = G_tabla(i, :); else, G = []; end
    [d_rep, cola_fin, n_ciclos] = correr_fila(q, nRep, T_sim, s, modo, G, DIF);
    D_REP(i, :)       = d_rep';
    COLA_FIN(i, :, :) = reshape(cola_fin, 1, nRep, 2);
    N_CICLOS(i, :)    = n_ciclos';
end
end

function e = estadistica_fila(d_rep, valor_art)
% Estadística de las corridas de una fila: media, sd, mediana, mín, máx, IC95% de la media, intervalo de
% predicción 95% de una corrida y p-valor bilateral de la prueba t de una muestra (H0: media = valor del artículo).
n  = numel(d_rep);
m  = mean(d_rep);
sd = std(d_rep);                                 % desviación estándar muestral (n-1)
tc = t_critico(n - 1);                           % valor crítico t de Student al 95% bilateral
e.media = m;  e.sd = sd;  e.mediana = median(d_rep);  e.min = min(d_rep);  e.max = max(d_rep);
e.ic   = m + [-1 1] * tc * sd / sqrt(n);
e.pred = m + [-1 1] * tc * sd * sqrt(1 + 1/n);
t_est  = (m - valor_art) / (sd / sqrt(n));
df     = n - 1;
e.p    = betainc(df / (df + t_est^2), df / 2, 0.5);   % p-valor bilateral de la t de Student (sin Statistics Toolbox)
end

function tc = t_critico(df)
% Valor crítico t de Student para 95% bilateral, sin Statistics Toolbox (inversa de la beta incompleta).
x  = betaincinv(0.05, df / 2, 0.5);
tc = sqrt(df * (1 - x) / x);
end

function [EST, colapso] = imprimir_estadistica(titulo, Tabla, valor_art, D_REP, COLA_FIN, cola_colapso)
% Dispersión de las corridas, IC95%, intervalo de predicción, prueba t contra el artículo y corridas colapsadas.
% Una corrida está colapsada si alguna cola final supera cola_colapso vehículos.
n = size(D_REP, 1);  nRep = size(D_REP, 2);
EST = struct('media', zeros(n,1), 'sd', zeros(n,1), 'mediana', zeros(n,1), 'min', zeros(n,1), 'max', zeros(n,1), ...
             'ic', zeros(n,2), 'pred', zeros(n,2), 'p', zeros(n,1));
for i = 1:n
    e = estadistica_fila(D_REP(i, :)', valor_art(i));
    EST.media(i) = e.media;  EST.sd(i) = e.sd;  EST.mediana(i) = e.mediana;  EST.min(i) = e.min;  EST.max(i) = e.max;
    EST.ic(i, :) = e.ic;  EST.pred(i, :) = e.pred;  EST.p(i) = e.p;
end
colapso = max(COLA_FIN, [], 3) > cola_colapso;   % n x nRep: corridas colapsadas

fprintf('\n%s: DISPERSION POR CORRIDA, INTERVALOS Y PRUEBA t (%d corridas por fila)\n', titulo, nRep);
fprintf(' N-S   E-W |   media     sd  mediana     mín     máx |  IC95%% de la media  | IC95%% predicción 1 corrida | p (t)  | art. en pred. | colapsos\n');
fprintf('-------------------------------------------------------------------------------------------------------------------------------\n');
for i = 1:n
    if valor_art(i) >= EST.pred(i, 1) && valor_art(i) <= EST.pred(i, 2), dentro = 'sí'; else, dentro = 'no'; end
    fprintf('%5d %5d | %7.2f %6.2f %8.2f %7.2f %7.2f | [%7.2f, %7.2f] | [%8.2f, %8.2f] | %6.3f |      %2s       | %2d/%d\n', ...
        Tabla(i,1), Tabla(i,2), EST.media(i), EST.sd(i), EST.mediana(i), EST.min(i), EST.max(i), ...
        EST.ic(i,1), EST.ic(i,2), EST.pred(i,1), EST.pred(i,2), EST.p(i), dentro, sum(colapso(i, :)), nRep);
end
en_ic   = valor_art >= EST.ic(:, 1)   & valor_art <= EST.ic(:, 2);
en_pred = valor_art >= EST.pred(:, 1) & valor_art <= EST.pred(:, 2);
fprintf('\nValor del artículo dentro del IC95%% de la media:            %d de %d\n', sum(en_ic), n);
fprintf('Valor del artículo dentro del intervalo de predicción 95%%:  %d de %d\n', sum(en_pred), n);
fprintf('Corridas colapsadas (cola final > %d veh): %d de %d | filas con alguna corrida colapsada: %d de %d\n', ...
    cola_colapso, sum(colapso(:)), numel(colapso), sum(any(colapso, 2)), n);
fprintf('Nota: en las filas con colapso la distribución es muy asimétrica; ahí conviene leer la mediana y el conteo de colapsos.\n');
end

function graficar_comparacion(Tabla, referencias, nombres, dm, EST, titulo)
% Barras del artículo y de la simulación, con el IC95% de la media de la simulación.
n = size(Tabla, 1);  m = size(referencias, 2);
figure;
bar([referencias, dm]);  hold on;
desplazamiento = (m / 2) * 0.8 / (m + 1);        % posición de la última barra dentro de cada grupo
errorbar((1:n)' + desplazamiento, dm, EST.media - EST.ic(:, 1), EST.ic(:, 2) - EST.media, 'k.');
xticks(1:n);  xticklabels(compose('%d/%d', Tabla(:,1), Tabla(:,2)));  xtickangle(45);
xlabel('Flujo N-S / E-W [veh/h]');  ylabel('Retardo medio [s/veh]');
legend([nombres, {'Simulación propia', 'IC95% de la media'}], 'Location', 'northwest');
title(titulo);  grid on;
end

function graficar_dispersion(Tabla, D_REP, colapso)
% Cada corrida por separado (escala logarítmica); en rojo, las corridas colapsadas.
n = size(Tabla, 1);
figure;  hold on;
h1 = plot(NaN, NaN, '.', 'Color', [0.2 0.4 0.8], 'MarkerSize', 10);
h2 = plot(NaN, NaN, 'r.', 'MarkerSize', 14);
h3 = plot(NaN, NaN, 'kd', 'MarkerFaceColor', 'y');
h4 = plot(NaN, NaN, 'k^', 'MarkerFaceColor', 'g');
for i = 1:n
    ok = ~colapso(i, :);
    plot(i * ones(1, sum(ok)), D_REP(i, ok), '.', 'Color', [0.2 0.4 0.8], 'MarkerSize', 10);
    plot(i * ones(1, sum(~ok)), D_REP(i, ~ok), 'r.', 'MarkerSize', 14);
end
plot(1:n, Tabla(:, 5), 'kd', 'MarkerFaceColor', 'y');
plot(1:n, Tabla(:, 3), 'k^', 'MarkerFaceColor', 'g');
set(gca, 'YScale', 'log');
xticks(1:n);  xticklabels(compose('%d/%d', Tabla(:,1), Tabla(:,2)));  xtickangle(45);
xlabel('Flujo N-S / E-W [veh/h]');  ylabel('d_m de cada corrida [s/veh] (escala log)');
legend([h1 h2 h3 h4], {'Corrida', 'Corrida colapsada', 'Difuso (artículo)', 'Activado (artículo)'}, 'Location', 'northwest');
title('Dispersión por corrida del controlador difuso');  grid on;
end

function [etiquetas, ABL_media, ABL_colapsos] = ablacion(Tabla, filas, nRep, T_sim, s, DIF, cola_colapso)
% Ablación de una variable a la vez sobre la configuración actual (DIF): umbral, saturación de Q y lectura de Q.
variantes = {};
V = DIF;                                              variantes(end+1, :) = {'config. actual', V};
for u = [0.3 0.4 0.6 0.7]
    V = DIF;  V.umbral = u;  V.cambia_si_igual = false;   variantes(end+1, :) = {sprintf('umbral < %.1f', u), V};
end
V = DIF;  V.umbral = 0.5;  V.cambia_si_igual = true;      variantes(end+1, :) = {'umbral <= 0.5', V};
for qs = [16 24]
    V = DIF;  V.Q_sat = qs;                               variantes(end+1, :) = {sprintf('Q saturada en %d', qs), V};
end
V = DIF;  V.Q_incluye_cola = ~DIF.Q_incluye_cola;         variantes(end+1, :) = {sprintf('Q_incluye_cola = %d', V.Q_incluye_cola), V};

nv = size(variantes, 1);
etiquetas    = variantes(:, 1);
ABL_media    = zeros(nv, numel(filas));
ABL_colapsos = zeros(nv, numel(filas));
for v = 1:nv
    for f = 1:numel(filas)
        q = Tabla(filas(f), 1:2)';
        [d_rep, cola_fin] = correr_fila(q, nRep, T_sim, s, 'difuso', [], variantes{v, 2});
        ABL_media(v, f)    = mean(d_rep);
        ABL_colapsos(v, f) = sum(max(cola_fin, [], 2) > cola_colapso);
    end
end

fprintf('\n=== ABLACION: d_m medio [s/veh] y, entre paréntesis, corridas colapsadas de %d ===\n', nRep);
fprintf('%-22s', 'Variante');
for f = 1:numel(filas), fprintf(' | %11s', sprintf('%d/%d', Tabla(filas(f), 1), Tabla(filas(f), 2))); end
fprintf('\n%-22s', 'Activado (artículo)');
for f = 1:numel(filas), fprintf(' | %11.1f', Tabla(filas(f), 3)); end
fprintf('\n%-22s', 'Difuso (artículo)');
for f = 1:numel(filas), fprintf(' | %11.1f', Tabla(filas(f), 5)); end
fprintf('\n');
for v = 1:nv
    fprintf('%-22s', etiquetas{v});
    for f = 1:numel(filas), fprintf(' | %7.1f (%d)', ABL_media(v, f), ABL_colapsos(v, f)); end
    fprintf('\n');
end
end

function mostrar_trazas(interv, DIF, ciclos_trazados)
% Para cada intervención de los primeros ciclos: entradas Time/Arrivals/Queue de cada extensión t, mu_R de las 5 reglas,
% grado mu_C de la salida y regla dominante (todo sale de lo que se guardó en interv).
fprintf('\n=== TRAZAS DE ENTRADAS Y REGLAS (primeros %d ciclos) ===\n', ciclos_trazados);
for r = find(interv(:, 1) <= ciclos_trazados)'
    c = interv(r, :);
    beta = c(29:38);   beta_p = c(39:48);   mu_C = c(49:58);
    mu_R = reshape(c(59:108), 10, 5)';                                  % 5 reglas x 10 extensiones
    fprintf('\nCiclo %d | brazo %d en verde | intervención %d (t = %d s)\n', c(1), c(3), c(4), c(2));
    fprintf('  T(t) |  A  Q | mu_R de R1..R5                    | mu_C(E=t) | regla dominante\n');
    for t = 1:10
        if max(mu_R(:, t)) == 0, dom = '-'; else, [~, i_dom] = max(mu_R(:, t)); dom = sprintf('R%d', i_dom); end
        fprintf('  %4d | %2d %2d | %s| %9.2f | %s\n', t, beta(t), min(beta_p(t), DIF.Q_sat), sprintf('%.2f ', mu_R(:, t)), mu_C(t), dom);
    end
end
end

function imprimir_reglas(DIF, nombres_T, nombres_A, nombres_Q)
% Las 25 reglas del Apéndice en palabras, para compararlas con la Tabla I del informe.
seg = [7 17 27 37 47];
fprintf('\n=== REGLAS USADAS (comparar con el Apéndice del artículo) ===\n');
for k = 1:5
    for r = 1:5
        fprintf('Intervención %2d s | regla %d: T = %-10s A = %-13s Q = %-15s -> E = %s\n', seg(k), r, nombres_T{r}, ...
            nombres_A{DIF.REGLAS(r, 1, k)}, nombres_Q{DIF.REGLAS(r, 2, k)}, nombres_T{r});
    end
end
end

function comparar_con_fis(DIF, archivos)
% Comprobación opcional (necesita Fuzzy Logic Toolbox y los .fis): la inferencia hecha a mano debe dar los mismos
% grados que evalfis en todas las combinaciones (intervención, t, arrivals, queue).
opt = evalfisOptions('NumSamplePoints', 10);
dif_max = 0;  n_comb = 0;
for k = 1:5
    fis = readfis(archivos{k});
    for a = 0:10
        for q = 0:32
            mu_C = inferencia_difusa(DIF, k, a * ones(1, 10), q * ones(1, 10));
            for t = max(a, 1):10                                  % beta(t) nunca supera t
                [~, ~, ~, agg] = evalfis(fis, [t a q], opt);
                dif_max = max(dif_max, abs(agg(t) - mu_C(t)));
                n_comb = n_comb + 1;
            end
        end
    end
end
fprintf('\nComparación con los .fis: %d combinaciones, diferencia máxima entre evalfis y la inferencia a mano = %.2g\n', n_comb, dif_max);
end

function M = tabla_corridas(Tabla, D_REP, COLA_FIN, N_CICLOS, colapso)
% Una fila por corrida: [fila, N-S, E-W, semilla, d_m, cola final brazo 1, cola final brazo 2, ciclos, colapso].
n = size(D_REP, 1);  nRep = size(D_REP, 2);
[R_idx, I_idx] = meshgrid(1:nRep, 1:n);
M = [I_idx(:), Tabla(I_idx(:), 1), Tabla(I_idx(:), 2), R_idx(:), D_REP(:), ...
     reshape(COLA_FIN(:, :, 1), [], 1), reshape(COLA_FIN(:, :, 2), [], 1), N_CICLOS(:), colapso(:)];
end

function entorno_texto(T_sim, nRep, s, DIF, lecturas_Q)
% Registro del entorno de ejecución (queda en la consola y, con diary, en consola.txt).
try
    v  = ver('fuzzy');
    tb = sprintf('Fuzzy Logic Toolbox %s', v(1).Version);
catch
    tb = 'sin Fuzzy Logic Toolbox';
end
if DIF.cambia_si_igual, comp = '<='; else, comp = '<'; end
fprintf('=== ENTORNO DE EJECUCION ===\n');
fprintf('Fecha: %s\n', datestr(now, 'yyyy-mm-dd HH:MM:SS'));
fprintf('MATLAB: %s | %s | sistema: %s\n', version, tb, computer);
[st, h] = system('git rev-parse HEAD');
if st == 0, fprintf('Commit: %s', h); else, fprintf('Commit: (la carpeta no es un repositorio git)\n'); end
fprintf('T_sim = %d s | nRep = %d (semillas rng(1) a rng(%d), generador por defecto) | saturación = %d veh/h\n', T_sim, nRep, nRep, s);
fprintf('Lecturas de Q simuladas (Q_incluye_cola): %s | sin extensión si el mayor grado %s %.2f | Q saturada en %d\n', ...
    mat2str(lecturas_Q), comp, DIF.umbral, DIF.Q_sat);
fprintf('\n');
end

function nombres = nombres_serie(base)
% Nombres de columna base1..base10 para los CSV.
nombres = cell(1, 10);
for i = 1:10, nombres{i} = sprintf('%s%d', base, i); end
end

function nombres = nombres_disparo()
% Nombres de columna disparoR<regla>_t<extensión> para los CSV (5 reglas x 10 extensiones, regla por regla).
nombres = cell(1, 50);
k = 0;
for r = 1:5
    for t = 1:10
        k = k + 1;
        nombres{k} = sprintf('disparoR%d_t%d', r, t);
    end
end
end

function escribir_csv(archivo, cabecera, M)
% Escribe un CSV con una línea de cabecera y la matriz M.
fid = fopen(archivo, 'w');
fprintf(fid, '%s\n', cabecera);
fclose(fid);
dlmwrite(archivo, M, '-append', 'precision', '%.6g');
end

function [filas, resumen] = diagnostico_saturacion(q, nRep, T_sim, s, DIF)
% Métricas de saturación del caso q = [N-S; E-W] con las semillas rng(1) a rng(nRep) (las mismas del resto del script).
% Columnas: semilla, d_m, ciclos, ciclo medio, llegadas por ciclo (ambos brazos), verde efectivo por ciclo
% (ciclo medio - 10 s perdidos), fracción de primeras intervenciones (k = 1, 7 s) con cola roja >= 8,
% con beta'(1) >= 8 (todas las lt(very small) valen 0) y con extensión concedida <= 2 s, y colas finales.
filas = zeros(nRep, 11);
for r = 1:nRep
    rng(r);
    llegadas = rand(2, T_sim + 300) < q / s;
    [d_m, ciclos, reg, interv] = simular(llegadas, 'difuso', [], DIF, T_sim, s/3600);
    k1  = interv(:, 4) == 1;                              % primeras intervenciones de cada verde
    dur = sum(reshape(reg(:, 5), 4, []), 1);              % duración de cada ciclo completo [s]
    filas(r, :) = [r, d_m, size(ciclos, 1), mean(dur), mean(ciclos(:, 3) + ciclos(:, 4)), mean(dur) - 10, ...
                   mean(interv(k1, 7) >= 8), mean(interv(k1, 39) >= 8), mean(interv(k1, 8) <= 2), reg(end, 2:3)];
end
resumen = mean(filas, 1);                                  % promedio sobre las nRep corridas
end

function mostrar_diagnostico(q, r, q_incluye_cola)
fprintf('\n=== DIAGNOSTICO DE SATURACION %d/%d veh/h, Q_incluye_cola = %d (promedio de las corridas) ===\n', q(1), q(2), q_incluye_cola);
fprintf('d_m = %.2f s/veh | ciclo medio = %.2f s | llegadas por ciclo = %.2f veh | verde efectivo por ciclo = %.2f s\n', r(2), r(4), r(5), r(6));
fprintf('Primeras intervenciones: cola roja >= 8: %.1f %% | beta''(1) >= 8: %.1f %% | extensión <= 2 s: %.1f %%\n', 100*r(7), 100*r(8), 100*r(9));
fprintf('Capacidad por ciclo (1 veh por segundo de verde) = %.2f veh frente a %.2f llegadas.\n', r(6), r(5));
end

function AC = analizar_colapso(Tabla, nRep, T_sim, s, DIF, colapso)
% Diagnóstico del colapso para los 16 pares de flujos con las mismas semillas rng(1) a rng(nRep).
% Para cada par: ¿llegan más vehículos por ciclo de los que caben en los verdes que concede el controlador?,
% ¿cuánto dura cada verde?, ¿qué regla decide cada extensión?, ¿cómo crece la cola ciclo a ciclo?
% Los pares con alguna corrida colapsada (colapso, n x nRep) reciben figuras individuales.
n = size(Tabla, 1);
cab = {'d_m','ciclos','ciclo_medio_s','verde1_s','verde2_s','llegadas1_ciclo','llegadas2_ciclo','carga1','carga2','carga_total', ...
       'frac_verde_7s','frac_k1_cola_roja_ge8','frac_E_le_2','frac_sin_extension','E_medio','ciclo_inicio_cola8','cola_final1','cola_final2', ...
       'frac_tope_activo','frac_solo_R1_puede','frac_cambia_tope16','frac_cambia_tope24','deficit_veh_ciclo','crec_cola_veh_ciclo','max_cola_final'};
umbrales = [25 50 100 200 400];  UMB = zeros(n, numel(umbrales));
M = zeros(n, numel(cab));  MC = nan(n, numel(cab));  MS = cell(n, 1);  INT = cell(n, 1);  TRAZA = cell(n, 1);  QTOT = cell(n, 1);
for i = 1:n
    [m, INT{i}, TRAZA{i}, QTOT{i}] = simular_par(Tabla(i, 1:2)', nRep, T_sim, s, DIF);
    UMB(i, :) = arrayfun(@(u) sum(m(:, 25) > u), umbrales);          % corridas colapsadas según el umbral de cola final
    MS{i} = m;
    for j = 1:numel(cab)                                             % promedio solo de las corridas colapsadas del par
        v = m(colapso(i, :)' & ~isnan(m(:, j)), j);
        if ~isempty(v), MC(i, j) = mean(v); end
    end
    for j = 1:numel(cab)
        v = m(:, j);  v = v(~isnan(v));
        if isempty(v), M(i, j) = NaN; else, M(i, j) = mean(v); end
    end
end
AC.cab = cab;  AC.M = M;  AC.MC = MC;  AC.MS = MS;  AC.nc = sum(colapso, 2);  AC.colapso = colapso;  AC.umbrales = umbrales;  AC.UMB = UMB;  AC.colapsos = sum(colapso, 2);  AC.INT = INT;  AC.TRAZA = TRAZA;  AC.QTOT = QTOT;
AC.filas_colapso = find(AC.colapsos > 0)';
[AC.tabla_bins, AC.reglas] = resumir_decisiones(INT, AC.filas_colapso, n);
mostrar_colapso(Tabla, AC, nRep, DIF);
graficar_colapso(Tabla, AC, nRep);
end

function [m, I, traza, qtot] = simular_par(q, nRep, T_sim, s, DIF)
% m: una fila por semilla con las 25 métricas de analizar_colapso. I: una fila por intervención de todas las semillas:
% [semilla, ciclo, brazo, k, cola_roja, beta'(1), E, regla decisiva (0 = sin extensión)]. traza: ciclos de la semilla 1.
m = zeros(nRep, 25);  I = [];  traza = [];  qtot = cell(nRep, 1);
cap = s / 3600;                                          % vehículos que descargan por segundo de verde
for r = 1:nRep
    rng(r);
    llegadas = rand(2, T_sim + 300) < q / s;
    [d_m, ciclos, reg, interv] = simular(llegadas, 'difuso', [], DIF, T_sim, s/3600);
    nc  = size(ciclos, 1);
    v1  = reg(reg(:, 4) == 1, 5);   v2 = reg(reg(:, 4) == 3, 5);          % verde de cada brazo en cada ciclo
    dur = v1 + v2 + 10;
    c4  = reg(reg(:, 4) == 4, 2:3);                                       % colas al cierre de cada ciclo
    k1  = interv(:, 4) == 1;
    E   = interv(:, 8);
    regla = zeros(size(E));
    for j = find(E' > 0)
        mu_R = reshape(interv(j, 59:108), 10, 5)';
        [~, regla(j)] = max(mu_R(:, E(j)));
    end
    % Tres niveles del mecanismo (con las entradas que vio el controlador en cada intervención)
    tope_activo = mean(max(interv(:, 39:48), [], 2) > DIF.Q_sat);       % la cola prevista supera el tope: el recorte actúa
    solo_R1     = mean(~any(interv(:, 69:108) > 0, 2));                 % R2..R5 valen 0 en las diez extensiones: solo R1 (any) puede decidir
    cambia16 = 0;  cambia24 = 0;
    for j = 1:size(interv, 1)
        b = interv(j, 29:38);  bp = interv(j, 39:48);  kk = interv(j, 4);
        if decision_con_tope(DIF, kk, b, bp, DIF.Q_sat) ~= E(j), warning('analisis:tope', 'La decisión recalculada difiere de la simulada.'); end
        cambia16 = cambia16 + (decision_con_tope(DIF, kk, b, bp, 16) ~= E(j));
        cambia24 = cambia24 + (decision_con_tope(DIF, kk, b, bp, 24) ~= E(j));
    end
    cambia16 = cambia16 / size(interv, 1);  cambia24 = cambia24 / size(interv, 1);
    deficit = max(mean(ciclos(:, 3)) - mean(v1) * cap, 0) + max(mean(ciclos(:, 4)) - mean(v2) * cap, 0);   % veh por ciclo que no caben en el verde (solo brazos con déficit)
    ini = find(interv(k1, 7) >= 8, 1);
    cic1 = interv(k1, 1);
    if isempty(ini), inicio = NaN; else, inicio = cic1(ini); end
    m(r, :) = [d_m, nc, mean(dur), mean(v1), mean(v2), mean(ciclos(:, 3)), mean(ciclos(:, 4)), ...
               mean(ciclos(:, 3)) / (mean(v1) * cap), mean(ciclos(:, 4)) / (mean(v2) * cap), ...
               (mean(ciclos(:, 3)) + mean(ciclos(:, 4))) / ((mean(v1) + mean(v2)) * cap), ...
               mean([v1; v2] == 7), mean(interv(k1, 7) >= 8), mean(E <= 2), mean(E == 0), mean(E), inicio, c4(end, 1), c4(end, 2), ...
               tope_activo, solo_R1, cambia16, cambia24, deficit, (c4(end, 1) + c4(end, 2)) / nc, max(c4(end, :))];
    I = [I; r * ones(size(E)), interv(:, [1 3 4 7 39]), E, regla];  %#ok<AGROW>
    qtot{r} = sum(c4, 2);
    if r == 1
        traza = [(1:nc)', c4, v1, v2, dur, ciclos(:, 3), ciclos(:, 4), cumsum(dur)];
    end
end
end

function E = decision_con_tope(DIF, k, beta, beta_p, tope)
% Misma decisión que decidir_extension, con otro tope de saturación de Q, usando las entradas ya registradas.
DIF.Q_sat = tope;
mu_C = inferencia_difusa(DIF, k, beta, beta_p);
mx = max(mu_C);
if mx < DIF.umbral || (DIF.cambia_si_igual && mx == DIF.umbral), E = 0; else, E = find(mu_C == mx, 1, 'last'); end
end

function [tabla_bins, reglas] = resumir_decisiones(INT, filas_colapso, n)
% tabla_bins: extensión media según la cola roja de la primera intervención (k = 1), pares que colapsan frente a los que no.
% reglas: por par, % de intervenciones sin extensión y % decididas por cada regla (R1 = la regla con "any").
bordes = [0 4 8 12 Inf];
tabla_bins = zeros(2, 4, 3);                              % grupo x bin x [intervenciones, E medio, frac E<=2]
for g = 1:2
    if g == 1, filas = filas_colapso; else, filas = setdiff(1:n, filas_colapso); end
    A = [];
    for i = filas, A = [A; INT{i}]; end  %#ok<AGROW>
    if isempty(A), continue; end
    A = A(A(:, 4) == 1, :);
    for b = 1:4
        sel = A(:, 5) >= bordes(b) & A(:, 5) < bordes(b+1);
        tabla_bins(g, b, :) = [sum(sel), mean_o_nan(A(sel, 7)), mean_o_nan(A(sel, 7) <= 2)];
    end
end
reglas = zeros(n, 6);                                     % columnas: sin extensión, R1..R5
for i = 1:n
    A = INT{i};
    for c = 0:5, reglas(i, c+1) = 100 * mean(A(:, 8) == c); end
end
end

function y = mean_o_nan(v)
if isempty(v), y = NaN; else, y = mean(double(v)); end
end

function mostrar_colapso(Tabla, AC, nRep, DIF)
n = size(Tabla, 1);  M = AC.M;
fprintf('\n=== ANALISIS DEL COLAPSO, Q_incluye_cola = %d (promedio de %d corridas por par) ===\n', DIF.Q_incluye_cola, nRep);
fprintf(' N-S   E-W | colapsos | d_m [s/veh] | ciclo [s] | verde N-S / E-W [s] | llegadas/ciclo N-S / E-W | carga N-S  E-W  total | verde 7 s | cola roja>=8 (k=1) | E<=2 | 1er ciclo cola>=8\n');
fprintf('-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------\n');
for i = 1:n
    fprintf('%5d %5d |   %2d/%d  | %11.2f | %9.2f | %8.2f / %6.2f | %10.2f / %6.2f | %7.2f %5.2f %6.2f | %7.1f %% | %14.1f %% | %4.1f %% | %10.1f\n', Tabla(i,1), Tabla(i,2), ...
        AC.colapsos(i), nRep, M(i,1), M(i,3), M(i,4), M(i,5), M(i,6), M(i,7), M(i,8), M(i,9), M(i,10), 100*M(i,11), 100*M(i,12), 100*M(i,13), M(i,16));
end
fprintf('carga = vehículos que llegan por ciclo / vehículos que caben en el verde de ese ciclo (descarga de 1 veh por segundo). carga > 1: la cola de ese brazo crece ciclo a ciclo.\n');
fprintf('\nTRES NIVELES DEL MECANISMO (promedio de %d corridas; las entradas son las que vio el controlador en cada intervención):\n', nRep);
fprintf(' N-S   E-W | (1) tope de Q activo | (2) solo R1 puede decidir | cambia con tope 16 / 24 | (3) déficit [veh/ciclo]  crecimiento observado | colapsos por umbral de cola final: %s\n', strjoin(arrayfun(@(u) sprintf('>%d', u), AC.umbrales, 'UniformOutput', false), '  '));
fprintf('-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------\n');
for i = 1:n
    fprintf('%5d %5d | %18.1f %% | %23.1f %% | %8.1f %% / %5.1f %% | %22.2f %20.2f | %s\n', Tabla(i,1), Tabla(i,2), 100*M(i,19), 100*M(i,20), 100*M(i,21), 100*M(i,22), M(i,23), M(i,24), ...
        strjoin(arrayfun(@(c) sprintf('%2d', c), AC.UMB(i, :), 'UniformOutput', false), '   '));
end
fprintf('(1) recorte numérico: la cola prevista supera el tope. (2) pérdida de discriminación: R2..R5 valen 0 para las diez extensiones. (3) capacidad: déficit = suma, por brazo, de (llegadas por ciclo - vehículos que caben en el verde) cuando es positiva;\n    si la cola nunca se vacía, debe parecerse al crecimiento observado (cola final / ciclos). Cambia con tope 16 / 24: decisiones que cambian con las MISMAS entradas al recortar a 16 o 24.\n');
if ~isempty(AC.filas_colapso)
    fprintf('\nLOS MISMOS TRES NIVELES, SOLO CON LAS CORRIDAS COLAPSADAS DE CADA PAR (cola final > umbral de colapso):\n');
    fprintf(' N-S   E-W | corridas colapsadas | (1) tope activo | (2) solo R1 puede | cambia tope 16 / 24 | (3) déficit  crecimiento | carga total | ciclo [s]\n');
    fprintf('-----------------------------------------------------------------------------------------------------------------------------------\n');
    for i = AC.filas_colapso
        c = AC.MC(i, :);
        fprintf('%5d %5d | %13d de %d | %12.1f %% | %14.1f %% | %8.1f %% / %5.1f %% | %9.2f %11.2f | %11.2f | %9.2f\n', Tabla(i,1), Tabla(i,2), ...
            AC.nc(i), nRep, 100*c(19), 100*c(20), 100*c(21), 100*c(22), c(23), c(24), c(10), c(3));
    end
end
if isempty(AC.filas_colapso)
    fprintf('Ningún par colapsa en esta lectura de Q.\n');
else
    fprintf('Pares con alguna corrida colapsada: %s\n', strjoin(arrayfun(@(i) sprintf('%d/%d', Tabla(i,1), Tabla(i,2)), AC.filas_colapso, 'UniformOutput', false), ', '));
    fprintf('\nExtensión concedida en la PRIMERA intervención (7 s) según la cola roja presente:\n cola roja |   pares que colapsan: intervenciones  E medio  E<=2 |   pares sin colapso: intervenciones  E medio  E<=2\n');
    et = {'0-3', '4-7', '8-11', '12 o más'};
    for b = 1:4
        fprintf(' %9s | %31d %8.2f %5.0f %% | %29d %8.2f %5.0f %%\n', et{b}, AC.tabla_bins(1,b,1), AC.tabla_bins(1,b,2), 100*AC.tabla_bins(1,b,3), ...
            AC.tabla_bins(2,b,1), AC.tabla_bins(2,b,2), 100*AC.tabla_bins(2,b,3));
    end
    fprintf('\nQuién decide cada intervención (%% de intervenciones; R1 = la regla con "any", que solo permite 1 o 2 s):\n N-S   E-W | sin extensión    R1    R2    R3    R4    R5\n');
    for i = AC.filas_colapso
        fprintf('%5d %5d | %12.1f %5.1f %5.1f %5.1f %5.1f %5.1f\n', Tabla(i,1), Tabla(i,2), AC.reglas(i, :));
    end
end
end

function graficar_colapso(Tabla, AC, nRep)
n = size(Tabla, 1);  M = AC.M;  etiquetas = compose('%d/%d', Tabla(:,1), Tabla(:,2));
col = AC.colapsos > 0;

% Figura 1: carga por ciclo de los 16 pares con los verdes que concede el controlador
figure;
bar(find(~col), M(~col, 10), 0.6, 'FaceColor', [0.30 0.50 0.80]);  hold on;
if any(col), bar(find(col), M(col, 10), 0.6, 'FaceColor', [0.85 0.30 0.20]); end
plot([0 n+1], [1 1], 'k--');
xticks(1:n);  xticklabels(etiquetas);  xtickangle(45);
xlabel('Flujo N-S / E-W [veh/h]');  ylabel('Llegadas por ciclo / capacidad del verde concedido');
title('Carga con los verdes del controlador (rojo: pares con colapso; línea: carga = 1)');  grid on;
if any(col), legend('Sin colapso', 'Con colapso', 'Carga = 1', 'Location', 'northwest'); end

% Figura 2: quién decide cada intervención, por par
figure;
bar(1:n, AC.reglas, 'stacked');
xticks(1:n);  xticklabels(etiquetas);  xtickangle(45);
xlabel('Flujo N-S / E-W [veh/h]');  ylabel('% de intervenciones');
legend('Sin extensión', 'R1 (any)', 'R2', 'R3', 'R4', 'R5', 'Location', 'eastoutside');
title('Regla que decide la extensión de cada intervención');  grid on;

% Figura 2b: capacidad. Déficit predicho por los verdes concedidos frente al crecimiento de cola observado
figure;
plot(M(:, 23), M(:, 24), 'bo');  hold on;
if any(col), plot(M(col, 23), M(col, 24), 'r*'); end
mx = max([M(:, 23); M(:, 24); 1]);
plot([-1 mx], [-1 mx], 'k--');
xlabel('Déficit de capacidad predicho [veh/ciclo]');  ylabel('Crecimiento de cola observado [veh/ciclo]');
title('Si el déficit explica la cola, los puntos caen sobre la diagonal');  grid on;

if isempty(AC.filas_colapso), return; end

% Figura 2c: tres niveles del mecanismo en los pares que colapsan
figure;
bar(100 * [M(AC.filas_colapso, 19), M(AC.filas_colapso, 20), M(AC.filas_colapso, 21), M(AC.filas_colapso, 22)]);
set(gca, 'XTickLabel', etiquetas(AC.filas_colapso));
xlabel('Flujo N-S / E-W [veh/h]');  ylabel('% de intervenciones');
legend('Tope de Q activo', 'Solo R1 puede decidir', 'Cambia con tope 16', 'Cambia con tope 24', 'Location', 'eastoutside');
title('Recorte, pérdida de discriminación y sensibilidad al tope');  grid on;

% Figura 3: extensión media según la cola roja de la primera intervención
figure;
bar(1:4, [squeeze(AC.tabla_bins(1, :, 2))', squeeze(AC.tabla_bins(2, :, 2))']);
set(gca, 'XTickLabel', {'0-3', '4-7', '8-11', '12 o más'});
xlabel('Cola roja al llegar a la primera intervención [veh]');  ylabel('Extensión media concedida [s]');
legend('Pares que colapsan', 'Pares sin colapso', 'Location', 'northeast');
title('Mayor cola roja, menor extensión');  grid on;

% Figura 4: cola total ciclo a ciclo (media y rango entre semillas) de los pares que colapsan
figure;
nf = numel(AC.filas_colapso);
for k = 1:nf
    i = AC.filas_colapso(k);
    nc = min(cellfun(@numel, AC.QTOT{i}));
    Qm = cell2mat(cellfun(@(v) v(1:nc)', AC.QTOT{i}, 'UniformOutput', false));   % nRep x nc
    subplot(1, nf, k);
    plot(1:nc, mean(Qm, 1), 'r-', 1:nc, min(Qm, [], 1), 'k:', 1:nc, max(Qm, [], 1), 'k:');  hold on;
    xlabel('Ciclo');  ylabel('Cola total al cierre [veh]');  title(sprintf('%d/%d veh/h', Tabla(i,1), Tabla(i,2)));  grid on;
end
legend('Media', 'Mínimo y máximo entre semillas', 'Location', 'northwest');

% Figuras individuales: semilla 1 de cada par que colapsa
for i = AC.filas_colapso
    T = AC.TRAZA{i};  A = AC.INT{i};  A = A(A(:, 1) == 1, :);
    figure;
    subplot(3, 1, 1);
    plot(T(:, 1), T(:, 2), 'b-', T(:, 1), T(:, 3), 'r-');
    ylabel('Cola al cierre [veh]');  legend('N-S', 'E-W', 'Location', 'northwest');  grid on;
    title(sprintf('Colapso %d/%d veh/h, semilla 1', Tabla(i,1), Tabla(i,2)));
    subplot(3, 1, 2);
    stairs(T(:, 1), T(:, 4), 'b-');  hold on;  stairs(T(:, 1), T(:, 5), 'r-');  plot([1 size(T,1)], [7 7], 'k:');
    ylabel('Verde [s]');  xlabel('Ciclo');  grid on;
    subplot(3, 1, 3);
    jit = 0.3 * (mod(0:size(A,1)-1, 7)' / 6 - 0.5);
    plot(A(:, 5) + jit, A(:, 7), 'k.');  hold on;  plot([8 8], [0 10], 'r--');
    xlabel('Cola roja presente en la intervención [veh]');  ylabel('Extensión [s]');  grid on;
end
end

function escribir_colapso(carpeta, AC, Tabla)
cab = ['NS,EW,colapsos,' strjoin(AC.cab, ',')];
escribir_csv(fullfile(carpeta, 'colapso_por_par.csv'), cab, [Tabla(:, 1:2), AC.colapsos, AC.M]);
escribir_csv(fullfile(carpeta, 'colapso_reglas_decisivas.csv'), 'NS,EW,pct_sin_extension,pct_R1,pct_R2,pct_R3,pct_R4,pct_R5', [Tabla(:, 1:2), AC.reglas]);
LS = [];
for i = 1:size(Tabla, 1)
    ns_ = size(AC.MS{i}, 1);
    LS = [LS; repmat(Tabla(i, 1:2), ns_, 1), (1:ns_)', double(AC.colapso(i, :))', AC.MS{i}];  %#ok<AGROW>
end
escribir_csv(fullfile(carpeta, 'colapso_por_semilla.csv'), ['NS,EW,semilla,colapso,' strjoin(AC.cab, ',')], LS);
escribir_csv(fullfile(carpeta, 'colapso_umbral_cola.csv'), ['NS,EW,' strjoin(arrayfun(@(u) sprintf('colapsos_mayor_%d', u), AC.umbrales, 'UniformOutput', false), ',')], [Tabla(:, 1:2), AC.UMB]);
fid = fopen(fullfile(carpeta, 'colapso_E_por_cola_roja.csv'), 'w');
fprintf(fid, 'grupo,cola_roja,intervenciones,E_medio,frac_E_le_2\n');
et = {'0-3', '4-7', '8-11', '12+'};  gr = {'pares_con_colapso', 'pares_sin_colapso'};
for g = 1:2
    for b = 1:4
        fprintf(fid, '%s,%s,%d,%.6g,%.6g\n', gr{g}, et{b}, AC.tabla_bins(g,b,1), AC.tabla_bins(g,b,2), AC.tabla_bins(g,b,3));
    end
end
fclose(fid);
if ~isempty(AC.filas_colapso)
    L = [];
    for i = AC.filas_colapso, L = [L; repmat(Tabla(i, 1:2), size(AC.TRAZA{i}, 1), 1), AC.TRAZA{i}]; end  %#ok<AGROW>
    escribir_csv(fullfile(carpeta, 'colapso_ciclos_semilla1.csv'), 'NS,EW,ciclo,cola1,cola2,verde1,verde2,duracion,llegadas1,llegadas2,t_fin', L);
end
end


function nombre = nombre_lectura(q_incluye_cola)
% Nombre de la subcarpeta de cada lectura de Q.
if q_incluye_cola, nombre = 'con_cola'; else, nombre = 'sin_cola'; end
end

function P = comparacion_pareada(Da, Db)
% Análisis pareado con las mismas semillas. Da, Db: filas x semillas. Diferencia = Da - Db.
% Media con IC95% (t), mediana con IC95% bootstrap percentil (5000 remuestras, semilla fija) y p de Wilcoxon exacto.
% En alta demanda las diferencias son asimétricas: leer la mediana y Wilcoxon junto con la media.
B = 5000;
[nf, n] = size(Da);
delta = Da - Db;
rng(2026, 'twister');                            % semilla del bootstrap (no afecta a las llegadas)
tc = t_critico(n - 1);
P.media = mean(delta, 2);
P.sd    = std(delta, 0, 2);
P.ic    = P.media + (tc * P.sd / sqrt(n)) * [-1 1];
tt      = P.media ./ (P.sd / sqrt(n));
P.p_t   = betainc((n - 1) ./ ((n - 1) + tt.^2), (n - 1) / 2, 0.5);
P.p_t(P.sd == 0 & P.media == 0) = 1;           % diferencia nula en todas las semillas
P.mediana = median(delta, 2);
P.n_pos = sum(delta > 0, 2);                     % semillas en las que la primera lectura demora más
P.ic_boot = zeros(nf, 2);
P.p_wilcoxon = zeros(nf, 1);
for i = 1:nf
    x  = delta(i, :)';
    bs = sort(median(x(randi(n, n, B)), 1));
    P.ic_boot(i, :) = [bs(max(1, floor(0.025*B))), bs(min(B, ceil(0.975*B)))];
    P.p_wilcoxon(i) = wilcoxon_exacto(x);
end
end

function p = wilcoxon_exacto(x)
% Rangos con signo, p bilateral exacto por programación dinámica (rangos medios duplicados para que los empates
% sean enteros). Descarta las diferencias nulas.
x = x(x ~= 0);
n = numel(x);
if n == 0, p = 1; return; end
a = abs(x);
[~, ix] = sort(a);
r = zeros(n, 1);  r(ix) = 1:n;
for u = unique(a)'
    r(a == u) = mean(r(a == u));
end
R2 = round(2 * r);
W2 = sum(R2(x > 0));
cuenta = zeros(1, sum(R2) + 1);  cuenta(1) = 1;
for k = 1:n
    cuenta = cuenta + [zeros(1, R2(k)), cuenta(1:end-R2(k))];
end
pmf = cuenta / 2^n;
p = min(1, 2 * min(sum(pmf(1:W2+1)), sum(pmf(W2+1:end))));
end

function mostrar_pareado(Tabla, PAR, RES)
fprintf('\n=== COMPARACION PAREADA: Q_incluye_cola = %d  menos  Q_incluye_cola = %d (mismas semillas) ===\n', ...
    RES{1}.Q_incluye_cola, RES{2}.Q_incluye_cola);
fprintf(' N-S   E-W | media dif   IC95%% de la media    | mediana dif  IC95%% bootstrap     | p (t)   p Wilcoxon | semillas >0\n');
fprintf('-----------------------------------------------------------------------------------------------------------------\n');
for i = 1:size(Tabla, 1)
    fprintf('%5d %5d | %9.2f [%8.2f, %8.2f] | %10.2f [%8.2f, %8.2f] | %6.3f %9.3g | %6d\n', Tabla(i,1), Tabla(i,2), ...
        PAR.media(i), PAR.ic(i,1), PAR.ic(i,2), PAR.mediana(i), PAR.ic_boot(i,1), PAR.ic_boot(i,2), PAR.p_t(i), PAR.p_wilcoxon(i), PAR.n_pos(i));
end
fprintf('Contraste exploratorio, sin ajuste por comparaciones múltiples.\n');
end

function graficar_lecturas(Tabla, RES)
% Media de cada lectura de Q frente al difuso publicado (escala logarítmica), con el IC95% de la primera lectura.
n = size(Tabla, 1);
figure;
semilogy(1:n, Tabla(:, 5), 'ks-', 1:n, RES{2}.EST.media, 'bo-', 1:n, RES{1}.EST.media, 'r^-', 'LineWidth', 1.2);  hold on;
semilogy(1:n, RES{1}.EST.ic(:, 1), 'r:', 1:n, RES{1}.EST.ic(:, 2), 'r:');
xticks(1:n);  xticklabels(compose('%d/%d', Tabla(:,1), Tabla(:,2)));  xtickangle(45);
xlabel('Flujo N-S / E-W [veh/h]');  ylabel('Retardo medio [s/veh] (escala log)');
legend('Difuso (artículo)', sprintf('Q_incluye_cola = %d', RES{2}.Q_incluye_cola), ...
       sprintf('Q_incluye_cola = %d', RES{1}.Q_incluye_cola), 'IC95% de la primera', 'Location', 'northwest');
title('Las dos lecturas de Q frente al difuso publicado');  grid on;
end

function [g, cap] = mostrar_capacidad(s)
% Capacidad por brazo con dos fases simétricas de verde g y 10 s de tiempo perdido por ciclo: s*g/(2g+10).
% Sirve para leer cuánto verde necesita cada flujo (con g = 9 s la capacidad es de 1157 veh/h).
g = [7 9 17 27 37 47 57];
cap = s * g ./ (2*g + 10);
fprintf('\n=== CAPACIDAD POR BRAZO SEGUN EL VERDE (dos fases simétricas, 10 s perdidos por ciclo) ===\n');
fprintf(' verde g [s] | ciclo [s] | capacidad [veh/h]\n');
fprintf('%12d | %9d | %17.0f\n', [g; 2*g + 10; cap]);
end

function h = sha256_archivo(archivo)
% Huella SHA-256 de un archivo: JVM de MATLAB; si no hay JVM, sha256sum o certutil; si no, 'no_disponible'.
try
    md  = java.security.MessageDigest.getInstance('SHA-256');
    fid = fopen(archivo, 'r');  b = fread(fid, Inf, '*uint8');  fclose(fid);
    md.update(typecast(b, 'int8'));
    h = lower(reshape(dec2hex(typecast(md.digest(), 'uint8'), 2)', 1, []));
catch
    h = 'no_disponible';
    [st, out] = system(sprintf('sha256sum "%s"', archivo));
    if st == 0
        h = strtok(out);
    else
        [st, out] = system(sprintf('certutil -hashfile "%s" SHA256', archivo));
        if st == 0
            l = strsplit(strtrim(out), newline);
            h = lower(strrep(strtrim(l{2}), ' ', ''));
        end
    end
end
end

function escribir_huellas(carpeta)
% Huellas SHA-256 de todo lo que contiene la carpeta de salida (checksums_sha256.txt).
f = dir(fullfile(carpeta, '**', '*.*'));
f = f(~[f.isdir]);
fid = fopen(fullfile(carpeta, 'checksums_sha256.txt'), 'w');
for k = 1:numel(f)
    if strcmp(f(k).name, 'checksums_sha256.txt'), continue; end
    p = fullfile(f(k).folder, f(k).name);
    marca = [filesep carpeta filesep];  k0 = strfind(p, marca);
    if isempty(k0), rel = p; else, rel = p(k0(end) + numel(marca):end); end
    fprintf(fid, '%s  %s\n', sha256_archivo(p), rel);
end
fclose(fid);
end
