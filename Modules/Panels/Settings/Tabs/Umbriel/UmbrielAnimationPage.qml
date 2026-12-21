pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "UmbrielFieldAnimation.js" as Animation
import "UmbrielMotion.js" as Motion

UmbrielStudioPage {
  id: page
  ownershipPaths: ["animation"]

  readonly property var draft: store.draft || ({})
  readonly property var motionGlobal: Motion.globalSettings(page.draft)
  readonly property bool presetsEditable: page.store.loaded && !page.store.busy &&
    !page.isOwnedPath("animation.duration_ms") && !page.isOwnedPath("animation.curve")

  function animationObject() {
    const table = page.draft.animation;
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
          text: I18n.tr("studioMotion.inherit.inheritance")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          text: I18n.tr("studioMotion.inherit.spring")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }

      UmbrielMotionPresets {
        Layout.fillWidth: true
        durationMs: page.motionGlobal.duration
        curve: page.motionGlobal.curve
        editable: page.presetsEditable
        onApplied: (duration, curve) => page.applyPreset(duration, curve)
      }

      UmbrielMotionPreview {
        Layout.fillWidth: true
        draft: page.draft
      }
    }
  }

  Repeater {
    model: Animation.EVENTS
    delegate: UmbrielMotionEventSection {
      required property var modelData
      Layout.fillWidth: true
      eventData: modelData
      draft: page.draft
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
