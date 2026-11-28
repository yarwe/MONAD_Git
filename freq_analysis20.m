%% Clear all 
clear all;
clc; close all;

%% load enviroment and folder paths according to the experiment
% The experiment (and the MONAD_Git folder) are set in config_local.m,
% see config_template.m. Experiment names: 'OSF', 'TalKennet',
% 'NMSG', 'SFARI_EEG_multi',
% 'IAASA' (Influence of Attention and Aroudal on Sensory Abnormailities...)
% Pardigm- 'tactile','auditory', 'simple', 'rest' etc.

env = setupEnviroment11();
cd(env.paths.git)
addpath(env.paths.extra_func); addpath(fullfile(env.paths.ft_path, 'external', 'eeglab'));

% clean previous data to not create confusions
clear EEG pEEG_zclean pEEG_mcleanCh pEEG pEEG_mclean man_art2 man_art comp badCh Mart dat_after_ICA
% clear weird stuff that comes when you load EEGlab data
clear ALLEEG ALLCOM ALLEEG CURRENTSTUDY CURRENTSET globalvars LASTCOM PLUGINLIST STUDY TMPEEG tmpEEG filename

addpath(env.paths.LAVI);

%% Add relevant paths- e.g., LAVI etc.
addpath(env.paths.LAVI)

%% Set parameters for LAVI and FFT
clc;

foi = 1:0.5:90;

% set LAVI parameters
Lcfg = [];
Lcfg.foi = foi;
Lcfg.lag = 1.5;
Lcfg.width = 5;
Lcfg.fs    = env.data.fsample;

% If was down-sample
if Lcfg.fs>800  
    Lcfg.fs = Lcfg.fs/2;
    warning('Sampling rate was higher than accepted, assumed half of it.')
end

% set fft parameters
Fcfg = [];
Fcfg.foi = foi;
Fcfg.output = 'pow';
Fcfg.channel ='all' ;
Fcfg.method  = 'mtmfft';
Fcfg.pad = 'nextpow2';
Fcfg.taper   = 'hanning';

%% Add participants to LAVI/fft arrays
% creates a cell array. for each participant, a cell is created with his
% LAVI and FFT analyses.
% cfg.prev  whether to add a new participant to a previous cell array or to
%           runn all the participants and create a new cell array for all
%           of them.
% cfg.Lcfg  the Lavi cfg with the parameters chosen above.
% cfg.Fcfg  the Fft cfg with the parameters chosen above.
% return:   1. LAVI_arr: a cell array with the LAVI analysis of each
%              participant. Each cell of the array contains:
%                  - ID: the ID of the participant
%                  - noise: a sturcture containing pink noise
%                    stimulations for this participant.
cfg = [];
cfg.env = env;
cfg.Lcfg = Lcfg;
cfg.Fcfg = Fcfg;
cfg.prev = 'all'; % add to existing dataframe? 'add' = (add to df), 'all' = run all participants
[LAVI_arr, FFT_arr] = create_datArr21(cfg);

%% load LAVI/fft participant arrays
LAVI_arr = load([env.paths.preproc 'LAVI_arr']).LAVI_arr;
FFT_arr  = load([env.paths.preproc 'FFT_arr']).FFT_arr;
N = length(LAVI_arr);
nchans=length(LAVI_arr{1}.label);

%% Division to groups (ASD, NT, SCZ) - LAVI and FFT with grand averages
exp_groups = {'ASD', 'NT'};
groups = groupDataByExperiment(env, LAVI_arr, FFT_arr, exp_groups);

%% Possible channel clusters
% chosen_ch = {'Cz', 'C1', 'C2', 'FCz', 'FC1', 'FC2'};
% pari_chans={'P1', 'P2', 'Pz', 'P3', 'P4', 'CP1','CPz', 'CP2', 'CP3', 'CP4'}; % Parietal channels
% occi_chans={'O1', 'Oz', 'O2'}; % Occipital
% pari_occi_chans={'PO3', 'POz', 'PO4', 'PO7', 'PO8'}; %Parieto-Occipital
% central_chans={'Cz', 'C1', 'C2', 'C3', 'C4'};
% post_mid={'CPz', 'Pz', 'POz', 'Oz'};
% post_left={'CP3', 'P3', 'P7','TP7', 'PO7', 'O1'};
% post_right={'CP4', 'P4', 'P8','TP8', 'PO8', 'O2'};
% According to the paper of Shen et al. (2023), "resting-state activity in children.."
% Parietal ROI (For Low-Alpha: 8–9 Hz); 
% Ventral / Occipital-Temporal ROI (For High-Alpha: 11–12 Hz)
% Central ROI (For Control / Topography Checks)

%% Choose noise channel for LAVI
noise_chan = 'Cz';

%% Dataset selection for LAVI-based analysis (OSF / TalKennet / combined)
% Everything from here down that works off LAVI_arr (border/peak detection,
% the alpha-peak and delta-trough group comparisons, and their plots) can run
% on OSF alone, TalKennet alone, or a pool of both -- independent of
% whichever single experiment config_local.m/setupEnviroment11 loaded above
% (that env/LAVI_arr/groups pair still drives plotSpectrum, the FFT
% recording-time check, and the single-subject LAVI/FFT plots further down,
% which stay tied to one dataset at a time -- same split as CFG_fft above).
%
% Sampling rate (512 Hz OSF vs 1000 Hz TalKennet) does not matter for
% pooling: LAVI_arr{i}.powspctrm is already sampled onto the shared foi grid
% regardless of native fs. Electrode count (64 vs 70) does not matter either,
% since channels are always selected by name; 64 of TalKennet's 70 channels
% share a label with OSF. Group membership (ASD/NT) is resolved separately
% per dataset before pooling, since OSF uses the ID-letter method and
% TalKennet uses its CSV lookup table.
CFG_lavi = [];
CFG_lavi.dataset    = 'TalKennet';   % 'OSF' | 'TalKennet' | 'combined'

if strcmpi(CFG_lavi.dataset, 'OSF')
    CFG_lavi.dataset_name='Sarah Haigh';
elseif strcmpi(CFG_lavi.dataset, 'TalKennet')
    CFG_lavi.dataset_name='Tal Kenet';
elseif strcmpi(CFG_lavi.dataset, 'combined')
    CFG_lavi.dataset_name='Combined';
end

CFG_lavi.exp_groups = {'ASD', 'NT'};
CFG_lavi.dataRoot   = env.paths.data;
[LAVI_arr_multi, lavi_groups] = loadLAVIGroupsMultiDataset(CFG_lavi);

% Channels shared by every pooled participant, used below in place of
% env.lay.label so the "all channels" pass and its ch_idx stay correct
% regardless of which dataset(s) LAVI_arr_multi actually contains (env.lay
% reflects only the single dataset config_local.m points at).
lavi_commonChans = commonChannelLabels(lavi_groups, 'data_lavi');

