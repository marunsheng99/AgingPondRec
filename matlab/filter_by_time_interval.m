function x_filtered = filter_by_time_interval(x, jd_time, b)
% FILTER_BY_TIME_INTERVAL Filter data according to a time interval
% Inputs:
%   x - data array
%   jd_time - Julian-date time series (monotonically increasing, no duplicates)
%   b - minimum time interval (in Julian days)
% Output:
%   x_filtered - filtered data array

    % Argument validation
    if nargin < 3
        error('Three input arguments are required');
    end
    
    if length(x) ~= length(jd_time)
        error('x and jd_time must have the same length');
    end
    
    if b <= 0
        error('b must be positive');
    end
    
    % Check that the time series is monotonically increasing
    if any(diff(jd_time) <= 0)
        error('jd_time must be strictly monotonically increasing');
    end
    
    % Check whether the condition already holds
    time_intervals = diff(jd_time);
    if all(time_intervals > b)
        % Every interval is larger than b, return the original array
        x_filtered = x;
        %fprintf('Original number of points: %d, number after filtering: %d\n', length(x), length(x));
        return;
    end
    
    % Find the optimal solution with dynamic programming
    % dp(i): maximum number of points that can be kept ending at point i
    % prev(i): index of the previous valid point
    
    n = length(x);
    dp = ones(n, 1);  % every point can at least keep itself
    prev = zeros(n, 1);  % predecessor index
    
    % Run the dynamic programme
    for i = 2:n
        % Initialise: keep the current point only
        max_dp = 1;
        best_prev = 0;
        
        % Look for every j < i such that time[i] - time[j] > b
        for j = 1:i-1
            if (jd_time(i) - jd_time(j) > b) && (dp(j) + 1 > max_dp)
                max_dp = dp(j) + 1;
                best_prev = j;
            end
        end
        
        dp(i) = max_dp;
        prev(i) = best_prev;
    end
    
    % Find the maximum number of kept points and its end point
    [max_points, end_idx] = max(dp);
    
    % Backtrack to build the index sequence of the kept points
    keep_indices = [];
    current_idx = end_idx;
    
    while current_idx > 0
        keep_indices = [current_idx, keep_indices];  % insert at the front
        current_idx = prev(current_idx);
    end
    
    % Extract the kept data
    x_filtered = x(keep_indices);
    
    % Report
    %fprintf('Original number of points: %d, number after filtering: %d\n', n, max_points);
    
    % Verify that the result satisfies the condition
    if length(keep_indices) > 1
        filtered_times = jd_time(keep_indices);
        filtered_intervals = diff(filtered_times);
        
        if any(filtered_intervals <= b)
            warning('Some intervals in the filtered data are still <= b; the algorithm may need to be re-checked');
        end
    end
end
