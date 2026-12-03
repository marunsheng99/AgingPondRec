function step3_predict_with_RF_v4(mRF, data_path, output_path, id_column, segment_index_column, predict_index_column, date_column)
% STEP3: predict on the input data (multi-indicator input supported)
% Inputs:
%   mRF - random-forest model trained in step 2
%   data_path - folder holding .csv files, or the path of a single .csv file
%   output_path - path of the output figures (default: current directory)
%   id_column - field name of the ID column (default 'ID')
%   segment_index_column - indicator column(s) used for breakpoint detection;
%       a single string or a string array (default 'NDWI')
%   predict_index_column - indicator column(s) used by the model; a single
%       string or a string array (default: segment_index_column)
%   date_column - field name of the date column (default 'Date')

% Set the default arguments
if nargin < 2 || isempty(data_path)
    data_path = '.';  % default: current directory
end

if nargin < 3 || isempty(output_path)
    output_path = '.';  % default: write to the current directory
end

if nargin < 4 || isempty(id_column)
    id_column = 'ID';  % default ID column field name
end

if nargin < 5 || isempty(segment_index_column)
    segment_index_column = 'NDWI';  % default breakpoint-detection indicator column
end

if nargin < 6 || isempty(predict_index_column)
    predict_index_column = segment_index_column;  % by default the breakpoint indicator is also used for inference
end

if nargin < 7 || isempty(date_column)
    date_column = 'Date';  % default date column field name
end

% Make sure the column-name arguments are cell arrays
segment_index_column = ensure_cell(segment_index_column);
predict_index_column = ensure_cell(predict_index_column);

% Collect all indicator column names that are needed (union)
all_index_columns = unique([segment_index_column, predict_index_column]);
fprintf('All indicators used: %s\n', strjoin(all_index_columns, ', '));

% Record the number of indicators used by each step
num_segment_indicators = length(segment_index_column);
num_predict_indicators = length(predict_index_column);

fprintf('Breakpoint detection uses %d indicators: %s\n', num_segment_indicators, strjoin(segment_index_column, ', '));
fprintf('Model inference uses %d indicators: %s\n', num_predict_indicators, strjoin(predict_index_column, ', '));

% Minimum breakpoint spacing
min_gap_between = 365;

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

%%%%%%%%%% Get the file list (single file or folder supported)
if isfolder(data_path)
    csv_files = dir(fullfile(data_path, '*.csv'));
    if isempty(csv_files)
        error('No .csv file found under the given path: %s', data_path);
    end
    % Sort by file name so that the processing order is consistent
    file_names = {csv_files.name};
    [~, sorted_idx] = sort(file_names);
    csv_files = csv_files(sorted_idx);
elseif isfile(data_path)
    % Single file
    [file_folder, file_name, ext] = fileparts(data_path);
    csv_files = struct('name', {[file_name, ext]}, 'folder', {file_folder});
else
    error('The given path does not exist: %s', data_path);
end

