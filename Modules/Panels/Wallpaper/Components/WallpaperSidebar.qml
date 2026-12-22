pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.UI
import qs.Widgets

// Left navigation dock of the selector. The panel anchors it beneath the
// carousel; a compact, content-height NBox floats centered vertically in that
// column. Icon-only entries are grouped by dividers, with active section shown
// as a tonal primaryContainer tile. Tooltips and keyboard focus cover the
// icon-only surface.
Item {
  id: root

  property string activeSection: "library"

  signal sectionRequested(string section)

  // Entries shown top-down; each nested array is a visual group.
  readonly property var groups: [
    [
      {
        "id": "library",
        "icon": "photo",
        "label": I18n.tr("wallpaper.selector.library")
      },
      {
        "id": "favorites",
        "icon": "heart",
        "label": I18n.tr("wallpaper.selector.favorites")
      }
    ],
    [
      {
        "id": "explore",
        "icon": "compass",
        "label": I18n.tr("wallpaper.selector.explore")
      },
      {
        "id": "workshop",
        "icon": "world",
        "label": I18n.tr("wallpaper.selector.workshop")
      }
    ],
    [
      {
        "id": "themes",
        "icon": "palette",
        "label": I18n.tr("wallpaper.selector.themes")
      },
      {
        "id": "customize",
        "icon": "adjustments-horizontal",
        "label": I18n.tr("wallpaper.selector.customize")
      }
    ],
    [
      {
        "id": "import",
        "icon": "download",
        "label": I18n.tr("wallpaper.selector.import")
      },
      {
        "id": "manage",
        "icon": "folder-cog",
        "label": I18n.tr("wallpaper.selector.manage")
      },
      {
        "id": "settings",
        "icon": "settings",
        "label": I18n.tr("wallpaper.selector.settings")
      }
    ]
  ]

  // Flat entry list carrying the group boundary marker for layout.
  readonly property var entries: {
    const list = [];
    for (let g = 0; g < groups.length; ++g) {
      for (let i = 0; i < groups[g].length; ++i) {
        const entry = groups[g][i];
        list.push({
                     "id": entry.id,
                     "icon": entry.icon,
                     "label": entry.label,
                     "opensGroup": g > 0 && i === 0
                   });
      }
    }
    return list;
  }

  readonly property real dockPadding: Style.marginS
  readonly property real itemSpacing: Style.marginXS
  readonly property real groupGap: Style.marginXS
  readonly property int groupBlockHeight: Math.round(groupGap * 2 + Style.borderS)

  readonly property real minButtonSize: Math.round(18 * Style.uiScaleRatio)
  readonly property real maxButtonSize: Math.round(46 * Style.uiScaleRatio)

  // Space taken by padding, inner gaps and the three grouped dividers.
  readonly property real chromeHeight: {
    if (entries.length === 0) {
      return 0;
    }
    const groupCount = Math.max(1, groups.length);
    return dockPadding * 2 + (entries.length - 1) * itemSpacing + (groupCount - 1) * groupBlockHeight;
  }

  // Grow to the comfortable 44-48 px tier at normal height and shrink evenly
  // instead of clipping when the panel is short.
  readonly property real buttonSize: {
    const count = Math.max(1, entries.length);
    const fit = Math.floor((root.height - root.chromeHeight) / count);
    return Math.max(root.minButtonSize, Math.min(root.maxButtonSize, fit));
  }
  readonly property real dockWidth: buttonSize + dockPadding * 2
  readonly property real dockHeight: entries.length * buttonSize + chromeHeight

  Component {
    id: navEntryComponent

    Column {
      id: slot

      required property var modelData

      readonly property bool active: root.activeSection === modelData.id

      width: root.buttonSize
      spacing: 0

      Item {
        width: 1
        height: slot.modelData.opensGroup ? root.groupGap : 0
      }

      NDivider {
        visible: slot.modelData.opensGroup
        width: slot.width
        height: slot.modelData.opensGroup ? Style.borderS : 0
        opacity: 0.35
      }

      Item {
        width: 1
        height: slot.modelData.opensGroup ? root.groupGap : 0
      }

      FocusScope {
        id: navButton

        width: root.buttonSize
        height: root.buttonSize

        Accessible.role: Accessible.Button
        Accessible.name: slot.modelData.label
        Accessible.checked: slot.active
        Accessible.onPressAction: if (navButton.enabled)
                                    navButton.activate()

        function activate() {
          if (navButton.enabled) {
            root.sectionRequested(slot.modelData.id);
          }
        }

        Keys.onReturnPressed: event => {
          if (!event.isAutoRepeat)
            navButton.activate();
          event.accepted = true;
        }
        Keys.onEnterPressed: event => {
          if (!event.isAutoRepeat)
            navButton.activate();
          event.accepted = true;
        }
        Keys.onSpacePressed: event => {
          if (!event.isAutoRepeat)
            navButton.activate();
          event.accepted = true;
        }

        NStateLayer {
          id: surface

          anchors.fill: parent
          radius: Style.iRadiusS
          baseColor: slot.active ? HydraColor.mPrimaryContainer : "transparent"
          stateColor: slot.active ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurfaceVariant
          focusColor: HydraColor.mPrimary
          hovering: navMouse.containsMouse
          pressed: navMouse.pressed
          focus: true
          focusPolicy: Qt.StrongFocus
          Accessible.ignored: true

          onActiveFocusChanged: {
            if (surface.activeFocus && surface.visualFocus) {
              TooltipService.show(navButton, slot.modelData.label, "right");
            } else if (!navMouse.containsMouse) {
              TooltipService.hide(navButton);
            }
          }

          NIcon {
            anchors.centerIn: parent
            icon: slot.modelData.icon
            pointSize: Math.max(Style.fontSizeS, root.buttonSize * 0.35)
            applyUiScale: false
            color: slot.active ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurfaceVariant
            Accessible.ignored: true

            Behavior on color {
              enabled: Style.motionEnabled && !HydraColor.isTransitioning
              ColorAnimation {
                duration: Style.animationFast
                easing.type: Easing.OutCubic
              }
            }
          }
        }

        MouseArea {
          id: navMouse

          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor

          onEntered: TooltipService.show(navButton, slot.modelData.label, "right")
          onExited: {
            if (!surface.activeFocus) {
              TooltipService.hide(navButton);
            }
          }
          onClicked: {
            surface.forceActiveFocus(Qt.MouseFocusReason);
            TooltipService.hide(navButton);
            navButton.activate();
          }
        }
      }
    }
  }

  NBox {
    id: dock

    anchors.horizontalCenter: parent.horizontalCenter
    anchors.verticalCenter: parent.verticalCenter
    width: root.dockWidth
    height: root.dockHeight
    radius: Style.radiusL
    color: Qt.alpha(HydraColor.mSurfaceContainerHigh, 0.60)

    Column {
      anchors.fill: parent
      anchors.margins: root.dockPadding
      spacing: root.itemSpacing

      Repeater {
        model: root.entries
        delegate: navEntryComponent
      }
    }
  }
}
