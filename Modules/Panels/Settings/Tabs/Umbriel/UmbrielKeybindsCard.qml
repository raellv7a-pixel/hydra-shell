pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "Chords.js" as Chords
import qs.Commons
import qs.Services.Compositor
import qs.Services.UI
import qs.Widgets

Item {
  id: root
  implicitHeight: content.implicitHeight
  width: parent ? parent.width : 800
  Layout.fillWidth: true

  property bool customOnly: false
  property string query: ""
  property string category: "Todas"
  property string recordTarget: ""
  property string forming: ""
  property string advancedId: ""
  property string appPickerId: ""
  readonly property bool recording: recordTarget !== ""
  readonly property var store: UmbrielKeybindStore
  readonly property bool externallyOwned: store.externallyOwned
  enabled: store.loaded && !store.busy
  readonly property var categoryLabels: ({
    "Todas": "panels.umbriel.keybind-category-all",
    "Personalizados": "panels.umbriel.keybind-category-custom",
    "Hydra": "panels.umbriel.category-hydra",
    "Aplicativos": "panels.umbriel.category-apps",
    "Janelas": "panels.umbriel.category-windows",
    "Umbriel": "panels.umbriel.category-umbriel",
    "Workspaces": "panels.umbriel.category-workspaces",
    "Foco": "panels.umbriel.category-focus",
    "Captura": "panels.umbriel.category-capture",
    "Mídia": "panels.umbriel.category-media"
  })
  function isCustomRow(row) {
    return !!row && (row.category === "Personalizados" || (typeof row.id === "string" && row.id.startsWith("custom.")));
  }
  readonly property var rows: {
    const all = root.store.rows || [];
    return all.filter(row => root.isCustomRow(row) === root.customOnly);
  }
  readonly property var categories: {
    const values = root.customOnly ? ["Todas", "Personalizados"] : ["Todas"];
    if (!root.customOnly) {
      for (const row of (root.store.catalog || [])) {
        const category = row.category;
        if (category && category !== "Personalizados" && values.indexOf(category) === -1)
          values.push(category);
      }
    }
    return values;
  }
  onExternallyOwnedChanged: {
    if (root.externallyOwned) {
      captureTimeout.stop();
      root.advancedId = "";
      root.appPickerId = "";
      root.recordTarget = "";
      root.forming = "";
      PanelService.isKeybindRecording = false;
      if (root.category === "Personalizados" && !root.customOnly)
        root.category = "Todas";
    }
  }
  onCustomOnlyChanged: {
    captureTimeout.stop();
    root.advancedId = "";
    root.appPickerId = "";
    root.recordTarget = "";
    root.forming = "";
    PanelService.isKeybindRecording = false;
    if (root.categories.indexOf(root.category) === -1)
      root.category = "Todas";
  }
  readonly property var labelKeys: ({
    "shell.launcher": "panels.umbriel.keybind-label-shell-launcher",
    "shell.switcher": "panels.umbriel.keybind-label-shell-switcher",
    "shell.switcher.previous": "panels.umbriel.keybind-label-shell-switcher-previous",
    "shell.clipboard": "panels.umbriel.keybind-label-shell-clipboard",
    "shell.settings": "panels.umbriel.keybind-label-shell-settings",
    "shell.control": "panels.umbriel.keybind-label-shell-control",
    "shell.notifications": "panels.umbriel.keybind-label-shell-notifications",
    "shell.calendar": "panels.umbriel.keybind-label-shell-calendar",
    "shell.bar": "panels.umbriel.keybind-label-shell-bar",
    "shell.session": "panels.umbriel.keybind-label-shell-session",
    "shell.lock": "panels.umbriel.keybind-label-shell-lock",
    "app.terminal": "panels.umbriel.keybind-label-app-terminal",
    "app.files": "panels.umbriel.keybind-label-app-files",
    "window.close": "panels.umbriel.keybind-label-window-close",
    "window.floating": "panels.umbriel.keybind-label-window-floating",
    "window.fullscreen": "panels.umbriel.keybind-label-window-fullscreen",
    "window.maximize": "panels.umbriel.keybind-label-window-maximize",
    "window.pin": "panels.umbriel.keybind-label-window-pin",
    "window.extent": "panels.umbriel.keybind-label-window-extent",
    "window.extent_back": "panels.umbriel.keybind-label-window-extent-back",
    "umbriel.overview": "panels.umbriel.keybind-label-umbriel-overview",
    "umbriel.layout": "panels.umbriel.keybind-label-umbriel-layout",
    "umbriel.scratchpad": "panels.umbriel.keybind-label-umbriel-scratchpad",
    "umbriel.scratchpad_move": "panels.umbriel.keybind-label-umbriel-scratchpad-move",
    "umbriel.scratchpad_next": "panels.umbriel.keybind-label-umbriel-scratchpad-next",
    "umbriel.inhibit": "panels.umbriel.keybind-label-umbriel-inhibit",
    "workspace.next": "panels.umbriel.keybind-label-workspace-next",
    "workspace.previous": "panels.umbriel.keybind-label-workspace-previous",
    "tool.region": "panels.umbriel.keybind-label-tool-region",
    "tool.window": "panels.umbriel.keybind-label-tool-window",
    "tool.fullscreen": "panels.umbriel.keybind-label-tool-fullscreen",
    "tool.color": "panels.umbriel.keybind-label-tool-color",
    "tool.record": "panels.umbriel.keybind-label-tool-record",
    "tool.ocr": "panels.umbriel.keybind-label-tool-ocr",
    "media.volume_up": "panels.umbriel.keybind-label-media-volume-up",
    "media.volume_down": "panels.umbriel.keybind-label-media-volume-down",
    "media.mute": "panels.umbriel.keybind-label-media-mute",
    "media.bright_up": "panels.umbriel.keybind-label-media-bright-up",
    "media.bright_down": "panels.umbriel.keybind-label-media-bright-down",
    "media.play": "panels.umbriel.keybind-label-media-play",
    "media.pause": "panels.umbriel.keybind-label-media-pause",
    "media.next": "panels.umbriel.keybind-label-media-next",
    "media.previous": "panels.umbriel.keybind-label-media-previous"
  })
  function rowMatches(row) {
    if (!row || !row.id)
      return false;
    if (root.isCustomRow(row) !== root.customOnly)
      return false;
    if (!root.customOnly && root.category !== "Todas" && row.category !== root.category)
      return false;
    const text = (root.displayLabel(row) + " " + row.label + " " + row.chord + " " + (row.release || "") + " " + (row.submap || "") + " " + row.action + " " + row.category + " " + root.displayCategory(row.category)).toLowerCase();
    return text.indexOf(root.query.toLowerCase()) !== -1;
  }
  function displayCategory(value) {
    const key = root.categoryLabels[value];
    return key && I18n.hasTranslation(key) ? I18n.tr(key) : value;
  }
  function directionName(direction) {
    const key = "panels.umbriel.direction-" + direction;
    return I18n.hasTranslation(key) ? I18n.tr(key) : direction;
  }
  function displayConflict(id) {
    const row = root.store.rows.find(item => item.id === id);
    return row ? root.displayLabel(row) : id;
  }
  function displayLabel(row) {
    if (!row || !row.id)
      return "";
    if (row.id.startsWith("custom."))
      return row.label || I18n.tr("panels.umbriel.keybind-custom-default-label");
    const key = root.labelKeys[row.id];
    if (key)
      return I18n.tr(key);
    const parts = row.id.split(".");
    if (parts.length === 3 && parts[0] === "focus" && parts[1] === "vim")
      return I18n.tr("panels.umbriel.keybind-label-focus-vim", {
                       "direction": root.directionName(parts[2])
                     });
    if (parts.length === 2 && parts[0] === "focus")
      return I18n.tr("panels.umbriel.keybind-label-focus", {
                       "direction": root.directionName(parts[1])
                     });
    if (parts.length === 2 && parts[0] === "move")
      return I18n.tr("panels.umbriel.keybind-label-move", {
                       "direction": root.directionName(parts[1])
                     });
    if (parts.length === 2 && parts[0] === "workspace" && /^\d+$/.test(parts[1]))
      return I18n.tr("panels.umbriel.keybind-label-workspace", {
                       "number": parts[1]
                     });
    if (parts.length === 3 && parts[0] === "workspace" && parts[1] === "move")
      return I18n.tr("panels.umbriel.keybind-label-move-workspace", {
                       "number": parts[2]
                     });
    return row.label || "";
  }
  function rowExtras(row) {
    if (!row)
      return "";
    const parts = [];
    if (String(row.release || "") !== "")
      parts.push(I18n.tr("panels.umbriel.keybind-release-submap.row-release", {
                           "action": String(row.release)
                         }));
    if (String(row.submap || "") !== "")
      parts.push(I18n.tr("panels.umbriel.keybind-release-submap.row-submap", {
                           "submap": String(row.submap)
                         }));
    if (row.compact === true)
      parts.push(I18n.tr("panels.umbriel.keybind-form.row-compact"));
    return parts.join(" · ");
  }
  function rowIssue(row) {
    if (!row || !row.id)
      return "";
    const conflict = root.store.conflicts[row.id] || "";
    if (conflict !== "")
      return I18n.tr("panels.umbriel.keybind-conflict-with", {
                       "conflict": root.displayConflict(conflict)
                     });
    if (!Chords.normalize(row.chord))
      return I18n.tr("panels.umbriel.keybind-invalid-chord");
    if (!Chords.isValidSubmap(row.submap || ""))
      return I18n.tr("panels.umbriel.keybind-release-submap.binding-submap-invalid");
    if (!Chords.isValidRelease(row.release || ""))
      return I18n.tr("panels.umbriel.keybind-release-submap.release-invalid");
    if (!Chords.releaseAllowedForChord(row.release || "", row.chord))
      return I18n.tr("panels.umbriel.keybind-release-submap.release-wheel");
    return "";
  }
  function knownSubmaps(row) {
    const names = [];
    function add(value) {
      const name = String(value || "").trim();
      if (name !== "" && names.indexOf(name) === -1)
        names.push(name);
    }
    add(row && row.submap);
    for (const item of (root.store.rows || [])) {
      add(item.submap);
      if (item.type === "umbriel") {
        const match = /^submap\s+(.+)$/.exec(String(item.action || "").trim());
        if (match && match[1] !== "reset")
          add(match[1]);
      }
    }
    return names.sort();
  }

  Component.onCompleted: store.init()
  Component.onDestruction: {
    PanelService.isKeybindRecording = false;
  }

  function startRecord(id) {
    if (recording || root.externallyOwned)
      return;
    recordTarget = id;
    forming = I18n.tr("panels.umbriel.keybind-recording-wait");
    PanelService.isKeybindRecording = true;
    captureTimeout.restart();
  }

  function stopRecord(value) {
    captureTimeout.stop();
    const id = recordTarget;
    recordTarget = "";
    forming = "";
    PanelService.isKeybindRecording = false;
    if (!value)
      return;
    if (id.startsWith("custom."))
      store.editCustom(Number(id.slice(7)), "chord", value);
    else
      store.rebind(id, value);
  }

  ShortcutInhibitor {
    id: inhibitor
    window: root.QsWindow ? root.QsWindow.window : null
    enabled: root.recording
    onActiveChanged: {
      if (active && root.recording)
        capture.forceActiveFocus();
    }
    onCancelled: root.stopRecord("")
  }

  Timer {
    id: captureTimeout
    interval: 15000
    onTriggered: {
      root.stopRecord("");
      root.store.error = I18n.tr("panels.umbriel.keybind-record-timeout");
    }
  }

  ColumnLayout {
    id: content
    width: root.width
    spacing: Style.marginL

      NText {
        Layout.fillWidth: true
        text: I18n.tr("panels.umbriel.keybind-internal-note")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
      NText {
        visible: root.externallyOwned
        Layout.fillWidth: true
        text: I18n.tr("panels.umbriel.keybind-external-owned", {
                        "owners": root.store.owners.join(", ")
                      })
        color: HydraColor.mError
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
      NText {
        visible: root.externallyOwned
        Layout.fillWidth: true
        text: I18n.tr("panels.umbriel.keybind-external-reference")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      GridLayout {
        Layout.fillWidth: true
        columns: root.customOnly || root.width < Style.sliderWidth * 4 * Style.uiScaleRatio ? 1 : 2
        columnSpacing: Style.marginM
        rowSpacing: Style.marginM
        UmbrielSearchField {
          id: searchInput
          label: I18n.tr("panels.umbriel.keybind-search")
          Layout.fillWidth: true
          Layout.preferredWidth: root.width * 0.7
          placeholderText: I18n.tr("panels.umbriel.keybind-filter-placeholder")
          onTextChanged: root.query = text
        }
        ColumnLayout {
          visible: !root.customOnly
          Layout.fillWidth: true
          Layout.preferredWidth: Style.baseWidgetSize * 7 * Style.uiScaleRatio
          spacing: Style.marginS
          NText {
            text: I18n.tr("panels.umbriel.keybind-category")
            pointSize: Style.fontSizeM
            color: HydraColor.mOnSurface
          }
          NComboBox {
            Layout.fillWidth: true
            minimumWidth: root.width >= Style.sliderWidth * 4 * Style.uiScaleRatio
                          ? 200 : Math.max(200, (root.width - Style.margin2XL) / Style.uiScaleRatio)
            model: root.categories.map(value => ({
                                                   key: value,
                                                   name: root.displayCategory(value)
                                                 }))
            currentKey: root.category
            onSelected: key => root.category = key
          }
        }
      }

      NText {
        visible: !root.store.loaded
        text: root.store.busy ? I18n.tr("panels.umbriel.keybind-loading") : I18n.tr("panels.umbriel.keybind-load-failed")
        color: HydraColor.mOnSurfaceVariant
      }
      NText {
        visible: root.store.error !== ""
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: root.store.error
        color: HydraColor.mError
      }
      NText {
        visible: root.store.hasConflicts
        text: I18n.tr("panels.umbriel.keybind-conflicts-hint")
        color: HydraColor.mError
      }

      NButton {
        visible: !root.externallyOwned && root.customOnly
        text: I18n.tr("panels.umbriel.keybind-add-custom")
        icon: "add"
        onClicked: {
          root.store.addCustom();
          root.category = "Personalizados";
          searchInput.text = "";
          root.advancedId = "custom." + (root.store.draft.custom.length - 1);
        }
      }

      NButton {
        visible: !root.externallyOwned && !root.customOnly
        text: I18n.tr("panels.umbriel.keybind-restore-defaults")
        backgroundColor: HydraColor.mSurfaceContainerHigh
        textColor: HydraColor.mOnSurfaceVariant
        enabled: root.store.loaded && !root.store.busy
        onClicked: root.store.restoreDefaults()
      }
      Repeater {
        model: root.rows.length
        delegate: Item {
          id: rowItem
          required property int index
          readonly property var modelData: root.rows[index] || ({})
          readonly property bool matches: root.rowMatches(modelData)
          visible: matches
          Layout.fillWidth: true
          implicitHeight: matches ? rowContent.implicitHeight + Style.margin2M : 0
          readonly property bool isCustom: root.isCustomRow(modelData)
          readonly property int customIndex: isCustom ? Number(modelData.id.slice(7)) : -1
          readonly property string issue: root.rowIssue(modelData)
          readonly property string extras: root.rowExtras(modelData)
          readonly property bool appMode: root.appPickerId === modelData.id || (modelData.type === "command" && modelData.action.startsWith("gtk-launch "))
          readonly property string originalChord: isCustom ? "" : (root.store.defaultChords[modelData.id] || "")

          HoverHandler { id: rowHover }
          Rectangle {
            anchors.fill: parent
            radius: Style.iRadiusM
            color: rowHover.hovered ? HydraColor.mSurfaceContainerHigh : HydraColor.mSurfaceContainerLow
            Behavior on color {
              enabled: !HydraColor.isTransitioning
              ColorAnimation { duration: rowHover.hovered ? Style.hoverEnterDuration : Style.hoverLeaveDuration }
            }
          }
          ColumnLayout {
            id: rowContent
            anchors.fill: parent
            anchors.margins: Style.marginM
            spacing: Style.marginS

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.marginM
            ColumnLayout {
              Layout.fillWidth: true
              NText {
                Layout.fillWidth: true
                text: root.displayLabel(rowItem.modelData)
                font.weight: Font.DemiBold
                color: HydraColor.mOnSurface
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }
              NText {
                text: root.displayCategory(rowItem.modelData.category) + " · " + rowItem.modelData.action
                color: HydraColor.mOnSurfaceVariant
                font.pointSize: Style.fontSizeS
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
                Layout.fillWidth: true
              }
              NText {
                visible: !rowItem.isCustom && rowItem.modelData.chord !== rowItem.originalChord
                text: I18n.tr("panels.umbriel.keybind-default-prefix", {
                                "chord": rowItem.originalChord
                              })
                color: HydraColor.mOnSurfaceVariant
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }
              NText {
                visible: rowItem.extras !== ""
                Layout.fillWidth: true
                text: rowItem.extras
                color: HydraColor.mOnSurfaceVariant
                font.pointSize: Style.fontSizeS
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }
              NText {
                visible: rowItem.issue !== ""
                Layout.fillWidth: true
                text: rowItem.issue
                color: HydraColor.mError
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }
            }
            NText {
              visible: root.externallyOwned
              text: rowItem.modelData.chord || "—"
              color: HydraColor.mOnSurface
              font.weight: Font.DemiBold
              Layout.alignment: Qt.AlignVCenter
              wrapMode: Text.NoWrap
              elide: Text.ElideNone
            }
            NButton {
              visible: !root.externallyOwned
              text: rowItem.modelData.chord || I18n.tr("panels.umbriel.keybind-record")
              backgroundColor: HydraColor.mSurfaceContainerHighest
              textColor: HydraColor.mOnSurface
              hoverColor: HydraColor.mSecondaryContainer
              textHoverColor: HydraColor.mOnSecondaryContainer
              buttonRadius: Style.iRadiusL
              enabled: !root.store.busy
              onClicked: root.startRecord(rowItem.modelData.id)
            }
            NIconButton {
              visible: !root.externallyOwned
              icon: rowItem.isCustom ? "trash" : "restore"
              tooltipText: rowItem.isCustom ? I18n.tr("panels.umbriel.keybind-remove-custom") : I18n.tr("panels.umbriel.keybind-restore-original")
              enabled: !root.store.busy
              onClicked: {
                if (rowItem.isCustom)
                  root.store.removeCustom(rowItem.customIndex);
                else
                  root.store.restoreBind(rowItem.modelData.id);
              }
            }
            NIconButton {
              visible: !root.externallyOwned
              icon: "settings"
              tooltipText: I18n.tr("panels.umbriel.keybind-edit-advanced")
              enabled: !root.store.busy
              onClicked: root.advancedId = root.advancedId === rowItem.modelData.id ? "" : rowItem.modelData.id
            }
          }

          Loader {
            id: editorLoader
            Layout.fillWidth: true
            active: root.advancedId === rowItem.modelData.id && !root.externallyOwned
            visible: active
            sourceComponent: advancedEditor
            onLoaded: {
              if (item)
                item.rowData = Qt.binding(() => rowItem.modelData);
            }
          }
          }
        }
      }
  }

  Component {
    id: advancedEditor
    ColumnLayout {
      id: editorRoot
      property var rowData: ({ id: "", category: "", chord: "", type: "", action: "", release: "", submap: "" })
      readonly property bool isCustom: root.isCustomRow(rowData)
      readonly property bool appMode: root.appPickerId === rowData.id || (rowData.type === "command" && rowData.action.startsWith("gtk-launch "))
      readonly property bool isSubmapAction: rowData.type === "umbriel" && /^submap(?:\s|$)/.test(String(rowData.action || ""))
      readonly property var submapChoices: root.knownSubmaps(rowData)
      readonly property var compactBlockers: root.store.compactBlockers(rowData)
      readonly property bool compactBlocked: compactBlockers.length > 0
      Layout.fillWidth: true
      spacing: Style.marginS

      NTextInput {
        visible: editorRoot.isCustom
        Layout.fillWidth: true
        label: I18n.tr("panels.umbriel.keybind-description-label")
        text: editorRoot.isCustom ? (editorRoot.rowData.label || "") : root.displayLabel(editorRoot.rowData)
        readOnly: !editorRoot.isCustom
        onEditingFinished: root.store.editBind(editorRoot.rowData.id, "label", text.trim())
      }
      NTextInput {
        Layout.fillWidth: true
        label: I18n.tr("panels.umbriel.keybind-chord-label")
        text: editorRoot.rowData.chord || ""
        onEditingFinished: root.store.editBind(editorRoot.rowData.id, "chord", Chords.normalize(text) || text.trim())
      }
      NComboBox {
        Layout.fillWidth: true
        label: I18n.tr("panels.umbriel.keybind-type-label")
        model: [
          {
            key: "umbriel",
            name: I18n.tr("panels.umbriel.keybind-type-umbriel")
          },
          {
            key: "hydra",
            name: I18n.tr("panels.umbriel.keybind-type-hydra")
          },
          {
            key: "app",
            name: I18n.tr("panels.umbriel.keybind-type-app")
          },
          {
            key: "command",
            name: I18n.tr("panels.umbriel.keybind-type-command")
          }
        ]
        currentKey: editorRoot.appMode ? "app" : editorRoot.rowData.type
        onSelected: key => {
                      root.appPickerId = key === "app" ? editorRoot.rowData.id : "";
                      root.store.editBind(editorRoot.rowData.id, "type", key === "app" ? "command" : key);
                      root.store.editBind(editorRoot.rowData.id, "action", "");
                    }
      }
      NComboBox {
        visible: editorRoot.rowData.type === "hydra"
        Layout.fillWidth: true
        label: I18n.tr("panels.umbriel.keybind-hydra-function-label")
        model: Object.keys(root.store.ipc).reduce((all, target) => all.concat(root.store.ipc[target].map(fn => ({
                                                                                                                  key: target + " " + fn,
                                                                                                                  name: target + " · " + fn
                                                                                                                }))), [])
        currentKey: editorRoot.rowData.action
        onSelected: key => root.store.editBind(editorRoot.rowData.id, "action", key)
      }
      UmbrielActionPicker {
        visible: editorRoot.rowData.type === "umbriel"
        action: editorRoot.rowData.action
        onSelected: action => root.store.editBind(editorRoot.rowData.id, "action", action)
      }
      UmbrielAppPicker {
        visible: editorRoot.appMode
        command: editorRoot.rowData.action
        onSelected: command => root.store.editBind(editorRoot.rowData.id, "action", command)
      }
      NTextInput {
        visible: editorRoot.rowData.type === "command" && !editorRoot.appMode
        Layout.fillWidth: true
        label: I18n.tr("panels.umbriel.keybind-command-label")
        text: editorRoot.rowData.action || ""
        onEditingFinished: root.store.editBind(editorRoot.rowData.id, "action", text.trim())
      }
      NText {
        visible: editorRoot.isSubmapAction
        Layout.fillWidth: true
        text: I18n.tr("panels.umbriel.keybind-release-submap.action-submap-note")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.marginS

        UmbrielActionPicker {
          label: I18n.tr("panels.umbriel.keybind-release-submap.release-label")
          action: editorRoot.rowData.release || ""
          onSelected: action => root.store.editBind(editorRoot.rowData.id, "release", action)
        }
        NText {
          Layout.fillWidth: true
          text: I18n.tr("panels.umbriel.keybind-release-submap.release-description")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
        NButton {
          visible: (editorRoot.rowData.release || "") !== ""
          text: I18n.tr("panels.umbriel.keybind-release-submap.release-clear")
          icon: "x"
          fontSize: Style.fontSizeS
          iconSize: Style.fontSizeM
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mOnSurface
          hoverColor: HydraColor.mSecondaryContainer
          textHoverColor: HydraColor.mOnSecondaryContainer
          onClicked: root.store.editBind(editorRoot.rowData.id, "release", "")
        }
      }
      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.marginS

        NTextInput {
          id: bindingSubmapInput
          Layout.fillWidth: true
          showClearButton: false
          label: I18n.tr("panels.umbriel.keybind-release-submap.binding-submap-label")
          description: I18n.tr("panels.umbriel.keybind-release-submap.binding-submap-description")
          placeholderText: I18n.tr("panels.umbriel.keybind-release-submap.binding-submap-placeholder")
          text: editorRoot.rowData.submap || ""
          onEditingFinished: root.store.editBind(editorRoot.rowData.id, "submap", text.trim())
        }
        NButton {
          visible: (editorRoot.rowData.submap || "") !== ""
          text: I18n.tr("panels.umbriel.keybind-release-submap.binding-submap-clear")
          icon: "x"
          fontSize: Style.fontSizeS
          iconSize: Style.fontSizeM
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mOnSurface
          hoverColor: HydraColor.mSecondaryContainer
          textHoverColor: HydraColor.mOnSecondaryContainer
          onClicked: {
            bindingSubmapInput.text = "";
            root.store.editBind(editorRoot.rowData.id, "submap", "");
          }
        }
        ColumnLayout {
          Layout.fillWidth: true
          visible: editorRoot.submapChoices.length > 0
          spacing: Style.marginXS

          NText {
            Layout.fillWidth: true
            text: I18n.tr("panels.umbriel.keybind-release-submap.binding-submap-known")
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }
          Flow {
            Layout.fillWidth: true
            spacing: Style.marginS

            Repeater {
              model: editorRoot.submapChoices

              delegate: NButton {
                required property string modelData
                text: modelData
                fontSize: Style.fontSizeS
                iconSize: Style.fontSizeM
                backgroundColor: modelData === (editorRoot.rowData.submap || "") ? HydraColor.mSecondaryContainer : HydraColor.mSurfaceContainerHigh
                textColor: modelData === (editorRoot.rowData.submap || "") ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurface
                hoverColor: HydraColor.mSecondaryContainer
                textHoverColor: HydraColor.mOnSecondaryContainer
                onClicked: {
                  bindingSubmapInput.text = modelData;
                  root.store.editBind(editorRoot.rowData.id, "submap", modelData);
                }
              }
            }
          }
        }
      }
      RowLayout {
        Layout.fillWidth: true
        NCheckbox {
          Layout.fillWidth: true
          label: I18n.tr("panels.umbriel.keybind-repeat-label")
          checked: editorRoot.rowData.repeat || false
          onToggled: checked => root.store.editBind(editorRoot.rowData.id, "repeat", checked)
        }
        NCheckbox {
          Layout.fillWidth: true
          label: I18n.tr("panels.umbriel.keybind-locked-label")
          checked: editorRoot.rowData.allow_when_locked || false
          onToggled: checked => root.store.editBind(editorRoot.rowData.id, "allow_when_locked", checked)
        }
        NCheckbox {
          Layout.fillWidth: true
          label: I18n.tr("panels.umbriel.keybind-inhibited-label")
          checked: editorRoot.rowData.allow_when_inhibited || false
          onToggled: checked => root.store.editBind(editorRoot.rowData.id, "allow_when_inhibited", checked)
        }
      }
      NTextInput {
        Layout.preferredWidth: 220
        label: I18n.tr("panels.umbriel.keybind-cooldown-label")
        text: String(editorRoot.rowData.cooldown_ms || 0)
        onEditingFinished: root.store.editBind(editorRoot.rowData.id, "cooldown_ms", Number(text))
      }
      NToggle {
        Layout.fillWidth: true
        label: I18n.tr("panels.umbriel.keybind-form.label")
        description: I18n.tr("panels.umbriel.keybind-form.description")
        checked: editorRoot.rowData.compact === true
        enabled: !root.store.busy
        onToggled: checked => root.store.editBind(editorRoot.rowData.id, "compact", checked)
      }
      UmbrielGeneralNote {
        Layout.fillWidth: true
        visible: editorRoot.compactBlocked
        icon: "info-circle"
        text: editorRoot.compactBlocked
          ? I18n.tr("panels.umbriel.keybind-form.blocked-note", {
                      "options": root.store.compactBlockerText(editorRoot.rowData)
                    })
          : ""
      }
    }
  }

  Popup {
    id: recorderPopup
    anchors.centerIn: Overlay.overlay
    width: Overlay.overlay ? Math.min(500, Overlay.overlay.width - Style.marginXL * 2) : 500
    height: 250
    modal: true
    focus: true
    closePolicy: Popup.NoAutoClose
    visible: root.recording
    onOpened: capture.forceActiveFocus()
    background: NMaterialSurface {
      color: HydraColor.mSurface
      radius: Style.radiusL
      border.color: HydraColor.mPrimary
      border.width: 1
    }
    Item {
      id: capture
      anchors.fill: parent
      focus: true
      Keys.onPressed: event => {
                        event.accepted = true;
                        if (event.key === Qt.Key_Escape) {
                          root.stopRecord("");
                          return;
                        }
                        if (!inhibitor.active)
                        return;
                        const chord = Chords.fromEvent(event);
                        if (chord)
                        root.stopRecord(chord);
                        else
                        root.forming = I18n.tr("panels.umbriel.keybind-record-mod-hint");
                      }
      ColumnLayout {
        anchors.centerIn: parent
        spacing: Style.marginL
        NText {
          text: inhibitor.active ? I18n.tr("panels.umbriel.keybind-record-title-active") : I18n.tr("panels.umbriel.keybind-record-title-waiting")
          font.pointSize: Style.fontSizeXL
        }
        NText {
          text: root.forming
          color: HydraColor.mOnSurfaceVariant
        }
        NText {
          text: I18n.tr("panels.umbriel.keybind-record-footer")
          color: HydraColor.mOnSurfaceVariant
        }
        NButton {
          text: I18n.tr("panels.umbriel.keybind-cancel")
          outlined: true
          onClicked: root.stopRecord("")
        }
      }
    }
  }
}
