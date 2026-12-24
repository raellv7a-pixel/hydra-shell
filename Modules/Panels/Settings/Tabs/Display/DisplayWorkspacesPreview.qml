pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

// Dynamic workspace illustration for the current output policy. The strip
// mirrors quantity, names, axis, wrap-around and minimum values; wrap/axis are
// also written in text and never rely on colour or motion alone.
NMaterialSurface {
  id: root

  property string mode: "dynamic" // dynamic | global | count | names
  property int count: 4
  property var names: []
  property bool cyclic: false
  property string axis: "horizontal"
  property int minimum: 0
  property string layoutMode: ""
  property bool showCaption: true
  property bool showAxisAndCycle: true

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  Layout.preferredHeight: content.implicitHeight + Style.margin2M

  color: HydraColor.mSurfaceContainerLow
  radius: Style.iRadiusM

  readonly property bool isVertical: String(root.axis).toLowerCase() === "vertical"
  readonly property int maxTiles: root.isVertical ? 4 : 8
  readonly property var nameList: Array.isArray(root.names) ? root.names.map(String).filter(function (item) {
    return item.trim() !== "";
  }) : []
  readonly property int sourceCount: root.mode === "names"
    ? Math.max(1, root.nameList.length)
    : Math.max(1, Math.min(64, Math.round(root.count || 1)))
  readonly property int shownCount: Math.min(root.sourceCount, root.maxTiles)
  readonly property int overflowCount: root.mode === "dynamic" || root.mode === "global"
    ? 0 : Math.max(0, root.sourceCount - root.shownCount)
  readonly property real tileWidth: Math.round((root.mode === "names" ? 78 : 44) * Style.uiScaleRatio)
  readonly property real tileHeight: Math.round(30 * Style.uiScaleRatio)
  readonly property int columns: root.isVertical
    ? 1
    : Math.max(1, Math.min(root.tiles.length, Math.floor((Math.max(1, root.width - Style.margin2M) + Style.marginXS) / (root.tileWidth + Style.marginXS))))
  readonly property var tiles: {
    var items = [];
    if (root.mode === "dynamic") {
      for (var d = 0; d < 4; ++d)
        items.push({ key: "dynamic-" + d, label: String(d + 1), active: d === 0, tail: false });
      items.push({ key: "dynamic-tail", label: "+", active: false, tail: true });
      return items;
    }
    if (root.mode === "global") {
      for (var g = 0; g < 4; ++g)
        items.push({ key: "global-" + g, label: String(g + 1), active: g === 0, tail: false });
      return items;
    }
    for (var i = 0; i < root.shownCount; ++i) {
      var label = root.mode === "names" && i < root.nameList.length
        ? root.nameList[i]
        : String(i + 1);
      items.push({ key: "ws-" + i, label: label, active: i === 0, tail: false });
    }
    if (root.overflowCount > 0) {
      items.push({
        key: "overflow",
        label: I18n.tr("panels.display.spaces-more", { "count": String(root.overflowCount) }),
        active: false,
        tail: true
      });
    }
    return items;
  }

  readonly property string policyText: {
    if (root.mode === "names") {
      return I18n.tr("panels.display.spaces-mode-names", {
                       "count": String(root.sourceCount),
                       "names": root.nameList.join(", ")
                     });
    }
    if (root.mode === "count")
      return I18n.tr("panels.display.spaces-mode-count", { "count": String(root.sourceCount) });
    if (root.mode === "global")
      return I18n.tr("panels.display.spaces-mode-global");
    return I18n.tr("panels.display.spaces-mode-dynamic");
  }

  readonly property string detailText: {
    var parts = [];
    if (root.showAxisAndCycle) {
      parts.push(I18n.tr(root.isVertical ? "panels.display.spaces-axis-vertical" : "panels.display.spaces-axis-horizontal"));
      parts.push(I18n.tr(root.cyclic ? "panels.display.spaces-cyclic-on" : "panels.display.spaces-cyclic-off"));
    }
    if (root.minimum > 0)
      parts.push(I18n.tr("panels.display.spaces-minimum", { "count": String(root.minimum) }));
    return parts.join(" · ");
  }

  ColumnLayout {
    id: content
    anchors.fill: parent
    anchors.margins: Style.marginM
    spacing: Style.marginS

    GridLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      columns: root.columns
      columnSpacing: Style.marginXS
      rowSpacing: Style.marginXS

      Repeater {
        model: root.tiles

        delegate: Rectangle {
          id: tile

          required property var modelData

          Layout.preferredWidth: root.isVertical
            ? Math.min(Math.round(150 * Style.uiScaleRatio), Math.max(Math.round(64 * Style.uiScaleRatio), root.width - Style.margin2M))
            : root.tileWidth
          Layout.preferredHeight: root.tileHeight
          Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
          radius: Math.min(Style.iRadiusXS, height / 3)
          color: tile.modelData.tail
            ? Qt.alpha(HydraColor.mSurfaceContainerHighest, 0.65)
            : tile.modelData.active
              ? Qt.alpha(HydraColor.mPrimary, 0.24)
              : HydraColor.mSurfaceContainerHigh
          border.width: tile.modelData.active ? Style.borderM : Style.borderS
          border.color: tile.modelData.tail
            ? Qt.alpha(HydraColor.mOutline, 0.45)
            : tile.modelData.active
              ? HydraColor.mPrimary
              : Qt.alpha(HydraColor.mOutline, 0.28)

          Accessible.ignored: true

          NText {
            anchors.centerIn: parent
            width: Math.max(0, parent.width - Style.margin2XS)
            text: tile.modelData.label
            pointSize: Style.fontSizeXS
            color: tile.modelData.active ? HydraColor.mOnSurface : HydraColor.mOnSurfaceVariant
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            maximumLineCount: 1
            Accessible.ignored: true
          }
        }
      }
    }

    RowLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginXS
      visible: root.showCaption

      NIcon {
        visible: root.isVertical
        icon: "columns"
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        Accessible.ignored: true
      }

      NIcon {
        visible: root.cyclic
        icon: "repeat"
        pointSize: Style.fontSizeS
        color: HydraColor.mPrimary
        Accessible.ignored: true
      }

      NText {
        Layout.fillWidth: true
        text: root.policyText
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }

    NText {
      Layout.fillWidth: true
      visible: root.showCaption && root.detailText !== ""
      text: root.detailText
      pointSize: Style.fontSizeXS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }
}
