pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "UmbrielFieldSchema.js" as Schema

UmbrielStudioPage {
  id: page
  ownershipPaths: ["appearance", "colors", "effects"]

  readonly property var draft: store.draft || ({})
  readonly property bool editable: store.loaded && !store.busy
  readonly property var overrides: Schema.appearanceOverrides(page.draft)

  function tableFrom(object, name) {
    const table = object && object[name];
    return table && typeof table === "object" && !Array.isArray(table) ? table : ({});
  }

  function appearanceObject() {
    const table = page.draft.appearance;
    return table && typeof table === "object" && !Array.isArray(table) ? table : ({});
  }

  function appearanceTable(name) {
    return page.tableFrom(page.appearanceObject(), name);
  }

  function colorsObject() {
    const table = page.draft.colors;
    return table && typeof table === "object" && !Array.isArray(table) ? table : ({});
  }

  function colorsTable(name) {
    return page.tableFrom(page.colorsObject(), name);
  }

  function effectsObject() {
    const table = page.draft.effects;
    return table && typeof table === "object" && !Array.isArray(table) ? table : ({});
  }

  function isOwned(path) {
    if (typeof page.store.isOwned === "function" && page.store.isOwned(path))
      return true;
    return typeof page.store.ownersFor === "function" && page.store.ownersFor([path]).length > 0;
  }

  function setPath(path, value) {
    page.store.set(path, value);
  }

  function withOverrideNote(baseKey, count) {
    let text = I18n.tr(baseKey);
    if (count > 0)
      text += " " + I18n.tr("studioFields.ui.overridesInRules", { "count": String(count) });
    return text;
  }

  function openRules() {
    if (page.store)
      page.store.openPage("rules");
  }

  UmbrielFieldOverrideNotice {
    Layout.fillWidth: true
    overrides: page.overrides
    onOpenRules: page.openRules()
  }

  UmbrielLookPreview {
    Layout.fillWidth: true
    draft: page.draft
    options: page.store.options
  }

  NSettingsSection {
    Layout.fillWidth: true
    title: I18n.tr("studioFields.ui.appearance.frameTitle")
    description: page.withOverrideNote("studioFields.ui.appearance.frameDescription",
      page.overrides.border + page.overrides.opacity)
    icon: "border-style"

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginL

      UmbrielStudioFields {
        Layout.fillWidth: true
        path: "appearance"
        values: page.appearanceObject()
        exclude: ["shadow", "blur", "title_bar", "tab_bar"]
        onEdited: (key, value) => page.setPath("appearance." + key, value)
      }

      NText {
        Layout.fillWidth: true
        text: I18n.tr("studioFields.ui.appearance.borderColorsTitle")
        color: HydraColor.mPrimary
        pointSize: Style.fontSizeM
        font.weight: Style.fontWeightSemiBold
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      UmbrielStudioFields {
        Layout.fillWidth: true
        path: "colors.border"
        values: page.colorsTable("border")
        onEdited: (key, value) => page.setPath("colors.border." + key, value)
      }
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    title: I18n.tr("studioFields.ui.appearance.shadowTitle")
    description: page.withOverrideNote("studioFields.ui.appearance.shadowDescription", page.overrides.shadow)
    icon: "shadow"

    UmbrielStudioFields {
      Layout.fillWidth: true
      path: "appearance.shadow"
      values: page.appearanceTable("shadow")
      onEdited: (key, value) => page.setPath("appearance.shadow." + key, value)
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    title: I18n.tr("studioFields.ui.appearance.blurTitle")
    description: page.withOverrideNote("studioFields.ui.appearance.blurDescription", page.overrides.blur)
    icon: "blur"

    UmbrielStudioFields {
      Layout.fillWidth: true
      path: "appearance.blur"
      values: page.appearanceTable("blur")
      onEdited: (key, value) => page.setPath("appearance.blur." + key, value)
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    title: I18n.tr("studioFields.ui.appearance.titleBarTitle")
    description: page.withOverrideNote("studioFields.ui.appearance.titleBarDescription",
      page.overrides.titleBar + page.overrides.colorRules)
    icon: "window"

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginL

      UmbrielStudioFields {
        Layout.fillWidth: true
        path: "appearance.title_bar"
        values: page.appearanceTable("title_bar")
        exclude: ["buttons"]
        onEdited: (key, value) => page.setPath("appearance.title_bar." + key, value)
      }

      UmbrielFieldButtonOrder {
        Layout.fillWidth: true
        value: page.appearanceTable("title_bar").buttons
        editable: page.editable
        owned: page.isOwned("appearance.title_bar")
        onEdited: value => page.setPath("appearance.title_bar.buttons", value)
      }

      NText {
        Layout.fillWidth: true
        text: I18n.tr("studioFields.ui.appearance.titleBarColorsTitle")
        color: HydraColor.mPrimary
        pointSize: Style.fontSizeM
        font.weight: Style.fontWeightSemiBold
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      UmbrielStudioFields {
        Layout.fillWidth: true
        path: "colors.title_bar"
        values: page.colorsTable("title_bar")
        onEdited: (key, value) => page.setPath("colors.title_bar." + key, value)
      }
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    title: I18n.tr("studioFields.ui.appearance.tabBarTitle")
    description: I18n.tr("studioFields.ui.appearance.tabBarDescription")
    icon: "layout-navbar"

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginL

      UmbrielStudioFields {
        Layout.fillWidth: true
        path: "appearance.tab_bar"
        values: page.appearanceTable("tab_bar")
        onEdited: (key, value) => page.setPath("appearance.tab_bar." + key, value)
      }

      NText {
        Layout.fillWidth: true
        text: I18n.tr("studioFields.ui.appearance.tabBarColorsTitle")
        color: HydraColor.mPrimary
        pointSize: Style.fontSizeM
        font.weight: Style.fontWeightSemiBold
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      UmbrielStudioFields {
        Layout.fillWidth: true
        path: "colors.tab_bar"
        values: page.colorsTable("tab_bar")
        onEdited: (key, value) => page.setPath("colors.tab_bar." + key, value)
      }
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    title: I18n.tr("studioFields.ui.appearance.colorsTitle")
    description: page.withOverrideNote("studioFields.ui.appearance.colorsDescription", page.overrides.colorRules)
    icon: "palette"

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginL

      UmbrielStudioFields {
        Layout.fillWidth: true
        path: "colors"
        values: page.colorsObject()
        exclude: ["border", "overview", "tab_bar", "title_bar"]
        onEdited: (key, value) => page.setPath("colors." + key, value)
      }

      NText {
        Layout.fillWidth: true
        text: I18n.tr("studioFields.ui.appearance.overviewColorsTitle")
        color: HydraColor.mPrimary
        pointSize: Style.fontSizeM
        font.weight: Style.fontWeightSemiBold
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      UmbrielStudioFields {
        Layout.fillWidth: true
        path: "colors.overview"
        values: page.colorsTable("overview")
        onEdited: (key, value) => page.setPath("colors.overview." + key, value)
      }
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    title: I18n.tr("studioFields.ui.effects.activeTitle")
    description: I18n.tr("studioFields.ui.effects.activeDescription")
    icon: "sparkles"

    UmbrielStudioFields {
      Layout.fillWidth: true
      path: "effects"
      values: page.effectsObject()
      exclude: ["preset", "pool"]
      onEdited: (key, value) => page.setPath("effects." + key, value)
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    title: I18n.tr("studioFields.ui.effects.presetsTitle")
    description: I18n.tr("studioFields.ui.effects.presetsDescription")
    icon: "sparkles"

    UmbrielFieldEffectPresets {
      Layout.fillWidth: true
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    title: I18n.tr("studioFields.ui.effects.poolsTitle")
    description: I18n.tr("studioFields.ui.effects.poolsDescription")
    icon: "stack-2"

    UmbrielFieldEffectPools {
      Layout.fillWidth: true
    }
  }
}
