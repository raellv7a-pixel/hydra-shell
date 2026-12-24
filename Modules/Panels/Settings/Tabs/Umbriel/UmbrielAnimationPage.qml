pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "UmbrielFieldAnimation.js" as Animation
import "UmbrielMotion.js" as Motion

NSettingsGroupPage {
  id: page
  pageKey: "animations"

  readonly property bool umbriel: CompositorService.isUmbriel
  readonly property var store: UmbrielStudioStore

  header: page.umbriel && page.activeGroupKey !== "shell" ? transactionHeader : null

  groups: [
    {
      key: "general",
      labelKey: "settings.sidebar.motion-general",
      icon: "timeline",
      available: page.umbriel,
      content: generalContent
    },
    {
      key: "shell",
      labelKey: "settings.sidebar.motion-shell",
      icon: "wind",
      content: shellContent
    },
    {
      key: "windows",
      labelKey: "settings.sidebar.motion-windows",
      icon: "window",
      available: page.umbriel,
      content: windowsContent
    },
    {
      key: "workspaces",
      labelKey: "settings.sidebar.motion-workspaces",
      icon: "layout-grid",
      available: page.umbriel,
      content: workspacesContent
    },
    {
      key: "curves",
      labelKey: "settings.sidebar.motion-curves",
      icon: "vector",
      available: page.umbriel,
      content: curvesContent
    }
  ]

  Component.onCompleted: {
    if (page.umbriel && (!page.store.loaded || !page.store.dirty))
      page.store.refresh();
  }

  function animationObject() {
    const table = page.store.draft ? page.store.draft.animation : undefined;
    return table && typeof table === "object" && !Array.isArray(table) ? table : ({});
  }

  function animationTable(name) {
    const table = page.animationObject()[name];
    return table && typeof table === "object" && !Array.isArray(table) ? table : ({});
  }

  function setAnimation(path, value) {
    page.store.set("animation." + path, value);
  }

  function isOwnedPath(path) {
    let current = String(path || "");
    while (current !== "") {
      if (typeof page.store.isOwned === "function" && page.store.isOwned(current))
        return true;
      const dot = current.lastIndexOf(".");
      if (dot < 0)
        break;
      current = current.slice(0, dot);
    }
    return typeof page.store.ownersFor === "function" && page.store.ownersFor([path]).length > 0;
  }

  function applyPreset(durationMs, curve) {
    if (!page.store.loaded || page.store.busy)
      return;
    if (page.isOwnedPath("animation.duration_ms") || page.isOwnedPath("animation.curve"))
      return;
    page.store.set("animation.duration_ms", Math.max(1, Math.min(10000, Math.round(Number(durationMs)))));
    page.store.set("animation.curve", String(curve));
  }

  function windowEvents() {
    const extra = ["border", "dim_unfocused", "dialogs", "layers"];
    return Animation.EVENTS.filter(event =>
      event.key.indexOf("windows_") === 0 || extra.indexOf(event.key) !== -1);
  }

  function workspaceEvents() {
    return Animation.EVENTS.filter(event =>
      event.key === "workspaces" || event.key === "overview" || event.key === "scratchpad");
  }

  Component {
    id: transactionHeader
    UmbrielStudioHeader {
      store: page.store
      ownershipPaths: ["animation"]
    }
  }

  Component {
    id: generalContent
    ColumnLayout {
      id: generalGroup
      Layout.fillWidth: true
      spacing: Style.marginL

      readonly property var draft: page.store.draft || ({})
      readonly property var motionGlobal: Motion.globalSettings(generalGroup.draft)
      readonly property bool presetsEditable: page.store.loaded && !page.store.busy &&
        !page.isOwnedPath("animation.duration_ms") && !page.isOwnedPath("animation.curve")

      NSettingsSection {
        Layout.fillWidth: true
        title: I18n.tr("studioFields.ui.animation.masterTitle")
        description: I18n.tr("studioFields.ui.animation.masterDescription")
        icon: "timeline"

        ColumnLayout {
          Layout.fillWidth: true
          spacing: Style.marginL

          UmbrielStudioFields {
            Layout.fillWidth: true
            path: "animation"
            values: page.animationObject()
            exclude: ["beziers", "springs", "windows_drag"].concat(Animation.eventKeys())
            onEdited: (key, value) => page.setAnimation(key, value)
          }

          ColumnLayout {
            Layout.fillWidth: true
            spacing: Style.marginXXS

            NText {
              Layout.fillWidth: true
              text: I18n.tr("panels.umbriel.motion.inherit.inheritance")
              color: HydraColor.mOnSurfaceVariant
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            NText {
              Layout.fillWidth: true
              text: I18n.tr("panels.umbriel.motion.inherit.spring")
              color: HydraColor.mOnSurfaceVariant
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }
          }

          UmbrielMotionPresets {
            Layout.fillWidth: true
            durationMs: generalGroup.motionGlobal.duration
            curve: generalGroup.motionGlobal.curve
            editable: generalGroup.presetsEditable
            onApplied: (duration, curve) => page.applyPreset(duration, curve)
          }

          UmbrielMotionPreview {
            Layout.fillWidth: true
            draft: generalGroup.draft
          }
        }
      }
    }
  }

  Component {
    id: shellContent
    UmbrielMotionShellGroup {}
  }

  Component {
    id: windowsContent
    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginL

      Repeater {
        model: page.windowEvents()
        delegate: UmbrielMotionEventSection {
          required property var modelData
          Layout.fillWidth: true
          eventData: modelData
          draft: page.store.draft || ({})
          editable: page.store.loaded && !page.store.busy
          onFieldEdited: (path, value) => page.setAnimation(path, value)
        }
      }

      NSettingsSection {
        Layout.fillWidth: true
        title: I18n.tr("studioFields.ui.animation.dragTitle")
        description: I18n.tr("studioFields.ui.animation.dragDescription")
        icon: "arrows-move"

        UmbrielStudioFields {
          Layout.fillWidth: true
          path: "animation.windows_drag"
          values: page.animationTable("windows_drag")
          onEdited: (key, value) => page.setAnimation("windows_drag." + key, value)
        }
      }
    }
  }

  Component {
    id: workspacesContent
    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginL

      Repeater {
        model: page.workspaceEvents()
        delegate: UmbrielMotionEventSection {
          required property var modelData
          Layout.fillWidth: true
          eventData: modelData
          draft: page.store.draft || ({})
          editable: page.store.loaded && !page.store.busy
          onFieldEdited: (path, value) => page.setAnimation(path, value)
        }
      }
    }
  }

  Component {
    id: curvesContent
    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginL

      NSettingsSection {
        Layout.fillWidth: true
        title: I18n.tr("studioFields.ui.curve.bezierTitle")
        description: I18n.tr("studioFields.ui.curve.bezierDescription")
        icon: "vector"

        UmbrielFieldBezierCurves {
          Layout.fillWidth: true
        }
      }

      NSettingsSection {
        Layout.fillWidth: true
        title: I18n.tr("studioFields.ui.curve.springTitle")
        description: I18n.tr("studioFields.ui.curve.springDescription")
        icon: "wave-sine"

        UmbrielFieldSpringCurves {
          Layout.fillWidth: true
        }
      }
    }
  }
}
