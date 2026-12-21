pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

// Compact progress strip for the pad flow: apps > shortcut > save > use.
Rectangle {
  id: root

  property int appCount: 0
  property bool hasShortcut: false
  property bool saved: false
  property bool dirty: false
  property bool busy: false
  property bool liveReady: false
  property bool duplicateName: false

  signal saveRequested()

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  implicitHeight: content.implicitHeight + Style.marginM * 2
  radius: Style.radiusM
  color: HydraColor.mSurfaceContainerHigh

  Accessible.role: Accessible.Grouping
  Accessible.name: I18n.tr("studioPadGuide.guide-title")

  readonly property bool canSave: root.dirty && !root.busy
  readonly property int nextStep: root.appCount === 0 ? 0 : (root.saved ? 3 : 2)
  readonly property string statusText: {
    if (root.duplicateName)
      return I18n.tr("studioPadGuide.guide-status-duplicate");
    if (root.busy)
      return I18n.tr("studioPadGuide.guide-status-saving");
    if (!root.saved) {
      if (root.appCount === 0)
        return I18n.tr("studioPadGuide.guide-status-apps");
      return I18n.tr("studioPadGuide.guide-status-save");
    }
    if (!root.liveReady)
      return I18n.tr("studioPadGuide.guide-status-duplicate");
    return I18n.tr("studioPadGuide.guide-status-saved");
  }
  readonly property var steps: [
    {
      "label": I18n.tr("studioPadGuide.step-apps"),
      "done": root.appCount > 0,
      "current": root.nextStep === 0,
      "icon": "apps"
    },
    {
      "label": root.hasShortcut ? I18n.tr("studioPadGuide.step-shortcut") : I18n.tr("studioPadGuide.step-shortcut-optional"),
      "done": root.hasShortcut,
      "current": false,
      "icon": "keyboard"
    },
    {
      "label": I18n.tr("studioPadGuide.step-save"),
      "done": root.saved,
      "current": root.nextStep === 2,
      "icon": "device-floppy"
    },
    {
      "label": I18n.tr("studioPadGuide.step-use"),
      "done": false,
      "current": root.nextStep === 3,
      "icon": "rocket"
    }
  ]

  ColumnLayout {
    id: content
    anchors.fill: parent
    anchors.margins: Style.marginM
    spacing: Style.marginM

    RowLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginM

      NIcon {
        icon: "list-check"
        color: HydraColor.mPrimary
        pointSize: Style.fontSizeL
        Layout.alignment: Qt.AlignTop
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXXS

        NText {
          Layout.fillWidth: true
          text: I18n.tr("studioPadGuide.guide-title")
          pointSize: Style.fontSizeM
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          text: root.statusText
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }

    Flow {
      Layout.fillWidth: true
      spacing: Style.marginS

      Repeater {
        model: root.steps

        delegate: Rectangle {
          id: stepPill
          required property var modelData

          readonly property bool done: !!stepPill.modelData.done
          readonly property bool current: !!stepPill.modelData.current
          readonly property color foreground: stepPill.done
                                               ? HydraColor.mOnSecondaryContainer
                                               : (stepPill.current ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurfaceVariant)

          implicitWidth: stepRow.implicitWidth + Style.marginM * 2
          implicitHeight: stepRow.implicitHeight + Style.marginS * 2
          radius: Style.iRadiusL
          color: stepPill.done
                 ? HydraColor.mSecondaryContainer
                 : (stepPill.current ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainerHighest)
          Accessible.role: Accessible.StaticText
          Accessible.name: stepPill.modelData.label + (stepPill.done ? ", " + I18n.tr("studioPadGuide.step-done") : "")

          RowLayout {
            id: stepRow
            anchors.centerIn: parent
            spacing: Style.marginXS

            NIcon {
              icon: stepPill.done ? "check" : stepPill.modelData.icon
              color: stepPill.foreground
              pointSize: Style.fontSizeS
            }

            NText {
              text: stepPill.modelData.label
              pointSize: Style.fontSizeS
              font.weight: stepPill.current || stepPill.done ? Style.fontWeightMedium : Style.fontWeightRegular
              color: stepPill.foreground
              wrapMode: Text.NoWrap
              elide: Text.ElideNone
            }
          }
        }
      }
    }

    Flow {
      Layout.fillWidth: true
      spacing: Style.marginS
      visible: root.dirty || root.busy

      NButton {
        text: root.busy ? I18n.tr("studioPadGuide.save-busy") : I18n.tr("studioPadGuide.save-action")
        icon: root.busy ? "" : "check"
        enabled: root.canSave
        onClicked: root.saveRequested()
      }
    }
  }
}
