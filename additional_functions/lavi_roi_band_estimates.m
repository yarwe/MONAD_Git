function laviEst = lavi_roi_band_estimates(cfg, borders_all_subj, groups)
% LAVI_ROI_BAND_ESTIMATES  Per-subject LAVI band estimates for one ROI cluster.
%
% Pulls estimates out of the already-computed border matrices, per subject
% and per band, for the channels of ONE electrode cluster:
%   peakFreq - frequency of the band's extremum (Hz)
%   peakVal  - the LAVI value at that extremum
%   bandLo / bandHi - the band's own frequency limits (Hz)
%
% ------------------------------------------------------------------------
% TWO WAYS TO DEFINE A BAND (cfg.band_mode)
%
% 'relalpha' (DEFAULT, and what the LAVI paper actually does)
%   Bands are NOT fixed Hz windows. ABBA cuts the rhythmicity profile at its
%   median crossings, so bands strictly ALTERNATE peak/trough, and each is
%   identified by its position relative to the alpha peak (column 10 of the
%   border matrix, Rel_alpha):
%
%        rel  -4     -3         -2      -1          0      +1     +2     +3
%       name  delta  delta/theta theta  theta/alpha alpha  beta1  beta2  gamma1
%        dir  peak   trough      peak   trough      peak   trough peak   trough
%
%   Direction is therefore DERIVED, not guessed: even |rel| = peak
%   (sustained), odd = trough (transient). This is what resolves the
%   "low beta is a trough, high beta is a peak" problem - they are simply
%   two different bands, beta1 (+1) and beta2 (+2), and each subject's own
%   crossover frequency between them is found individually rather than
%   imposed by a shared cut-off.
%
%   Verified on this dataset (anchor 6-14 Hz): of 51,222 detected bands,
%   ZERO violated even=peak / odd=trough, and the median observed ranges
%   reproduce the paper's - alpha 8.5-13.0 (paper 8.4-13.3), beta1 peak
%   15.5 (paper 14.7-17.8), beta2 20.0-25.5 (paper 18.8-22.4).
%
% 'hz'
%   Fixed frequency windows with an explicitly declared direction per band
%   (cfg.bands + cfg.band_dir). Use this only to line results up against the
%   canonical power-based literature; it cannot represent a band that is a
%   trough in one subject and a peak in another, and a window spanning both
%   beta1 and beta2 will silently mix a trough and a peak.
% ------------------------------------------------------------------------
%
% Aggregation over a cluster is per channel and then averaged: each ROI
% channel contributes its band's extremum, and the ROI value is the mean
% over the channels that had one. Channels with no qualifying band drop out
% of that mean rather than counting as zero; a subject with no contributing
% channel gets NaN and is excluded from the group stats downstream.
%
% IMPORTANT - the alpha anchor. In 'relalpha' mode every band identity hangs
% off ABBA finding an alpha peak, which it searches inside the freq_range
% given to findLAVIBorders. The paper uses 6-14 Hz. On this dataset that
% leaves only 1.6% of subject-channels without an anchor, against 5.1% for
% an 8-13 Hz window - so pass [6 14] to findLAVIBorders, not [8 13].
%
% INPUTS
%   cfg.chanLabels   : cellstr labelling the COLUMNS of borders_all_subj -
%                      the channel list passed to findLAVIBorders. Required.
%   cfg.roi_channels : cellstr of this cluster's channels. Required.
%   cfg.LAVI_arr     : the LAVI cell array whose order the ROWS of
%                      borders_all_subj follow (e.g. LAVI_arr_multi), used to
%                      map each subject's ID to its row. Required.
%   cfg.band_mode    : 'relalpha' (default) | 'hz'
%   cfg.rel_bands    : ('relalpha') struct band name -> Rel_alpha index.
%                      Default: the paper's 8 bands shown above.
%   cfg.bands        : ('hz') struct band name -> [lo hi] Hz. Default
%                      delta[1 4], theta[4 8], alpha[8 13], beta[13 30],
%                      gamma[30 90]. Lower edge inclusive, upper exclusive
%                      (last band includes its upper edge).
%   cfg.band_dir     : ('hz' only) struct band name -> 'peak' | 'trough'.
%                      Default 'peak', except a band named delta -> 'trough'.
%                      IGNORED in 'relalpha' mode, where direction is derived.
%   cfg.require_sig  : (optional) only use bands whose extremum is
%                      significantly sustained/transient (column 11).
%                      Default true.
%
%   groups : struct array with .name and .data_lavi (e.g. lavi_groups).
%
% OUTPUT
%   laviEst : struct array parallel to `groups`, each element with fields
%     .name       group name
%     .bandNames  {1 x nBands}
%     .bandDir    {1 x nBands} 'peak'/'trough' actually used
%     .bandMode   'relalpha' | 'hz'
%     .bandRel    ('relalpha') 1 x nBands Rel_alpha indices
%     .bandEdges  ('hz') nBands x 2 requested Hz windows
%     .peakFreq   nSubj x nBands  extremum frequency
%     .peakVal    nSubj x nBands  LAVI value at the extremum
%     .bandLo     nSubj x nBands  band lower limit (Hz)
%     .bandHi     nSubj x nBands  band upper limit (Hz)
%     .IDs        {1 x nSubj}
%     .chan       ROI channels found in chanLabels
%     .nChanUsed  nSubj x nBands  channels contributing to each mean
%
%   Per-subject rhythmicity summaries for this ROI (all nSubj x 1).
%
%     .laviRange    max - min of the raw LAVI CURVE, per channel, then
%                   averaged over the ROI channels, across every frequency up
%                   to cfg.fmax. It does NOT go through ABBA: no band, no
%                   extremum and no significance test enters it, so it is
%                   defined for every subject who has data in this ROI -
%                   including one whose peaks and troughs were all rejected.
%                   Use it as the assumption-free measure of how much the
%                   rhythmicity profile varies at all.
%     .nChanRange   channels that contributed to laviRange
%
%   The next two DO depend on the band detection, and use only the bands that
%   yielded a significant extremum. A subject missing a whole side (no peak,
%   or no trough) gets NaN rather than a value built from half an
%   architecture - check nPeakUsed/nTroughUsed before trusting a value.
%     .laviContrast mean(sustained peaks) - mean(transient troughs)
%     .laviRatio    mean(sustained peaks) / mean(transient troughs)
%     .nPeakUsed    how many sustained bands went into the two means above
%     .nTroughUsed  how many transient bands went into them
%
% See also: findLAVIBorders, ABBA_yar (column 10 = Rel_alpha),
% test_LAVI_peaks_difference, lavi_summary_table, plotRaincloud

