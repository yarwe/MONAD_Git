function stats = plotRaincloud_spec(cfg, dataByROI)
% PLOTRAINCLOUD_SPEC  Single raincloud panel: one band, one ROI, one measure.
%
% The focused counterpart of plotRaincloud. Instead of one figure per band
% with every ROI along the x-axis, this draws ONE axes for a single chosen
% band x ROI x measure, with the GROUPS along the x-axis. Each group gets the
% same raincloud as in plotRaincloud (half violin outline, subjects scattered
% inside, median line, mean +/- SD bar in a darker shade), and the
% between-group Welch t-test is marked above the pair with a bracket and
% stars (or a grey 'n.s.').
%
% Title: "LAVI <band> band | dataset: <datasetName> | <roi>"
%
% INPUTS
%   cfg.roiLabels    : 1 x R cellstr, one label per element of dataByROI. Required.
%   cfg.roi          : name of the ROI to plot, e.g. 'centralL'. Matched
%                      case-insensitively against cfg.roiLabels. Required.
%   cfg.band         : band name, e.g. 'alpha'. Matched against the bandNames
%                      in the data ignoring case and separators, so the
%                      in-between (trough) bands can be given as 'theta-alpha',
%                      'theta/alpha' or 'theta_alpha' (likewise 'delta-theta').
%                      With the default relalpha bands the choices are:
%                      delta, delta-theta, theta, theta-alpha, alpha, beta1,
%                      beta2, gamma1. Required.
%   cfg.measure      : 'peakFreq' or 'peakVal' (any field in the group structs).
%                      Shorthands: 'freq'/'frequency' -> 'peakFreq',
%                      'val'/'value'/'lavi' -> 'peakVal'. Default 'peakFreq'.
%   cfg.measureLabel : (optional) y-axis label. Default 'Peak frequency (Hz)'
%                      for peakFreq, 'LAVI value at peak' for peakVal; "peak"
%                      becomes "trough" for bands where a trough was sought.
%   cfg.datasetName  : (optional) dataset shown in the title, e.g.
%                      CFG_lavi.dataset_name ('TalKennet'). Default '' (omitted).
%   cfg.colors       : (optional) nGroups x 3 RGB, one row per group.
%   cfg.violinWidth  : (optional) half-violin width in x units. Default 0.35.
%   cfg.show_ns      : (optional) mark a non-significant result 'n.s.'. Default true.
%   cfg.newfig       : (optional) open a new figure. Default true; set false to
%                      draw into the current axes (e.g. a subplot).
%
%   dataByROI : 1 x R cell array as passed to plotRaincloud (e.g. laviByROI);
%               dataByROI{r} is a struct array, one element per group, with
%               .name, .bandNames, optional .bandDir, and an nSubj x nBands
%               matrix under the measure's field name.
%
% OUTPUT
%   stats : struct with .band .measure .roi .groups .n .mean .sd .cohend
%           .t .df .p (same fields as one element of plotRaincloud's output).
%
% USAGE
%   rcfg = [];
%   rcfg.roiLabels   = roiNames_lavi;
%   rcfg.roi         = 'centralL';
%   rcfg.band        = 'alpha';
%   rcfg.measure     = 'peakFreq';
%   rcfg.datasetName = CFG_lavi.dataset_name;
%   rcfg.colors      = [env.plots.lineASD; env.plots.lineNT];
%   st = plotRaincloud_spec(rcfg, laviByROI);
%
% See also: plotRaincloud, lavi_roi_band_estimates

% ---- Defaults / validation ----
if ~isfield(cfg,'roiLabels') || isempty(cfg.roiLabels)
    error('plotRaincloud_spec:noROILabels', 'cfg.roiLabels is required.');
end
if ~isfield(cfg,'roi') || isempty(cfg.roi)
    error('plotRaincloud_spec:noROI', 'cfg.roi (the ROI to plot) is required.');
end
if ~isfield(cfg,'band') || isempty(cfg.band)
    error('plotRaincloud_spec:noBand', 'cfg.band (the band to plot) is required.');
end
if ~isfield(cfg,'measure') || isempty(cfg.measure), cfg.measure = 'peakFreq'; end
if ~isfield(cfg,'measureLabel'), cfg.measureLabel = ''; end
if ~isfield(cfg,'datasetName'), cfg.datasetName = ''; end
if ~isfield(cfg,'violinWidth') || isempty(cfg.violinWidth), cfg.violinWidth = 0.35; end
if ~isfield(cfg,'show_ns') || isempty(cfg.show_ns), cfg.show_ns = true; end
if ~isfield(cfg,'newfig') || isempty(cfg.newfig), cfg.newfig = true; end

if numel(cfg.roiLabels) ~= numel(dataByROI)
    error('plotRaincloud_spec:roiLabelMismatch', ...
        'cfg.roiLabels must have one label per ROI (numel(dataByROI)=%d).', numel(dataByROI));
end

% Measure: accept the field name or a shorthand.
switch lower(cfg.measure)
    case {'freq','frequency','peakfreq'}, meas = 'peakFreq';
    case {'val','value','lavi','peakval'}, meas = 'peakVal';
    otherwise,                             meas = cfg.measure;
end
if isempty(cfg.measureLabel)
    switch meas
        case 'peakFreq', cfg.measureLabel = 'Peak frequency (Hz)';
        case 'peakVal',  cfg.measureLabel = 'LAVI value at peak';
        otherwise,       cfg.measureLabel = meas;
    end
end

% ROI and band lookups are case-insensitive: roiSet fields are 'centralL',
% but 'CentralL' is the natural way to type it.
rIdx = find(strcmpi(cfg.roiLabels, cfg.roi), 1);
if isempty(rIdx)
    error('plotRaincloud_spec:unknownROI', 'ROI "%s" not found. Available: %s', ...
        cfg.roi, strjoin(cfg.roiLabels, ', '));
end
E = dataByROI{rIdx};
roiName = cfg.roiLabels{rIdx};

bandNames = E(1).bandNames;
% Separators are ignored too, so the in-between bands can be written the
% way they are read: 'theta-alpha', 'theta/alpha' or 'theta alpha' all
% select 'theta_alpha' (likewise 'delta-theta' -> 'delta_theta').
normBand = @(s) lower(regexprep(char(s), '[\s_\-/]', ''));
bIdx = find(strcmp(cellfun(normBand, bandNames, 'UniformOutput', false), ...
                   normBand(cfg.band)), 1);
if isempty(bIdx)
    error('plotRaincloud_spec:unknownBand', 'Band "%s" not found. Available: %s', ...
        cfg.band, strjoin(bandNames, ', '));
end
bandName = bandNames{bIdx};
if ~isfield(E, meas)
    error('plotRaincloud_spec:unknownMeasure', 'Measure "%s" is not a field of the group data.', meas);
end

if isfield(E(1), 'bandDir'), dirWord = E(1).bandDir{bIdx}; else, dirWord = ''; end

nGroups = numel(E);
if nGroups < 2
    error('plotRaincloud_spec:needTwoGroups', 'Need >=2 groups to compare.');
end
groupNames = {E.name};
if isfield(cfg,'colors') && ~isempty(cfg.colors)
    colors = cfg.colors;
else
    colors = lines(nGroups);
end

% ---- draw ----
if cfg.newfig
    figure('Name', sprintf('%s band - %s - LAVI raincloud', bandName, roiName), ...
           'Color','w', 'Position', [80 80 460 560]);
end
ax = gca; hold(ax,'on');

% Each raincloud extends right of its anchor by violinWidth and has the
% mean/SD bar ~0.057 to the left, so shift the anchor left by half that span
% to centre the cloud on its x tick.
xShift = (cfg.violinWidth - 0.057)/2;
vals = cell(1, nGroups);
tickLbl = cell(1, nGroups);
for g = 1:nGroups
    v = E(g).(meas)(:, bIdx);
    v = v(~isnan(v));
    vals{g} = v;
    drawRaincloud(ax, g - xShift, v, colors(min(g,size(colors,1)),:), cfg.violinWidth);
    tickLbl{g} = sprintf('%s (N=%d)', dispName(groupNames{g}), numel(v));
end

xlim(ax, [0.4, nGroups+0.6]);
xticks(ax, 1:nGroups);
xticklabels(ax, tickLbl);
ylabel(ax, applyDir(cfg.measureLabel, dirWord));

ttl = sprintf('LAVI %s band', dispName(bandName));
if ~isempty(cfg.datasetName), ttl = sprintf('%s  |  dataset: %s', ttl, char(cfg.datasetName)); end
ttl = sprintf('%s  |  %s', ttl, dispName(roiName));
title(ax, ttl, 'FontSize', 11, 'FontWeight', 'bold');

% ---- stats + significance marker (groups 1 vs 2) ----
v1 = vals{1}; v2 = vals{2};
stats = struct('band', bandName, 'measure', meas, 'roi', roiName, ...
    'groups', {groupNames(1:2)}, 'n', [numel(v1) numel(v2)], ...
    'mean', [meanOrNaN(v1) meanOrNaN(v2)], 'sd', [stdOrNaN(v1) stdOrNaN(v2)], ...
    'cohend', NaN, 't', NaN, 'df', NaN, 'p', NaN);

% Pad from the real data range, not from ylim (which already carries
% MATLAB's auto-scale padding) so the marker sits just above the data.
allV = vertcat(vals{:});
if isempty(allV) || max(allV) == min(allV)
    yl = ylim(ax);
else
    yl = [min(allV) max(allV)] + 0.08*(max(allV)-min(allV))*[-1 1];
end
yr = yl(2)-yl(1); yb = yl(2) + 0.03*yr;

if numel(v1) >= 2 && numel(v2) >= 2
    [t, df, p, d] = welch_ttest(v1, v2);
    stats.cohend = d; stats.t = t; stats.df = df; stats.p = p;
    if p < 0.05 || cfg.show_ns
        % Bracket spanning the two groups, so the marker clearly refers to
        % the pair rather than to whichever cloud it happens to sit over.
        plot(ax, [1 1 2 2], [yb-0.015*yr, yb, yb, yb-0.015*yr], '-', ...
            'Color', [0.2 0.2 0.2], 'LineWidth', 0.9, 'HandleVisibility','off');
    end
    if p < 0.05
        text(ax, 1.5, yb + 0.005*yr, sigStars(p), 'HorizontalAlignment','center', ...
            'VerticalAlignment','bottom', 'FontSize',14, 'FontWeight','bold');
    elseif cfg.show_ns
        text(ax, 1.5, yb + 0.01*yr, 'n.s.', 'HorizontalAlignment','center', ...
            'VerticalAlignment','bottom', 'FontSize',9, 'Color',[0.45 0.45 0.45]);
    end
end
ylim(ax, [yl(1), yb + 0.10*yr]);
end

% ======================================================================= %
% The helpers below are copied from plotRaincloud (MATLAB local functions
% are not visible across files), so both plots draw identical rainclouds.
function drawRaincloud(ax, xc, v, clr, w)
if isempty(v), return; end
dark = clr * 0.40;

f = []; xi = [];
if numel(v) >= 3 && range(v) > 0 && exist('ksdensity','file')
    [f, xi] = ksdensity(v);
    f = f(:)'; xi = xi(:)';
    keep = xi >= min(v) & xi <= max(v);      % don't let the KDE tail run away
    f = f(keep); xi = xi(keep);
    if isempty(f) || max(f) <= 0
        f = []; xi = [];
    else
        f = f / max(f) * w;
        fill(ax, [xc, xc + f, xc], [xi(1), xi, xi(end)], [1 1 1], ...
            'FaceAlpha', 0.9, 'EdgeColor', clr, 'LineWidth', 1.8, ...
            'HandleVisibility','off');
    end
end

% --- rain: individual subjects, scattered inside the violin body ---
if isempty(f)
    wLocal = repmat(w*0.5, numel(v), 1);
else
    wLocal = interp1(xi, f, v, 'linear', 'extrap');
end
wLocal = max(wLocal(:), w*0.06);
px = xc + 0.10*wLocal + rand(numel(v),1) .* (0.80*wLocal);
scatter(ax, px, v, 16, clr, 'filled', ...
    'MarkerFaceAlpha', 0.55, 'MarkerEdgeColor','none', 'HandleVisibility','off');

% --- median: horizontal line across the violin at that value ---
med = median(v);
if isempty(f), wMed = w*0.6; else, wMed = interp1(xi, f, med, 'linear', 'extrap'); end
wMed = max(wMed, w*0.15);
plot(ax, [xc, xc + wMed], [med med], '-', 'Color', clr*0.55, 'LineWidth', 2.2, ...
    'HandleVisibility','off');

% --- mean +/- SD: error bar with caps, at the flat edge of the violin ---
mu = mean(v); sd = std(v);
xm  = xc - 0.035;
cap = 0.022;
plot(ax, [xm xm], [mu-sd mu+sd], '-', 'Color', dark, 'LineWidth', 1.2, 'HandleVisibility','off');
plot(ax, [xm-cap xm+cap], [mu-sd mu-sd], '-', 'Color', dark, 'LineWidth', 1.2, 'HandleVisibility','off');
plot(ax, [xm-cap xm+cap], [mu+sd mu+sd], '-', 'Color', dark, 'LineWidth', 1.2, 'HandleVisibility','off');
plot(ax, [xm-cap xm+cap], [mu mu], '-', 'Color', dark, 'LineWidth', 2.0, 'HandleVisibility','off');
end

% ======================================================================= %
function s = dispName(s)
% Underscores would render as TeX subscripts in titles/tick labels.
s = strrep(char(s), '_', '-');
end

% ======================================================================= %
function s = applyDir(s, dirWord)
% 'Peak frequency (Hz)' -> 'Trough frequency (Hz)' when a trough was sought.
if isempty(dirWord) || strcmpi(dirWord, 'peak'), return; end
s = regexprep(s, 'Peak', [upper(dirWord(1)) lower(dirWord(2:end))]);
s = regexprep(s, 'peak', lower(dirWord));
end

% ======================================================================= %
function m = meanOrNaN(v), if isempty(v), m = NaN; else, m = mean(v); end; end
function s = stdOrNaN(v),  if numel(v) < 2, s = NaN; else, s = std(v);  end; end

% ======================================================================= %
function [t, df, p, d] = welch_ttest(x, y)
% Welch's two-sample t-test (unequal variances) + Cohen's d (pooled SD).
x = x(~isnan(x)); y = y(~isnan(y));
nx = numel(x); ny = numel(y);
mx = mean(x);  my = mean(y);
vx = var(x);   vy = var(y);
se = sqrt(vx/nx + vy/ny);
t  = (mx - my) / se;
df = (vx/nx + vy/ny)^2 / ((vx/nx)^2/(nx-1) + (vy/ny)^2/(ny-1));
p  = 2 * (1 - tcdf(abs(t), df));
sp = sqrt(((nx-1)*vx + (ny-1)*vy) / (nx + ny - 2));
d  = (mx - my) / sp;
end

% ======================================================================= %
function s = sigStars(p)
if     p < 0.001, s = '***';
elseif p < 0.01,  s = '**';
elseif p < 0.05,  s = '*';
else,             s = 'n.s.';
end
end
