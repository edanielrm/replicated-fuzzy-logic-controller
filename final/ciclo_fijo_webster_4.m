%% CICLO_FIJO_WEBSTER  Réplica de la Tabla I (Pappis & Mamdani, 1977)
% Cada ciclo se simula en 4 fases: verde del brazo 1 | tiempo perdido | verde del brazo 2 | tiempo perdido.
% En cada fase se aplican las ecuaciones del artículo (ver la función 'fase').
clear; clc; close all;

%% 1. DATOS DEL ARTICULO
T_sim = 7200;   % s simulados por corrida
nRep  = 20;     % corridas con distinta semilla
L     = 10;     % tiempo perdido por ciclo: 5 s en cada cambio de fase
s     = 3600;   % flujo de saturación [veh/h]

%            N-S   E-W   d_m(art)  d_t(art)       Tabla I
TablaI = [   360   360     7.2       7.4
             360   720     7.4       7.9
             360  1080     7.9       8.4
             360  1440     8.4       9.0
             360  1800     9.3      10.2
             360  2160    12.3      12.9
             360  2520    15.8      18.9
             720   720     9.7      10.0
             720  1080    10.8      11.6
             720  1440    12.7      13.8
             720  1800    15.9      17.3
             720  2160    21.8      24.9
            1080  1080    13.6      14.9
            1080  1440    17.9      19.7
            1080  1800    25.8      29.2
            1440  1440    27.3      30.7 ];

%% 2. SIMULACION DE LAS 16 COMBINACIONES
n = size(TablaI, 1);
dm_sim  = zeros(n, 1);    % retardo medio simulado d_m
dt_form = zeros(n, 1);    % retardo medio según la fórmula de Webster d_t

for i = 1:n
    q = TablaI(i, 1:2)';                         % flujos [veh/h] de N-S y E-W

    % Ajustes óptimos de Webster
    Y  = q / s;
    C0 = (1.5*L + 5) / (1 - sum(Y));             % ciclo óptimo
    g  = Y / sum(Y) * (C0 - L);                  % verdes efectivos óptimos
    d_brazo    = [retardo_formula(C0, g(1), q(1)/s); retardo_formula(C0, g(2), q(2)/s)];
    dt_form(i) = sum(q .* d_brazo) / sum(q);     % promedio ponderado por flujo

    % El tiempo avanza de 1 s en 1 s: los verdes se redondean a segundos enteros
    G    = [round(g(1)), 0];
    G(2) = round(C0) - L - G(1);

    % Corridas de 7200 s
    d_rep = zeros(nRep, 1);
    for r = 1:nRep
        rng(r);                                  % mismas semillas que controlador_difuso.m
        llegadas = rand(2, T_sim + 300) < q / s; % q_n: 1 si llega un vehículo en ese segundo
        d_rep(r) = simular_ciclo_fijo(llegadas, G, T_sim, s/3600);
    end
    dm_sim(i) = mean(d_rep);
end

%% 3. COMPARACION CON LA TABLA I
dif    = dm_sim - TablaI(:, 3);
cumple = abs(dif) <= 1;
fprintf('\n N-S   E-W | d_m art  d_m sim   dif  cumple | d_t art  d_t form   dif\n');
fprintf('-----------------------------------------------------------------------\n');
for i = 1:n
    fprintf('%5d %5d | %6.1f %7.1f %6.1f %5d    | %6.1f %8.1f %6.1f\n', TablaI(i,1), TablaI(i,2), ...
        TablaI(i,3), dm_sim(i), dif(i), cumple(i), TablaI(i,4), dt_form(i), dt_form(i) - TablaI(i,4));
end
fprintf('\nCasos con |dif| <= 1 s: %d de %d\n', sum(cumple), n);

figure;
bar([TablaI(:,3), dm_sim]);
xticks(1:n);  xticklabels(compose('%d/%d', TablaI(:,1), TablaI(:,2)));  xtickangle(45);
xlabel('Flujo N-S / E-W [veh/h]');  ylabel('Retardo medio [s/veh]');
legend('Artículo (d_m)', 'Simulación propia', 'Location', 'northwest');
title('Ciclo fijo con ajustes óptimos: Tabla I');  grid on;

%% ======================= FUNCIONES =======================

function d = retardo_formula(C, g, q)
% Fórmula de Webster del artículo (q en veh/s, saturación 1 veh/s)
lam = g / C;                                     % lambda: proporción de verde efectivo
X   = q / lam;                                   % grado de saturación
d   = C*(1-lam)^2 / (2*(1-lam*X)) + X^2 / (2*q*(1-X)) - 0.65*(C/q^2)^(1/3) * X^(2+5*lam);
end

function d_m = simular_ciclo_fijo(llegadas, G, T_sim, s)
% Simula ciclos completos de 4 fases hasta T_sim. Devuelve d_m y, dentro, guarda cada ciclo.
C = G(1) + 5 + G(2) + 5;                         % duración del ciclo
Q = [0; 0];                                      % colas [brazo 1; brazo 2]
t = 0;                                           % segundo actual
ciclos = [];                                     % una fila por ciclo: [D1 D2 N1 N2 d_ciclo]

while t + C <= T_sim
    inicio = t;
    D_R = [0; 0];                                % retardo del ciclo en rojo  de cada brazo
    D_G = [0; 0];                                % retardo del ciclo en verde de cada brazo

    % ===== FASE 1: VERDE del brazo 1 (g1 s). Brazo 2 en rojo =====
    [Q, dR, dG] = fase(Q, llegadas, t, G(1), 1, s);
    D_R = D_R + dR;  D_G = D_G + dG;  t = t + G(1);

    % ===== FASE 2: TIEMPO PERDIDO (5 s). Ambos brazos en rojo =====
    [Q, dR, dG] = fase(Q, llegadas, t, 5, 0, s);
    D_R = D_R + dR;  D_G = D_G + dG;  t = t + 5;

    % ===== FASE 3: VERDE del brazo 2 (g2 s). Brazo 1 en rojo =====
    [Q, dR, dG] = fase(Q, llegadas, t, G(2), 2, s);
    D_R = D_R + dR;  D_G = D_G + dG;  t = t + G(2);

    % ===== FASE 4: TIEMPO PERDIDO (5 s). Ambos brazos en rojo =====
    [Q, dR, dG] = fase(Q, llegadas, t, 5, 0, s);
    D_R = D_R + dR;  D_G = D_G + dG;  t = t + 5;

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
