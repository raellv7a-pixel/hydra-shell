import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "Chords.js" as Chords
import qs.Commons
import qs.Services.UI
import qs.Widgets

ColumnLayout {
  id: root

  property string label: ""
  property string description: ""
  property string value: ""
  property string emptyText: ""
  property bool allowClear: true
  property bool recording: false
  property string forming: ""

  signal captured(string chord)
  signal cleared

  Layout.fillWidth: true
  spacing: Style.marginS

  readonly property string displayValue: root.value !== "" ? root.value : (root.emptyText !== "" ? root.emptyText : I18n.tr("studioAccess.common-not-assigned"))

  function startRecording() {
    if (!root.enabled || root.recording)
      return;
    root.recording = true;
    root.forming = I18n.tr("studioAccess.chord-waiting");
    PanelService.isKeybindRecording = true;
    popup.open();
    captureTimer.restart();
  }

  function stopRecording() {
    captureTimer.stop();
    root.recording = false;
    root.forming = "";
    PanelService.isKeybindRecording = false;
    if (popup.opened)
      popup.close();
  }

  function cancelRecording() {
    root.stopRecording();
  }

  function commitRecording(chord) {
    root.stopRecording();
    root.captured(chord);
  }

  Component.onDestruction: {
    captureTimer.stop();
    if (root.recording)
      PanelService.isKeybindRecording = false;
  }

  Timer {
    id: captureTimer
    interval: 20000
    onTriggered: root.cancelRecording()
  }

  NText {
    Layout.fillWidth: true
    visible: root.label !== ""
    text: root.label
    color: HydraColor.mOnSurface
    pointSize: Style.fontSizeM
    font.weight: Style.fontWeightMedium
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    Layout.fillWidth: true
    visible: root.description !== ""
    text: root.description
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.marginS

    Rectangle {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      implicitHeight: Math.round(Style.baseWidgetSize * 1.1 * Style.uiScaleRatio)
      radius: Style.iRadiusS
      color: HydraColor.mSurfaceContainerHigh
      border.color: root.recording ? HydraColor.mPrimary : "transparent"
      border.width: root.recording ? Style.borderM : 0

      RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Style.marginM
        anchors.rightMargin: Style.marginM
        spacing: Style.marginS

        NIcon {
          icon: root.value !== "" ? "keyboard" : "keyboard-off"
          color: root.value !== "" ? HydraColor.mOnSurface : HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeM
        }

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: root.displayValue
          color: root.value !== "" ? HydraColor.mOnSurface : HydraColor.mOnSurfaceVariant
          family: root.value !== "" ? Settings.data.ui.fontFixed : Settings.data.ui.fontDefault
          pointSize: Style.fontSizeM
          font.weight: root.value !== "" ? Style.fontWeightSemiBold : Style.fontWeightRegular
          wrapMode: Text.Wrap
          elide: Text.ElideNone
          Accessible.role: Accessible.StaticText
          Accessible.name: (root.label !== "" ? root.label + ": " : "") + root.displayValue
        }
      }
    }

    NButton {
      text: root.recording ? I18n.tr("studioAccess.common-cancel") : I18n.tr("studioAccess.chord-record")
      icon: root.recording ? "x" : "keyboard"
      outlined: true
      backgroundColor: HydraColor.mPrimary
      enabled: root.enabled && !root.recording
      activeFocusOnTab: true
      onClicked: root.startRecording()
      tooltipText: I18n.tr("studioAccess.chord-record-tooltip", {
                             "label": root.label || root.displayValue
                           })
    }

    NButton {
      visible: root.allowClear && root.value !== "" && !root.recording
      text: I18n.tr("studioAccess.common-clear")
      outlined: true
      backgroundColor: HydraColor.mOnSurfaceVariant
      activeFocusOnTab: true
      enabled: root.enabled
      onClicked: root.cleared()
    }
  }

  Popup {
    id: popup

    modal: true
    focus: true
    dim: true
    closePolicy: Popup.NoAutoClose
    anchors.centerIn: Overlay.overlay
    width: Overlay.overlay ? Math.min(460 * Style.uiScaleRatio, Overlay.overlay.width - Style.marginXL * 2) : 420
    height: Math.min(Overlay.overlay ? Overlay.overlay.height - Style.marginXL * 2 : 600, captureLayout.implicitHeight + padding * 2)
    padding: Style.marginL

    onClosed: {
      if (root.recording)
        root.cancelRecording();
    }

    background: NMaterialSurface {
      color: HydraColor.mSurface
      radius: Style.radiusL
      border.color: HydraColor.mPrimary
      border.width: Style.borderS
    }

    contentItem: FocusScope {
      id: capture
      focus: true

      Keys.onPressed: event => {
        event.accepted = true;
        if (!root.recording || event.isAutoRepeat)
          return;
        if (event.key === Qt.Key_Escape) {
          root.cancelRecording();
          return;
        }
        if (!inhibitor.active)
          return;
        if (event.key === Qt.Key_Control || event.key === Qt.Key_Shift || event.key === Qt.Key_Alt || event.key === Qt.Key_Meta) {
          root.forming = I18n.tr("studioAccess.chord-hold-modifier");
          return;
        }
        const chord = Chords.normalize(Chords.fromEvent(event));
        if (chord)
          root.commitRecording(chord);
        else
          root.forming = I18n.tr("studioAccess.chord-invalid");
      }

      ShortcutInhibitor {
        id: inhibitor
        window: root.QsWindow ? root.QsWindow.window : null
        enabled: root.recording
        onActiveChanged: {
          if (active && root.recording)
            capture.forceActiveFocus();
        }
        onCancelled: root.cancelRecording()
      }

      ColumnLayout {
        id: captureLayout
        anchors.fill: parent
        spacing: Style.marginL

        NText {
          Layout.fillWidth: true
          text: I18n.tr("studioAccess.chord-record-title", {
                          "label": root.label || root.displayValue
                        })
          color: HydraColor.mOnSurface
          pointSize: Style.fontSizeL
          font.weight: Style.fontWeightSemiBold
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
          horizontalAlignment: Text.AlignHCenter
        }

        NText {
          Layout.fillWidth: true
          text: inhibitor.active || !root.recording ? root.forming : I18n.tr("studioAccess.chord-waiting")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeM
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
          horizontalAlignment: Text.AlignHCenter
        }

        NText {
          Layout.fillWidth: true
          text: I18n.tr("studioConsent.chord-note")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
          horizontalAlignment: Text.AlignHCenter
        }

        NButton {
          Layout.alignment: Qt.AlignHCenter
          text: I18n.tr("studioAccess.common-cancel")
          outlined: true
          backgroundColor: HydraColor.mOnSurfaceVariant
          activeFocusOnTab: true
          onClicked: root.cancelRecording()
        }
      }
    }

    onOpened: capture.forceActiveFocus()
  }
}
