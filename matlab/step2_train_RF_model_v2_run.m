
clear; clc; close all;

%% ==================== User configuration section ====================

% General settings
water_folder = 'path\to\samples\Water';
nonwater_folder = 'path\to\samples\NonWater';
model_save_path = 'model.mat';

% Name of the date field in the CSV files
date_field_name = 'date';
% Names of the indicator fields in the CSV files (string array)
indicator_field_names = {'NDWI', 'MNDWI'};

%% ==================== Path checks ====================
% Check that the paths exist
if ~exist(water_folder, 'dir')
    error('The water-sample folder does not exist: %s', water_folder);
end

if ~exist(nonwater_folder, 'dir')
    error('The non-water-sample folder does not exist: %s', nonwater_folder);
end

% Make sure the model output directory exists
[model_dir, ~, ~] = fileparts(model_save_path);
if ~exist(model_dir, 'dir')
    fprintf('Creating the model output directory: %s\n', model_dir);
    mkdir(model_dir);
end

%% ==================== Record the training parameters ====================
fprintf('========================================\n');
fprintf('Random-forest water classification model training\n');
fprintf('========================================\n');
fprintf('Data mode: %s\n', data_mode);

% Write the input parameters to a txt file
param_log_path = fullfile(model_dir, 'training_parameters.txt');
log_fid = fopen(param_log_path, 'a');  % open the file in append mode

% Get the current time
current_time = datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss');

% Write the parameter information
fprintf(log_fid, 'Training time: %s\n', char(current_time));
fprintf(log_fid, 'Data mode: %s\n', data_mode);
fprintf(log_fid, 'Water-sample folder: %s\n', water_folder);
fprintf(log_fid, 'Non-water-sample folder: %s\n', nonwater_folder);
fprintf(log_fid, 'Model save path: %s\n', model_save_path);
fprintf(log_fid, 'Number of parameters per indicator: %d\n', harmonic_LSE_estimation_water(0, 0, 'features'));

if strcmpi(data_mode, 'csv')
    fprintf(log_fid, 'Date field name: %s\n', date_field_name);
    fprintf(log_fid, 'Indicator field names: %s\n', strjoin(indicator_field_names, ', '));
end

fclose(log_fid);
fprintf('Training parameters written to: %s\n', param_log_path);

%% ==================== Train the model ====================
try
    % Call the training function
    tic;
    fprintf('Date field: %s\n', date_field_name);
    fprintf('Indicator fields: %s\n', strjoin(indicator_field_names, ', '));
        
    trained_model = step2_train_RF_model_v2(water_folder, nonwater_folder, ...
        model_save_path, date_field_name, indicator_field_names);

    training_time = toc;
    
    fprintf('\n========================================\n');
    fprintf('Training finished!\n');
    fprintf('Training time: %.2f s\n', training_time);
    fprintf('Model saved to: %s\n', model_save_path);
    
    % Show the model information
    fprintf('\nModel information:\n');
    if isfield(trained_model, 'NumTrees')
        fprintf('Number of trees: %d\n', trained_model.NumTrees);
    end
    if isfield(trained_model, 'ClassNames')
        fprintf('Class names: %s\n', mat2str(trained_model.ClassNames));
    end
    
catch ME
    fprintf('An error occurred during training:\n');
    fprintf('Error message: %s\n', ME.message);
    fprintf('Error location: %s (line %d)\n', ME.stack(1).name, ME.stack(1).line);
    rethrow(ME);
end

fprintf('\n========================================\n');
fprintf('Example run finished!\n');
