pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Widgets
import "UmbrielRulePatterns.js" as Patterns

// Picker for live layer-shell namespaces reported by `umbriel layers --json`.
// The command runs lazily when the picker opens and lists unique namespaces.
ColumnLayout {
  id: root

  property var value: ""
  property string label: I18n.tr("studioRules.layer-namespace-label")
  property string description: I18n.tr("studioRules.layer-namespace-description")
  property bool open: false
  property string query: ""
  property int limit: 10
  property var rawLayers: []
  property bool loading: false
  property bool loaded: false
  property string error: ""

  signal picked(string namespace)
  signal cleared()

  Layout.fillWidth: true
  spacing: Style.marginS

  readonly property var entries: {
    const rows = [];
    for (const layer of root.rawLayers) {
      if (!layer)
        continue;
      const namespace = String(layer.namespace !== undefined ? layer.namespace : (layer.name || "")).trim();
      if (!namespace)
        continue;
      let row = rows.find(item => item.namespace === namespace);
      if (!row) {
        row = {
          namespace: namespace,
          layers: [],
          outputs: [],
          count: 0
        };
        rows.push(row);
      }
      const layerName = String(layer.layer || "");
      if (layerName && row.layers.indexOf(layerName) === -1)
        row.layers.push(layerName);
      const output = String(layer.output || "");
      if (output && row.outputs.indexOf(output) === -1)
        row.outputs.push(output);
      row.count += 1;
    }
    rows.sort((a, b) => a.namespace.localeCompare(b.namespace));
    return rows;
  }

  readonly property var filteredEntries: {
    const q = root.query.trim().toLowerCase();
    if (!q)
      return root.entries;
    return root.entries.filter(entry => (entry.namespace + " " + entry.layers.join(" ") + " " + entry.outputs.join(" ")).toLowerCase().includes(q));
  }

  readonly property var visibleEntries: root.filteredEntries.slice(0, root.limit)
  readonly property bool hasValue: root.value !== undefined && root.value !== null && root.value !== "" && !(Array.isArray(root.value) && root.value.length === 0)

  onOpenChanged: {
    if (!root.open) {
      root.query = "";
      return;
    }
    root.query = "";
    root.limit = 10;
    root.loadLayers();
  }

  Process {
    id: layersProcess
    command: ["umbriel", "layers", "--json"]
    stdout: StdioCollector { id: layersOutput }
    stderr: StdioCollector { id: layersError }
    onExited: code => {
      root.loading = false;
      if (code !== 0) {
        root.error = layersError.text.trim() || I18n.tr("studioRules.layer-picker-load-failed");
        return;
      }
      try {
        const data = JSON.parse(layersOutput.text);
        root.rawLayers = Array.isArray(data) ? data : (data && Array.isArray(data.layers) ? data.layers : []);
        root.loaded = true;
        root.error = "";
      } catch (error) {
        root.error = I18n.tr("studioRules.layer-picker-parse-failed", {
                               "error": String(error)
                             });
      }
    }
  }

  function loadLayers() {
    if (root.loading)
      return;
    root.loading = true;
    root.error = "";
    layersProcess.running = true;
  }

  function toggle() {
    root.open = !root.open;
  }

  function currentLabel() {
    if (!root.hasValue || (Array.isArray(root.value) && root.value.length === 0))
      return I18n.tr("studioRules.layer-namespace-all");
    if (typeof root.value !== "string" && !Array.isArray(root.value))
      return I18n.tr("studioRules.layer-namespace-custom");
    const raw = Array.isArray(root.value) ? (root.value.length === 1 ? root.value[0] : null) : root.value;
    if (typeof raw !== "string")
      return I18n.tr("studioRules.layer-namespace-custom");
    const decoded = Patterns.decodedLiteral(raw);
    if (decoded === null || decoded === "")
      return I18n.tr("studioRules.layer-namespace-custom");
    return I18n.tr("studioRules.layer-namespace-current", {
                     "namespace": decoded
                   });
  }

  function layerLabel(name) {
    switch (name) {
    case "background":
      return I18n.tr("studioRules.layer-layer-background");
    case "bottom":
      return I18n.tr("studioRules.layer-layer-bottom");
    case "top":
      return I18n.tr("studioRules.layer-layer-top");
    case "overlay":
      return I18n.tr("studioRules.layer-layer-overlay");
    default:
      return name;
    }
  }

  function layersText(entry) {
    if (!entry || !entry.layers || entry.layers.length === 0)
      return I18n.tr("studioRules.layer-picker-unknown-layer");
    return entry.layers.map(root.layerLabel).join(", ");
  }

  function rowText(entry) {
    return entry.namespace + " · " + root.layersText(entry) + " · " + I18n.tr("studioRules.layer-picker-surfaces", {
                                                                                "count": String(entry.count)
                                                                              });
  }

  function rowTooltip(entry) {
    if (!entry.outputs || entry.outputs.length === 0)
      return entry.namespace;
    return entry.namespace + " · " + I18n.tr("studioRules.layer-picker-outputs", {
                                               "outputs": entry.outputs.join(", ")
                                             });
  }

  function finishPick(namespace) {
    root.open = false;
    root.query = "";
    root.picked(namespace);
  }

  NText {
    Layout.fillWidth: true
    visible: root.label !== ""
    text: root.label
    pointSize: Style.fontSizeM
    font.weight: Style.fontWeightMedium
    color: HydraColor.mOnSurface
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    Layout.fillWidth: true
    visible: root.description !== ""
    text: root.description
    pointSize: Style.fontSizeS
    color: HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  Rectangle {
    id: trigger
    Layout.fillWidth: true
    implicitHeight: Style.baseWidgetSize * 1.25 * Style.uiScaleRatio
    radius: Style.iRadiusL
    color: root.open || triggerHover.hovered ? HydraColor.mSecondaryContainer : HydraColor.mSurfaceContainerHighest
    border.color: activeFocus ? HydraColor.mPrimary : "transparent"
    border.width: activeFocus ? Style.borderM : 0
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: root.label + ": " + root.currentLabel()
    Accessible.description: root.description
    Accessible.onPressAction: root.toggle()
    Keys.onReturnPressed: root.toggle()
    Keys.onEnterPressed: root.toggle()
    Keys.onSpacePressed: root.toggle()
    Behavior on color {
      enabled: !HydraColor.isTransitioning
      ColorAnimation { duration: triggerHover.hovered ? Style.hoverEnterDuration : Style.hoverLeaveDuration }
    }
    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: Style.marginL
      anchors.rightMargin: Style.marginL
      spacing: Style.marginM
      NIcon {
        icon: "layers-subtract"
        color: root.open || triggerHover.hovered ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeM
      }
      NText {
        Layout.fillWidth: true
        text: root.currentLabel()
        color: root.open || triggerHover.hovered ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurface
        elide: Text.ElideRight
      }
      NIcon {
        icon: "chevron-down"
        color: root.open || triggerHover.hovered ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurfaceVariant
        rotation: root.open ? 180 : 0
        Behavior on rotation { NumberAnimation { duration: Style.animationFast } }
      }
    }
    HoverHandler { id: triggerHover }
    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: root.toggle()
    }
  }

  Loader {
    id: bodyLoader
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    active: root.open
    visible: active
    asynchronous: true
    sourceComponent: ColumnLayout {
      width: bodyLoader.width
      spacing: Style.marginM

      NText {
        Layout.fillWidth: true
        text: I18n.tr("studioRules.layer-picker-note")
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      UmbrielSearchField {
        Layout.fillWidth: true
        label: I18n.tr("studioRules.layer-picker-search-label")
        placeholderText: I18n.tr("studioRules.layer-picker-search-placeholder")
        text: root.query
        onTextChanged: {
          root.query = text;
          root.limit = 10;
        }
      }

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginS
        NText {
          Layout.fillWidth: true
          visible: root.loading
          text: I18n.tr("studioRules.layer-picker-loading")
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
        }
        NButton {
          icon: "refresh"
          text: I18n.tr("studioRules.layer-picker-refresh")
          enabled: !root.loading
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mOnSurfaceVariant
          hoverColor: HydraColor.mSurfaceContainerHighest
          textHoverColor: HydraColor.mOnSurface
          onClicked: root.loadLayers()
        }
      }

      NText {
        Layout.fillWidth: true
        visible: root.error !== ""
        text: root.error
        pointSize: Style.fontSizeS
        color: HydraColor.mError
        wrapMode: Text.Wrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: !root.loading && root.error === "" && root.visibleEntries.length === 0
        text: root.query.trim() !== "" ? I18n.tr("studioRules.layer-picker-empty-search") : I18n.tr("studioRules.layer-picker-empty")
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.Wrap
        elide: Text.ElideNone
      }

      Repeater {
        model: root.visibleEntries
        delegate: NButton {
          required property var modelData
          Layout.fillWidth: true
          horizontalAlignment: Qt.AlignLeft
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mOnSurface
          hoverColor: HydraColor.mSurfaceContainerHighest
          textHoverColor: HydraColor.mOnSurface
          text: root.rowText(modelData)
          tooltipText: root.rowTooltip(modelData)
          onClicked: root.finishPick(modelData.namespace)
        }
      }

      NButton {
        Layout.alignment: Qt.AlignRight
        visible: root.filteredEntries.length > root.visibleEntries.length
        text: I18n.tr("studioRules.layer-picker-show-more", {
                        "count": String(root.filteredEntries.length - root.visibleEntries.length)
                      })
        backgroundColor: HydraColor.mSurfaceContainerHigh
        textColor: HydraColor.mOnSurfaceVariant
        hoverColor: HydraColor.mSurfaceContainerHighest
        textHoverColor: HydraColor.mOnSurface
        onClicked: root.limit += 10
      }
    }
  }
}
