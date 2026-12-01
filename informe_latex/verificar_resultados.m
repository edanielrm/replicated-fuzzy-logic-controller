function pares = verificar_resultados(carpetaTrue, carpetaFalse, carpetaFijo)
% Desde informe_latex: verificar_resultados() analiza los archivos entregados.
% Con tres carpetas de salida adicionales, coteja una repetición limpia.
raiz = fileparts(mfilename('fullpath'));
base = fullfile(raiz, 'resultados_difuso_v7');
etiquetas = {'detalle_1440_con_cola','detalle_1440_sin_cola'};
assert(nargin == 0 || nargin == 3, 'Indique las tres carpetas o ninguna.');
datos = cell(1, 2);
archivos = {'corridas','resumen_por_fila','fases_detalle','ciclos_detalle', ...
    'intervenciones_detalle','ablacion_media','ablacion_colapsos'};
if nargin == 3
    nuevas = {carpetaTrue, carpetaFalse};
end
for k = 1:2
    ruta = fullfile(base, etiquetas{k});
    nombreMAT = 'resultados_difuso.mat';
    d = load(fullfile(ruta, nombreMAT));
    assert(d.CFG.Q_incluye_cola == (k == 1) && isequal(size(d.D_REP), [16 20]));
    corridas = sortrows(readtable(fullfile(ruta,'corridas.csv')), {'semilla','fila'});
    [fila, semilla] = ndgrid(1:16,1:20);
    assert(isequal([corridas.fila corridas.semilla], [fila(:) semilla(:)]));
    assert(isequal([corridas.NS corridas.EW], d.TablaVIII(fila(:),1:2)));
    assert(all(abs(corridas.d_m-d.D_REP(:)) <= 0.5e-5*abs(d.D_REP(:))));
    assert(isequal(corridas.colapso, double(reshape(max(d.COLA_FIN,[],3)>100,[],1))));
    if nargin == 3
        copia = load(fullfile(nuevas{k},nombreMAT));
        assert(isequaln(d,copia), 'Diferencias en el contenido de %s', nombreMAT);
        for j = 1:numel(archivos)
            nombre = [archivos{j} '.csv'];
            assert(strcmp(fileread(fullfile(ruta,nombre)), ...
                fileread(fullfile(nuevas{k},nombre))), 'Diferencias en %s', nombre);
        end
        fprintf('%s: contenido MAT y siete CSV coincidentes.\n',etiquetas{k});
    end
    datos{k} = d;
end
if nargin == 3
    for archivo = ["corridas_ciclo_fijo.csv","resumen_ciclo_fijo.csv"]
        assert(strcmp(fileread(fullfile(raiz,'resultados_semaforo',archivo)), ...
            fileread(fullfile(carpetaFijo,archivo))), 'Diferencias en %s',archivo);
    end
    fprintf('Ciclo fijo: resumen y corridas coincidentes.\n');
end
assert(isequal(datos{1}.TablaVIII,datos{2}.TablaVIII));
% La columna r corresponde a rng(r) en ambas ejecuciones.
delta = datos{1}.D_REP - datos{2}.D_REP;
n = size(delta,2);
gl = n-1;
x = betaincinv(0.05,gl/2,0.5);
critico = sqrt(gl*(1/x-1));
media = mean(delta,2);
de = std(delta,0,2);
margen = critico*de/sqrt(n);
pares = table(datos{1}.TablaVIII(:,1),datos{1}.TablaVIII(:,2), ...
    repmat(n,size(delta,1),1),media,median(delta,2),de,media-margen,media+margen, ...
    'VariableNames',{'NS','EW','n','media_true_menos_false','mediana','de','ic95_inf','ic95_sup'});
end
