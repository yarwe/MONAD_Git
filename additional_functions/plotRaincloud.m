function stats = plotRaincloud(cfg, dataByROI)
% PLOTRAINCLOUD  Raincloud plots (half violin + individual points) by ROI and group.
%
% Produces ONE figure per band, with one subplot per requested measure.
% Inside a subplot the x-axis is the electrode cluster (ROI/location) and
% each cluster carries one raincloud per group: a half-violin (kernel
% density, the "cloud"), the individual subjects as points scattered inside
% it (the "rain"), a median line across the body, and a mean +/- SD error bar
% at its flat edge in a darker shade of the group colour. A significance
% marker over each cluster reports the between-group Welch t-test, as the
% FFT band-power ROI plots do.
%
% Statistics: Welch's two-sample t-test (unequal variances, appropriate for
% unequal group sizes), two-tailed; Cohen's d with the pooled SD. NaNs are
% dropped per group, so a subject missing an estimate for one band simply
% does not contribute to that band.
%
% INPUTS
%   cfg.roiLabels     : 1 x R cellstr, one label per ROI (x-tick labels). Required.
%   cfg.measures      : cellstr of field names to plot from each group struct,
%                       e.g. {'peakFreq','peakVal'}. Default {'peakFreq','peakVal'}.
%   cfg.measureLabels : cellstr of y-axis labels, one per measure. Default =
%                       cfg.measures.
%   cfg.bands         : 'all' (default) or a band name / cellstr of band names.
%   cfg.colors        : nGroups x 3 RGB, one row per group.
%   cfg.titleExtra    : (optional) string appended to each figure's suptitle,
%                       e.g. the dataset the data came from.
%   cfg.violinWidth   : (optional) half-violin width in x units. Default 0.16.
%   cfg.show_ns       : (optional) label non-significant clusters 'n.s.'.
%                       Default true; set false for stars-only, as in the
%                       published figure this is styled after.
%
%   dataByROI : 1 x R cell array; dataByROI{r} is a struct array with one
%               element per group, each having .name, .bandNames and a
%               nSubj x nBands matrix under every name in cfg.measures
%               (e.g. the output of lavi_roi_band_estimates per ROI).
%
% OUTPUT
%   stats : struct array (one per band x measure x ROI) with fields
%           .band .measure .roi .groups .n .mean .sd .cohend .t .df .p
%
% USAGE
%   rcfg = [];
%   rcfg.roiLabels     = roiNames_lavi;
%   rcfg.measures      = {'peakFreq','peakVal'};
%   rcfg.measureLabels = {'Peak frequency (Hz)','LAVI value at peak'};
%   rcfg.colors        = [env.plots.lineASD; env.plots.lineNT];
%   stats = plotRaincloud(rcfg, laviByROI);
%
% See also: lavi_roi_band_estimates, plotBandPower (the FFT ROI-mode plots
% this mirrors), lavi_summary_table

if ~isfield(cfg,'roiLabels') || isempty(cfg.roiLabels)
    error('plotRaincloud:noROILabels', 'cfg.roiLabels is required.');
end
if ~isfield(cfg,'measures') || isempty(cfg.measures)
    cfg.measures = {'peakFreq','peakVal'};
end
if ~isfield(cfg,'measureLabels') || isempty(cfg.measureLabels)
    cfg.measureLabels = cfg.measures;
end
if ~isfield(cfg,'bands') || isempty(cfg.bands), cfg.bands = 'all'; end
if ~isfield(cfg,'titleExtra'), cfg.titleExtra = ''; end
if ~isfield(cfg,'violinWidth') || isempty(cfg.violinWidth), cfg.violinWidth = 0.26; end
if ~isfield(cfg,'show_ns') || isempty(cfg.show_ns), cfg.show_ns = true; end

roiLabels = cfg.roiLabels;
nROI = numel(dataByROI);
if numel(roiLabels) ~= nROI
    error('plotRaincloud:roiLabelMismatch', ...
        'cfg.roiLabels must have one label per ROI (numel(dataByROI)=%d).', nROI);
end
nGroups = numel(dataByROI{1});
if nGroups < 2
    error('plotRaincloud:needTwoGroups', 'Need >=2 groups per ROI to compare.');
end

bandNames = dataByROI{1}(1).bandNames;
if ischar(cfg.bands) && strcmpi(cfg.bands,'all')
    plotBands = bandNames;
elseif ischar(cfg.bands)
    plotBands = {cfg.bands};
else
    plotBands = cfg.bands;
end

if isfield(cfg,'colors') && ~isempty(cfg.colors)
    colors = cfg.colors;
