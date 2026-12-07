function [volumeMilliliters, sections] = calculateLeftVentricleVolume(volume, apex, axisDirection, hingePoints, numberOfSections, voxelSize, sectionThicknessCm)

numberOfAngles = 72;
angles = (0:numberOfAngles - 1) * 2 * pi / numberOfAngles;
cavityAngles = mod(pi / 2 - angles, 2 * pi);
angleStep = 2 * pi / numberOfAngles;

hingeNormal = cross(hingePoints(2, :) - hingePoints(1, :), hingePoints(4, :) - hingePoints(3, :));
baseCm = dot(mean(hingePoints, 1) - apex, hingeNormal) / dot(axisDirection, hingeNormal) * voxelSize;
layoutBase = apex + (baseCm / voxelSize) * axisDirection;
geometry = discGeometry(apex, layoutBase, numberOfSections);
tracedPlanes = 1:numberOfSections - 1;
planePositionsCm = (1:numberOfSections) * baseCm / numberOfSections;

firstDiameterCm = perpendicularDistance(hingePoints(1, :), hingePoints(2, :), axisDirection) * voxelSize;
secondDiameterCm = perpendicularDistance(hingePoints(3, :), hingePoints(4, :), axisDirection) * voxelSize;
baseAreaSquareCm = pi * firstDiameterCm * secondDiameterCm / 4;
aBase = max(firstDiameterCm / 2 / voxelSize, eps);
bBase = max(secondDiameterCm / 2 / voxelSize, eps);
baseRadii = aBase * bBase ./ hypot(bBase * cos(angles), aBase * sin(angles));

planeRadii = zeros(numel(tracedPlanes), numberOfAngles);
planeImages = cell(1, numel(tracedPlanes));
for planeIndex = tracedPlanes
    planeImg = extractObliqueSection(volume, geometry.planeCenters(planeIndex, :), geometry.firstPerpendicular, geometry.secondPerpendicular, geometry.halfSize, sectionThicknessCm / voxelSize);
    planeImages{planeIndex} = planeImg;
    [reliableFraction, radii] = segmentCavity(planeImg, geometry.centerPixel, 0.5 * geometry.longAxisLength, voxelSize, cavityAngles);
    areaSquareCm = 0.5 * sum(radii .* radii([2:end 1])) * sin(angleStep) * voxelSize^2;
    if reliableFraction < 0.35 || areaSquareCm <= 0 || areaSquareCm > 2.2 * baseAreaSquareCm
        radii = baseRadii * sqrt(planeIndex / numberOfSections);
    end
    planeRadii(planeIndex, :) = radii;
end

planeAreasSquareCm = zeros(1, numberOfSections);
planeAreasSquareCm(tracedPlanes) = 0.5 * sum(planeRadii .* planeRadii(:, [2:end 1]), 2)' * sin(angleStep) * voxelSize^2; %'

positionsCm = [planePositionsCm(tracedPlanes), baseCm];
areasSquareCm = [planeAreasSquareCm(tracedPlanes), baseAreaSquareCm];
lowerAreas = areasSquareCm(1:end - 1);
upperAreas = areasSquareCm(2:end);
volumeMilliliters = planeAreasSquareCm(1) * planePositionsCm(1) / 2 ...
    + sum(diff(positionsCm) / 3 .* (lowerAreas + upperAreas + sqrt(lowerAreas .* upperAreas)));

sections = struct('layoutBase', layoutBase, 'baseCm', baseCm, 'planeAreasSquareCm', planeAreasSquareCm, 'baseAreaSquareCm', baseAreaSquareCm, 'planeRadii', planeRadii, 'angles', angles, 'planeImages', {planeImages});
end

function distance = perpendicularDistance(firstPoint, secondPoint, axisDirection)
difference = secondPoint - firstPoint;
distance = norm(difference - dot(difference, axisDirection) * axisDirection);
end