%%%%%%%%%% Process file by file
for k = 1:length(csv_files)
    if isKey(completed_set, csv_files(k).name)
        fprintf('File %s already processed, skipping.\n', csv_files(k).name);
        continue;
    end
    file_path = fullfile(csv_files(k).folder, csv_files(k).name);
    fprintf('Processing file: %s\n', csv_files(k).name);
    
    % Read the current file
    current_table = readtable(file_path);
    fprintf('Loaded %d data points from this file\n', height(current_table));
    
    % Get all IDs appearing in the current file
    file_ids = unique(current_table.(id_column));
    
    % Process every ID
    for idx_id = 1:length(file_ids)
        ID = file_ids(idx_id);
        % fprintf('Processing ID: %d\n', ID);  % uncomment if needed
        
        % Extract all indicator data of this ID point (from the current table)
        [index_matrix_all, jd_index] = extract_id_data_from_table(current_table, ID, id_column, all_index_columns, date_column);
        
        % Trim the indicator matrix according to the needs of each step
        segment_matrix = extract_columns_by_names(index_matrix_all, all_index_columns, segment_index_column);
        predict_matrix = extract_columns_by_names(index_matrix_all, all_index_columns, predict_index_column);
        
        % Detect breakpoints with the breakpoint indicators, writing a log
        tmp = fullfile(output_path, csv_files(k).name);
        if ~exist(tmp, 'dir')
            mkdir(tmp);
        end        
        filename = sprintf('ID%d_bp.txt', ID);
        tmp = fullfile(tmp, filename);
        [breakpoints, ~] = detect_breakpoints_mintime(segment_matrix, jd_index, 'findchangepts', min_gap_between, tmp);
        
        if isempty(breakpoints)  % no breakpoint detected
            % Case 1: no breakpoint found
            % Predict with the whole series as a single segment
            segments = {predict_matrix};  % a single segment
            indices = [1, length(jd_index)];  % index range of the whole series
            
            % Predict the class of the whole series
            [prob_M, ~, certainty, feature_res] = predict_segments_multiple_indicators(mRF, segments, indices, jd_index, 0, num_predict_indicators);
        else
            % Split the series (using the breakpoint indicators)
            np = length(breakpoints);
            [segments, indices] = split_sequence_by_breakpoints(predict_matrix, breakpoints);
            
            % Predict the class of every time segment (using the inference indicators)
            [prob_M, ~, certainty, feature_res] = predict_segments_multiple_indicators(mRF, segments, indices, jd_index, np, num_predict_indicators);
        end
        
        % Save the per-segment probabilities to CSV
        tmp = fullfile(output_path, csv_files(k).name);
        save_predict_to_csv(ID, indices, jd_index, prob_M, tmp, certainty);
        save_predict_to_csv2(ID, tmp, feature_res, predict_index_column, indices, jd_index);
    end

    % All IDs of the current file are done; append the file name to the progress file
    fid = fopen(progress_file, 'a');
    fprintf(fid, '%s\n', csv_files(k).name);
    fclose(fid);
    % Also update the set so that this file is not processed again (it will not
    % reappear anyway)
    completed_set(csv_files(k).name) = 1;

end

close all

end

% ==================== Helper functions ====================

function [index, jd_index] = extract_id_data_from_table(input_table, ID, id_column, index_column, date_column)
% Extract the data of the given ID point from the table and sort it
% Inputs:
%   input_table - table corresponding to the current file
%   ID - point ID
%   id_column - field name of the ID column
%   index_column - field name(s) of the indicator(s) to analyse (a single
%       string or a string array)
%   date_column - field name of the date column
% Outputs:
%   index - sorted indicator values (a matrix if index_column is an array)
%   jd_index - sorted Julian dates

% Extract the data of this ID point
id_mask = input_table.(id_column) == ID;
id_table = input_table(id_mask, :);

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

function result = calculate_certainty(prob1, prob2)
% Compute the certainty of two consecutive time points with the random forest
% Inputs:
%   prob1 - water probability of the earlier segment
%   prob2 - water probability of the later segment
% Output:
%   result - the computed value


% i.e. the probability that the earlier segment is non-water and the later one is water
result = (1 - prob1) * prob2;

end

function [prob_M, predict_label, certainty_res, feature_res] = predict_segments_multiple_indicators(mRF, segments, indices, jd_date, np, num_indicators)
% Predict the class of every time segment (multi-indicator support)
% Inputs:
%   mRF - random-forest model
%   segments - segmented time series (each element is a multi-column matrix)
%   indices - index ranges of the time segments
%   jd_date - Julian dates
%   np - number of breakpoints
%   num_indicators - number of indicators
% Outputs:
%   prob_M - probability matrix per time segment
%   predict_label - predicted labels
%   certainty_res - certainty computed at every breakpoint
%   feature_res - features of every time segment

prob_M = zeros(np + 1, 2); % stores the probability of each segment: water; land
predict_label = zeros(np + 1, 1); % stores 1 or 2
certainty_res = zeros(np, 1);
prob_previous = 0;
n_features_per_indicator = harmonic_LSE_estimation_water(0, 0, 'features');
feature_res = zeros(np + 1, n_features_per_indicator * num_indicators);

