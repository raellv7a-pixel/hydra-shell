pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "UmbrielRulePatterns.js" as Patterns

// Persistent, responsive demonstration of the target, behavior, destination
// and appearance being edited. It reads the sparse rule without writing back
// and animates transitions only when Luminous motion is enabled.
ColumnLayout {
  id: root

  property var rule: ({})
  property var draft: ({})
  property string targetLabel: ""
  property string appId: ""
  property string iconName: ""
  property string fallbackIcon: "window"
  property string previewState: "focused"
  property bool _ready: false

  readonly property var demoState: Patterns.ruleDemoState(root.rule, root.draft, root.previewState)
  readonly property int topBarHeight: Math.round(14 * Style.uiScaleRatio)
  readonly property real shownBorderWidth: Math.min(10, Math.max(0, Number(root.demoState.borderWidth) || 0)) * Style.uiScaleRatio
  readonly property real shownOuterWidth: Math.min(10, Math.max(0, Number(root.demoState.outerWidth) || 0)) * Style.uiScaleRatio
  readonly property var geometry: root.computeGeometry(stage.width, stage.height)

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  spacing: Style.marginM

  function parseHex(value) {
    let text = String(value || "").trim();
    if (text.charAt(0) === "#")
      text = text.slice(1);
    if (text.length === 6)
      text += "ff";
    if (!/^[0-9a-fA-F]{8}$/.test(text))
      return {
        "r": 0,
        "g": 0,
        "b": 0,
        "a": 255
      };
    return {
      "r": parseInt(text.slice(0, 2), 16),
      "g": parseInt(text.slice(2, 4), 16),
      "b": parseInt(text.slice(4, 6), 16),
      "a": parseInt(text.slice(6, 8), 16)
    };
  }

  function qmlHex(value) {
    const parsed = root.parseHex(value);
    return Qt.rgba(parsed.r / 255, parsed.g / 255, parsed.b / 255, parsed.a / 255);
  }

  function computeGeometry(width, height) {
    const w = Math.max(1, Number(width) || 0);
    const h = Math.max(1, Number(height) || 0);
    const margin = Math.round(10 * Style.uiScaleRatio);
    const top = root.topBarHeight;
    const usableWidth = Math.max(1, w - margin * 2);
    const usableHeight = Math.max(1, h - top - margin);
    const clamp = (value, low, high) => Math.min(Math.max(value, low), Math.max(low, high));
    if (root.demoState.behavior === "fullscreen")
      return { "x": 0, "y": 0, "width": w, "height": h };
    if (root.demoState.behavior === "maximized")
      return {
        "x": margin,
        "y": top,
        "width": Math.max(1, w - margin * 2),
        "height": Math.max(1, h - top - margin * 0.5)
      };
    if (root.demoState.behavior === "floating") {
      const floatingWidth = clamp(Math.round(usableWidth * 0.62), Math.round(140 * Style.uiScaleRatio), usableWidth);
      const floatingHeight = clamp(Math.round(usableHeight * 0.72), Math.round(76 * Style.uiScaleRatio), usableHeight);
      const centerX = Math.round((w - floatingWidth) / 2);
      const centerY = Math.round((h - floatingHeight) / 2);
      if (root.demoState.centered)
        return { "x": centerX, "y": centerY, "width": floatingWidth, "height": floatingHeight };
      const maxX = Math.max(margin, w - floatingWidth - margin);
      const maxY = Math.max(top, h - floatingHeight - margin);
      return {
        "x": clamp(centerX + Math.round(floatingWidth * 0.12), margin, maxX),
        "y": clamp(centerY - Math.round(floatingHeight * 0.10), top, maxY),
        "width": floatingWidth,
        "height": floatingHeight
      };
    }
    const tiledWidth = Math.max(1, Math.round((usableWidth - margin) / 2));
    return {
      "x": margin,
      "y": top,
      "width": tiledWidth,
      "height": usableHeight
    };
  }

  function modeText() {
    if (root.demoState.behavior === "fullscreen")
      return I18n.tr("studioRules.rule-demo-mode-fullscreen");
    if (root.demoState.behavior === "maximized")
      return I18n.tr("studioRules.rule-demo-mode-maximized");
    if (root.demoState.behavior === "floating")
      return root.demoState.centered ? I18n.tr("studioRules.rule-demo-mode-centered") : I18n.tr("studioRules.rule-demo-mode-floating");
    return I18n.tr("studioRules.rule-demo-mode-tiled");
  }

  function destinationText() {
    const parts = [];
    if (root.demoState.output !== "")
      parts.push(root.demoState.output);
    if (root.demoState.workspace !== "") {
      if (typeof root.demoState.workspace === "number")
        parts.push(I18n.tr("studioRules.rule-action-workspace-position", {
                             "position": String(root.demoState.workspace)
                           }));
      else
        parts.push(I18n.tr("studioRules.rule-action-workspace-named", {
                             "name": String(root.demoState.workspace)
                           }));
    }
    if (root.demoState.scratchpad !== "")
      parts.push(I18n.tr("studioRules.rule-action-scratchpad-named", {
                           "name": root.demoState.scratchpad
                         }));
    return parts.length > 0 ? parts.join(" · ") : I18n.tr("studioRules.rule-demo-destination-none");
  }

  function captionText() {
    const parts = [
      I18n.tr("studioRules.rule-demo-target", {
                "name": root.targetLabel
              }),
      I18n.tr("studioRules.rule-demo-mode", {
                "mode": root.modeText()
              }),
      I18n.tr("studioRules.rule-demo-destination", {
                "destination": root.destinationText()
              })
    ];
    if (root.demoState.opacity < 1)
      parts.push(I18n.tr("studioRules.rule-demo-opacity", {
                           "value": String(Math.round(root.demoState.opacity * 100))
                         }));
    if (root.demoState.blur)
      parts.push(I18n.tr("studioRules.rule-demo-blur"));
    if (root.demoState.blockCapture)
      parts.push(I18n.tr("studioRules.rule-demo-capture"));
    if (root.demoState.effect !== "")
      parts.push(I18n.tr("panels.umbriel.studioReview.rule.preview-effect", {
                           "name": root.demoState.effect
                         }));
    return parts.join(" · ");
  }

  function replay() {
    if (!Luminous.motion)
      return;
    replayPulse.restart();
  }

  Component.onCompleted: {
    root._ready = true;
    root.replay();
  }

  SequentialAnimation {
    id: replayPulse
    NumberAnimation {
      target: windowHost
      property: "scale"
      from: 0.94
      to: 1
      duration: Luminous.travel
      easing.type: Easing.OutCubic
    }
  }

  RowLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginM

    Rectangle {
      Layout.preferredWidth: Math.round(32 * Style.uiScaleRatio)
      Layout.preferredHeight: Layout.preferredWidth
      radius: Luminous.radius
      color: HydraColor.mSurfaceContainerHigh
      Accessible.ignored: true

      NIcon {
        anchors.centerIn: parent
        icon: "blur"
        pointSize: Style.fontSizeM
        color: Luminous.accent
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginXXS

      NText {
        Layout.fillWidth: true
        text: I18n.tr("studioRules.rule-demo-title")
        pointSize: Style.fontSizeM
        font.weight: Style.fontWeightSemiBold
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        text: I18n.tr("studioRules.rule-demo-description")
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }
  }

  Flow {
    Layout.fillWidth: true
    spacing: Style.marginS

    NButton {
      fontSize: Style.fontSizeS
      fontWeight: Style.fontWeightMedium
      icon: "focus-2"
      text: I18n.tr("panels.umbriel.studioReview.rule.preview-focused")
      backgroundColor: root.previewState === "focused" ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHigh
      textColor: root.previewState === "focused" ? HydraColor.mOnPrimary : HydraColor.mOnSurface
      hoverColor: root.previewState === "focused" ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHighest
      textHoverColor: root.previewState === "focused" ? HydraColor.mOnPrimary : HydraColor.mOnSurface
      Accessible.checkable: true
      Accessible.checked: root.previewState === "focused"
      onClicked: root.previewState = "focused"
    }

    NButton {
      fontSize: Style.fontSizeS
      fontWeight: Style.fontWeightMedium
      icon: "focus-2"
      text: I18n.tr("panels.umbriel.studioReview.rule.preview-unfocused")
      backgroundColor: root.previewState === "unfocused" ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHigh
      textColor: root.previewState === "unfocused" ? HydraColor.mOnPrimary : HydraColor.mOnSurface
      hoverColor: root.previewState === "unfocused" ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHighest
      textHoverColor: root.previewState === "unfocused" ? HydraColor.mOnPrimary : HydraColor.mOnSurface
      Accessible.checkable: true
      Accessible.checked: root.previewState === "unfocused"
      onClicked: root.previewState = "unfocused"
    }

    NButton {
      visible: Luminous.motion
      fontSize: Style.fontSizeS
      fontWeight: Style.fontWeightMedium
      icon: "player-play"
      text: I18n.tr("studioRules.rule-demo-replay")
      backgroundColor: HydraColor.mSurfaceContainerHigh
      textColor: HydraColor.mOnSurfaceVariant
      hoverColor: HydraColor.mSurfaceContainerHighest
      textHoverColor: HydraColor.mOnSurface
      onClicked: root.replay()
    }
  }

  Rectangle {
    id: stage
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    Layout.preferredHeight: Math.round(156 * Style.uiScaleRatio)
    radius: Luminous.radius
    color: HydraColor.mSurfaceContainerLowest
    clip: true
    Accessible.ignored: true

    // Decorative desktop content behind the demonstrated window.
    Rectangle {
      x: Math.round(stage.width * 0.08)
      y: Math.round(stage.height * 0.32)
      width: Math.round(stage.width * 0.30)
      height: Math.round(stage.height * 0.42)
      radius: Luminous.radius
      color: HydraColor.mPrimary
      opacity: 0.08
    }

    Rectangle {
      x: Math.round(stage.width * 0.58)
      y: Math.round(stage.height * 0.24)
      width: Math.round(stage.width * 0.28)
      height: Math.round(stage.height * 0.52)
      radius: Luminous.radius
      color: HydraColor.mTertiary
      opacity: 0.08
    }

    Rectangle {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      height: root.topBarHeight
      color: HydraColor.mSurfaceContainerLow

      RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Style.marginS
        anchors.rightMargin: Style.marginS
        spacing: Style.marginXS

        Repeater {
          model: 3

          delegate: Rectangle {
            required property int index
            Layout.preferredWidth: Math.round(3 * Style.uiScaleRatio)
            Layout.preferredHeight: Layout.preferredWidth
            radius: Layout.preferredWidth / 2
            color: HydraColor.mOnSurfaceVariant
            opacity: 0.45
          }
        }

        Item {
          Layout.fillWidth: true
        }
      }
    }

    Item {
      id: windowHost
      x: root.geometry.x
      y: root.geometry.y
      width: Math.max(1, root.geometry.width)
      height: Math.max(1, root.geometry.height)
      transformOrigin: Item.Center
      scale: 1

      Behavior on x {
        enabled: Luminous.motion && root._ready
        NumberAnimation {
          duration: Luminous.travel
          easing.type: Easing.OutCubic
        }
      }
      Behavior on y {
        enabled: Luminous.motion && root._ready
        NumberAnimation {
          duration: Luminous.travel
          easing.type: Easing.OutCubic
        }
      }
      Behavior on width {
        enabled: Luminous.motion && root._ready
        NumberAnimation {
          duration: Luminous.travel
          easing.type: Easing.OutCubic
        }
      }
      Behavior on height {
        enabled: Luminous.motion && root._ready
        NumberAnimation {
          duration: Luminous.travel
          easing.type: Easing.OutCubic
        }
      }

      Rectangle {
        x: -root.shownOuterWidth
        y: -root.shownOuterWidth
        width: parent.width + root.shownOuterWidth * 2
        height: parent.height + root.shownOuterWidth * 2
        radius: windowCard.radius + root.shownOuterWidth
        color: "transparent"
        border.width: root.shownOuterWidth
        border.color: root.qmlHex(root.demoState.outerColor)
        visible: root.shownOuterWidth > 0

        Behavior on border.width {
          enabled: Luminous.motion
          NumberAnimation {
            duration: Luminous.fast
            easing.type: Easing.OutCubic
          }
        }
        Behavior on radius {
          enabled: Luminous.motion
          NumberAnimation {
            duration: Luminous.fast
            easing.type: Easing.OutCubic
          }
        }
      }

      Rectangle {
        id: windowCard
        anchors.fill: parent
        radius: Math.min(Math.max(0, Number(root.demoState.radius) || 0) * Style.uiScaleRatio,
                         Math.max(0, Math.min(width, height) / 2))
        color: root.demoState.blur ? HydraColor.mSurfaceContainer : HydraColor.mSurfaceContainerHigh
        border.width: root.shownBorderWidth
        border.color: root.qmlHex(root.demoState.borderColor)
        opacity: Math.max(0.28, root.demoState.opacity)
        antialiasing: true

        Behavior on color {
          enabled: Luminous.motion
          ColorAnimation {
            duration: Luminous.fast
            easing.type: Easing.OutCubic
          }
        }
        Behavior on border.color {
          enabled: Luminous.motion
          ColorAnimation {
            duration: Luminous.fast
            easing.type: Easing.OutCubic
          }
        }
        Behavior on border.width {
          enabled: Luminous.motion
          NumberAnimation {
            duration: Luminous.fast
            easing.type: Easing.OutCubic
          }
        }
        Behavior on radius {
          enabled: Luminous.motion
          NumberAnimation {
            duration: Luminous.fast
            easing.type: Easing.OutCubic
          }
        }
        Behavior on opacity {
          enabled: Luminous.motion
          NumberAnimation {
            duration: Luminous.fast
            easing.type: Easing.OutCubic
          }
        }

        RowLayout {
          id: windowHeader
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.leftMargin: Math.round(8 * Style.uiScaleRatio)
          anchors.rightMargin: Math.round(8 * Style.uiScaleRatio)
          anchors.topMargin: Math.round(6 * Style.uiScaleRatio)
          height: Math.round(18 * Style.uiScaleRatio)
          spacing: Style.marginXS
          visible: windowCard.height >= Math.round(28 * Style.uiScaleRatio)

          UmbrielRuleIcon {
            Layout.preferredWidth: Math.round(14 * Style.uiScaleRatio)
            Layout.preferredHeight: Layout.preferredWidth
            appId: root.appId
            iconName: root.iconName
            fallbackIcon: root.fallbackIcon
            iconSize: 13
          }

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: root.targetLabel
            pointSize: Style.fontSizeXS
            font.weight: Style.fontWeightMedium
            color: HydraColor.mOnSurface
            elide: Text.ElideRight
          }

          RowLayout {
            spacing: Math.round(3 * Style.uiScaleRatio)

            Repeater {
              model: 2

              delegate: Rectangle {
                Layout.preferredWidth: Math.round(4 * Style.uiScaleRatio)
                Layout.preferredHeight: Layout.preferredWidth
                radius: Layout.preferredWidth / 2
                color: HydraColor.mOnSurfaceVariant
                opacity: 0.55
              }
            }
          }
        }

        ColumnLayout {
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: windowHeader.visible ? windowHeader.bottom : parent.top
          anchors.bottom: parent.bottom
          anchors.leftMargin: Math.round(8 * Style.uiScaleRatio)
          anchors.rightMargin: Math.round(8 * Style.uiScaleRatio)
          anchors.topMargin: Math.round(6 * Style.uiScaleRatio)
          anchors.bottomMargin: Math.round(8 * Style.uiScaleRatio)
          spacing: Math.round(5 * Style.uiScaleRatio)
          visible: windowCard.height >= Math.round(46 * Style.uiScaleRatio)

          Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.round(4 * Style.uiScaleRatio)
            Layout.maximumWidth: Math.round(windowCard.width * 0.62)
            radius: Layout.preferredHeight / 2
            color: HydraColor.mOnSurfaceVariant
            opacity: 0.35
          }

          Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.round(4 * Style.uiScaleRatio)
            Layout.maximumWidth: Math.round(windowCard.width * 0.78)
            radius: Layout.preferredHeight / 2
            color: HydraColor.mOnSurfaceVariant
            opacity: 0.22
          }

          Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.round(4 * Style.uiScaleRatio)
            Layout.maximumWidth: Math.round(windowCard.width * 0.46)
            radius: Layout.preferredHeight / 2
            color: HydraColor.mOnSurfaceVariant
            opacity: 0.18
          }
        }
      }
    }

    RowLayout {
      anchors.left: parent.left
      anchors.bottom: parent.bottom
      anchors.margins: Style.marginS
      spacing: Style.marginXS

      Rectangle {
        visible: root.demoState.blur
        implicitWidth: Math.round(22 * Style.uiScaleRatio)
        implicitHeight: implicitWidth
        radius: implicitWidth / 2
        color: HydraColor.mSurfaceContainerHighest

        NIcon {
          anchors.centerIn: parent
          icon: "blur"
          pointSize: Style.fontSizeXS
          color: HydraColor.mOnSurfaceVariant
        }
      }

      Rectangle {
        visible: root.demoState.blockCapture
        implicitWidth: Math.round(22 * Style.uiScaleRatio)
        implicitHeight: implicitWidth
        radius: implicitWidth / 2
        color: HydraColor.mSurfaceContainerHighest

        NIcon {
          anchors.centerIn: parent
          icon: "shield-lock"
          pointSize: Style.fontSizeXS
          color: HydraColor.mOnSurfaceVariant
        }
      }

      Rectangle {
        visible: root.demoState.output !== "" || root.demoState.workspace !== "" || root.demoState.scratchpad !== ""
        implicitWidth: Math.round(22 * Style.uiScaleRatio)
        implicitHeight: implicitWidth
        radius: implicitWidth / 2
        color: HydraColor.mSurfaceContainerHighest

        NIcon {
          anchors.centerIn: parent
          icon: "map-pin"
          pointSize: Style.fontSizeXS
          color: HydraColor.mOnSurfaceVariant
        }
      }
    }
  }

  NText {
    Layout.fillWidth: true
    text: root.captionText()
    pointSize: Style.fontSizeS
    color: HydraColor.mOnSurface
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    Layout.fillWidth: true
    text: I18n.tr("panels.umbriel.studioReview.rule.preview-illustrative")
    pointSize: Style.fontSizeXS
    color: HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }
}
