function [ok, art] = verificar_reglas(carpeta_fis, salida)
% Compara las 25 reglas de los cinco .fis con el Apendice del articulo, leyendo
% los archivos como texto (no requiere Fuzzy Logic Toolbox). Cada fila del FIS se
% lee en el orden de las entradas T, A, Q y luego el consecuente E.
%   [ok, art] = verificar_reglas('final', 'resultados/verificacion')
% art{k} = [T A Q E] del Apendice para la intervencion k (7, 17, 27, 37, 47 s).
% Escribe reglas_decodificadas.csv, parametros_fis.csv y apendice_articulo_reglas.csv.
if nargin < 1, carpeta_fis = 'final'; end
if nargin < 2, salida = '.'; end
if ~exist(salida, 'dir'), mkdir(salida); end

archivos = {'interv_07.fis','interv_17.fis','interv_27.fis','interv_37.fis','interv_47.fis'};
instante = [7 17 27 37 47];
lab = etiquetas();
art = reglas_articulo();

fr = fopen(fullfile(salida,'reglas_decodificadas.csv'), 'w');
fp = fopen(fullfile(salida,'parametros_fis.csv'), 'w');
fa = fopen(fullfile(salida,'apendice_articulo_reglas.csv'), 'w');
fprintf(fr, 'intervencion_s,regla,T,A,Q,E,T_art,A_art,Q_art,E_art,etiqueta_T,etiqueta_A,etiqueta_Q,etiqueta_E,estado\n');
fprintf(fp, 'archivo,variable,mf,nombre,tipo,parametros\n');
fprintf(fa, 'intervencion_s,regla,T,A,Q,E\n');

ok = true;
for i = 1:5
    F = leer_fis(fullfile(carpeta_fis, archivos{i}));
    A = art{i};
    R = F.reglas;
    for r = 1:size(A,1)
        fprintf(fa, '%d,%d,%d,%d,%d,%d\n', instante(i), r, A(r,:));
    end
    % parametros y nombres de las MF; aviso si el nombre difiere del Apendice
    for v = 1:numel(F.vars)
        for k = 1:numel(F.vars(v).mf)
            m = F.vars(v).mf(k);
            fprintf(fp, '%s,%s,%d,"%s",%s,"%s"\n', archivos{i}, F.vars(v).nombre, k, m.nombre, m.tipo, num2str(m.params));
        end
    end
    if size(R,1) ~= 5
        fprintf('FAIL  %s: %d reglas en lugar de 5\n', archivos{i}, size(R,1)); ok = false;
    end
    for r = 1:size(R,1)
        fila = R(r,1:4);
        if r <= size(A,1) && isequal(fila, A(r,:)), est = 'PASS';
        elseif ismember(fila, A, 'rows'),            est = 'PASS (orden distinto)';
        else,                                        est = 'FAIL';
        end
        if R(r,5) ~= 1 || R(r,6) ~= 1, est = 'FAIL (peso o conectivo)'; end
        if strncmp(est, 'FAIL', 4), ok = false; end
        Aref = A(min(r, size(A,1)), :);
        fprintf(fr, '%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,"%s","%s","%s","%s",%s\n', ...
            instante(i), r, fila, Aref, lab.T{fila(1)}, lab.A{fila(2)}, lab.Q{fila(3)}, lab.E{fila(4)}, est);
        fprintf('%-4s %2d s  regla %d  [%d %d %d | %d]  %-9s %-16s %-16s\n', est(1:4), instante(i), r, fila, ...
            lab.T{fila(1)}, lab.A{fila(2)}, lab.Q{fila(3)});
    end
    comprobar_nombres(F, lab, archivos{i});
end
fclose(fr); fclose(fp); fclose(fa);
if ok, fprintf('\nLas 25 reglas coinciden con el Apendice del articulo.\n');
else,  fprintf('\nHay reglas que NO coinciden: revisar reglas_decodificadas.csv\n'); end
end

function art = reglas_articulo()
% Indices [T A Q E] del Apendice. T,E: 1 very short ... 5 very long;
% A: 1 mt(none) ... 6 mt(too many); Q: 1 lt(very small) ... 6 lt(very long), 7 any.
base = [1 1 7 1];
art{1} = [base; 2 2 1 2; 3 3 1 3; 4 4 1 4; 5 5 1 5];
art{2} = [base; 2 2 1 2; 3 3 1 3; 4 4 1 4; 5 5 2 5];
art{3} = art{2};
art{4} = [base; 2 2 3 2; 3 4 3 3; 4 5 4 4; 5 6 5 5];
art{5} = [base; 2 2 5 2; 3 4 5 3; 4 6 6 4; 5 6 6 5];
end

function lab = etiquetas()
lab.T = {'very short','short','medium','long','very long'};
lab.E = lab.T;
lab.A = {'mt(none)','mt(a few)','mt(few)','mt(medium)','mt(many)','mt(too many)'};
lab.Q = {'lt(very small)','lt(small)','lt(small plus)','lt(medium)','lt(long)','lt(very long)','any'};
end

function comprobar_nombres(F, lab, archivo)
% Aviso (no error) si el nombre de una MF no coincide con la etiqueta esperada.
esperado = {lab.T, lab.A, lab.Q};
norm = @(c) lower(regexprep(c, '[\s_]+', ''));
for v = 1:min(3, numel(F.vars))
    nom = {F.vars(v).mf.nombre};
    if numel(nom) ~= numel(esperado{v}) || ~all(strcmp(norm(nom), norm(esperado{v})))
        fprintf('AVISO %s, entrada %d (%s): nombres de MF distintos de los esperados\n', archivo, v, F.vars(v).nombre);
    end
end
end

function F = leer_fis(archivo)
% Lector minimo del formato texto .fis: secciones [InputN]/[OutputN] y [Rules].
if ~exist(archivo, 'file'), error('verificar:archivo', 'No existe %s', archivo); end
L = strtrim(strsplit(fileread(archivo), {'\r\n','\n'}));
F.vars = struct('nombre', {}, 'mf', {});
F.reglas = zeros(0, 6);
sec = '';
for k = 1:numel(L)
    s = L{k};
    t = regexp(s, '^\[(.*)\]$', 'tokens', 'once');
    if ~isempty(t), sec = t{1}; if regexp(sec, '^(Input|Output)\d+$'), F.vars(end+1).nombre = ''; F.vars(end).mf = struct('nombre', {}, 'tipo', {}, 'params', {}); end; continue; end
    if regexp(sec, '^(Input|Output)\d+$')
        t = regexp(s, '^Name=''(.*)''$', 'tokens', 'once');
        if ~isempty(t), F.vars(end).nombre = t{1}; continue; end
        t = regexp(s, '^MF\d+=''(.*?)'':''(.*?)'',\[(.*)\]$', 'tokens', 'once');
        if ~isempty(t)
            F.vars(end).mf(end+1) = struct('nombre', t{1}, 'tipo', t{2}, 'params', sscanf(strrep(t{3}, ',', ' '), '%f')');
        end
    elseif strcmp(sec, 'Rules') && ~isempty(s)
        t = regexp(s, '^(-?\d+(?:\s+-?\d+)*)\s*,\s*(-?\d+(?:\s+-?\d+)*)\s*\(([\d.]+)\)\s*:\s*(\d+)$', 'tokens', 'once');
        if isempty(t), error('verificar:regla', 'Fila de regla no reconocida en %s: %s', archivo, s); end
        ant = sscanf(t{1}, '%d')';  con = sscanf(t{2}, '%d')';
        F.reglas(end+1,:) = [ant(1:3), con(1), str2double(t{3}), str2double(t{4})];
    end
end
end
