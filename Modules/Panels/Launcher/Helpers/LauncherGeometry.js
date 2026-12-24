.pragma library

// Responsive launcher dimensions. Home and the app catalog stay bounded well
// inside the frame, while content-driven heights grow with the number of rows
// until the screen/density cap takes over (the owning view then scrolls once).
function panelWidth(screenWidth, scale, inset, density, catalog) {
  const available = Math.max(1, screenWidth - inset * 2);
  const ratio = density === "compact" ? 0.88 : (density === "comfortable" ? 1.08 : 1);
  const target = catalog
    ? Math.min(1320 * scale, Math.max(720 * scale, screenWidth * 0.70))
    : Math.min(1040 * scale, Math.max(600 * scale, screenWidth * 0.54));
  return Math.round(Math.min(available, target * ratio));
}

function panelHeight(screenHeight, scale, inset, contentHeight, density, mode) {
  const available = Math.max(1, screenHeight - inset * 2);
  const ratio = density === "compact" ? 0.90 : (density === "comfortable" ? 1.06 : 1);
  const capFraction = mode === "catalog" ? 0.80 : (mode === "search" ? 0.76 : 0.78);
  const cap = Math.min(available, 880 * scale * ratio, screenHeight * capFraction);
  if (contentHeight > 0)
    return Math.round(Math.min(Math.max(contentHeight, Math.min(160 * scale, cap)), cap));
  return Math.round(cap);
}

function expandedRows(count, columns) {
  return Math.max(1, Math.ceil(Math.max(0, count) / Math.max(1, columns)));
}

function folderExpansionHeight(count, columns, rowHeight, headerHeight, emptyHeight, gap) {
  const rows = expandedRows(count, columns);
  return headerHeight + (count > 0 ? rows * rowHeight : emptyHeight) + (gap || 0);
}