else
    colors = lines(nGroups);
end

groupNames = {dataByROI{1}.name};
stats = struct('band',{},'measure',{},'roi',{},'groups',{},'n',{}, ...
               'mean',{},'sd',{},'cohend',{},'t',{},'df',{},'p',{});

% Where each group sits inside its ROI cluster. Each raincloud is drawn
% asymmetrically about its anchor - the violin body extends right by
% violinWidth, the red mean/SD bar sits ~0.057 to the left - so the anchors
% are shifted left by half that span to keep the pair visually centred on
% the ROI's x tick.
clusterW = 0.72;
gOffset = ((1:nGroups) - (nGroups+1)/2) * (clusterW / nGroups) ...
          - (cfg.violinWidth - 0.057)/2;

% Widen the figure with the number of clusters: at a fixed width, many
% clusters squeeze each raincloud into an unreadable sliver.
subW = max(430, 78*nROI);

for bi = 1:numel(plotBands)
    bIdx = find(strcmp(bandNames, plotBands{bi}), 1);
    if isempty(bIdx)
        warning('plotRaincloud:unknownBand','Band "%s" not found; skipping.', plotBands{bi});
        continue
    end

    % Which extremum this band actually sought, so the labels can say
    % "trough" where a trough was sought. Without this a delta panel reads
    % "Peak frequency" while the numbers in it are trough frequencies.
    if isfield(dataByROI{1}(1), 'bandDir')
        dirWord = dataByROI{1}(1).bandDir{bIdx};
    else
        dirWord = '';
    end

    figure('Name', sprintf('%s band - LAVI rainclouds', plotBands{bi}), ...
           'Color','w', 'Position', [40 60 subW*numel(cfg.measures) 620]);

    for mi = 1:numel(cfg.measures)
        meas = cfg.measures{mi};
        ax = subplot(1, numel(cfg.measures), mi); hold(ax,'on');

        % ---- gather + draw ----
        vals = cell(nROI, nGroups);
        for r = 1:nROI
            E = dataByROI{r};
            for g = 1:nGroups
                v = E(g).(meas)(:, bIdx);
                v = v(~isnan(v));
                vals{r,g} = v;
                drawRaincloud(ax, r + gOffset(g), v, ...
                    colors(min(g,size(colors,1)),:), cfg.violinWidth);
            end
        end

        xlim(ax, [0.5, nROI+0.5]);
        xticks(ax, 1:nROI);
        xticklabels(ax, cellfun(@dispName, roiLabels, 'UniformOutput', false));
        xtickangle(ax, 25);
        measLbl = applyDir(cfg.measureLabels{mi}, dirWord);
        ylabel(ax, measLbl);
        title(ax, sprintf('%s %s by location', dispName(plotBands{bi}), measLbl), 'FontSize', 10);

        % Legend from proxy handles, with AutoUpdate off so the significance
        % brackets drawn below are not swept in as extra entries. Placed
        % OUTSIDE the axes: 'best' puts it inside, where it covers the
        % significance brackets of the right-most clusters.
        legH = gobjects(1,nGroups);
        for g = 1:nGroups
            legH(g) = plot(ax, nan, nan, 'o', 'MarkerFaceColor', colors(min(g,size(colors,1)),:), ...
                'MarkerEdgeColor','none','LineStyle','none');
        end
        lgd = legend(ax, legH, groupNames, 'Location','northoutside', ...
                     'Orientation','horizontal');
        lgd.AutoUpdate = 'off';

        % ---- stats + significance brackets ----
        % Pad from the real data range, not from ylim (which already carries
        % MATLAB's auto-scale padding) so the stars sit just above the data.
        allV = vertcat(vals{:});
        if isempty(allV) || max(allV) == min(allV)
            yl = ylim(ax);
        else
            dmin = min(allV); dmax = max(allV);
            yl = [dmin dmax] + 0.08*(dmax-dmin)*[-1 1];
        end
        yr = yl(2)-yl(1); yb = yl(2) + 0.03*yr;

        for r = 1:nROI
            v1 = vals{r,1}; v2 = vals{r,2};
            k = numel(stats)+1;
            stats(k).band = plotBands{bi}; stats(k).measure = meas;
            stats(k).roi = roiLabels{r};   stats(k).groups = groupNames;
            stats(k).n = [numel(v1) numel(v2)];
            stats(k).mean = [meanOrNaN(v1) meanOrNaN(v2)];
            stats(k).sd   = [stdOrNaN(v1)  stdOrNaN(v2)];
            if numel(v1) < 2 || numel(v2) < 2
                stats(k).cohend = NaN; stats(k).t = NaN; stats(k).df = NaN; stats(k).p = NaN;
                continue
            end
            [t, df, p, d] = welch_ttest(v1, v2);
            stats(k).cohend = d; stats(k).t = t; stats(k).df = df; stats(k).p = p;

            % Marker only, no bracket line - as in the reference figure.
            % Significant results get bold stars; non-significant ones a small
            % grey 'n.s.' so a null result stays distinguishable from a
            % cluster that simply had too little data to test.
            % Centre the marker on the pair's VISUAL centre, undoing the
            % left shift applied to the anchors above.
            xmid = mean([r + gOffset(1), r + gOffset(2)]) + (cfg.violinWidth - 0.057)/2;
            if p < 0.05
                text(ax, xmid, yb, sigStars(p), 'HorizontalAlignment','center', ...
                    'VerticalAlignment','baseline', 'FontSize',13, 'FontWeight','bold');
            elseif cfg.show_ns
                text(ax, xmid, yb, 'n.s.', 'HorizontalAlignment','center', ...
                    'VerticalAlignment','baseline', 'FontSize',8, 'Color',[0.45 0.45 0.45]);
            end
        end
        ylim(ax, [yl(1), yb + 0.09*yr]);
    end

    sg = sprintf('%s band - LAVI across locations', dispName(plotBands{bi}));
    if ~isempty(dirWord), sg = sprintf('%s (%s sought)', sg, dirWord); end
    if ~isempty(cfg.titleExtra), sg = sprintf('%s  |  %s', sg, cfg.titleExtra); end
    sgtitle(sg, 'FontWeight','bold');
end
end

% ======================================================================= %
function drawRaincloud(ax, xc, v, clr, w)
% One raincloud at x position xc, styled after the published figure this
% mirrors: a half violin drawn as a thick coloured OUTLINE over a near-white
% fill, with the individual subjects scattered INSIDE that outline, a
% horizontal median line across the body, and the mean +/- SD as an error bar
% at the flat edge, in a darker shade of the group's colour.
%
% Points are placed inside by scaling each one's jitter to the violin's
% LOCAL width at that subject's value (interpolated from the same KDE that
% drew the outline), so the scatter follows the shape of the distribution
% instead of spilling outside it where the violin is narrow.
if isempty(v), return; end
% Mean/SD bar in a darker shade of the group's own colour, so the marker
% reads as belonging to that group rather than as a separate series.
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
        % Near-white body so the coloured outline carries the shape (a
        % saturated fill hides both the outline and the points inside it).
        fill(ax, [xc, xc + f, xc], [xi(1), xi, xi(end)], [1 1 1], ...
            'FaceAlpha', 0.9, 'EdgeColor', clr, 'LineWidth', 1.8, ...
            'HandleVisibility','off');
    end
