function step4_judge_and_plot_v3(data_path, predict_path, id_column, plot_index_column, date_column, delta_threshold)
% STEP4: interpret the inference results and draw the figures
% (improved version: file-by-file processing, output appended in real time)
% Inputs:
%   data_path - folder holding .csv files, or the path of a single .csv file
%   predict_path - path holding the inference results (one CSV per ID)
%   id_column - field name of the ID column (default 'ID')
%   plot_index_column - indicator column(s) used for plotting; a single string
%       or a string array (default 'NDWI')
%   date_column - field name of the date column (default 'Date')
%   delta_threshold - change threshold

% Set the default arguments
if nargin < 1 || isempty(data_path)
    data_path = '.';  % default: current directory
end
if nargin < 2 || isempty(predict_path)
    predict_path = '.';  % default: current directory
end
if nargin < 3 || isempty(id_column)
    id_column = 'ID';
end
if nargin < 4 || isempty(plot_index_column)
    plot_index_column = 'NDWI';
end
if nargin < 5 || isempty(date_column)
    date_column = 'Date';
end
if nargin < 6 || isempty(delta_threshold)
    delta_threshold = 0.35;
end

% Make sure the column-name arguments are cell arrays
plot_index_column = ensure_cell(plot_index_column);
fprintf('Plotting uses %d indicators: %s\n', length(plot_index_column), strjoin(plot_index_column, ', '));

% Create the output directory (named after the threshold, under predict_path)
output_name = sprintf("pos_%.2f", delta_threshold);
output_path = fullfile(predict_path, output_name);
if ~exist(output_path, 'dir')
    mkdir(output_path);
end

% Path of gregorian_time.csv
time_csv_path = fullfile(output_path, 'gregorian_time.csv');

%%%%%%%%%% Progress record file %%%%%%%%%%
progress_file = fullfile(output_path, 'progress.txt');
completed_set = containers.Map();  % fast lookup of the files already done
if exist(progress_file, 'file')
    fid = fopen(progress_file, 'r');
    completed_list = textscan(fid, '%s', 'Delimiter', '\n');
    fclose(fid);
    completed_list = completed_list{1};
    for k = 1:length(completed_list)
        completed_set(completed_list{k}) = 1;
    end
    fprintf('Progress file found; %d already processed files will be skipped.\n', length(completed_list));
end

%%%%%%%%%% Get the list of data files to process %%%%%%%%%%
if isfolder(data_path)
    csv_files = dir(fullfile(data_path, '*.csv'));
    if isempty(csv_files)
        error('No .csv file found under the given path: %s', data_path);
    end
    % Sort by file name to keep the processing order consistent (optional)
    [~, sorted_idx] = sort({csv_files.name});
    csv_files = csv_files(sorted_idx);
elseif isfile(data_path)
    % Single file
    [folder, name, ext] = fileparts(data_path);
    csv_files = struct('name', [name ext], 'folder', folder);
else
    error('The given path does not exist: %s', data_path);
end

