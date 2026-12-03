function mRF = step2_train_RF_model_v2(water_folder_path, nonwater_folder_path, model_save_path, date_field_name, indicator_field_names)
% STEP2_TRAIN_RF_MODEL_V2 Train a random-forest water classification model
% (supports TXT and CSV input)
% Inputs:
%   water_folder_path - path of the water-sample folder
%   nonwater_folder_path - path of the non-water-sample folder
%   model_save_path - path where the model is saved
%   date_field_name - (optional) name of the date field in the CSV files
%   indicator_field_names - (optional) names of the indicator fields in the
%       CSV files (string array)
% Output:
%   mRF - the trained random-forest model

fprintf('Starting random-forest model training...\n');

% Check whether the CSV field arguments were provided
if nargin < 4 || isempty(date_field_name) || isempty(indicator_field_names)
    % Use the original TXT mode
    use_csv_mode = false;
else
    % Use CSV mode
    fprintf('Date field: %s\n', date_field_name);
    fprintf('Indicator fields: %s\n', strjoin(indicator_field_names, ', '));
    use_csv_mode = true;
end

% Get the training data
if use_csv_mode
    [data, n_indicators] = get_training_data_csv(water_folder_path, nonwater_folder_path, date_field_name, indicator_field_names);
else
    [data, n_indicators] = get_training_data_txt(water_folder_path, nonwater_folder_path);
end

% Split into training and validation sets
[X_train, y_train, X_val, y_val] = split_training_data(data, n_indicators);

% Train the random-forest model
fprintf('\nTraining the random-forest model...\n');
nBag = 70;
mRF = generic_random_forests(X_train, y_train, nBag, 'classification');

% Validate the model performance
valid_random_forest(mRF, X_val, y_val);

% Save the model to a file
save_model(mRF, n_indicators, model_save_path);

fprintf('\nModel training finished!\n');
end

%% ==================== TXT data loading functions ====================
function [data, n_indicators] = get_training_data_txt(water_folder_path, nonwater_folder_path)
% GET_TRAINING_DATA_TXT Read the harmonic features of the water and non-water
% samples from TXT files
% Inputs:
%   water_folder_path - path of the water-sample TXT files
%   nonwater_folder_path - path of the non-water-sample TXT files
% Outputs:
%   data - merged feature data matrix
%   n_indicators - number of indicators

fprintf('Extracting the water-sample features...\n');
[water_features, n_indicators] = extract_harmonic_features_txt(water_folder_path, 1);
fprintf('Detected %d indicators\n', n_indicators);

fprintf('Extracting the non-water-sample features...\n');
[land_features, ~] = extract_harmonic_features_txt(nonwater_folder_path, 2);

fprintf('Merging the data sets...\n');
data = [water_features; land_features];

fprintf('Total number of samples: %d\n', size(data, 1));
fprintf('Water samples: %d\n', size(water_features, 1));
fprintf('Non-water samples: %d\n', size(land_features, 1));
end

%% ==================== CSV data loading functions ====================
function [data, n_indicators] = get_training_data_csv(water_folder_path, nonwater_folder_path, date_field_name, indicator_field_names)
% GET_TRAINING_DATA_CSV Read the harmonic features of the water and non-water
% samples from CSV files
% Inputs:
%   water_folder_path - path of the water-sample CSV files
%   nonwater_folder_path - path of the non-water-sample CSV files
%   date_field_name - name of the date field in the CSV files
%   indicator_field_names - names of the indicator fields in the CSV files
%       (string array)
% Outputs:
%   data - merged feature data matrix
%   n_indicators - number of indicators

fprintf('Extracting the water-sample features...\n');
[water_features, n_indicators] = extract_harmonic_features_csv(water_folder_path, 1, date_field_name, indicator_field_names);
fprintf('Detected %d indicators\n', n_indicators);

fprintf('Extracting the non-water-sample features...\n');
[land_features, ~] = extract_harmonic_features_csv(nonwater_folder_path, 2, date_field_name, indicator_field_names);

fprintf('Merging the data sets...\n');
data = [water_features; land_features];

fprintf('Total number of samples: %d\n', size(data, 1));
fprintf('Water samples: %d\n', size(water_features, 1));
fprintf('Non-water samples: %d\n', size(land_features, 1));
end

