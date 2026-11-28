function [p, legend_names] = plotSpectrum(cfg, groups)
% PLOTSPECTRUM  Plot LAVI or FFT grand-average spectra for one or more groups.
%
% Plots the channel-averaged grand-average spectrum for each requested group,
% with a shaded standard-error band, on a log frequency axis. For LAVI it can
% optionally overlay the pink-noise reference line and its min/max envelope.
%
% INPUTS
%   cfg.dependant_variable : 'LAVI' or 'fft'. Which spectrum to plot. Default 'LAVI'.
%   cfg.plot_groups        : cellstr of group names to plot, e.g. {'ASD','NT'}.
%                            Pass a single name to plot one group only.
%   cfg.chosen_ch          : cellstr of channels to average over.
%   cfg.FOI                : frequency vector (x-axis), e.g. Lcfg.foi.
%   cfg.xfoi               : (optional) [lo hi] x-limits. Default [min max](FOI).
%   cfg.noise_var          : (optional, LAVI only) logical, overlay pink-noise
%                            reference + envelope. Default true.
%   cfg.noiseCh            : (optional, LAVI only) channel label for the pink-noise
%                            trace. Default 'Cz'.
%   cfg.noise_in_legend    : (optional, LAVI only) give the pink-noise traces a
%                            legend entry. Default false - they are still drawn,
%                            they just no longer crowd the legend.
%   cfg.newfig             : (optional) logical, open a new figure. Default true.
%   cfg.titleExtra         : (optional) extra title line, e.g. which dataset(s)
%                            the grand average pools ('dataset: OSF+TK').
%   cfg.nXTicks            : (optional) how many log-spaced x ticks to draw.
%                            Default 12; lower it (e.g. 6) when drawing into a
%                            small subplot, where 12 labels overlap.
%   cfg.clusterName        : (optional) cluster/ROI name, e.g. 'CentralL'. When
%                            given, it replaces the 'Electrodes: ...' line as
%                            the second title row. Default '' (list electrodes).
%   cfg.legendLoc          : (optional) legend Location. Default 'northwest'.
%   cfg.legendFontSize     : (optional) legend font size. Default: MATLAB's.
%   cfg.legendTitle        : (optional) title shown above the legend entries,
%                            e.g. which dataset(s) are plotted ('TalKennet
%                            dataset'). Default '' (no legend title).
%   cfg.ylab               : (optional) y-axis label. Defaults to 'LAVI', or
%                            'log_{10} power (\muV^2)' for fft - see the note
%                            on UNITS below.
%   cfg.xticks             : (optional) explicit x tick vector. By default
%                            round, log-friendly ticks (1 2 3 5 7 10 20 ...)
%                            are chosen inside cfg.xfoi.
%
% UNITS OF THE FFT SPECTRUM
%   The cleaned time-domain data is in MICROVOLTS, so the plotted value is
%   log10 of power in uV^2, PER FREQUENCY BIN. The chain is:
%     freq_analysis20.m   Fcfg.output = 'pow'  (method mtmfft, hanning taper,
%                                               pad nextpow2, 5 s windows)
%     create_datArr21.m   fftstrct = ft_freqanalysis(Fcfg, EEGtrl_clean)
%                         -> powspctrm = squared magnitude of the tapered FFT,
%                            i.e. uV^2, one value per requested foi bin
%     data_grandAvg22.m   grandAvg.powspctrm = log10(mean over subjects)
%       (or data_grandAvg22_multi.m for pooled datasets - same log10 step)
%
%   PER BIN is why the numbers look small against textbook band values. The
%   stored grid is the requested foi (here 1:0.5:90, so 0.5 Hz bins - the
%   nextpow2 padding refines the internal FFT but ft_freqanalysis returns only
%   the requested bins). Measured at Cz: alpha is ~0.105 uV^2 per bin, and the
%   10 bins spanning 8-13 Hz sum to ~1.05 uV^2 for the band. Read band totals
%   from computeBandPower (which sums exactly those bins), not off this axis.
%
%   The label is asserted from the preprocessing, not recovered from the file:
%   no chanunit survives ft_freqanalysis, so FFT_arr carries no unit of its
%   own. It is left as uV^2 rather than uV^2/Hz because the band sum above is
%   a plain bin sum, with no multiplication by bin width. OSF and TalKennet
%   agree to within ~10% (median alpha 0.1006 vs 0.1111 uV^2 at Cz), so they
%   are on a common scale and can be pooled.
%   cfg.exclude_subjects   : (optional) subject IDs to exclude from grand average. Accepts:
%                            - numbers: [101, 102, 103]
%                            - cell of strings: {'030801', '030802'} or {'A1', 'A2'}
%                            - empty: no exclusions (default)
%
%   groups : struct array with fields .name, .color, and (per dependent variable)
%            .ga_lavi/.data_lavi or .ga_fft/.data_fft. Each data element should have
%            .ID field with subject ID.
%
% OUTPUTS
%   p            : line handles used for the legend.
%   legend_names : matching legend text.
%
% Example (both groups, LAVI, with pink noise):
%   cfg = [];
%   cfg.dependant_variable = 'LAVI';
%   cfg.plot_groups = {'ASD','NT'};
%   cfg.chosen_ch   = chosen_ch;
%   cfg.FOI = Lcfg.foi; cfg.xfoi = [1 90];
%   cfg.noise_var = true; cfg.noiseCh = 'Cz';
%   plotSpectrum(cfg, groups);
%
% Example (FFT, no noise): cfg.dependant_variable='fft'; cfg.noise_var=false;

% ---- Defaults ----
if ~isfield(cfg, 'dependant_variable') || isempty(cfg.dependant_variable)
    cfg.dependant_variable = 'LAVI';
end
if ~isfield(cfg, 'plot_groups') || isempty(cfg.plot_groups)
    error('plotSpectrum:noGroups', 'cfg.plot_groups is required.');
end
if ~isfield(cfg, 'chosen_ch') || isempty(cfg.chosen_ch)
    error('plotSpectrum:noChannels', 'cfg.chosen_ch is required.');
end
if ~isfield(cfg, 'FOI') || isempty(cfg.FOI)
    error('plotSpectrum:noFOI', 'cfg.FOI (frequency vector) is required.');
end
if ~isfield(cfg, 'xfoi') || isempty(cfg.xfoi)
    cfg.xfoi = [min(cfg.FOI), max(cfg.FOI)];
end
if ~isfield(cfg, 'noiseCh') || isempty(cfg.noiseCh)
    cfg.noiseCh = 'Cz';
end
if ~isfield(cfg, 'newfig') || isempty(cfg.newfig)
    cfg.newfig = true;
end
if ~isfield(cfg, 'titleExtra') || isempty(cfg.titleExtra)
    cfg.titleExtra = '';
end
if ~isfield(cfg, 'nXTicks') || isempty(cfg.nXTicks)
    cfg.nXTicks = 12;
end
if ~isfield(cfg, 'legendLoc') || isempty(cfg.legendLoc)
    cfg.legendLoc = 'northwest';
end
if ~isfield(cfg, 'clusterName') || isempty(cfg.clusterName)
    cfg.clusterName = '';
end
if ~isfield(cfg, 'legendTitle') || isempty(cfg.legendTitle)
    cfg.legendTitle = '';
end
if ~isfield(cfg, 'legendFontSize'), cfg.legendFontSize = []; end
if ~isfield(cfg, 'xticks'), cfg.xticks = []; end
% Pink-noise traces are still drawn when noise_var is on; this only controls
% whether they also claim a legend entry. Off by default - they crowd the
% legend and are self-evident on the plot.
if ~isfield(cfg, 'noise_in_legend') || isempty(cfg.noise_in_legend)
    cfg.noise_in_legend = false;
end
% [ADDED] Subject exclusion option
if ~isfield(cfg, 'exclude_subjects') || isempty(cfg.exclude_subjects)
    cfg.exclude_subjects = [];
end

% Pink noise only applies to LAVI; force off for fft.
isLAVI = strcmp(cfg.dependant_variable, 'LAVI');
if ~isfield(cfg, 'ylab') || isempty(cfg.ylab)
    if isLAVI
        cfg.ylab = 'LAVI';
    else
        % log10 of FieldTrip 'pow'. Clean data is in microvolts, so this is
        % uV^2 per frequency bin - see the UNITS note in the help.
        cfg.ylab = 'log_{10} power (\muV^2)';
    end
end
if ~isfield(cfg, 'noise_var') || isempty(cfg.noise_var)
    cfg.noise_var = isLAVI;      % default: on for LAVI, off for fft
end
plot_noise = isLAVI && cfg.noise_var;

dependant_variable = cfg.dependant_variable;
plot_groups = cfg.plot_groups;
chosen_ch   = cfg.chosen_ch;
FOI         = cfg.FOI;
xfoi        = cfg.xfoi;
noiseCh     = cfg.noiseCh;

% Find noise channel index (only needed for LAVI + noise)
if plot_noise
    noiseChIdx = find(strcmp(noiseCh, groups(1).ga_lavi.noise.labels));
end

% --- Plots Setup --- %
if cfg.newfig; figure; end
hold on;
p = [];            % Line handles (for legend)
legend_names = {}; % Legend text

% --- Plot Groups (with per-group pink noise simulations) --- %
for i = 1:numel(plot_groups)
    % Which row corresponds to this group name?
    g_idx = find(strcmp({groups.name}, plot_groups{i}));
    % Select correct dependent variable struct
    if isLAVI
        G   = groups(g_idx).ga_lavi;
        dat = groups(g_idx).data_lavi;
    else
        G   = groups(g_idx).ga_fft;
        dat = groups(g_idx).data_fft;
    end

    % [ADDED] Handle subject exclusion
    dat_filtered = dat;  % Copy original data
    n_excluded = 0;
    if ~isempty(cfg.exclude_subjects)
        dat_filtered = filterExcludeSubjects(dat, cfg.exclude_subjects);
        n_excluded = numel(dat) - numel(dat_filtered);
        if n_excluded > 0
            fprintf('Group "%s": Excluded %d subject(s) from grand average\n', ...
                groups(g_idx).name, n_excluded);
        end
    end

    % Get chosen channels
    [~, chIdx] = ismember(chosen_ch, G.label(:,1));
    chIdx = chIdx(chIdx > 0);
    clr = groups(g_idx).color;

    % Centre + spread. Recompute straight from the per-subject spectra when
    % the stored grand average cannot be trusted for this call, namely:
    %   (a) it predates ci_lo/ci_hi (a stale ga_* left in the workspace from
    %       before those fields existed), or
    %   (b) subjects are being excluded - ga_* was built over EVERYONE, so
    %       reusing it would plot a curve that still contains the excluded
    %       subjects while reporting the reduced N.
    % The recomputation mirrors the stored path exactly (per-channel values
    % averaged in the same space, then across subjects), so a fresh ga_* and a
    % recomputed one agree to machine precision.
    stale = ~(isfield(G,'ci_lo') && isfield(G,'ci_hi'));
    if stale || n_excluded > 0
        [EA.powspctrm, EA.sd, ci_lo, ci_hi] = ...
            spectrumStats(dat_filtered, chosen_ch, isLAVI, numel(FOI));
    else
        EA.powspctrm = nanmean(G.powspctrm(chIdx,:), 1);
        EA.sd        = nanmean(G.sd(chIdx,:), 1);
        ci_lo        = nanmean(G.ci_lo(chIdx,:), 1);
        ci_hi        = nanmean(G.ci_hi(chIdx,:), 1);
    end

    % ----- PINK NOISE SIMULATIONS FOR THIS GROUP (if LAVI) ----- %
    if plot_noise
        % Get all 20 pink noise simulations (20 x 179 matrix)
        noise_all = G.noise.noise{noiseChIdx};  % Should be 20 x 179 (simulations x frequencies)

        % Make darker version of group color for pink noise
        clr_dark = clr * 0.5;  % Darker shade (50% of original RGB)

        % Plot all 20 simulations as thin lines with group color (darker)
        % noise_all is (20 simulations) x (179 frequencies)
        % Use FOI as the frequency vector (matches the 179 columns)
        FOI_row = FOI(:)';
        for sim = 1:size(noise_all, 1)
            % The traces are a visual reference, not a compared series. Only
            % the first is offered to the legend, and only when the caller
            % asks (cfg.noise_in_legend) - the entries otherwise double the
            % legend's height for something the reader can read off the plot.
            if sim == 1 && cfg.noise_in_legend
                h_noise = plot(FOI_row, noise_all(sim, :), 'Color', clr_dark, 'LineWidth', 0.7);
                p(end+1) = h_noise(1); %#ok<AGROW>
                legend_names{end+1} = sprintf('%s - Pink Noise (N=%d sims)', ...
                    groups(g_idx).name, size(noise_all, 1)); %#ok<AGROW>
            else
                plot(FOI_row, noise_all(sim, :), 'Color', clr_dark, 'LineWidth', 0.7, ...
                    'HandleVisibility', 'off');
            end
        end
    end

    % ----- Main LAVI/FFT line -----
    p(end+1) = plot(FOI, EA.powspctrm, 'LineWidth', 2.5, 'Color', clr); %#ok<AGROW>
    % [MODIFIED] Update legend to show final N after exclusion
    N_final = numel(dat_filtered);
    if n_excluded > 0
        legend_names{end+1} = sprintf('%s, N=%d (%d excluded)', groups(g_idx).name, N_final, n_excluded); %#ok<AGROW>
    else
        legend_names{end+1} = sprintf('%s, N=%d', groups(g_idx).name, N_final); %#ok<AGROW>
    end

    % ----- 95% CI band (ci_lo/ci_hi resolved above) -----
    ok = isfinite(ci_lo) & isfinite(ci_hi);   % linear-space lower bound can go <=0
    fill([FOI(ok), fliplr(FOI(ok))], [ci_lo(ok), fliplr(ci_hi(ok))], ...
        clr, 'FaceAlpha', 0.2, 'EdgeAlpha', 0.3, 'HandleVisibility', 'off');
end

% --- AXES, LABELS, LEGEND ---
xlabel('Frequency (Hz)');
ylabel(cfg.ylab);
if isLAVI, specName = 'LAVI Spectrum'; else, specName = 'Power Spectrum'; end
if ~isempty(cfg.clusterName)
    title_str = {specName, char(cfg.clusterName)};
else
    title_str = {specName, ['Electrodes: ' strjoin(chosen_ch, ', ')]};
end
if plot_noise
    title_str{end+1} = ['Pink Noise Electrode: ' noiseCh];
end
if ~isempty(cfg.titleExtra)
    title_str{end+1} = cfg.titleExtra;
end
title(title_str, 'FontSize', 12);
% X-axis log scale, with round tick values. Evenly spacing ticks in log space
% and rounding lands on values like 1.5 / 2.3 / 3.4; niceLogTicks instead picks
% from the round 1-2-3-5-7 x 10^k ladder, which is what a log axis conventionally
% uses and what stays readable when the labels are dense.
set(gca, 'XScale', 'log');
xlim(xfoi);
if ~isempty(cfg.xticks)
    xt = cfg.xticks(:)';
else
    xt = niceLogTicks(xfoi(1), xfoi(2), cfg.nXTicks);
end
xticks(xt);
xticklabels(compose('%g', xt));
xtickangle(0);
axis square;
% Legend
lgd = legend(p, legend_names, 'Location', cfg.legendLoc);
if ~isempty(cfg.legendFontSize), lgd.FontSize = cfg.legendFontSize; end
if ~isempty(cfg.legendTitle), title(lgd, char(cfg.legendTitle)); end
end

% ======================================================================= %
function [mu, sd, ci_lo, ci_hi] = spectrumStats(dat, chosen_ch, isLAVI, nFreq)
% Centre, SD across subjects and 95% CI, computed directly from the
% per-subject spectra in `dat` (already filtered for exclusions).
%
% Each subject is first reduced to one trace by averaging the chosen
% channels, IN THE SAME SPACE the statistics are taken in - log10 for the fft,
% linear for LAVI - so this matches what data_grandAvg22_multi stores:
% averaging over channels and over subjects commute, so mean-over-channels of
% the stored grand average equals mean-over-subjects of these per-subject
% traces. For the fft that makes the centre the geometric mean of power and
% sd a genuine spread in log10 units; for LAVI everything stays linear.
nS = numel(dat);
V  = nan(nS, nFreq);
for s = 1:nS
    d = dat{s};
    [tf, idx] = ismember(upper(chosen_ch), upper(d.label));
    idx = idx(tf);
    if isempty(idx), continue; end
    P = d.powspctrm(idx, :);
    if ~isLAVI, P = log10(P); end     % into log space BEFORE averaging channels
    V(s, :) = nanmean(P, 1);
end
n     = sum(~isnan(V), 1);
mu    = nanmean(V, 1);
sd    = nanstd(V, 0, 1);
se    = sd ./ sqrt(n);
ci_lo = mu - 1.96*se;
ci_hi = mu + 1.96*se;
end

% ======================================================================= %
function xt = niceLogTicks(lo, hi, nApprox)
% Round, log-friendly tick values inside [lo hi]: the 1-2-5 ladder per decade,
% widened to 1-2-3-5-7 only if that yields too few ticks. Every value stays a
% round number (never 1.5 / 2.3 / 3.4), and the range endpoints are included
% so the axis reads to its actual limits.
if ~(isfinite(lo) && isfinite(hi)) || lo <= 0 || hi <= lo
    xt = unique([lo hi]); return;
end
tiers = {[1 2 5], [1 2 3 5 7]};
xt = [];
for t = 1:numel(tiers)
    cand = [];
    for k = floor(log10(lo)):ceil(log10(hi))
        cand = [cand, tiers{t} * 10^k]; %#ok<AGROW>
    end
    xt = unique(cand(cand >= lo & cand <= hi));
    if numel(xt) >= nApprox, break; end
end
% Show the actual range endpoints as well, but only when they would not
% crowd the neighbouring ladder tick. Spacing has to be judged in LOG space:
% an upper limit of 58 sits just 0.065 decades from 50, so the two labels
% overlap, while 90 next to 70 (0.109) is comfortable. Anything closer than
% minSep decades loses to the round tick, which is the more useful label.
% 0.08 decades (a factor of ~1.20) is the useful cut: it drops 58 next to 50
% (0.065) while keeping 8 next to 10 (0.097), so a narrow range like [8 13]
% still shows where its axis starts.
minSep = 0.08;
if isempty(xt)
    xt = unique([lo hi]);
else
    if log10(xt(1)/lo)   > minSep, xt = [lo, xt]; end
    if log10(hi/xt(end)) > minSep, xt = [xt, hi]; end
end
xt = unique(round(xt, 2));
end

% ======================================================================= %
% [ADDED] Helper function to filter and exclude specific subjects
function dat_filtered = filterExcludeSubjects(dat, exclude_subjects)
% Filter data by excluding specified subject IDs
% Input:
%   dat              : cell array of FFT/LAVI struct, each with .ID field
%   exclude_subjects : subject IDs to exclude (numbers or strings)
% Output:
%   dat_filtered     : filtered data with excluded subjects removed

% Convert exclude_subjects to cell array of strings for flexible matching
exclude_list = exclude_subjects;
if isnumeric(exclude_list)
    exclude_list = cellfun(@num2str, num2cell(exclude_list), 'UniformOutput', false);
elseif ischar(exclude_list)
    exclude_list = {exclude_list};
elseif iscell(exclude_list)
    % Convert to strings if needed
    exclude_list = cellfun(@(x) iif(isnumeric(x), num2str(x), x), exclude_list, 'UniformOutput', false);
end

% Find subjects to keep
keep_idx = true(numel(dat), 1);
for i = 1:numel(dat)
    subj_id = dat{i}.ID;
    % Handle cell ID
    if iscell(subj_id)
        subj_id = subj_id{1};
    end
    % Convert to string
    subj_id_str = char(string(subj_id));

    % Check if this subject should be excluded
    if any(strcmp(subj_id_str, exclude_list))
        keep_idx(i) = false;
    end
end

% Return filtered data
dat_filtered = dat(keep_idx);
end

% ======================================================================= %
% [ADDED] Inline if function (helper)
function result = iif(condition, true_val, false_val)
if condition
    result = true_val;
else
    result = false_val;
end
end
