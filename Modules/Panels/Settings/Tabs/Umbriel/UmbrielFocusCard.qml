import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets

ColumnLayout {
  id: root
  readonly property var settings: UmbrielSettingsStore
  readonly property var focusOptions: settings.draft.input?.focus || ({})
  readonly property string followsMode: focusOptions.follows_mouse ?? "off"
  readonly property bool maxScrollEnabled: Object.prototype.hasOwnProperty.call(focusOptions, "follows_mouse_max_scroll")
  readonly property string followsDescription: {
    const key = "panels.umbriel.focus-follows-" + root.followsMode + "-description";
    return I18n.hasTranslation(key) ? I18n.tr(key) : "";
  }
  Layout.fillWidth: true
  spacing: Style.marginXL
  enabled: settings.loaded && !settings.isOwned("input.focus") && !settings.busy

  NSettingsSection {
    title: I18n.tr("panels.umbriel.focus-group-pointer")
    icon: "mouse"
    NComboBox {
      Layout.fillWidth: true
      label: I18n.tr("panels.umbriel.focus-follows-mouse")
      description: I18n.tr("panels.umbriel.focus-follows-mouse-description")
      model: [
        {
          key: "off",
          name: I18n.tr("panels.umbriel.focus-follows-off")
        },
        {
          key: "sloppy",
          name: I18n.tr("panels.umbriel.focus-follows-sloppy")
        },
        {
          key: "always",
          name: I18n.tr("panels.umbriel.focus-follows-always")
        }
      ]
      currentKey: root.followsMode
      onSelected: key => root.settings.updateInputFocus("follows_mouse", key)
    }
    NText {
      Layout.fillWidth: true
      visible: text !== ""
      text: root.followsDescription
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("panels.umbriel.focus-hover-raises")
      description: I18n.tr("panels.umbriel.focus-hover-raises-description")
      checked: root.focusOptions.hover_raises ?? true
      onToggled: checked => root.settings.updateInputFocus("hover_raises", checked)
    }
    NValueSlider {
      label: I18n.tr("panels.umbriel.focus-hover-raise-delay")
      description: I18n.tr("panels.umbriel.focus-hover-raise-delay-description")
      from: 0
      to: 10000
      stepSize: 50
      value: root.focusOptions.hover_raise_delay_ms ?? 0
      text: String(Math.round(value))
      enabled: root.focusOptions.hover_raises ?? true
      onMoved: value => root.settings.updateInputFocus("hover_raise_delay_ms", Math.round(value))
    }
    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("panels.umbriel.focus-refocus-raises")
      description: I18n.tr("panels.umbriel.focus-refocus-raises-description")
      checked: root.focusOptions.refocus_raises ?? true
      onToggled: checked => root.settings.updateInputFocus("refocus_raises", checked)
    }
  }

  NSettingsSection {
    title: I18n.tr("panels.umbriel.focus-group-optional")
    icon: "adjustments"
    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("panels.umbriel.focus-max-scroll-enabled")
      description: I18n.tr("panels.umbriel.focus-max-scroll-enabled-description")
      checked: root.maxScrollEnabled
      onToggled: checked => {
        if (checked)
          root.settings.updateInputFocus("follows_mouse_max_scroll", 10.0);
        else
          root.settings.clearInputFocusField("follows_mouse_max_scroll");
      }
    }
    NValueSlider {
      visible: root.maxScrollEnabled
      label: I18n.tr("panels.umbriel.focus-max-scroll")
      description: I18n.tr("panels.umbriel.focus-max-scroll-description")
      from: 0
      to: 100
      stepSize: 1
      value: root.focusOptions.follows_mouse_max_scroll ?? 10.0
      text: Number(value).toFixed(1)
      onMoved: value => root.settings.updateInputFocus("follows_mouse_max_scroll", Number(value.toFixed(1)))
    }
  }
}
