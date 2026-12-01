%% CONTROLADOR_DIFUSO  Réplica de la Tabla VIII (Pappis & Mamdani, 1977)
% Mismas 4 fases y mismas ecuaciones (función 'fase') que ciclo_fijo_webster.m.
% Lo único que cambia: el verde ya no es fijo, lo decide el controlador difuso (función 'verde_difuso').
% Requiere en la carpeta: interv_07/17/27/37/47.fis y tblmf.m (Fuzzy Logic Toolbox, R2018b o posterior).
% Evidencia estadística y diagnóstica: dispersión por corrida, IC95% y prueba t contra el artículo, incidencia de colapso,
% trazas de T/A/Q y de las reglas, ablaciones (umbral, saturación de Q, lectura de Q) y exportación de logs, CSV y MAT.
clear; clc; close all;

%% 1. DATOS DEL ARTICULO Y OPCIONES
T_sim = 7200;   % s simulados por corrida
nRep  = 20;     % corridas con distinta semilla (las mismas que en ciclo_fijo_webster.m)
s     = 3600;   % flujo de saturación [veh/h]
caso_detalle = 16;   % fila del caso detallado: 1440/1440 veh/h
ciclos_mostrados = 10;  % ciclos cuyas intervenciones se imprimen una por una en la consola (caso_detalle)

Q_incluye_cola  = true;  % true : Q = cola actual del brazo en rojo + llegadas de los 10 s siguientes (literal)
                          % false: Q = solo las llegadas de los 10 s siguientes al brazo en rojo
cambia_si_igual = false;  % false: sin extensión si todos los grados < 0.5 (literal del artículo)
                          % true : sin extensión si todos los grados <= 0.5
umbral_grado    = 0.5;    % grado mínimo para extender (0.5 = literal del artículo)
Q_sat           = 32;     % la cola Q se satura en este valor al consultar los conjuntos (máximo 32 = universo de Queue)

% --- Evidencia estadística y diagnóstica ---
cola_colapso       = 100;               % una corrida está colapsada si al final alguna cola supera este número de vehículos
ciclos_trazados    = 2;                 % ciclos de caso_detalle cuyas intervenciones se imprimen con T/A/Q y fuerza de cada regla
hacer_ablacion     = true;              % repetir la simulación variando umbral, saturación de Q y lectura de Q
nRep_ablacion      = 5;                 % corridas por variante en la ablación
filas_ablacion     = [1 8 12 15 16];    % filas usadas en la ablación: 360/360, 720/720, 720/2160, 1080/1800, 1440/1440
guardar_resultados = true;              % guardar consola (diary), CSV, MAT y figuras
carpeta_salida     = 'resultados_difuso';

% Opciones de ejecución para el informe. La configuración principal de arriba
% se mantiene cuando estas variables de entorno están vacías.
if strcmp(getenv('RAMOS_COLA'),'false'), Q_incluye_cola = false; end
if strcmp(getenv('RAMOS_DETALLE'),'12'), caso_detalle = 12; end
salida_informe = getenv('RAMOS_SALIDA');
if ~isempty(salida_informe), carpeta_salida = salida_informe; end
if guardar_resultados && isfile(fullfile(carpeta_salida, 'consola.txt'))
    error('La carpeta ya contiene una corrida. Selecciona otra en RAMOS_SALIDA.');
end

CFG = struct('Q_incluye_cola', Q_incluye_cola, 'cambia_si_igual', cambia_si_igual, 'umbral', umbral_grado, 'Q_sat', Q_sat);

if guardar_resultados
    if ~exist(carpeta_salida, 'dir'), mkdir(carpeta_salida); end
    archivo_log = fullfile(carpeta_salida, 'consola.txt');
    if exist(archivo_log, 'file'), delete(archivo_log); end
    diary(archivo_log);                                  % copia de todo lo que sale por consola
end
entorno_texto(T_sim, nRep, s, CFG);                      % versión de MATLAB, toolbox, parámetros y semillas

