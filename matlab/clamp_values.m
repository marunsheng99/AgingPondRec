function clamped_array = clamp_values(array, range)
% CLAMP_VALUES Clamp array values to a specified range
%   Usage:
%       clamped_array = clamp_values(array, range)
%   Inputs:
%       array: input array (any dimension)
%       range: range limits, given as [lower_bound, upper_bound]
%   Output:
%       clamped_array: array after clamping
%   Example:
%       arr = [-2, -1, 0, 1, 2];
%       result = clamp_values(arr, [-1, 1]);
%       % result = [-1, -1, 0, 1, 1]

% Argument validation
if numel(range) ~= 2
    error('The range argument must be a two-element vector');
end

if range(1) >= range(2)
    error('The lower bound of the range must be smaller than the upper bound');
end

% Extract the lower and upper bounds
lower_bound = range(1);
upper_bound = range(2);

% Initialise the output array
clamped_array = array;

% Set values below the lower bound to the lower bound
clamped_array(clamped_array < lower_bound) = lower_bound;

% Set values above the upper bound to the upper bound
clamped_array(clamped_array > upper_bound) = upper_bound;
end