% Grand averages (needed by plotSpectrum, as .ga_lavi). groupDataByExperiment's
% data_grandAvg22 does a raw cat(3, participant.powspctrm) across
% participants and matches pink-noise sims by a fixed position - both assume
% every participant shares the same channel order/count, which OSF (64ch)
% and TalKennet (70ch) don't. data_grandAvg22_multi aligns everything by
% channel NAME instead, over the shared channel set, so it works whether
% lavi_groups is one dataset or the combined pool.
for i = 1:numel(lavi_groups)
    gacfg = []; gacfg.channel = lavi_commonChans; gacfg.type = 'LAVI';
    lavi_groups(i).ga_lavi = data_grandAvg22_multi(gacfg, lavi_groups(i).data_lavi);
end

%% find LAVI peaks
% The freq_range below is ABBA's ALPHA ANCHOR, not a band of interest: ABBA
% finds the strongest peak inside it, calls that band alpha, and numbers every
% other band relative to it (column 10, Rel_alpha) - which is what the
% band-estimate block near the end of this script uses to identify bands.
% The LAVI paper uses 6-14 Hz for this. On the combined dataset that leaves
% only 1.6% of subject-channels without an anchor, against 5.1% for an 8-13 Hz
% window; a channel with no anchor loses its band identities entirely, so the
% wider paper range is the right one.
lavi_anchor = [6 14];

% Upper frequency cap for the LAVI analysis AND its plots. Two distinct
% effects, both driven from here:
%   - passed to findLAVIBorders as cfg.fmax, it crops the rhythmicity profile
%     before bands are detected, so it genuinely changes them;
%   - used as the plot xlim below, it sets what the spectra show.
% Set it BELOW the line-noise frequency (60 Hz in both datasets, so 58) to
% keep mains out of the highest band: that band absorbs everything up to the
% cap, and at the full 90 Hz it runs 25.5-54 Hz (median) and exceeds 40 Hz in
% 80% of channel-cases, straddling 60 Hz for many subjects.
% Set to max(foi) for the previous, uncapped behaviour.
lavi_fmax = 58;

% For all (shared) channels
cfg = [];
cfg.channels = lavi_commonChans;
cfg.use_noise_limits = true;
cfg.noise_channel = noise_chan;
cfg.freq_range = lavi_anchor;
cfg.fmax = lavi_fmax;
[borders_all_subj, sigVect_all_subj] = findLAVIBorders(cfg, LAVI_arr_multi, foi);

% % Average for central channels
% cfg = [];
% cfg.channels = chosen_ch;
% cfg.use_noise_limits = true;
% cfg.noise_channel = noise_chan;
% cfg.freq_range = lavi_anchor;
% cfg.fmax = lavi_fmax;
% cfg.average_channels = true;
% [borders_central_subj, sigVect_central_subj] = findLAVIBorders(cfg, LAVI_arr_multi, foi);
% 
% % Average for left posterior channels
% cfg = [];
% cfg.channels = post_left;
% cfg.use_noise_limits = true;
% cfg.noise_channel = noise_chan;
% cfg.freq_range = lavi_anchor;
% cfg.fmax = lavi_fmax;
% cfg.average_channels = true;
% [borders_lp_subj, sigVect_lp_subj] = findLAVIBorders(cfg, LAVI_arr_multi, foi);

%% Dataset selection for FFT-based band-power analysis (OSF / TalKennet / combined)
% Everything from here down that works off FFT_arr (band power, peak alpha
% frequency, and the summary table below) can run on OSF alone, TalKennet
% alone, or a pool of both -- independent of whichever single experiment
% config_local.m/setupEnviroment11 loaded above (that env/LAVI_arr/FFT_arr
% pair still drives the LAVI sections and single-subject plots later in this
% script, which stay tied to one dataset at a time).
%
% OSF (64 chan, fs=512) and TalKennet (70 chan, fs=1000) differ in montage
% and sampling rate, but FFT_arr already stores each participant's own power
% spectrum + frequency vector + channel labels, so band-power integration is
% done per participant and pooling the two datasets is safe; 64 of
% TalKennet's 70 channels share a label with OSF, which covers every ROI
% cluster defined above (chosen_ch, pari_chans, etc.).
CFG_fft = [];
CFG_fft.dataset    = 'TalKennet';   % 'OSF' | 'TalKennet' | 'combined'

if strcmpi(CFG_fft.dataset, 'OSF')
    CFG_fft.dataset_name='Sarah Haigh';
elseif strcmpi(CFG_fft.dataset, 'TalKennet')
    CFG_fft.dataset_name='Tal Kenet';
elseif strcmpi(CFG_fft.dataset, 'combined')
    CFG_fft.dataset_name='Combined';
end

CFG_fft.exp_groups = {'ASD', 'NT'};
CFG_fft.dataRoot   = env.paths.data;
CFG_fft.run_label  = '';           % optional tag added to output filenames (keep runs separate)
fftGroups = loadFFTGroupsMultiDataset(CFG_fft);

% Channels shared by every pooled participant, and the FFT grand averages
% built over them (.ga_fft), so plotSpectrum can plot fftGroups the same way
% it plots lavi_groups. As on the LAVI side, groupDataByExperiment's
% data_grandAvg22 cannot be reused here: it pools participants by channel
% POSITION, which breaks across OSF's 64-channel and TalKennet's 70-channel
% montages. data_grandAvg22_multi aligns by channel NAME instead.
fft_commonChans = commonChannelLabels(fftGroups, 'data_fft');
for i = 1:numel(fftGroups)
    gacfg = []; gacfg.channel = fft_commonChans; gacfg.type = 'powspctrm';
    fftGroups(i).ga_fft = data_grandAvg22_multi(gacfg, fftGroups(i).data_fft);
end

%% Region of interest
roiSet = struct( ...
    'anteriorL',{{'Fp1','AF7','AF3','F7','F5','F3','F1'}},...
    'anteriorM',{{'Fpz','AFz','Fz'}},...
    'anteriorR',{{'Fp2','AF4','AF8','F2','F4','F6','F8'}},...
    'centralL', {{'FT7','FC5','FC3','FC1','T7','C5','C3','C1'}} ,...
    'centralM',{{'FCz','Cz','CPz'}},...
    'centralR', {{'FC2','FC4','FC6','FT8','C2','C4','C6','T8'}},...
    'posteriorL',{{'TP7','CP5','CP3','CP1','P9','P7','P5','P3','P1','PO7','PO3','O1'}},...
    'posteriorM', {{'Pz','POz','Oz','Iz'}},...
    'posteriorR', {{'CP2','CP4','CP6','TP8','P2','P4','P6','P8','P10','PO4','PO8','O2'}});

% roiSet = struct( ...
%     'frontal',{{'Fp1','Fpz','Fp2','AF7','AF3','AFz','AF4','AF8','F7','F5','F3','F1','Fz','F2','F4','F6','F8'}},...
%     'central',   {{'FC3','FC1','FCz','FC2','FC4','C3','C1','Cz','C2','C4','CP1','CPz','CP2'}}, ...
%     'temporalL', {{'FT7','FC5','T7','C5','TP7','CP5','P7','P9'}},...
%     'temporalR', {{'FT8','FC6','T8','C6','TP8','CP6','P8','P10'}},...
%     'parietal', {{'CP3','CP4','P5','P3','P1','Pz','P2','P4','P6'}},...
%     'occipital', {{'PO7','PO3','POz','PO4','PO8','O1','Oz','O2','Iz'}}, ...
%     'wholehead', 'all');