%% ==================== Data splitting function ====================
function [X_train, y_train, X_val, y_val] = split_training_data(data, n_indicators)
% SPLIT_TRAINING_DATA Split the data into training and validation sets
% Inputs:
%   data - original data matrix
%   n_indicators - number of indicators
% Outputs:
%   X_train, y_train - training features and labels
%   X_val, y_val - validation features and labels
%   train_indices, val_indices - training and validation indices

% Compute the number of features
n_features_per_indicator = harmonic_LSE_estimation_water(0, 0, 'features'); % number of fitted parameters per indicator
total_features = n_indicators * n_features_per_indicator;

% Split the features and the labels
X = data(:, 1:total_features); % feature matrix
Y = data(:, total_features + 1);   % label vector

% Fix the random seed so that the result is reproducible
rng(42);

% Generate the random indices
n = size(data, 1);                    % total number of samples
train_ratio = 0.8;                    % training-set ratio
train_size = round(n * train_ratio);  % training-set size

% Generate a random permutation of the indices
random_indices = randperm(n);

% Split the indices
train_indices = random_indices(1:train_size);
val_indices = random_indices(train_size+1:end);

% Split the data
X_train = X(train_indices, :);
y_train = Y(train_indices);
X_val = X(val_indices, :);
y_val = Y(val_indices);

fprintf('Training-set samples: %d\n', length(train_indices));
fprintf('Validation-set samples: %d\n', length(val_indices));
fprintf('Feature dimension: %d (4 fitted parameters per indicator)\n', total_features);

% Report the class distribution
fprintf('\nClass distribution:\n');
unique_labels = unique([y_train; y_val]);
for i = 1:length(unique_labels)
    label = unique_labels(i);
    train_count = sum(y_train == label);
    val_count = sum(y_val == label);
    label_name = 'water';
    if label == 2
        label_name = 'non-water';
    end
    fprintf('%s: %d in the training set, %d in the validation set\n', label_name, train_count, val_count);
end

end

%% ==================== Model validation function ====================
function valid_random_forest(mRF, X_val, y_val)
% VALID_RANDOM_FOREST Evaluate the performance of the trained random forest
% Inputs:
%   X_val, y_val - validation features and labels

% Validate the model performance
[y_pred, scoreN, costN] = predict(mRF, X_val);
y_pred_double = str2double(y_pred);

% Compute the accuracy
accuracy = sum(y_pred_double == y_val) / length(y_val);
fprintf('Validation accuracy: %.2f%%\n', accuracy * 100);

% Show the confusion matrix
fprintf('\nConfusion matrix:\n');
conf_mat = confusionmat(y_val, y_pred_double);
disp(conf_mat);

% Compute and show the other performance metrics
if size(conf_mat, 1) == 2
    % Binary classification problem
    TP = conf_mat(1, 1);
    FP = conf_mat(2, 1);
    FN = conf_mat(1, 2);
    TN = conf_mat(2, 2);
    
    precision = TP / (TP + FP);
    recall = TP / (TP + FN);
    f1_score = 2 * (precision * recall) / (precision + recall);
    
    fprintf('\nPerformance metrics:\n');
    fprintf('Precision: %.2f%%\n', precision * 100);
    fprintf('Recall: %.2f%%\n', recall * 100);
    fprintf('F1 score: %.2f%%\n', f1_score * 100);
end
end

%% ==================== Model saving function ====================
function save_model(mRF, n_indicators, model_save_path)
% SAVE_MODEL Save the trained model to a file
% Inputs:
%   mRF - the trained random-forest model
%   n_indicators - number of indicators
%   model_save_path - path where the model is saved

% Save the model to a file
if nargin >= 3 && ~isempty(model_save_path)
    fprintf('\nSaving the model to: %s\n', model_save_path);
    save(model_save_path, 'mRF', 'n_indicators');
else
    % Default save path
    default_path = 'trained_rf_model.mat';
    fprintf('\nSaving the model to the default path: %s\n', default_path);
    save(default_path, 'mRF', 'n_indicators');
end
end

%% ==================== TXT feature extraction function ====================
function [features, n_indicators] = extract_harmonic_features_txt(folderPath, label_value)
% EXTRACT_HARMONIC_FEATURES_TXT Extract the sine-fit features from TXT files
% Inputs:
%   folderPath - path of the folder holding the TXT files
%   label_value - sample label (1 = water, 2 = non-water)
% Outputs:
%   features - feature matrix; every 4 columns hold the fitted coefficients of
%       one indicator, and the last column holds the label
%   n_indicators - number of indicators

