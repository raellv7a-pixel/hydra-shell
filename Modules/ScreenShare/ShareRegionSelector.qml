import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Widgets

Scope {
  id: root

  property bool active: false
  property string outputName: ""
  property var targetScreen: null
  readonly property color scrimColor: Qt.rgba(0, 0, 0, 0.55)

  signal selected(var selection)
  signal cancelled()

  function begin(name) {
    if (root.active)
      return false;
    if (typeof name !== "string" || name === "")
      return false;
    const screens = Quickshell.screens || [];
    const screen = screens.find(item => item.name === name);
    if (!screen)
      return false;
    root.outputName = name;
    root.targetScreen = screen;
    root.active = true;
    return true;
  }

  function cancel() {
    if (!root.active)
      return;
    root.active = false;
    root.cancelled();
  }

  function _commit(x, y, width, height, screenWidth, screenHeight) {
    if (!root.active)
      return;
    const maxX = Math.max(0, Math.floor(screenWidth));
    const maxY = Math.max(0, Math.floor(screenHeight));
    const x0 = Math.max(0, Math.min(maxX, Math.round(x)));
    const y0 = Math.max(0, Math.min(maxY, Math.round(y)));
    const x1 = Math.max(0, Math.min(maxX, Math.round(x + width)));
    const y1 = Math.max(0, Math.min(maxY, Math.round(y + height)));
    const regionWidth = x1 - x0;
    const regionHeight = y1 - y0;
    if (regionWidth < 1 || regionHeight < 1) {
      cancel();
      return;
    }
    const selection = {
      kind: "region",
      output: root.outputName,
      x: x0,
      y: y0,
      width: regionWidth,
      height: regionHeight
    };
    root.active = false;
    root.selected(selection);
  }

  Loader {
    id: overlayLoader
    active: root.active

    sourceComponent: Component {
      PanelWindow {
        id: overlay

        screen: root.targetScreen
        visible: true
        color: "transparent"
        anchors {
          left: true
          right: true
          top: true
          bottom: true
        }
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "hydra-share-region-selector"

        property real startX: 0
        property real startY: 0
        property real cursorX: 0
        property real cursorY: 0
        property real selX: 0
        property real selY: 0
        property real selW: 0
        property real selH: 0
        property bool dragging: false
        readonly property bool hasSelection: dragging && selW >= 1 && selH >= 1

        function clampX(value) { return Math.max(0, Math.min(width, value)); }
        function clampY(value) { return Math.max(0, Math.min(height, value)); }
        function updateSelection(px, py) {
          cursorX = clampX(px);
          cursorY = clampY(py);
          if (!dragging)
            return;
          selX = Math.min(startX, cursorX);
          selY = Math.min(startY, cursorY);
          selW = Math.abs(cursorX - startX);
          selH = Math.abs(cursorY - startY);
        }

        Shortcut {
          sequence: "Escape"
          enabled: root.active
          onActivated: root.cancel()
        }

        FocusScope {
          id: surface
          anchors.fill: parent
          focus: true
          Component.onCompleted: forceActiveFocus()
          Keys.onEscapePressed: function (event) {
            root.cancel();
            event.accepted = true;
          }

          Rectangle {
            anchors.fill: parent
            visible: !overlay.hasSelection
            color: root.scrimColor
          }
          Rectangle {
            visible: overlay.hasSelection
            x: 0
            y: 0
            width: parent.width
            height: overlay.selY
            color: root.scrimColor
          }
          Rectangle {
            visible: overlay.hasSelection
            x: 0
            y: overlay.selY + overlay.selH
            width: parent.width
            height: Math.max(0, parent.height - (overlay.selY + overlay.selH))
            color: root.scrimColor
          }
          Rectangle {
            visible: overlay.hasSelection
            x: 0
            y: overlay.selY
            width: overlay.selX
            height: overlay.selH
            color: root.scrimColor
          }
          Rectangle {
            visible: overlay.hasSelection
            x: overlay.selX + overlay.selW
            y: overlay.selY
            width: Math.max(0, parent.width - (overlay.selX + overlay.selW))
            height: overlay.selH
            color: root.scrimColor
          }

          Item {
            id: selectionFrame
            visible: overlay.hasSelection
            z: 5
            x: overlay.selX
            y: overlay.selY
            width: overlay.selW
            height: overlay.selH

            Rectangle {
              anchors.fill: parent
              color: "transparent"
              border.color: HydraColor.mPrimary
              border.width: Style.borderM
            }

            Repeater {
              model: 4
              delegate: Rectangle {
                required property int index
                readonly property bool isRight: index % 2 === 1
                readonly property bool isBottom: index >= 2
                width: Math.max(6, Style.marginS)
                height: width
                radius: width / 2
                color: HydraColor.mPrimary
                border.color: HydraColor.mSurface
                border.width: Style.borderS
                x: isRight ? selectionFrame.width - width / 2 : -width / 2
                y: isBottom ? selectionFrame.height - height / 2 : -height / 2
              }
            }
          }

          Rectangle {
            id: sizeBadge
            visible: overlay.hasSelection
            z: 6
            width: sizeText.implicitWidth + Style.margin2M
            height: sizeText.implicitHeight + Style.margin2XS
            radius: height / 2
            color: HydraColor.mSurfaceContainerHigh
            x: Math.max(Style.marginXS, Math.min(overlay.selX + (overlay.selW - width) / 2, overlay.width - width - Style.marginXS))
            y: overlay.selY > height + Style.marginM
              ? overlay.selY - height - Style.marginS
              : Math.min(overlay.height - height - Style.marginXS, overlay.selY + overlay.selH + Style.marginS)

            NText {
              id: sizeText
              anchors.centerIn: parent
              text: Math.round(overlay.selW) + " × " + Math.round(overlay.selH)
              pointSize: Style.fontSizeS
              font.weight: Style.fontWeightSemiBold
              color: HydraColor.mOnSurface
            }
          }

          Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Style.marginXL
            z: 20
            width: hintRow.implicitWidth + Style.margin2L
            height: hintRow.implicitHeight + Style.margin2M
            radius: height / 2
            color: HydraColor.mSurfaceContainerHigh

            RowLayout {
              id: hintRow
              anchors.centerIn: parent
              spacing: Style.marginS

              NText {
                text: I18n.tr("screen-share.region-selector.drag")
                pointSize: Style.fontSizeS
                font.weight: Style.fontWeightSemiBold
                color: HydraColor.mOnSurface
              }
              NText {
                text: I18n.tr("screen-share.region-selector.toSelect")
                pointSize: Style.fontSizeS
                color: HydraColor.mOnSurfaceVariant
              }
              Rectangle {
                Layout.preferredWidth: Style.borderS
                Layout.preferredHeight: Style.fontSizeL
                Layout.alignment: Qt.AlignVCenter
                color: HydraColor.mOutline
              }
              NText {
                text: I18n.tr("screen-share.region-selector.esc")
                pointSize: Style.fontSizeS
                font.weight: Style.fontWeightSemiBold
                color: HydraColor.mOnSurface
              }
              NText {
                text: I18n.tr("screen-share.region-selector.toCancel")
                pointSize: Style.fontSizeS
                color: HydraColor.mOnSurfaceVariant
              }
            }
          }

          MouseArea {
            anchors.fill: parent
            z: 10
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.CrossCursor
            onPressed: function (mouse) {
              if (mouse.button !== Qt.LeftButton)
                return;
              overlay.startX = overlay.clampX(mouse.x);
              overlay.startY = overlay.clampY(mouse.y);
              overlay.cursorX = overlay.startX;
              overlay.cursorY = overlay.startY;
              overlay.selX = overlay.startX;
              overlay.selY = overlay.startY;
              overlay.selW = 0;
              overlay.selH = 0;
              overlay.dragging = true;
            }
            onPositionChanged: function (mouse) {
              overlay.updateSelection(mouse.x, mouse.y);
            }
            onReleased: function (mouse) {
              if (mouse.button !== Qt.LeftButton || !overlay.dragging)
                return;
              overlay.updateSelection(mouse.x, mouse.y);
              overlay.dragging = false;
              root._commit(overlay.selX, overlay.selY, overlay.selW, overlay.selH, overlay.width, overlay.height);
            }
          }
        }
      }
    }
  }
}
