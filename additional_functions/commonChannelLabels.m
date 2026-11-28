function commonChans = commonChannelLabels(groups, fieldName)
% COMMONCHANNELLABELS  Channel labels shared by every participant in `groups`.
%
% Intersects the .label field of every participant pooled in `groups`
% (across all groups), so it stays correct whether `groups` holds a single
% dataset or a pool of datasets with different montages (e.g. fftGroups /
% lavi_groups from loadFFTGroupsMultiDataset / loadLAVIGroupsMultiDataset
% with dataset='combined').
%
% Matching is case-insensitive (like every other by-name channel lookup in
% this codebase, e.g. findLAVIBorders' strcmpi channel/noise lookups),
% because LAVI_arr.mat's saved .label can disagree in case with the same
% electrode elsewhere: TalKennet's LAVI_arr stores the Iz channel as 'IZ'
% (from env.lay.cfg.channel, which predates the IZ->Iz fix that
% setupEnviroment11 applies only to env.lay.label), while OSF's LAVI_arr and
% both datasets' FFT_arr already have 'Iz'. A case-sensitive intersect would
% therefore silently drop that channel from a combined LAVI run (63 instead
% of the true 64 shared channels) even though it is the same electrode.
%
% INPUTS
%   groups    - struct array with a per-participant cell-array field (e.g.
%               .data_fft or .data_lavi), each participant a struct with
%               .label.
%   fieldName - which field holds the per-participant cell array. Default
%               'data_fft'.
%
% OUTPUT
%   commonChans - 1 x nChan cellstr, in the order of the first participant
%                 encountered.
%
% USAGE
%   commonChans = commonChannelLabels(fftGroups);                 % FFT
%   commonChans = commonChannelLabels(lavi_groups, 'data_lavi');   % LAVI
%
% See also: resolveROI_all, loadFFTGroupsMultiDataset, loadLAVIGroupsMultiDataset

if nargin < 2 || isempty(fieldName), fieldName = 'data_fft'; end

commonChans = {};
first = true;
for g = 1:numel(groups)
    participants = groups(g).(fieldName);
    for s = 1:numel(participants)
        lbl = participants{s}.label(:)';
        if first
            commonChans = lbl; first = false;
        else
            keep = ismember(upper(commonChans), upper(lbl));
            commonChans = commonChans(keep);
        end
    end
end
if isempty(commonChans)
    error('commonChannelLabels:noParticipants', ...
        'No participants found in groups.(%s); cannot compute common channels.', fieldName);
end
end