end

% --- rain: individual subjects, scattered inside the violin body ---
if isempty(f)
    wLocal = repmat(w*0.5, numel(v), 1);     % no KDE: fall back to a plain column
else
    wLocal = interp1(xi, f, v, 'linear', 'extrap');
end
wLocal = max(wLocal(:), w*0.06);
px = xc + 0.10*wLocal + rand(numel(v),1) .* (0.80*wLocal);
scatter(ax, px, v, 13, clr, 'filled', ...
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
plot(ax, [xm xm], [mu-sd mu+sd], '-', 'Color', dark, 'LineWidth', 1.2, ...
    'HandleVisibility','off');
plot(ax, [xm-cap xm+cap], [mu-sd mu-sd], '-', 'Color', dark, 'LineWidth', 1.2, ...
    'HandleVisibility','off');
plot(ax, [xm-cap xm+cap], [mu+sd mu+sd], '-', 'Color', dark, 'LineWidth', 1.2, ...
    'HandleVisibility','off');
plot(ax, [xm-cap xm+cap], [mu mu], '-', 'Color', dark, 'LineWidth', 2.0, ...
    'HandleVisibility','off');
end

% ======================================================================= %
function s = dispName(s)
% Band and ROI names go into titles and tick labels, which MATLAB renders
% with the TeX interpreter: an underscore there starts a subscript, so
% 'delta_theta' draws as "delta" + subscript t + "heta". Hyphens read the
% same and are inert, so swap them for display only - the underlying field
% names are untouched and still index the data.
s = strrep(char(s), '_', '-');
end

% ======================================================================= %
function s = applyDir(s, dirWord)
% Swap the word "peak" in a measure label for the extremum actually sought,
% preserving capitalisation ('Peak frequency (Hz)' -> 'Trough frequency
% (Hz)', 'LAVI value at peak' -> 'LAVI value at trough').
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