%             N-S   E-W   Activado  Difuso        Tabla VIII
TablaVIII = [  360   360    7.2       5.7
               360   720    7.4       6.1
               360  1080    7.9       6.6
               360  1440    8.4       7.3
               360  1800    9.3       8.4
               360  2160   12.3      10.0
               360  2520   15.8      13.6
               720   720    9.7       7.4
               720  1080   10.8       8.8
               720  1440   12.7      10.9
               720  1800   15.9      14.1
               720  2160   21.8      18.5
              1080  1080   13.6      12.0
              1080  1440   17.9      15.4
              1080  1800   25.8      21.6
              1440  1440   27.3      22.9 ];

%% 2. TABLAS DE DECISION A PARTIR DE LOS .fis (el artículo decide "por table look-up")
% TAB{k}(t, a+1, q+1) = grado de la salida agregada en E = t, con a vehículos cruzando y q en cola
archivos = {'interv_07.fis','interv_17.fis','interv_27.fis','interv_37.fis','interv_47.fis'};
fprintf('Construyendo tablas con evalfis (puede tardar un par de minutos)...\n');
[TAB, FIS] = construir_tablas(archivos);

%% 3. SIMULACION DE LAS 16 COMBINACIONES
n = size(TablaVIII, 1);
dm_sim   = zeros(n, 1);        % media de las nRep corridas (lo que se compara con la tabla)
D_REP    = zeros(n, nRep);     % d_m de cada corrida
COLA_FIN = zeros(n, nRep, 2);  % cola de cada brazo al terminar el último ciclo de cada corrida
N_CICLOS = zeros(n, nRep);     % ciclos completos de cada corrida
for i = 1:n
    q = TablaVIII(i, 1:2)';                      % flujos [veh/h] de N-S y E-W
    [d_rep, cola_fin, n_ciclos] = correr_fila(q, nRep, T_sim, s, TAB, CFG);
    D_REP(i, :) = d_rep';
    COLA_FIN(i, :, :) = reshape(cola_fin, 1, nRep, 2);
    N_CICLOS(i, :) = n_ciclos';
    dm_sim(i) = mean(d_rep);
end
colapso = max(COLA_FIN, [], 3) > cola_colapso;   % n x nRep: corridas colapsadas

%% 4. COMPARACION CON LA TABLA VIII Y EVIDENCIA ESTADISTICA
% Procedimiento: de las nRep corridas de cada fila se calculan media, desviación estándar, mediana, mínimo y máximo;
% el IC95% de la media (t de Student); el intervalo de predicción 95% de UNA corrida (el artículo reporta un solo valor);
% y la prueba t de una muestra con H0: media = valor del artículo (p-valor bilateral).
EST = struct('media', zeros(n,1), 'sd', zeros(n,1), 'mediana', zeros(n,1), 'min', zeros(n,1), 'max', zeros(n,1), ...
             'ic', zeros(n,2), 'pred', zeros(n,2), 'p', zeros(n,1));
