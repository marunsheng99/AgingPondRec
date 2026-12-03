function [breakpoints, tf] = detect_breakpoints_mintime(data, jd_time, method, min_days_between, logfile)
% Detect breakpoints (change points) in a time series, handling NaN values;
% supports both vector and matrix input
% Inputs:
%   data: time-series vector or matrix (may contain NaN); each column of a
%       matrix is one time series
%   jd_time: time vector (Julian date)
%   method: string, one of 'interpolation', 'moving', 'findchangepts'
%   min_days_between: minimum number of days required between two breakpoints
%   logfile: (optional) path of the log file; intermediate results are written
%       to it if provided
% Outputs:
%   breakpoints: index positions of the change points
%   tf: logical vector with the same length as data; true marks a change point

if nargin < 3
    method = 'findchangepts';
end

if nargin < 4
    min_days_between = 365;
end

% Log-file handling
log_enabled = nargin >= 5 && ~isempty(logfile);
if log_enabled
    fid = fopen(logfile, 'w');
    if fid == -1
        warning('Cannot open log file %s; no log will be written', logfile);
        log_enabled = false;
    else
        fprintf(fid, '=== Breakpoint detection log ===\n');
        fprintf(fid, 'Start time: %s\n', datestr(now));
        fprintf(fid, 'method = %s, min_days_between = %.2f\n', method, min_days_between);
        if isvector(data)
            fprintf(fid, 'Input type: vector (length = %d)\n', length(data));
        else
            fprintf(fid, 'Input type: matrix (%d rows, %d columns)\n', size(data,1), size(data,2));
        end
        fprintf(fid, '\n');
    end
else
    fid = -1;
end

% Helper function for log output
function log_msg(msg)
if log_enabled
    fprintf(fid, '%s\n', msg);
end
end

% Check the dimensions of the input data
if isvector(data)
    % Vector input: call the single-series function directly
    [breakpoints, tf] = detect_breakpoints_single(data, jd_time, method);
    log_msg(sprintf('initial: %s', log_jd(breakpoints, jd_time)));

    % Before applying the spacing constraint, drop every breakpoint that would
    % make the first or the last segment shorter than the threshold
    breakpoints = filter_edge_bp(breakpoints, jd_time, min_days_between);
    log_msg(sprintf('edges: %s', log_jd(breakpoints, jd_time)));

    % Apply the breakpoint spacing constraint
    if ~isempty(breakpoints) && length(breakpoints) > 1
        breakpoints_time = jd_time(breakpoints);
        breakpoints = filter_by_time_interval(breakpoints, breakpoints_time, min_days_between);
        log_msg(sprintf('spacing: %s', log_jd(breakpoints, jd_time)));
        % Update the logical vector
        tf = false(1, length(data));
        tf(breakpoints) = true;
    end
    fclose(fid);
