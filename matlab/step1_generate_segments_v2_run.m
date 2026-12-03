main();

%% Main function - direct script entry point
function main()
% MAIN function - runs the script directly with default arguments

% Set the default arguments
% Input data folder
input_folder = 'path\to\train_dataset';
% Output root directory
output_root = 'path\to\train_samples';
% ID column field name
id_column = 'Id';
% Indicator column field names
index_column = {'NDWI','MNDWI','AWEI'};
% Date column field name
date_column = 'date';

fprintf('Starting the data segmentation run...\n');
fprintf('========================================\n');

% Check that the input folder exists
if ~exist(input_folder, 'dir')
    error('Input folder does not exist: %s', input_folder);
end

% Run the main processing function
try
    output_root_change = step1_generate_segments_v2(input_folder, output_root, id_column, index_column, date_column);
    fprintf('========================================\n');
    fprintf('Data processing finished!\n');
    fprintf('Results saved in: %s\n', output_root_change);
    % Write the run parameters to a txt file
    log_parameters(output_root_change, input_folder, id_column, index_column, date_column);
catch ME
    fprintf('An error occurred during processing: %s\n', ME.message);
    fprintf('Please check the input arguments and the file format.\n');
end

end

%% Function that records the parameters to a file
function log_parameters(output_root, input_folder, id_column, ndwi_column, date_column)
% Build the path of the parameter record file
log_file_path = fullfile(output_root, 'run_parameters.log');

% Open the file for writing
fid = fopen(log_file_path, 'w', 'n', 'UTF-8');

if fid == -1
    warning('Cannot create the parameter record file: %s', log_file_path);
    return;
end

% Write the input parameters
fprintf(fid, 'Input parameters:\n');
fprintf(fid, '----------------------------------------\n');
fprintf(fid, 'Input data folder: %s\n', input_folder);
fprintf(fid, 'Output root directory: %s\n', output_root);
fprintf(fid, 'ID column field name: %s\n', id_column);
fprintf(fid, 'Indicator column field names: %s\n', cell_array_to_string(ndwi_column));
fprintf(fid, 'Date column field name: %s\n', date_column);
fprintf(fid, '========================================\n');

% Close the file
fclose(fid);

fprintf('Run parameters written to: %s\n', log_file_path);
end

%% Helper function: convert a cell array into a string
function str = cell_array_to_string(cell_array)
if ischar(cell_array)
    str = cell_array;
elseif iscell(cell_array)
    str = strjoin(cell_array, ', ');
else
    str = num2str(cell_array);
end
end
