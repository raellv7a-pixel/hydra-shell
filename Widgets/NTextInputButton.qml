import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root
  Layout.fillWidth: true

  property alias text: input.text
  property alias placeholderText: input.placeholderText
  property string label: ""
  property string description: ""
  property string inputIconName: ""
  property alias buttonIcon: button.icon
  property alias buttonTooltip: button.tooltipText
  property alias buttonEnabled: button.enabled
  property real maximumWidth: 0
  property alias luminous: input.luminous

  signal buttonClicked
  signal inputTextChanged(string text)
  signal inputEditingFinished

  spacing: Style.marginS

  // Label and description
  NLabel {
    label: root.label
    description: root.description
    visible: root.label !== "" || root.description !== ""
    Layout.fillWidth: true
  }

  // Input field with button
  RowLayout {
    Layout.fillWidth: true
    spacing: root.luminous ? Style.marginS : Style.marginM

    NTextInput {
      id: input
      inputIconName: root.inputIconName
      Layout.fillWidth: true
      Layout.alignment: Qt.AlignVCenter
      enabled: root.enabled
      onTextChanged: root.inputTextChanged(text)
      onEditingFinished: root.inputEditingFinished()
    }

    // Button
    NIconButton {
      id: button
      baseSize: root.luminous ? Math.round(Luminous.height / Style.uiScaleRatio) : Style.baseWidgetSize
      Layout.alignment: root.luminous ? Qt.AlignVCenter : 0
      Layout.preferredWidth: root.luminous ? Luminous.height : -1
      Layout.preferredHeight: root.luminous ? Luminous.height : -1
      customRadius: root.luminous ? Luminous.radius : -1
      colorBg: root.luminous ? Luminous.surface : HydraColor.smartAlpha(HydraColor.mSurfaceContainerHigh)
      colorBgHover: root.luminous ? Luminous.hover : button.colorBg
      colorFg: root.luminous ? HydraColor.mOnSurface : HydraColor.mPrimary
      colorFgHover: root.luminous ? HydraColor.mOnSurface : button.colorFg
      colorBorder: root.luminous ? Luminous.outline : "transparent"
      colorBorderHover: root.luminous ? Luminous.outline : button.colorBorder
      onClicked: root.buttonClicked()
    }
  }
}
