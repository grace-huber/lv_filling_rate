function plotLeftVentricleVolume(datasetName, frameNumbers, timeSeconds, volumesMilliliters, curveNames, ejectionFractions, fillingRates, outputFile)

numberOfFrames = numel(frameNumbers);
numberOfCurves = numel(curveNames);
rateFrames = frameNumbers(1:end - 1) + 0.5;

% 3-point central-difference dV/dt
methodVolumes = volumesMilliliters(:, end);
threePointFrames = frameNumbers(2:end - 1);
threePointRates = (methodVolumes(3:end) - methodVolumes(1:end - 2)) ./ (timeSeconds(3:end) - timeSeconds(1:end - 2));

curveColors = [0.25 0.25 0.25; hex2rgb("#1c5cab")];
curveColors = curveColors(end - numberOfCurves + 1:end, :);
threePointColor = hex2rgb("#d95f02");

volumeFigure = figure('Visible', 'off', 'Position', [100 100 900 780], 'Color', 'w');
theme(volumeFigure, 'light');
layout = tiledlayout(2, 1, 'TileSpacing', 'compact', 'Padding', 'compact');

% Panel 1 (LV volume (mL))
volumeAxes = nexttile(layout);
hold(volumeAxes, 'on');
for curveIndex = 1:numberOfCurves
    if curveNames(curveIndex) == "Reference"
        lineStyle = {'LineWidth', 3, 'Marker', 'none'};
    else
        lineStyle = {'LineWidth', 2, 'Marker', 'o', 'MarkerSize', 6, 'MarkerFaceColor', curveColors(curveIndex, :), 'MarkerEdgeColor', 'w'};
    end
    plot(volumeAxes, frameNumbers, volumesMilliliters(:, curveIndex), '-', 'Color', curveColors(curveIndex, :), lineStyle{:}, 'DisplayName', sprintf('%s: EF %.0f%%', curveNames(curveIndex), ejectionFractions(curveIndex)));
end
grid(volumeAxes, 'on');
set(volumeAxes, 'Box', 'off', 'GridColor', [0.85 0.85 0.85], 'GridAlpha', 1, 'FontSize', 12);
xlim(volumeAxes, [1 numberOfFrames]);
ylabel(volumeAxes, 'LV volume (mL)');
volumeLegend = legend(volumeAxes, 'Orientation', 'horizontal', 'Box', 'off');
volumeLegend.Layout.Tile = 'north';

% Panel 2 (dV/dt (mL/s))
rateAxes = nexttile(layout);
hold(rateAxes, 'on');
yline(rateAxes, 0, '-', 'Color', [0.6 0.6 0.6], 'HandleVisibility', 'off');
for curveIndex = 1:numberOfCurves
    if curveNames(curveIndex) == "Reference"
        lineStyle = {'LineWidth', 3, 'Marker', 'none'};
        rateLabel = 'Reference (2-pt)';
    else
        lineStyle = {'LineWidth', 1.75, 'Marker', 'o', 'MarkerSize', 5.5, 'MarkerFaceColor', curveColors(curveIndex, :), 'MarkerEdgeColor', 'w'};
        rateLabel = 'Calculated Volume (2-pt)';
    end
    plot(rateAxes, rateFrames, fillingRates(:, curveIndex), '-', 'Color', curveColors(curveIndex, :), lineStyle{:}, 'DisplayName', rateLabel);
end

plot(rateAxes, threePointFrames, threePointRates, '-', 'Color', threePointColor, 'LineWidth', 2.25, 'Marker', 'o', 'MarkerSize', 5, 'MarkerFaceColor', threePointColor, 'MarkerEdgeColor', 'w', 'DisplayName', 'Calculated Volume (3-pt)');
grid(rateAxes, 'on');
set(rateAxes, 'Box', 'off', 'GridColor', [0.85 0.85 0.85], 'GridAlpha', 1, 'FontSize', 12);
xlim(rateAxes, [1 numberOfFrames]);
ylabel(rateAxes, 'dV/dt (mL/s)');
xlabel(rateAxes, 'Frame number');
legend(rateAxes, 'Orientation', 'horizontal', 'Location', 'northoutside', 'Box', 'off');

title(layout, sprintf('%s: LV volume', datasetName), 'Interpreter', 'none', 'FontSize', 14);
exportgraphics(volumeFigure, outputFile);
close(volumeFigure);
end