%%%%%%%%%% Process file by file %%%%%%%%%%
for f = 1:length(csv_files)
    if isKey(completed_set, csv_files(f).name)
        fprintf('File %s already processed, skipping.\n', csv_files(f).name);
        continue;
    end
    file_path = fullfile(csv_files(f).folder, csv_files(f).name);
    fprintf('\nProcessing file: %s\n', file_path);

    % Read the current file
    temp_table = readtable(file_path);
    fprintf('Loaded %d data points from this file\n', height(temp_table));

    % Get all IDs contained in the current file
    file_ids = unique(temp_table.(id_column));

    % Initialise the array of predicted construction times
    predicted_times = cell(length(file_ids), 4);  % col 1 ID, col 2 date, col 3 second date (forced valid date), col 4 certainty

    % Process every ID
    for i = 1:length(file_ids)
        ID = file_ids(i);
        % fprintf('Processing ID: %d\n', ID);

        % Extract and sort the data of this ID (returns the indicator matrix and Julian dates)
        [plot_matrix, jd_index] = extract_id_data3(temp_table, ID, id_column, plot_index_column, date_column);

        % Load the inference result of this ID (segment probabilities, breakpoints, ...)
        tmp = fullfile(predict_path, csv_files(f).name);
        [indices, prob_M, breakpoints, tf, certainty_pre] = load_predict_from_csv(ID, jd_index, tmp);

        % Compute the entropy and the change in water probability
        prob_M = compute_statistic(prob_M);

        % Judge the construction case and get the predicted date
        [predicted_date_str, gregorian_bp, date_str_extra, certainty] = judge_construction_case(prob_M, breakpoints, indices, jd_index, delta_threshold, certainty_pre);
        
        tmp = fullfile(output_path, csv_files(f).name);
        % Plot and save; skipped when there are many files
        if length(csv_files) < 5
            plot_construction_case(ID, plot_matrix, jd_index, tf, gregorian_bp, tmp, plot_index_column, predicted_date_str);
        end

        % Save the updated segment probabilities to the output directory
        save_predict_to_csv(ID, indices, jd_index, prob_M, tmp, certainty_pre);

        % Record the construction time
        predicted_times{i, 1} = ID;
        predicted_times{i, 2} = predicted_date_str;
        predicted_times{i, 3} = date_str_extra;
        predicted_times{i, 4} = certainty;        
    end

    T = cell2table(predicted_times, 'VariableNames', {'Id', 'date', 'date_sub', 'certainty'});
    if ~exist(time_csv_path, 'file')
        writetable(T, time_csv_path);
    else
        writetable(T, time_csv_path, 'WriteMode', 'append');
    end

    % All IDs of the current file are done; append the file name to the progress file
    fid = fopen(progress_file, 'a');
    fprintf(fid, '%s\n', csv_files(f).name);
    fclose(fid);
    % Also update the set so that this file is not processed again (it will not
    % reappear anyway)
    completed_set(csv_files(f).name) = 1;

    % Release the memory used by the current file (optional; MATLAB handles it automatically)
    clear temp_table
end

close all
fprintf('\nAll files processed. Results saved in: %s\n', output_path);
end

function [predicted_date_str, gregorian_bp, date_str_extra, certainty] = judge_construction_case(prob_M, breakpoints, indices, jd_index, p_threshold_water, certainty_pre)
% Judge the construction case and return the predicted date and the case type
% Inputs:
%   prob_M - probability matrix
%   breakpoints - breakpoint array
%   indices - index matrix
%   jd_index - Julian date series
%   p_threshold_water - change probability threshold
%   certainty_pre - certainty of the preceding segment at each breakpoint
% Outputs:
%   predicted_date_str - predicted date string
%   gregorian_bp - breakpoint corresponding to the construction (if any)
%   date_str_extra - second most likely predicted date string
%   certainty - the algorithm's confidence in the estimated construction time
%       (higher is better)

gregorian_bp = [];
n_line = size(prob_M, 1);
certainty = 1;

if isempty(breakpoints)  % no breakpoint detected
    % Case 1: no breakpoint found
    
    % Check whether this segment could be water
    if prob_M(1,1) > 1 - p_threshold_water ^ 0.5
        % Probably water
        predicted_date_str = '10000101';  % water present but no construction time
        date_str_extra = predicted_date_str;
        % Without a breakpoint there can be no construction time; confidence is high
        certainty = 1;
    else
        % Cannot be water
        predicted_date_str = '30000101';  % entirely non-water
        date_str_extra = predicted_date_str;
        % This case is strange
        certainty = 0;
    end
