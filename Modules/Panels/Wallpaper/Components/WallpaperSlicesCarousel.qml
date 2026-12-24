import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import qs.Commons
import qs.Services.UI
import qs.Widgets

// Slanted slice carousel shown above the desktop stage. Seven persistent
// slots (three slices per side) keep their item identity while the selection
// moves, so slices slide across each other instead of the strip being rebuilt.
// The window wraps around the list ends, so the hero is flanked on both sides
// even at the first or last item.
Item {
  id: root

  property var items: []
  property int currentIndex: -1
  property int slotCount: 7

  signal indexSelected(int index)
  signal itemActivated(int index)

  activeFocusOnTab: true
  Accessible.role: Accessible.List
  Accessible.name: root.selectedItem
                ? qsTr("%1, wallpaper %2 of %3").arg(root.selectedItem.name || root.selectedItem.title || "").arg(root.currentIndex + 1).arg(root.items.length)
                : qsTr("Wallpaper carousel")

  readonly property int windowRadius: Math.floor(slotCount / 2)
  readonly property var selectedItem: (currentIndex >= 0 && currentIndex < items.length) ? items[currentIndex] : null
  readonly property real scaleFactor: Style.uiScaleRatio
  readonly property real gap: Math.round(5 * scaleFactor)
  // Horizontal breathing room; also absorbs the shear overhang of the
  // outermost slices at the bottom edge.
  readonly property real edgeMargin: Math.max(Style.marginL, Math.round(root.height * 0.135) + Style.marginS)
  readonly property real usableWidth: Math.max(1, width - edgeMargin * 2)
  readonly property real sliceWidth: {
    const sideSlots = 2 * windowRadius;
    const hero = Math.max(Math.round(180 * scaleFactor), Math.min(Math.round(460 * scaleFactor), usableWidth * 0.42));
    const ideal = Math.round(110 * scaleFactor);
    const fit = Math.floor((usableWidth - hero) / sideSlots) - gap;
    return Math.max(Math.round(36 * scaleFactor), Math.min(ideal, fit));
  }
  // The hero takes what the side cards leave over, capped so it stays a
  // balanced centre card rather than swallowing the rail.
  readonly property real selectedWidth: {
    const sideSlots = 2 * windowRadius;
    const cap = Math.round(460 * scaleFactor);
    const fit = usableWidth - sideSlots * (sliceWidth + gap);
    return Math.max(Math.round(150 * scaleFactor), Math.min(cap, fit));
  }
  readonly property int columnsPerRow: 1

  property var slotAbs: []

  function resetSlotModel() {
    sliceModel.clear();
    var list = [];
    for (var i = 0; i < slotCount; i++) {
      list.push(-1);
      sliceModel.append({
                          "slotOffset": i - windowRadius,
                          "valid": false,
                          "path": "",
                          "title": "",
                          "isVideo": false,
                          "favorite": false
                        });
    }
    slotAbs = list;
  }

  function setSlot(row, role, value) {
    if (row < 0 || row >= sliceModel.count) {
      return;
    }
    sliceModel.setProperty(row, role, value);
  }

  function initializeSlots() {
    resetSlotModel();
    syncWindow();
  }

  function normalizeIndex(index) {
    if (!items || items.length === 0) {
      return -1;
    }
    return Math.max(0, Math.min(items.length - 1, index));
  }

  function syncWindow() {
    if (slotAbs.length !== slotCount || sliceModel.count !== slotCount) {
      resetSlotModel();
    }
    var center = normalizeIndex(currentIndex);
    if (center < 0) {
      for (var z = 0; z < slotCount; z++) {
        setSlot(z, "valid", false);
        setSlot(z, "path", "");
        setSlot(z, "title", "");
        setSlot(z, "isVideo", false);
        setSlot(z, "favorite", false);
        slotAbs[z] = -1;
      }
      return;
    }
    var oldAbs = slotAbs.slice();
    var kept = [];
    var freeRows = [];
    var coveredOffsets = {};
    for (var r = 0; r < slotCount; r++) {
      var abs = oldAbs[r];
      var offset = abs >= 0 ? abs - center : 999;
      var existing = (abs >= 0 && abs < items.length) ? items[abs] : null;
      if (existing && offset >= -windowRadius && offset <= windowRadius && coveredOffsets[offset] === undefined) {
        coveredOffsets[offset] = true;
        kept.push({
          "row": r,
          "abs": abs,
          "offset": offset,
          "item": existing
        });
      } else {
        freeRows.push(r);
      }
    }
    for (var k = 0; k < kept.length; k++) {
      var keep = kept[k];
      setSlot(keep.row, "slotOffset", keep.offset);
      setSlot(keep.row, "path", keep.item.path || "");
      setSlot(keep.row, "title", keep.item.name || keep.item.title || "");
      setSlot(keep.row, "isVideo", !!keep.item.isVideo);
      setSlot(keep.row, "favorite", !!keep.item.isFavorite);
      setSlot(keep.row, "valid", true);
      slotAbs[keep.row] = keep.abs;
    }
    var usedAbs = {};
    for (var u = 0; u < kept.length; u++) {
      usedAbs[kept[u].abs] = true;
    }
    var freeIdx = 0;
    // Hero first, then outward by distance so short lists stay balanced.
    var offsets = [0];
    for (var d = 1; d <= windowRadius; d++) {
      offsets.push(-d, d);
    }
    for (var oi = 0; oi < offsets.length; oi++) {
      var o = offsets[oi];
      if (coveredOffsets[o] !== undefined) {
        continue;
      }
      // A single item has nothing to wrap to: only the hero is shown.
      var absIndex = items.length > 1 ? wrapIndex(center + o) : (o === 0 ? center : -1);
      // Short lists wrap onto themselves: each wallpaper fills one slot only.
      if (absIndex < 0 || usedAbs[absIndex] === true || freeIdx >= freeRows.length) {
        continue;
      }
      usedAbs[absIndex] = true;
      var row = freeRows[freeIdx++];
      var nextItem = items[absIndex];
      setSlot(row, "slotOffset", o);
      setSlot(row, "path", nextItem.path || "");
      setSlot(row, "title", nextItem.name || nextItem.title || "");
      setSlot(row, "isVideo", !!nextItem.isVideo);
      setSlot(row, "favorite", !!nextItem.isFavorite);
      setSlot(row, "valid", true);
      slotAbs[row] = absIndex;
    }
    while (freeIdx < freeRows.length) {
      var emptyRow = freeRows[freeIdx++];
      setSlot(emptyRow, "valid", false);
      setSlot(emptyRow, "path", "");
      setSlot(emptyRow, "title", "");
      setSlot(emptyRow, "isVideo", false);
      setSlot(emptyRow, "favorite", false);
      slotAbs[emptyRow] = -1;
    }
  }

  function xForOffset(offset) {
    var center = width / 2;
    if (offset === 0) {
      return center - selectedWidth / 2;
    }
    if (offset < 0) {
      return center - selectedWidth / 2 - gap - sliceWidth - (Math.abs(offset) - 1) * (sliceWidth + gap);
    }
    return center + selectedWidth / 2 + gap + (offset - 1) * (sliceWidth + gap);
  }

  // Largest decoded thumbnail size; slices only ever show a crop of it.
  readonly property size thumbSourceSize: Qt.size(Math.min(640, Math.max(1, Math.round(selectedWidth * 1.4))), Math.min(512, Math.max(1, Math.round(height * 1.4))))

  function selectSlot(row) {
    if (row < 0 || row >= slotAbs.length) {
      return;
    }
    const abs = slotAbs[row];
    if (abs >= 0 && abs < items.length) {
      indexSelected(abs);
    }
  }

  function activateSlot(row) {
    if (row < 0 || row >= slotAbs.length) {
      return;
    }
    const abs = slotAbs[row];
    if (abs >= 0 && abs < items.length) {
      itemActivated(abs);
    }
  }

  // Wraps an absolute index around both list ends.
  function wrapIndex(index) {
    const count = items ? items.length : 0;
    if (count === 0) {
      return -1;
    }
    return ((index % count) + count) % count;
  }

  function step(delta) {
    if (!items || items.length === 0) {
      return;
    }
    const count = items.length;
    var next = count > 1 ? wrapIndex((currentIndex < 0 ? 0 : currentIndex) + delta) : 0;
    if (next !== currentIndex) {
      indexSelected(next);
    }
  }

  function activateCurrent() {
    if (currentIndex >= 0 && currentIndex < items.length) {
      itemActivated(currentIndex);
    }
  }

  function sourceFor(path) {
    if (!path) {
      return "";
    }
    return path.indexOf("/") === 0 ? "file://" + path : path;
  }

  Keys.onLeftPressed: event => {
    root.step(-1);
    event.accepted = true;
  }

  Keys.onRightPressed: event => {
    root.step(1);
    event.accepted = true;
  }

  WheelHandler {
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    onWheel: event => {
               const delta = event.angleDelta.y !== 0 ? event.angleDelta.y : event.pixelDelta.y;
               if (delta === 0) {
                 return;
               }
               root.step(delta < 0 ? 1 : -1);
               event.accepted = true;
             }
  }

  ListModel {
    id: sliceModel
  }

  Repeater {
    model: sliceModel

    Item {
      id: slice

      required property int index
      required property int slotOffset
      required property bool valid
      required property string path
      required property string title
      required property bool isVideo
      required property bool favorite

      // Slices reused for a wrapped neighbour must not glide across the hero.
      property bool slide: true
      property bool hovered: false
      property var previousOffset: null

      property var thumbState: ({
                                   "alive": true,
                                   "path": "",
                                   "requestId": 0
                                 })

      readonly property bool selected: slotOffset === 0
      readonly property real distance: Math.abs(slotOffset)
      readonly property real heightRatio: {
        const ratios = [1.0, 0.92, 0.85, 0.78];
        return ratios[Math.min(distance, ratios.length - 1)];
      }
      readonly property real sliceHeight: Math.max(1, Math.round(root.height * heightRatio))
      readonly property real yOffset: Math.round((root.height - sliceHeight) / 2)
      readonly property real hoverLift: (hovered && valid) ? Math.max(2, Math.round(4 * root.scaleFactor)) : 0

      visible: valid && distance <= root.windowRadius
      width: selected ? root.selectedWidth : root.sliceWidth
      height: sliceHeight
      x: root.xForOffset(slotOffset)
      y: yOffset - hoverLift
      z: selected ? 20 : (hovered ? 15 : 10 - distance)
      opacity: valid && distance <= root.windowRadius ? (selected ? 1 : (hovered ? Math.max(0.72, 1 - distance * 0.05) : Math.max(0.42, 1 - distance * 0.11))) : 0

      onVisibleChanged: {
        if (!visible) {
          hovered = false;
        }
      }

      Behavior on x {
        enabled: Style.motionEnabled && slice.slide
        NumberAnimation {
          duration: Style.animationSlow
          easing.type: Easing.OutCubic
        }
      }
      onSlotOffsetChanged: {
        const jumped = previousOffset !== null && Math.abs(slotOffset - previousOffset) > 1;
        previousOffset = slotOffset;
        if (!jumped) {
          return;
        }
        slide = false;
        x = Qt.binding(() => root.xForOffset(slotOffset));
        slide = true;
      }

      Behavior on width {
        enabled: Style.motionEnabled && slice.slide
        NumberAnimation {
          duration: Style.animationSlow
          easing.type: Easing.OutCubic
        }
      }
      Behavior on height {
        enabled: Style.motionEnabled
        NumberAnimation {
          duration: Style.animationSlow
          easing.type: Easing.OutCubic
        }
      }
      Behavior on y {
        enabled: Style.motionEnabled
        NumberAnimation {
          duration: Style.animationSlow
          easing.type: Easing.OutCubic
        }
      }
      Behavior on opacity {
        enabled: Style.motionEnabled
        NumberAnimation {
          duration: Style.animationNormal
          easing.type: Easing.OutCubic
        }
      }

      Item {
        id: cardLayer

        anchors.fill: parent
        layer.enabled: true
        layer.effect: MultiEffect {
          maskEnabled: true
          maskThresholdMin: 0.9
          maskSpreadAtMin: 0.12
          maskSource: ShaderEffectSource {
            sourceItem: Rectangle {
              width: cardLayer.width
              height: cardLayer.height
              radius: Style.radiusM
              color: "white"
            }
          }
        }

        Rectangle {
          anchors.fill: parent
          color: HydraColor.mSurfaceContainer
        }

        Image {
          anchors.fill: parent
          source: slice.isVideo ? "" : root.sourceFor(slice.path)
          sourceSize: root.thumbSourceSize
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
          cache: true
          smooth: true
          visible: !slice.isVideo
        }

        // Video thumbnails need a cached frame; the still image above stays
        // empty for clips so fall back to the icon plate until one is resolved.
        Rectangle {
          anchors.fill: parent
          visible: slice.isVideo
          color: HydraColor.mSurfaceContainerHigh
          opacity: 0.92

          NIcon {
            anchors.centerIn: parent
            visible: slice.isVideo
            icon: "player-play"
            pointSize: slice.selected ? Style.fontSizeXL : Style.fontSizeL
            color: HydraColor.mOnSurfaceVariant
          }
        }

        Image {
          id: videoThumb
          anchors.fill: parent
          visible: slice.isVideo && status === Image.Ready
          sourceSize: root.thumbSourceSize
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
          source: ""
        }

        Rectangle {
          anchors.fill: parent
          color: HydraColor.mShadow
          opacity: slice.selected ? 0.0 : (slice.hovered ? 0.06 : 0.18)
        }

        // Selection frame
        Rectangle {
          anchors.fill: parent
          radius: Style.radiusM
          color: "transparent"
          border.width: slice.selected ? Math.max(Style.borderM, 2) : Style.borderS
          border.color: slice.selected ? HydraColor.mPrimary : Qt.alpha(HydraColor.mOnSurface, 0.28)
        }

        // Keyboard focus ring on the active selection
        Rectangle {
          anchors.fill: parent
          radius: Style.radiusM
          visible: slice.selected && root.activeFocus
          color: Qt.alpha(HydraColor.mPrimary, 0.10)
          border.width: Math.max(Style.borderM, 3)
          border.color: HydraColor.mPrimary
          z: 6
        }

        // Compact caption capsule on the selected slice; inverse shear keeps
        // it horizontal inside the slanted tile.
        Rectangle {
          id: captionCapsule

          visible: slice.selected
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.bottom: parent.bottom
          anchors.bottomMargin: Math.round(10 * root.scaleFactor)
          width: captionRow.implicitWidth + Math.round(22 * root.scaleFactor)
          height: Math.round(28 * root.scaleFactor)
          radius: height / 2
          color: Qt.alpha(HydraColor.mShadow, 0.78)
          z: 5

          transform: Matrix4x4 {
            matrix: Qt.matrix4x4(1, 0.27, 0, -0.27 * captionCapsule.height / 2, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
          }

          Row {
            id: captionRow

            anchors.centerIn: parent
            spacing: Math.round(6 * root.scaleFactor)

            NText {
              text: (root.currentIndex + 1) + " / " + root.items.length
              pointSize: Style.fontSizeXS
              color: "#FFFFFF"
              verticalAlignment: Text.AlignVCenter
            }

            NIcon {
              visible: slice.favorite
              icon: "star-filled"
              pointSize: Style.fontSizeXS
              color: "#FFFFFF"
            }

            NIcon {
              visible: slice.isVideo
              icon: "player-play"
              pointSize: Style.fontSizeXS
              color: "#FFFFFF"
            }
          }
        }
      }

      // Uniform horizontal shear around the vertical center, applied to every
      // slice including the selected one.
      transform: Matrix4x4 {
        matrix: Qt.matrix4x4(1, -0.27, 0, 0.27 * slice.height / 2, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
      }

      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton
        hoverEnabled: true
        onClicked: {
          root.forceActiveFocus();
          root.selectSlot(slice.index);
        }
        onDoubleClicked: root.activateSlot(slice.index)
        onContainsMouseChanged: slice.hovered = containsMouse
      }

      function refreshVideoThumb() {
        const state = slice.thumbState;
        if (!state) {
          return;
        }
        const requestedPath = path;
        state.requestId = (state.requestId || 0) + 1;
        const requestId = state.requestId;
        state.path = requestedPath;
        videoThumb.source = "";
        if (!isVideo || requestedPath === "") {
          return;
        }
        ImageCacheService.getThumbnail(requestedPath, function (thumb, success) {
          if (!state.alive || state.requestId !== requestId || !success || thumb === "") {
            return;
          }
          videoThumb.source = thumb.indexOf("/") === 0 ? "file://" + thumb : thumb;
        });
      }

      Component.onCompleted: refreshVideoThumb()
      Component.onDestruction: {
        slice.thumbState.alive = false;
        slice.thumbState.requestId = (slice.thumbState.requestId || 0) + 1;
      }
      onPathChanged: refreshVideoThumb()
      onIsVideoChanged: refreshVideoThumb()
    }
  }

  Component.onCompleted: {
    initializeSlots();
  }

  onSlotCountChanged: initializeSlots()
  onItemsChanged: syncWindow()
  onCurrentIndexChanged: syncWindow()

  Connections {
    target: WallpaperService

    function onFavoritesChanged() {
      root.syncWindow();
    }
  }
}
