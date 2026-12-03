function result = harmonic_LSE_estimation_water(date, index, option)
% Fit a sine curve to the dates and an indicator
% Inputs:
%   date - dates (Julian date)
%   index - indicator to be fitted
%   option - mode selector (optional)
% Output:
%   result - output, depending on the option:
%   'features'    - returns the number of features under the current implementation
%   'name'        - returns the meaning of each column
%   'date_param'  - returns the relative dates
%   anything else - returns the fitted features

enable_date_para = false;


if nargin < 3
    option = 'default';
end

if strcmp(option,'features')
    if enable_date_para == true
        result = 6;
    else
        result = 4;
    end
    return
end

if strcmp(option,'name')
    if enable_date_para == true
        result = {'const', 'sin', 'cos', 'linear', 'start', 'end'};
    else
        result = {'const', 'sin', 'cos', 'linear'};
    end
    return
end

dt_start = datetime({'Jan 1, 1980'}, 'InputFormat', 'MMM d, yyyy', 'Locale', 'en_US');
jd_start = juliandate(dt_start);

lb = [-100, -0.1, -0.1, -0.15];
ub = [100, 0.1, 0.1, 0.15];

date_relative = date - jd_start;

start_date = date_relative(1);
end_date = date_relative(length(date_relative));

if strcmp(option,'date_param')
    result = [start_date, end_date];
    return 
end

result = harmonic_LSE_estimation(date_relative, index, lb, ub);  
if enable_date_para == true
    result = [result, start_date, end_date];
end

end