else
    % Breakpoints present
    % Number of time segments = number of breakpoints + 1
    N = length(breakpoints) + 1;
    if size(prob_M, 1) ~= N
        warning('Number of prob_M rows (%d) does not match the number of segments (%d)', size(prob_M,1), N);
        N = min(size(prob_M,1), N);
    end
    
    % Build all segment pairs (i,j) with i<j and compute the span j-i and the
    % product (1-p_i)*p_j
    pairs = []; % each row: [i, j, span, prod]
    for i = 1:N-1
        p_land_i = 1 - prob_M(i,1);   % non-water probability
        for j = i+1:N
            p_water_j = prob_M(j,1);   % water probability
            prod_val = p_land_i * p_water_j;
            if prod_val >= p_threshold_water   % keep only the pairs above the threshold
                pairs = [pairs; i, j, j-i, prod_val];
            end
        end
    end
    
    % Sort: ascending span first, then descending product
    if ~isempty(pairs)
        % Sort ascending by column 3 (span) and descending by column 4 (prod)
        %[~, idx] = sortrows(pairs(:,3:4), [1, -2]);
        % Changed to ascending by column 3 (span) and descending by column 2 (j)
        [~, idx] = sortrows(pairs(), [3, -2]);
        pairs = pairs(idx, :);
    end
    
    % Prepare the record of breakpoints already used (breakpoint number 1 to N-1)
    used_break = false(N-1, 1);
    selected_results = []; % each row: [break_idx, prod_val]

    % Walk through the sorted segment pairs and collect breakpoints
    for k = 1:size(pairs, 1)
        i = pairs(k, 1);
        j = pairs(k, 2);
        % The breakpoint range covered by this segment pair: i to j-1
        candidate_breaks = i:(j-1);
        if isempty(candidate_breaks)
            continue;
        end
        % Compute the product value of every candidate breakpoint itself
        % (adjacent segments)
        bp_prods = zeros(length(candidate_breaks), 2);
        for b_idx = 1:length(candidate_breaks)
            b = candidate_breaks(b_idx);
            prod_adj = (1 - prob_M(b,1)) * prob_M(b+1,1);
            bp_prods(b_idx, :) = [b, prod_adj];
        end
        % Sort the candidate breakpoints by descending product
        [~, sort_b] = sort(bp_prods(:,2), 'descend');
        bp_prods = bp_prods(sort_b, :);
        % Walk through the candidate breakpoints
        for b_idx = 1:size(bp_prods,1)
            b = bp_prods(b_idx, 1);
            if ~used_break(b)
                used_break(b) = true;
                selected_results = [selected_results; b, bp_prods(b_idx,2)];
                if size(selected_results,1) >= 2
                    break;
                end
            end
        end
        if size(selected_results,1) >= 2
            break;
        end
    end
    
    % Build the output from the selected results
    num_res = size(selected_results, 1);
    if num_res == 0
        % No valid result: decide from the maximum water probability
        max_p = max(prob_M(:,1));
        if max_p >= 1 - p_threshold_water ^ 0.5
            predicted_date_str = '10000101';
        else
            predicted_date_str = '30000101';
        end      
        certainty = 0;
        gregorian_bp = [];
        % Take the largest product as the second output, provided that the
        % water probability is increasing
        bp_prods = [];
        for b = 1:length(breakpoints)
            prod_adj = (1 - prob_M(b,1)) * prob_M(b+1,1);
            if prob_M(b, 1) < prob_M(b+1, 1)
                bp_prods = [bp_prods; b, prod_adj];
            end
        end     
        if size(bp_prods, 1) ~= 0
            [~, sort_b] = sort(bp_prods(:,2), 'descend');
            bp_prods = bp_prods(sort_b, :);
            b = bp_prods(1, 1);
            [~, date_str_extra] = get_gregorian_time(b, indices, jd_index);
        else
            date_str_extra = predicted_date_str;
        end
    elseif num_res == 1
        % Only one valid result: both outputs are identical
        b = selected_results(1,1);
        [gregorian_bp, predicted_date_str] = get_gregorian_time(b, indices, jd_index);
        date_str_extra = predicted_date_str;
        certainty = selected_results(1,2);
    else
        % At least two results: take the first two
        b1 = selected_results(1,1);
        [gregorian_bp, predicted_date_str] = get_gregorian_time(b1, indices, jd_index);
        certainty = selected_results(1,2);
        b2 = selected_results(2,1);
        [~, date_str_extra] = get_gregorian_time(b2, indices, jd_index);
    end


end
end

function result = compute_statistic(A)
% A: n-by-2 matrix, the two numbers in each row sum to 1
% result: returns a matrix holding the original data and the computed columns

if size(A, 2) ~= 2
    error('The input matrix must have 2 columns');
end

n = size(A, 1);

result = zeros(n, 4);
result(:, 1:2) = A;

