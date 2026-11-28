function grandAvg = data_grandAvg22_multi(cfg, data)
% DATA_GRANDAVG22_MULTI  Grand-average LAVI/FFT spectra, aligned by channel NAME.
%
% Same purpose as data_grandAvg22 (used by groupDataByExperiment), but safe
% to call on a pool of participants from different montages, e.g.
% lavi_groups(i).data_lavi from loadLAVIGroupsMultiDataset with
% dataset='combined' (OSF 64ch + TalKennet 70ch).
%
% data_grandAvg22 does a raw cat(3, participant.powspctrm) across
% participants and indexes pink-noise simulations by a fixed position k
% (1:11) - both assume every participant's rows are in the same channel
% order/count. That is true within one dataset (all its participants share
% one preprocessing pipeline), but breaks the moment `data` mixes datasets:
% cat(3, ...) errors outright on the channel-count mismatch (64 vs 70), and
% even where it wouldn't error, the same row index can mean a different
% channel in each montage, so the average - and the noise channel picked by
% plotSpectrum's noiseChIdx - would silently be wrong.
%
% This version keeps only cfg.channel (matched case-insensitively per
% participant, since e.g. TalKennet's LAVI_arr stores 'IZ' where OSF has
% 'Iz' - see commonChannelLabels.m), in that fixed requested order, before
% averaging across participants; and matches pink-noise simulations by their
% own channel label (participant.noise.labels{k}), not by position k.
%
% INPUTS
%   cfg.channel : cellstr of channel labels to keep and average over per
%                 channel (e.g. the shared/common channel list across a
%                 combined pool - see commonChannelLabels). Every returned
%                 field is indexed in this order.
%   cfg.type    : 'LAVI' or 'powspctrm' (FFT) - same meaning as data_grandAvg22.
%   cfg.stat_space : ('powspctrm' only) the space the statistics are taken in.
%                 'log' (DEFAULT) averages each subject's log10 spectrum, so
%                 the centre, .sd and the CI are all in log10 units and
%                 mutually consistent; the centre is the geometric mean.
%                 'linear' keeps the centre at log10(arithmetic mean) and maps
%                 the CI endpoints through log10 (asymmetric band).
%                 See the note at the CI code below.
%   data        : cell array of LAVI_arr/FFT_arr participant structs.
%
% OUTPUT
%   grandAvg : struct with .label (= cfg.channel(:)), .powspctrm, .sd, .n,
%              .ci_lo, .ci_hi, .stat_space, .ID ('grandAvg'); for 'powspctrm'
%              also .freq, .sd_log and .sd_linear; for 'LAVI' also
%              .noise.noise/.labels/.max/.min, indexed by cfg.channel order
%              (channels with no simulated pink noise get NaN).
%
%              .sd is ALWAYS a real standard deviation across subjects, in the
%              same units as .powspctrm, so mean +/- sd is meaningful. For the
%              fft it is the SD of the per-subject log10 spectra (.sd_log);
%              .sd_linear is the same spread taken in linear uV^2 instead.
%              .ci_lo/.ci_hi are a 95% CI, again in the units of .powspctrm.
%
% USAGE
%   gacfg = []; gacfg.channel = lavi_commonChans; gacfg.type = 'LAVI';
%   lavi_groups(i).ga_lavi = data_grandAvg22_multi(gacfg, lavi_groups(i).data_lavi);
%   plotSpectrum(pcfg, lavi_groups);   % now has .ga_lavi, like groupDataByExperiment gives
%
% See also: data_grandAvg22 (the single-dataset original), plotSpectrum,
% commonChannelLabels, loadLAVIGroupsMultiDataset

chans = cfg.channel(:)';
nCh   = numel(chans);
type  = cfg.type;
nSubj = numel(data);
if isfield(cfg,'stat_space') && ~isempty(cfg.stat_space)
    statSpace = lower(char(cfg.stat_space));
else
    statSpace = 'log';
end