%% plotting
% Plots LAVI or FFT grand-average spectra for the chosen groups via plotSpectrum.
% pcfg.dependant_variable : 'fft' or 'LAVI', which spectrum to plot
% pcfg.plot_groups        : which groups to plot (ASD, NT, SCZ)
% pcfg.chosen_ch          : channels to plot (averaged if more than one)
% pcfg.noise_var          : whether to plot the pink noise simulations (LAVI only)
% pcfg.noiseCh            : which channel's pink noise to show
pcfg = [];
pcfg.dependant_variable = 'LAVI';   % 'LAVI' or 'fft'
if strcmpi(pcfg.dependant_variable, 'fft')
    dataset_to_plot=fftGroups;
    pcfg.legendTitle=CFG_fft.dataset_name;
    pcfg.legendLoc='northeast';
elseif strcmpi(pcfg.dependant_variable, 'LAVI')
    dataset_to_plot=lavi_groups;
    pcfg.legendTitle=CFG_lavi.dataset_name;
end
pcfg.plot_groups = {'ASD','NT'};
pcfg.clusterName = 'centralL';
fn = fieldnames(roiSet);
pcfg.chosen_ch   = roiSet.(fn{strcmpi(fn, pcfg.clusterName)});
pcfg.noise_var   = true;            % set false to hide the pink noise (LAVI only)
pcfg.noiseCh     = noise_chan;
pcfg.FOI  = Lcfg.foi;
pcfg.xfoi = [min(foi), lavi_fmax];   % capped at lavi_fmax, set near 'find LAVI peaks'
% pcfg.exclude_subjects = {'011301','011302','013703','104001','104101'};

% Title of legend
pcfg.legendTitle=[pcfg.legendTitle ' dataset'];

%close all;
[p, legend_names] = plotSpectrum(pcfg, dataset_to_plot); % lavi_groups

%% FFT real time 
[durTbl, summary] = fftRecordingTime(FFT_arr, 5);
% Check for outliers
outliers = plotFFTOutliers(durTbl, groups, 'outlier_methods', {'zscore', 'iqr', 'mad'});

%% Compute relative alpha (8-13hz) and absolute and relative gamma (>30hz)
% Following this review from 2023: "Resting-state EEG power differences in autism spectrum
% disorder: a systematic review and meta-analysis".
% absolute power = integral of the FFT power spectrum within a band.
% relative power = band absolute power / total absolute power (sum over bands).
% Bands: delta (<4), theta (4-8), alpha (8-13), beta (13-30), gamma (>30).

% --- Compute absolute & relative band power per participant, per group ---
bpcfg = [];
bpcfg.chosen_ch = roiSet.centralL;      %chosen_ch;  region of interest (central channels)
bpcfg.fmax      = max(foi);       % cap the open gamma band to the analysis range (90 Hz)
bpcfg.compute_peak_freq = true;
%bpcfg.overrideBandName = 'alpha';    % Target by name
%bpcfg.overrideBandLo = 6;             % New lower boundary
%bpcfg.overrideBandHi = 14;            % New upper boundary


% NOTE: gamma (30-fmax) spans the 60 Hz line-noise frequency; if line noise is
% not fully removed, lower fmax (e.g. 45) or notch it before trusting gamma power.
bandPow = computeBandPower(bpcfg, fftGroups);     % both groups (ASD, NT), dataset(s) per CFG_fft.dataset
% For a single group only:
% bandPow = computeBandPower(bpcfg, fftGroups(strcmp({fftGroups.name}, 'ASD')));

%% --- Plot distributions of power per band and report group statistics ---
% One figure per band; shows absolute & relative power for each group with
% mean +/- SD, Cohen's d, t-value and p-value (Welch's two-sample t-test).

% Example: only alpha and gamma, relative power, single group:
% ppcfg.bands = {'alpha','gamma'}; ppcfg.measure = 'rel';
% plotBandPower(ppcfg, bandPow(strcmp({bandPow.name}, 'ASD')));

ppcfg = [];
ppcfg.bands   = 'all';            % or e.g. 'alpha', or {'alpha','gamma'}
ppcfg.measure = 'both';           % 'abs', 'rel', or 'both'
ppcfg.colors  = [env.plots.lineASD; env.plots.lineNT];
ppcfg.groupOrder  = [2 1];                  % NT on the left, autistics on the right
ppcfg.groupLabels = {'Autistics', 'NT'};    % x-tick names, in bandPow order (ASD, NT)
ppcfg.show_peak_freq = false;
bandStats = plotBandPower(ppcfg, bandPow);

% % With outliers
% ppcfg.exclude_subjects = {'102901', '104001', '101801'};
% bandStats = plotBandPower(ppcfg, bandPow);

%% Peak Frequency - FFT

[stats_fft] = test_peak_freq_difference(bandPow);

% Overlayed histogram of alpha peak frequencies
cfg = [];
% cfg.exclude_subjects = {'030801'};
cfg.type = 'peak_freq';
cfg.band = 'alpha';  % or use index: 3
cfg.method = 'histogram'; % 'histogram' or 'density'
% cfg.show_individual_subjects = true;  % Shows each subject as a dot

% Density options:
% 'kde' - Smooth curves (default, has artifacts)
% 'violin' - Symmetric violin plots
% 'ecdf' - Cumulative dist (NO smoothing!)
% 'rug' - Individual subjects on line- lookss bad, not recommended
% 'strip' - Scatter with jitter
cfg.density_method = 'strip';
cfg.nbins = 3;      % optional
plot_peak_dist(cfg, bandPow);

%% --- FFT band-power summary table across locations (ROIs) ---
% Rows    = electrode-cluster locations (the ROI clusters defined above).
% Columns = relative + absolute power for each band, plus alpha peak frequency.
% Each cell = direction of effect (e.g. ASD>NT), Cohen's d, p-value
% (Welch t-test) and significance stars -- same layout as the FOOOF summary
% table (see additional_functions/FOOOF/fooof_summary_table.m / run_fooof.m).
% Uses fftGroups, so it reflects CFG_fft.dataset (OSF / TalKennet / combined).

% Resolve any ROI whose value is 'all' (here: 'wholehead') to the channel
% labels shared by every participant pooled in fftGroups. Doing this against
% fftGroups (not a hardcoded count) keeps 'all' correct whether it's OSF
% alone, TalKennet alone, or the combined pool (different montages).
roiSet = resolveROI_all(roiSet, fftGroups);

roiNames = fieldnames(roiSet);
roiLbl = cell(1, numel(roiNames));
bandPowByROI = cell(1, numel(roiNames));
for r = 1:numel(roiNames)
    rn = roiNames{r}; chans = roiSet.(rn);
    if numel(chans) > 12
        roiLbl{r} = sprintf('%s (N=%d channels)', rn, numel(chans));
    else
        roiLbl{r} = sprintf('%s (%s)', rn, strjoin(chans, ','));
    end

    bpcfg_r = [];
    bpcfg_r.chosen_ch = chans;
    bpcfg_r.fmax = max(foi);
    bpcfg_r.compute_peak_freq = true;
    bandPowByROI{r} = computeBandPower(bpcfg_r, fftGroups);
