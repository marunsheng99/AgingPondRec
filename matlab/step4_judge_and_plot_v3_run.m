% ============================================================
% step4_judge_plot_run.m
% Main script: interpret the inference results and draw the figures
% (wraps step4_judge_and_plot)
% Usage:
%   1. Edit the parameter section below
%   2. Run this script directly
% Note: Step 3 must be run first to produce the prediction results
% ============================================================

%% Clear the environment
%clear;  % clear the workspace variables
%clc;    % clear the command window
%close all;  % close all figure windows

%% Parameter settings
% Adjust the following parameters to your data:

% 1. Input data path (raw time-series data; a folder or a single file)
input_data_path = 'path\to\dataset';

% 3. Working path
work_path = 'output\path';

% 4. Data column names (change them if they differ from the defaults)
id_column_name = 'Id';        % ID column field name
plot_index_column = {'NDWI', 'MNDWI'};    % indicator column field names used for plotting
date_column_name = 'date';    % date column field name

% 5. Threshold parameters
delta_threshold = 0.35;         

step4_process(input_data_path, work_path, id_column_name, plot_index_column, date_column_name, delta_threshold);

%% Main function
function step4_process(input_data_path, work_path, id_column_name, plot_index_column, date_column_name, delta_threshold)
% Show the parameter information
fprintf('\n========== Step 4 parameters ==========\n');
fprintf('Input data: %s\n', input_data_path);
fprintf('Output path: %s\n', work_path);
fprintf('ID column: %s\n', id_column_name);
fprintf('Plot indicators: %s\n', strjoin(plot_index_column, ', '));
fprintf('Date column: %s\n', date_column_name);
fprintf('Change threshold (delta_threshold): %.2f\n', delta_threshold);
fprintf('==============================\n\n');

% Save the parameter record to a text file
param_record_path = fullfile(work_path, 'step4_run_parameters.log');
fprintf('Saving the parameter record to: %s\n', param_record_path);

try
    fid = fopen(param_record_path, 'w', 'n', 'UTF-8');
    
    % Write the parameter information
    fprintf(fid, 'Input data: %s\n', input_data_path);
    fprintf(fid, 'Output path: %s\n', work_path);
    fprintf(fid, 'ID column: %s\n', id_column_name);
    fprintf(fid, 'Plot indicators: %s\n', strjoin(plot_index_column, ', '));
    fprintf(fid, 'Date column: %s\n', date_column_name);
    fprintf(fid, 'Change threshold: %.4f\n', delta_threshold);
    fprintf(fid, 'Run time: %s\n', datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss'));
    
    fclose(fid);
    fprintf('Parameter record saved successfully!\n\n');
    
catch ME
    fprintf('Warning: could not save the parameter record file!\n');
    fprintf('Error message: %s\n', ME.message);
    fprintf('Continuing with the judgement and plotting...\n\n');
end

% ==================== Step 4: judgement and plotting ====================
fprintf('Starting the Step 4 judgement and plotting...\n');
start_time = datetime('now');

try
    % Call step4_judge_and_plot_v3 to run the judgement and plotting
    step4_judge_and_plot_v3(input_data_path, work_path, ...
        id_column_name, plot_index_column, date_column_name, delta_threshold);
    
    fprintf('Step 4 judgement and plotting finished!\n');
    
catch ME
    fprintf('An error occurred during the Step 4 judgement and plotting!\n');
    fprintf('Error message: %s\n', ME.message);
    fprintf('Error location: %s (line %d)\n', ME.stack(1).name, ME.stack(1).line);
    
    % Try to show more error information
    if length(ME.stack) > 1
        fprintf('Call stack:\n');
        for i = 1:min(3, length(ME.stack))
            fprintf('  %s (line %d)\n', ME.stack(i).name, ME.stack(i).line);
        end
    end
    
    error('An error occurred during the Step 4 judgement and plotting!');
end

% Compute the run time
end_time = datetime('now');
elapsed_time = end_time - start_time;

% Closing message
fprintf('\n========== Step 4 finished ==========\n');
fprintf('Run time: %s\n', char(elapsed_time));
fprintf('Start time: %s\n', char(start_time));
fprintf('End time: %s\n', char(end_time));
fprintf('Results saved in: %s\n', work_path);
fprintf('Parameter record: %s\n', param_record_path);
fprintf('\n');
end


