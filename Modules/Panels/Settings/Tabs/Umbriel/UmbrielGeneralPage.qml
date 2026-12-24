pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Services.UI
import qs.Widgets
import "UmbrielFieldSchema.js" as Schema

// Native Umbriel Studio page for compositor-wide behavior, Xwayland, DRM
// filters, environment variables, session/lid commands, and includes.
UmbrielStudioPage {
  id: page

  ownershipPaths: ["general", "events", "drm", "environment", "include"]

  property bool advancedOpen: false

  readonly property var draft: store.draft || ({})
  readonly property bool editable: store.loaded && !store.busy
  readonly property string autostartOwner: page.pathOwner("general.autostart")
  readonly property bool autostartMasterOwned: page.pathOwned("general.autostart")
    && (page.autostartOwner === "config.toml: general.autostart"
        || page.autostartOwner.startsWith("config.toml, "))
  readonly property bool xwaylandEnabled: {
    const found = Schema.ownValue(page.draft, "general.xwayland");
    if (found.present)
      return found.value === true;
    return page.schemaDefault("general.xwayland", true) === true;
  }
  readonly property int advancedCount: {
    const paths = [
      "general.autostart",
      "general.nvidia_sync_workaround",
      "events.lid_close",
      "events.lid_open",
      "drm.ignored_devices",
      "drm.ignored_pci_addresses"
    ];
    const options = page.store.options || [];
    let count = 0;
    let environmentSeen = false;
    for (let i = 0; i < options.length; ++i) {
      const option = options[i];
      if (!option || typeof option.path !== "string")
        continue;
      if (paths.indexOf(option.path) !== -1) {
        count++;
      } else if (option.path.indexOf("environment") === 0) {
        if (!environmentSeen) {
          environmentSeen = true;
          count++;
        }
      }
    }
    return count > 0 ? count : 7;
  }

  function isObject(value) {
    return value !== null && typeof value === "object" && !Array.isArray(value);
  }

  function table(name) {
    const value = page.draft ? page.draft[name] : undefined;
    return page.isObject(value) ? value : ({});
  }

  function generalObject() {
    return page.table("general");
  }

  function schemaDefault(path, fallback) {
    const options = page.store.options || [];
    for (let i = 0; i < options.length; ++i) {
      const option = options[i];
      if (option && option.path === path && option.default !== undefined)
        return option.default;
    }
    return fallback;
  }

  function setPath(path, value) {
    page.store.set(path, value);
  }

  function pathOwner(path) {
    const target = String(path || "");
    if (target === "" || !page.store)
      return "";
    if (typeof page.store.isOwned === "function" && page.store.isOwned(target)) {
      const label = typeof page.store.ownerOf === "function" ? page.store.ownerOf(target) : "";
      return label || I18n.tr("studioFields.ui.externallyManaged");
    }
    let current = target;
    while (current.indexOf(".") > 0) {
      current = current.slice(0, current.lastIndexOf("."));
      if (typeof page.store.isOwned === "function" && page.store.isOwned(current)) {
        const parent = typeof page.store.ownerOf === "function" ? page.store.ownerOf(current) : "";
        return parent || I18n.tr("studioFields.ui.externallyManaged");
      }
    }
    if (typeof page.store.ownersFor === "function") {
      const owners = page.store.ownersFor([target]);
      if (owners.length > 0)
        return owners.join(", ");
    }
    return "";
  }

  function pathOwned(path) {
    return page.pathOwner(path) !== "";
  }

  function _isGeneralAdvancedSearchKey(key) {
    const value = String(key || "");
    if (value.indexOf("panels.umbriel.includes.") === 0)
      return true;
    const advancedKeys = [
      "panels.umbriel.general.compatibility-title",
      "panels.umbriel.general.commands-title",
      "panels.umbriel.general.drm-title",
      "panels.umbriel.general.environment-title",
      "studioFields.labels.autostart",
      "studioFields.labels.lid_close",
      "studioFields.labels.lid_open",
      "studioFields.labels.ignored_devices",
      "studioFields.labels.ignored_pci_addresses"
    ];
    return advancedKeys.indexOf(value) !== -1;
  }

  function _applyGeneralSearchReveal() {
    if (page.advancedOpen)
      return;
    if (page._isGeneralAdvancedSearchKey(SettingsSearchService.studioRevealKey))
      page.advancedOpen = true;
  }

  Connections {
    target: SettingsSearchService

    function onStudioRevealKeyChanged() {
      page._applyGeneralSearchReveal();
    }

    function onStudioIndexRevisionChanged() {
      page._applyGeneralSearchReveal();
    }
  }

  Timer {
    interval: 0
    running: true
    repeat: false
    onTriggered: page._applyGeneralSearchReveal()
  }

  UmbrielGeneralNote {
    Layout.fillWidth: true
    icon: "info-circle"
    text: I18n.tr("panels.umbriel.general.restart-note")
  }

  NSettingsSection {
    Layout.fillWidth: true
    title: I18n.tr("panels.umbriel.general.behavior-title")
    description: I18n.tr("panels.umbriel.general.behavior-description")
    icon: "adjustments-horizontal"

    UmbrielStudioFields {
      Layout.fillWidth: true
      path: "general"
      values: page.generalObject()
      exclude: [
        "autostart",
        "nvidia_sync_workaround",
        "xwayland",
        "xwayland_native_resolution",
        "xwayland_primary_output",
        "xwayland_xsettings"
      ]
      onEdited: (key, value) => page.setPath("general." + key, value)
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    title: I18n.tr("panels.umbriel.general.xwayland-title")
    description: I18n.tr("panels.umbriel.general.xwayland-description")
    icon: "device-desktop"

    UmbrielStudioFields {
      Layout.fillWidth: true
      path: "general"
      values: page.generalObject()
      exclude: [
        "attach_modal_dialogs",
        "focus_on_activate",
        "honor_restored_maximize",
        "mod_key",
        "show_cheatsheet",
        "autostart",
        "nvidia_sync_workaround",
        "xwayland_native_resolution",
        "xwayland_primary_output",
        "xwayland_xsettings"
      ]
      onEdited: (key, value) => page.setPath("general." + key, value)
    }

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginM
      enabled: page.xwaylandEnabled
      opacity: page.xwaylandEnabled ? 1 : Style.opacityHeavy

      UmbrielStudioFields {
        Layout.fillWidth: true
        path: "general"
        values: page.generalObject()
        exclude: [
          "attach_modal_dialogs",
          "focus_on_activate",
          "honor_restored_maximize",
          "mod_key",
          "show_cheatsheet",
          "autostart",
          "nvidia_sync_workaround",
          "xwayland"
        ]
        onEdited: (key, value) => page.setPath("general." + key, value)
      }
    }

    UmbrielGeneralNote {
      Layout.fillWidth: true
      visible: !page.xwaylandEnabled
      warning: true
      icon: "alert-triangle"
      text: I18n.tr("panels.umbriel.general.xwayland-disabled-note")
    }
  }

  Item {
    Layout.fillWidth: true
    implicitHeight: advancedToggle.implicitHeight

    NButton {
      id: advancedToggle
      outlined: true
      icon: page.advancedOpen ? "chevron-up" : "chevron-down"
      text: page.advancedOpen
        ? I18n.tr("panels.umbriel.general.hide-advanced")
        : I18n.tr("panels.umbriel.general.show-advanced", { "count": String(page.advancedCount) })
      Accessible.expanded: page.advancedOpen
      onClicked: page.advancedOpen = !page.advancedOpen
    }
  }

  Loader {
    id: advancedLoader
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    active: page.advancedOpen
    sourceComponent: advancedContent
  }

  Component {
    id: advancedContent
    ColumnLayout {
      id: advancedColumn
      width: advancedLoader.width
      spacing: Style.marginL

      NSettingsSection {
        Layout.fillWidth: true
        title: I18n.tr("panels.umbriel.general.compatibility-title")
        description: I18n.tr("panels.umbriel.general.compatibility-description")
        icon: "cpu"

        UmbrielStudioFields {
          Layout.fillWidth: true
          path: "general"
          values: page.generalObject()
          exclude: [
            "attach_modal_dialogs",
            "focus_on_activate",
            "honor_restored_maximize",
            "mod_key",
            "show_cheatsheet",
            "autostart",
            "xwayland",
            "xwayland_native_resolution",
            "xwayland_primary_output",
            "xwayland_xsettings"
          ]
          onEdited: (key, value) => page.setPath("general." + key, value)
        }

        UmbrielGeneralNote {
          Layout.fillWidth: true
          warning: true
          icon: "alert-triangle"
          text: I18n.tr("panels.umbriel.general.compatibility-warning")
        }
      }

      NSettingsSection {
        Layout.fillWidth: true
        title: I18n.tr("panels.umbriel.general.commands-title")
        description: I18n.tr("panels.umbriel.general.commands-description")
        icon: "terminal"

        UmbrielGeneralNote {
          Layout.fillWidth: true
          warning: true
          icon: "alert-triangle"
          text: I18n.tr("panels.umbriel.general.commands-warning")
        }

        UmbrielGeneralListField {
          Layout.fillWidth: true
          visible: !page.autostartMasterOwned
          label: I18n.tr("studioFields.labels.autostart")
          description: I18n.tr("studioFields.descriptions.autostart")
          format: "command"
          placeholder: I18n.tr("panels.umbriel.general.autostart-placeholder")
          addText: I18n.tr("panels.umbriel.general.autostart-add")
          emptyText: I18n.tr("panels.umbriel.general.autostart-empty")
          explicitValue: Schema.valueAt(page.draft, "general.autostart")
          hasValue: Schema.ownValue(page.draft, "general.autostart").present
          fallback: page.schemaDefault("general.autostart", [])
          owned: page.pathOwned("general.autostart")
          owner: page.pathOwner("general.autostart")
          editable: page.editable
          onEdited: value => page.setPath("general.autostart", value)
        }

        Loader {
          id: autostartEditorLoader
          Layout.fillWidth: true
          active: page.autostartMasterOwned
          visible: active
          sourceComponent: Component {
            UmbrielGeneralAutostartField {
              width: autostartEditorLoader.width
              label: I18n.tr("studioFields.labels.autostart")
              description: I18n.tr("studioFields.descriptions.autostart")
              placeholder: I18n.tr("panels.umbriel.general.autostart-placeholder")
              addText: I18n.tr("panels.umbriel.general.autostart-add")
            }
          }
        }

        UmbrielGeneralCommandField {
          Layout.fillWidth: true
          label: I18n.tr("studioFields.labels.lid_close")
          description: I18n.tr("studioFields.descriptions.lid_close")
          placeholder: I18n.tr("panels.umbriel.general.lid-placeholder")
          explicitValue: Schema.valueAt(page.draft, "events.lid_close")
          hasValue: Schema.ownValue(page.draft, "events.lid_close").present
          fallback: page.schemaDefault("events.lid_close", "")
          owned: page.pathOwned("events.lid_close")
          owner: page.pathOwner("events.lid_close")
          editable: page.editable
          onEdited: value => page.setPath("events.lid_close", value)
        }

        UmbrielGeneralCommandField {
          Layout.fillWidth: true
          label: I18n.tr("studioFields.labels.lid_open")
          description: I18n.tr("studioFields.descriptions.lid_open")
          placeholder: I18n.tr("panels.umbriel.general.lid-placeholder")
          explicitValue: Schema.valueAt(page.draft, "events.lid_open")
          hasValue: Schema.ownValue(page.draft, "events.lid_open").present
          fallback: page.schemaDefault("events.lid_open", "")
          owned: page.pathOwned("events.lid_open")
          owner: page.pathOwner("events.lid_open")
          editable: page.editable
          onEdited: value => page.setPath("events.lid_open", value)
        }
      }

      NSettingsSection {
        Layout.fillWidth: true
        title: I18n.tr("panels.umbriel.general.drm-title")
        description: I18n.tr("panels.umbriel.general.drm-description")
        icon: "device-desktop"

        UmbrielGeneralNote {
          Layout.fillWidth: true
          warning: true
          icon: "alert-triangle"
          text: I18n.tr("panels.umbriel.general.drm-warning")
        }

        UmbrielGeneralListField {
          Layout.fillWidth: true
          label: I18n.tr("studioFields.labels.ignored_devices")
          description: I18n.tr("studioFields.descriptions.ignored_devices")
          format: "path"
          placeholder: I18n.tr("panels.umbriel.general.drm-devices-placeholder")
          addText: I18n.tr("panels.umbriel.general.drm-devices-add")
          emptyText: I18n.tr("panels.umbriel.general.drm-devices-empty")
          explicitValue: Schema.valueAt(page.draft, "drm.ignored_devices")
          hasValue: Schema.ownValue(page.draft, "drm.ignored_devices").present
          fallback: page.schemaDefault("drm.ignored_devices", [])
          owned: page.pathOwned("drm.ignored_devices")
          owner: page.pathOwner("drm.ignored_devices")
          editable: page.editable
          onEdited: value => page.setPath("drm.ignored_devices", value)
        }

        UmbrielGeneralListField {
          Layout.fillWidth: true
          label: I18n.tr("studioFields.labels.ignored_pci_addresses")
          description: I18n.tr("studioFields.descriptions.ignored_pci_addresses")
          format: "pci"
          placeholder: I18n.tr("panels.umbriel.general.drm-pci-placeholder")
          addText: I18n.tr("panels.umbriel.general.drm-pci-add")
          emptyText: I18n.tr("panels.umbriel.general.drm-pci-empty")
          explicitValue: Schema.valueAt(page.draft, "drm.ignored_pci_addresses")
          hasValue: Schema.ownValue(page.draft, "drm.ignored_pci_addresses").present
          fallback: page.schemaDefault("drm.ignored_pci_addresses", [])
          owned: page.pathOwned("drm.ignored_pci_addresses")
          owner: page.pathOwner("drm.ignored_pci_addresses")
          editable: page.editable
          onEdited: value => page.setPath("drm.ignored_pci_addresses", value)
        }
      }

      NSettingsSection {
        Layout.fillWidth: true
        title: I18n.tr("panels.umbriel.general.environment-title")
        description: I18n.tr("panels.umbriel.general.environment-description")
        icon: "code"

        UmbrielGeneralNote {
          Layout.fillWidth: true
          warning: true
          icon: "alert-triangle"
          text: I18n.tr("panels.umbriel.general.environment-warning")
        }

        UmbrielGeneralEnvironment {
          Layout.fillWidth: true
          path: "environment"
          editable: page.editable
        }
      }

      UmbrielIncludesCard {
        Layout.fillWidth: true
      }
    }
  }
}
