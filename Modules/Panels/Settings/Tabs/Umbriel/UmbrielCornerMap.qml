pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "UmbrielLiveGuides.js" as Guides

// Live read-only map of the four hot corners. Selecting a corner highlights
// its editor below; active corners show their delay and chosen action.
NBox {
  id: root

  property var corners: ({})
  property string selectedKey: "top_left"

  signal selectRequested(string key)

  readonly property var cornerModels: [
    {
      key: "top_left",
      title: I18n.tr("panels.umbriel.corner-top-left"),
      icon: "corner-up-left",
      left: true,
      top: true
    },
    {
      key: "top_right",
      title: I18n.tr("panels.umbriel.corner-top-right"),
      icon: "corner-up-right",
      left: false,
      top: true
    },
    {
      key: "bottom_left",
      title: I18n.tr("panels.umbriel.corner-bottom-left"),
      icon: "corner-down-left",
      left: true,
      top: false
    },
    {
      key: "bottom_right",
      title: I18n.tr("panels.umbriel.corner-bottom-right"),
      icon: "corner-down-right",
      left: false,
      top: false
    }
  ]
  readonly property real monitorWidth: Math.max(0, Math.min(Math.round(520 * Style.uiScaleRatio), root.width - Style.margin2M))
  readonly property real monitorHeight: Math.round(root.monitorWidth * 0.54)
  readonly property real spotSize: Math.round((root.width < Math.round(360 * Style.uiScaleRatio) ? 38 : 46) * Style.uiScaleRatio)
  readonly property int activeCount: root.countActive()
  readonly property var selectedModel: root.modelFor(root.selectedKey)
  readonly property bool selectedEnabled: root.cornerEnabled(root.selectedKey)
  readonly property string selectedSummary: root.cornerSummary(root.selectedKey)
  readonly property string selectedActionText: root.actionLineFor(root.selectedKey)

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  implicitHeight: content.implicitHeight + Style.margin2M
  opacity: enabled ? 1.0 : 0.6

  Accessible.role: Accessible.Grouping
  Accessible.name: I18n.tr("panels.umbriel.visual-guides.corners-map-title")
  Accessible.description: I18n.tr("panels.umbriel.visual-guides.corners-map-description")

  function cornerData(key) {
    const source = root.corners && typeof root.corners === "object" ? root.corners : {};
    const entry = source[key];
    return entry && typeof entry === "object" ? entry : ({});
  }

  function cornerEnabled(key) {
    return root.cornerData(key).enabled === true;
  }

  function countActive() {
    let count = 0;
    for (const model of root.cornerModels) {
      if (root.cornerEnabled(model.key))
        count += 1;
    }
    return count;
  }

  function modelFor(key) {
    for (const model of root.cornerModels) {
      if (model.key === key)
        return model;
    }
    return root.cornerModels[0];
  }

  function titleFor(key) {
    return root.modelFor(key).title;
  }

  function displayAction(action) {
    const parts = Guides.actionParts(action);
    if (parts.base === "")
      return I18n.tr("panels.umbriel.visual-guides.corners-map-no-action");
    if (parts.labelKey !== "" && I18n.hasTranslation(parts.labelKey)) {
      const label = I18n.tr(parts.labelKey);
      return parts.argument !== "" ? label + " · " + parts.argument : label;
    }
    return String(action);
  }

  function cornerSummary(key) {
    const entry = root.cornerData(key);
    const title = root.titleFor(key);
    if (entry.enabled !== true) {
      return I18n.tr("panels.umbriel.visual-guides.corners-map-selected-inactive", {
                       "corner": title
                     });
    }
    return I18n.tr("panels.umbriel.visual-guides.corners-map-selected-active", {
                     "corner": title,
                     "delay": String(Math.round(entry.delay_ms ?? 500))
                   });
  }

  function actionLineFor(key) {
    const action = String(root.cornerData(key).action || "");
    if (action === "")
      return I18n.tr("panels.umbriel.visual-guides.corners-map-no-action");
    return I18n.tr("panels.umbriel.visual-guides.corners-map-selected-action", {
                     "action": root.displayAction(action)
                   });
  }

  ColumnLayout {
    id: content
    anchors.fill: parent
    anchors.margins: Style.marginM
    spacing: Style.marginM

    RowLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginM

      Rectangle {
        Layout.preferredWidth: Math.round(34 * Style.uiScaleRatio)
        Layout.preferredHeight: Layout.preferredWidth
        Layout.alignment: Qt.AlignTop
        radius: Math.min(Luminous.radius, Math.round(17 * Style.uiScaleRatio))
        color: HydraColor.mTertiaryContainer
        NIcon {
          anchors.centerIn: parent
          icon: "corner-up-left"
          pointSize: Style.fontSizeM
          color: HydraColor.mOnTertiaryContainer
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXXS

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: I18n.tr("panels.umbriel.visual-guides.corners-map-title")
          pointSize: Style.fontSizeM
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: I18n.tr("panels.umbriel.visual-guides.corners-map-description")
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }

    Rectangle {
      id: monitor
      readonly property real spotInset: Math.max(Math.round(6 * Style.uiScaleRatio), Math.round(monitor.width * 0.025))

      Layout.alignment: Qt.AlignHCenter
      Layout.preferredWidth: root.monitorWidth
      Layout.preferredHeight: root.monitorHeight
      radius: Style.radiusM
      color: HydraColor.mSurfaceContainerLowest
      border.width: Math.max(1, Math.round(Style.borderS))
      border.color: Qt.alpha(HydraColor.mOnSurfaceVariant, 0.32)

      ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(monitor.width * 0.56, Math.round(240 * Style.uiScaleRatio))
        spacing: Style.marginXXS

        NIcon {
          Layout.alignment: Qt.AlignHCenter
          icon: "device-desktop"
          pointSize: Style.fontSizeL
          color: Qt.alpha(HydraColor.mOnSurfaceVariant, 0.55)
        }
        NText {
          Layout.fillWidth: true
          horizontalAlignment: Text.AlignHCenter
          text: root.activeCount > 0
            ? I18n.tr("panels.umbriel.visual-guides.corners-map-active-count", {
                        "count": String(root.activeCount)
                      })
            : I18n.tr("panels.umbriel.visual-guides.corners-map-none-active")
          pointSize: Style.fontSizeXS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }

      Repeater {
        model: root.cornerModels

        delegate: Rectangle {
          id: spot
          required property var modelData
          readonly property var entry: root.cornerData(spot.modelData.key)
          readonly property bool active: spot.entry.enabled === true
          readonly property bool selected: root.selectedKey === spot.modelData.key
          readonly property bool hovered: spotHover.hovered

          x: spot.modelData.left ? monitor.spotInset : monitor.width - width - monitor.spotInset
          y: spot.modelData.top ? monitor.spotInset : monitor.height - height - monitor.spotInset
          width: root.spotSize
          height: root.spotSize
          radius: width / 2
          color: spot.selected
            ? HydraColor.mPrimaryContainer
            : spot.active
              ? HydraColor.mSecondaryContainer
              : HydraColor.mSurfaceContainerHigh
          border.width: spot.selected || spot.activeFocus ? Math.max(1, Math.round(Style.borderM)) : 0
          border.color: spot.activeFocus ? HydraColor.mPrimary : Luminous.accent
          activeFocusOnTab: true
          Accessible.role: Accessible.Button
          Accessible.name: root.cornerSummary(spot.modelData.key)
          Accessible.description: root.displayAction(String(spot.entry.action || ""))
          Accessible.onPressAction: root.selectRequested(spot.modelData.key)
          Keys.onReturnPressed: root.selectRequested(spot.modelData.key)
          Keys.onEnterPressed: root.selectRequested(spot.modelData.key)
          Keys.onSpacePressed: root.selectRequested(spot.modelData.key)

          Behavior on color {
            enabled: Luminous.motion
            ColorAnimation {
              duration: Luminous.fast
              easing.type: Easing.OutCubic
            }
          }

          NIcon {
            anchors.centerIn: parent
            icon: spot.modelData.icon
            pointSize: Style.fontSizeM
            color: spot.selected
              ? HydraColor.mOnPrimaryContainer
              : spot.active
                ? HydraColor.mOnSecondaryContainer
                : HydraColor.mOnSurfaceVariant
          }

          Rectangle {
            visible: spot.active
            width: Math.max(5, Math.round(7 * Style.uiScaleRatio))
            height: width
            radius: width / 2
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: Math.max(2, Math.round(3 * Style.uiScaleRatio))
            color: spot.selected ? HydraColor.mOnPrimaryContainer : HydraColor.mPrimary
          }

          HoverHandler {
            id: spotHover
            onHoveredChanged: {
              if (spotHover.hovered)
                root.selectRequested(spot.modelData.key);
            }
          }

          MouseArea {
            anchors.fill: parent
            hoverEnabled: false
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              spot.forceActiveFocus();
              root.selectRequested(spot.modelData.key);
            }
          }
        }
      }
    }

    RowLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginM

      Rectangle {
        Layout.preferredWidth: Math.round(34 * Style.uiScaleRatio)
        Layout.preferredHeight: Layout.preferredWidth
        Layout.alignment: Qt.AlignTop
        radius: Math.min(Luminous.radius, Math.round(17 * Style.uiScaleRatio))
        color: root.selectedEnabled ? HydraColor.mSecondaryContainer : HydraColor.mSurfaceContainerLow
        NIcon {
          anchors.centerIn: parent
          icon: root.selectedModel.icon
          pointSize: Style.fontSizeM
          color: root.selectedEnabled ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurfaceVariant
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXXS

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: root.selectedSummary
          pointSize: Style.fontSizeS
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: root.selectedActionText
          pointSize: Style.fontSizeS
          color: root.selectedEnabled && String(root.cornerData(root.selectedKey).action || "") === ""
            ? HydraColor.mError
            : HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: I18n.tr("panels.umbriel.visual-guides.corners-map-select-hint")
      pointSize: Style.fontSizeXS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }
}