p1 = A(:, 1);
p2 = A(:, 2);    
p1(p1 == 0) = 1e-10;
p2(p2 == 0) = 1e-10;
total = p1 + p2;
p1 = p1 ./ total;
p2 = p2 ./ total;

entropy = -(p1 .* log2(p1) + p2 .* log2(p2));
result(:, 3) = entropy;

delta_value = NaN(n, 1);
for i = 1:n-1
    delta_value(i) = p1(i+1)-p1(i);
end
result(:, 4) = delta_value;

end

function [gregorian_bp, predicted_date_str] = get_gregorian_time(breakn, indices, jd_index)
% Derive the actual date from the segment index (returns the end of the segment)
% Inputs:
%   breakn - target segment
%   indices - list of segment indices
%   jd_index - original time series
% Outputs:
%   gregorian_bp - index of the actual date
%   predicted_date_str - string representation of the actual date

gregorian_bp = indices(breakn, 2);

% Compute the midpoint as the predicted construction time
if gregorian_bp < length(jd_index)
    % Compute the midpoint between gregorian_bp and the next element
    mid_jd = (jd_index(gregorian_bp) + jd_index(gregorian_bp + 1)) / 2;
else
    % For the last element, use that element's value
    mid_jd = jd_index(gregorian_bp);
end

% Convert into a date string
mid_date = datetime(mid_jd, 'ConvertFrom', 'juliandate');
predicted_date_str = string(mid_date, 'yyyyMMdd');
end

function plot_construction_case(ID, plot_matrix, jd_index, tf, gregorian_bp, output_path, plot_index_column, predicted_date_str)
% Draw the figure for the given case
% Inputs:
%   ID - point ID
%   plot_matrix - data matrix to plot
%   jd_index - Julian date series
%   tf - breakpoint detection result
%   gregorian_bp - breakpoint corresponding to the construction (if any)
%   output_path - output path
%   plot_index_column - indicator names (cell array)
%   predicted_date_str - predicted date string
%   case_type - case type

% Decide the title from the predicted date string
if strcmp(predicted_date_str, '10000101')
    title_str = 'No construction time found; water present but no construction time';
elseif strcmp(predicted_date_str, '30000101')
    title_str = 'No construction time found; entirely non-water';
else
    % Case where a construction time was found
    gregorianDate = datetime(predicted_date_str, 'InputFormat', 'yyyyMMdd');
    title_str = sprintf('Construction time: %s', string(gregorianDate, 'yyyy-MM-dd'));
end

filename = sprintf('ID%d.jpg', ID);

% Call the generic plotting function directly
plot_water_changepoints(plot_matrix, jd_index, tf, gregorian_bp, output_path, false, title_str, filename, plot_index_column);
end

function plot_water_changepoints(index, jd_index, tf, gregorian_bp, output_path, show_dialog, title_str, file_name, index_names)
% Generic plotting function - draw the change-point analysis result of a pond
% (multi-indicator support)
% Inputs:
%   index - indicator series (a matrix with one indicator per column if there
%       are several)
%   jd_index - Julian date series (column vector)
%   tf - logical vector marking the breakpoint positions
%   gregorian_bp - position of the best construction time in index (optional)
%   output_path - output path
%   show_dialog - whether to show the dialog
%   title_str - figure title
%   file_name - output file name
%   index_names - indicator names (cell array)

if ~show_dialog
    set(groot, 'DefaultFigureVisible', 'off');
end

figure;
hold on;

% Convert the Julian dates into datetime for the x axis
dates = datetime(jd_index, 'ConvertFrom', 'juliandate');

% Determine the number of indicators
if isvector(index)
    num_indicators = 1;
    index = index(:); % make sure it is a column vector
else
    num_indicators = size(index, 2);
end

% Define the colours and line styles
colors = {'b-', 'g-', 'r-', 'c-', 'm-', 'y-', 'k-'};
line_styles = {'-', '--', ':', '-.'};

% Plot every indicator
for i = 1:num_indicators
    % Choose the colour and line style
    color_idx = mod(i-1, length(colors)) + 1;
    style_idx = mod(i-1, length(line_styles)) + 1;
    
    if num_indicators == 1
        % Single-indicator case
        line_style = 'b-';
        line_name = index_names{1};
    else
        % Multi-indicator case
        line_style = [colors{color_idx}(1) line_styles{style_idx}];
        line_name = index_names{i};
    end
    
    % Plot the indicator, using the dates for the x axis
    plot(dates, index(:, i), line_style, 'DisplayName', line_name, 'LineWidth', 1);
