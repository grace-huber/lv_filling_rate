function editLeftVentricleOutlines(datasetName)
% Initializes new patients, adjusts apex, hinges, and wall outlines, and saves results under Results/<dataset>/{baseline,grace,aurea}/
%
% Ex:
%   editLeftVentricleOutlines('p065_lp1a')     % uses frame rates / frames saved to DatasetConfig

% Input handling
if nargin < 1 || isempty(datasetName)
    fprintf('Incorrect entry\n');
    return
end

datasetName = regexprep(strtrim(char(datasetName)), '\.dcm$', '', 'ignorecase');
datasetsDir = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'Datasets');
if ~isfile(fullfile(datasetsDir, [datasetName '.dcm']))
    fprintf('Dataset not found\n');
    return
end

% Var declarations
ws = loadWorkspaceConfig(datasetName);
if isempty(ws), return; end
dataset = resampleDicom(ws.datasetFile);
voxelSize = dataset.widthspan / dataset.width;
if ~isempty(ws.volumesToUse)
    dataset.data = dataset.data(:, :, :, ws.volumesToUse + 1);
end
numberOfFrames = size(dataset.data, 4);
numberOfSections = ws.numberOfSections;
sectionThicknessCm = ws.sectionThicknessCm;
tracedPlanes = 1:numberOfSections - 1;
numTraced = numel(tracedPlanes);
numberOfAngles = 72;
angles = (0:numberOfAngles - 1) * 2 * pi / numberOfAngles;
sinA = sin(angles);
cosA = cos(angles);

baseFile = ws.resultsFile;
userFolders = {'grace', 'aurea'};
userLabels = {'Grace most recent', 'Aurea most recent'};

[baseResults, isBrandNew] = loadOrInitializeBaseline();
results = baseResults;
hingesEdited = repmat(~isBrandNew, numberOfFrames, 1);

% Lazy per-frame caches (switch out)
apex = results.apex;
axisDirection = results.axisDirection;
autoDirty = true(numberOfFrames, 1);
autoSections = cell(numberOfFrames, 1);
autoRadii = zeros(numberOfFrames, numTraced, numberOfAngles);
autoVolumes = zeros(numberOfFrames, 1);
manualRadii = nan(numberOfFrames, numTraced, numberOfAngles);
currentRadii = zeros(numberOfFrames, numTraced, numberOfAngles);
viewImgCache = cell(numberOfFrames, 2);
planeImgCache = cell(numberOfFrames, numberOfSections);
geomCache = cell(numberOfFrames, 1);

currentFrame = 1;
selectedPlane = 1;
isBusy = false;
showPrevOutline = true;
showNextOutline = false;
showOutline = true;

viewHalfSize = ceil(7 / voxelSize);
viewCenterFromApex = 5.5 / voxelSize;
planeZoomHalfSize = 4.5 / voxelSize;
lineColor = [223 0 255] / 255;
prevColor = [0.2 0.95 0.35];
nextColor = [1 0.65 0.1];
ellipseHandles = 1:9:72;
cardinalAngleIdx = [37, 1; 55, 19];
drag = struct('active', false, 'source', '', 'moved', false);

[sourceOptions, sourceTags, defaultSourceIdx, defaultSaveIdx] = buildSourceMenu();
lastSaveUser = userFolders{defaultSaveIdx};
if ~strcmp(sourceTags{defaultSourceIdx}, 'auto')
    loadVersionByTag(sourceTags{defaultSourceIdx}, false);
end

% Editor setup
mainFig = figure(101); clf(mainFig);
theme(mainFig, 'light');
set(mainFig, 'Name', sprintf('LV Outline Editor — %s', datasetName), 'Position', [40 40 1540 900], 'Color', 'w', 'NumberTitle', 'off', 'MenuBar', 'none', 'ToolBar', 'none', 'WindowButtonDownFcn', @onMainMouseDown, 'WindowButtonMotionFcn', @onMainMouseMotion, 'WindowButtonUpFcn', @onMouseUp, 'KeyPressFcn', @onKeyPress);

