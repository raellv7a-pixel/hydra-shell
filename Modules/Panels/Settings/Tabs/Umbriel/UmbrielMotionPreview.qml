pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Power
import qs.Widgets
import "UmbrielMotion.js" as Motion

ColumnLayout {
  id: root

  property var draft: ({})

  readonly property var global: Motion.globalSettings(root.draft)
  readonly property string curveText: root.global.curve
  readonly property int draftDuration: root.global.duration
  readonly property bool draftEnabled: root.global.enabled
  readonly property bool systemReduced: Settings.data.general.animationDisabled || PowerProfileService.hydraPerformanceMode
  readonly property bool canAnimate: root.draftEnabled && !root.systemReduced
  readonly property var sampler: Motion.sampler(root.curveText, root.draft)
  readonly property int previewDuration: root.sampler.isSpring ? root.sampler.naturalDuration : root.draftDuration
  readonly property real eased: Motion.evaluate(root.sampler, root.clock)

  property real clock: 1

  Layout.fillWidth: true
  spacing: Style.marginS
  Accessible.role: Accessible.Grouping
  Accessible.name: I18n.tr("studioMotion.preview.title")

  function reset() {
    run.stop();
    root.clock = 1;
  }

  function replay() {
    if (!root.canAnimate)
      return;
    run.stop();
    root.clock = 0;
    run.start();
  }

  onCurveTextChanged: root.reset()
  onDraftDurationChanged: root.reset()
  onCanAnimateChanged: {
    if (!root.canAnimate)
      root.reset();
  }
  onVisibleChanged: {
    if (!root.visible)
      root.reset();
  }
  Component.onCompleted: root.reset()

  NumberAnimation {
    id: run
    target: root
    property: "clock"
    from: 0
    to: 1
    duration: root.previewDuration
    easing.type: Easing.Linear
  }

  GridLayout {
    Layout.fillWidth: true
    columns: root.width >= Math.round(560 * Style.uiScaleRatio) ? 2 : 1
    columnSpacing: Style.marginL
    rowSpacing: Style.marginM

    Item {
      id: stage
      Layout.fillWidth: true
      Layout.preferredWidth: Math.round(320 * Style.uiScaleRatio)
      Layout.minimumWidth: Math.round(160 * Style.uiScaleRatio)
      clip: true
      Layout.preferredHeight: Math.round(132 * Style.uiScaleRatio)
      Layout.fillHeight: root.width >= Math.round(560 * Style.uiScaleRatio)
      Accessible.ignored: true

      Rectangle {
        anchors.fill: parent
        radius: Style.radiusM
        color: HydraColor.mSurfaceContainerLow
      }

      Rectangle {
        x: Math.round(stage.width * 0.08)
        y: Math.round(stage.height * 0.12)
        width: Math.round(stage.width * 0.3)
        height: Math.round(stage.height * 0.28)
        radius: Style.radiusXS
        color: HydraColor.mSurfaceContainerHigh
      }

      Rectangle {
        x: Math.round(stage.width * 0.64)
        y: Math.round(stage.height * 0.58)
        width: Math.round(stage.width * 0.28)
        height: Math.round(stage.height * 0.3)
        radius: Style.radiusXS
        color: HydraColor.mSurfaceContainerHigh
      }

      Rectangle {
        id: sampleWindow
        readonly property real scaleFactor: Style.uiScaleRatio

        width: Math.max(Math.round(118 * scaleFactor), Math.round(stage.width * 0.54))
        height: Math.round(stage.height * 0.68)
        x: Math.round((stage.width - width) / 2)
        y: stage.height * 0.16 + (1 - root.eased) * stage.height * 0.26
        radius: Style.radiusS
        color: HydraColor.mPrimaryContainer
        border.color: HydraColor.mPrimary
        border.width: Style.borderS
        opacity: Math.max(0, Math.min(1, root.eased))
        scale: 0.86 + 0.14 * root.eased
        transformOrigin: Item.Center

        ColumnLayout {
          anchors.fill: parent
          anchors.margins: Style.marginS
          spacing: Style.marginXXS

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.marginXXS

            Repeater {
              model: 3
              delegate: Rectangle {
                required property int index
                Layout.preferredWidth: Math.round(5 * Style.uiScaleRatio)
                Layout.preferredHeight: Layout.preferredWidth
                radius: width / 2
                color: index === 2 ? HydraColor.mPrimary : HydraColor.mOnPrimaryContainer
              }
            }

            Item { Layout.fillWidth: true }
          }

          Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(2, Math.round(3 * Style.uiScaleRatio))
            Layout.maximumWidth: Math.round(90 * Style.uiScaleRatio)
            radius: height / 2
            color: HydraColor.mOnPrimaryContainer
          }

          Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: Math.round(16 * Style.uiScaleRatio)
            radius: Style.radiusXS
            color: HydraColor.mSurfaceContainerHigh
          }
        }
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginXS

      NLabel {
        Layout.fillWidth: true
        label: I18n.tr("studioMotion.preview.title")
        description: I18n.tr("studioMotion.preview.caption")
      }

      NText {
        Layout.fillWidth: true
        text: I18n.tr("studioMotion.preview.summary", {
          "duration": String(root.draftDuration),
          "curve": root.curveText
        })
        color: HydraColor.mOnSurface
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.sampler.isSpring
        text: I18n.tr("studioMotion.preview.springNote")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeXS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: !root.canAnimate
        text: root.systemReduced
          ? I18n.tr("studioMotion.preview.reducedNote")
          : I18n.tr("studioMotion.preview.disabledNote")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NButton {
        Layout.alignment: Qt.AlignLeft
        text: I18n.tr("studioMotion.preview.replay")
        icon: "player-play"
        outlined: true
        enabled: root.canAnimate
        onClicked: root.replay()
      }
    }
  }
}
