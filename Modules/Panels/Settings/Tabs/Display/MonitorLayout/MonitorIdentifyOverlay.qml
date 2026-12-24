pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Widgets

// Temporary, click-through identification labels shown on the real outputs.
// Windows only exist while `active` is true, so the overlay costs nothing at
// rest and never grabs keyboard focus or pointer input.
Item {
  id: root

  property var outputs: []
  property string selectedOutputId: ""
  property bool active: false

  function outputForScreen(screen) {
    if (!screen || !root.outputs)
      return null;
    for (let i = 0; i < root.outputs.length; i++) {
      const output = root.outputs[i];
      if (!output)
        continue;
      if (String(output.name || "") === String(screen.name || "") || String(output.outputId || "") === String(screen.name || ""))
        return output;
    }
    return null;
  }

  function numberForOutput(output) {
    if (!output || !root.outputs)
      return 0;
    for (let i = 0; i < root.outputs.length; i++) {
      const candidate = root.outputs[i];
      if (!candidate)
        continue;
      if (candidate === output || (String(candidate.outputId || "") === String(output.outputId || "") && String(candidate.outputId || "") !== ""))
        return i + 1;
    }
    return 0;
  }

  function isOutputActive(output) {
    return !output || (output.active !== false && !output.disabled);
  }

  function modeLabel(output) {
    if (!output)
      return "";
    var parts = [];
    var width = Number(output.width);
    var height = Number(output.height);
    var refresh = Number(output.refresh);
    var scale = Number(output.scale);
    if (isFinite(width) && isFinite(height) && width > 0 && height > 0)
      parts.push(Math.round(width) + "×" + Math.round(height));
    if (isFinite(refresh) && refresh > 0)
      parts.push(Math.round(refresh) + " Hz");
    if (isFinite(scale) && scale > 0)
      parts.push(Math.round(scale * 100) + "%");
    return parts.join(" · ");
  }

  Loader {
    active: root.active
    asynchronous: false

    sourceComponent: Variants {
      model: Quickshell.screens

      delegate: PanelWindow {
        id: identifyWindow
        required property ShellScreen modelData
        screen: modelData
        color: "transparent"

        anchors {
          top: true
          bottom: true
          left: true
          right: true
        }

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "hydra-monitor-identify"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        mask: Region {}

        readonly property var matchedOutput: root.outputForScreen(modelData)
        readonly property int number: root.numberForOutput(matchedOutput)
        readonly property bool isSelected: !!matchedOutput && String(matchedOutput.outputId || "") === String(root.selectedOutputId || "")
        readonly property bool isActiveOutput: root.isOutputActive(matchedOutput)

        Rectangle {
          anchors.fill: parent
          color: Qt.alpha(HydraColor.mSurface, 0.88)
          border.width: identifyWindow.isSelected ? Math.round(6 * Style.uiScaleRatio) : 0
          border.color: HydraColor.mPrimary

          ColumnLayout {
            anchors.centerIn: parent
            width: Math.min(parent.width - Math.round(96 * Style.uiScaleRatio), Math.round(1100 * Style.uiScaleRatio))
            spacing: Style.marginXL

            Rectangle {
              Layout.alignment: Qt.AlignHCenter
              visible: identifyWindow.number > 0
              Layout.preferredWidth: Math.round(136 * Style.uiScaleRatio)
              Layout.preferredHeight: Layout.preferredWidth
              radius: Layout.preferredWidth / 2
              color: identifyWindow.isSelected ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHigh
              border.width: Math.round(3 * Style.uiScaleRatio)
              border.color: HydraColor.mPrimary

              NText {
                anchors.centerIn: parent
                text: String(identifyWindow.number)
                pointSize: Style.fontSizeXXXL * 2.5
                font.weight: Style.fontWeightBold
                color: identifyWindow.isSelected ? HydraColor.mOnPrimary : HydraColor.mOnSurface
              }
            }

            NText {
              Layout.fillWidth: true
              horizontalAlignment: Text.AlignHCenter
              text: identifyWindow.matchedOutput ? String(identifyWindow.matchedOutput.name || identifyWindow.matchedOutput.outputId || "") : String(identifyWindow.modelData.name || "")
              pointSize: Style.fontSizeXXXL * 1.5
              font.weight: Style.fontWeightSemiBold
              color: HydraColor.mOnSurface
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            NText {
              Layout.fillWidth: true
              horizontalAlignment: Text.AlignHCenter
              visible: text !== ""
              text: root.modeLabel(identifyWindow.matchedOutput)
              pointSize: Style.fontSizeXL
              color: HydraColor.mOnSurfaceVariant
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            Rectangle {
              Layout.alignment: Qt.AlignHCenter
              visible: identifyWindow.isSelected
              implicitWidth: selectedTag.implicitWidth + Style.marginM * 2
              implicitHeight: selectedTag.implicitHeight + Style.marginXS * 2
              radius: height / 2
              color: HydraColor.mPrimary

              NText {
                id: selectedTag
                anchors.centerIn: parent
                text: I18n.tr("panels.display.monitor-layout-identify-selected")
                pointSize: Style.fontSizeS
                font.weight: Style.fontWeightBold
                color: HydraColor.mOnPrimary
              }
            }

            Rectangle {
              Layout.alignment: Qt.AlignHCenter
              visible: !!identifyWindow.matchedOutput && !identifyWindow.isActiveOutput
              implicitWidth: disabledTag.implicitWidth + Style.marginM * 2
              implicitHeight: disabledTag.implicitHeight + Style.marginXS * 2
              radius: height / 2
              color: HydraColor.mSurfaceContainerHighest
              border.width: Style.borderS
              border.color: HydraColor.mOutline

              NText {
                id: disabledTag
                anchors.centerIn: parent
                text: I18n.tr("panels.display.monitor-layout-identify-disabled")
                pointSize: Style.fontSizeS
                font.weight: Style.fontWeightSemiBold
                color: HydraColor.mOnSurfaceVariant
              }
            }
          }
        }
      }
    }
  }
}
