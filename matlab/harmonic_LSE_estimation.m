function predict = harmonic_LSE_estimation(xdata,ydata,lb,ub)

% Residuals of a harmonic model: constant + annual sine + annual cosine +
% linear trend, fitted by non-linear least squares
fun=@(predict) predict(1) + predict(2) * sin(2 * pi / 365.25 * xdata )+  predict(3) * cos(2 * pi / 365.25 * xdata )+ predict(4) * xdata  - ydata;

% Suppress the output of this function
options = optimoptions('lsqnonlin', 'Display', 'off');

predict = lsqnonlin(fun,[0 0 0 0], lb, ub, options);

%fit = fun(predict) + ydata;