end

% Get all breakpoint positions
breakpoints = find(tf);

% Draw the vertical breakpoint lines
for ii = 1:length(breakpoints)
    % Compute the breakpoint midpoint
    if breakpoints(ii) < length(jd_index)
        mid_jd = floor((jd_index(breakpoints(ii)) + jd_index(breakpoints(ii) + 1)) / 2) + 0.5;
    else
        mid_jd = jd_index(breakpoints(ii));
    end
    bp_date = datetime(mid_jd, 'ConvertFrom', 'juliandate');
    line([bp_date, bp_date], ylim, 'Color', [0.5, 0.5, 0.5], ...
         'LineStyle', '--', 'LineWidth', 1, ...
         'DisplayName', sprintf('Breakpoint: %s', char(bp_date)));
end

% If a best construction time exists, mark it with a special vertical line
if ~isempty(gregorian_bp)
    % Compute the construction-time midpoint
    if gregorian_bp < length(jd_index)
        mid_jd = floor((jd_index(gregorian_bp) + jd_index(gregorian_bp + 1)) / 2) + 0.5;
    else
        mid_jd = jd_index(gregorian_bp);
    end
    gregorianDate = datetime(mid_jd, 'ConvertFrom', 'juliandate');
    line([gregorianDate, gregorianDate], ylim, 'Color', 'r', ...
         'LineStyle', '-', 'LineWidth', 2, ...
         'DisplayName', sprintf('Construction time: %s', char(gregorianDate)));
end

set(gcf, 'Position', [10, 10, 950, 400]);
ylim([-1, 1])
xlabel('Date');
ylabel('Indicator value');
legend('Location', 'best');
title(title_str);

% Set the date format of the x axis
datetick('x', 'yyyy-mm', 'keeplimits');

% Make sure the output directory exists
if ~exist(output_path, 'dir')
    mkdir(output_path);
end

% Save the figure
name = fullfile(output_path, file_name);
exportgraphics(gcf, name);

if ~show_dialog
    close(gcf);
    set(groot, 'DefaultFigureVisible', 'on');
end

end

function output = ensure_cell(input)
% Make sure the input is converted into a cell array
if ischar(input)
    output = {input};
elseif isstring(input)
    output = cellstr(input);
elseif iscell(input)
    output = input;
else
    error('The input type must be char, string, or cell array');
end
end

function [index, jd_index] = extract_id_data3(combined_table, ID, id_column, index_column, date_column)
% Extract the data of the given ID point and sort it
% Inputs:
%   combined_table - table combining all input files
%   ID - point ID
%   id_column - field name of the ID column
%   index_column - field name(s) of the indicator(s) to analyse (a single
%       string or a string array)
%   date_column - field name of the date column
% Outputs:
%   index - sorted indicator values (a matrix if index_column is an array)
%   jd_index - sorted Julian dates

% Extract the data of this ID point
id_mask = combined_table.(id_column) == ID;
id_table = combined_table(id_mask, :);

% Check the type of index_column and handle it
if ischar(index_column) || (isstring(index_column) && isscalar(index_column))
    % Single string
    index_columns = {char(index_column)};
else
    % String array
    index_columns = cellstr(index_column);
end

% Extract the indicator values and the dates
num_columns = length(index_columns);
num_rows = height(id_table);
index_data = zeros(num_rows, num_columns);

for j = 1:num_columns
    index_data(:, j) = id_table.(index_columns{j});
end

dates = id_table.(date_column);

% Convert the dates into Julian dates
jd_index = zeros(length(dates), 1);
for i = 1:length(dates)    
    jd_index(i) = juliandate(dates(i)); 
end

% Sort in ascending order of the Julian date 
[jd_index, sort_idx] = sort(jd_index);
index = index_data(sort_idx, :);

% If the original input was a single string, return a column vector
if num_columns == 1
    index = index(:);
end

end