end

% --- Plots: relative & absolute power per band, across locations ---
% One figure per band; each ROI gets its own color-coded ASD/NT distribution
% pair (plus a significance bracket), so the effect of location is visible at
% a glance. Short cluster names (roiNames) are used as x-tick labels; the
% full channel lists (roiLbl) go into the table/CSV below.
ppcfg_roi = [];
ppcfg_roi.bands     = 'all';
ppcfg_roi.measure   = 'both';
ppcfg_roi.colors    = [env.plots.lineASD; env.plots.lineNT];
ppcfg_roi.roiLabels = roiNames;
roiBandStats = plotBandPower(ppcfg_roi, bandPowByROI);

%% --- Summary table ---
% Filename encodes dataset + ROI names (+ optional CFG_fft.run_label), the
% same scheme as run_fooof.m's summary tables, so re-running with a
% different roiSet (or a different CFG_fft.dataset) does not silently
% overwrite the previous run's CSV.
roitag = strjoin(roiNames', '-');
if numel(roitag) > 40, roitag = sprintf('%dROIs', numel(roiNames)); end
lab = ''; if ~isempty(CFG_fft.run_label), lab = ['_' CFG_fft.run_label]; end

tblOpt = [];
tblOpt.name1 = fftGroups(1).name; tblOpt.name2 = fftGroups(2).name;
tblOpt.peakBand = 'alpha';
% Same provenance as the LAVI caption below: filter settings read from the
% preprocessing log for these subjects, and the frequency grid the spectra
% were computed on (Fcfg.foi, the same foi as LAVI).
fft_IDs     = cellfun(@(d) char(string(d.ID)), ...
    [fftGroups(1).data_fft, fftGroups(2).data_fft], 'UniformOutput', false);
preprocStrF = preprocProvenanceStr(env, fft_IDs);
tblOpt.titleStr = sprintf(['FFT band power & alpha peak frequency | %s (N=%d) vs %s (N=%d) ' ...
    '| dataset=%s | preproc: %s | FFT foi: %g:%g:%g Hz | ROIs=%s'], ...
    fftGroups(1).name, numel(fftGroups(1).data_fft), ...
    fftGroups(2).name, numel(fftGroups(2).data_fft), CFG_fft.dataset, ...
    preprocStrF, foi(1), foi(2)-foi(1), foi(end), strjoin(roiNames',','));
tblOpt.csvpath = fullfile(env.paths.csv_log, sprintf('fft_bandpower_summary_%s_%s%s.csv', CFG_fft.dataset, roitag, lab));
[bpTdisp, bpCout] = bandpower_summary_table(roiLbl, bandPowByROI, tblOpt); %#ok<ASGLU>

%% Analyze LAVI peaks in alpha range
% Alpha shows up as a LAVI peak, so these ask for 'peak' (the default).
% Ranges that are troughs instead - delta below - pass 'trough'.
% LAVI_arr_multi is needed in every call: it maps each subject's ID to its
% row of the borders array. Without it the rows are matched by position,
% which reads the wrong subjects for every group after the first.
% ch_idx indexes into lavi_commonChans (the same channel list the "all
% channels" findLAVIBorders call above used) rather than env.lay.label,
% since env reflects only one dataset while borders_all_subj may be built
% from the pooled set (per CFG_lavi.dataset).
ch_idx = find(strcmp('Cz', lavi_commonChans));
alpha_range=[6 14];
delta_range=[1 4];
% Compare ALL channels between groups - alpha
stats_all = test_LAVI_peaks_difference(borders_all_subj, lavi_groups, alpha_range, ch_idx, LAVI_arr_multi, 'peak');

% % Compare AVERAGED central channels (no ch_idx needed for pre-averaged data)
% stats_central = test_LAVI_peaks_difference(borders_central_subj, lavi_groups, alpha_range, LAVI_arr_multi, 'peak');
% % Compare AVERAGED left-posterior channels
% stats_lp = test_LAVI_peaks_difference(borders_lp_subj, lavi_groups, alpha_range, LAVI_arr_multi, 'peak');

%% Analyze LAVI troughs in delta range
stats_all_delta     = test_LAVI_peaks_difference(borders_all_subj, lavi_groups, delta_range, ch_idx, LAVI_arr_multi, 'trough');
stats_central_delta = test_LAVI_peaks_difference(borders_central_subj, lavi_groups, delta_range, LAVI_arr_multi, 'trough');


% Visualization (now pass LAVI_arr_multi)
cfg = [];
cfg.freq_range = alpha_range;
cfg.ch_idx = ch_idx;
cfg.method = 'density';
cfg.density_method = 'ecdf';
plot_LAVI_peaks_dist(cfg, borders_all_subj, lavi_groups, LAVI_arr_multi);

%% --- LAVI band estimates across locations (ROIs) ---
% For each electrode cluster: (1) the grand-average LAVI spectrum over the
% whole foi range, (2) per band, the group difference in the two LAVI
% estimates -- the frequency of the band's dominant extremum and the LAVI
% value there -- as raincloud plots, and (3) a CSV summary table, laid out
% exactly like the FFT band-power table above.
%
% Estimates come from borders_all_subj (the findLAVIBorders pass over
% lavi_commonChans), so nothing is re-detected: for each ROI channel the
% band's dominant extremum is taken and the ROI value is the mean over the
% channels that had one. See lavi_roi_band_estimates for the details.
%
% HOW BANDS ARE DEFINED (CFG_lavi_roi.band_mode), following the LAVI paper:
% ABBA cuts the rhythmicity profile at its median crossings, so bands strictly
% ALTERNATE peak/trough and are identified by their position relative to the
% alpha peak (column 10 of the border matrix, Rel_alpha):
%
%    rel  -4     -3          -2     -1          0      +1     +2     +3
%   name  delta  delta/theta theta  theta/alpha alpha  beta1  beta2  gamma1
%    dir  peak   trough      peak   trough      peak   trough peak   trough
%
% Direction is DERIVED (even |rel| = peak, odd = trough), never guessed, and
% each subject's band limits are their own. This is what handles the fact
% that low beta is a trough while high beta is a peak: they are two separate
% bands (beta1, beta2) split at each subject's own crossover, not one window
% forced to be either. Set band_mode='hz' for fixed Hz windows instead (only
% to compare against the canonical power-based literature - such a window
% cannot represent a band whose direction differs across subjects).
roiSet_lavi = roiSet;
CFG_lavi_roi = [];
CFG_lavi_roi.band_mode   = 'relalpha';   % 'relalpha' (paper) | 'hz' (fixed windows)
% 'relalpha' bands: name -> index relative to the alpha peak.
CFG_lavi_roi.rel_bands   = struct('delta',-4,'delta_theta',-3,'theta',-2, ...
                                  'theta_alpha',-1,'alpha',0,'beta1',1,'beta2',2,'gamma1',3);
% Used only when band_mode='hz':
CFG_lavi_roi.bands       = struct('delta',[1 4],'theta',[4 8],'alpha',[8 13], ...
                                  'beta',[13 30],'gamma',[30 50]);
CFG_lavi_roi.band_dir    = struct('delta','trough');   % rest default to 'peak'
CFG_lavi_roi.require_sig = true;    % only bands whose extremum is significant
CFG_lavi_roi.show_noise  = false;   % pink-noise traces in the per-ROI spectra
CFG_lavi_roi.run_label   = '';      % optional tag added to the CSV filename

% Which dataset(s) this actually pools, for the figure titles / table caption
lavi_dsStr = sprintf('dataset: %s', CFG_lavi.dataset_name);

roiSet_lavi = resolveROI_all(roiSet_lavi, lavi_groups, 'data_lavi');  % supports 'all'
roiNames_lavi = fieldnames(roiSet_lavi);
nROIlavi = numel(roiNames_lavi);
roiLbl_lavi  = cell(1, nROIlavi);
laviByROI    = cell(1, nROIlavi);

%% ----- (1) per-ROI grand-average LAVI spectra, one subplot per cluster -----
nCols = ceil(sqrt(nROIlavi)); nRows = ceil(nROIlavi / nCols);
figure('Name', 'LAVI spectra by location', 'Color', 'w', ...
       'Position', [60 60 380*nCols 340*nRows]);
for r = 1:nROIlavi
    rn = roiNames_lavi{r}; chans = roiSet_lavi.(rn);
    if numel(chans) > 12
        roiLbl_lavi{r} = sprintf('%s (N=%d channels)', rn, numel(chans));
    else
        roiLbl_lavi{r} = sprintf('%s (%s)', rn, strjoin(chans, ','));
    end

    subplot(nRows, nCols, r);
    scfg = [];
    scfg.dependant_variable = 'LAVI';
    scfg.plot_groups = {lavi_groups.name};
    scfg.chosen_ch   = chans;
    scfg.noise_var   = CFG_lavi_roi.show_noise;
    scfg.noiseCh     = noise_chan;
    scfg.FOI         = foi;
    scfg.xfoi        = [min(foi), lavi_fmax];   % same cap as the band detection
    scfg.newfig      = false;          % draw into the subplot we just opened
    scfg.nXTicks     = 6;              % 12 log ticks overlap at subplot size
    % Legend top-RIGHT and small: the default northwest corner sits right on
    % top of the low-frequency side and the alpha peak.
    scfg.legendLoc      = 'northwest';
    scfg.legendFontSize = 6;
    plotSpectrum(scfg, lavi_groups);
    % Dataset is on the figure-wide sgtitle below, so keep the per-subplot
    % title to the cluster itself rather than repeating it nine times.
    title(sprintf('%s (%d ch)', rn, numel(chans)), 'FontSize', 10);

    % ----- (2) per-band estimates for this ROI, from borders_all_subj -----
    ecfg = [];
    ecfg.chanLabels   = lavi_commonChans;   % labels the COLUMNS of borders_all_subj
    ecfg.roi_channels = chans;
    ecfg.LAVI_arr     = LAVI_arr_multi;     % maps subject IDs to ROWS
    ecfg.band_mode    = CFG_lavi_roi.band_mode;
    ecfg.rel_bands    = CFG_lavi_roi.rel_bands;
    ecfg.bands        = CFG_lavi_roi.bands;
    ecfg.band_dir     = CFG_lavi_roi.band_dir;
    ecfg.require_sig  = CFG_lavi_roi.require_sig;
    ecfg.fmax         = lavi_fmax;          % caps laviRange to the same band
                                            % the border detection ran on
    laviByROI{r} = lavi_roi_band_estimates(ecfg, borders_all_subj, lavi_groups);
end
sgtitle(sprintf('LAVI spectra by location  |  %s', lavi_dsStr), 'FontWeight', 'bold');

%% ----- (3) raincloud plots: one figure per band, peak freq + peak value -----
rcfg = [];
rcfg.roiLabels     = roiNames_lavi;
rcfg.measures      = {'peakFreq','peakVal'};
rcfg.measureLabels = {'Peak frequency (Hz)','LAVI value at peak'};
rcfg.bands         = 'all';
rcfg.colors        = [env.plots.lineASD; env.plots.lineNT];
rcfg.titleExtra    = lavi_dsStr;
laviRoiStats = plotRaincloud(rcfg, laviByROI);

%% ----- (3b) single raincloud: one band x one ROI x one measure -----
rscfg = [];
rscfg.roiLabels   = roiNames_lavi;
rscfg.roi         = 'posteriorM';             % case-insensitive -> centralL
rscfg.band        = 'beta2';
rscfg.measure     = 'peakFreq';             % 'peakFreq' or 'peakVal' (LAVI value at peak)
rscfg.datasetName = CFG_lavi.dataset_name;  % e.g. 'TalKennet'
rscfg.colors      = [env.plots.lineASD; env.plots.lineNT];
st = plotRaincloud_spec(rscfg, laviByROI);
fprintf('%s %s %s: p = %.4f, d = %.2f\n', st.band, st.roi, st.measure, st.p, st.cohend);

%% ----- (4) summary table (same filename scheme as the FFT table) -----
roitag_lavi = strjoin(roiNames_lavi', '-');
if numel(roitag_lavi) > 40, roitag_lavi = sprintf('%dROIs', nROIlavi); end
lab_lavi = ''; if ~isempty(CFG_lavi_roi.run_label), lab_lavi = ['_' CFG_lavi_roi.run_label]; end

% Band definitions spelled out, so the CSV is readable on its own without
% going back to CFG_lavi_roi. In 'relalpha' mode the Hz limits are individual
% (the header columns report the observed medians), so the caption states the
% Rel_alpha index and derived direction instead of a fixed window.
E1L = laviByROI{1}(1);
bnames_lavi = E1L.bandNames;
bandSpec = cell(1, numel(bnames_lavi));
for b = 1:numel(bnames_lavi)
    if strcmp(CFG_lavi_roi.band_mode, 'relalpha')
        bandSpec{b} = sprintf('%s rel%+d (%s)', bnames_lavi{b}, E1L.bandRel(b), E1L.bandDir{b});
    else
        bandSpec{b} = sprintf('%s %g-%g Hz (%s)', bnames_lavi{b}, ...
            E1L.bandEdges(b,1), E1L.bandEdges(b,2), E1L.bandDir{b});
    end
end

% Provenance for the caption, so the CSV states the data it came from.
%   - the filter settings are READ FROM THE PREPROCESSING LOG for exactly the
%     subjects in this analysis, not copied from preproc10.m, so they cannot
%     drift out of date or hide a subject processed differently;
%   - foi is the grid LAVI was computed on (Lcfg.foi -> Prepare_LAVI), while
%     lavi_fmax is where findLAVIBorders actually cropped it, so both are
%     reported: the profile exists up to max(foi) but no band above fmax.
lavi_IDs   = cellfun(@(d) char(string(d.ID)), ...
    [lavi_groups(1).data_lavi, lavi_groups(2).data_lavi], 'UniformOutput', false);
preprocStr = preprocProvenanceStr(env, lavi_IDs);
foiStr     = sprintf('%g:%g:%g Hz', foi(1), foi(2)-foi(1), foi(end));

tblOptL = [];
tblOptL.name1 = lavi_groups(1).name; tblOptL.name2 = lavi_groups(2).name;
tblOptL.titleStr = sprintf(['LAVI band estimates (extremum frequency & LAVI value) | ' ...
    '%s (N=%d) vs %s (N=%d) | %s | preproc: %s | LAVI foi: %s (analysed to %g Hz) | ' ...
    'band_mode=%s | bands: %s | sig-only=%d | alpha anchor searched in %g-%g Hz'], ...
    lavi_groups(1).name, numel(lavi_groups(1).data_lavi), ...
    lavi_groups(2).name, numel(lavi_groups(2).data_lavi), ...
    lavi_dsStr, preprocStr, foiStr, lavi_fmax, ...
    CFG_lavi_roi.band_mode, strjoin(bandSpec, '; '), ...
    CFG_lavi_roi.require_sig, lavi_anchor(1), lavi_anchor(2));
tblOptL.csvpath = fullfile(env.paths.csv_log, ...
    sprintf('lavi_band_summary_%s_%s%s.csv', CFG_lavi.dataset, roitag_lavi, lab_lavi));
[laviTdisp, laviCout] = lavi_summary_table(roiLbl_lavi, laviByROI, tblOptL); %#ok<ASGLU>

%% plot single subject LAVI (one channel or an ROI) with noise sims and peaks
% Stays tied to the single env-configured dataset (LAVI_arr, not
% LAVI_arr_multi): the pink-noise simulations live on that dataset's structs.
%
% roi_channels takes one channel ('Fp1') or a whole cluster. With more than
% one channel the curve drawn is the ROI mean, and the extrema are
% RE-DETECTED on that mean curve through findLAVIBorders' average_channels
% option, so every marker sits on the line actually plotted. Averaging the
% per-channel border tables instead would scatter markers off the curve,
% because the mean of each channel's extremum is not an extremum of the mean.
roi_channels  = roiSet.anteriorL;   % char or cellstr; a single channel still works
show_channels = true;                     % faint per-channel traces + SEM ribbon

if ischar(roi_channels), roi_channels = {roi_channels}; end

for id = 18 % 1:length(LAVI_arr)
    figure; hold on

    % ---- resolve the ROI against THIS subject's own labels ---------------
    % Case-insensitive on purpose (TalKennet stores 'IZ' where OSF has 'Iz'),
    % then pass the subject's own spelling on to findLAVIBorders, which
    % matches case-sensitively - that way both select the same channels.
    subj_lbl = LAVI_arr{id}.label;
    if ~iscell(subj_lbl), subj_lbl = cellstr(subj_lbl); end
    [tf, loc] = ismember(upper(roi_channels), upper(subj_lbl));
    if ~any(tf)
        warning('Subject %s: none of the ROI channels exist; skipping.', LAVI_arr{id}.ID);
        close(gcf); continue
    end
    if any(~tf)
        warning('Subject %s: %d ROI channel(s) missing (%s); using the rest.', ...
            LAVI_arr{id}.ID, sum(~tf), strjoin(roi_channels(~tf), ','));
    end
    chIdx     = loc(tf);
    chNamesOK = subj_lbl(chIdx);
    roiTag    = strjoin(chNamesOK, ',');
    if numel(chNamesOK) > 4
        roiTag = sprintf('%s ... (%d ch)', strjoin(chNamesOK(1:3), ','), numel(chNamesOK));
    end

    % ---- ROI mean LAVI curve, with SEM across channels -------------------
    Lroi  = LAVI_arr{id}.powspctrm(chIdx, :);      % nCh x nFreq
    Lmean = mean(Lroi, 1, 'omitnan');
    nOK   = sum(isfinite(Lroi), 1);
    Lsem  = std(Lroi, 0, 1, 'omitnan') ./ sqrt(max(nOK, 1));

    clr_lavi = env.plots.lineASD;
    clr_dark = clr_lavi * 0.5;

    % ---- pink-noise simulations, averaged over the SAME channels ---------
    % Surrogates exist for only a handful of channels (11 in these datasets),
    % so intersect the ROI with those and state in the annotation what was
    % actually used rather than silently plotting a different channel's noise.
    nlbl = LAVI_arr{id}.noise.labels;
    if ~iscell(nlbl), nlbl = cellstr(nlbl); end
    [ntf, nloc] = ismember(upper(chNamesOK), upper(nlbl));
    noiseIdx = nloc(ntf);
    if isempty(noiseIdx)
        noiseIdx = find(strcmpi('Cz', nlbl));
        if isempty(noiseIdx), noiseIdx = 1; end
    end
    noiseTag = strjoin(nlbl(noiseIdx), ',');

    % noise.noise{c} is nSim x nFreq. Average each simulation across the ROI
    % channels, exactly as the real curve was averaged, so the ribbon and the
    % data get the same treatment.
    nSim  = size(LAVI_arr{id}.noise.noise{noiseIdx(1)}, 1);
    nStack = nan(numel(noiseIdx), nSim, numel(Lcfg.foi));
    for k = 1:numel(noiseIdx)
        nStack(k, :, :) = LAVI_arr{id}.noise.noise{noiseIdx(k)};
    end
    noise_all = reshape(mean(nStack, 1, 'omitnan'), nSim, []);   % nSim x nFreq

    for sim = 1:nSim
        plot(Lcfg.foi, noise_all(sim, :), 'Color', clr_dark, 'LineWidth', 0.7, ...
            'HandleVisibility', 'off');
    end

    % ---- per-channel spread ---------------------------------------------
    if show_channels && numel(chIdx) > 1
        plot(Lcfg.foi, Lroi.', 'Color', [clr_lavi 0.25], 'LineWidth', 0.5, ...
            'HandleVisibility', 'off');
        fill([Lcfg.foi(:); flipud(Lcfg.foi(:))], ...
             [Lmean(:) - Lsem(:); flipud(Lmean(:) + Lsem(:))], clr_lavi, ...
             'FaceAlpha', 0.20, 'EdgeColor', 'none', 'HandleVisibility', 'off');
    end

    plot(Lcfg.foi, Lmean, 'LineWidth', 3, 'Color', clr_lavi, ...
        'DisplayName', sprintf('LAVI mean (%s)', roiTag));

    % ---- extrema detected ON the ROI mean curve --------------------------
    % Same anchor and fmax as the analysis pass, so the bands shown here are
    % the bands the statistics were built from.
    bcfgP                  = [];
    bcfgP.channels         = chNamesOK;
    bcfgP.average_channels = true;
    bcfgP.freq_range       = lavi_anchor;
    bcfgP.fmax             = lavi_fmax;
    bcfgP.use_noise_limits = true;
    bcfgP.noise_channel    = nlbl{noiseIdx(1)};
    bcfgP.verbose          = false;
    bordersROI     = findLAVIBorders(bcfgP, LAVI_arr(id), Lcfg.foi);
    borders_matrix = bordersROI{1, 1};

    peaks_freqs = []; troughs_freqs = [];
    if ~isempty(borders_matrix) && size(borders_matrix, 2) >= 11
        for b = 1:size(borders_matrix, 1)
            if ~borders_matrix(b, 11), continue; end   % col 11: significance
            freq     = borders_matrix(b, 6);           % col 6: extremum frequency
            lavi_val = borders_matrix(b, 7);           % col 7: LAVI at extremum
            if borders_matrix(b, 9) == 1               % col 9: 1 = peak, -1 = trough
                plot(freq, lavi_val, 'r*', 'MarkerSize', 12, 'LineWidth', 3, ...
                    'HandleVisibility', 'off');
                peaks_freqs(end+1) = freq; %#ok<SAGROW>
            else
                plot(freq, lavi_val, 'bo', 'MarkerSize', 12, 'LineWidth', 2.5, ...
                    'HandleVisibility', 'off');
                troughs_freqs(end+1) = freq; %#ok<SAGROW>
            end
        end
    end

    % ---- annotation ------------------------------------------------------
    text_str = '';
    if ~isempty(peaks_freqs)
        text_str = [text_str, sprintf('Peaks: %s Hz\n', ...
            strjoin(compose('%.1f', peaks_freqs), ', '))];
    end
    if ~isempty(troughs_freqs)
        text_str = [text_str, sprintf('Troughs: %s Hz\n', ...
            strjoin(compose('%.1f', troughs_freqs), ', '))];
    end
    text_str = [text_str, sprintf('noise: %s', noiseTag)];
    text(0.98, 0.97, text_str, 'Units', 'normalized', 'HorizontalAlignment', 'right', ...
        'VerticalAlignment', 'top', 'BackgroundColor', 'white', 'EdgeColor', 'black', ...
        'FontSize', 9, 'Interpreter', 'none', 'Margin', 4);

    hold off
    xlim([Lcfg.foi(1), Lcfg.foi(end)]);
    xlabel('Frequency (Hz)');
    ylabel('LAVI');
    title(sprintf('Subject %s  |  %s', LAVI_arr{id}.ID, roiTag));
    ylim([0 0.9]);
    grid on
    set(gca, 'GridAlpha', 0.3);
    legend('Location', 'southwest');
end


%% VERIFY: reproduce laviRange / laviContrast / laviRatio for one subject+ROI
% Everything here is rebuilt from the SAME sources lavi_roi_band_estimates
% used, so the three numbers must match the stored fields exactly:
%
%   laviRange    <- the raw LAVI curve. Per channel take max-min over all
%                   frequencies <= lavi_fmax, then average over the ROI
%                   channels. No band, no extremum, no significance test.
%   laviContrast <- mean(peakVal at peak bands) - mean(peakVal at trough bands)
%   laviRatio    <- mean(peakVal at peak bands) / mean(peakVal at trough bands)
%
% Because mean(max-min) = mean(max) - mean(min), laviRange is exactly the gap
% between the two horizontal lines drawn below (mean per-channel max and mean
% per-channel min). Faint ticks mark each channel's own max and min so the
% spread behind that average is visible.
%
% The band markers come from peakVal and are NOT expected to sit on the ROI
% mean curve: each is the mean over channels of that channel's own extremum,
% and the mean of several peaks at slightly different frequencies is not a
% peak of the averaged curve.

verify_id  = 18;            % index into LAVI_arr, used only to pick an ID
verify_roi = 'anteriorL';   % any field of roiSet_lavi
if ~ismember(verify_roi, roiNames_lavi), verify_roi = roiNames_lavi{1}; end

vChans = roiSet_lavi.(verify_roi);
if ischar(vChans), vChans = {vChans}; end
vID = LAVI_arr{verify_id}.ID;

% ---- locate this subject in laviByROI, and keep the group index ----------
rIdx = find(strcmp(roiNames_lavi, verify_roi), 1);
assert(~isempty(rIdx), 'ROI "%s" is not among roiNames_lavi.', verify_roi);
% Check for nChanRange, not laviRange: laviRange also existed in the earlier
% version that derived it from peakVal, so its presence does not prove the
% workspace is current. nChanRange arrived with the curve-based rewrite, so
% it is the field that actually distinguishes the two.
assert(isfield(laviByROI{rIdx}(1), 'nChanRange'), ...
    ['laviByROI is STALE - it was built before laviRange became curve-based.\n' ...
     'Re-run the "for r = 1:nROIlavi" ROI loop to rebuild it, then run this cell again.']);
E = []; sI = []; gI = [];
for g = 1:numel(laviByROI{rIdx})
    k = find(strcmp(laviByROI{rIdx}(g).IDs, vID), 1);
    if ~isempty(k), E = laviByROI{rIdx}(g); sI = k; gI = g; break; end
end
assert(~isempty(E), 'Subject %s not found in laviByROI{%d}.', vID, rIdx);

% Read the curve from the SAME struct the function read it from, rather than
% from LAVI_arr - lavi_groups may pool a dataset env is not pointed at.
dS = lavi_groups(gI).data_lavi{sI};
idChk = dS.ID; if iscell(idChk), idChk = idChk{1}; end
assert(strcmp(char(string(idChk)), vID), ...
    'lavi_groups(%d).data_lavi{%d} is %s, expected %s - row mapping is off.', ...
    gI, sI, char(string(idChk)), vID);

% ---- (1) laviRange, rebuilt from the curve exactly as the function does --
dlbl = dS.label; if ~iscell(dlbl), dlbl = cellstr(dlbl); end
[dtf, dloc] = ismember(upper(E.chan), upper(dlbl));
ridx = dloc(dtf);
if isfield(dS,'freq') && ~isempty(dS.freq)
    fmask = dS.freq(:).' <= lavi_fmax;
else
    fmask = true(1, size(dS.powspctrm,2));
end
Lsub    = dS.powspctrm(ridx, fmask);                    % nCh x nFreq(<=fmax)
chMax   = max(Lsub, [], 2, 'omitnan');
chMin   = min(Lsub, [], 2, 'omitnan');
R_range = mean(chMax - chMin, 'omitnan');
mMax    = mean(chMax, 'omitnan');                       % mMax - mMin == R_range
mMin    = mean(chMin, 'omitnan');

% ---- (2,3) contrast and ratio, rebuilt from peakVal ---------------------
bVal  = E.peakVal(sI, :);
bFreq = E.peakFreq(sI, :);
isPkB = strcmp(E.bandDir, 'peak');
isTrB = strcmp(E.bandDir, 'trough');
okB   = ~isnan(bVal);
R_mPeak    = mean(bVal(isPkB & okB));
R_mTrough  = mean(bVal(isTrB & okB));
R_contrast = R_mPeak - R_mTrough;
R_ratio    = R_mPeak / R_mTrough;

% ---- background curves and the noise the bands were tested against ------
fx    = dS.freq(:).';
Lroi  = dS.powspctrm(ridx, :);
Lmean = mean(Lroi, 1, 'omitnan');
nlblS = dS.noise.labels; if ~iscell(nlblS), nlblS = cellstr(nlblS); end
vnI = find(strcmpi(noise_chan, nlblS), 1);
if isempty(vnI), vnI = 1; end
NZ   = dS.noise.noise{vnI};
NZlo = min(NZ, [], 1);  NZhi = max(NZ, [], 1);

% ---- plot ---------------------------------------------------------------
figure; hold on
clr = env.plots.lineASD;
fill([fx(:); flipud(fx(:))], [NZlo(:); flipud(NZhi(:))], [0.4 0.4 0.4], ...
    'FaceAlpha', 0.30, 'EdgeColor', 'none', ...
    'DisplayName', sprintf('pink noise (%s, %d sims)', nlblS{vnI}, size(NZ,1)));
plot(fx, Lroi.', 'Color', [clr 0.30], 'LineWidth', 0.5, 'HandleVisibility', 'off');
plot(fx, Lmean, 'LineWidth', 2.5, 'Color', clr, ...
    'DisplayName', sprintf('ROI mean (%d ch)', numel(ridx)));

xl = [fx(1), lavi_fmax];
% per-channel max/min ticks at the right edge, then the two averaged lines
xt = lavi_fmax * 0.90;
plot(repmat(xt,size(chMax)), chMax, '_', 'Color', [0.85 0.1 0.1 0.5], ...
    'MarkerSize', 14, 'LineWidth', 1, 'HandleVisibility', 'off');
plot(repmat(xt,size(chMin)), chMin, '_', 'Color', [0.1 0.3 0.9 0.5], ...
    'MarkerSize', 14, 'LineWidth', 1, 'HandleVisibility', 'off');
plot(xl, [mMax mMax], '--', 'Color', [0.85 0.1 0.1], 'LineWidth', 1.8, ...
    'DisplayName', sprintf('mean per-channel MAX = %.4f', mMax));
plot(xl, [mMin mMin], '--', 'Color', [0.1 0.3 0.9], 'LineWidth', 1.8, ...
    'DisplayName', sprintf('mean per-channel MIN = %.4f', mMin));
xa = fx(1) * 1.15;
plot([xa xa], [mMin mMax], 'k-', 'LineWidth', 1.2, 'HandleVisibility', 'off');
text(xa*1.05, (mMin+mMax)/2, sprintf('laviRange = %.4f', R_range), ...
    'FontSize', 10, 'FontWeight', 'bold', 'BackgroundColor', 'white', 'Margin', 2);

hP = plot(bFreq(isPkB & okB), bVal(isPkB & okB), 'r*', 'MarkerSize', 13, 'LineWidth', 3);
hT = plot(bFreq(isTrB & okB), bVal(isTrB & okB), 'bo', 'MarkerSize', 13, 'LineWidth', 2.5);
if any(isPkB & okB), set(hP,'DisplayName','band peaks (peakVal)');   else, set(hP,'HandleVisibility','off'); end
if any(isTrB & okB), set(hT,'DisplayName','band troughs (peakVal)'); else, set(hT,'HandleVisibility','off'); end
for b = find(okB)
    text(bFreq(b), bVal(b), sprintf('  %+d', E.bandRel(b)), 'FontSize', 8, 'Color', [0.2 0.2 0.2]);
end

hold off
set(gca, 'XScale', 'log'); xlim(xl); ylim([0 0.9]); grid on; set(gca, 'GridAlpha', 0.3);
xlabel('Frequency (Hz)'); ylabel('LAVI');
title(sprintf('VERIFY | %s | %s | range=%.4f contrast=%.4f ratio=%.4f', ...
    vID, verify_roi, R_range, R_contrast, R_ratio), 'Interpreter', 'none');
legend('Location','southwest','FontSize',8);

% ---- console ------------------------------------------------------------
fprintf('\n=== VERIFY  subject %s  |  ROI %s  |  group %s ===\n', vID, verify_roi, E.name);
fprintf('\nlaviRange - from the CURVE, %d channels, freq <= %g Hz\n', numel(ridx), lavi_fmax);
fprintf('  %-6s %10s %10s %10s\n', 'chan', 'max', 'min', 'max-min');
for k = 1:numel(ridx)
    fprintf('  %-6s %10.4f %10.4f %10.4f\n', dlbl{ridx(k)}, chMax(k), chMin(k), chMax(k)-chMin(k));
end
fprintf('  %-6s %10.4f %10.4f %10.4f  <- mean over channels\n', 'MEAN', mMax, mMin, R_range);

fprintf('\nlaviContrast / laviRatio - from peakVal (band detection)\n');
fprintf('  %-14s %5s %6s %10s %10s %6s\n','band','rel','dir','freq(Hz)','peakVal','nChan');
for b = 1:numel(E.bandNames)
    if okB(b), vs = sprintf('%10.4f', bVal(b)); else, vs = sprintf('%10s','NaN'); end
    fprintf('  %-14s %+5d %6s %10.1f %s %6d\n', E.bandNames{b}, E.bandRel(b), ...
        E.bandDir{b}, bFreq(b), vs, E.nChanUsed(sI,b));
end
fprintf('  bands significant: %d of %d  (%d peak, %d trough)\n', ...
    sum(okB), numel(okB), E.nPeakUsed(sI), E.nTroughUsed(sI));
if E.nTroughUsed(sI) == 0 || E.nPeakUsed(sI) == 0
    fprintf(2, '  ** one side empty -> contrast and ratio are NaN (range is unaffected) **\n');
end

% isequaln, not ==, so NaN on both sides counts as a match.
mstr = {'<-- MISMATCH', 'OK'};
fprintf('\n  rebuilt here            stored in laviByROI      match\n');
fprintf('  range    = %8.4f     %8.4f            %s\n', R_range, E.laviRange(sI), ...
    mstr{1 + isequaln(round(R_range,10), round(E.laviRange(sI),10))});
fprintf('  contrast = %8.4f     %8.4f            %s\n', R_contrast, E.laviContrast(sI), ...
    mstr{1 + isequaln(round(R_contrast,10), round(E.laviContrast(sI),10))});
fprintf('  ratio    = %8.4f     %8.4f            %s\n', R_ratio, E.laviRatio(sI), ...
    mstr{1 + isequaln(round(R_ratio,10), round(E.laviRatio(sI),10))});
if isfield(E,'nChanRange')
    fprintf('  nChanRange stored = %d, rebuilt = %d\n', E.nChanRange(sI), numel(ridx));
end
fprintf('\n');

%% plot signle subject FFT
for id=1:length(FFT_arr)
    figure;
    ch = 'Cz';
    chIdx1 = find(strcmp(ch,env.lay.label));
    
    plot(Lcfg.foi, FFT_arr{id}.powspctrm(chIdx1,:)  , 'LineWidth', 3, 'Color', env.plots.lineASD);
   
    set(gca, 'XScale', 'log', 'YScale', 'log');
    xlim([foi(1), foi(end)]);
    % xt = logspace(log10(foi(1)), log10(foi(2)), 12);
    % xt = round(xt, 1);  % round to 1 decimal place
    % xticks(xt);
    % xticklabels(string(xt));
    % xtickangle(0)
    xlabel('Log (Frequency (Hz))'); ylabel('FFT (log)');
    id_subj=FFT_arr{id}.ID;
    if iscell(id_subj)
        id_subj=id_subj{1};
    elseif ~ischar(id_subj)
        error('ID is not a string or a cell, check!')
    end
    title(sprintf('Subject %s',id_subj));
    ylim([10^-3 10^1]);
end