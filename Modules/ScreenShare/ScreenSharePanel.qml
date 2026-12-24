import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Modules.MainScreen
import qs.Services.UI
import qs.Widgets

SmartPanel {
  id: root
  preferredWidth: Math.round(760 * Style.uiScaleRatio)
  preferredHeight: Math.round(660 * Style.uiScaleRatio)
  panelAnchorLeft: isFramed
  panelAnchorHorizontalCenter: !isFramed
  panelAnchorVerticalCenter: true
  visible: isPanelVisible && !regionSelector.active
  property string sourceKind: "monitor"

  function defaultSourceKind() {
    const req = ScreenShareService.request;
    const types = req?.types || [];
    if (types.includes("monitor"))
      return "monitor";
    if (types.includes("window"))
      return "window";
    return "";
  }
  function onEscapePressed() {
    if (regionSelector.active) {
      regionSelector.cancel();
      return;
    }
    ScreenShareService.cancel();
  }
  onClosed: {
    if (regionSelector.active)
      regionSelector.cancel();
    if (ScreenShareService.panel === root)
      ScreenShareService.cancel();
  }
  Component.onDestruction: {
    if (regionSelector.active)
      regionSelector.cancel();
    if (ScreenShareService.panel === root)
      ScreenShareService.reset();
  }
  onOpened: {
    ScreenShareService.resetDynamic();
    root.sourceKind = defaultSourceKind();
    contentItem?.resetFocus();
  }

  panelContent: FocusScope {
    id: content
    focus: true
    readonly property var request: ScreenShareService.request
    readonly property var types: request?.types || []
    readonly property bool multiple: request?.multiple === true
    readonly property bool loading: !request
    readonly property var selections: ScreenShareService.selections
    readonly property bool dynamicAllowed: ScreenShareService.canDynamic
    readonly property bool canConfirm: request !== null && selections.length > 0 && !ScreenShareService.responding
    readonly property var tabs: {
      const list = [];
      if (types.includes("monitor"))
        list.push("monitor");
      if (types.includes("window"))
        list.push("window");
      if (types.includes("monitor") && request?.region === true)
        list.push("region");
      return list;
    }
    readonly property var currentSources: {
      if (root.sourceKind === "monitor")
        return request?.outputs || [];
      if (root.sourceKind === "window")
        return request?.windows || [];
      if (root.sourceKind === "region")
        return request?.outputs || [];
      return [];
    }
    property int regionReturnIndex: 0
    readonly property real gridSpanWidth: Math.max(1, (content.width > 0 ? content.width : root.preferredWidth) - 2 * Style.marginL)
    readonly property int gridColumns: Math.max(1, Math.floor(gridSpanWidth / Math.round(216 * Style.uiScaleRatio)))
    readonly property real gridCellWidth: gridSpanWidth / gridColumns
    readonly property real gridCellHeight: Math.round(190 * Style.uiScaleRatio)
    readonly property real gridMaxHeight: Math.round(380 * Style.uiScaleRatio)
    readonly property real gridHeight: {
      const rows = Math.max(1, Math.ceil(currentSources.length / gridColumns));
      return Math.min(rows * gridCellHeight, gridMaxHeight);
    }
    readonly property var selectedMonitorNames: {
      const names = [];
      const list = ScreenShareService.selections;
      for (let i = 0; i < list.length; i++) {
        if (list[i].kind === "monitor")
          names.push(labelFor(list[i]));
      }
      return names;
    }
    readonly property bool showMonitorWarning: selectedMonitorNames.length > 0
    readonly property real contentPreferredWidth: root.preferredWidth
    readonly property real contentPreferredHeight: Math.min(root.preferredHeight, mainLayout.implicitHeight + Style.margin2L)

    function outputRow(name) {
      const rows = request?.outputs || [];
      for (let i = 0; i < rows.length; i++) {
        if (rows[i].name === name)
          return rows[i];
      }
      return null;
    }
    function windowRow(identifier) {
      const rows = request?.windows || [];
      for (let i = 0; i < rows.length; i++) {
        if (rows[i].identifier === identifier)
          return rows[i];
      }
      return null;
    }
    function monitorLabel(row) {
      if (!row)
        return "";
      return row.description || row.name || "";
    }
    function windowLabel(row) {
      if (!row)
        return "";
      return row.title || row.app_id || I18n.tr("screen-share.window-fallback");
    }
    function labelFor(selection) {
      if (!selection)
        return "";
      if (selection.kind === "monitor")
        return monitorLabel(outputRow(selection.output)) || selection.output || I18n.tr("screen-share.monitor-fallback");
      if (selection.kind === "window")
        return windowLabel(windowRow(selection.identifier)) || selection.identifier || I18n.tr("screen-share.window-fallback");
      if (selection.kind === "region") {
        const row = outputRow(selection.output);
        const screen = monitorLabel(row) || selection.output || "";
        return I18n.tr("screen-share.region-summary", {"screen": screen})
          + " · " + selection.width + " × " + selection.height
          + " @ " + selection.x + ", " + selection.y;
      }
      return "";
    }
    function tabLabel(kind) {
      if (kind === "monitor")
        return I18n.tr("screen-share.tab-screens");
      if (kind === "window")
        return I18n.tr("screen-share.tab-windows");
      return I18n.tr("screen-share.tab-region");
    }
    function emptyText() {
      if (loading)
        return I18n.tr("screen-share.loading");
      if (root.sourceKind === "window")
        return I18n.tr("screen-share.no-windows");
      if (root.sourceKind === "monitor" || root.sourceKind === "region")
        return I18n.tr("screen-share.no-screens");
      return I18n.tr("screen-share.no-sources");
    }
    function summaryText() {
      if (selections.length === 0)
        return I18n.tr("screen-share.selected-none");
      if (multiple)
        return I18n.tr("screen-share.selected-count", {"count": selections.length});
      return I18n.tr("screen-share.selected-single", {"name": labelFor(selections[0])});
    }
    function regionSubtitle(row) {
      if (!row)
        return "";
      const size = (row.width ?? 0) + " × " + (row.height ?? 0);
      return size + " · " + I18n.tr("screen-share.region-select");
    }
    function monitorSubtitle(row) {
      if (!row)
        return "";
      const size = (row.width ?? 0) + " × " + (row.height ?? 0);
      return row.focused ? size + " · " + I18n.tr("screen-share.focused") : size;
    }
    function resetFocus() {
      regionReturnIndex = 0;
      grid.currentIndex = currentSources.length > 0 ? 0 : -1;
      Qt.callLater(function() {
        grid.forceActiveFocus();
      });
    }
    function restoreGridFocus() {
      if (grid.count > 0)
        grid.currentIndex = Math.min(Math.max(0, regionReturnIndex), grid.count - 1);
      Qt.callLater(function() {
        grid.forceActiveFocus();
      });
    }
    function switchTab(kind) {
      if (regionSelector.active)
        regionSelector.cancel();
      if (root.sourceKind === kind)
        return;
      root.sourceKind = kind;
      ScreenShareService.resetDynamic();
      if (!multiple)
        ScreenShareService.clearSelection();
      grid.currentIndex = currentSources.length > 0 ? 0 : -1;
      grid.positionViewAtBeginning();
      Qt.callLater(function() {
        grid.forceActiveFocus();
      });
    }
    function openRegionFor(row) {
      if (!row || !row.name || regionSelector.active)
        return;
      if (!types.includes("monitor") || request?.region !== true)
        return;
      ScreenShareService.resetDynamic();
      regionReturnIndex = Math.max(0, grid.currentIndex);
      if (!regionSelector.begin(String(row.name)))
        return;
    }
    function activateIndex(index) {
      if (index < 0 || index >= currentSources.length)
        return;
      const row = currentSources[index];
      if (!row)
        return;
      if (root.sourceKind === "region") {
        openRegionFor(row);
        return;
      }
      const value = root.sourceKind === "monitor" ? row.name : row.identifier;
      if (!value)
        return;
      ScreenShareService.toggle(root.sourceKind, value);
    }
    function removeSelection(index) {
      ScreenShareService.removeSelection(index);
    }
    function confirmSelection() {
      if (!canConfirm)
        return;
      ScreenShareService.respond(ScreenShareService.selections);
    }

    Keys.onEscapePressed: event => {
      event.accepted = true;
      if (regionSelector.active)
        regionSelector.cancel();
      else
        ScreenShareService.cancel();
    }
    Keys.onReturnPressed: event => {
      event.accepted = true;
      confirmSelection();
    }
    Keys.onEnterPressed: event => {
      event.accepted = true;
      confirmSelection();
    }

    ColumnLayout {
      id: mainLayout
      anchors.fill: parent
      anchors.margins: Style.marginL
      spacing: Style.marginM

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginM
        ColumnLayout {
          Layout.fillWidth: true
          spacing: Style.marginXS
          NText {
            Layout.fillWidth: true
            text: I18n.tr("screen-share.title")
            textFormat: Text.PlainText
            pointSize: Style.fontSizeXL
            font.weight: Style.fontWeightSemiBold
          }
          NText {
            Layout.fillWidth: true
            text: content.multiple ? I18n.tr("screen-share.subtitle-multiple") : I18n.tr("screen-share.subtitle-single")
            textFormat: Text.PlainText
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
          }
        }
      }

      Flow {
        Layout.fillWidth: true
        spacing: Style.marginS
        Repeater {
          model: content.tabs
          delegate: NButton {
            required property string modelData
            readonly property bool active: root.sourceKind === modelData
            text: content.tabLabel(modelData)
            backgroundColor: active ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainerHigh
            textColor: active ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurface
            activeFocusOnTab: true
            onClicked: content.switchTab(modelData)
          }
        }
      }

      Rectangle {
        Layout.fillWidth: true
        visible: content.showMonitorWarning
        implicitHeight: monitorWarningRow.implicitHeight + Style.margin2S
        radius: Style.radiusM
        color: HydraColor.mErrorContainer
        RowLayout {
          id: monitorWarningRow
          anchors.fill: parent
          anchors.margins: Style.marginS
          spacing: Style.marginS
          NIcon {
            Layout.alignment: Qt.AlignTop
            icon: "warning"
            pointSize: Style.fontSizeM
            color: HydraColor.mOnErrorContainer
          }
          NText {
            Layout.fillWidth: true
            text: I18n.tr("screen-share.screen-warning", {"screen": content.selectedMonitorNames.join(", ")})
            textFormat: Text.PlainText
            color: HydraColor.mOnErrorContainer
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
          }
        }
      }

      Rectangle {
        Layout.fillWidth: true
        visible: root.sourceKind === "region"
        implicitHeight: regionHintRow.implicitHeight + Style.margin2S
        radius: Style.radiusM
        color: HydraColor.mSurfaceContainerLow
        RowLayout {
          id: regionHintRow
          anchors.fill: parent
          anchors.margins: Style.marginS
          spacing: Style.marginS
          NIcon {
            Layout.alignment: Qt.AlignTop
            icon: "select"
            pointSize: Style.fontSizeM
            color: HydraColor.mOnSurfaceVariant
          }
          NText {
            Layout.fillWidth: true
            text: I18n.tr("screen-share.region-hint")
            textFormat: Text.PlainText
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
          }
        }
      }

      Rectangle {
        Layout.fillWidth: true
        visible: content.multiple && content.selections.length > 0
        Layout.preferredHeight: Math.min(selectionScroll.contentHeight + Style.margin2S, Math.round(96 * Style.uiScaleRatio))
        radius: Style.radiusM
        color: HydraColor.mSurfaceContainerLow
        clip: true
        Flickable {
          id: selectionScroll
          anchors.fill: parent
          anchors.margins: Style.marginS
          contentWidth: width
          contentHeight: selectionFlow.implicitHeight
          boundsBehavior: Flickable.StopAtBounds
          clip: true
          ScrollBar.vertical: ScrollBar {}
          Flow {
            id: selectionFlow
            width: selectionScroll.width
            spacing: Style.marginS
            Repeater {
              model: content.selections
              delegate: Rectangle {
                id: chip
                required property var modelData
                required property int index
                readonly property string label: content.labelFor(modelData)
                implicitWidth: Math.min(chipLayout.implicitWidth + Style.margin2S, selectionScroll.width)
                implicitHeight: Math.max(chipLayout.implicitHeight + Style.margin2S, Math.round(28 * Style.uiScaleRatio))
                radius: Style.iRadiusL
                color: HydraColor.mSecondaryContainer
                RowLayout {
                  id: chipLayout
                  anchors.centerIn: parent
                  spacing: Style.marginXS
                  NText {
                    Layout.maximumWidth: Math.round(210 * Style.uiScaleRatio)
                    text: chip.label
                    textFormat: Text.PlainText
                    color: HydraColor.mOnSecondaryContainer
                    pointSize: Style.fontSizeS
                    elide: Text.ElideRight
                    maximumLineCount: 1
                  }
                  NIconButton {
                    icon: "close"
                    tooltipText: I18n.tr("screen-share.remove")
                    baseSize: Style.baseWidgetSize * 0.55
                    colorBg: "transparent"
                    colorFg: HydraColor.mOnSecondaryContainer
                    colorBgHover: HydraColor.mSurfaceContainerHigh
                    colorFgHover: HydraColor.mOnSurface
                    colorBorder: "transparent"
                    colorBorderHover: "transparent"
                    activeFocusOnTab: true
                    onClicked: content.removeSelection(chip.index)
                  }
                }
              }
            }
          }
        }
      }

      Item {
        Layout.fillWidth: true
        Layout.preferredHeight: content.gridHeight
        GridView {
          id: grid
          anchors.fill: parent
          clip: true
          model: content.currentSources
          cellWidth: width > 0 ? width / content.gridColumns : content.gridCellWidth
          cellHeight: content.gridCellHeight
          currentIndex: content.currentSources.length > 0 ? 0 : -1
          focus: true
          activeFocusOnTab: true
          keyNavigationEnabled: true
          ScrollBar.vertical: ScrollBar {}
          onCountChanged: {
            if (currentIndex >= count)
              currentIndex = Math.max(0, count - 1);
          }
          Keys.onSpacePressed: event => {
            event.accepted = true;
            content.activateIndex(grid.currentIndex);
          }
          Keys.onReturnPressed: event => {
            event.accepted = true;
            content.confirmSelection();
          }
          Keys.onEnterPressed: event => {
            event.accepted = true;
            content.confirmSelection();
          }
          delegate: Item {
            id: card
            required property var modelData
            required property int index
            readonly property bool regionTab: root.sourceKind === "region"
            readonly property string cardKind: card.regionTab ? "monitor" : root.sourceKind
            readonly property string sourceValue: {
              if (root.sourceKind === "window")
                return modelData.identifier || "";
              return modelData.name || "";
            }
            readonly property bool selected: {
              const list = ScreenShareService.selections;
              const kind = card.regionTab ? "region" : root.sourceKind;
              for (let i = 0; i < list.length; i++) {
                const row = list[i];
                if (row.kind === kind && (row.output || row.identifier) === card.sourceValue)
                  return true;
              }
              return false;
            }
            width: grid.cellWidth
            height: grid.cellHeight
            NStateLayer {
              anchors.fill: parent
              anchors.margins: Style.marginXS
              radius: Style.radiusM
              baseColor: card.selected ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainerLow
              stateColor: card.selected ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurface
              hovering: pointer.containsMouse
              pressed: pointer.pressed
              focusVisible: grid.activeFocus && grid.currentIndex === card.index
              border.width: card.selected ? Style.borderM : Style.borderS
              border.color: card.selected ? HydraColor.mPrimary : HydraColor.mOutline
              Item {
                anchors.fill: parent
                anchors.margins: Style.marginM
                ColumnLayout {
                  anchors.fill: parent
                  spacing: Style.marginS
                  Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: Math.round(64 * Style.uiScaleRatio)
                    clip: true
                    SharePreview {
                      anchors.fill: parent
                      sourceKind: card.cardKind
                      sourceRow: card.modelData
                      visible: card.y < grid.contentY + grid.height
                        && card.y + card.height > grid.contentY
                        && card.x < grid.contentX + grid.width
                        && card.x + card.width > grid.contentX
                    }
                    Rectangle {
                      visible: card.selected
                      anchors.top: parent.top
                      anchors.right: parent.right
                      anchors.margins: Style.marginXS
                      width: Math.round(24 * Style.uiScaleRatio)
                      height: width
                      radius: width / 2
                      color: HydraColor.mPrimary
                      NIcon {
                        anchors.centerIn: parent
                        icon: "check"
                        pointSize: Style.fontSizeS
                        color: HydraColor.mOnPrimary
                      }
                    }
                  }
                  NText {
                    Layout.fillWidth: true
                    text: root.sourceKind === "window" ? content.windowLabel(card.modelData) : (content.monitorLabel(card.modelData) || I18n.tr("screen-share.monitor-fallback"))
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    font.weight: Style.fontWeightSemiBold
                  }
                  NText {
                    Layout.fillWidth: true
                    text: {
                      if (root.sourceKind === "window")
                        return card.modelData.app_id || I18n.tr("screen-share.no-app");
                      if (root.sourceKind === "region")
                        return content.regionSubtitle(card.modelData);
                      return content.monitorSubtitle(card.modelData);
                    }
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    color: HydraColor.mOnSurfaceVariant
                    pointSize: Style.fontSizeS
                  }
                }
              }
            }
            MouseArea {
              id: pointer
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                grid.currentIndex = card.index;
                grid.forceActiveFocus();
                content.activateIndex(card.index);
              }
            }
          }
        }
        NText {
          anchors.centerIn: parent
          width: parent.width - Style.margin2L
          visible: grid.count === 0
          horizontalAlignment: Text.AlignHCenter
          text: content.emptyText()
          textFormat: Text.PlainText
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
        }
      }

      NToggle {
        visible: content.dynamicAllowed
        Layout.fillWidth: true
        label: I18n.tr("screen-share.dynamic")
        description: I18n.tr("screen-share.dynamic-description")
        icon: "refresh"
        checked: ScreenShareService.dynamic
        onToggled: checked => ScreenShareService.setDynamic(checked)
      }

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginS
        NText {
          Layout.fillWidth: true
          text: content.summaryText()
          textFormat: Text.PlainText
          color: HydraColor.mOnSurfaceVariant
          elide: Text.ElideRight
          maximumLineCount: 1
          pointSize: Style.fontSizeS
        }
        NButton {
          text: I18n.tr("screen-share.cancel")
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mOnSurface
          activeFocusOnTab: true
          onClicked: ScreenShareService.cancel()
        }
        NButton {
          text: I18n.tr("screen-share.confirm")
          enabled: content.canConfirm
          activeFocusOnTab: true
          onClicked: content.confirmSelection()
        }
      }
    }
  }

  ShareRegionSelector {
    id: regionSelector
    onSelected: selection => {
      if (ScreenShareService.setRegion(selection))
        root.contentItem?.restoreGridFocus();
    }
    onCancelled: root.contentItem?.restoreGridFocus()
  }
}
