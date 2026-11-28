% Save all currently open MATLAB figures as high-quality SVG files.
% Run this directly in the Command Window of the MATLAB session that
% has the figures open (it will not work from a different session).

figDir = 'C:\Users\yarde\Documents\MONAD_Git\additional_functions\FOOOF\figures';
if ~exist(figDir, 'dir')
    mkdir(figDir);
end

figs = findall(groot, 'Type', 'figure');
figs = flipud(figs); % order by figure number ascending

for i = 1:numel(figs)
    fig = figs(i);
    figName = get(fig, 'Name');
    if isempty(figName)
        baseName = sprintf('figure_%d', fig.Number);
    else
        baseName = sprintf('figure_%d_%s', fig.Number, matlab.lang.makeValidName(figName));
    end
    outFile = fullfile(figDir, baseName);
    print(fig, outFile, '-dsvg');
end

fprintf('Saved %d figures to %s\n', numel(figs), figDir);
