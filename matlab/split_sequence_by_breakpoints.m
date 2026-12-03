function [segments, indices] = split_sequence_by_breakpoints(data, breakpoints)
% Split a time series at the breakpoints and return each segment together with
% its start and end indices
% Inputs:
%   data - time-series data matrix, one indicator per column
%   breakpoints - index positions of the breakpoints
% Outputs:
%   segments - cell array of the segmented data
%   indices - matrix holding the start and end index of every segment

    % Argument validation
    if nargin < 2
        error('Both the data and the breakpoint positions must be provided');
    end
    
    % Make sure the data is a two-dimensional array (matrix)
    if isvector(data)
        data = data(:);  % convert a vector into a column vector
    end
    
    [n, num_channels] = size(data);
    
    % Handle the breakpoints: sort, remove duplicates, keep only valid positions
    breakpoints = unique(sort(breakpoints(breakpoints > 1 & breakpoints < n)));
    
    % Build all boundary points
    boundaries = [1; breakpoints(:); n];
    
    % Compute the number of segments and initialise the output
    num_segments = length(boundaries) - 1;
    segments = cell(num_segments, 1);
    indices = zeros(num_segments, 2);
    
    % Segment the data
    for i = 1:num_segments
        start_idx = boundaries(i);
        end_idx = boundaries(i+1);
        
        % Store the segment data (multiple indicator columns)
        segments{i} = data(start_idx:end_idx, :);
        
        % Store the start and end indices
        indices(i, :) = [start_idx, end_idx];
    end
end
