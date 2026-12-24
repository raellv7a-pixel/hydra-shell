pragma Singleton

import QtQuick
import qs.Commons

QtObject {
  readonly property int radius: Math.round(10 * Style.uiScaleRatio)
  readonly property int height: Math.round(38 * Style.uiScaleRatio)

  readonly property color surface: {
    const base = HydraColor.blend(HydraColor.mSurfaceContainerHigh, HydraColor.mPrimary, 0.045);
    return Qt.rgba(base.r, base.g, base.b, 1);
  }
  readonly property color outline: HydraColor.blend(surface, HydraColor.mOnSurfaceVariant, 0.45)
  readonly property color hover: HydraColor.blend(surface, HydraColor.mPrimary, 0.115)
  readonly property color accent: HydraColor.mPrimary
  readonly property color echo: HydraColor.mTertiary
  readonly property bool motion: Style.motionEnabled && !Style.minimalMotion && !HydraColor.isTransitioning
  readonly property int fast: Math.round(150 * Style.motionTimeScale)
  readonly property int travel: Math.round(240 * Style.motionTimeScale)

  function inSettings(item: Item): bool {
    let node = item;
    while (node) {
      if (node.hydraSettingsSurface === true)
        return true;
      node = node.parent ?? null;
    }
    return false;
  }
}
