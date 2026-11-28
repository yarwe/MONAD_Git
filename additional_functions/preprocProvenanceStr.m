function s = preprocProvenanceStr(env, IDs)
%PREPROCPROVENANCESTR  One-line summary of how the analysed data was filtered.
%
% Reads the per-subject preprocessing log (csv_log/MONAD_log.csv, written by
% csv_addCol16 during preproc10) and summarises the filter settings for the
% subjects actually included in the current analysis, so a summary-table
% caption can state its own provenance instead of relying on a hardcoded
% comment that silently goes stale when preproc10 changes.
%
% The values come from the log, not from preproc10.m, so if a subject was
% preprocessed with different settings that shows up here as a list rather
% than being hidden behind a single number.
%
% INPUTS
%   env - environment struct; only env.paths.csv_log is used.
%   IDs - (optional) cellstr / string array of participant IDs to restrict
%         to. Default: every row in the log. IDs are matched as strings, so
%         TalKennet's zero-padded numeric IDs work as-is.
%
% OUTPUT
%   s   - e.g. 'bandpass [0.5 100] Hz + zapline'
%         Falls back to 'preproc settings unavailable' if the log is missing
%         or has no usable rows, so a caller can always concatenate it.
%
% NOTE on the filter type: the log records the passband only. Order, type and
% direction are set in preproc10.m (Butterworth, order 3, twopass/zero-phase)
% and are NOT logged per subject, so they are not reported here - stating them
% would mean trusting that preproc10.m has not changed since the data was
% built, which is exactly what this function exists to avoid.
%
% See also: csv_init15, csv_addCol16, lavi_summary_table, bandpower_summary_table

s = 'preproc settings unavailable';
if ~isfield(env,'paths') || ~isfield(env.paths,'csv_log'), return; end
logFile = fullfile(env.paths.csv_log, 'MONAD_log.csv');
if ~isfile(logFile), return; end

try
    T = readtable(logFile, 'TextType','string');
catch
    return;
end
if isempty(T) || ~ismember('bpfilter', T.Properties.VariableNames), return; end

% ---- restrict to the subjects in this analysis --------------------------
if nargin >= 2 && ~isempty(IDs) && ismember('ID', T.Properties.VariableNames)
    want = string(IDs(:));
    have = string(T.ID);
    % Numeric IDs can lose their leading zeros on the way through readtable,
    % so compare zero-padded to the width of the requested IDs as well.
    keep = ismember(have, want);
    w = max(strlength(want));
    if ~any(keep) && ~isnan(w)
        keep = ismember(pad(have, w, 'left', '0'), want);
    end
    if any(keep), T = T(keep,:); end
end

parts = {};

bp = unique(rmmissing(string(T.bpfilter)));
bp(bp == "" | bp == "[]") = [];
if ~isempty(bp)
    % mat2str writes '[0.5 100]'; show it as-is but tidy the separator.
    parts{end+1} = sprintf('bandpass %s Hz', strjoin(cellstr(bp), ' / ')); %#ok<AGROW>
end

if ismember('bsfilter', T.Properties.VariableNames)
    bs = unique(rmmissing(string(T.bsfilter)));
    bs(bs == "" | bs == "[]") = [];
    if ~isempty(bs)
        parts{end+1} = sprintf('bandstop %s Hz', strjoin(cellstr(bs), ' / ')); %#ok<AGROW>
    end
end

if ismember('zapline', T.Properties.VariableNames)
    zp = unique(rmmissing(string(T.zapline)));
    if any(strcmpi(zp, 'yes')), parts{end+1} = 'zapline'; end %#ok<AGROW>
end

if ismember('fs_ds', T.Properties.VariableNames)
    fsv = unique(rmmissing(string(T.fs_ds)));
    if ~isempty(fsv)
        parts{end+1} = sprintf('fs %s Hz', strjoin(cellstr(fsv), '/')); %#ok<AGROW>
    end
end

if ~isempty(parts), s = strjoin(parts, ' + '); end
end