% ---- required ----
if ~isfield(cfg,'chanLabels') || isempty(cfg.chanLabels)
    error('lavi_roi_band_estimates:noChanLabels', ...
        'cfg.chanLabels (labels of the columns of borders_all_subj) is required.');
end
if ~isfield(cfg,'roi_channels') || isempty(cfg.roi_channels)
    error('lavi_roi_band_estimates:noROI', 'cfg.roi_channels is required.');
end
if ~isfield(cfg,'LAVI_arr') || isempty(cfg.LAVI_arr)
    error('lavi_roi_band_estimates:noLAVIArr', ...
        ['cfg.LAVI_arr is required to map subject IDs to rows of ' ...
         'borders_all_subj; matching by position reads the wrong subjects.']);
end
if ~isfield(cfg,'band_mode') || isempty(cfg.band_mode), cfg.band_mode = 'relalpha'; end
if ~isfield(cfg,'require_sig') || isempty(cfg.require_sig), cfg.require_sig = true; end
% Upper frequency cap for laviRange only (the band estimates are already
% capped by whatever fmax findLAVIBorders ran with). Pass the SAME lavi_fmax
% used there, or laviRange silently spans frequencies the bands never saw -
% at the uncapped 90 Hz that includes the mains region.
if ~isfield(cfg,'fmax') || isempty(cfg.fmax)
    cfg.fmax = Inf;
    warning('lavi_roi_band_estimates:noFmax', ...
        ['cfg.fmax not set - laviRange will span the full frequency axis. ' ...
         'Pass the same fmax given to findLAVIBorders (e.g. lavi_fmax).']);
end

