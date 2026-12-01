function diagnosticar_flujos(simular,TAB,CFG,flujos,horizonte,saturacion,demoras,salida)
% Reconstruye las trayectorias con las mismas llegadas y el simulador original.
% Una fila por flujo y semilla. Los conteos se limitan a ciclos completos.
nombres = {'NS','EW','semilla','segundos','demora','intervenciones','todas_sobre_tope', ...
    'sobre_tope_E2','verdes','verdes_9s','verde_NS_s','verde_EW_s','llegadas_NS', ...
    'llegadas_EW','salidas_NS','salidas_EW','cola_NS','cola_EW','colapso'};
registros = zeros(numel(demoras), numel(nombres));
ejemplos = [];
fila = 0;
for i = 1:size(flujos,1)
    q = flujos(i,1:2);
    for r = 1:size(demoras,2)
        rng(r);
        llegadas = rand(2,horizonte+300) < q'/saturacion;
        [d,ciclos,fases,interv] = simular(llegadas,TAB,CFG,horizonte,saturacion/3600);
        assert(d == demoras(i,r), 'No coincide la demora en fila %d, semilla %d.',i,r);
        % Columnas del CSV de intervenciones: betaR1..10 = 39..48.
        colaPrevista = interv(:,39:48);
        sobreTope = all(colaPrevista > CFG.Q_sat,2);
        verdeNS = fases(:,4)==1;
        verdeEW = fases(:,4)==3;
        finales = fases(end,2:3);
        recibidos = sum(ciclos(:,3:4),1);
        despachados = recibidos-finales;
        fila = fila+1;
        registros(fila,:) = [q,r,fases(end,1),d,size(interv,1),sum(sobreTope), ...
            sum(sobreTope & interv(:,8)==2),sum(verdeNS|verdeEW), ...
            sum((verdeNS|verdeEW) & fases(:,5)==9),sum(fases(verdeNS,5)), ...
            sum(fases(verdeEW,5)),recibidos,despachados,finales,any(finales>100)];
        if r == 1
            u = interv(interv(:,1)==size(ciclos,1),:);
            ejemplos = [ejemplos; repmat([q,r],size(u,1),1),u(:,1:8), ...
                min(u(:,39:48),[],2),max(u(:,39:48),[],2),u(:,49:58)]; %#ok<AGROW>
        end
    end
end
writetable(array2table(registros,'VariableNames',nombres),fullfile(salida,'diagnostico_por_semilla.csv'));
campos = [{'NS','EW','semilla','ciclo','segundo','brazo_verde','intervencion','s_verde', ...
    'cola_verde','cola_rojo','E','Q_min','Q_max'},cellstr(compose('grado%d',1:10))];
writetable(array2table(ejemplos,'VariableNames',campos),fullfile(salida,'ultimo_ciclo_semilla1.csv'));
end