% Top bar (Prev, Next, Prev/Next Ghost, Show Outline, Regenerate Outline, Reset Frame, Save & Export)
uicontrol(mainFig, 'Style', 'pushbutton', 'String', '< Prev', 'FontSize', 10, 'Units', 'normalized', 'Position', [0.02 0.945 0.06 0.04], 'Callback', @(~,~) stepFrame(-1));
frameLabel = uicontrol(mainFig, 'Style', 'text', 'String', '', 'FontSize', 11, 'FontWeight', 'bold', 'BackgroundColor', 'w', 'Units', 'normalized', 'Position', [0.085 0.945 0.085 0.036]);
uicontrol(mainFig, 'Style', 'pushbutton', 'String', 'Next >', 'FontSize', 10, 'Units', 'normalized', 'Position', [0.175 0.945 0.06 0.04], 'Callback', @(~,~) stepFrame(1));
uicontrol(mainFig, 'Style', 'checkbox', 'String', 'Prev Frame Ghost', 'FontSize', 9.5, 'Value', 1, 'BackgroundColor', 'w', 'Units', 'normalized', 'Position', [0.245 0.945 0.10 0.04], 'Callback', @(s,~) toggleFlag('prev', logical(get(s, 'Value'))));
uicontrol(mainFig, 'Style', 'checkbox', 'String', 'Next Frame Ghost', 'FontSize', 9.5, 'Value', 0, 'BackgroundColor', 'w', 'Units', 'normalized', 'Position', [0.35 0.945 0.10 0.04], 'Callback', @(s,~) toggleFlag('next', logical(get(s, 'Value'))));
uicontrol(mainFig, 'Style', 'checkbox', 'String', 'Show Outline', 'FontSize', 9.5, 'Value', 1, 'BackgroundColor', 'w', 'Units', 'normalized', 'Position', [0.455 0.945 0.09 0.04], 'Callback', @(s,~) toggleFlag('outline', logical(get(s, 'Value'))));
sourcePopup = uicontrol(mainFig, 'Style', 'popupmenu', 'String', sourceOptions, 'Value', defaultSourceIdx, 'FontSize', 9.5, 'Units', 'normalized', 'Position', [0.55 0.947 0.125 0.035], 'Callback', @(s,~) loadVersionByTag(sourceTags{get(s, 'Value')}, true));
uicontrol(mainFig, 'Style', 'pushbutton', 'String', 'Regenerate Outline', 'FontSize', 9.5, 'Units', 'normalized', 'Position', [0.685 0.945 0.10 0.04], 'Callback', @(~,~) regenerateOutline());
uicontrol(mainFig, 'Style', 'pushbutton', 'String', 'Reset Frame', 'FontSize', 10, 'Units', 'normalized', 'Position', [0.79 0.945 0.08 0.04], 'Callback', @(~,~) resetTarget('frame'));
saveButton = uicontrol(mainFig, 'Style', 'pushbutton', 'String', 'Save & Export', 'FontSize', 10, 'FontWeight', 'bold',  'BackgroundColor', [0.11 0.45 0.25], 'ForegroundColor', 'w',  'Units', 'normalized', 'Position', [0.88 0.945 0.10 0.04], 'Callback', @(~,~) saveAndExport());

% Fig layout
figSize = [1540 900];
viewH = 0.62; viewW = viewH * figSize(2) / figSize(1);
viewLefts = [0.25 0.75] - viewW / 2;
planeSide = min(0.18 * figSize(2), 0.96 * figSize(1) / numberOfSections - 12);
planeW = planeSide / figSize(1); planeH = planeSide / figSize(2);
planeLefts = 0.02 + ((1:numberOfSections) - 0.5) * 0.96 / numberOfSections - planeW / 2;

viewAxes = gobjects(1, 2);
planeAxes = gobjects(1, numberOfSections);
for initV = 1:2, viewAxes(initV) = axes(mainFig, 'Position', [viewLefts(initV), 0.27, viewW, viewH]); end
for initP = 1:numberOfSections, planeAxes(initP) = axes(mainFig, 'Position', [planeLefts(initP), 0.02, planeW, planeH]); end

viewImgObj = gobjects(1, 2); viewOutlineObj = gobjects(1, 2); viewBaseLineObj = gobjects(1, 2);
viewHandlesObj = gobjects(1, 2); viewHingeHandlesObj = gobjects(1, 2); viewApexHandleObj = gobjects(1, 2);
planeImgObj = gobjects(1, numberOfSections); planeAutoObj = gobjects(1, numTraced); planeContourObj = gobjects(1, numTraced);
zoomFig = gobjects(1); zoomAx = gobjects(1); zoomImgObj = gobjects(1);
zoomAutoObj = gobjects(1); zoomContourObj = gobjects(1); zoomHandlesObj = gobjects(1); zoomTitleObj = gobjects(1);

renderFrame(true);

