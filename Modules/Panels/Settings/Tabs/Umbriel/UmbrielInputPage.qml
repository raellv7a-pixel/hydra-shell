pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets

UmbrielStudioPage {
  id: page
  // Device partitions: keyboard (XKB layout), mouse (mouse + scrolling),
  // touchpad (touchpad + 3/4-finger gestures), cursor (cursor + pointer,
  // windows and clipboard), special (tablet + touchscreen + device overrides).
  property string device: "keyboard"
  signal focusRequested()
  readonly property var deviceOwnershipPaths: {
    switch (page.device) {
    case "keyboard":
      return ["input.keyboard"];
    case "mouse":
      return ["input.mouse"];
    case "touchpad":
      return ["input.touchpad"];
    case "cursor": {
      const paths = ["input.cursor"];
      const excluded = ["focus", "keyboard", "mouse", "touchpad", "tablet", "touch", "cursor", "device"];
      for (const option of page.store.options || []) {
        const path = option && typeof option.path === "string" ? String(option.path) : "";
        if (!path.startsWith("input."))
          continue;
        const top = path.slice("input.".length).split(".")[0].replace(/\[\]$/, "");
        if (top === "" || excluded.indexOf(top) !== -1)
          continue;
        const prefix = "input." + top;
        if (paths.indexOf(prefix) === -1)
          paths.push(prefix);
      }
      return paths;
    }
    case "special":
      return ["input.tablet", "input.touch", "input.device"];
    default:
      return [];
    }
  }
  ownershipPaths: page.deviceOwnershipPaths

  readonly property var draft: store.draft || ({})
  readonly property bool editable: store.loaded && !store.busy

  function inputTable(name) {
    const input = page.draft.input;
    const table = input ? input[name] : undefined;
    return table && typeof table === "object" && !Array.isArray(table) ? table : ({});
  }

  function inputObject() {
    const input = page.draft.input;
    return input && typeof input === "object" && !Array.isArray(input) ? input : ({});
  }

  function isOwned(path) {
    if (typeof page.store.isOwned === "function" && page.store.isOwned(path))
      return true;
    return typeof page.store.ownersFor === "function" && page.store.ownersFor([path]).length > 0;
  }

  function setPath(path, value) {
    page.store.set(path, value);
  }

  NSettingsSection {
    Layout.fillWidth: true
    visible: page.device === "keyboard"
    title: I18n.tr("studioFields.ui.input.keyboardTitle")
    description: I18n.tr("studioFields.ui.input.keyboardDescription")
    icon: "keyboard"

    Loader {
      Layout.fillWidth: true
      active: page.device === "keyboard"
      sourceComponent: keyboardContent
    }
  }

  Component {
    id: keyboardContent
    ColumnLayout {
      width: parent ? parent.width : implicitWidth
      spacing: Style.marginL

      UmbrielGeneralNote {
        Layout.fillWidth: true
        icon: "info-circle"
        text: I18n.tr("panels.umbriel.inputPeripherals.scopeKeyboard", {
          "page": I18n.tr("settings.sidebar.special")
        })
      }

      UmbrielFieldKeyboard {
        Layout.fillWidth: true
        values: page.inputTable("keyboard")
        editable: page.editable
        owned: page.isOwned("input.keyboard")
        onChanged: (field, value) => page.setPath("input.keyboard." + field, value)
      }

      UmbrielStudioFields {
        Layout.fillWidth: true
        path: "input.keyboard"
        values: page.inputTable("keyboard")
        exclude: ["layout", "variant", "model", "options"]
        onEdited: (key, value) => page.setPath("input.keyboard." + key, value)
      }
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    visible: page.device === "mouse"
    title: I18n.tr("studioFields.ui.input.mouseTitle")
    description: I18n.tr("studioFields.ui.input.mouseDescription")
    icon: "mouse"

    Loader {
      Layout.fillWidth: true
      active: page.device === "mouse"
      sourceComponent: mouseContent
    }
  }

  Component {
    id: mouseContent
    ColumnLayout {
      width: parent ? parent.width : implicitWidth
      spacing: Style.marginL

      UmbrielGeneralNote {
        Layout.fillWidth: true
        icon: "info-circle"
        text: I18n.tr("panels.umbriel.inputPeripherals.scopeMouse", {
          "page": I18n.tr("settings.sidebar.special")
        })
      }

      UmbrielStudioFields {
        Layout.fillWidth: true
        path: "input.mouse"
        values: page.inputTable("mouse")
        exclude: ["scroll_factor", "scroll_factor.horizontal", "scroll_factor.vertical"]
        onEdited: (key, value) => page.setPath("input.mouse." + key, value)
      }

      UmbrielFieldScrollFactor {
        Layout.fillWidth: true
        value: page.inputTable("mouse").scroll_factor
        editable: page.editable
        owned: page.isOwned("input.mouse")
        descriptionText: I18n.tr("studioFields.ui.input.mouseScrollFactorDescription")
        onEdited: value => page.setPath("input.mouse.scroll_factor", value)
      }

      NButton {
        Layout.fillWidth: true
        outlined: true
        icon: "focus-2"
        text: I18n.tr("settings.sidebar.open-focus")
        onClicked: page.focusRequested()
      }
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    visible: page.device === "touchpad"
    title: I18n.tr("studioFields.ui.input.touchpadTitle")
    description: I18n.tr("studioFields.ui.input.touchpadDescription")
    icon: "hand-finger"

    Loader {
      Layout.fillWidth: true
      active: page.device === "touchpad"
      sourceComponent: touchpadContent
    }
  }

  Component {
    id: touchpadContent
    ColumnLayout {
      width: parent ? parent.width : implicitWidth
      spacing: Style.marginL

      UmbrielGeneralNote {
        Layout.fillWidth: true
        icon: "info-circle"
        text: I18n.tr("panels.umbriel.inputPeripherals.scopeTouchpad", {
          "page": I18n.tr("settings.sidebar.special")
        })
      }

      UmbrielStudioFields {
        Layout.fillWidth: true
        path: "input.touchpad"
        values: page.inputTable("touchpad")
        exclude: ["gestures", "gestures.three_finger", "gestures.four_finger",
          "scroll_factor", "scroll_factor.horizontal", "scroll_factor.vertical"]
        onEdited: (key, value) => page.setPath("input.touchpad." + key, value)
      }

      UmbrielFieldScrollFactor {
        Layout.fillWidth: true
        value: page.inputTable("touchpad").scroll_factor
        editable: page.editable
        owned: page.isOwned("input.touchpad")
        descriptionText: I18n.tr("studioFields.ui.input.touchpadScrollFactorDescription")
        onEdited: value => page.setPath("input.touchpad.scroll_factor", value)
      }

      UmbrielFieldGestureGrid {
        Layout.fillWidth: true
        gestures: page.inputTable("touchpad").gestures || ({})
        editable: page.editable
        owned: page.isOwned("input.touchpad")
        onChanged: (key, value) => page.setPath("input.touchpad.gestures." + key, value)
      }
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    visible: page.device === "special"
    title: I18n.tr("studioFields.ui.input.tabletTitle")
    description: I18n.tr("studioFields.ui.input.tabletDescription")
    icon: "device-tablet"

    Loader {
      Layout.fillWidth: true
      active: page.device === "special"
      sourceComponent: tabletContent
    }
  }

  Component {
    id: tabletContent
    ColumnLayout {
      width: parent ? parent.width : implicitWidth
      spacing: Style.marginL

      UmbrielStudioFields {
        Layout.fillWidth: true
        path: "input.tablet"
        values: page.inputTable("tablet")
        exclude: ["map_to_output"]
        onEdited: (key, value) => page.setPath("input.tablet." + key, value)
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.marginXXS
        enabled: page.editable && !page.isOwned("input.tablet")

        NLabel {
          Layout.fillWidth: true
          label: I18n.tr("studioFields.ui.input.tabletOutputLabel")
          description: I18n.tr("studioFields.ui.input.tabletOutputDescription")
        }

        UmbrielOutputPicker {
          Layout.fillWidth: true
          value: String(page.inputTable("tablet").map_to_output || "")
          onPicked: name => page.setPath("input.tablet.map_to_output", name === "" ? undefined : name)
        }
      }

      NText {
        Layout.fillWidth: true
        visible: page.isOwned("input.tablet")
        text: I18n.tr("studioFields.ui.externallyManaged")
        color: HydraColor.mError
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    visible: page.device === "special"
    title: I18n.tr("studioFields.ui.input.touchTitle")
    description: I18n.tr("studioFields.ui.input.touchDescription")
    icon: "hand-finger"

    Loader {
      Layout.fillWidth: true
      active: page.device === "special"
      sourceComponent: touchContent
    }
  }

  Component {
    id: touchContent
    ColumnLayout {
      width: parent ? parent.width : implicitWidth
      spacing: Style.marginL

      UmbrielStudioFields {
        Layout.fillWidth: true
        path: "input.touch"
        values: page.inputTable("touch")
        exclude: ["map_to_output"]
        onEdited: (key, value) => page.setPath("input.touch." + key, value)
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.marginXXS
        enabled: page.editable && !page.isOwned("input.touch")

        NLabel {
          Layout.fillWidth: true
          label: I18n.tr("studioFields.ui.input.touchOutputLabel")
          description: I18n.tr("studioFields.ui.input.touchOutputDescription")
        }

        UmbrielOutputPicker {
          Layout.fillWidth: true
          value: String(page.inputTable("touch").map_to_output || "")
          onPicked: name => page.setPath("input.touch.map_to_output", name === "" ? undefined : name)
        }
      }

      NText {
        Layout.fillWidth: true
        visible: page.isOwned("input.touch")
        text: I18n.tr("studioFields.ui.externallyManaged")
        color: HydraColor.mError
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    visible: page.device === "cursor"
    title: I18n.tr("studioFields.ui.input.cursorTitle")
    description: I18n.tr("studioFields.ui.input.cursorDescription")
    icon: "cursor-text"

    Loader {
      Layout.fillWidth: true
      active: page.device === "cursor"
      sourceComponent: cursorFieldsContent
    }
  }

  Component {
    id: cursorFieldsContent
    UmbrielStudioFields {
      width: parent ? parent.width : implicitWidth
      path: "input.cursor"
      values: page.inputTable("cursor")
      onEdited: (key, value) => page.setPath("input.cursor." + key, value)
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    visible: page.device === "cursor"
    title: I18n.tr("studioFields.ui.input.pointerTitle")
    description: I18n.tr("studioFields.ui.input.pointerDescription")
    icon: "window"

    Loader {
      Layout.fillWidth: true
      active: page.device === "cursor"
      sourceComponent: pointerFieldsContent
    }
  }

  Component {
    id: pointerFieldsContent
    UmbrielStudioFields {
      width: parent ? parent.width : implicitWidth
      path: "input"
      values: page.inputObject()
      exclude: ["focus", "keyboard", "mouse", "touchpad", "tablet", "touch", "cursor", "device"]
      onEdited: (key, value) => page.setPath("input." + key, value)
    }
  }

  Loader {
    Layout.fillWidth: true
    active: page.device === "special"
    sourceComponent: deviceSectionContent
  }

  Component {
    id: deviceSectionContent
    UmbrielFieldDeviceSection {
      width: parent ? parent.width : implicitWidth
      visible: page.device === "special"
    }
  }
}