if strcmp(type, 'powspctrm')
    freq  = data{1}.freq(:)';
    nFreq = numel(freq);
    % Participants are pooled BIN BY BIN, so bin k must mean the same
    % frequency for everyone. It does here because create_datArr21 asked
    % ft_freqanalysis for the same foi in every dataset; each dataset then
    % snapped that request to its own achievable bins, which differ slightly
    % (OSF fs=512 lands on 1.000:0.5:90.000, TalKennet fs=1000 on
    % 0.977:0.488:89.966 - same 179 bins, at most ~0.06 Hz apart, an eighth
    % of a bin). Check it rather than assume it: a differing bin COUNT is
    % unpoolable, and a large offset would silently smear the spectra.
    nfq = cellfun(@(d) numel(d.freq), data);
    if numel(unique(nfq)) > 1
        error('data_grandAvg22_multi:freqCountMismatch', ...
            ['Participants have different numbers of frequency bins (%s). They ' ...
             'cannot be pooled bin-by-bin; recompute the FFTs on a common foi.'], ...
            mat2str(unique(nfq)));
    end
    dev = max(cellfun(@(d) max(abs(d.freq(:)' - freq)), data));
    binw = median(diff(freq));
    if dev > 0.5*binw
        warning('data_grandAvg22_multi:freqGridMismatch', ...
            ['Frequency grids differ by up to %.3g Hz (bin width %.3g Hz) across ' ...
             'participants. Bins are still pooled by index; check that the ' ...
             'datasets were computed on the same requested foi.'], dev, binw);
    end

    M = nan(nCh, nFreq, nSubj);
    for s = 1:nSubj
        [tf, idx] = ismember(upper(chans), upper(data{s}.label));
        M(tf, :, s) = data{s}.powspctrm(idx(tf), :);
    end
    % ---- centre + correctly propagated 95% CI on the log axis ----
    % The legacy data_grandAvg22 stored sd = log10(std) and callers then drew
    % mean +/- 1.96*sd/sqrt(N). That is not a confidence interval: log10 of a
    % scale parameter is not the spread on the log scale. On this data every
    % bin has std < 1, so log10(std) < 0 at all 179 bins and the "band" was
    % inverted everywhere. Both options below are real intervals:
    %
    %  'linear' (default) - mean and SE in LINEAR power, the two endpoints
    %      then mapped through log10. Centre stays log10(arithmetic mean),
    %      exactly as before, so existing curves are unchanged; only the band
    %      is fixed. It is ASYMMETRIC, which is what a symmetric linear
    %      interval genuinely looks like after a log transform.
    %  'log' - log10 each subject FIRST, then mean and SE. The band is
    %      symmetric and this is the common convention for spectra (power is
    %      ~log-normal across subjects), but the centre becomes the GEOMETRIC
    %      mean, which sits below the arithmetic one (here by ~0.4 log10 units,
    %      a factor of ~2.6). Choosing it changes the plotted curve, not just
    %      the shading.
    % Both SDs are genuine spreads ACROSS SUBJECTS, each computed from the
    % per-subject spectra - they differ only in the space they are taken in:
    %   sd_linear : std over subjects of P_i        -> uV^2
    %   sd_log    : std over subjects of log10(P_i) -> log10 uV^2, i.e. the
    %               units the spectrum is actually PLOTTED in
    % (The legacy log10(std(P_i)) was neither: log10 of a scale parameter is
    % not a spread on the log scale, and being negative wherever std < 1 it
    % inverted the band at every bin.)
    n      = sum(~isnan(M), 3);
    Lg     = log10(M);
    sd_lin = squeeze(nanstd(M,  0, 3));
    sd_log = squeeze(nanstd(Lg, 0, 3));

    switch statSpace
        case 'log'
            % Average the per-subject LOG spectra. Centre, SD and CI are then
            % all in log10 units and mutually consistent, so mean +/- sd and
            % mean +/- 1.96*sd/sqrt(n) both mean what they look like. The
            % centre is the GEOMETRIC mean of power.
            mu = squeeze(nanmean(Lg, 3));
            se = sd_log ./ sqrt(squeeze(n));
            grandAvg.powspctrm = mu;
            grandAvg.ci_lo     = mu - 1.96*se;
            grandAvg.ci_hi     = mu + 1.96*se;
            grandAvg.sd        = sd_log;
        case 'linear'
            % Centre is log10(ARITHMETIC mean); the CI is built in linear
            % power and its endpoints mapped through log10, so the band is
            % asymmetric. .sd is still reported as sd_log, because that is
            % the only spread expressible on the plotted axis - but the exact
            % interval here is ci_lo/ci_hi, not mean +/- sd.
            mu = squeeze(nanmean(M, 3));
            se = sd_lin ./ sqrt(squeeze(n));
            lo = mu - 1.96*se;  hi = mu + 1.96*se;
            lo(lo <= 0) = NaN;      % log10 undefined; drop rather than clamp
            grandAvg.powspctrm = log10(mu);
            grandAvg.ci_lo     = log10(lo);
            grandAvg.ci_hi     = log10(hi);
            grandAvg.sd        = sd_log;
        otherwise
            error('data_grandAvg22_multi:badStatSpace', ...
                'cfg.stat_space must be ''log'' or ''linear'', got ''%s''.', statSpace);
    end
    grandAvg.label      = chans(:);
    grandAvg.freq       = freq;
    grandAvg.n          = n;
    grandAvg.sd_log     = sd_log;
    grandAvg.sd_linear  = sd_lin;
    grandAvg.stat_space = statSpace;
    grandAvg.ID         = 'grandAvg';

elseif strcmp(type, 'LAVI')
    nFreq = size(data{1}.powspctrm, 2);
    M = nan(nCh, nFreq, nSubj);
    for s = 1:nSubj
        [tf, idx] = ismember(upper(chans), upper(data{s}.label));
        M(tf, :, s) = data{s}.powspctrm(idx(tf), :);
    end
    % LAVI is plotted on a linear y axis, so mean +/- 1.96*SE needs no
    % transform and the legacy .sd path was already correct here. ci_lo/ci_hi
    % are emitted anyway so plotSpectrum can use one code path for both.
    nL = sum(~isnan(M), 3);
    grandAvg.label     = chans(:);
    grandAvg.powspctrm = nanmean(M, 3);
    grandAvg.sd        = nanstd(M, 0, 3);
    grandAvg.n         = nL;
    seL                = grandAvg.sd ./ sqrt(nL);
    grandAvg.ci_lo     = grandAvg.powspctrm - 1.96*seL;
    grandAvg.ci_hi     = grandAvg.powspctrm + 1.96*seL;
    grandAvg.stat_space = 'linear';
    grandAvg.ID        = 'grandAvg';

    % ---- pink noise, matched by channel label (not position) ----
    has_noise  = cellfun(@(s) isfield(s,'noise') && isfield(s.noise,'noise') && ~isempty(s.noise.noise), data);
    data_noise = data(has_noise);
    avgNoise = cell(1, nCh); rowMax = cell(1, nCh); rowMin = cell(1, nCh);
    for c = 1:nCh
        mats = {};
        for s = 1:numel(data_noise)
            k = find(strcmpi(chans{c}, data_noise{s}.noise.labels), 1);
            if ~isempty(k)
                mats{end+1} = data_noise{s}.noise.noise{k}; %#ok<AGROW>
            end
        end
        if ~isempty(mats)
            avgNoise{c} = nanmean(cat(3, mats{:}), 3);
            rowMax{c}   = max(avgNoise{c}, [], 1);
            rowMin{c}   = min(avgNoise{c}, [], 1);
        else
            avgNoise{c} = NaN; rowMax{c} = NaN; rowMin{c} = NaN;
        end
    end
    grandAvg.noise.noise  = avgNoise;
    grandAvg.noise.labels = chans;
    grandAvg.noise.max    = rowMax;
    grandAvg.noise.min    = rowMin;

else
    error('data_grandAvg22_multi:badType', 'cfg.type must be ''LAVI'' or ''powspctrm''.');
end
end
