function [Tdisp, Cout] = lavi_summary_table(roiLabels, laviByROI, opt)
% LAVI_SUMMARY_TABLE  Build (and optionally save) a LAVI band-estimate table.
%
% Rows    = electrode-cluster ROIs (locations).
% Columns = for each band, the peak LAVI frequency and the peak LAVI value,
%           followed by three ROI-level rhythmicity summaries as the LAST
%           columns (range, contrast and ratio - see lavi_roi_band_estimates).
%           Those three are skipped if laviByROI predates them.
% Each cell = direction of the effect, Cohen's d, p-value (Welch t-test),
%           significance, and the per-group N used.
%
% Same layout and cell format as bandpower_summary_table (the FFT analogue)
% and fooof_summary_table, so the three can be read side by side.
%
% INPUTS
%   roiLabels - 1 x R cellstr, one per ROI (row labels).
%   laviByROI - 1 x R cell array; laviByROI{r} is the 1x2 struct array
%               returned by lavi_roi_band_estimates for ROI r.
%   opt       - struct with fields:
%       .name1, .name2 - group names (default: from laviByROI{1}(1/2).name)
%       .titleStr      - caption written as the first row of the file
%       .csvpath       - if non-empty, the table is written there (.csv/.xlsx)
%
% OUTPUTS
%   Tdisp - MATLAB table (sanitized column names) for console display.
%   Cout  - the full cell matrix written to file (title + header + body).
%
% USAGE
%   opt = []; opt.titleStr = 'LAVI | ASD vs NT | combined';
%   opt.csvpath = fullfile(env.paths.csv_log, 'lavi_summary.csv');
%   lavi_summary_table(roiLbl, laviByROI, opt);
%
% See also: lavi_roi_band_estimates, bandpower_summary_table, plotRaincloud

if nargin < 3, opt = struct(); end
n1 = getf(opt,'name1', laviByROI{1}(1).name);
n2 = getf(opt,'name2', laviByROI{1}(2).name);
titleStr = getf(opt,'titleStr','LAVI band summary');
csvpath  = getf(opt,'csvpath','');

% ---- columns: per band, peak frequency then peak LAVI value ----
E1     = laviByROI{1}(1);
bnames = E1.bandNames;
bdir   = E1.bandDir;
bedges = E1.bandEdges;
if isfield(E1,'bandMode'), bmode = E1.bandMode; else, bmode = 'hz'; end

% In 'relalpha' mode the band limits are individual, not imposed, so the
% header reports the OBSERVED median range pooled over every ROI, group and
% subject (marked "~") instead of a fixed window. In 'hz' mode it reports
% the requested window, which is what was actually searched.
obsLo = nan(1,numel(bnames)); obsHi = nan(1,numel(bnames));
if strcmp(bmode,'relalpha')
    for b = 1:numel(bnames)
        lo = []; hi = [];
        for r = 1:numel(laviByROI)
            for g = 1:numel(laviByROI{r})
                lo = [lo; laviByROI{r}(g).bandLo(:,b)]; %#ok<AGROW>
                hi = [hi; laviByROI{r}(g).bandHi(:,b)]; %#ok<AGROW>
            end
        end
        obsLo(b) = median(lo(isfinite(lo))); obsHi(b) = median(hi(isfinite(hi)));
    end
end

colName = {}; colGet = {};
for b = 1:numel(bnames)
    % Each column names the band's frequency span as well as its direction.
    % The span matters for reading the numbers: in 'hz' mode a value pinned
    % at an edge (e.g. a gamma peak at the top of 30-90 Hz) is the boundary
    % of the window, not a genuine spectral peak. The direction matters too -
    % a "peak" in a trough band is really the minimum LAVI reaches there, and
    % labelling both "peak" would misread the sign of the effect.
    if strcmp(bmode,'relalpha')
        bspan = sprintf('%s [rel %+d, ~%.1f-%.1f Hz]', bnames{b}, E1.bandRel(b), obsLo(b), obsHi(b));
    else
        bspan = sprintf('%s (%g-%g Hz)', bnames{b}, bedges(b,1), bedges(b,2));
    end
    colName{end+1} = sprintf('%s %s freq (Hz)', bspan, bdir{b});      %#ok<AGROW>
    colGet{end+1}  = @(E) E.peakFreq(:,b);                            %#ok<AGROW>
    colName{end+1} = sprintf('%s %s LAVI value', bspan, bdir{b});     %#ok<AGROW>
    colGet{end+1}  = @(E) E.peakVal(:,b);                             %#ok<AGROW>
end

% ---- ROI-level rhythmicity summaries, appended as the LAST columns -------
% Unlike everything above these are one number per subject (nSubj x 1) rather
% than one per band, so they are appended once instead of inside the band
% loop. They are built in lavi_roi_band_estimates from the significant
% extrema only, so a subject missing a whole side of the architecture is NaN
% here and drops out of the comparison - the per-column n= reported in the
% cell will therefore be smaller than for the band columns, which is the
% point: it says how many subjects actually had a usable architecture.
% The isfield guard keeps this working with a laviByROI saved before those
% fields existed.
if isfield(E1, 'laviRange')
    colName{end+1} = 'ROI rhythmicity range (max-min across bands)';    %#ok<AGROW>
    colGet{end+1}  = @(E) E.laviRange;                                  %#ok<AGROW>
    colName{end+1} = 'ROI rhythmicity contrast (mean peaks - mean troughs)'; %#ok<AGROW>
    colGet{end+1}  = @(E) E.laviContrast;                               %#ok<AGROW>
    colName{end+1} = 'ROI rhythmicity ratio (mean peaks / mean troughs)';    %#ok<AGROW>
    colGet{end+1}  = @(E) E.laviRatio;                                  %#ok<AGROW>
end

nRow = numel(roiLabels); nCol = numel(colName);
C = cell(nRow, nCol);
for r = 1:nRow
    E = laviByROI{r};
    for c = 1:nCol
        C{r,c} = cell_stat(colGet{c}(E(1)), colGet{c}(E(2)), n1, n2);
    end
end

% ---- console table (sanitized variable names) ----
Tdisp = cell2table(C, 'RowNames', roiLabels, ...
    'VariableNames', matlab.lang.makeValidName(colName));
fprintf('\n%s\n', titleStr);
disp(Tdisp);

% ---- file output: title row, blank row, header, body ----
header = [{'Location \ Estimate'}, colName];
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
