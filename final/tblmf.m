function y = tblmf(x, params)
% TBLMF  Funcion de pertenencia definida por tabla (valores discretos).
%   params = [x1 ... xn  y1 ... yn]   (primero los puntos, luego los grados)
%   Entre puntos interpola linealmente; fuera del rango mantiene el valor del extremo.
%   Debe estar en el path de MATLAB para que el FIS pueda usarla.
    n  = numel(params)/2;
    xs = params(1:n);
    ys = params(n+1:end);
    y  = interp1(xs, ys, min(max(x, xs(1)), xs(end)));
end
