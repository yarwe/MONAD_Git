function [grandAvg] = data_grandAvg22(cfg,data)
%UNTITLED2 Summary of this function goes here
%   Detailed explanation goes here
chosen_ch = cfg.channel;
type = cfg.type;
% average over electrodes
cfg             = [];
cfg.channel     = chosen_ch;
cfg.avgoverchan = 'yes';
cfg.nanmean     = 'yes';

if strcmp(type, 'powspctrm')
    % average FFT over participants
    cfg2 = [];
    cfg2.keepindividual = 'yes';
    grandAvg = ft_freqgrandaverage(cfg2, data{:});

    % Statistics are taken on the per-subject LOG spectra, so the centre, the
    % SD and the CI are all in log10 units and mutually consistent.
    %
    % This previously stored sd = log10(std(P)), which is not a spread on the
    % log scale at all - log10 of a scale parameter. Being negative wherever
    % std(P) < 1 (in practice every bin), it inverted any mean +/- sd band
    % drawn from it. The centre also changes here, from log10(arithmetic mean)
    % to the mean of the logs, i.e. the GEOMETRIC mean, which sits lower.
    % data_grandAvg22_multi has the same behaviour and a cfg.stat_space option
    % if you need the arithmetic-mean centre back.
    P  = grandAvg.powspctrm;              % subj x chan x freq, linear uV^2
    Lg = log10(P);
    n      = squeeze(sum(~isnan(P), 1));
    mu_log = squeeze(nanmean(Lg, 1));
    sd_log = squeeze(nanstd(Lg, 0, 1));   % real SD across subjects, log10 uV^2
    se_log = sd_log ./ sqrt(n);

    grandAvg.powspctrm = mu_log;
    grandAvg.sd        = sd_log;          % same units as .powspctrm
    grandAvg.sd_log    = sd_log;
    grandAvg.sd_linear = squeeze(nanstd(P, 0, 1));   % same spread in uV^2
    grandAvg.n         = n;
    grandAvg.ci_lo     = mu_log - 1.96*se_log;
    grandAvg.ci_hi     = mu_log + 1.96*se_log;
    grandAvg.stat_space = 'log';
    grandAvg.ID = 'grandAvg';

elseif strcmp(type,'LAVI')
    % average LAVI over participants
    strct = data{1};
    allCels = cellfun(@(s) s.powspctrm, data, 'UniformOutput', false);
    allCels = cat(3, allCels{:});
    strct.powspctrm = nanmean(allCels, 3);
    strct.sd = nanstd(allCels, 0, 3);
    grandAvg = strct;

    avgNoise = cell(1, 11);
    for k = 1:11
        if length(data)<k
            break
        end
        % --- ADJUSTMENT HERE: Check if the fields exist before reading them --- %
        % This filters out the noisy-less dataset 2 participants dynamically
        has_noise = cellfun(@(s) isfield(s, 'noise') && isfield(s.noise, 'noise') && ~isempty(s.noise.noise), data);
        data_with_noise = data(has_noise);
        
        if ~isempty(data_with_noise)
            mats = cellfun(@(s) s.noise.noise{k}, data_with_noise, 'UniformOutput', false);
            avgNoise{k} = nanmean(cat(3, mats{:}), 3);
        else
            avgNoise{k} = NaN;
        end
        % --------------------------------------------------------------------- %
    end
    rowMax = cellfun(@(m) max(m, [], 1), avgNoise, 'UniformOutput', false);
    rowMin = cellfun(@(m) min(m, [], 1), avgNoise, 'UniformOutput', false);
    grandAvg.noise.noise = avgNoise;
    grandAvg.noise.max = rowMax;
    grandAvg.noise.min = rowMin;
    grandAvg.ID = 'grandAvg';
end
end