% Get all TXT files
fileList = dir(fullfile(folderPath, '*.txt'));
fileNames = {fileList.name};
n_files = length(fileList);

if n_files == 0
    error('No TXT file found: %s', folderPath);
end

% Read the first file to determine the number of indicators
first_file = fullfile(folderPath, fileNames{1});
data = load(first_file);
n_indicators = size(data, 2) - 1; % the first column is time, the rest are indicators

% Each indicator yields 4 fitted parameters, plus the label column
n_features_per_indicator = harmonic_LSE_estimation_water(0, 0, 'features');
total_features = n_indicators * n_features_per_indicator;

% Initialise the feature matrix
features = zeros(n_files, total_features + 1);

% Process every file
for i = 1:n_files
    % Load the data
    filePath = fullfile(folderPath, fileNames{i});
    data = load(filePath);
    jd_index = data(:, 1); % the first column is time
    
    % Fit a sine curve to every indicator
    feature_vector = [];
    
    for indicator_idx = 1:n_indicators
        % Get the data of the current indicator
        indicator_data = data(:, indicator_idx + 1); % +1 skips the time column
        
        % Sine-curve fitting
        predict_params = harmonic_LSE_estimation_water(jd_index, indicator_data);
        
        % Append the fitted parameters to the feature vector
        feature_vector = [feature_vector, predict_params];
    end
    
    % Store the features and the label
    features(i, 1:total_features) = feature_vector;
    features(i, total_features + 1) = label_value;
    
    % Show the progress
    if mod(i, 100) == 0
        fprintf('Processed %d/%d files\n', i, n_files);
    end
end

fprintf('Extracted %d samples from %s, %d features each\n', ...
    folderPath, n_files, total_features);
end

%% ==================== CSV feature extraction function ====================
function [features, n_indicators] = extract_harmonic_features_csv(folderPath, label_value, date_field_name, indicator_field_names)
% EXTRACT_HARMONIC_FEATURES_CSV Extract the sine-fit features from CSV files
% Inputs:
%   folderPath - path of the folder holding the CSV files
%   label_value - sample label (1 = water, 2 = non-water)
%   date_field_name - name of the date field in the CSV files
%   indicator_field_names - names of the indicator fields in the CSV files
%       (string array)
% Outputs:
%   features - feature matrix; every 4 columns hold the fitted coefficients of
%       one indicator, and the last column holds the label
%   n_indicators - number of indicators

% Get all CSV files
fileList = dir(fullfile(folderPath, '*.csv'));
fileNames = {fileList.name};
n_files = length(fileList);

if n_files == 0
    error('No CSV file found: %s', folderPath);
end

% The number of indicators is given by the argument
n_indicators = length(indicator_field_names);
n_features_per_indicator = harmonic_LSE_estimation_water(0, 0, 'features');
total_features = n_indicators * n_features_per_indicator;

% Initialise the feature matrix
features = zeros(n_files, total_features + 1);

% Process every file
for i = 1:n_files
    % Read the CSV file
    filePath = fullfile(folderPath, fileNames{i});
    
    % Read the CSV file with readtable
    try
        tbl = readtable(filePath);
    catch
        error('Cannot read the CSV file: %s', filePath);
    end
    
    % Extract the dates and the indicator data
    date_values = tbl.(date_field_name);
    jd_index = zeros(length(date_values), 1);
    for j = 1:length(date_values)
        jd_index(j) = juliandate(date_values(j));
    end

    % Fit a sine curve to every indicator
    feature_vector = [];
    
    for indicator_idx = 1:n_indicators
        % Get the data of the current indicator
        indicator_data = tbl.(indicator_field_names{indicator_idx});
        
        % Sine-curve fitting
        predict_params = harmonic_LSE_estimation_water(jd_index, indicator_data);
        
        % Append the fitted parameters to the feature vector
        feature_vector = [feature_vector, predict_params];
    end
    
    % Store the features and the label
    features(i, 1:total_features) = feature_vector;
    features(i, total_features + 1) = label_value;
    
    % Show the progress
    if mod(i, 100) == 0
        fprintf('Processed %d/%d files\n', i, n_files);
    end
end

fprintf('Extracted %d samples from %s, %d features each\n', ...
    folderPath, n_files, total_features);
end