function save_predict_to_csv(ID, indices, jd_index, prob_M, output_path, certainty)
% Write the start/end dates and probabilities of every time segment to a CSV file
% Inputs:
%   ID - point ID
%   indices - index ranges of the time segments (one row per segment, first
%       column = start index, second column = end index)
%   jd_index - Julian date series
%   prob_M - data of every time segment
%   output_path - output path
%   certainty - breakpoint certainty

% Make sure the output directory exists
if ~exist(output_path, 'dir')
    mkdir(output_path);
end

% Build the table
num_segments = size(indices, 1);
start_dates = cell(num_segments, 1);
end_dates = cell(num_segments, 1);

% Convert the indices into date strings
for i = 1:num_segments
    start_jd = jd_index(indices(i, 1));
    end_jd = jd_index(indices(i, 2));
    
    start_date = datetime(start_jd, 'ConvertFrom', 'juliandate');
    end_date = datetime(end_jd, 'ConvertFrom', 'juliandate');
    
    start_dates{i} = string(start_date, 'yyyy-MM-dd');
    end_dates{i} = string(end_date, 'yyyy-MM-dd');
end

% Create the table
attr_name = {'Start', 'End', 'water', 'nonwater', 'entropy', 'water_delta', 'certainty'};
T = table(start_dates, end_dates, prob_M(:, 1), prob_M(:, 2), prob_M(:, 3), prob_M(:, 4), certainty, 'VariableNames', attr_name);

% Save as a CSV file
filename = sprintf('ID%d.csv', ID);
filepath = fullfile(output_path, filename);
writetable(T, filepath);

%fprintf('Per-segment probabilities saved to: %s\n', filepath);

end

function [indices, prob_M, breakpoints, tf, certainty] = load_predict_from_csv(ID, jd_index, output_path)
% Read the CSV file and restore indices, certainty and prob_M, and also
% restore breakpoints and tf
% Inputs:
%   ID - point ID
%   jd_index - Julian date series (the same as the one used when saving)
%   output_path - data file path
% Outputs:
%   indices - index ranges of the time segments (one row per segment, first
%       column = start index, second column = end index)
%   prob_M - data of every time segment
%   breakpoints - original breakpoint indices
%   tf - logical vector, true at the breakpoints
%   certainty - breakpoint certainty

% Build the file name
filename = sprintf('ID%d.csv', ID);
filepath = fullfile(output_path, filename);

% Check that the file exists
if ~exist(filepath, 'file')
    error('File does not exist: %s', filepath);
end

% Read the CSV file
T = readtable(filepath);

% Get the number of data rows
num_segments = height(T);

% Initialise the indices matrix
indices = zeros(num_segments, 2);

% Convert the date strings into indices
for i = 1:num_segments
    % Read the start and end date strings
    start_date_str = T.Start(i);
    end_date_str = T.End(i);
    
    % Convert the date strings into datetime objects
    start_date = datetime(start_date_str, 'InputFormat', 'yyyy-MM-dd');
    end_date = datetime(end_date_str, 'InputFormat', 'yyyy-MM-dd');
    
    % Convert the datetime into Julian dates
    start_jd = juliandate(start_date);
    end_jd = juliandate(end_date);
    
    % Find the corresponding indices in jd_index
    [~, start_idx] = min(abs(jd_index - start_jd));
    [~, end_idx] = min(abs(jd_index - end_jd));
    
    % Store the indices
    indices(i, 1) = start_idx;
    indices(i, 2) = end_idx;
end

% Extract the prob_M data (5 columns)
prob_M = [T.water, T.nonwater];
certainty = T.certainty;

% Restore breakpoints from indices
% Rule: breakpoints are the end index of every segment except the last one
if num_segments > 1
    breakpoints = indices(1:end-1, 2);  % end index of all segments except the last
else
    breakpoints = [];  % if there is only one segment, there is no breakpoint
end

% Build tf from breakpoints
tf = false(1, length(jd_index));
tf(breakpoints) = true;

%fprintf('Data loaded from %s\n', filepath);
%fprintf('Loaded %d time segments\n', num_segments);
%fprintf('Restored %d breakpoints\n', length(breakpoints));

end
