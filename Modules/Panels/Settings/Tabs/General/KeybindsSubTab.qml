import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets

ColumnLayout {
  id: root
  spacing: Style.marginL
  width: parent.width

  Component.onCompleted: {
    if (typeof CompositorService !== "undefined" && CompositorService.isUmbriel && typeof ShortcutStudioStore !== "undefined" && !ShortcutStudioStore.loaded && !ShortcutStudioStore.busy)
      ShortcutStudioStore.refresh();
  }

  function _assign(name, keybinds) {
    if (!keybinds || keybinds.length === undefined)
      return;
    const next = [];
    for (let i = 0; i < keybinds.length && next.length < 2; ++i) {
      const value = keybinds[i];
      const chord = value === undefined || value === null ? "" : String(value).trim();
      if (chord !== "" && next.indexOf(chord) === -1)
        next.push(chord);
    }
    if (next.length === 0)
      return;
    Settings.data.general.keybinds[name] = next;
  }

  // Keybinds section
  NLabel {
    label: I18n.tr("panels.general.keybinds-title")
    description: I18n.tr("panels.general.keybinds-description")
    Layout.fillWidth: true
  }

  NSettingsSection {
    title: I18n.tr("settings.content.input")
    icon: "arrows-move"
    NKeybindRecorder {
      Layout.fillWidth: true
      label: I18n.tr("panels.general.keybinds-up")
      currentKeybinds: Settings.data.general.keybinds.keyUp
      defaultKeybind: "Up"
      settingsPath: "general.keybinds.keyUp"
      onKeybindsChanged: newKeybinds => root._assign("keyUp", newKeybinds)
    }

    NKeybindRecorder {
      Layout.fillWidth: true
      label: I18n.tr("panels.general.keybinds-down")
      currentKeybinds: Settings.data.general.keybinds.keyDown
      defaultKeybind: "Down"
      settingsPath: "general.keybinds.keyDown"
      onKeybindsChanged: newKeybinds => root._assign("keyDown", newKeybinds)
    }

    NKeybindRecorder {
      Layout.fillWidth: true
      label: I18n.tr("panels.general.keybinds-left")
      currentKeybinds: Settings.data.general.keybinds.keyLeft
      defaultKeybind: "Left"
      settingsPath: "general.keybinds.keyLeft"
      onKeybindsChanged: newKeybinds => root._assign("keyLeft", newKeybinds)
    }

    NKeybindRecorder {
      Layout.fillWidth: true
      label: I18n.tr("panels.general.keybinds-right")
      currentKeybinds: Settings.data.general.keybinds.keyRight
      defaultKeybind: "Right"
      settingsPath: "general.keybinds.keyRight"
      onKeybindsChanged: newKeybinds => root._assign("keyRight", newKeybinds)
    }
  }
  NSettingsSection {
    title: I18n.tr("settings.content.commands")
    icon: "keyboard"
    NKeybindRecorder {
      Layout.fillWidth: true
      label: I18n.tr("panels.general.keybinds-enter")
      currentKeybinds: Settings.data.general.keybinds.keyEnter
      defaultKeybind: "Return"
      settingsPath: "general.keybinds.keyEnter"
      onKeybindsChanged: newKeybinds => root._assign("keyEnter", newKeybinds)
    }

    NKeybindRecorder {
      Layout.fillWidth: true
      label: I18n.tr("panels.general.keybinds-escape")
      currentKeybinds: Settings.data.general.keybinds.keyEscape
      defaultKeybind: "Esc"
      settingsPath: "general.keybinds.keyEscape"
      onKeybindsChanged: newKeybinds => root._assign("keyEscape", newKeybinds)
    }

    NKeybindRecorder {
      Layout.fillWidth: true
      label: I18n.tr("panels.general.keybinds-remove")
      currentKeybinds: Settings.data.general.keybinds.keyRemove
      defaultKeybind: "Del"
      settingsPath: "general.keybinds.keyRemove"
      onKeybindsChanged: newKeybinds => root._assign("keyRemove", newKeybinds)
    }
  }
}