mode = lower(char(cfg.band_mode));
switch mode
    case 'relalpha'
        if ~isfield(cfg,'rel_bands') || isempty(cfg.rel_bands)
            cfg.rel_bands = struct('delta',-4,'delta_theta',-3,'theta',-2, ...
                'theta_alpha',-1,'alpha',0,'beta1',1,'beta2',2,'gamma1',3);
        end
        bnames  = fieldnames(cfg.rel_bands)';
        nBands  = numel(bnames);
        bandRel = zeros(1,nBands);
        for b = 1:nBands, bandRel(b) = cfg.rel_bands.(bnames{b}); end
        % Bands alternate around alpha, so direction follows from parity.
        wantDir = 1 - 2*mod(abs(bandRel),2);      % even -> +1 peak, odd -> -1 trough
        bandDir = cell(1,nBands);
        for b = 1:nBands
            if wantDir(b) > 0, bandDir{b} = 'peak'; else, bandDir{b} = 'trough'; end
        end
        bandEdges = nan(nBands,2);

    case 'hz'
        if ~isfield(cfg,'bands') || isempty(cfg.bands)
            cfg.bands = struct('delta',[1 4],'theta',[4 8],'alpha',[8 13], ...
                               'beta',[13 30],'gamma',[30 90]);
        end
        if ~isfield(cfg,'band_dir') || isempty(cfg.band_dir), cfg.band_dir = struct(); end
        bnames = fieldnames(cfg.bands)';
        nBands = numel(bnames);
        bandEdges = zeros(nBands,2); bandDir = cell(1,nBands); wantDir = zeros(1,nBands);
        for b = 1:nBands
            bandEdges(b,:) = cfg.bands.(bnames{b});
            if isfield(cfg.band_dir, bnames{b})
                bandDir{b} = lower(char(cfg.band_dir.(bnames{b})));
            elseif strcmpi(bnames{b}, 'delta')
                bandDir{b} = 'trough';
            else
                bandDir{b} = 'peak';
            end
            switch bandDir{b}
                case {'peak','peaks','p'},     wantDir(b) =  1; bandDir{b} = 'peak';
                case {'trough','troughs','t'}, wantDir(b) = -1; bandDir{b} = 'trough';
                otherwise
                    error('lavi_roi_band_estimates:badDir', ...
                        'band_dir.%s must be ''peak'' or ''trough'', got ''%s''.', ...
                        bnames{b}, bandDir{b});
            end
        end
        bandRel = nan(1,nBands);

    otherwise
        error('lavi_roi_band_estimates:badMode', ...
            'cfg.band_mode must be ''relalpha'' or ''hz'', got ''%s''.', mode);
end

