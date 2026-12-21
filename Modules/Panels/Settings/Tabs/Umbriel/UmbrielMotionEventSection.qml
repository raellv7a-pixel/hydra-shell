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
  readonly property string summaryText: {
    const state = root.summary.enabled
      ? I18n.tr("studioMotion.events.on")
      : I18n.tr("studioMotion.events.off");
    let durationKey = "studioMotion.events.durationInherited";
    if (root.summary.durationMode === "own")
      durationKey = "studioMotion.events.durationOwn";
    else if (root.summary.durationMode === "default")
      durationKey = "studioMotion.events.durationDefault";
    const duration = I18n.tr(durationKey, { "value": String(root.summary.duration) });
    const curve = I18n.tr(root.summary.curveInherited
      ? "studioMotion.events.curveInherited"
      : "studioMotion.events.curveOwn", { "curve": root.summary.curve });
    let text = I18n.tr("studioMotion.events.summary", {
      "state": state,
      "duration": duration,
      "curve": curve
    });
    if (root.summary.isSpring)
      text += " · " + I18n.tr("studioMotion.events.springIgnores");
    return text;
  }

  title: root.eventData && root.eventData.titleKey ? I18n.tr(root.eventData.titleKey) : ""
  description: root.expanded && root.eventData && root.eventData.descriptionKey
    ? I18n.tr(root.eventData.descriptionKey)
    : ""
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
        ? I18n.tr("studioMotion.events.hide")
        : I18n.tr("studioMotion.events.show")
      icon: root.expanded ? "chevron-up" : "chevron-down"
      outlined: true
      enabled: root.editable
      onClicked: root.expanded = !root.expanded
    }
  }

  Loader {
    Layout.fillWidth: true
    active: root.expanded
    enabled: root.editable
    sourceComponent: fieldsComponent
  }

  Component {
    id: fieldsComponent
    UmbrielStudioFields {
      width: parent ? parent.width : implicitWidth
      path: "animation." + root.eventKey
      values: root.table
      onEdited: (key, value) => root.fieldEdited(root.eventKey + "." + key, value)
    }
  }
}