%% --- Startup, versions & lazy per-frame computation ---
    function [res, brandNew] = loadOrInitializeBaseline()
        brandNew = ~isfile(baseFile);
        if ~brandNew
            res = load(baseFile, 'results').results;
            return
        end
        res = struct('centerPoint', selectLeftVentricleCenter(dataset.data(:, :, :, 1)));
        axisDir = [0 0 1];
        res.apex = res.centerPoint - (3.5 / voxelSize) * axisDir;
        res.axisDirection = axisDir;
        [fp, sp] = perpendicularDirections(axisDir);
        basePt = res.centerPoint + (3.5 / voxelSize) * axisDir;
        rH = 1.5 / voxelSize;
        initH = [basePt - rH * fp; basePt + rH * fp; basePt - rH * sp; basePt + rH * sp];
        res.hingePoints = repmat(reshape(initH, [1 4 3]), [numberOfFrames 1 1]);
    end

    function [opts, tags, defSrc, defSave] = buildSourceMenu()
        opts = {'Computer baseline'}; tags = {'auto'};
        defSrc = 1; defSave = 1; latestTime = -inf;
        for u = 1:numel(userFolders)
            uFile = fullfile(ws.patientFolder, userFolders{u}, 'LeftVentricleVolumeResults.mat');
            if isfile(uFile)
                opts{end + 1} = userLabels{u}; %#ok<AGROW>
                tags{end + 1} = userFolders{u}; %#ok<AGROW>
                info = dir(uFile);
                if info.datenum > latestTime
                    latestTime = info.datenum; defSrc = numel(tags); defSave = u;
                end
            end
        end
    end

    function loadVersionByTag(tag, redraw)
        if isBusy || (redraw && currentFrame ~= 1), return; end
        if redraw
            setFaded(true);
            cleanupFade = onCleanup(@() setFaded(false));
        end
        newManual = nan(numberOfFrames, numTraced, numberOfAngles);
        if strcmp(tag, 'auto')
            loaded = baseResults;
        else
            loaded = load(fullfile(ws.patientFolder, tag, 'LeftVentricleVolumeResults.mat'), 'results').results;
            if isfield(loaded, 'manualPlaneRadii'), newManual = loaded.manualPlaneRadii; end
            lastSaveUser = tag;
        end
        geomChanged = ~isequal(loaded.apex, apex) || ~isequal(loaded.axisDirection, axisDirection) || ~isequal(loaded.hingePoints, results.hingePoints);
        results = loaded; apex = results.apex; axisDirection = results.axisDirection;
        manualRadii = newManual;
        if geomChanged
            invalidateFrames(1:numberOfFrames, true);
        else
            currentRadii = autoRadii;
            currentRadii(isfinite(manualRadii)) = manualRadii(isfinite(manualRadii));
        end
        if redraw, renderFrame(true); end
    end

    function invalidateFrames(frameList, clearViews)
        autoDirty(frameList) = true;
        geomCache(frameList) = {[]};
        planeImgCache(frameList, :) = {[]};
        if clearViews, viewImgCache(frameList, :) = {[]}; end
    end

    function ensureFrameReady(f, needImages)
        if autoDirty(f)
            vol = single(dataset.data(:, :, :, f));
            [autoVolumes(f), fSec] = calculateLeftVentricleVolume(vol, apex, axisDirection, squeeze(results.hingePoints(f, :, :)), numberOfSections, voxelSize, sectionThicknessCm);
            autoSections{f} = fSec;
            autoRadii(f, :, :) = fSec.planeRadii;
            uFrame = fSec.planeRadii;
            fMan = squeeze(manualRadii(f, :, :));
            uFrame(isfinite(fMan)) = fMan(isfinite(fMan));
            currentRadii(f, :, :) = uFrame;
            autoDirty(f) = false;
        end
        if needImages && isempty(geomCache{f})
            geom = discGeometry(apex, autoSections{f}.layoutBase, numberOfSections);
            geomCache{f} = geom;
            vol = single(dataset.data(:, :, :, f));
            inDirs = [geom.firstPerpendicular; geom.secondPerpendicular];
            viewCenter = apex + viewCenterFromApex * geom.longAxisDirection;
            for v = 1:2
                if isempty(viewImgCache{f, v})
                    viewImgCache{f, v} = extractObliqueSlice(vol, viewCenter, geom.longAxisDirection, inDirs(v, :), viewHalfSize);
                end
            end
            for p = 1:numTraced
                planeImgCache{f, p} = autoSections{f}.planeImages{p};
            end
            planeImgCache{f, numberOfSections} = extractObliqueSection(vol, geom.planeCenters(numberOfSections, :), geom.firstPerpendicular, geom.secondPerpendicular, geom.halfSize, sectionThicknessCm / voxelSize);
        end
    end

%% --- Small geometry & UI helpers ---
    function hideAxesInteractivity(ax)
        if ~isempty(ax.Toolbar) && isgraphics(ax.Toolbar), ax.Toolbar.Visible = 'off'; end
        disableDefaultInteractivity(ax);
    end

    function setFaded(faded)
        isBusy = faded;
        alphaVal = 1.0 - 0.65 * double(faded);
        for h = [viewImgObj, planeImgObj, zoomImgObj]
            if isgraphics(h), set(h, 'AlphaData', alphaVal); end
        end
        drawnow;
    end

    function h = plotPolar(ax, cp, r, style, col, lw, vis)
        h = plot(ax, cp + [r r(1)] .* [sinA sinA(1)], cp + [r r(1)] .* [cosA cosA(1)], style, 'Color', col, 'LineWidth', lw, 'Visible', vis, 'HitTest', 'off');
    end

    function [outX, outY, lEdge, rEdge, hCols, hRows] = frameLongAxisCurve(fIdx, vIdx)
        g = geomCache{fIdx};
        inDirs = [g.firstPerpendicular; g.secondPerpendicular];
        [outX, outY, lEdge, rEdge, hCols, hRows] = longAxisCurve(g, squeeze(currentRadii(fIdx, :, :)), cardinalAngleIdx(vIdx, :), squeeze(results.hingePoints(fIdx, 2 * vIdx - [1 0], :)), inDirs(vIdx, :));
    end

    function updated = ellipseFromHandles(r8, dragLoc)
        r8 = max(1, r8(:));
        x = r8 .* sinA(ellipseHandles)';
        y = r8 .* cosA(ellipseHandles)';
        w = ones(numel(r8), 1);
        w(dragLoc) = 6;
        c = (w .* [x.^2, x .* y, y.^2, x, y]) \ w;
        q = c(1) * sinA.^2 + c(2) * sinA .* cosA + c(3) * cosA.^2;
        l = c(4) * sinA + c(5) * cosA;
        if 4 * c(1) * c(3) - c(2)^2 > 0 && all(q > 0)
            cand = (-l + sqrt(l.^2 + 4 * q)) ./ (2 * q);
            if all(cand > 0) && max(cand) <= 2.5 * max(r8)
                updated = cand;
                return
            end
        end
        r1 = r8(1); r19 = r8(3); r37 = r8(5); r55 = r8(7);
        A = 1 / (r19 * r55); D = (r55 - r19) * A;
        B = 1 / (r1 * r37);  E = (r37 - r1)  * B;
        q = A * sinA.^2 + B * cosA.^2;
        l = D * sinA + E * cosA;
        updated = (-l + sqrt(l.^2 + 4 * q)) ./ (2 * q);
    end

