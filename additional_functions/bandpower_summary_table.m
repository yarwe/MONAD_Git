function [Tdisp, Cout] = bandpower_summary_table(roiLabels, bandPowByROI, opt)
% BANDPOWER_SUMMARY_TABLE  Build (and optionally save) an FFT band-power results table.
%
% Rows    = electrode-cluster ROIs (locations).
% Columns = relative & absolute power for each band, plus the peak frequency
%           of one band (default: alpha).
% Each cell = direction of the effect, Cohen's d, p-value (Welch t-test),
%           significance, and the per-group N used.
%
% INPUTS
%   roiLabels    - 1 x R cellstr, one per ROI (row labels).
%   bandPowByROI - 1 x R cell array; bandPowByROI{r} is the 1x2 struct array
%                  returned by computeBandPower(bpcfg, groups) for ROI r,
%                  with groups(1)/groups(2) the two groups being compared and
%                  bpcfg.compute_peak_freq = true.
%   opt          - struct with fields:
%       .name1, .name2 - group names (default: taken from bandPowByROI{1}(1/2).name)
%       .peakBand      - band name whose peak frequency gets its own column
%                        (default 'alpha'); pass [] or '' to omit the column
%       .titleStr      - caption written as the first row of the file
%       .csvpath       - if non-empty, the table is written there (.csv or .xlsx)
%
% OUTPUTS
%   Tdisp - MATLAB table (sanitized column names) for console display.
%   Cout  - the full cell matrix that was written to file (title + header + body).
%
% USAGE
%   bandPowByROI{r} = computeBandPower(bpcfg, fftGroups);   % once per ROI
%   opt = []; opt.titleStr = 'FFT band power | ASD vs NT | combined';
%   opt.csvpath = fullfile(env.paths.csv_log, 'fft_bandpower_summary.csv');
%   [Tdisp, Cout] = bandpower_summary_table(roiLabels, bandPowByROI, opt);
%
% See also: computeBandPower, fooof_summary_table (the FOOOF analogue of
% this table, in additional_functions/FOOOF/)

if nargin < 3, opt = struct(); end
n1 = getf(opt,'name1', bandPowByROI{1}(1).name);
n2 = getf(opt,'name2', bandPowByROI{1}(2).name);
titleStr = getf(opt,'titleStr','FFT band power summary');
csvpath  = getf(opt,'csvpath','');
peakBand = getf(opt,'peakBand','alpha');

% ---- build the column list: relative+absolute power per band, then peak freq ----
bnames = bandPowByROI{1}(1).bandNames;
colName = {}; colGet = {};
for b = 1:numel(bnames)
    bn = bnames{b};
    colName{end+1} = sprintf('%s relative power', bn); %#ok<AGROW>
    colGet{end+1}  = @(BP) BP.rel(:,b);                 %#ok<AGROW>
    colName{end+1} = sprintf('%s absolute power', bn);  %#ok<AGROW>
    colGet{end+1}  = @(BP) BP.abs(:,b);                 %#ok<AGROW>
end
if ~isempty(peakBand)
    pIdx = find(strcmp(bnames, peakBand), 1);
    if isempty(pIdx)
        warning('bandpower_summary_table:noPeakBand', ...
            'Band "%s" not found among {%s}; omitting peak-frequency column.', ...
            peakBand, strjoin(bnames, ', '));
    else
        colName{end+1} = sprintf('%s peak frequency (Hz)', peakBand);
        colGet{end+1}  = @(BP) BP.peakFreq(:,pIdx);
    end
end

nRow = numel(roiLabels); nCol = numel(colName);
C = cell(nRow, nCol);
for r = 1:nRow
    BP = bandPowByROI{r};
    for c = 1:nCol
        C{r,c} = cell_stat(colGet{c}(BP(1)), colGet{c}(BP(2)), n1, n2);
    end
end

% ---- console table (sanitized variable names) ----
Tdisp = cell2table(C, 'RowNames', roiLabels, ...
    'VariableNames', matlab.lang.makeValidName(colName));
fprintf('\n%s\n', titleStr);
disp(Tdisp);

% ---- file output: title row, blank row, header, body ----
header = [{'Location \ Measure'}, colName];
body   = [roiLabels(:), C];
Cout   = [ [{titleStr}, repmat({''},1,nCol)]; ...
           repmat({''},1,nCol+1); ...
           header; ...
           body ];
if ~isempty(csvpath)
    d = fileparts(csvpath); if ~isempty(d) && ~isfolder(d), mkdir(d); end
    writecell(Cout, csvpath);
    fprintf('Saved: %s\n', csvpath);
end
end

% ----------------------------- helpers -----------------------------------
function v = getf(s,f,d), if isfield(s,f)&&~isempty(s.(f)), v=s.(f); else, v=d; end; end

function s = cell_stat(x, y, n1, n2)
% Direction | Cohen's d | Welch p | significance | n=group1/group2
x = x(isfinite(x)); y = y(isfinite(y)); nx = numel(x); ny = numel(y);
if nx < 2 || ny < 2, s = sprintf('n/a | n=%d/%d', nx, ny); return; end
mx = mean(x); my = mean(y);
sp = sqrt(((nx-1)*var(x)+(ny-1)*var(y))/(nx+ny-2));
d  = abs(mx-my)/sp;
t  = (mx-my)/sqrt(var(x)/nx+var(y)/ny);
df = (var(x)/nx+var(y)/ny)^2/((var(x)/nx)^2/(nx-1)+(var(y)/ny)^2/(ny-1));
if exist('tcdf','file'), p = 2*(1-tcdf(abs(t),df)); else, p = NaN; end
if mx >= my, dir = sprintf('%s>%s', n1, n2); else, dir = sprintf('%s>%s', n2, n1); end
if     p < 0.001, sg = '***';
elseif p < 0.01,  sg = '**';
elseif p < 0.05,  sg = '*';
else,             sg = 'ns';
end
s = sprintf('%s | d=%.2f | p=%.3f | %s | n=%d/%d', dir, d, p, sg, nx, ny);
end
