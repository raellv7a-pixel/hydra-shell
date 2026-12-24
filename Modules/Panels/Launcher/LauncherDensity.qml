import QtQuick
import qs.Commons

QtObject {
  readonly property string mode: Settings.data.appLauncher.density
  readonly property bool compact: mode === "compact"
  readonly property bool comfortable: mode === "comfortable"
  readonly property real spacingRatio: compact ? 0.75 : (comfortable ? 1.25 : 1)
  readonly property real gapXS: Math.round(Style.marginXS * spacingRatio)
  readonly property real gapS: Math.round(Style.marginS * spacingRatio)
  readonly property real gapM: Math.round(Style.marginM * spacingRatio)
  readonly property real gapL: Math.round(Style.marginL * spacingRatio)
  readonly property real padding: gapL
  readonly property real outerPadding: gapM
  readonly property real searchHeight: Luminous.height
  readonly property real pillHeight: Math.round((compact ? 28 : (comfortable ? 36 : 32)) * Style.uiScaleRatio)
  readonly property real allAppsHeight: Math.round((compact ? 48 : (comfortable ? 62 : 56)) * Style.uiScaleRatio)
  readonly property real pinnedHeight: Math.round((compact ? 60 : (comfortable ? 76 : 68)) * Style.uiScaleRatio)
  readonly property real recentHeight: Math.round((compact ? 28 : (comfortable ? 36 : 32)) * Style.uiScaleRatio)
  readonly property real folderGap: gapM
  readonly property real folderPreviewSize: Math.round((compact ? 24 : (comfortable ? 32 : 28)) * Style.uiScaleRatio)
  readonly property real folderHeight: padding * 2 + Math.round(Math.max(36, Math.max(20, Math.min(44, Settings.data.appLauncher.folderIconSize || 32))) * Style.uiScaleRatio) + folderPreviewSize + folderGap
  readonly property real pinnedIconSize: Math.round((compact ? 36 : (comfortable ? 42 : 38)) * Style.uiScaleRatio)
  readonly property real gridCell: Math.round((compact ? 60 : (comfortable ? 72 : 66)) * Style.uiScaleRatio)
  readonly property real folderAppHeight: Math.round((compact ? 60 : (comfortable ? 78 : 70)) * Style.uiScaleRatio)
  readonly property real sectionHeaderHeight: Math.round((compact ? 28 : (comfortable ? 36 : 32)) * Style.uiScaleRatio)
  readonly property real emptyStateHeight: Math.round((compact ? 42 : (comfortable ? 64 : 54)) * Style.uiScaleRatio)
}
