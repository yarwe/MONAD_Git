function groups = loadFFTGroupsMultiDataset(cfg)
% LOADFFTGROUPSMULTIDATASET  Load FFT_arr.mat for OSF, TalKennet, or both.
%
% Pools FFT data into ASD/NT groups straight from disk, independent of
% whichever single experiment/paradigm setupEnviroment11 (config_local.m) is
% currently pointed at. This lets FFT-based analyses (band power, peak
% frequency) run on OSF alone, TalKennet alone, or a combined pool of both.
%
% OSF (64 channels, fs=512) and TalKennet (70 channels, fs=1000) differ in
% electrode count and sampling rate, but each FFT_arr{i} already carries its
% own .powspctrm, .freq and .label from ft_freqanalysis, so downstream
% per-participant band-power integration (computeBandPower) does not care
% about montage/fs differences - it just needs the requested ROI channel
% labels to exist in that participant's own .label. 64 of TalKennet's 70
% channels share a label with OSF's 64, so any ROI built from shared 10-20
% names works for both when pooled.
%
% INPUTS
%   cfg.dataRoot   : path to the Data/ folder (e.g. env.paths.data)
%   cfg.dataset    : 'OSF' | 'TalKennet' | 'combined'  (default 'combined')
%   cfg.exp_groups : cellstr of group names to build, e.g. {'ASD','NT'} (default)
%
% OUTPUT
%   groups : struct array with fields .name, .label, .color, .data_fft
%            Each entry of .data_fft is the original FFT_arr struct plus an
%            added .dataset field ('OSF' or 'TK') recording its source.
%
% USAGE
%   cfg = []; cfg.dataRoot = env.paths.data; cfg.dataset = 'combined';
%   fftGroups = loadFFTGroupsMultiDataset(cfg);
%   bandPow = computeBandPower(bpcfg, fftGroups);
%
% See also: computeBandPower, groupDataByExperiment (the single-dataset,
% LAVI+FFT equivalent that this function's grouping logic mirrors)

if ~isfield(cfg,'dataset')    || isempty(cfg.dataset),    cfg.dataset = 'combined'; end
if ~isfield(cfg,'exp_groups') || isempty(cfg.exp_groups), cfg.exp_groups = {'ASD','NT'}; end
if ~isfield(cfg,'dataRoot')   || isempty(cfg.dataRoot)
    error('loadFFTGroupsMultiDataset:noDataRoot', 'cfg.dataRoot (e.g. env.paths.data) is required.');
end

% Dataset registry: which Data/<exp>/<paradigm>/FFT_arr.mat to read.
DATA.OSF       = struct('exp','OSF',       'paradigm','simple',  'tag','OSF');
DATA.TalKennet = struct('exp','TalKennet', 'paradigm','tactile', 'tag','TK');

switch lower(cfg.dataset)
    case 'osf',       sets = {DATA.OSF};
    case 'talkennet', sets = {DATA.TalKennet};
    case 'combined',  sets = {DATA.OSF, DATA.TalKennet};
    otherwise, error('loadFFTGroupsMultiDataset:badDataset', ...
        'cfg.dataset must be ''OSF'', ''TalKennet'', or ''combined''.');
end

all_groups = struct('name', {'ASD','NT'}, 'label', {'A','C'}, ...
    'color', {[0.6118 0.8118 0.5843],[0.4000 0.6667 0.8000]});
groups = all_groups(ismember({all_groups.name}, cfg.exp_groups));
for i = 1:numel(groups), groups(i).data_fft = {}; end

for si = 1:numel(sets)
    s = sets{si};
    fftFile = fullfile(cfg.dataRoot, s.exp, s.paradigm, 'FFT_arr.mat');
    if ~isfile(fftFile)
        warning('loadFFTGroupsMultiDataset:missingFile', ...
            'FFT_arr.mat not found, skipping: %s', fftFile);
        continue;
    end
    L = load(fftFile);
    FFT_arr = L.FFT_arr;

    grouping_info = loadGroupingInfoStandalone(s.exp, cfg.dataRoot);
    IDs_str = string(cellfun(@fftID, FFT_arr, 'UniformOutput', false));
    % Tag each participant with its source dataset before pooling
    FFT_arr = cellfun(@(d) setfield(d,'dataset',s.tag), FFT_arr, 'UniformOutput', false); %#ok<SFLD>

    for i = 1:numel(groups)
        idx = getGroupIndicesStandalone(groups(i), IDs_str, grouping_info);
        groups(i).data_fft = [groups(i).data_fft, FFT_arr(idx)];
    end
    fprintf('Loaded %s/%s: %d participants (tag=%s).\n', s.exp, s.paradigm, numel(FFT_arr), s.tag);
end

for i = 1:numel(groups)
    fprintf('  Group %s: N=%d\n', groups(i).name, numel(groups(i).data_fft));
end

end

% =========================================================================
function id = fftID(d)
% Robustly extract a participant ID (char) from an FFT_arr struct.
id = d.ID;
if iscell(id), id = id{1}; end
id = char(string(id));
end

% =========================================================================
function grouping_info = loadGroupingInfoStandalone(expName, dataRoot)
% Same grouping methods as groupDataByExperiment's loadGroupingInfo, but
% parameterized by dataRoot instead of a full env struct, so it can be used
% for a dataset other than the one setupEnviroment11 is currently pointed at.
switch lower(expName)
    case 'osf'
        % OSF: group membership is in the ID label ('A12' / 'C12')
        grouping_info.method = 'id_label';

    case 'talkennet'
        % TalKennet: numeric IDs, group membership comes from a CSV that
        % describes the whole experiment (lives at the experiment-level
        % folder, alongside TK_customLay.mat).
        group_file = fullfile(dataRoot, 'TalKennet', 'Number_group_meg_eeg_biomarkers.csv');
        if ~isfile(group_file)
            error('loadFFTGroupsMultiDataset:missingGroupFile', ...
                'TalKennet group file not found: %s', group_file);
        end
        T = readtable(group_file);
        T.Number = string(pad(string(T.Number), 6, 'left', '0'));
        T.Group  = string(T.Group);
        T.Group(T.Group == "TD") = "NT";   % Convert TD to NT for consistency
        grouping_info.table  = T;
        grouping_info.method = 'table';

    otherwise
        error('loadFFTGroupsMultiDataset:unknownExp', ...
            'Grouping is not defined for experiment ''%s''.', expName);
end
end

% =========================================================================
function idx = getGroupIndicesStandalone(group, IDs_str, grouping_info)
switch grouping_info.method
    case 'id_label'
        idx = contains(IDs_str, group.label);

    case 'table'
        this_group = string(group.name);
        group_IDs = grouping_info.table.Number(grouping_info.table.Group == this_group);
        idx = ismember(IDs_str, group_IDs);

    otherwise
        error('Unknown grouping method: %s', grouping_info.method);
end
end