% ---- ROI channels -> columns of borders_all_subj (case-insensitive, since
% e.g. TalKennet's LAVI labels store 'IZ' where OSF has 'Iz') ----
[tf, loc] = ismember(upper(cfg.roi_channels), upper(cfg.chanLabels));
cols = loc(tf);
if isempty(cols)
    error('lavi_roi_band_estimates:noROIChannels', ...
        'None of the ROI channels are among cfg.chanLabels.');
end
if any(~tf)
    warning('lavi_roi_band_estimates:missingChannels', ...
        '%d of %d ROI channels not in the border columns (%s); using the rest.', ...
        sum(~tf), numel(tf), strjoin(cfg.roi_channels(~tf), ','));
end
chanUsed = cfg.chanLabels(cols);

% ---- subject ID -> row of borders_all_subj ----
id2row = containers.Map();
for k = 1:numel(cfg.LAVI_arr)
    id2row(subjID(cfg.LAVI_arr{k})) = k;
end

nRowsAvail = size(borders_all_subj, 1);
laviEst = struct('name',{},'bandNames',{},'bandDir',{},'bandMode',{},'bandRel',{}, ...
                 'bandEdges',{},'peakFreq',{},'peakVal',{},'bandLo',{},'bandHi',{}, ...
                 'IDs',{},'chan',{},'nChanUsed',{}, ...
                 'laviRange',{},'laviContrast',{},'laviRatio',{}, ...
                 'nPeakUsed',{},'nTroughUsed',{},'nChanRange',{});

for g = 1:numel(groups)
    dat   = groups(g).data_lavi;
    nSubj = numel(dat);
    peakFreq  = nan(nSubj, nBands);
    peakVal   = nan(nSubj, nBands);
    bandLo    = nan(nSubj, nBands);
    bandHi    = nan(nSubj, nBands);
    nChanUsed = zeros(nSubj, nBands);
    laviRange   = nan(nSubj, 1);
    nChanRange  = zeros(nSubj, 1);
    IDs = cell(1, nSubj);

    for s = 1:nSubj
        IDs{s} = subjID(dat{s});

        % ---- (1) laviRange: read straight off the rhythmicity CURVE ------
        % Deliberately independent of ABBA: no band, no extremum, no
        % significance test enters here, so a subject whose peaks/troughs were
        % all rejected still gets a real number instead of a value computed
        % over whatever handful of extrema happened to survive.
        % Aggregated per channel and then averaged, matching how every band
        % estimate below is aggregated (max-min of the ROI-MEAN curve would be
        % a different, smaller quantity, because averaging channels smears
        % extrema that sit at slightly different frequencies).
        d = dat{s};
        if isfield(d,'powspctrm') && isfield(d,'label')
            dlbl = d.label; if ~iscell(dlbl), dlbl = cellstr(dlbl); end
            [dtf, dloc] = ismember(upper(chanUsed), upper(dlbl));
            ridx = dloc(dtf);
            if ~isempty(ridx)
                if isfield(d,'freq') && ~isempty(d.freq)
                    fmask = d.freq(:).' <= cfg.fmax;
                else
                    fmask = true(1, size(d.powspctrm,2));
                end
                Lsub  = d.powspctrm(ridx, fmask);              % nCh x nFreq
                perCh = max(Lsub, [], 2, 'omitnan') - min(Lsub, [], 2, 'omitnan');
                laviRange(s)  = mean(perCh, 'omitnan');
                nChanRange(s) = sum(isfinite(perCh));
            end
        end

        if ~isKey(id2row, IDs{s}), continue; end
        row = id2row(IDs{s});
        if row > nRowsAvail, continue; end

        for b = 1:nBands
            chF = []; chV = []; chLo = []; chHi = [];
            for c = cols(:)'
                B = borders_all_subj{row, c};
                if isempty(B) || ~ismatrix(B) || size(B,2) < 11, continue; end

                if strcmp(mode,'relalpha')
                    % Exactly one band carries each Rel_alpha index, so there
                    % is nothing to choose between. NaN (no alpha anchor for
                    % this channel) never matches, so those channels drop out.
                    k = find(B(:,10) == bandRel(b), 1);
                    if isempty(k), continue; end
                    if cfg.require_sig && B(k,11) == 0, continue; end
                else
                    lo = bandEdges(b,1); hi = bandEdges(b,2);
                    if b < nBands
                        inBand = B(:,6) >= lo & B(:,6) < hi;   % upper edge exclusive
                    else
                        inBand = B(:,6) >= lo & B(:,6) <= hi;  % last band closes
                    end
                    keep = inBand & B(:,9) == wantDir(b);
                    if cfg.require_sig, keep = keep & B(:,11) ~= 0; end
                    if ~any(keep), continue; end
                    % dominant extremum: highest peak / deepest trough
                    ki = find(keep);
                    [~, sel] = max(wantDir(b) * B(ki,7));
                    k = ki(sel);
                end

                chF(end+1)  = B(k,6); %#ok<AGROW>
                chV(end+1)  = B(k,7); %#ok<AGROW>
                chLo(end+1) = B(k,4); %#ok<AGROW>
                chHi(end+1) = B(k,5); %#ok<AGROW>
            end
            if ~isempty(chF)
                peakFreq(s,b)  = mean(chF);
                peakVal(s,b)   = mean(chV);
                bandLo(s,b)    = mean(chLo);
                bandHi(s,b)    = mean(chHi);
                nChanUsed(s,b) = numel(chF);
            end
        end
    end

    % ---- ROI-level rhythmicity summaries: one number per subject --------
    % peakVal is nSubj x nBands and is ALREADY significance-filtered: a band
    % with no significant extremum for this subject was skipped above
    % (cfg.require_sig -> column 11 of the border matrix) and left as NaN, and
    % so was a band no ROI channel could supply. 'omitnan' below therefore
    % means exactly "average the significant extrema this subject does have".
    isPk = strcmp(bandDir, 'peak');       % 1 x nBands, sustained bands
    isTr = strcmp(bandDir, 'trough');     % 1 x nBands, transient bands

    mPeak   = mean(peakVal(:, isPk), 2, 'omitnan');   % nSubj x 1
    mTrough = mean(peakVal(:, isTr), 2, 'omitnan');   % nSubj x 1

    % (2) contrast: sustained minus transient (baseline-free, cancels the median)
    laviContrast = mPeak - mTrough;
    % (3) ratio: sustained over transient (also baseline-free)
    laviRatio    = mPeak ./ mTrough;
    % (1) laviRange was filled from the raw curve inside the subject loop
    % above - it is intentionally NOT derived from peakVal, so unlike (2) and
    % (3) it survives a subject whose extrema all failed the significance test.

    % How many bands each side actually contributed, so that a subject built
    % from 1 peak + 1 trough can be told apart downstream from one built from
    % 4 + 4. Both are needed to filter the columns above sensibly.
    nPeakUsed   = sum(~isnan(peakVal(:, isPk)), 2);
    nTroughUsed = sum(~isnan(peakVal(:, isTr)), 2);

    laviEst(g).name      = groups(g).name;
    laviEst(g).bandNames = bnames;
    laviEst(g).bandDir   = bandDir;
    laviEst(g).bandMode  = mode;
    laviEst(g).bandRel   = bandRel;
    laviEst(g).bandEdges = bandEdges;
    laviEst(g).peakFreq  = peakFreq;
    laviEst(g).peakVal   = peakVal;
    laviEst(g).bandLo    = bandLo;
    laviEst(g).bandHi    = bandHi;
    laviEst(g).IDs       = IDs;
    laviEst(g).chan      = chanUsed;
    laviEst(g).nChanUsed = nChanUsed;
    laviEst(g).laviRange    = laviRange;
    laviEst(g).laviContrast = laviContrast;
    laviEst(g).laviRatio    = laviRatio;
    laviEst(g).nPeakUsed    = nPeakUsed;
    laviEst(g).nTroughUsed  = nTroughUsed;
    laviEst(g).nChanRange   = nChanRange;
end
end

% ======================================================================= %
function id = subjID(d)
id = d.ID;
if iscell(id), id = id{1}; end
id = char(string(id));
end
