pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "UmbrielMotion.js" as Motion

NSettingsSection {
  id: root

  property var eventData: ({})
  property var draft: ({})
  property bool editable: true
  property bool expanded: false

  signal fieldEdited(string path, var value)

  readonly property string eventKey: root.eventData && root.eventData.key ? String(root.eventData.key) : ""
  readonly property var animationData: {
    const animation = root.draft && root.draft.animation;
    return animation && typeof animation === "object" && !Array.isArray(animation) ? animation : ({});
  }
  readonly property var table: {
    const table = root.animationData[root.eventKey];
    return table && typeof table === "object" && !Array.isArray(table) ? table : ({});
  }
  readonly property var summary: Motion.eventSummary(root.draft, root.eventKey)
  readonly property string titleText: root.eventData && root.eventData.titleKey
    ? I18n.tr(root.eventData.titleKey)
    : ""
  readonly property string descriptionText: root.eventData && root.eventData.descriptionKey
    ? I18n.tr(root.eventData.descriptionKey)
    : ""
  readonly property string summaryText: {
    const state = root.summary.enabled
      ? I18n.tr("panels.umbriel.motion.events.on")
      : I18n.tr("panels.umbriel.motion.events.off");
    let durationKey = "panels.umbriel.motion.events.durationInherited";
    if (root.summary.durationMode === "own")
      durationKey = "panels.umbriel.motion.events.durationOwn";
    else if (root.summary.durationMode === "default")
      durationKey = "panels.umbriel.motion.events.durationDefault";
    const duration = I18n.tr(durationKey, { "value": String(root.summary.duration) });
    const curve = I18n.tr(root.summary.curveInherited
      ? "panels.umbriel.motion.events.curveInherited"
      : "panels.umbriel.motion.events.curveOwn", { "curve": root.summary.curve });
    let text = I18n.tr("panels.umbriel.motion.events.summary", {
      "state": state,
      "duration": duration,
      "curve": curve
    });
    if (root.summary.effect !== "")
      text += " · " + I18n.tr("panels.umbriel.motion.events.effectSummary", { "effect": root.summary.effect });
    if (root.summary.isSpring)
      text += " · " + I18n.tr("panels.umbriel.motion.events.springIgnores");
    return text;
  }

  title: root.titleText
  description: root.expanded ? root.descriptionText : ""
  icon: root.eventData && root.eventData.icon ? root.eventData.icon : "timeline"

  RowLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginM

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: root.summaryText
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NButton {
      text: root.expanded
        ? I18n.tr("panels.umbriel.motion.events.hide")
        : I18n.tr("panels.umbriel.motion.events.show")
      icon: root.expanded ? "chevron-up" : "chevron-down"
      outlined: true
      enabled: root.editable
      onClicked: root.expanded = !root.expanded
    }
  }

  Loader {
    Layout.fillWidth: true
    active: root.expanded
    sourceComponent: expandedComponent
  }

  Component {
    id: expandedComponent
    ColumnLayout {
      width: parent ? parent.width : implicitWidth
      spacing: Style.marginL

      UmbrielMotionPreview {
        Layout.fillWidth: true
        draft: root.draft
        eventKey: root.eventKey
        title: root.titleText
        showHeading: false
        autoPlay: true
      }

      RowLayout {
        Layout.fillWidth: true
        visible: root.summary.hasTimingOverride
        spacing: Style.marginM

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: I18n.tr("panels.umbriel.motion.events.timingLocal")
          color: HydraColor.mPrimary
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NButton {
          text: I18n.tr("panels.umbriel.motion.events.resetTiming")
          icon: "restore"
          outlined: true
          enabled: root.editable && root.summary.timingOwn.every(key =>
            !fields.ownedFor({ path: fields.path + "." + key }))
          onClicked: {
            const keys = root.summary.timingOwn;
            for (const key of keys)
              root.fieldEdited(root.eventKey + "." + key, undefined);
          }
        }
      }

      NText {
        Layout.fillWidth: true
        visible: !root.summary.hasTimingOverride
        text: I18n.tr("panels.umbriel.motion.events.timingInherited")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      UmbrielStudioFields {
        id: fields
        Layout.fillWidth: true
        enabled: root.editable
        path: "animation." + root.eventKey
        values: root.table
        onEdited: (key, value) => root.fieldEdited(root.eventKey + "." + key, value)
      }
    }
  }
}
