function showVolumeOverlay(volume, apex, hingePoints, sections, sectionThickness, figureTitle, figureHandle)

lineColor = [223 0 255] / 255;
markerColor = [0 119 255] / 255;
lineWidth = 2.25;
planeLineWidth = 1.5;
viewHalfSizeCm = 7;
viewCenterFromApexCm = 5.5;
planeZoomHalfSizeCm = 4.5;
numberOfPlanes = numel(sections.planeAreasSquareCm);
geometry = discGeometry(apex, sections.layoutBase, numberOfPlanes);
centerPixel = geometry.centerPixel;
inPlaneDirections = [geometry.firstPerpendicular; geometry.secondPerpendicular];
voxelSize = sections.baseCm / norm(sections.layoutBase - apex);
viewHalfSize = ceil(viewHalfSizeCm / voxelSize);
viewCenterFromApex = viewCenterFromApexCm / voxelSize;
borderColors = {'blue', 'red'};
cardinalAngleIdx = [37, 1; 55, 19];
sinA = sin(sections.angles);
cosA = cos(sections.angles);
figureSize = [1600 900];
viewHeight = 0.61;
viewWidth = viewHeight * figureSize(2) / figureSize(1);
viewBottom = 0.265;
viewLefts = [0.25 0.75] - viewWidth / 2;
planeSide = min(0.19 * figureSize(2), 0.96 * figureSize(1) / numberOfPlanes - 12);
planeWidth = planeSide / figureSize(1);
planeHeight = planeSide / figureSize(2);
planeLefts = 0.02 + ((1:numberOfPlanes) - 0.5) * 0.96 / numberOfPlanes - planeWidth / 2;
planeBottom = 0.02;

clf(figureHandle);
set(figureHandle, 'Color', 'w');

for viewIndex = 1:2
    axesHandle = axes(figureHandle, 'Position', [viewLefts(viewIndex), viewBottom, viewWidth, viewHeight]);
    viewDirection = inPlaneDirections(viewIndex, :);
    % Fixed window around the apex (the apex is the same in every frame), so the view does not shift or rescale
    % from frame to frame as the mitral hinges move. Drawn in the same pixel coordinates as the outline below
    viewCenter = apex + viewCenterFromApex * geometry.longAxisDirection;
    viewCenterRow = geometry.planeRows(1) + viewCenterFromApex;
    imshow(extractObliqueSlice(volume, viewCenter, geometry.longAxisDirection, viewDirection, viewHalfSize), [], ...
        'XData', centerPixel + [-viewHalfSize viewHalfSize], 'YData', viewCenterRow + [-viewHalfSize viewHalfSize]);
    hold on

    viewHinges = hingePoints(2 * viewIndex - [1 0], :);
    [outlineX, outlineY, ~, ~, hingeColumns, hingeRows] = ...
        longAxisCurve(geometry, sections.planeRadii, cardinalAngleIdx(viewIndex, :), viewHinges, viewDirection);
    plot(outlineX, outlineY, ':', 'Color', lineColor, 'LineWidth', lineWidth);
    plot(hingeColumns, hingeRows, ':', 'Color', lineColor, 'LineWidth', lineWidth);
    plot(hingeColumns, hingeRows, '+', 'Color', markerColor, 'MarkerSize', 12, 'LineWidth', 2);
    plot(centerPixel, geometry.planeRows(1), '+', 'Color', markerColor, 'MarkerSize', 12, 'LineWidth', 2);
    xlim(centerPixel + [-viewHalfSize viewHalfSize] + [-0.5 0.5]);
    ylim(viewCenterRow + [-viewHalfSize viewHalfSize] + [-0.5 0.5]);
    % Border on the view limits (addborder assumes the image starts at pixel 1, which this window does not)
    borderX = axesHandle.XLim; borderY = axesHandle.YLim;
    plot(borderX([1 2 2 1 1]), borderY([1 1 2 2 1]), '-', 'Color', borderColors{viewIndex}, 'LineWidth', 2);
    title(sprintf('Long axis view %d (%s)', viewIndex, borderColors{viewIndex}));
end

zoomLimits = centerPixel + [-1 1] * planeZoomHalfSizeCm / voxelSize; % fixed zoom, so planes do not rescale per frame
for planeIndex = 1:numberOfPlanes
    axes(figureHandle, 'Position', [planeLefts(planeIndex), planeBottom, planeWidth, planeHeight]);
    if planeIndex < numberOfPlanes
        planeImg = sections.planeImages{planeIndex};
    else
        planeImg = extractObliqueSection(volume, geometry.planeCenters(planeIndex, :), ...
            geometry.firstPerpendicular, geometry.secondPerpendicular, geometry.halfSize, sectionThickness);
    end
    imshow(planeImg, []);
    hold on
    xlim(zoomLimits);
    ylim(zoomLimits);
    if planeIndex < numberOfPlanes
        r = sections.planeRadii(planeIndex, :);
        plot(centerPixel + [r r(1)] .* [sinA sinA(1)], centerPixel + [r r(1)] .* [cosA cosA(1)], ':', 'Color', lineColor, 'LineWidth', planeLineWidth);
        title({sprintf('Plane %d', planeIndex), sprintf('%.1f cm^2', sections.planeAreasSquareCm(planeIndex))}, 'FontSize', 8);
    else
        title({sprintf('Base (plane %d)', planeIndex), sprintf('hinges %.1f cm^2', sections.baseAreaSquareCm)}, 'FontSize', 8);
    end
end

sgtitle(figureHandle, figureTitle, 'Interpreter', 'none');
end
