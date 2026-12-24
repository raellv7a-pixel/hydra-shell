import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

NButton {
  id: screenUsageRangeButton

  required property var panelRoot
  property string labelText: ""
  property int days: 1
  readonly property bool selected: panelRoot.screenUsageRangeDays === days

  text: labelText
  fontSize: Style.fontSizeXS
  fontWeight: selected ? Style.fontWeightBold : Style.fontWeightMedium
  buttonRadius: Style.radiusS
  backgroundColor: selected ? HydraColor.mPrimary : Luminous.surface
  textColor: selected ? HydraColor.mOnPrimary : HydraColor.mOnSurfaceVariant
  hoverColor: selected ? HydraColor.mPrimary : Luminous.hover
  textHoverColor: textColor
  activeFocusOnTab: true
  implicitHeight: Math.max(Math.round(32 * panelRoot.panelUnit), fontSize * 2 + Style.marginS)
  Accessible.role: Accessible.RadioButton
  Accessible.name: labelText
  Accessible.checked: selected
  Accessible.onPressAction: panelRoot.screenUsageRangeDays = days
  onClicked: panelRoot.screenUsageRangeDays = days
}
