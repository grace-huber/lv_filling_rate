function saveLeftVentricleResults(outDir, patientFolder, datasetName, label, datasetData, voxelSize, volumesPerSecond, sectionThicknessCm, overlayFps, results, sectionsByFrame, currentRadii)

if ~isfolder(outDir), mkdir(outDir); end
ovDir = fullfile(outDir, 'VolumeOverlays');
if ~isfolder(ovDir), mkdir(ovDir); end

numberOfFrames = size(datasetData, 4);
numberOfSections = numel(sectionsByFrame{1}.planeAreasSquareCm);
tracedPlanes = 1:numberOfSections - 1;
angleStep = 2 * pi / size(currentRadii, 3);

% Compute volumes/areas and save .mat and CSVs IMMEDIATELY (yes I did learn this lesson the hard way ... multiple times)
results.volumeMilliliters = zeros(numberOfFrames, 1);
results.planeAreasSquareCm = zeros(numberOfFrames, numberOfSections);
for f = 1:numberOfFrames
    sec = sectionsByFrame{f};
    r = squeeze(currentRadii(f, :, :));
    areasCm2 = 0.5 * sum(r .* r(:, [2:end 1]), 2)' * sin(angleStep) * voxelSize^2; %'
    pPos = (1:numel(tracedPlanes)) * sec.baseCm / numberOfSections;
    pos = [pPos, sec.baseCm];
    allA = [areasCm2, sec.baseAreaSquareCm];
    volMl = areasCm2(1) * pPos(1) / 2 ...
        + sum(diff(pos) / 3 .* (allA(1:end - 1) + allA(2:end) + sqrt(allA(1:end - 1) .* allA(2:end))));
    results.volumeMilliliters(f) = volMl;
    results.planeAreasSquareCm(f, :) = [areasCm2, sec.baseAreaSquareCm];
end
save(fullfile(outDir, 'LeftVentricleVolumeResults.mat'), 'results');

frameNums = (1:numberOfFrames)'; %'
tSec = (frameNums - 1) / volumesPerSecond;

cNames = "Calculated Volume";
vols = results.volumeMilliliters;
refFile = fullfile(patientFolder, 'ReferenceVolumes.csv');
if isfile(refFile)
    refTbl = readtable(refFile);
    if ismember('volume', refTbl.Properties.VariableNames)
        refAll = refTbl.volume;
    else
        refAll = refTbl.VolumeMilliliters;
    end
    refFrames = (1:numel(refAll))'; %'
    refT = (refFrames - 1) / volumesPerSecond;
    writeVolumeTable(refFile, refFrames, refT, refAll, discrete_filling_rate([refT, refAll]));
    cNames = ["Reference", cNames];
    vols = [refAll(frameNums), vols];
end
nC = numel(cNames);
cMet = cell(1, nC);
for c = 1:nC
    cMet{c} = discrete_filling_rate([tSec, vols(:, c)]);
end
writeVolumeTable(fullfile(outDir, 'LeftVentricleVolumes.csv'), frameNums, tSec, results.volumeMilliliters, cMet{end});
rates = cell2mat(cellfun(@(m) m.dVdt, cMet, 'UniformOutput', false));
toFr = @(s) s * volumesPerSecond + 1;
sumTbl = table(cNames', cellfun(@(m) m.EDV, cMet)', cellfun(@(m) toFr(m.t_EDV), cMet)', ...
    cellfun(@(m) m.ESV, cMet)', cellfun(@(m) toFr(m.t_ESV), cMet)', cellfun(@(m) m.SV, cMet)', ...
    cellfun(@(m) m.EF, cMet)', cellfun(@(m) m.PER, cMet)', cellfun(@(m) m.PER / m.EDV, cMet)', ...
    cellfun(@(m) toFr(m.t_PER), cMet)', cellfun(@(m) m.PFR, cMet)', ...
    cellfun(@(m) m.PFR / m.EDV, cMet)', cellfun(@(m) toFr(m.t_PFR), cMet)', ...
    'VariableNames', {'Curve', 'EDV_mL', 'EDFrame', 'ESV_mL', 'ESFrame', 'SV_mL', 'EF_percent', ...
    'PeakEjection_mLps', 'PeakEjection_EDVps', 'PeakEjectionFrame', 'PeakFilling_mLps', 'PeakFilling_EDVps', 'PeakFillingFrame'}); %'
writetable(sumTbl, fullfile(outDir, 'LeftVentricleVolumeSummary.csv'));

% Export summary plot
plotLeftVentricleVolume(datasetName, frameNums, tSec, vols, cNames, sumTbl.EF_percent', rates, fullfile(outDir, 'LeftVentricleVolume.png')); %'

% Export VolumeOverlays PNGs and MP4
vid = VideoWriter(fullfile(ovDir, 'VolumeOverlay.mp4'), 'MPEG-4');
vid.FrameRate = overlayFps;
open(vid);
cleanupVid = onCleanup(@() close(vid));
ovFig = figure('Visible', 'off', 'Color', 'w', 'Position', [100 100 1600 900]);
cleanupOv = onCleanup(@() closeIfValid(ovFig));
vidSize = [];
for f = 1:numberOfFrames
    sec = sectionsByFrame{f};
    sec.planeAreasSquareCm(tracedPlanes) = results.planeAreasSquareCm(f, tracedPlanes);
    sec.planeRadii = squeeze(currentRadii(f, :, :));
    volMl = results.volumeMilliliters(f);
    showVolumeOverlay(single(datasetData(:, :, :, f)), results.apex, squeeze(results.hingePoints(f, :, :)), sec, sectionThicknessCm / voxelSize, sprintf('%s (%s) frame %d: LV volume = %.1f mL', datasetName, label, f, volMl), ovFig);
    pngFile = fullfile(ovDir, sprintf('Frame%02d_VolumeOverlay.png', f));
    print(ovFig, pngFile, '-dpng', '-r100');
    img = imread(pngFile);
    if f == 1, vidSize = size(img, [1 2]); end
    writeVideo(vid, imresize(img, vidSize));
end
end

function writeVolumeTable(csvFile, frameNums, tSec, volMl, met)
dVdt2 = [met.dVdt; nan];
norm2 = [met.norm_dVdt; nan];
dVdt3 = [nan; (volMl(3:end) - volMl(1:end - 2)) ./ (tSec(3:end) - tSec(1:end - 2)); nan];
norm3 = dVdt3 / met.SV;
writetable(table(frameNums, tSec, volMl, dVdt2, dVdt3, norm2, norm3, ...
    'VariableNames', {'frame', 'time', 'volume', 'dVdt2', 'dVdt3', 'dVdt2_sv_norm', 'dVdt3_sv_norm'}), csvFile);
end

function closeIfValid(fig)
if isgraphics(fig), close(fig); end
end
