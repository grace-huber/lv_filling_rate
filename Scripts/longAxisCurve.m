function [outlineX, outlineY, leftEdges, rightEdges, hingeCols, hingeRows] = longAxisCurve(geometry, planeRadii, cardinalIdx, viewHinges, viewDirection)

cp = geometry.centerPixel;
planeRows = geometry.planeRows(2:size(planeRadii, 1) + 1);
leftEdges = cp - planeRadii(:, cardinalIdx(1))';
rightEdges = cp + planeRadii(:, cardinalIdx(2))';

hingeRows = cp + (viewHinges - geometry.axisCenter) * geometry.longAxisDirection';
hingeCols = cp + (viewHinges - geometry.axisCenter) * viewDirection';
[hingeCols, order] = sort(hingeCols);
hingeRows = hingeRows(order);

capFrac = [0.05 0.15 0.3 0.5 0.75];
capRows = geometry.planeRows(1) + capFrac * (planeRows(1) - geometry.planeRows(1));
capLeft = cp - (cp - leftEdges(1)) * sqrt(capFrac);
capRight = cp + (rightEdges(1) - cp) * sqrt(capFrac);

cCols = [hingeCols(1), fliplr(leftEdges), fliplr(capLeft), cp, capRight, rightEdges, hingeCols(2)];
cRows = [hingeRows(1), fliplr(planeRows), fliplr(capRows), geometry.planeRows(1), capRows, planeRows, hingeRows(2)];
arcLen = [0, cumsum(hypot(diff(cCols), diff(cRows)))];
[arcLen, uniq] = unique(arcLen);
fineArc = linspace(0, arcLen(end), 300);
outlineX = interp1(arcLen, cCols(uniq), fineArc, 'makima');
outlineY = interp1(arcLen, cRows(uniq), fineArc, 'makima');
end