%% --- Rendering ---
    function renderFrame(rebuildImages)
        f = currentFrame;
        ensureFrameReady(f, true);
        geom = geomCache{f}; cp = geom.centerPixel;
        viewCenterRow = geom.planeRows(1) + viewCenterFromApex;
        planeRows = geom.planeRows(tracedPlanes + 1);

        set(frameLabel, 'String', sprintf('Frame %d / %d', f, numberOfFrames));
        srcVis = 'off'; if f == 1, srcVis = 'on'; end
        set(sourcePopup, 'Visible', srcVis);

        lineVis = 'on'; if ~showOutline, lineVis = 'off'; end
        ghostFrames = []; ghostColors = {};
        if showPrevOutline && f > 1, ghostFrames(end + 1) = f - 1; ghostColors{end + 1} = prevColor; end
        if showNextOutline && f < numberOfFrames, ghostFrames(end + 1) = f + 1; ghostColors{end + 1} = nextColor; end
        for gf = ghostFrames, ensureFrameReady(gf, true); end

        for v = 1:2
            ax = viewAxes(v);
            [outX, outY, lEdge, rEdge, hCols, hRows] = frameLongAxisCurve(f, v);
            hx = [lEdge, rEdge]; hy = [planeRows, planeRows];

            if rebuildImages || ~isgraphics(viewImgObj(v))
                cla(ax);
                viewImgObj(v) = imshow(viewImgCache{f, v}, [], 'Parent', ax, 'XData', cp + [-viewHalfSize viewHalfSize], 'YData', viewCenterRow + [-viewHalfSize viewHalfSize]);
                set(viewImgObj(v), 'HitTest', 'off'); hold(ax, 'on');
                for gi = 1:numel(ghostFrames)
                    gf = ghostFrames(gi); gc = ghostColors{gi};
                    [gx, gy, ~, ~, ghC, ghR] = frameLongAxisCurve(gf, v);
                    dx = cp - geomCache{gf}.centerPixel; dy = geom.planeRows(1) - geomCache{gf}.planeRows(1);
                    plot(ax, gx + dx, gy + dy, ':', 'Color', gc, 'LineWidth', 1.6, 'HitTest', 'off');
                    plot(ax, ghC + dx, ghR + dy, ':', 'Color', gc, 'LineWidth', 1.3, 'HitTest', 'off');
                    plot(ax, ghC + dx, ghR + dy, '+', 'Color', gc, 'MarkerSize', 9, 'LineWidth', 1.5, 'HitTest', 'off');
                end
                viewOutlineObj(v) = plot(ax, outX, outY, ':', 'Color', lineColor, 'LineWidth', 1.6, 'Visible', lineVis, 'HitTest', 'off');
                viewBaseLineObj(v) = plot(ax, hCols, hRows, ':', 'Color', lineColor, 'LineWidth', 1.3, 'Visible', lineVis, 'HitTest', 'off');
                viewHingeHandlesObj(v) = plot(ax, hCols, hRows, 's', 'MarkerSize', 9.5, ...
                    'MarkerFaceColor', [0 0.72 1], 'MarkerEdgeColor', 'k', 'LineWidth', 1.3, 'HitTest', 'off');
                if f == 1
                    viewApexHandleObj(v) = plot(ax, cp, geom.planeRows(1), 'd', 'MarkerSize', 10, 'MarkerFaceColor', [1 0.38 0.12], 'MarkerEdgeColor', 'k', 'LineWidth', 1.3, 'HitTest', 'off');
                else
                    viewApexHandleObj(v) = plot(ax, cp, geom.planeRows(1), '+', 'Color', [0 119 255] / 255, 'MarkerSize', 11, 'LineWidth', 2, 'HitTest', 'off');
                end
                viewHandlesObj(v) = plot(ax, hx, hy, 'o', 'MarkerSize', 7.5, 'MarkerFaceColor', [1 0.85 0], 'MarkerEdgeColor', 'k', 'LineWidth', 1.1, 'HitTest', 'off');
                xlim(ax, cp + [-viewHalfSize viewHalfSize] + [-0.5 0.5]);
                ylim(ax, viewCenterRow + [-viewHalfSize viewHalfSize] + [-0.5 0.5]);
                title(ax, sprintf('Long axis view %d', v), 'FontSize', 10.5);
                hideAxesInteractivity(ax);
            else
                set(viewOutlineObj(v), 'XData', outX, 'YData', outY, 'Visible', lineVis);
                set(viewBaseLineObj(v), 'XData', hCols, 'YData', hRows, 'Visible', lineVis);
                set(viewHingeHandlesObj(v), 'XData', hCols, 'YData', hRows);
                set(viewHandlesObj(v), 'XData', hx, 'YData', hy);
            end
        end

        zLim = cp + [-1 1] * planeZoomHalfSize;
        for p = 1:numberOfSections
            ax = planeAxes(p);
            if rebuildImages || ~isgraphics(planeImgObj(p))
                cla(ax);
                planeImgObj(p) = imshow(planeImgCache{f, p}, [], 'Parent', ax);
                set(planeImgObj(p), 'HitTest', 'off'); hold(ax, 'on'); xlim(ax, zLim); ylim(ax, zLim);
                if p <= numTraced
                    planeAutoObj(p) = plotPolar(ax, cp, squeeze(autoRadii(f, p, :))', ':', [0.6 0.9 1], 1.0, lineVis);
                    for gi = 1:numel(ghostFrames)
                        plotPolar(ax, cp, squeeze(currentRadii(ghostFrames(gi), p, :))', ':', ghostColors{gi}, 1.2, 'on');
                    end
                    planeContourObj(p) = plotPolar(ax, cp, squeeze(currentRadii(f, p, :))', ':', lineColor, 1.4, lineVis);
                    title(ax, sprintf('Plane %d', p), 'FontSize', 9);
                else
                    title(ax, sprintf('Base (plane %d)', p), 'FontSize', 9);
                end
                hideAxesInteractivity(ax);
            elseif p <= numTraced
                cr = squeeze(currentRadii(f, p, :))';
                set(planeAutoObj(p), 'Visible', lineVis);
                set(planeContourObj(p), 'XData', cp + [cr cr(1)] .* [sinA sinA(1)], 'YData', cp + [cr cr(1)] .* [cosA cosA(1)], 'Visible', lineVis);
            end
        end
        if isgraphics(zoomFig), renderZoomWindow(rebuildImages); end
    end

%% --- Zoomed Short-Axis Editor (Circle & Reset only) ---
    function openZoomWindow(planeIdx)
        selectedPlane = planeIdx;
        if ~isgraphics(zoomFig)
            zoomFig = figure(102); clf(zoomFig);
            theme(zoomFig, 'light');
            set(zoomFig, 'Name', sprintf('Short-Axis Plane Editor — %s', datasetName), 'Position', [180 80 700 760], 'Color', 'w', 'NumberTitle', 'off', 'MenuBar', 'none', 'ToolBar', 'none',  'WindowButtonDownFcn', @onZoomMouseDown, 'WindowButtonMotionFcn', @onZoomMouseMotion, 'WindowButtonUpFcn', @onMouseUp, 'KeyPressFcn', @onKeyPress);
            zoomAx = axes(zoomFig, 'Position', [0.05 0.11 0.90 0.81]);
            uicontrol(zoomFig, 'Style', 'pushbutton', 'String', 'Circle', 'FontSize', 10.5, 'Units', 'normalized', 'Position', [0.28 0.02 0.20 0.055], 'Callback', @(~,~) circlePlane());
            uicontrol(zoomFig, 'Style', 'pushbutton', 'String', 'Reset', 'FontSize', 10.5, 'Units', 'normalized', 'Position', [0.52 0.02 0.20 0.055], 'Callback', @(~,~) resetTarget('plane'));
        else
            figure(zoomFig);
        end
        renderZoomWindow(true);
    end

    function renderZoomWindow(rebuildImage)
        f = currentFrame; p = selectedPlane;
        ensureFrameReady(f, true);
        cp = geomCache{f}.centerPixel;
        ar = squeeze(autoRadii(f, p, :))'; cr = squeeze(currentRadii(f, p, :))';
        hx = cp + cr(ellipseHandles) .* sinA(ellipseHandles); hy = cp + cr(ellipseHandles) .* cosA(ellipseHandles);
        ghostFrames = []; ghostColors = {}; rAll = [ar cr];
        if showPrevOutline && f > 1, ghostFrames(end + 1) = f - 1; ghostColors{end + 1} = prevColor; end
        if showNextOutline && f < numberOfFrames, ghostFrames(end + 1) = f + 1; ghostColors{end + 1} = nextColor; end
        for gf = ghostFrames
            ensureFrameReady(gf, false);
            rAll = [rAll, squeeze(currentRadii(gf, p, :))']; %#ok<AGROW>
        end
        zLim = cp + [-1 1] * max(3.5 / voxelSize, 1.5 * max(rAll));
        lineVis = 'on'; if ~showOutline, lineVis = 'off'; end

        if rebuildImage || ~isgraphics(zoomImgObj)
            cla(zoomAx);
            zoomImgObj = imshow(planeImgCache{f, p}, [], 'Parent', zoomAx);
            set(zoomImgObj, 'HitTest', 'off'); hold(zoomAx, 'on');
            plot(zoomAx, cp, cp, 'g+', 'MarkerSize', 10, 'LineWidth', 1.5, 'HitTest', 'off');
            zoomAutoObj = plotPolar(zoomAx, cp, ar, ':', [0.3 0.9 1], 1.6, lineVis);
            for gi = 1:numel(ghostFrames)
                plotPolar(zoomAx, cp, squeeze(currentRadii(ghostFrames(gi), p, :))', ':', ghostColors{gi}, 1.8, 'on');
            end
            zoomContourObj = plotPolar(zoomAx, cp, cr, ':', lineColor, 1.8, lineVis);
            zoomHandlesObj = plot(zoomAx, hx, hy, 'o', 'MarkerSize', 10, 'MarkerFaceColor', [1 0.85 0], 'MarkerEdgeColor', 'k', 'LineWidth', 1.5, 'HitTest', 'off');
            xlim(zoomAx, zLim); ylim(zoomAx, zLim);
            zoomTitleObj = title(zoomAx, '', 'FontSize', 12, 'Interpreter', 'none');
            hideAxesInteractivity(zoomAx);
        else
            set(zoomAutoObj, 'Visible', lineVis);
            set(zoomContourObj, 'XData', cp + [cr cr(1)] .* [sinA sinA(1)], 'YData', cp + [cr cr(1)] .* [cosA cosA(1)], 'Visible', lineVis);
            set(zoomHandlesObj, 'XData', hx, 'YData', hy);
        end
        set(zoomTitleObj, 'String', sprintf('%s frame %d/%d - plane %d', datasetName, f, numberOfFrames, p));
    end

%% --- Mouse, Keyboard & Actions ---
    function onMainMouseDown(~, ~)
        if isBusy, return; end
        f = currentFrame;
        geom = geomCache{f}; 
        cp = geom.centerPixel;
        pRows = geom.planeRows(tracedPlanes + 1);
        inDirs = [geom.firstPerpendicular; geom.secondPerpendicular];

        for v = 1:2
            ax = viewAxes(v); pt = ax.CurrentPoint(1, 1:2); xl = ax.XLim; yl = ax.YLim;
            if pt(1) >= xl(1) && pt(1) <= xl(2) && pt(2) >= yl(1) && pt(2) <= yl(2)
                lEdge = cp - currentRadii(f, :, cardinalAngleIdx(v, 1));
                rEdge = cp + currentRadii(f, :, cardinalAngleIdx(v, 2));
                [dWall, wIdx] = min(hypot([lEdge rEdge] - pt(1), [pRows pRows] - pt(2)));

                hIdxV = 2 * v - [1 0];
                vH = squeeze(results.hingePoints(f, hIdxV, :));
                hR = cp + (vH - geom.axisCenter) * geom.longAxisDirection';
                hC = cp + (vH - geom.axisCenter) * inDirs(v, :)';
                [dHinge, hLoc] = min(hypot(hC - pt(1), hR - pt(2)));

                dApex = inf; if f == 1, dApex = hypot(cp - pt(1), geom.planeRows(1) - pt(2)); end
                [minD, kind] = min([dWall, dHinge, dApex]);
                if minD <= 0.065 * diff(xl)
                    if kind == 1
                        pIdx = wIdx; side = 1;
                        if wIdx > numTraced, pIdx = wIdx - numTraced; side = 2; end
                        selectedPlane = pIdx; aIdx = cardinalAngleIdx(v, side);
                        hLoc = find(ellipseHandles == aIdx, 1);
                        drag = struct('active', true, 'source', 'longaxis', 'viewIdx', v, 'planeIdx', pIdx, 'side', side, 'hLoc', hLoc, 'r8', squeeze(currentRadii(f, pIdx, ellipseHandles))', 'centerPixel', cp, 'moved', false); %'
                    elseif kind == 2
                        drag = struct('active', true, 'source', 'hinge', 'viewIdx', v, 'hingeIdx', hIdxV(hLoc), 'centerPixel', cp, 'moved', false);
                    else
                        drag = struct('active', true, 'source', 'apex', 'viewIdx', v, 'centerPixel', cp, 'apexRow0', geom.planeRows(1), 'apexX', cp, 'apexY', geom.planeRows(1), 'moved', false);
                    end
                    return
                end
            end
        end

        for p = 1:numTraced
            ax = planeAxes(p); pt = ax.CurrentPoint(1, 1:2); xl = ax.XLim; yl = ax.YLim;
            if pt(1) >= xl(1) && pt(1) <= xl(2) && pt(2) >= yl(1) && pt(2) <= yl(2)
                openZoomWindow(p); return
            end
        end
    end

    function onMainMouseMotion(~, ~)
        if isBusy || ~drag.active, return; end
        ax = viewAxes(drag.viewIdx); 
        pt = ax.CurrentPoint(1, 1:2); 
        xl = ax.XLim; yl = ax.YLim;
        xNow = min(max(pt(1), xl(1)), xl(2)); 
        yNow = min(max(pt(2), yl(1)), yl(2));

        if strcmp(drag.source, 'longaxis')
            updatePlaneEllipse(drag.planeIdx, drag.hLoc, (2 * drag.side - 3) * (xNow - drag.centerPixel));
        elseif strcmp(drag.source, 'hinge')
            g = geomCache{currentFrame}; inDirs = [g.firstPerpendicular; g.secondPerpendicular];
            results.hingePoints(currentFrame, drag.hingeIdx, :) = g.axisCenter + (yNow - drag.centerPixel) * g.longAxisDirection + (xNow - drag.centerPixel) * inDirs(drag.viewIdx, :);
            drag.moved = true;
            renderFrame(false);
        elseif strcmp(drag.source, 'apex')
            drag.apexX = xNow; drag.apexY = yNow; drag.moved = true;
            set(viewApexHandleObj(drag.viewIdx), 'XData', xNow, 'YData', yNow);
        end
    end

    function onZoomMouseDown(~, ~)
        if isBusy, return; end
        f = currentFrame; p = selectedPlane; cp = geomCache{f}.centerPixel;
        pt = zoomAx.CurrentPoint(1, 1:2); xl = zoomAx.XLim; yl = zoomAx.YLim;
        if pt(1) < xl(1) || pt(1) > xl(2) || pt(2) < yl(1) || pt(2) > yl(2), return; end
        cr = squeeze(currentRadii(f, p, :))'; %'
        [minD, loc] = min(hypot(cp + cr(ellipseHandles) .* sinA(ellipseHandles) - pt(1), cp + cr(ellipseHandles) .* cosA(ellipseHandles) - pt(2)));
        if minD <= 0.10 * diff(xl)
            drag = struct('active', true, 'source', 'shortaxis', 'planeIdx', p, 'hLoc', loc, 'angleIdx', ellipseHandles(loc), 'r8', cr(ellipseHandles), 'centerPixel', cp, 'moved', false);
        end
    end

    function onZoomMouseMotion(~, ~)
        if isBusy || ~drag.active || ~strcmp(drag.source, 'shortaxis'), return; end
        pt = zoomAx.CurrentPoint(1, 1:2);
        rNew = (pt(1) - drag.centerPixel) * sinA(drag.angleIdx) + (pt(2) - drag.centerPixel) * cosA(drag.angleIdx);
        updatePlaneEllipse(drag.planeIdx, drag.hLoc, rNew);
    end

    function updatePlaneEllipse(pIdx, hLoc, rNew)
        r8 = drag.r8;
        r8(hLoc) = max(1, rNew);
        updated = ellipseFromHandles(r8, hLoc);
        currentRadii(currentFrame, pIdx, :) = updated;
        manualRadii(currentFrame, pIdx, :) = updated;
        drag.moved = true;
        renderFrame(false);
    end

    function onMouseUp(~, ~)
        if ~drag.active, return; end
        fin = drag; 
        drag.active = false;
        if ~fin.moved, return; end
        if strcmp(fin.source, 'hinge')
            f = currentFrame;
            hingesEdited(f) = true;
            untouched = find(~hingesEdited & (1:numberOfFrames)' > f);
            for tf = untouched', results.hingePoints(tf, :, :) = results.hingePoints(f, :, :); end
            syncHingeBase(f);
            renderFrame(false);
        elseif strcmp(fin.source, 'apex')
            if hypot(fin.apexX - fin.centerPixel, fin.apexY - fin.apexRow0) < 1.5, renderFrame(false); return; end
            setFaded(true);
            cleanupFade = onCleanup(@() setFaded(false));
            g = geomCache{1}; 
            inDirs = [g.firstPerpendicular; g.secondPerpendicular];
            baseAnchor = mean(squeeze(results.hingePoints(1, :, :)), 1);
            newApex = apex + (fin.apexY - fin.apexRow0) * g.longAxisDirection + (fin.apexX - fin.centerPixel) * inDirs(fin.viewIdx, :);
            newDir = (baseAnchor - newApex) / norm(baseAnchor - newApex);
            if dot(newDir, axisDirection) < 0, newDir = -newDir; end
            apex = newApex; axisDirection = newDir;
            results.apex = apex; results.axisDirection = axisDirection;
            manualRadii(:) = nan;
            invalidateFrames(1:numberOfFrames, true);
            renderFrame(true);
        end
    end

    function onKeyPress(~, ev)
        if isBusy, return; end
        switch ev.Key
            case 'leftarrow', stepFrame(-1);
            case 'rightarrow', stepFrame(1);
        end
    end

    function toggleFlag(which, val)
        if isBusy, return; end
        switch which
            case 'prev', showPrevOutline = val; renderFrame(true);
            case 'next', showNextOutline = val; renderFrame(true);
            case 'outline', showOutline = val; renderFrame(false);
        end
    end

    function stepFrame(delta)
        if isBusy, return; end
        nf = max(1, min(numberOfFrames, currentFrame + delta));
        if nf ~= currentFrame, currentFrame = nf; renderFrame(true); end
    end

    function circlePlane()
        if isBusy, return; end
        rAvg = max(1, mean(currentRadii(currentFrame, selectedPlane, :)));
        circ = rAvg * ones(1, numberOfAngles);
        currentRadii(currentFrame, selectedPlane, :) = circ;
        manualRadii(currentFrame, selectedPlane, :) = circ;
        renderFrame(false);
    end

    function syncHingeBase(f)
        if isempty(autoSections{f}), return; end
        hPts = squeeze(results.hingePoints(f, :, :));
        hNorm = cross(hPts(2, :) - hPts(1, :), hPts(4, :) - hPts(3, :));
        bCm = dot(mean(hPts, 1) - apex, hNorm) / dot(axisDirection, hNorm) * voxelSize;
        d1 = norm((hPts(2, :) - hPts(1, :)) - dot(hPts(2, :) - hPts(1, :), axisDirection) * axisDirection) * voxelSize;
        d2 = norm((hPts(4, :) - hPts(3, :)) - dot(hPts(4, :) - hPts(3, :), axisDirection) * axisDirection) * voxelSize;
        autoSections{f}.baseCm = bCm;
        autoSections{f}.layoutBase = apex + (bCm / voxelSize) * axisDirection;
        autoSections{f}.baseAreaSquareCm = pi * d1 * d2 / 4;
    end

    function regenerateOutline()
        if isBusy, return; end
        setFaded(true);
        cleanupFade = onCleanup(@() setFaded(false));
        f = currentFrame;
        manualRadii(f, :, :) = nan;
        invalidateFrames(f, false);
        renderFrame(true);
    end

    function resetTarget(scope)
        if isBusy, return; end
        if strcmp(scope, 'plane')
            manualRadii(currentFrame, selectedPlane, :) = nan;
            currentRadii(currentFrame, selectedPlane, :) = autoRadii(currentFrame, selectedPlane, :);
        else
            manualRadii(currentFrame, :, :) = nan;
            currentRadii(currentFrame, :, :) = autoRadii(currentFrame, :, :);
        end
        renderFrame(false);
    end

    function saveAndExport()
        if isBusy, return; end
        userName = questdlg('Save edited results under:', 'Save & Export', 'grace', 'aurea', 'cancel', lastSaveUser);
        if isempty(userName) || strcmpi(userName, 'cancel'), return; end
        lastSaveUser = userName;
        set(saveButton, 'String', 'Saving...', 'Enable', 'off');
        setFaded(true);
        cleanupSave = onCleanup(@() restoreSaveButton());

        for f = 1:numberOfFrames
            ensureFrameReady(f, false);
            syncHingeBase(f);
        end
        if ~isfile(baseFile)
            baseToSave = struct('centerPoint', results.centerPoint, 'apex', apex, 'axisDirection', axisDirection, 'hingePoints', results.hingePoints, 'volumeMilliliters', autoVolumes, 'volumesPerSecond', ws.volumesPerSecond);
            saveBaseline(baseFile, baseToSave);
            baseResults = baseToSave;
        end

        results.apex = apex; results.axisDirection = axisDirection;
        results.volumesPerSecond = ws.volumesPerSecond;
        results.manualPlaneRadii = manualRadii;

        saveLeftVentricleResults(fullfile(ws.patientFolder, userName), ws.patientFolder, datasetName, userName, dataset.data, voxelSize, ws.volumesPerSecond, sectionThicknessCm, ws.overlayFramesPerSecond, results, autoSections, currentRadii);

        [sourceOptions, sourceTags] = buildSourceMenu();
        selIdx = find(strcmp(sourceTags, userName), 1);
        if isempty(selIdx), selIdx = 1; end
        set(sourcePopup, 'String', sourceOptions, 'Value', selIdx);
        fprintf('Saved\n');
        if isgraphics(mainFig), figure(mainFig); renderFrame(false); end
    end

    function restoreSaveButton()
        isBusy = false;
        for h = [viewImgObj, planeImgObj, zoomImgObj]
            if isgraphics(h), set(h, 'AlphaData', 1.0); end
        end
        if isgraphics(saveButton), set(saveButton, 'String', 'Save & Export', 'Enable', 'on'); end
    end
end

function saveBaseline(baseFile, results)
save(baseFile, 'results');
end

function ws = loadWorkspaceConfig(datasetName)
setupWorkspace
if isempty(volumesPerSecond), ws = []; return; end
ws = struct('datasetFile', datasetFile, 'resultsFile', resultsFile, 'patientFolder', patientFolder, 'volumesToUse', volumesToUse, 'volumesPerSecond', volumesPerSecond, 'numberOfSections', numberOfSections, 'sectionThicknessCm', sectionThicknessCm, 'overlayFramesPerSecond', overlayFramesPerSecond);
end
