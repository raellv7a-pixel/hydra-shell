import QtQuick
import qs.Commons
import "../../../Helpers/PanelUnion.js" as PanelUnion

// Slots are already filtered by screen. Read the live geometry, never the
// destination size: reversing or replacing a panel needs no second timeline.
QtObject {
  id: root

  required property var frame
  required property var opening
  required property var closing
  readonly property bool withFrame: !Settings.data.bar.useSeparateOpacity && frame.isFramed && frame.isRenderable && frame.opacityFactor === 1
  readonly property bool joined: path.length > 0
  readonly property string outer: "M0 0H" + frame.screenWidth + "V" + frame.screenHeight + "H0Z"
  readonly property rect hole: Qt.rect(frame.holeX, frame.holeY, frame.holeWidth, frame.holeHeight)
  readonly property var shelf: frame.bulgeDepth > 0 ? {
    top: frame.bulgeTop, bottom: frame.bulgeBottom, depth: frame.bulgeDepth, shoulder: frame.bulgeShoulder
  } : null

  function region(panel) {
    const item = panel?.panelRegion;
    return item?.visible && item.width > 0 && item.height > 0 ? item : null;
  }

  function compatible(panel) {
    // Don't absorb floating dialogs, translucent docks or custom plugin colors.
    const color = panel.panelBackgroundColor;
    return !panel.modalOverlay && (panel.effectivePanelAnchorTop || panel.effectivePanelAnchorBottom || panel.effectivePanelAnchorLeft || panel.effectivePanelAnchorRight)
        && (Qt.colorEqual(color, HydraColor.mSurface) || Qt.colorEqual(color, HydraColor.mSurfaceContainer));
  }

  function clipped(item) {
    // SmartPanel extends 1 px under the frame for conventional antialiasing.
    const x = Math.max(hole.x, item.x);
    const y = Math.max(hole.y, item.y);
    const right = Math.min(hole.x + hole.width, item.x + item.width);
    const bottom = Math.min(hole.y + hole.height, item.y + item.height);
    return right > x && bottom > y ? Qt.rect(x, y, right - x, bottom - y) : null;
  }

  readonly property string path: {
    if (!Style.motionEnabled || Style.motionProfile !== "liquid")
      return "";
    const a = region(opening);
    const b = region(closing);
    if ((!a && !b) || (a && !compatible(opening)) || (b && !compatible(closing)))
      return "";
    const radius = Style.radiusL * (1 + 0.5 * Style.motionAmount);
    if (!withFrame) {
      if (!a || !b || !Qt.colorEqual(opening.panelBackgroundColor, closing.panelBackgroundColor))
        return "";
      return PanelUnion.contour(null, a, b, radius, 0, null);
    }
    const first = a ? clipped(a) : null;
    const second = b ? clipped(b) : null;
    if (!first && !second)
      return "";
    const inner = PanelUnion.contour(hole, first || second, first ? second : null, radius, frame.frameRadius, shelf);
    return inner ? outer + inner : "";
  }
}
