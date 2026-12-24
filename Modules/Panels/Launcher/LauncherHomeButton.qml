import QtQuick
import QtQuick.Controls.Basic
import qs.Commons
import qs.Widgets

Button {
  id: root
  required property var launcher
  property color surface: Luminous.surface
  property color foreground: HydraColor.mOnSurface
  property real cornerRadius: Style.radiusL
  property bool pressFeedback: false
  property bool raisedSurface: false
  // Drag/drop: when draggable the owning surface receives pointer moves in
  // launcher coordinates and resolves folder/reorder targets centrally.
  property bool draggable: false
  property var dragItem: null
  property string dragKind: "app"
  property string dragFolderId: ""
  property string dragChildId: ""
  // Direct pin/reorder affordances used by keyboard handling.
  property var pinItem: null
  property var reorderContext: null
  property bool createdHighlight: false
  signal contextRequested
  focusPolicy: Qt.StrongFocus
  hoverEnabled: !Settings.data.appLauncher.ignoreMouseInput
  padding: launcher.metrics.padding
  topPadding: launcher.metrics.gapS
  bottomPadding: launcher.metrics.gapS
  Accessible.name: text
  scale: root.pressFeedback && root.down && Luminous.motion ? 0.985 : 1
  Behavior on scale {
    enabled: root.pressFeedback && Luminous.motion
    ScaleAnimator { duration: Luminous.fast; easing.type: Easing.OutCubic }
  }
  NDropShadow {
    z: -2
    anchors.fill: root.background
    source: root.background
    visible: root.raisedSurface && root.visible
    autoPaddingEnabled: true
    shadowColor: HydraColor.mShadow
    shadowOpacity: Style.shadowOpacity * Style.opacityLight
    shadowHorizontalOffset: 0
    shadowVerticalOffset: Style.marginXXS
  }
  background: NStateLayer {
    radius: root.cornerRadius
    baseColor: Style.materialFill(root.surface)
    stateColor: root.foreground
    focusColor: Luminous.accent
    hovering: root.hovered && root.enabled
    pressed: root.down && root.enabled
    focusVisible: root.visualFocus
  }
  contentItem: NText {
    text: root.text
    color: root.foreground
    font.weight: Style.fontWeightSemiBold
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
  }
  TapHandler {
    acceptedButtons: Qt.RightButton
    enabled: !Settings.data.appLauncher.ignoreMouseInput
    onTapped: root.contextRequested()
  }
  DragHandler {
    id: appDrag
    target: null
    enabled: root.draggable && !Settings.data.appLauncher.ignoreMouseInput && root.enabled
    acceptedButtons: Qt.LeftButton
    dragThreshold: 8
    grabPermissions: PointerHandler.CanTakeOverFromAnything | PointerHandler.ApprovesTakeOverByAnything
    onActiveChanged: {
      if (!root.launcher)
        return;
      if (active) {
        const point = root.mapToItem(root.launcher, appDrag.centroid.position.x, appDrag.centroid.position.y);
        root.launcher.beginAppDrag(root.dragItem, root.dragKind, root.dragFolderId, root.dragChildId, point);
      } else if (root.launcher.dragActive) {
        root.launcher.endAppDrag();
      }
    }
    onCentroidChanged: {
      if (active && root.launcher && root.launcher.dragActive) {
        const point = root.mapToItem(root.launcher, appDrag.centroid.position.x, appDrag.centroid.position.y);
        root.launcher.updateAppDrag(point);
      }
    }
  }
  Keys.onPressed: event => {
    if (event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))) {
      root.contextRequested();
      event.accepted = true;
    } else
      root.launcher.handleHomeItemKey(event, root);
  }
  onActiveFocusChanged: if (activeFocus)
                          launcher.ensureHomeItemVisible(root)
}