for n = 1:np + 1
    % Extract the multi-indicator data of the current segment
    segment_data = cell2mat(segments(n));  % multi-indicator matrix, one indicator per column
    segment_dates = jd_date(indices(n, 1):indices(n, 2));  % dates, Julian day
    
    % Compute the sine-fit parameters of every indicator
    predict_features = [];
    
    for idx = 1:num_indicators
        % Extract the data of the current indicator
        indicator_data = segment_data(:, idx);
        
        % Call harmonic_LSE_estimation_water to fit and get 4 parameters
        indicator_params = harmonic_LSE_estimation_water(segment_dates, indicator_data);
        
        % Append the parameters to the feature vector
        predict_features = [predict_features, indicator_params];
    end
    
    % predict_features now holds (x * num_indicators) parameters
    % Predict with the random-forest model
    [yhatN, scoreN, ~] = predict(mRF, predict_features);
    
    prob_M(n, :) = scoreN;
    predict_label(n) = str2double(yhatN);
    feature_res(n, :) = predict_features;
    
    % Compute the certainty
    if n > 1
        certainty_current = calculate_certainty(prob_previous, scoreN(1));
        certainty_res(n - 1, 1) = certainty_current;
    end
    prob_previous = scoreN(1);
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
%   certainty - computed certainty values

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
attr_name = {'Start', 'End', 'water', 'nonwater', 'certainty'};
certainty_table = zeros(num_segments, 1);
certainty_table(1:num_segments - 1,:) = certainty;
T = table(start_dates, end_dates, prob_M(:, 1), prob_M(:, 2), certainty_table, 'VariableNames', attr_name);

% Save as a CSV file
filename = sprintf('ID%d.csv', ID);
filepath = fullfile(output_path, filename);
writetable(T, filepath);

%fprintf('Per-segment probabilities saved to: %s\n', filepath);

end

function save_predict_to_csv2(ID, output_path, feature_res, predict_index_column, indices, jd_index)
% Write the features of every time segment to a CSV file
% Inputs:
%   ID - point ID
%   output_path - output path
%   feature_res - features of every time segment
%   predict_index_column - indicator column names
%   indices - index ranges of the time segments (one row per segment, first
%       column = start index, second column = end index)
%   jd_index - Julian date series

% Make sure the output directory exists
if ~exist(output_path, 'dir')
    mkdir(output_path);
end

feature_name = harmonic_LSE_estimation_water(0, 0, 'name');

% Build the grid of indices
[i1, i2] = meshgrid(1:numel(predict_index_column), 1:numel(feature_name));
% Transpose so that the order is preserved (C1 first, then C2)
i1 = i1(:); i2 = i2(:);
% Concatenate the strings with cellfun
feature_name_column = cellfun(@(x,y) [x '_' y], predict_index_column(i1), feature_name(i2), 'UniformOutput', false);

% Append the output date parameters
feature_name_column = ['Start', 'End', feature_name_column];
num_segments = size(indices, 1);
feature_res_out = zeros(num_segments,length(feature_name_column));
feature_res_out(:,3:length(feature_name_column)) = feature_res;
for n = 1:num_segments
    segment_dates = jd_index(indices(n, 1):indices(n, 2));  % dates, Julian day
    date_param = harmonic_LSE_estimation_water(segment_dates, 0, 'date_param');
    feature_res_out(n,1:2) = date_param;
end

% Save as a CSV file
filename = sprintf('ID%d_features.csv', ID);
filepath = fullfile(output_path, filename);
T = array2table(feature_res_out, 'VariableNames', feature_name_column);
writetable(T, filepath);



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

function extracted_matrix = extract_columns_by_names(full_matrix, all_column_names, target_column_names)
% Extract the requested columns from the full matrix by column name
% Inputs:
%   full_matrix - full indicator matrix
%   all_column_names - column names of the full matrix (cell array)
%   target_column_names - column names to extract (cell array)
% Output:
%   extracted_matrix - the extracted matrix

% Find the indices of the target columns in the full matrix
[~, col_indices] = ismember(target_column_names, all_column_names);

% Check that all target columns were found
if any(col_indices == 0)
    missing_cols = target_column_names(col_indices == 0);
    error('The following column names do not exist in the full matrix: %s', strjoin(missing_cols, ', '));
end

% Extract the requested columns
extracted_matrix = full_matrix(:, col_indices);
end
