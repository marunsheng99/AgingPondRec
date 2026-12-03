% ============================================================
% step3_predict_with_RF_v3_run.m
% Main script: load the random-forest model and run the prediction
% (wraps step3_predict_with_RF_v3)
% Usage:
%   1. Edit the parameter section below
%   2. Run this script directly
% ============================================================

%% Clear the environment
clear;  % clear the workspace variables
clc;    % clear the command window
close all;  % close all figure windows

%% Parameter settings

model_file_path = 'model.mat';
input_data_path = 'path\to\dataset';
output_path = 'output\path';

% Related parameters
id_column_name = 'Id';        % ID column field name
% Indicator column field names used for breakpoint detection
segment_index_column = {'NDWI', 'MNDWI', 'AWEI'};
% Indicator column field names used by the model
predict_index_column = {'NDWI', 'MNDWI', 'AWEI'}; 
predict_index_column = {'NDWI', 'MNDWI'}; 
date_column_name = 'date';    % date column field name

step3_process(output_path, model_file_path, input_data_path, id_column_name, segment_index_column, predict_index_column, date_column_name);

%% Main part
function step3_process(output_path, model_file_path, input_data_path, id_column_name, segment_index_column, predict_index_column, date_column_name)
% Create the output directory
if ~exist(output_path, 'dir')
    fprintf('Creating the output directory: %s\n', output_path);
    mkdir(output_path);
end

% Load the random-forest model
fprintf('Loading the random-forest model...\n');
try               
    load(model_file_path, 'mRF');  % load the model from the .mat file
    fprintf('Model loaded successfully!\n');
catch ME
    fprintf('Failed to load the model! Please check the file path.\n');
    fprintf('Error message: %s\n', ME.message);
    error('Failed to load the model! Please check the file path.');
end

% Check that the model was loaded successfully
if ~exist('mRF', 'var')
    fprintf('Error: the variable mRF was not found in the model file!\n');
    fprintf('Make sure the model file contains a random-forest model named mRF.\n');
    error('Error: the variable mRF was not found in the model file!');
end

% Check the input data path
if ~exist(input_data_path, 'dir') && ~exist(input_data_path, 'file')
    fprintf('Error: the input data path does not exist!\n');
    fprintf('Please check the path: %s\n', input_data_path);
    error('Error: the input data path does not exist!');
end

% Show the parameter information
fprintf('\n========== Step 3 parameters ==========\n');
fprintf('Model file: %s\n', model_file_path);
fprintf('Input data: %s\n', input_data_path);
fprintf('Output path: %s\n', output_path);
fprintf('ID column: %s\n', id_column_name);
fprintf('Breakpoint-detection indicators: %s\n', strjoin(segment_index_column, ', '));
fprintf('Model inference indicators: %s\n', strjoin(predict_index_column, ', '));
fprintf('Date column: %s\n', date_column_name);
fprintf('==============================\n\n');

% Save the parameter record to a text file
param_record_path = fullfile(output_path, 'step3_run_parameters.log');
fprintf('Saving the parameter record to: %s\n', param_record_path);

try
    fid = fopen(param_record_path, 'w', 'n', 'UTF-8');
    
    % Write the parameter information
    fprintf(fid, 'Model file: %s\n', model_file_path);
    fprintf(fid, 'Input data: %s\n', input_data_path);
    fprintf(fid, 'Output path: %s\n', output_path);
    fprintf(fid, 'ID column: %s\n', id_column_name);
    fprintf(fid, 'Breakpoint-detection indicators: %s\n', strjoin(segment_index_column, ', '));
    fprintf(fid, 'Model inference indicators: %s\n', strjoin(predict_index_column, ', '));
    fprintf(fid, 'Date column: %s\n', date_column_name);
    fprintf(fid, 'Run time: %s\n', datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss'));
    
    fclose(fid);
    fprintf('Parameter record saved successfully!\n\n');
    
catch ME
    fprintf('Warning: could not save the parameter record file!\n');
    fprintf('Error message: %s\n', ME.message);
    fprintf('Continuing with the prediction...\n\n');
end

% ==================== Step 3: prediction ====================
fprintf('Starting the Step 3 prediction...\n');
start_time = datetime('now');

try
    % Call step3_predict_with_RF_v4 to run the prediction
    step3_predict_with_RF_v4(mRF, input_data_path, output_path, ...
        id_column_name, segment_index_column, predict_index_column, ...
        date_column_name);
    
    fprintf('Prediction finished!\n');
    
catch ME
    fprintf('An error occurred during the Step 3 prediction!\n');
    fprintf('Error message: %s\n', ME.message);
    fprintf('Error location: %s (line %d)\n', ME.stack(1).name, ME.stack(1).line);
    
    % Try to show more error information
    if length(ME.stack) > 1
        fprintf('Call stack:\n');
        for i = 1:min(3, length(ME.stack))
            fprintf('  %s (line %d)\n', ME.stack(i).name, ME.stack(i).line);
        end
    end
    
    error('An error occurred during the Step 3 prediction!');
end

% Compute the run time
end_time = datetime('now');
elapsed_time = end_time - start_time;

% Closing message
fprintf('\n========== Step 3 finished ==========\n');
fprintf('Run time: %s\n', char(elapsed_time));
fprintf('Start time: %s\n', char(start_time));
fprintf('End time: %s\n', char(end_time));
fprintf('Results saved in: %s\n', output_path);
fprintf('Parameter record: %s\n', param_record_path);
fprintf('\n');

end