else
    % Matrix input: process column by column
    [n_samples, n_series] = size(data);
    all_breakpoints = cell(1, n_series);
    
    % Call the single-series function for each column
    for i = 1:n_series
        [col_breakpoints, ~] = detect_breakpoints_single(data(:, i), jd_time, method);
        log_msg(sprintf('indicator %d initial: %s', i, log_jd(col_breakpoints, jd_time)));
        % % Record first which indicator each breakpoint belongs to
        % temp = zeros(length(col_breakpoints),2);
        % temp(:,1) = col_breakpoints;
        % temp(:,2) = i;
        all_breakpoints{i} = col_breakpoints;
    end
    
    % Merge all breakpoints
    breakpoints = unique(vertcat(all_breakpoints{:}));
    log_msg(sprintf('merged: %s', log_jd(breakpoints, jd_time)));

    % Before applying the spacing constraint, drop every breakpoint that would
    % make the first or the last segment shorter than the threshold
    breakpoints = filter_edge_bp(breakpoints, jd_time, min_days_between);
    log_msg(sprintf('edges: %s', log_jd(breakpoints, jd_time)));

    % ---------- Added: screen breakpoints with a voting scheme ----------
    if ~isempty(breakpoints)
        % Compute a score for every breakpoint in B
        scores = zeros(length(breakpoints), 1);
        
        for i = 1:length(breakpoints)
            bp_time = jd_time(breakpoints(i));
            
            % Look for a nearby breakpoint in every indicator
            for j = 1:n_series
                col_bps = all_breakpoints{j};
                if ~isempty(col_bps)
                    % Find breakpoints whose time difference is below the threshold
                    time_diffs = abs(jd_time(col_bps) - bp_time);
                    if any(time_diffs <= min_days_between)
                        scores(i) = scores(i) + 1;  % one vote
                    end
                end
            end
        end
        
        % Compute the score threshold (half of the number of indicators, rounded up)
        threshold = ceil((n_series + 1) / 2);
        
        % Keep only breakpoints scoring at least the threshold
        keep_indices = scores >= threshold;
        %fprintf('%d candidate breakpoints, %d kept\n', length(breakpoints), sum(keep_indices)); 
        breakpoints = breakpoints(keep_indices);
        log_msg(sprintf('voting: %s', log_jd(breakpoints, jd_time)));
    else
        %fprintf('No breakpoint found\n');
    end

    % Apply the breakpoint spacing constraint
    if ~isempty(breakpoints) && length(breakpoints) > 1
        breakpoints_time = jd_time(breakpoints);
        breakpoints = filter_by_time_interval(breakpoints, breakpoints_time, min_days_between);
        log_msg(sprintf('spacing 1: %s', log_jd(breakpoints, jd_time)));
    else
        %fprintf('No breakpoint found\n');
    end

    % Apply the breakpoint spacing constraint
    min_points_between = 20;
    if ~isempty(breakpoints) && length(breakpoints) > 1
        breakpoints = apply_min_interval_constraint(breakpoints, min_points_between, length(data));
        log_msg(sprintf('spacing 2: %s', log_jd(breakpoints, jd_time)));
    end

    % Build the logical vector
    tf = false(1, n_samples);
    tf(breakpoints) = true;
    fclose(fid);
end

end

function jd_str = log_jd(breakpoints, jd_time)
% Convert breakpoint index positions into a string
% Inputs:
%   breakpoints: index positions of the change points
%   jd_time: time vector (Julian date)
% Output:
%   jd_str: string representation
jd_str = mat2str(string(datetime(jd_time(breakpoints), 'ConvertFrom', 'juliandate')));
end


function [breakpoints, tf] = detect_breakpoints_single(data, jd_time, method)
% Detect breakpoints (change points) in a single time series, handling NaN values
% Inputs:
%   data: time-series vector (may contain NaN)
%   jd_time: time vector (Julian date)
%   method: string, one of 'interpolation', 'moving', 'findchangepts'
% Outputs:
%   breakpoints: index positions of the change points
%   tf: logical vector with the same length as data; true marks a change point

switch method
    case 'interpolation'
        % Method 1: interpolation
        data_filled = fillmissing(data, 'linear', 'SamplePoints', jd_time);
        tf = ischange(data_filled, 'mean', 'SamplePoints', jd_time);
        breakpoints = find(tf);
        
    case 'moving'
        % Method 2: moving-window mean
        % Default window size is 5; can be adjusted according to the data length
        window_size = min(5, floor(length(data)/10));
        data_smooth = movmean(data, window_size, 'omitnan', 'SamplePoints', jd_time);
        tf = ischange(data_smooth, 'mean', 'SamplePoints', jd_time);
        breakpoints = find(tf);
        
    case 'findchangepts'
        % Method 3: use the findchangepts function
        try
            [breakpoints, tf] = process_findchangepts_nontimecheck(data, jd_time);
        catch ME
            warning('findchangepts failed; falling back to the interpolation method. Error message: %s', ME.message);
            [breakpoints, tf] = detect_breakpoints_single(data, jd_time, 'interpolation');
        end
        
    otherwise
        error('Unsupported method. Choose ''interpolation'', ''moving'', or ''findchangepts''');
end

end

function breakpoints = filter_edge_bp(breakpoints, jd_time, min_days_between)
if ~isempty(breakpoints)
    % Repeatedly drop breakpoints that are too close to the start of the series
    while ~isempty(breakpoints) && (jd_time(breakpoints(1)) - jd_time(1) < min_days_between)
        breakpoints(1) = [];
    end
    
    % Repeatedly drop breakpoints that are too close to the end of the series
    while ~isempty(breakpoints) && (jd_time(end) - jd_time(breakpoints(end)) < min_days_between)
        breakpoints(end) = [];
    end
end
end

