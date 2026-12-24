import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import qs.Services.System
DashboardCard {
  id: recordingCard

  styleKey: "recording"
  styleRoot: true
  clip: true
  readonly property string recordState: ScreenToolkitService.recordState
  readonly property bool recordBusy: recordState === "selecting" || recordState === "recording" || recordState === "converting"
  readonly property bool stateError: recordState === "error"
  readonly property bool stateDone: recordState === "done"
  readonly property string recordTime: {
    const seconds = Math.max(0, Math.floor(ScreenToolkitService.recordElapsedSeconds));
    return String(Math.floor(seconds / 60)).padStart(2, "0") + ":" + String(seconds % 60).padStart(2, "0");
  }

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: Style.marginM
    spacing: Style.marginXS

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      NIcon {
        Layout.alignment: Qt.AlignTop
        icon: recordingCard.stateError ? "alert-triangle" : "crosshair"
        pointSize: Style.fontSizeXL
        color: recordingCard.stateError || recordingCard.recordState === "recording" ? HydraColor.mError : panelRoot.componentAccent("recording")
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXXS

        NText {
          Layout.fillWidth: true
          text: panelRoot.tr("screenTools")
          font.weight: Style.fontWeightSemiBold
          color: panelRoot.componentText("recording", true)
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: {
            let label = panelRoot.tr("screenToolsSubtitle");
            if (recordingCard.recordState === "selecting")
              label = I18n.tr("portal.region-select");
            else if (recordingCard.recordState === "recording")
              label = panelRoot.tr("recordingNow");
            else if (recordingCard.recordState === "converting")
              label = panelRoot.tr("recordingConverting");
            else if (recordingCard.recordState === "done")
              label = ScreenToolkitService.recordSaved ? panelRoot.tr("captureSaved") : ScreenToolkitService.tr(ScreenToolkitService.recordFormat === "mp4" ? "record.mp4Ready" : "record.gifReady");
            else if (recordingCard.recordState === "error")
              label = panelRoot.tr("captureFailed");
            if (recordingCard.recordState === "recording")
              return label + " · " + ScreenToolkitService.recordFormat.toUpperCase() + " · " + recordingCard.recordTime;
            if (recordingCard.recordState === "converting")
              return label + " · " + ScreenToolkitService.recordFormat.toUpperCase();
            return label;
          }
          pointSize: Style.fontSizeS
          color: recordingCard.stateError || recordingCard.recordState === "recording" ? HydraColor.mError : (recordingCard.stateDone ? panelRoot.componentAccent("recording") : panelRoot.componentText("recording", false))
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: recordingCard.recordState === "error" || (recordingCard.recordState === "done" && ScreenToolkitService.recordSaved)
          text: recordingCard.recordState === "error" ? ScreenToolkitService.recordError : ScreenToolkitService.recordPath
          pointSize: Style.fontSizeS
          color: recordingCard.recordState === "error" ? HydraColor.mError : panelRoot.componentText("recording", false)
          elide: Text.ElideMiddle
        }
      }
    }

    GridLayout {
      Layout.fillWidth: true
      columns: 2
      columnSpacing: Style.marginS
      rowSpacing: Style.marginXS

      ToolkitButton {
        panelRoot: recordingCard.panelRoot
        labelText: panelRoot.tr("recordGif")
        iconName: "movie"
        active: recordingCard.recordState === "recording" && ScreenToolkitService.recordFormat === "gif"
        enabled: !recordingCard.recordBusy
        onTriggered: ScreenToolkitService.launchFromDashboard("record", "gif")
      }

      ToolkitButton {
        panelRoot: recordingCard.panelRoot
        labelText: panelRoot.tr("recordMp4")
        iconName: "video"
        active: recordingCard.recordState === "recording" && ScreenToolkitService.recordFormat === "mp4"
        enabled: !recordingCard.recordBusy
        onTriggered: ScreenToolkitService.launchFromDashboard("record", "mp4")
      }

      ToolkitButton {
        panelRoot: recordingCard.panelRoot
        labelText: panelRoot.tr("screenshotArea")
        iconName: "crop"
        onTriggered: ScreenToolkitService.launchFromDashboard("screenshot", "region")
      }

      ToolkitButton {
        panelRoot: recordingCard.panelRoot
        labelText: panelRoot.tr("screenshotScreen")
        iconName: "camera"
        onTriggered: ScreenToolkitService.launchFromDashboard("screenshot", "active-screen")
      }

      ToolkitButton {
        panelRoot: recordingCard.panelRoot
        Layout.columnSpan: 2
        labelText: panelRoot.tr("stopRecording")
        iconName: "square"
        visible: recordingCard.recordState === "recording"
        destructive: true
        onTriggered: ScreenToolkitService.stopRecording()
      }

      ToolkitButton {
        panelRoot: recordingCard.panelRoot
        labelText: ScreenToolkitService.tr(ScreenToolkitService.recordFormat === "mp4" ? "record.saveMp4" : "record.saveGif")
        iconName: "device-floppy"
        visible: recordingCard.recordState === "done" && !ScreenToolkitService.recordSaved
        emphasized: true
        onTriggered: ScreenToolkitService.saveRecording()
      }

      ToolkitButton {
        panelRoot: recordingCard.panelRoot
        labelText: ScreenToolkitService.tr("record.discard")
        iconName: "trash"
        visible: recordingCard.recordState === "done" && !ScreenToolkitService.recordSaved
        destructive: true
        onTriggered: ScreenToolkitService.discardRecording()
      }
    }
  }
}
