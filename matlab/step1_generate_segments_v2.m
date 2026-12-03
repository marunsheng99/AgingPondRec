function output_root_change = step1_generate_segments_v2(input_folder, output_root, id_column, index_columns, date_column)
% STEP1: read the input data and generate a large number of data segments for
% manual visual interpretation
% 
% Inputs:
%   input_folder - path of the folder holding the input data
%   output_root - path of the output root directory
%   id_column - field name of the ID column
%   index_columns - field names of the indicators (string array or cell array,
%       e.g. {'ndwi', 'ndvi'})
%   date_column - field name of the date column
% Output:
%   output_root_change: output path, suffixed with the indicator names

% Set the default arguments
if nargin < 5
    date_column = 'date';
    if nargin < 4
        index_columns = {'ndwi'};  % by default only ndwi is processed
        if nargin < 3
            id_column = 'ID';
            if nargin < 2
                output_root = './output';
                if nargin < 1
                    input_folder = './input';
                end
            end
        end
    end
end

% Make sure index_columns is a cell array
if ischar(index_columns)
    index_columns = {index_columns};
end


output_root_name = strjoin(index_columns, '_');
output_root_change = fullfile(output_root, output_root_name);

fprintf('Input folder: %s\n', input_folder);
fprintf('Output root directory: %s\n', output_root_change);
fprintf('ID column: %s\n', id_column);
fprintf('Indicator columns: ');
for i = 1:length(index_columns)
    fprintf('%s ', index_columns{i});
end
fprintf('\n');
fprintf('Date column: %s\n', date_column);

% Create the output directory structure
create_output_directories(output_root_change);

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%%%%%%%%%% step 1: read the input data and generate a large number of data
%%%%%%%%%% segments for manual visual interpretation

% Process every data file (Water and Land are no longer distinguished)
data_files = dir(fullfile(input_folder, '*.csv'));
fprintf('Found %d data files\n', length(data_files));

for i = 1:length(data_files)
    tmp = fullfile(input_folder, data_files(i).name);
    process_data_file3(tmp, output_root_change, id_column, index_columns, date_column);
end

fprintf('Processing finished!\n');

end

function create_output_directories(output_root)
% Create the output directory structure

if ~exist(output_root, 'dir')
    mkdir(output_root);
end

fprintf('Output directory created\n');
end

function process_data_file3(filename, output_root, id_column, index_columns, date_column)
% Generic function that processes one data file
% Inputs:
%   filename - file name
%   output_root - output root directory
%   id_column - field name of the ID column
%   index_columns - field names of the indicator columns (cell array)
%   date_column - field name of the date column

fprintf('Processing file: %s\n', filename);

try
    % Read the table
    y = readtable(filename);
    
    % Read the data by field name
    ID_all = y.(id_column);
    
    % Loop over every ID point
    unique_ids = unique(ID_all);
    for i = 1:length(unique_ids)
        ID = unique_ids(i);
        % Extract all rows belonging to this ID
        sub_table = y(ID_all == ID, :);
        process_single_id2(ID, sub_table, output_root, index_columns, date_column);
    end
    
    close all
    fprintf('Finished file: %s\n', filename);
    
catch ME
    fprintf('Error while processing file %s: %s\n', filename, ME.message);
    rethrow(ME);
end

end

function process_single_id2(ID, sub_table, output_dir, index_columns, date_column)
% Process the data of a single ID point
% Inputs:
%   ID - point ID
%   sub_table - data sub-table belonging to this ID
%   output_dir - output directory
%   index_columns - field names of the indicator columns (cell array)
%   date_column - field name of the date column

% === Change 1: drop the .geo field (if present) ===
if any(strcmp('geo', sub_table.Properties.VariableNames))
    sub_table.geo = [];  % drop the .geo field
end

% === Change 2: sort by date ===
[~, sort_idx] = sort(sub_table.(date_column));
sub_table = sub_table(sort_idx, :);

% Extract the data of all indicator columns
index_data = zeros(height(sub_table), length(index_columns));
for i = 1:length(index_columns)
    index_data(:, i) = sub_table.(index_columns{i});
end

% Extract the dates
date_values = sub_table.(date_column);

% Convert the dates into Julian dates
jd_index = zeros(length(date_values), 1);
for i = 1:length(date_values)
    jd_index(i) = juliandate(date_values(i));
end

min_gap_between = 365;

% Detect breakpoints
[breakpoints, tf] = detect_breakpoints_mintime(index_data, jd_index, 'findchangepts', min_gap_between);

% Visualise the breakpoint detection result (if there are breakpoints)
if ~isempty(breakpoints)
    visualize_breakpoints2(jd_index, index_data, tf, ID, output_dir, index_columns, false);
end

% Handle the segmented data
if isempty(breakpoints)
    % No breakpoint: the whole series forms a single segment
    save_segment_data2(jd_index, index_data, ID, 1, output_dir, sub_table, index_columns);
