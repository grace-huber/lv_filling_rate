function [reliableFraction, outputRadii] = segmentCavity(shortAxisImage, centerPixel, maximumRadius, voxelSize, outputAngles)

smoothingSigmaCm = 0.15;
sectorEdgeMarginCm = 0.35;
bloodSampleRadiusCm = 0.5;
edgePersistenceCm = 0.15;
edgeFraction = 0.60;
minimumWallContrast = 0.3;
radiusStep = 0.5;

inFieldOfView = shortAxisImage > 0;
interiorFieldOfView = imerode(inFieldOfView, strel('disk', max(1, round(sectorEdgeMarginCm / voxelSize))));
[columnGrid, rowGrid] = meshgrid(1:size(shortAxisImage, 2), 1:size(shortAxisImage, 1));
distanceFromAxis = hypot(columnGrid - centerPixel, rowGrid - centerPixel);
searchRegion = distanceFromAxis <= maximumRadius & interiorFieldOfView;
if nnz(searchRegion) < 50
    searchRegion = distanceFromAxis <= maximumRadius & inFieldOfView;
    interiorFieldOfView = inFieldOfView;
end
if ~any(searchRegion, 'all')
    outputRadii = zeros(size(outputAngles));
    reliableFraction = 0;
    return
end

% Remove linear log-brightness tilt across the ultrasound sector
flatImage = double(shortAxisImage);
if nnz(searchRegion) > 100
    slope = [ones(nnz(searchRegion), 1), columnGrid(searchRegion) - centerPixel, rowGrid(searchRegion) - centerPixel] ...
        \ log(max(flatImage(searchRegion), 1));
    flatImage = flatImage ./ exp(slope(2) * (columnGrid - centerPixel) + slope(3) * (rowGrid - centerPixel));
    flatImage(~inFieldOfView) = 0;
end

% Normalized Gaussian smoothing inside the ultrasound sector
sigmaPixels = smoothingSigmaCm / voxelSize;
smoothedImage = imgaussfilt(flatImage, sigmaPixels) ./ max(imgaussfilt(double(inFieldOfView), sigmaPixels), eps);
smoothedImage(~inFieldOfView) = 0;

otsuThreshold = multithresh(smoothedImage(searchRegion));
bloodPixels = smoothedImage(distanceFromAxis <= min(bloodSampleRadiusCm / voxelSize, 0.5 * maximumRadius) ...
    & interiorFieldOfView & smoothedImage <= otsuThreshold);
if isempty(bloodPixels), bloodLevel = prctile(smoothedImage(searchRegion), 15); else, bloodLevel = median(bloodPixels); end
tissuePixels = smoothedImage(searchRegion & smoothedImage > otsuThreshold);
if isempty(tissuePixels), tissueLevel = max(smoothedImage(searchRegion)); else, tissueLevel = mean(tissuePixels); end
tissueContrast = max(tissueLevel - bloodLevel, eps);

radii = (0:radiusStep:maximumRadius)'; %'
rayColumns = centerPixel + radii * cos(outputAngles);
rayRows = centerPixel + radii * sin(outputAngles);
rayIntensities = interp2(smoothedImage, rayColumns, rayRows, 'linear', 0);
rayInFieldOfView = interp2(double(interiorFieldOfView), rayColumns, rayRows, 'nearest', 0) > 0;
rayPeaks = max(rayIntensities .* rayInFieldOfView, [], 1);

edgeThreshold = bloodLevel + edgeFraction * max(min(rayPeaks, tissueLevel) - bloodLevel, 0);
isWall = movmin(rayIntensities > edgeThreshold, [0 round(edgePersistenceCm / voxelSize / radiusStep)], 1) | ~rayInFieldOfView;
isWall(end, :) = true;
[~, borderIndices] = max(isWall, [], 1);

stoppedOnTissue = rayInFieldOfView(sub2ind(size(isWall), borderIndices, 1:numel(outputAngles))) & borderIndices < numel(radii);
isReliable = stoppedOnTissue & (rayPeaks - bloodLevel) >= minimumWallContrast * tissueContrast;
borderRadii = radii(borderIndices)'; %'
reliableFraction = nnz(isReliable) / numel(outputAngles);
if nnz(isReliable) < 6, isReliable = true(size(outputAngles)); end

% Force a clean ellipse (2-pass outlier trim)
fitAngles = outputAngles(isReliable);
fitRadii = borderRadii(isReliable);
for fitPass = 1:2
    ellipseRadii = fitEllipseRadii(fitAngles, fitRadii, outputAngles);
    residuals = (fitRadii - ellipseRadii(isReliable)) ./ ellipseRadii(isReliable);
    keep = residuals >= -0.2 & residuals <= 0.15;
    if nnz(keep) >= 6
        fitAngles = fitAngles(keep);
        fitRadii = fitRadii(keep);
        isReliable(isReliable) = keep;
    end
end
outputRadii = fitEllipseRadii(fitAngles, fitRadii, outputAngles);
end

function ellipseRadii = fitEllipseRadii(fitAngles, fitRadii, angles)
ellipseRadii = median(fitRadii) * ones(size(angles));
if nnz(fitRadii > 0) < 6, return; end
x = fitRadii(:) .* cos(fitAngles(:));
y = fitRadii(:) .* sin(fitAngles(:));
conic = [x.^2, x .* y, y.^2, x, y] \ ones(numel(x), 1);
q = conic(1) * cos(angles).^2 + conic(2) * cos(angles) .* sin(angles) + conic(3) * sin(angles).^2;
l = conic(4) * cos(angles) + conic(5) * sin(angles);
if 4 * conic(1) * conic(3) - conic(2)^2 > 0 && all(q > 0)
    candidateRadii = (-l + sqrt(l.^2 + 4 * q)) ./ (2 * q);
    if all(candidateRadii > 0) && max(candidateRadii) <= 1.5 * max(fitRadii)
        ellipseRadii = candidateRadii;
    end
end
end