function [breakpoints, tf] = process_findchangepts_nontimecheck(x, jd_time)
    % Make sure the input is a column vector
    x = x(:);
    jd_time = jd_time(:);
    
    % Validate the input
    if length(x) ~= length(jd_time)
        error('x and jd_time must have the same length');
    end
    
    if ~all(diff(jd_time) >= 0)
        error('jd_time must be strictly monotonically increasing');
    end
    
    % Find the unique time stamps and their indices
    [jd_time_uni, ~, ic] = unique(jd_time, 'sorted');
    
    % Use accumarray to compute the mean of X for each time stamp
    x_uni = accumarray(ic, x, [], @mean);

    % Subtract 0.5 to avoid some edge-case trouble
    jd_time_uni = jd_time_uni - 0.5;

    % 1. Build a daily time series (Julian date)
    % From the smallest integer day to the largest integer day, step of 1 day
    jd_min = min(jd_time_uni);
    jd_max = max(jd_time_uni);
    
    % Round down and up to cover the full range
    start_day = floor(jd_min);
    end_day = ceil(jd_max);
    
    % Build the equally spaced daily time series
    jd_daily = (start_day:1:end_day)';
    
    % 2. Interpolate with spline interpolation
    % Keep the interpolation points inside the sampled range (no extrapolation)
    valid_indices = jd_daily >= jd_min & jd_daily <= jd_max;
    jd_daily_valid = jd_daily(valid_indices);
    
    % Perform the spline interpolation
    x_interp = interp1(jd_time_uni, x_uni, jd_daily_valid, 'linear');
    
    % 3. Detect change points with findchangepts
    % Note: min_days_between is not used here because the spacing constraint is
    % applied uniformly in the main function
    idx_change_interp = findchangepts(x_interp, 'Statistic', 'mean', "MaxNumChanges", 3);
    
    % If no change point was detected, return empty arrays
    if isempty(idx_change_interp)
        breakpoints = [];
        tf = [];
        return;
    end
    
    % 4. Map the change-point positions of the interpolated data back to the
    % indices of the original data
    breakpoints = zeros(length(idx_change_interp), 1);
    
    for i = 1:length(idx_change_interp)
        % Get the change-point time in the interpolated data; add back the 0.5
        % that was subtracted above
        change_time = jd_daily_valid(idx_change_interp(i)) + 0.5;
        
        % Find the closest time stamp in the original series
        [~, closest_idx] = min(abs(jd_time - change_time));
        breakpoints(i) = closest_idx;
    end
    
    % Remove duplicate breakpoints (rounding may map several interpolation
    % points onto the same original point)
    breakpoints = unique(breakpoints);
    % Convert breakpoints into a logical vector
    tf_temp = false(1, length(x));
    tf_temp(breakpoints) = true;
    tf = tf_temp;
end

function filtered_breakpoints = apply_min_interval_constraint(breakpoints, min_points, data_length)
% Apply the minimum interval constraint, ensuring that at least min_points data
% points lie between two consecutive breakpoints
% Inputs:
%   breakpoints: original breakpoint indices
%   min_points: minimum number of points between breakpoints
%   data_length: total length of the data
% Output:
%   filtered_breakpoints: filtered breakpoint indices

    filtered_breakpoints = [];
    
    if isempty(breakpoints)
        return;
    end
    
    % Sort breakpoints in ascending order
    breakpoints = sort(breakpoints);
    
    % Always keep the first breakpoint
    filtered_breakpoints = breakpoints(1);
    last_kept = breakpoints(1);
    
    for i = 2:length(breakpoints)
        current_bp = breakpoints(i);
        
        % Check the spacing between the current breakpoint and the last kept one
        if (current_bp - last_kept) >= min_points + 1
            % Keep the current breakpoint if the spacing is large enough
            filtered_breakpoints = [filtered_breakpoints, current_bp];
            last_kept = current_bp;
        else
            % If the spacing is too small, keep the more significant breakpoint
            % (here the later one is chosen)
            % In practice this could be decided from statistical significance or
            % other criteria
            filtered_breakpoints(end) = current_bp;
            last_kept = current_bp;
        end
    end
    
    % Optional: check the spacing between the last breakpoint and the end of the data
    % If the last breakpoint is too close to the end of the series, drop it
    if (data_length - filtered_breakpoints(end)) < min_points
        if length(filtered_breakpoints) > 1
            filtered_breakpoints = filtered_breakpoints(1:end-1);
        end
    end
    
end
