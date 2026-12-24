import QtQuick
import qs.Commons

// Read-only schematic of the four Umbriel window layouts. It is decorative:
// the selectable card or caption around it carries the accessible label.
Item {
  id: root

  property string mode: "scrolling"

  readonly property string activeMode: root.mode === "dwindle" || root.mode === "master" || root.mode === "stacking"
                                      ? root.mode : "scrolling"
  readonly property real aspect: 0.62
  readonly property real gap: Math.max(2, Math.round(3 * Style.uiScaleRatio))
  readonly property int frameRadius: Math.min(Style.iRadiusS, Math.max(4, Math.round(width * 0.06)))
  readonly property int tileRadius: Math.min(Style.iRadiusXS, Math.max(2, Math.round(width * 0.02)))
  readonly property color windowFill: Qt.tint(HydraColor.mSurfaceContainerHigh, Qt.alpha(HydraColor.mOnSurface, 0.12))
  readonly property color focusedFill: HydraColor.mPrimaryContainer
  readonly property color windowBorder: Qt.alpha(HydraColor.mOnSurfaceVariant, 0.65)

  implicitWidth: Math.round(180 * Style.uiScaleRatio)
  implicitHeight: Math.round(width * root.aspect)
  Accessible.ignored: true

  Rectangle {
    id: screen
    anchors.fill: parent
    clip: true
    radius: root.frameRadius
    color: HydraColor.mSurfaceContainerLowest
    border.color: root.windowBorder
    border.width: Math.max(1, Math.round(Style.borderS))

    readonly property real inset: Math.max(3, Math.round(root.width * 0.045))
  }

  // Scrolling columns: the strip extends past both viewport edges, so the
  // outer columns are cropped while the active column stacks two windows.
  Item {
    anchors.fill: screen
    anchors.margins: screen.inset
    clip: true
    visible: root.activeMode === "scrolling"

    Rectangle {
      x: -parent.width * 0.18
      y: 0
      width: parent.width * 0.32
      height: parent.height
      radius: root.tileRadius
      color: root.windowFill
      border.color: root.windowBorder
      border.width: Math.max(1, Math.round(Style.borderS))
    }

    Item {
      x: parent.width * 0.18
      y: 0
      width: parent.width * 0.46
      height: parent.height

      Rectangle {
        width: parent.width
        height: (parent.height - root.gap) / 2
        radius: root.tileRadius
        color: root.focusedFill
        border.color: HydraColor.mPrimary
        border.width: Math.max(1, Math.round(Style.borderS))
      }

      Rectangle {
        y: (parent.height + root.gap) / 2
        width: parent.width
        height: (parent.height - root.gap) / 2
        radius: root.tileRadius
        color: root.focusedFill
        border.color: HydraColor.mPrimary
        border.width: Math.max(1, Math.round(Style.borderS))
      }
    }

    Rectangle {
      x: parent.width * 0.68
      y: 0
      width: parent.width * 0.42
      height: parent.height
      radius: root.tileRadius
      color: root.windowFill
      border.color: root.windowBorder
      border.width: Math.max(1, Math.round(Style.borderS))
    }
  }

  // Dwindle: every new window splits the focused pane, leaving recursive tiles.
  Item {
    anchors.fill: screen
    anchors.margins: screen.inset
    visible: root.activeMode === "dwindle"

    Rectangle {
      id: dwindleLeft
      x: 0
      y: 0
      width: (parent.width - root.gap) * 0.48
      height: parent.height
      radius: root.tileRadius
      color: root.windowFill
      border.color: root.windowBorder
      border.width: Math.max(1, Math.round(Style.borderS))
    }

    Rectangle {
      id: dwindleTop
      x: dwindleLeft.width + root.gap
      y: 0
      width: parent.width - dwindleLeft.width - root.gap
      height: (parent.height - root.gap) * 0.46
      radius: root.tileRadius
      color: root.windowFill
      border.color: root.windowBorder
      border.width: Math.max(1, Math.round(Style.borderS))
    }

    Rectangle {
      id: dwindleBottomLeft
      x: dwindleLeft.width + root.gap
      y: dwindleTop.height + root.gap
      width: (parent.width - dwindleLeft.width - root.gap - root.gap) / 2
      height: parent.height - dwindleTop.height - root.gap
      radius: root.tileRadius
      color: root.windowFill
      border.color: root.windowBorder
      border.width: Math.max(1, Math.round(Style.borderS))
    }

    Rectangle {
      x: dwindleBottomLeft.x + dwindleBottomLeft.width + root.gap
      y: dwindleBottomLeft.y
      width: dwindleBottomLeft.width
      height: dwindleBottomLeft.height
      radius: root.tileRadius
      color: root.focusedFill
      border.color: HydraColor.mPrimary
      border.width: Math.max(1, Math.round(Style.borderS))
    }
  }

  // Master: one large main window with the remaining windows stacked beside it.
  Item {
    anchors.fill: screen
    anchors.margins: screen.inset
    visible: root.activeMode === "master"

    Rectangle {
      id: masterMain
      x: 0
      y: 0
      width: (parent.width - root.gap) * 0.60
      height: parent.height
      radius: root.tileRadius
      color: root.focusedFill
      border.color: HydraColor.mPrimary
      border.width: Math.max(1, Math.round(Style.borderS))
    }

    Rectangle {
      id: masterTop
      x: masterMain.width + root.gap
      y: 0
      width: parent.width - masterMain.width - root.gap
      height: (parent.height - root.gap) / 2
      radius: root.tileRadius
      color: root.windowFill
      border.color: root.windowBorder
      border.width: Math.max(1, Math.round(Style.borderS))
    }

    Rectangle {
      x: masterMain.width + root.gap
      y: masterTop.height + root.gap
      width: parent.width - masterMain.width - root.gap
      height: (parent.height - root.gap) / 2
      radius: root.tileRadius
      color: root.windowFill
      border.color: root.windowBorder
      border.width: Math.max(1, Math.round(Style.borderS))
    }
  }

  // Stacking: floating windows overlap freely and keep a title-bar mark.
  Item {
    anchors.fill: screen
    anchors.margins: screen.inset
    visible: root.activeMode === "stacking"

    Rectangle {
      id: stackBack
      x: parent.width * 0.02
      y: parent.height * 0.08
      width: parent.width * 0.56
      height: parent.height * 0.66
      radius: Math.min(Style.iRadiusS, root.tileRadius * 1.6)
      color: root.windowFill
      border.color: root.windowBorder
      border.width: Math.max(1, Math.round(Style.borderS))

      Rectangle {
        x: Math.max(2, Math.round(parent.width * 0.10))
        y: Math.max(2, Math.round(parent.height * 0.14))
        width: Math.max(4, Math.round(parent.width * 0.28))
        height: Math.max(2, Math.round(parent.height * 0.14))
        radius: height / 2
        color: Qt.alpha(HydraColor.mOnSurfaceVariant, 0.55)
      }
    }

    Rectangle {
      id: stackMiddle
      x: parent.width * 0.22
      y: parent.height * 0.20
      width: parent.width * 0.56
      height: parent.height * 0.66
      radius: Math.min(Style.iRadiusS, root.tileRadius * 1.6)
      color: root.windowFill
      border.color: root.windowBorder
      border.width: Math.max(1, Math.round(Style.borderS))

      Rectangle {
        x: Math.max(2, Math.round(parent.width * 0.10))
        y: Math.max(2, Math.round(parent.height * 0.14))
        width: Math.max(4, Math.round(parent.width * 0.28))
        height: Math.max(2, Math.round(parent.height * 0.14))
        radius: height / 2
        color: Qt.alpha(HydraColor.mOnSurfaceVariant, 0.55)
      }
    }

    Rectangle {
      id: stackFront
      x: parent.width * 0.40
      y: parent.height * 0.32
      width: parent.width * 0.52
      height: parent.height * 0.60
      radius: Math.min(Style.iRadiusS, root.tileRadius * 1.6)
      color: root.focusedFill
      border.color: HydraColor.mPrimary
      border.width: Math.max(1, Math.round(Style.borderS))

      Rectangle {
        x: Math.max(2, Math.round(parent.width * 0.10))
        y: Math.max(2, Math.round(parent.height * 0.14))
        width: Math.max(4, Math.round(parent.width * 0.28))
        height: Math.max(2, Math.round(parent.height * 0.14))
        radius: height / 2
        color: HydraColor.mOnPrimaryContainer
      }
    }
  }
}