for i = 1:n
    e = estadistica_fila(D_REP(i, :)', TablaVIII(i, 4));
    EST.media(i) = e.media;  EST.sd(i) = e.sd;  EST.mediana(i) = e.mediana;  EST.min(i) = e.min;  EST.max(i) = e.max;
    EST.ic(i, :) = e.ic;  EST.pred(i, :) = e.pred;  EST.p(i) = e.p;
end

dif        = dm_sim - TablaVIII(:, 4);                         % simulación - artículo (difuso), sin redondear
cumple     = abs(dif) <= 1;
mejora_art = 100 * (TablaVIII(:,3) - TablaVIII(:,4)) ./ TablaVIII(:,3);
mejora_sim = 100 * (TablaVIII(:,3) - dm_sim)         ./ TablaVIII(:,3);

fprintf('\n N-S   E-W | Activado  Difuso art  Difuso sim     dif  <=1s | mejora art  mejora sim\n');
fprintf('--------------------------------------------------------------------------------\n');
for i = 1:n
    fprintf('%5d %5d | %8.1f %11.1f %11.2f %7.2f %4d | %9.0f%% %10.0f%%\n', TablaVIII(i,1), TablaVIII(i,2), ...
        TablaVIII(i,3), TablaVIII(i,4), dm_sim(i), dif(i), cumple(i), mejora_art(i), mejora_sim(i));
end
fprintf('\nDifuso simulado dentro de 1 s del artículo: %d de %d (diferencias sin redondear)\n', sum(cumple), n);
fprintf('Difuso simulado mejor que el activado:      %d de %d\n', sum(dm_sim < TablaVIII(:,3)), n);

fprintf('\nDISPERSION POR CORRIDA, INTERVALOS Y PRUEBA t (%d corridas por fila)\n', nRep);
fprintf(' N-S   E-W |   media     sd  mediana     mín     máx |  IC95%% de la media  | IC95%% predicción 1 corrida | p (t)  | art. en pred. | colapsos\n');
fprintf('-------------------------------------------------------------------------------------------------------------------------------\n');
for i = 1:n
    if TablaVIII(i, 4) >= EST.pred(i, 1) && TablaVIII(i, 4) <= EST.pred(i, 2), dentro = 'sí'; else, dentro = 'no'; end
    fprintf('%5d %5d | %7.2f %6.2f %8.2f %7.2f %7.2f | [%7.2f, %7.2f] | [%8.2f, %8.2f] | %6.3f |      %2s       | %2d/%d\n', ...
        TablaVIII(i,1), TablaVIII(i,2), EST.media(i), EST.sd(i), EST.mediana(i), EST.min(i), EST.max(i), ...
        EST.ic(i,1), EST.ic(i,2), EST.pred(i,1), EST.pred(i,2), EST.p(i), dentro, sum(colapso(i, :)), nRep);
end
en_ic   = TablaVIII(:, 4) >= EST.ic(:, 1)   & TablaVIII(:, 4) <= EST.ic(:, 2);
en_pred = TablaVIII(:, 4) >= EST.pred(:, 1) & TablaVIII(:, 4) <= EST.pred(:, 2);
fprintf('\nValor del artículo dentro del IC95%% de la media:            %d de %d\n', sum(en_ic), n);
fprintf('Valor del artículo dentro del intervalo de predicción 95%%:  %d de %d\n', sum(en_pred), n);
fprintf('Corridas colapsadas (cola final > %d veh): %d de %d | filas con alguna corrida colapsada: %d de %d\n', ...
    cola_colapso, sum(colapso(:)), numel(colapso), sum(any(colapso, 2)), n);
fprintf('Nota: en las filas con colapso la distribución es muy asimétrica; ahí conviene leer la mediana y el conteo de colapsos.\n');

% Figura A: medias con IC95% de la media
figure;
bar([TablaVIII(:,3), TablaVIII(:,4), dm_sim]);  hold on;
errorbar((1:n)' + 0.2667, dm_sim, EST.media - EST.ic(:, 1), EST.ic(:, 2) - EST.media, 'k.');
xticks(1:n);  xticklabels(compose('%d/%d', TablaVIII(:,1), TablaVIII(:,2)));  xtickangle(45);
xlabel('Flujo N-S / E-W [veh/h]');  ylabel('Retardo medio [s/veh]');
legend('Activado (artículo)', 'Difuso (artículo)', 'Difuso (simulación propia)', 'IC95% de la media', 'Location', 'northwest');
title('Controlador difuso vs controlador activado: Tabla VIII');  grid on;

% Figura B: cada corrida por separado (escala logarítmica); en rojo, las corridas colapsadas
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
plot(1:n, TablaVIII(:, 4), 'kd', 'MarkerFaceColor', 'y');
plot(1:n, TablaVIII(:, 3), 'k^', 'MarkerFaceColor', 'g');
set(gca, 'YScale', 'log');
xticks(1:n);  xticklabels(compose('%d/%d', TablaVIII(:,1), TablaVIII(:,2)));  xtickangle(45);
xlabel('Flujo N-S / E-W [veh/h]');  ylabel('d_m de cada corrida [s/veh] (escala log)');
legend([h1 h2 h3 h4], {'Corrida', 'Corrida colapsada', 'Difuso (artículo)', 'Activado (artículo)'}, 'Location', 'northwest');
title('Dispersión por corrida del controlador difuso');  grid on;

%% 4b. ABLACION (una variable a la vez sobre la configuración actual)
if hacer_ablacion
    [et_abl, ABL_media, ABL_colapsos] = ablacion(TablaVIII, filas_ablacion, nRep_ablacion, T_sim, s, TAB, CFG, cola_colapso);
end

%% 5. DETALLE DE UNA CORRIDA (para explicar y exponer el código)
q = TablaVIII(caso_detalle, 1:2)';
rng(1);                                          % semilla 1
llegadas = rand(2, T_sim + 300) < q / s;
[d_m, ciclos, reg, interv] = simular_difuso(llegadas, TAB, CFG, T_sim, s/3600);
titulo = sprintf('controlador difuso %d/%d veh/h', q(1), q(2));
mostrar_detalle(reg, ciclos, d_m, titulo, [7 57]);
mostrar_intervenciones(interv, ciclos_mostrados);
mostrar_trazas(interv, FIS, CFG, ciclos_trazados);

%% 6. GUARDAR RESULTADOS (trazabilidad)
if guardar_resultados
    % Resumen por fila
    RES = [TablaVIII(:, 1:2), TablaVIII(:, 3), TablaVIII(:, 4), EST.media, EST.sd, EST.mediana, EST.min, EST.max, ...
           EST.ic, EST.pred, dif, EST.p, sum(colapso, 2), nRep * ones(n, 1)];
    escribir_csv(fullfile(carpeta_salida, 'resumen_por_fila.csv'), ...
        'NS,EW,activado_art,difuso_art,media_sim,sd,mediana,min,max,ic95_inf,ic95_sup,pred95_inf,pred95_sup,dif,p_valor,corridas_colapsadas,nRep', RES);

    % Resultado de cada corrida (formato largo)
    [R_idx, I_idx] = meshgrid(1:nRep, 1:n);
    POR_CORRIDA = [I_idx(:), TablaVIII(I_idx(:), 1), TablaVIII(I_idx(:), 2), R_idx(:), D_REP(:), ...
                   reshape(COLA_FIN(:, :, 1), [], 1), reshape(COLA_FIN(:, :, 2), [], 1), N_CICLOS(:), colapso(:)];
    escribir_csv(fullfile(carpeta_salida, 'corridas.csv'), ...
        'fila,NS,EW,semilla,d_m,cola_final_brazo1,cola_final_brazo2,ciclos,colapso', POR_CORRIDA);

    % Traza de intervenciones del caso detallado: T/A/Q, alfa, beta, grados y decisión
    nombres = [{'ciclo','t','brazo_verde','k','s_verde','cola_verde','cola_rojo','E'}, ...
               nombres_serie('alfa'), nombres_serie('alfaR'), nombres_serie('beta'), nombres_serie('betaR'), nombres_serie('grado')];
    escribir_csv(fullfile(carpeta_salida, 'intervenciones_detalle.csv'), strjoin(nombres, ','), interv);
    escribir_csv(fullfile(carpeta_salida, 'fases_detalle.csv'), 'segundo_fin,cola1,cola2,fase,duracion', reg);
    escribir_csv(fullfile(carpeta_salida, 'ciclos_detalle.csv'), 'D1,D2,N1,N2,d_ciclo', ciclos);

    if hacer_ablacion
        escribir_csv(fullfile(carpeta_salida, 'ablacion_media.csv'), strjoin(compose('fila%d', filas_ablacion), ','), ABL_media);
        escribir_csv(fullfile(carpeta_salida, 'ablacion_colapsos.csv'), strjoin(compose('fila%d', filas_ablacion), ','), ABL_colapsos);
    end

    save(fullfile(carpeta_salida, 'resultados_difuso.mat'), 'TablaVIII', 'D_REP', 'COLA_FIN', 'N_CICLOS', 'colapso', ...
        'EST', 'CFG', 'nRep', 'T_sim', 's', 'interv', 'reg', 'ciclos');

    figuras = findall(0, 'type', 'figure');
    for k = 1:numel(figuras)
        saveas(figuras(k), fullfile(carpeta_salida, sprintf('figura_%02d.png', numel(figuras) - k + 1)));
    end
    fprintf('\nResultados guardados en la carpeta "%s" (consola.txt, CSV, MAT y figuras).\n', carpeta_salida);
    diary off;
end

if strcmp(getenv('RAMOS_DIAGNOSTICO'),'1'), diagnosticar_flujos(@simular_difuso,TAB,CFG,TablaVIII,T_sim,s,D_REP,carpeta_salida); end

function [TAB, FIS] = construir_tablas(archivos)
% Evalúa cada .fis una sola vez para todas las combinaciones (t, a, q) posibles. FIS guarda los sistemas para las trazas.
TAB = cell(1, 5);
FIS = cell(1, 5);
opt = evalfisOptions('NumSamplePoints', 10, 'NoRuleFiredMessage', 'none');     % la salida se muestrea en E = 1, 2, ..., 10
for k = 1:5
    fis = readfis(archivos{k});
    FIS{k} = fis;
    tb  = zeros(10, 11, 33);                     % (t, a+1, q+1)
    for t = 1:10
        for a = 0:t                              % a nunca supera t (cruza como máximo 1 veh/s)
            for q = 0:32
                [~, ~, ~, agg] = evalfis(fis, [t a q], opt);   % entradas: Time, Arrivals, Queue
                tb(t, a+1, q+1) = agg(t);        % grado de la salida agregada en E = t
            end
        end
    end
    TAB{k} = round(tb, 6);
end
end

function [d_m, ciclos, reg, interv] = simular_difuso(llegadas, TAB, CFG, T_sim, s)
% Simula ciclos completos de 4 fases hasta T_sim. Devuelve d_m y, dentro, guarda cada ciclo.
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

    % ===== FASE 1: VERDE del brazo 1 (lo decide el controlador). Brazo 2 en rojo =====
    [Q, dR, dG, n, r_int] = verde_difuso(Q, llegadas, t, 1, TAB, CFG, s);
    interv = [interv; repmat(size(ciclos, 1) + 1, size(r_int, 1), 1), r_int];   %#ok<AGROW>
    D_R = D_R + dR;  D_G = D_G + dG;  t = t + n;
    reg(end+1, :) = [t, Q', 1, n];               %#ok<AGROW>

    % ===== FASE 2: TIEMPO PERDIDO (5 s). Ambos brazos en rojo =====
    [Q, dR, dG] = fase(Q, llegadas, t, 5, 0, s);
    D_R = D_R + dR;  D_G = D_G + dG;  t = t + 5;
    reg(end+1, :) = [t, Q', 2, 5];               %#ok<AGROW>

    % ===== FASE 3: VERDE del brazo 2 (lo decide el controlador). Brazo 1 en rojo =====
    [Q, dR, dG, n, r_int] = verde_difuso(Q, llegadas, t, 2, TAB, CFG, s);
    interv = [interv; repmat(size(ciclos, 1) + 1, size(r_int, 1), 1), r_int];   %#ok<AGROW>
    D_R = D_R + dR;  D_G = D_G + dG;  t = t + n;
    reg(end+1, :) = [t, Q', 3, n];               %#ok<AGROW>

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

function [Q, D_R, D_G, n, r_int] = verde_difuso(Q, llegadas, t, b, TAB, CFG, s)
% Verde del brazo b: 7 s sin decidir y hasta 5 intervenciones (segundos 7, 17, 27, 37, 47 -> verde máximo 57 s).
% Devuelve las colas, los retardos de la fase, su duración n y r_int (una fila por intervención, para la consola).
[Q, D_R, D_G] = fase(Q, llegadas, t, 7, b, s);
n = 7;
r_int = [];
for k = 1:5
    [E, alfa, beta, betap, conf] = decidir_extension(TAB{k}, Q(b), Q(3-b), ...
        llegadas(b, t+n+1 : t+n+10), llegadas(3-b, t+n+1 : t+n+10), CFG);
    r_int(end+1, :) = [t+n, b, k, n, Q(b), Q(3-b), E, alfa, llegadas(3-b, t+n+1 : t+n+10), beta, betap, conf];   %#ok<AGROW>
    [Q, dR, dG] = fase(Q, llegadas, t+n, E, b, s);       % se extiende el verde E segundos (E = 0: no se extiende)
    D_R = D_R + dR;  D_G = D_G + dG;  n = n + E;
    if E < 10, break, end                        % E < 10: el verde termina al acabar la extensión
end
end

function [E, alfa, beta, betap, conf] = decidir_extension(tabla, cola_verde, cola_rojo, av, ar, CFG)
% av, ar: llegadas de los próximos 10 s al brazo en verde y al brazo en rojo (los informan los detectores).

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
beta = cumsum(alfa);                  % vehículos que cruzan en los primeros i segundos

% Brazo en rojo: vehículos en cola tras i segundos
betap = cumsum(ar);
if CFG.Q_incluye_cola
    betap = cola_rojo + betap;
end

% Grado de cada extensión t = 1..10 (se lee de la tabla hecha con evalfis)
conf = zeros(1, 10);
for t = 1:10
    conf(t) = tabla(t, beta(t) + 1, min(betap(t), CFG.Q_sat) + 1);
end

% Decisión: la extensión con mayor grado; si el mayor grado es < umbral (0.5 en el artículo), no se extiende
mx = max(conf);
if mx < CFG.umbral || (CFG.cambia_si_igual && mx == CFG.umbral)
    E = 0;
else
    E = find(conf == mx, 1, 'last');  % en empate, la extensión más larga
end
end

function [Q, D_R, D_G] = fase(Q, llegadas, t, n, verde, s)
% (Igual que en ciclo_fijo_webster.m)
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

% ----- Resumen del controlador -----
todos = [verde1; verde2];
fprintf('Verdes que llegaron al máximo de 57 s: %d de %d | verdes de solo 7 s (sin extensión): %d de %d\n', ...
    sum(todos == 57), numel(todos), sum(todos == 7), numel(todos));

% ----- Figura 5: cuánto dura el verde que decide el controlador -----
figure;
subplot(1, 2, 1);  histogram(verde1, 'BinWidth', 5);  xlabel('Verde [s]');  ylabel('Ciclos');  title('Brazo 1 (N-S)');
subplot(1, 2, 2);  histogram(verde2, 'BinWidth', 5);  xlabel('Verde [s]');  ylabel('Ciclos');  title('Brazo 2 (E-W)');
end

function mostrar_intervenciones(interv, ciclos_mostrados)
% interv: una fila por intervención = [ciclo, segundo, brazo en verde, k, segundos de verde, cola verde, cola rojo, E,
%          alfa(10), alfa'(10), beta(10), beta'(10), grados(10)]

% ----- Intervenciones una por una (primeros ciclos) -----
fprintf('\n=== INTERVENCIONES DEL CONTROLADOR (primeros %d ciclos) ===\n', ciclos_mostrados);
for r = find(interv(:, 1) <= ciclos_mostrados)'
    c = interv(r, :);
    E = c(8);
    alfa = c(9:18);   alfap = c(19:28);   beta = c(29:38);   betap = c(39:48);   conf = c(49:58);
    fprintf('\nCiclo %d | brazo %d en verde | intervención %d en t = %d s (%d s de verde)\n', c(1), c(3), c(4), c(2), c(5));
    fprintf('  Cola del brazo en verde = %d | cola del brazo en rojo = %d\n', c(6), c(7));
    fprintf('  alfa  (cruzan, verde)    = %s\n', sprintf('%d ', alfa));
    fprintf('  beta  (acumulado, verde) = %s\n', sprintf('%d ', beta));
    fprintf('  alfa'' (llegan, rojo)     = %s\n', sprintf('%d ', alfap));
    fprintf('  beta'' (cola Q, rojo)     = %s\n', sprintf('%d ', betap));
    fprintf('  grado de E = 1..10       = %s\n', sprintf('%.1f ', conf));
    mx = max(conf);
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

function [d_rep, cola_fin, n_ciclos] = correr_fila(q, nRep, T_sim, s, TAB, CFG)
% Simula nRep corridas de una fila de la tabla (semillas rng(1) a rng(nRep)).
% Devuelve el d_m de cada corrida, la cola de cada brazo al final del último ciclo y el número de ciclos.
d_rep    = zeros(nRep, 1);
cola_fin = zeros(nRep, 2);
n_ciclos = zeros(nRep, 1);
for r = 1:nRep
    rng(r);                                      % mismas semillas que ciclo_fijo_webster.m
    llegadas = rand(2, T_sim + 300) < q / s;     % q_n: 1 si llega un vehículo en ese segundo
    [d_rep(r), ciclos, reg] = simular_difuso(llegadas, TAB, CFG, T_sim, s/3600);
    cola_fin(r, :) = reg(end, 2:3);              % colas al terminar el último ciclo completo
    n_ciclos(r) = size(ciclos, 1);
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

function [etiquetas, ABL_media, ABL_colapsos] = ablacion(TablaVIII, filas, nRep, T_sim, s, TAB, CFG, cola_colapso)
% Ablación de una variable a la vez sobre la configuración actual (CFG): umbral, saturación de Q y lectura de Q.
variantes = {};
C = CFG;                                              variantes(end+1, :) = {'config. actual', C};
for u = [0.3 0.4 0.6 0.7]
    C = CFG;  C.umbral = u;  C.cambia_si_igual = false;   variantes(end+1, :) = {sprintf('umbral < %.1f', u), C};
end
C = CFG;  C.umbral = 0.5;  C.cambia_si_igual = true;      variantes(end+1, :) = {'umbral <= 0.5', C};
for qs = [16 24]
    C = CFG;  C.Q_sat = qs;                               variantes(end+1, :) = {sprintf('Q saturada en %d', qs), C};
end
C = CFG;  C.Q_incluye_cola = ~CFG.Q_incluye_cola;         variantes(end+1, :) = {sprintf('Q_incluye_cola = %d', C.Q_incluye_cola), C};

nv = size(variantes, 1);
etiquetas    = variantes(:, 1);
ABL_media    = zeros(nv, numel(filas));
ABL_colapsos = zeros(nv, numel(filas));
for v = 1:nv
    for f = 1:numel(filas)
        q = TablaVIII(filas(f), 1:2)';
        [d_rep, cola_fin] = correr_fila(q, nRep, T_sim, s, TAB, variantes{v, 2});
        ABL_media(v, f)    = mean(d_rep);
        ABL_colapsos(v, f) = sum(max(cola_fin, [], 2) > cola_colapso);
    end
end

fprintf('\n=== ABLACION: d_m medio [s/veh] y, entre paréntesis, corridas colapsadas de %d ===\n', nRep);
fprintf('%-22s', 'Variante');
for f = 1:numel(filas), fprintf(' | %11s', sprintf('%d/%d', TablaVIII(filas(f), 1), TablaVIII(filas(f), 2))); end
fprintf('\n%-22s', 'Activado (artículo)');
for f = 1:numel(filas), fprintf(' | %11.1f', TablaVIII(filas(f), 3)); end
fprintf('\n%-22s', 'Difuso (artículo)');
for f = 1:numel(filas), fprintf(' | %11.1f', TablaVIII(filas(f), 4)); end
fprintf('\n');
for v = 1:nv
    fprintf('%-22s', etiquetas{v});
    for f = 1:numel(filas), fprintf(' | %7.1f (%d)', ABL_media(v, f), ABL_colapsos(v, f)); end
    fprintf('\n');
end
end

function mostrar_trazas(interv, FIS, CFG, ciclos_trazados)
% Para cada intervención de los primeros ciclos: entradas Time/Arrivals/Queue de cada extensión t, fuerza de disparo
% de las 5 reglas (evalfis directo sobre el .fis), grado de la salida y regla dominante. Comprueba además que el grado
% coincide con la tabla de decisión que se usa en la simulación.
opt = evalfisOptions('NumSamplePoints', 10, 'NoRuleFiredMessage', 'none');
dif_max = 0;
fprintf('\n=== TRAZAS DE ENTRADAS Y REGLAS (primeros %d ciclos) ===\n', ciclos_trazados);
for r = find(interv(:, 1) <= ciclos_trazados)'
    c = interv(r, :);
    k = c(4);   beta = c(29:38);   betap = c(39:48);   conf = c(49:58);
    fprintf('\nCiclo %d | brazo %d en verde | intervención %d (t = %d s)\n', c(1), c(3), k, c(2));
    fprintf('  T(t) |  A  Q | disparo R1..R5                    | grado E=t | regla dominante\n');
    for t = 1:10
        entrada = [t, beta(t), min(betap(t), CFG.Q_sat)];                 % Time, Arrivals, Queue
        [~, ~, ~, agg, disparo] = evalfis(FIS{k}, entrada, opt);
        disparo = disparo(:)';                                             % una fila con la fuerza de cada regla
        if max(disparo) == 0, dom = '-'; else, [~, i_dom] = max(disparo); dom = sprintf('R%d', i_dom); end
        dif_max = max(dif_max, abs(agg(t) - conf(t)));
        fprintf('  %4d | %2d %2d | %s| %9.2f | %s\n', t, entrada(2), entrada(3), sprintf('%.2f ', disparo), agg(t), dom);
    end
end
fprintf('\nDiferencia máxima entre evalfis directo y la tabla de decisión: %.2g\n', dif_max);
end

function entorno_texto(T_sim, nRep, s, CFG)
% Registro del entorno de ejecución (queda en la consola y, con diary, en consola.txt).
try
    v  = ver('fuzzy');
    tb = sprintf('%s %s', v(1).Name, v(1).Version);
catch
    tb = 'Fuzzy Logic Toolbox no detectado';
end
if CFG.cambia_si_igual, comp = '<='; else, comp = '<'; end
fprintf('=== ENTORNO DE EJECUCION ===\n');
fprintf('Fecha: %s\n', datestr(now, 'yyyy-mm-dd HH:MM:SS'));
fprintf('MATLAB: %s | %s | sistema: %s\n', version, tb, computer);
fprintf('T_sim = %d s | nRep = %d (semillas rng(1) a rng(%d), generador por defecto) | saturación = %d veh/h\n', T_sim, nRep, nRep, s);
fprintf('Q_incluye_cola = %d | sin extensión si el mayor grado %s %.2f | Q saturada en %d\n', CFG.Q_incluye_cola, comp, CFG.umbral, CFG.Q_sat);
fprintf('\n');
end

function nombres = nombres_serie(base)
% Nombres de columna base1..base10 para los CSV.
nombres = cell(1, 10);
for i = 1:10, nombres{i} = sprintf('%s%d', base, i); end
end

function escribir_csv(archivo, cabecera, M)
% Escribe un CSV con una línea de cabecera y la matriz M.
fid = fopen(archivo, 'w');
fprintf(fid, '%s\n', cabecera);
fclose(fid);
dlmwrite(archivo, M, '-append', 'precision', '%.6g');
end
