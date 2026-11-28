function roiSet = resolveROI_all(roiSet, groups, fieldName)
% RESOLVEROI_ALL  Replace any ROI value of 'all' with the channel labels
% shared by every participant pooled in `groups`.
%
% Mirrors run_fooof.m's CFG.rois convention: a channel list may be the
% string 'all', meaning every electrode common to all participants. Doing
% the intersection over `groups` (rather than hardcoding a channel count)
% keeps 'all' correct whether groups is a single dataset or a combined pool
% of datasets with different montages (e.g. fftGroups from
% loadFFTGroupsMultiDataset with CFG_fft.dataset='combined').
%
% INPUTS
%   roiSet    - struct whose fields are ROI names, each value either a
%               cellstr of channel labels or the char/string 'all'.
%   groups    - struct array with a per-participant cell-array field (e.g.
%               .data_fft or .data_lavi), each participant a struct with
%               .label, e.g. fftGroups or lavi_groups.
%   fieldName - which field of `groups` holds the per-participant cell
%               array. Default 'data_fft'.
%
% OUTPUT
%   roiSet - same struct, with any 'all' fields replaced by the shared
%            channel list (1 x nChan cellstr, in the order of the first
%            participant encountered).
%
% USAGE
%   roiSet = resolveROI_all(roiSet, fftGroups);                   % FFT
%   roiSet = resolveROI_all(roiSet, lavi_groups, 'data_lavi');     % LAVI
%
% See also: commonChannelLabels, loadFFTGroupsMultiDataset,
% loadLAVIGroupsMultiDataset, computeBandPower

if nargin < 3 || isempty(fieldName), fieldName = 'data_fft'; end

rfn = fieldnames(roiSet);
needsAll = false;
for i = 1:numel(rfn)
    v = roiSet.(rfn{i});
    if (ischar(v) || isstring(v)) && strcmpi(char(v), 'all')
        needsAll = true;
        break;
    end
end
if ~needsAll, return; end

commonChans = commonChannelLabels(groups, fieldName);

for i = 1:numel(rfn)
    v = roiSet.(rfn{i});
    if (ischar(v) || isstring(v)) && strcmpi(char(v), 'all')
        roiSet.(rfn{i}) = commonChans;
    end
end
end