else
    % Breakpoints found: split the series
    np = length(breakpoints);
    [segments, indices] = split_sequence_by_breakpoints(index_data, breakpoints);
    
    for n = 1:np + 1
        segment_data = cell2mat(segments(n));
        segment_dates = jd_index(indices(n, 1):indices(n, 2));
        % Extract the original data rows belonging to this segment
        segment_rows = sub_table(indices(n, 1):indices(n, 2), :);
        save_segment_data2(segment_dates, segment_data, ID, n, output_dir, segment_rows, index_columns);
    end
end

end

function visualize_breakpoints2(dates, data, tf, ID, output_dir, index_columns, show_plot)
% Visualise the breakpoint detection result - one figure is saved per indicator
% Inputs:
%   dates - date array
%   data - multi-indicator data matrix, one indicator per column
%   tf - breakpoint flags
%   ID - data ID
%   output_dir - output directory
%   index_columns - array of indicator names
%   show_plot - whether to show the figure window

% Default value of show_plot
if nargin < 7
    show_plot = true;
end

% Get the breakpoint positions
breakpoint_indices = find(tf);

% Plot and save one figure per indicator
for i = 1:size(data, 2)
    % Create the figure
    if show_plot
        figure;
    else
        % Create an invisible figure
        figure('Visible', 'off');
    end
    

    % Plot the time series of the current indicator
    tmp = clamp_values(data(:, i), [-1, 1]);
    plot(dates, tmp, 'b-', 'LineWidth', 1.5, 'DisplayName', index_columns{i});
    hold on;
    
    % Draw the vertical breakpoint lines
    for j = 1:length(breakpoint_indices)
        x_pos = dates(breakpoint_indices(j));
        h_break = plot([x_pos, x_pos], ylim, 'r--', 'LineWidth', 1.5);
        % Add a legend entry only for the first breakpoint
        if j == 1
            set(h_break, 'DisplayName', 'Breakpoint');
        else
            h_break.Annotation.LegendInformation.IconDisplayStyle = 'off';
        end
    end

    set(gcf, 'Position', [10, 10, 950, 400]);
    ylim([-1, 1])
    
    % Format the date axis
    start_date = datetime(min(dates), 'ConvertFrom', 'juliandate');
    end_date = datetime(max(dates), 'ConvertFrom', 'juliandate');
    
    % Use years as the x-axis ticks
    start_year = year(start_date);
    end_year = year(end_date);
    year_ticks = [];
    year_labels = {};
    
    for yr = start_year:end_year
        year_date = datetime(yr, 1, 1);
        year_jd = juliandate(year_date);
        if year_jd >= min(dates) && year_jd <= max(dates)
            year_ticks = [year_ticks, year_jd];
            year_labels{end+1} = datestr(year_date, 'yyyy');
        end
    end
    
    xticks(year_ticks);
    xticklabels(year_labels);
    xtickangle(45);
    
    xlabel('Date');
    ylabel('Index value');
    title(sprintf('Data - ID %d - %s - breakpoint detection', ID, index_columns{i}));
    
    % Add the legend
    legend('Location', 'best');
    
    % Build the file name
    name = sprintf('changepoints_ID%d_%s.jpg', ID, index_columns{i});
    exportgraphics(gcf, fullfile(output_dir, name), 'Resolution', 300);
    
    close(gcf);
end

end

function save_segment_data2(dates, data, ID, segment_num, output_dir, segment_rows, index_columns)
% Save the segment data
% Inputs:
%   dates - date array
%   data - data to be saved (including all indicator columns)
%   ID - point ID
%   segment_num - segment number
%   output_dir - output directory
%   segment_rows - original data rows belonging to this segment (all fields)
%   index_columns - array of indicator names

% Build the base file name
base_name = sprintf('ID%d_Seg%d', ID, segment_num);

% Draw and save a separate figure for each indicator with the new function
plot_and_save_each_index(dates, data, [min(dates), max(dates)], [-1, 1], index_columns, false, output_dir, base_name);

% Save the complete original data as a CSV file
csv_name = fullfile(output_dir, [base_name, '.csv']);
writetable(segment_rows, csv_name);

close(gcf);

end

function plot_and_save_each_index(jd_data, y_data, x_limits, y_limits, index_columns, show_plot, output_dir, base_name)
% Plot and save one figure per indicator
% Inputs:
%   jd_data - Julian-date data
%   y_data - y-axis data matrix, one indicator per column
%   x_limits - x-axis range [x_min, x_max]
%   y_limits - y-axis range [y_min, y_max]
%   index_columns - array of indicator names
%   show_plot - whether to show the plot window (true/false)
%   output_dir - output directory
%   base_name - base file name (without extension)

% Default value of show_plot
if nargin < 6
    show_plot = true;
end

