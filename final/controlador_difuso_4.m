%% CONTROLADOR_DIFUSO  Réplica de la Tabla VIII (Pappis & Mamdani, 1977)
% Mismas 4 fases y mismas ecuaciones (función 'fase') que ciclo_fijo_webster.m.
% Lo único que cambia: el verde ya no es fijo, lo decide el controlador difuso (función 'verde_difuso').
% Requiere en la carpeta: interv_07/17/27/37/47.fis y tblmf.m (Fuzzy Logic Toolbox, R2018b o posterior).
clear; clc; close all;

%% 1. DATOS DEL ARTICULO Y OPCIONES
T_sim = 7200;   % s simulados por corrida
nRep  = 20;     % corridas con distinta semilla (las mismas que en ciclo_fijo_webster.m)
s     = 3600;   % flujo de saturación [veh/h]

Q_incluye_cola  = true;  % true : Q = cola actual del brazo en rojo + llegadas de los 10 s siguientes (literal)
                          % false: Q = solo las llegadas de los 10 s siguientes al brazo en rojo
cambia_si_igual = false;  % false: sin extensión si todos los grados < 0.5 (literal del artículo)
                          % true : sin extensión si todos los grados <= 0.5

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
TAB = construir_tablas(archivos);

%% 3. SIMULACION DE LAS 16 COMBINACIONES
n = size(TablaVIII, 1);
dm_sim = zeros(n, 1);
for i = 1:n
    q = TablaVIII(i, 1:2)';                      % flujos [veh/h] de N-S y E-W
    d_rep = zeros(nRep, 1);
    for r = 1:nRep
        rng(r);                                  % mismas semillas que ciclo_fijo_webster.m
        llegadas = rand(2, T_sim + 300) < q / s; % q_n: 1 si llega un vehículo en ese segundo
        d_rep(r) = simular_difuso(llegadas, TAB, Q_incluye_cola, cambia_si_igual, T_sim, s/3600);
    end
    dm_sim(i) = mean(d_rep);
end

%% 4. COMPARACION CON LA TABLA VIII
dif        = dm_sim - TablaVIII(:, 4);                         % simulación - artículo (difuso)
cumple     = abs(dif) <= 1;
mejora_art = 100 * (TablaVIII(:,3) - TablaVIII(:,4)) ./ TablaVIII(:,3);
mejora_sim = 100 * (TablaVIII(:,3) - dm_sim)         ./ TablaVIII(:,3);

fprintf('\n N-S   E-W | Activado  Difuso art  Difuso sim   dif  <=1s | mejora art  mejora sim\n');
fprintf('-------------------------------------------------------------------------------\n');
for i = 1:n
    fprintf('%5d %5d | %8.1f %11.1f %11.1f %6.1f %4d | %9.0f%% %10.0f%%\n', TablaVIII(i,1), TablaVIII(i,2), ...
        TablaVIII(i,3), TablaVIII(i,4), dm_sim(i), dif(i), cumple(i), mejora_art(i), mejora_sim(i));
end
fprintf('\nDifuso simulado dentro de 1 s del artículo: %d de %d\n', sum(cumple), n);
fprintf('Difuso simulado mejor que el activado:      %d de %d\n', sum(dm_sim < TablaVIII(:,3)), n);

figure;
bar([TablaVIII(:,3), TablaVIII(:,4), dm_sim]);
xticks(1:n);  xticklabels(compose('%d/%d', TablaVIII(:,1), TablaVIII(:,2)));  xtickangle(45);
xlabel('Flujo N-S / E-W [veh/h]');  ylabel('Retardo medio [s/veh]');
legend('Activado (artículo)', 'Difuso (artículo)', 'Difuso (simulación propia)', 'Location', 'northwest');
title('Controlador difuso vs controlador activado: Tabla VIII');  grid on;

%% ======================= FUNCIONES =======================

