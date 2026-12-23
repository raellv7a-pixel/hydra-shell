// From Uiverse.io by Javierrocadev - https://uiverse.io/Javierrocadev/nasty-jellyfish-18
// MIT License, Copyright (c) Javierrocadev (Javier Roca)
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
import qs.Commons
import qs.Services.UI
import qs.Widgets

RowLayout {
  id: root

  property real minimumWidth: root.luminous ? 252 : 200
  property real popupHeight: 180

  property string label: ""
  property string description: ""
  property string tooltip: ""
  property var model
  property string currentKey: ""
  property string placeholder: ""
  property var defaultValue: undefined
  property string settingsPath: ""
  property real baseSize: 1.0
  property bool luminous: Luminous.inSettings(root)

  readonly property real preferredHeight: Math.round(Style.baseWidgetSize * 1.1 * root.baseSize)
  readonly property real luminousMinimumWidth: Math.round(root.minimumWidth * Style.uiScaleRatio)
  readonly property var comboBox: combo
  readonly property bool luminousActive: root.luminous && ((combo.popup !== null && combo.popup.visible) || combo.activeFocus || hoverArea.containsMouse)
  readonly property color selectionContainer: root.luminous ? HydraColor.mPrimaryContainer : HydraColor.mSecondaryContainer
  readonly property color selectionInk: root.luminous ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSecondaryContainer

  signal selected(string key)

  spacing: Style.marginL

  // Less strict comparison with != (instead of !==) so it can properly compare int vs string (ex for FPS: 30 and "30")
  readonly property bool isValueChanged: (defaultValue !== undefined) && (currentKey != defaultValue)

  readonly property string indicatorTooltip: {
    if (defaultValue === undefined)
      return "";
    var displayValue = "";
    if (defaultValue === "") {
      // Try to find the display name for empty key in the model
      var found = false;
      if (root.model) {
        if (Array.isArray(root.model)) {
          for (var i = 0; i < root.model.length; i++) {
            var item = root.model[i];
            if (item && item.key === "") {
              displayValue = item.name || I18n.tr("panels.indicator.system-default");
              found = true;
              break;
            }
          }
        } else if (typeof root.model.get === 'function') {
          for (var i = 0; i < root.itemCount(); i++) {
            var item = root.getItem(i);
            if (item && item.key === "") {
              displayValue = item.name || I18n.tr("panels.indicator.system-default");
              found = true;
              break;
            }
          }
        }
      }
      // If not found in model, show "System Default" instead of "(empty)"
      if (!found) {
        displayValue = I18n.tr("panels.indicator.system-default");
      }
    } else {
      // Try to find the display name for the default key in the model
      var found = false;
      if (root.model) {
        if (Array.isArray(root.model)) {
          for (var i = 0; i < root.model.length; i++) {
            var item = root.model[i];
            if (item && item.key === defaultValue) {
              displayValue = item.name || String(defaultValue);
              found = true;
              break;
            }
          }
        } else if (typeof root.model.get === 'function') {
          for (var i = 0; i < root.itemCount(); i++) {
            var item = root.getItem(i);
            if (item && item.key === defaultValue) {
              displayValue = item.name || String(defaultValue);
              found = true;
              break;
            }
          }
        }
      }
      if (!found) {
        displayValue = String(defaultValue);
      }
    }
    return I18n.tr("panels.indicator.default-value", {
                     "value": displayValue
                   });
  }

  function itemCount() {
    if (!root.model)
      return 0;
    if (typeof root.model.count === 'number')
      return root.model.count;
    if (Array.isArray(root.model))
      return root.model.length;
    return 0;
  }

  function getItem(index) {
    if (!root.model)
      return null;
    if (typeof root.model.get === 'function')
      return root.model.get(index);
    if (Array.isArray(root.model))
      return root.model[index];
    return null;
  }

  function findIndexByKey(key) {
    for (var i = 0; i < itemCount(); i++) {
      var item = getItem(i);
      if (item && item.key === key)
        return i;
    }
    return -1;
  }

  NLabel {
    label: root.label
    description: root.description
    showIndicator: root.isValueChanged
    indicatorTooltip: root.indicatorTooltip
  }

  ComboBox {
    id: combo

    opacity: enabled ? 1.0 : 0.6
    Layout.margins: Style.borderS
    Layout.preferredWidth: root.luminous ? root.luminousMinimumWidth : -1
    Layout.minimumWidth: root.luminous
                        ? Math.min(root.luminousMinimumWidth, Math.round(120 * Style.uiScaleRatio))
                        : Math.round(root.minimumWidth * Style.uiScaleRatio)
    Layout.fillWidth: root.luminous && root.label === "" && root.description === ""
    Layout.preferredHeight: root.luminous ? Luminous.height : Math.round(root.preferredHeight * Style.uiScaleRatio)
    model: root.model
    textRole: "name"
    currentIndex: root.findIndexByKey(root.currentKey)

    onActivated: {
      var item = root.getItem(combo.currentIndex);
      if (item && item.key !== undefined)
        root.selected(item.key);
    }

    Keys.onUpPressed: event => {
      if (combo.popup.visible) {
        if (listView.currentIndex > 0) {
          listView.currentIndex--;
          listView.positionViewAtIndex(listView.currentIndex, ListView.Contain);
        }
        event.accepted = true;
      } else {
        event.accepted = false;
      }
    }

    Keys.onDownPressed: event => {
      if (combo.popup.visible) {
        if (listView.currentIndex < root.itemCount() - 1) {
          listView.currentIndex++;
          listView.positionViewAtIndex(listView.currentIndex, ListView.Contain);
        }
        event.accepted = true;
      } else {
        event.accepted = false;
      }
    }

    Keys.onReturnPressed: event => {
      if (combo.popup.visible) {
        var item = root.getItem(listView.currentIndex);
        if (item && item.key !== undefined) {
          root.selected(item.key);
          combo.currentIndex = listView.currentIndex;
          combo.popup.close();
        }
        event.accepted = true;
      } else {
        event.accepted = false;
      }
    }

    Keys.onEnterPressed: event => {
      combo.Keys.returnPressed(event);
    }

    background: Rectangle {
      implicitWidth: Math.round(Style.baseWidgetSize * 3.75 * Style.uiScaleRatio)
      implicitHeight: root.luminous ? Luminous.height : Math.round(root.preferredHeight * Style.uiScaleRatio)
      color: root.luminous ? (hoverArea.containsMouse ? Luminous.hover : Luminous.surface) : HydraColor.mSurfaceContainerHigh
      border.color: root.luminous ? Luminous.outline : (combo.activeFocus ? HydraColor.mPrimary : HydraColor.mOutline)
      border.width: root.luminous ? Style.borderS : (combo.activeFocus ? Style.borderM : Style.borderS)
      radius: root.luminous ? Luminous.radius : Style.iRadiusL

      Behavior on color {
        enabled: root.luminous && Luminous.motion
        ColorAnimation {
          duration: Luminous.fast
          easing.type: Easing.OutCubic
        }
      }

      Behavior on border.color {
        enabled: !root.luminous || Luminous.motion
        ColorAnimation {
          duration: root.luminous ? Luminous.fast : Style.animationFast
        }
      }

      Loader {
        id: haloLoader
        anchors.fill: parent
        active: root.luminous
        sourceComponent: Shape {
          id: haloShape
          width: haloLoader.width
          height: haloLoader.height
          opacity: root.luminousActive ? 1 : 0.35
          Behavior on opacity {
            enabled: Luminous.motion
            NumberAnimation {
              duration: Luminous.fast
              easing.type: Easing.OutCubic
            }
          }
          ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
              centerX: haloShape.width - haloShape.height * 0.5
              centerY: haloShape.height * 0.42
              centerRadius: haloShape.height * 1.15
              focalX: haloShape.width - haloShape.height * 0.5
              focalY: haloShape.height * 0.42
              focalRadius: 0
              GradientStop { position: 0; color: Qt.alpha(Luminous.accent, 0.5) }
              GradientStop { position: 0.55; color: Qt.alpha(Luminous.accent, 0.14) }
              GradientStop { position: 1; color: Qt.alpha(Luminous.accent, 0) }
            }
            PathRectangle { x: 0; y: 0; width: haloShape.width; height: haloShape.height; radius: Luminous.radius }
          }
          ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
              centerX: haloShape.width - haloShape.height * 0.95
              centerY: haloShape.height * 0.62
              centerRadius: haloShape.height * 0.82
              focalX: haloShape.width - haloShape.height * 0.95
              focalY: haloShape.height * 0.62
              focalRadius: 0
              GradientStop { position: 0; color: Qt.alpha(Luminous.echo, 0.48) }
              GradientStop { position: 0.55; color: Qt.alpha(Luminous.echo, 0.12) }
              GradientStop { position: 1; color: Qt.alpha(Luminous.echo, 0) }
            }
            PathRectangle { x: 0; y: 0; width: haloShape.width; height: haloShape.height; radius: Luminous.radius }
          }
        }
      }

      Shape {
        id: focusRing
        anchors.fill: parent
        visible: root.luminous && combo.activeFocus
        antialiasing: true
        ShapePath {
          fillRule: ShapePath.OddEvenFill
          strokeWidth: -1
          fillGradient: LinearGradient {
            x1: 0; y1: 0; x2: focusRing.width; y2: focusRing.height
            GradientStop { position: 0; color: Luminous.accent }
            GradientStop { position: 1; color: Luminous.echo }
          }
          PathRectangle {
            x: 0; y: 0
            width: focusRing.width; height: focusRing.height
            radius: Math.min(Luminous.radius, Math.min(focusRing.width, focusRing.height) / 2)
          }
          PathRectangle {
            x: Style.borderM; y: Style.borderM
            width: Math.max(0, focusRing.width - Style.borderM * 2)
            height: Math.max(0, focusRing.height - Style.borderM * 2)
            radius: Math.max(0, Math.min(Luminous.radius - Style.borderM, Math.min(focusRing.width - Style.borderM * 2, focusRing.height - Style.borderM * 2) / 2))
          }
        }
      }

      MouseArea {
        id: hoverArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        onEntered: {
          if (root.tooltip != "") {
            TooltipService.show(root, root.tooltip);
          }
        }
        onExited: {
          if (root.tooltip != "") {
            TooltipService.hide();
          }
        }
      }
    }

    contentItem: NText {
      leftPadding: Style.marginL
      rightPadding: combo.indicator.width + (root.luminous ? Style.marginS : Style.marginL)
      pointSize: Style.fontSizeM
      verticalAlignment: Text.AlignVCenter
      elide: Text.ElideRight
      color: combo.currentIndex >= 0 ? HydraColor.mOnSurface : HydraColor.mOnSurfaceVariant
      text: {
        if (combo.currentIndex >= 0 && combo.currentIndex < root.itemCount()) {
          var item = root.getItem(combo.currentIndex);
          return item ? item.name : root.placeholder;
        }
        return root.placeholder;
      }
    }

    indicator: Item {
      id: arrow
      width: root.luminous ? Math.round(combo.height * 0.55) : arrowGlyph.implicitWidth
      height: root.luminous ? width : arrowGlyph.implicitHeight
      x: combo.width - width - (root.luminous ? Style.marginS : Style.marginM)
      y: combo.topPadding + (combo.availableHeight - height) / 2

      Rectangle {
        visible: root.luminous
        anchors.fill: parent
        radius: Math.min(Math.round(Luminous.radius * 0.5), width / 2)
        color: root.luminousActive ? Luminous.hover : Luminous.surface
        border.width: Style.borderS
        border.color: Luminous.outline
      }

      NIcon {
        id: arrowGlyph
        anchors.centerIn: parent
        icon: root.luminous ? "arrow-down" : "caret-down"
        pointSize: root.luminous ? Style.fontSizeM : Style.fontSizeL
        color: HydraColor.mOnSurface
        rotation: root.luminous && root.luminousActive ? 0 : root.luminous ? -45 : 0
        transformOrigin: Item.Center

        Behavior on rotation {
          enabled: root.luminous && Luminous.motion
          NumberAnimation {
            duration: Luminous.travel
            easing.type: Easing.OutCubic
          }
        }
      }
    }

    popup: Popup {
      y: combo.height + Style.marginS
      implicitWidth: combo.width
      implicitHeight: Math.min(Math.round(root.popupHeight * Style.uiScaleRatio), listView.contentHeight + Style.margin2M)
      padding: Style.marginM

      onOpened: {
        listView.currentIndex = combo.currentIndex;
        listView.positionViewAtIndex(combo.currentIndex, ListView.Beginning);
      }

      contentItem: NListView {
        id: listView
        property var comboBox: combo
        model: combo.popup.visible ? root.model : null
        highlightMoveDuration: 0
        //showGradientMasks: false

        delegate: NStateLayer {
          id: delegateRect
          required property int index
          property bool isHighlighted: listView.currentIndex === index
          readonly property bool isSelected: {
            const item = root.getItem(index);
            return !!item && item.key === root.currentKey;
          }

          width: listView.availableWidth
          height: delegateText.implicitHeight + Style.margin2S
          radius: root.luminous ? Luminous.radius : height / 2
          baseColor: isSelected ? root.selectionContainer : "transparent"
          stateColor: isSelected ? root.selectionInk : HydraColor.mOnSurface
          hovering: delegateMouse.containsMouse || isHighlighted
          pressed: delegateMouse.pressed
          focusVisible: isHighlighted && !delegateMouse.containsMouse

          NText {
            id: delegateText
            anchors.fill: parent
            anchors.leftMargin: Style.marginM
            anchors.rightMargin: delegateRect.isSelected ? Style.margin2L : Style.marginM
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            pointSize: Style.fontSizeM
            font.weight: delegateRect.isSelected ? Style.fontWeightSemiBold : Style.fontWeightRegular
            color: delegateRect.isSelected ? root.selectionInk : HydraColor.mOnSurface
            text: {
              var item = root.getItem(delegateRect.index);
              return item && item.name ? item.name : "";
            }
          }

          NIcon {
            anchors.right: parent.right
            anchors.rightMargin: Style.marginM
            anchors.verticalCenter: parent.verticalCenter
            icon: "check"
            pointSize: Style.fontSizeS
            color: root.selectionInk
            visible: delegateRect.isSelected
            Accessible.ignored: true
          }
          MouseArea {
            id: delegateMouse
            anchors.fill: parent
            hoverEnabled: true
            onContainsMouseChanged: {
              if (containsMouse) {
                listView.currentIndex = delegateRect.index;
              }
            }
            onClicked: {
              var item = root.getItem(delegateRect.index);
              if (item && item.key !== undefined) {
                root.selected(item.key);
                listView.comboBox.currentIndex = delegateRect.index;
                listView.comboBox.popup.close();
              }
            }
          }
        }
      }

      background: NMaterialSurface {
        color: root.luminous ? Luminous.surface : HydraColor.mSurfaceContainerHigh
        border.color: root.luminous ? Luminous.outline : "transparent"
        border.width: root.luminous ? Style.borderS : 0
        radius: root.luminous ? Luminous.radius : Style.iRadiusL
      }
    }

    Connections {
      target: root
      function onCurrentKeyChanged() {
        combo.currentIndex = root.findIndexByKey(root.currentKey);
      }
      function onModelChanged() {
        combo.currentIndex = root.findIndexByKey(root.currentKey);
      }
    }
  }
}