% Loop over every indicator
for i = 1:length(index_columns)
    % Extract the data of the current indicator
    current_y_data = y_data(:, i);
    current_index_name = index_columns{i};
    
    % Plot the current indicator with plot_fixed_axis_with_dates2
    % Note: only the y-data of this single indicator is passed in, together with
    % a cell array holding only its name
    plot_fixed_axis_with_dates2(jd_data, current_y_data, x_limits, y_limits, {current_index_name}, show_plot);
    
    % Build the file name of the current indicator
    img_base_name = [base_name, '_', current_index_name];
    
    img_name = fullfile(output_dir, [img_base_name, '.jpg']);
    
    % Save the figure
    exportgraphics(gcf, img_name, 'Resolution', 300);
    
    % Close the figure
    close(gcf);
end
end

function plot_fixed_axis_with_dates2(jd_data, y_data, x_limits, y_limits, index_columns, show_plot)
    % Plot with fixed x/y ranges, label the x axis with the start and end
    % calendar dates; supports multiple indicators
    % Inputs:
    %   jd_data - Julian-date data
    %   y_data - y-axis data matrix, one indicator per column
    %   x_limits - x-axis range [x_min, x_max]
    %   y_limits - y-axis range [y_min, y_max]
    %   index_columns - array of indicator names
    %   show_plot - whether to show the plot window (true/false), default true
    
    % Default value of show_plot
    if nargin < 6
        show_plot = true;
    end
    
    % Create the figure - visible or not depending on show_plot
    if show_plot
        figure('Position', [100, 100, 1000, 600]);
    else
        figure('Position', [100, 100, 1000, 600], 'Visible', 'off');
    end
    
    % Get the colour map
    colors = lines(size(y_data, 2));
    
    % Plot the data of every indicator
    hold on;
    h = zeros(1, size(y_data, 2));
    for i = 1:size(y_data, 2)
        % Clamp the few values that fall outside the plotting range
        tmp = clamp_values(y_data(:, i), y_limits);
        % Draw the line
        h(i) = plot(jd_data, tmp, '-', 'Color', colors(i, :), 'LineWidth', 2, 'DisplayName', index_columns{i});
        % Draw the data points
        plot(jd_data, tmp, 'o', 'Color', colors(i, :), 'MarkerSize', 6, 'MarkerFaceColor', colors(i, :), 'HandleVisibility', 'off');
    end
    
    % Set the fixed axis ranges
    xlim(x_limits);
    ylim(y_limits);
    
    % Convert the start and end Julian dates into calendar dates
    start_date = datetime(x_limits(1), 'ConvertFrom', 'juliandate');
    end_date = datetime(x_limits(2), 'ConvertFrom', 'juliandate');
    
    % Generate the tick of every year
    start_year = year(start_date);
    end_year = year(end_date);
    
    % Build the yearly ticks
    year_ticks = [];
    year_labels = {};
    
    for yr = start_year:end_year
        % Use 1 January of each year as the tick position
        year_date = datetime(yr, 1, 1);
        year_jd = juliandate(year_date);
        
        % Keep only ticks inside the x-axis range
        if year_jd >= x_limits(1) && year_jd <= x_limits(2)
            year_ticks = [year_ticks, year_jd];
            year_labels{end+1} = datestr(year_date, 'yyyy');
        end
    end
    
    % Set the x-axis ticks
    xticks(year_ticks);
    xticklabels(year_labels);
    
    % Rotate the x-axis labels to avoid overlap
    ax = gca;
    ax.XTickLabelRotation = 45;
    
    % Add the labels and the title
    xlabel('Date', 'FontSize', 12, 'FontWeight', 'bold');
    ylabel('Index value', 'FontSize', 12, 'FontWeight', 'bold');
    title('Time series with fixed axis ranges', 'FontSize', 14, 'FontWeight', 'bold');
    
    % Add the legend
    legend(h, 'Location', 'best');
    
    grid on;
    
    % Move the range information outside the axes (top right, outside the axes)
    range_text = sprintf('X range: %s to %s\nY range: %.2f to %.2f', ...
                        datestr(start_date, 'yyyy-mm-dd'), ...
                        datestr(end_date, 'yyyy-mm-dd'), ...
                        y_limits(1), y_limits(2));
    
    % Use a position relative to the figure instead of inside the axes
    annotation('textbox', [0.07, 0.9, 0.3, 0.1], 'String', range_text, ...
               'FitBoxToText', 'on', 'BackgroundColor', 'none', ...
               'FontSize', 10, 'EdgeColor', 'black', 'FontWeight', 'bold', ...
               'VerticalAlignment', 'top', 'HorizontalAlignment', 'right');
    
    % Add vertical lines and labels at the start and end points
    plot([x_limits(1), x_limits(1)], ylim, 'k--', 'LineWidth', 1, 'HandleVisibility', 'off');
    plot([x_limits(2), x_limits(2)], ylim, 'k--', 'LineWidth', 1, 'HandleVisibility', 'off');
    
    text(x_limits(1), y_limits(1) - (y_limits(2)-y_limits(1))*0.05, ...
         'Start', 'HorizontalAlignment', 'center', 'FontWeight', 'bold');
    text(x_limits(2), y_limits(1) - (y_limits(2)-y_limits(1))*0.05, ...
         'End', 'HorizontalAlignment', 'center', 'FontWeight', 'bold');
end