function TAB = construir_tablas(archivos)
% Evalúa cada .fis una sola vez para todas las combinaciones (t, a, q) posibles.
TAB = cell(1, 5);
opt = evalfisOptions('NumSamplePoints', 10);     % la salida se muestrea en E = 1, 2, ..., 10
for k = 1:5
    fis = readfis(archivos{k});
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

function d_m = simular_difuso(llegadas, TAB, Q_incluye_cola, cambia_si_igual, T_sim, s)
% Simula ciclos completos de 4 fases hasta T_sim. Devuelve d_m y, dentro, guarda cada ciclo.
Q = [0; 0];                                      % colas [brazo 1; brazo 2]
t = 0;                                           % segundo actual
ciclos = [];                                     % una fila por ciclo: [D1 D2 N1 N2 d_ciclo]

while true
    inicio = t;
    D_R = [0; 0];                                % retardo del ciclo en rojo  de cada brazo
    D_G = [0; 0];                                % retardo del ciclo en verde de cada brazo

    % ===== FASE 1: VERDE del brazo 1 (lo decide el controlador). Brazo 2 en rojo =====
    [Q, dR, dG, n] = verde_difuso(Q, llegadas, t, 1, TAB, Q_incluye_cola, cambia_si_igual, s);
    D_R = D_R + dR;  D_G = D_G + dG;  t = t + n;

    % ===== FASE 2: TIEMPO PERDIDO (5 s). Ambos brazos en rojo =====
    [Q, dR, dG] = fase(Q, llegadas, t, 5, 0, s);
    D_R = D_R + dR;  D_G = D_G + dG;  t = t + 5;

    % ===== FASE 3: VERDE del brazo 2 (lo decide el controlador). Brazo 1 en rojo =====
    [Q, dR, dG, n] = verde_difuso(Q, llegadas, t, 2, TAB, Q_incluye_cola, cambia_si_igual, s);
    D_R = D_R + dR;  D_G = D_G + dG;  t = t + n;

    % ===== FASE 4: TIEMPO PERDIDO (5 s). Ambos brazos en rojo =====
    [Q, dR, dG] = fase(Q, llegadas, t, 5, 0, s);
    D_R = D_R + dR;  D_G = D_G + dG;  t = t + 5;

    if t > T_sim, break, end                     % el ciclo que no cabe en T_sim no se cuenta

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

function [Q, D_R, D_G, n] = verde_difuso(Q, llegadas, t, b, TAB, Q_incluye_cola, cambia_si_igual, s)
% Verde del brazo b: 7 s sin decidir y hasta 5 intervenciones (segundos 7, 17, 27, 37, 47 -> verde máximo 57 s).
% Devuelve las colas, los retardos de la fase y su duración n.
[Q, D_R, D_G] = fase(Q, llegadas, t, 7, b, s);
n = 7;
for k = 1:5
    E = decidir_extension(TAB{k}, Q(b), Q(3-b), ...
        llegadas(b, t+n+1 : t+n+10), llegadas(3-b, t+n+1 : t+n+10), Q_incluye_cola, cambia_si_igual);
    [Q, dR, dG] = fase(Q, llegadas, t+n, E, b, s);       % se extiende el verde E segundos (E = 0: no se extiende)
    D_R = D_R + dR;  D_G = D_G + dG;  n = n + E;
    if E < 10, break, end                        % E < 10: el verde termina al acabar la extensión
end
end

function E = decidir_extension(tabla, cola_verde, cola_rojo, av, ar, Q_incluye_cola, cambia_si_igual)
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
if Q_incluye_cola
    betap = cola_rojo + betap;
end

% Grado de cada extensión t = 1..10 (se lee de la tabla hecha con evalfis)
conf = zeros(1, 10);
for t = 1:10
    conf(t) = tabla(t, beta(t) + 1, min(betap(t), 32) + 1);
end

% Decisión: la extensión con mayor grado; si el mayor grado es < 0.5, no se extiende
mx = max(conf);
if mx < 0.5 || (cambia_si_igual && mx == 0.5)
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
