function [LAVI_arr, groups] = loadLAVIGroupsMultiDataset(cfg)
% LOADLAVIGROUPSMULTIDATASET  Load LAVI_arr.mat for OSF, TalKennet, or both.
%
% Pools LAVI data into a flat, ID-matchable LAVI_arr plus ASD/NT `groups`,
% straight from disk, independent of whichever single experiment/paradigm
% setupEnviroment11 (config_local.m) is currently pointed at. This lets
% LAVI-based analyses (findLAVIBorders, test_LAVI_peaks_difference,
% plot_LAVI_peaks_dist) run on OSF alone, TalKennet alone, or a combined pool
% of both -- mirroring loadFFTGroupsMultiDataset on the FFT side.
%
% OSF (64 channels, fs=512) and TalKennet (70 channels, fs=1000) differ in
% montage and sampling rate:
%   - Sampling rate does not matter for pooling: each LAVI_arr{i}.powspctrm
%     is already sampled onto the requested frequency grid (Lcfg.foi, the
%     same foi=1:0.5:90 used for both datasets by create_datArr21), so rows
%     line up by frequency regardless of the native fs.
%   - Electrode count/montage does not matter either: channel identity is
%     carried per participant via .label (exactly like FFT_arr), and every
%     downstream function that selects a channel does so by name
%     (findLAVIBorders' cfg.channels, or by looking up a subject's own
%     .label) rather than by a fixed position -- 64 of TalKennet's 70
%     channels share a label with OSF, which is what any ROI built from
%     shared 10-20 names (chosen_ch, post_left, etc.) needs.
%   - Group membership is resolved per dataset before pooling (OSF: ID
%     letter; TalKennet: the CSV lookup table), the same as
%     groupDataByExperiment does for a single dataset.
%
% INPUTS
%   cfg.dataRoot   : path to the Data/ folder (e.g. env.paths.data)
%   cfg.dataset    : 'OSF' | 'TalKennet' | 'combined'  (default 'combined')
%   cfg.exp_groups : cellstr of group names to build, e.g. {'ASD','NT'} (default)
%
% OUTPUTS
%   LAVI_arr : 1 x N cell array, every participant from the requested
%              dataset(s) pooled together (each with an added .dataset field:
%              'OSF' or 'TK'). Pass this to findLAVIBorders, and to the
%              functions that use it for ID -> row mapping
%              (test_LAVI_peaks_difference, plot_LAVI_peaks_dist).
%   groups   : struct array with fields .name, .label, .color, .data_lavi.
%              Each data_lavi{i} has the same .ID as the matching entry of
%              LAVI_arr, so ID-based row lookups always agree between them.
%
% USAGE
%   cfg = []; cfg.dataRoot = env.paths.data; cfg.dataset = 'combined';
%   [LAVI_arr, lavi_groups] = loadLAVIGroupsMultiDataset(cfg);
%   [borders_all_subj, sigVect_all_subj] = findLAVIBorders(bcfg, LAVI_arr, foi);
%   stats = test_LAVI_peaks_difference(borders_all_subj, lavi_groups, [8 13], ch_idx, LAVI_arr);
%
% See also: loadFFTGroupsMultiDataset (the FFT/band-power equivalent),
% groupDataByExperiment (the single-dataset, LAVI+FFT equivalent),
% commonChannelLabels (shared-channel helper for the 'all channels' case)

if ~isfield(cfg,'dataset')    || isempty(cfg.dataset),    cfg.dataset = 'combined'; end
if ~isfield(cfg,'exp_groups') || isempty(cfg.exp_groups), cfg.exp_groups = {'ASD','NT'}; end
if ~isfield(cfg,'dataRoot')   || isempty(cfg.dataRoot)
    error('loadLAVIGroupsMultiDataset:noDataRoot', 'cfg.dataRoot (e.g. env.paths.data) is required.');
end

% Dataset registry: which Data/<exp>/<paradigm>/LAVI_arr.mat to read.
DATA.OSF       = struct('exp','OSF',       'paradigm','simple',  'tag','OSF');
DATA.TalKennet = struct('exp','TalKennet', 'paradigm','tactile', 'tag','TK');

switch lower(cfg.dataset)
    case 'osf',       sets = {DATA.OSF};
    case 'talkennet', sets = {DATA.TalKennet};
    case 'combined',  sets = {DATA.OSF, DATA.TalKennet};
    otherwise, error('loadLAVIGroupsMultiDataset:badDataset', ...
        'cfg.dataset must be ''OSF'', ''TalKennet'', or ''combined''.');
end

all_groups = struct('name', {'ASD','NT'}, 'label', {'A','C'}, ...
    'color', {[0.6118 0.8118 0.5843],[0.4000 0.6667 0.8000]});
groups = all_groups(ismember({all_groups.name}, cfg.exp_groups));
for i = 1:numel(groups), groups(i).data_lavi = {}; end

LAVI_arr = {};
for si = 1:numel(sets)
    s = sets{si};
    laviFile = fullfile(cfg.dataRoot, s.exp, s.paradigm, 'LAVI_arr.mat');
    if ~isfile(laviFile)
        warning('loadLAVIGroupsMultiDataset:missingFile', ...
            'LAVI_arr.mat not found, skipping: %s', laviFile);
        continue;
    end
    L = load(laviFile);
    thisArr = L.LAVI_arr;

    grouping_info = loadGroupingInfoStandalone(s.exp, cfg.dataRoot);
    IDs_str = string(cellfun(@laviID, thisArr, 'UniformOutput', false));
    % Tag each participant with its source dataset before pooling
    thisArr = cellfun(@(d) setfield(d,'dataset',s.tag), thisArr, 'UniformOutput', false); %#ok<SFLD>

    LAVI_arr = [LAVI_arr, thisArr]; %#ok<AGROW>
    for i = 1:numel(groups)
        idx = getGroupIndicesStandalone(groups(i), IDs_str, grouping_info);
        groups(i).data_lavi = [groups(i).data_lavi, thisArr(idx)];
    end
    fprintf('Loaded %s/%s: %d participants (tag=%s).\n', s.exp, s.paradigm, numel(thisArr), s.tag);
end

for i = 1:numel(groups)
    fprintf('  Group %s: N=%d\n', groups(i).name, numel(groups(i).data_lavi));
end

end

% =========================================================================
function id = laviID(d)
% Robustly extract a participant ID (char) from a LAVI_arr struct.
id = d.ID;
if iscell(id), id = id{1}; end
id = char(string(id));
end

% =========================================================================
function grouping_info = loadGroupingInfoStandalone(expName, dataRoot)
% Same grouping methods as groupDataByExperiment's loadGroupingInfo (and
% loadFFTGroupsMultiDataset's copy of it), parameterized by dataRoot instead
% of a full env struct, so it can be used for a dataset other than the one
% setupEnviroment11 is currently pointed at.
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
            error('loadLAVIGroupsMultiDataset:missingGroupFile', ...
                'TalKennet group file not found: %s', group_file);
        end
        T = readtable(group_file);
        T.Number = string(pad(string(T.Number), 6, 'left', '0'));
        T.Group  = string(T.Group);
        T.Group(T.Group == "TD") = "NT";   % Convert TD to NT for consistency
        grouping_info.table  = T;
        grouping_info.method = 'table';

    otherwise
        error('loadLAVIGroupsMultiDataset:unknownExp', ...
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
