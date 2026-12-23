// From Uiverse.io by vinodjangid07 - https://uiverse.io/vinodjangid07/modern-tiger-48
// MIT License, Copyright (c) vinodjangid07 (Vinod Jangid)
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root

  property string label: ""
  property string description: ""
  property string inputIconName: ""
  property bool readOnly: false
  property bool luminous: Luminous.inSettings(root)
  property color labelColor: HydraColor.mOnSurface
  property color descriptionColor: HydraColor.mOnSurfaceVariant
  property string fontFamily: Settings.data.ui.fontDefault
  property real fontSize: Style.fontSizeS
  property int fontWeight: Style.fontWeightRegular
  property var defaultValue: undefined
  property string settingsPath: ""
  property real radius: Style.iRadiusL
  property real minimumInputWidth: 80 * Style.uiScaleRatio
  property bool showClearButton: true
  property real inputHeight: Style.baseWidgetSize * 1.1 * Style.uiScaleRatio

  property alias text: input.text
  property alias placeholderText: input.placeholderText
  property alias inputMethodHints: input.inputMethodHints
  property alias horizontalAlignment: input.horizontalAlignment
  property alias inputItem: input

  signal editingFinished
  signal accepted

  opacity: enabled ? 1.0 : 0.3
  spacing: Style.marginS

  readonly property bool isValueChanged: (defaultValue !== undefined) && (text !== defaultValue)
  readonly property string indicatorTooltip: defaultValue !== undefined ? I18n.tr("panels.indicator.default-value", {
                                                                                    "value": defaultValue === "" ? "(empty)" : String(defaultValue)
                                                                                  }) : ""

  Component {
    id: luminousCursor
    Rectangle {
      id: cursorShape
      width: Math.max(2, Math.round(2 * Style.uiScaleRatio)); radius: width / 2
      gradient: Gradient {
        orientation: Gradient.Vertical
        GradientStop { position: 0; color: Luminous.accent }
        GradientStop { position: 1; color: Luminous.echo }
      }
      visible: root.enabled && parent.activeFocus && !root.readOnly && parent.selectionStart === parent.selectionEnd
      Timer {
        id: cursorBlink
        running: cursorShape.visible && Qt.styleHints.cursorFlashTime > 0; repeat: true
        interval: Math.max(1, Math.round(Qt.styleHints.cursorFlashTime / 2))
        onTriggered: cursorShape.opacity = cursorShape.opacity ? 0 : 1
        onRunningChanged: cursorShape.opacity = 1
      }
      Connections {
        target: cursorShape.parent
        function onCursorPositionChanged() {
          cursorShape.opacity = 1;
          if (cursorBlink.running && Qt.styleHints.cursorFlashTime > 0)
            cursorBlink.restart();
        }
      }
    }
  }

  NLabel {
    label: root.label
    description: root.description
    labelColor: root.labelColor
    descriptionColor: root.descriptionColor
    visible: root.label !== "" || root.description !== ""
    Layout.fillWidth: true
    showIndicator: root.isValueChanged
    indicatorTooltip: root.indicatorTooltip
  }

  // An active control that blocks input, to avoid events leakage and dragging stuff in the background.
  Control {
    id: frameControl

    Layout.fillWidth: true
    Layout.minimumWidth: root.minimumInputWidth
    Layout.margins: Style.borderS
    implicitHeight: root.luminous ? Luminous.height : root.inputHeight

    // This is important - makes the control accept focus
    focusPolicy: Qt.StrongFocus
    hoverEnabled: true

    background: Rectangle {
      id: frame

      radius: root.luminous ? Luminous.radius : root.radius
      color: root.luminous ? (frameControl.hovered ? Luminous.hover : Luminous.surface) : HydraColor.mSurfaceContainerHigh
      border.color: root.luminous ? Luminous.outline : (input.activeFocus ? HydraColor.mPrimary : HydraColor.mOutline)
      border.width: root.luminous ? Style.borderS : (input.activeFocus ? Style.borderM : Style.borderS)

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

      Rectangle {
        id: luminousFocusRing
        anchors.fill: parent
        radius: Luminous.radius
        visible: root.luminous && input.activeFocus
        gradient: Gradient {
          orientation: Gradient.Vertical
          GradientStop { position: 0; color: Luminous.accent }
          GradientStop { position: 1; color: Luminous.echo }
        }

        Rectangle {
          anchors.fill: parent
          anchors.margins: Style.borderM
          radius: Math.max(0, Luminous.radius - Style.borderM)
          color: frameControl.hovered ? Luminous.hover : Luminous.surface
        }
      }
    }

    contentItem: Item {
      // Invisible background that captures ALL mouse events
      MouseArea {
        id: backgroundCapture
        anchors.fill: parent
        z: 0
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        preventStealing: true
        propagateComposedEvents: false

        onPressed: mouse => {
                     mouse.accepted = true;
                     // Focus the input and position cursor
                     input.forceActiveFocus();
                     var inputPos = mapToItem(inputContainer, mouse.x, mouse.y);
                     if (inputPos.x >= 0 && inputPos.x <= inputContainer.width) {
                       var textPos = inputPos.x - Style.marginM;
                       if (textPos >= 0 && textPos <= input.width) {
                         input.cursorPosition = input.positionAt(textPos, input.height / 2);
                       }
                     }
                   }

        onReleased: mouse => {
                      mouse.accepted = true;
                    }
        onDoubleClicked: mouse => {
                           mouse.accepted = true;
                           input.selectAll();
                         }
        onPositionChanged: mouse => {
                             mouse.accepted = true;
                           }
        onWheel: wheel => {
                   wheel.accepted = false;
                 }
      }

      // Container for the actual text field
      Item {
        id: inputContainer
        anchors.fill: parent
        anchors.leftMargin: Style.marginM
        anchors.rightMargin: 0
        clip: true
        z: 1

        RowLayout {
          anchors.fill: parent
          spacing: 0

          NIcon {
            id: inputIcon
            icon: root.inputIconName

            visible: root.inputIconName !== ""
            enabled: false

            Layout.alignment: Qt.AlignVCenter
            Layout.rightMargin: visible ? Style.marginS : 0
          }

          TextField {
            id: input

            Layout.fillWidth: true
            Layout.fillHeight: true

            verticalAlignment: TextInput.AlignVCenter

            echoMode: TextInput.Normal
            readOnly: root.readOnly
            placeholderTextColor: root.luminous ? Qt.alpha(HydraColor.mOnSurface, 0.78) : Qt.alpha(HydraColor.mOnSurfaceVariant, 0.6)
            color: enabled ? HydraColor.mOnSurface : Qt.alpha(HydraColor.mOnSurface, 0.4)

            selectByMouse: true
            cursorDelegate: root.luminous ? luminousCursor : null

            topPadding: 0
            bottomPadding: 0
            leftPadding: 0
            rightPadding: 0

            background: null

            font.family: root.fontFamily
            font.pointSize: root.fontSize * Style.uiScaleRatio
            font.weight: root.fontWeight
            font.letterSpacing: root.luminous ? 0.25 * Style.uiScaleRatio : 0

            onEditingFinished: root.editingFinished()
            onAccepted: root.accepted()

            // Override mouse handling to prevent propagation
            MouseArea {
              id: textFieldMouse
              anchors.fill: parent
              acceptedButtons: Qt.AllButtons
              preventStealing: true
              propagateComposedEvents: false
              cursorShape: Qt.IBeamCursor

              property int selectionStart: 0

              onPressed: mouse => {
                           mouse.accepted = true;
                           input.forceActiveFocus();
                           var pos = input.positionAt(mouse.x, mouse.y);
                           input.cursorPosition = pos;
                           selectionStart = pos;
                         }

              onPositionChanged: mouse => {
                                   if (mouse.buttons & Qt.LeftButton) {
                                     mouse.accepted = true;
                                     var pos = input.positionAt(mouse.x, mouse.y);
                                     input.select(selectionStart, pos);
                                   }
                                 }

              onDoubleClicked: mouse => {
                                 mouse.accepted = true;
                                 input.selectAll();
                               }

              onReleased: mouse => {
                            mouse.accepted = true;
                          }
              onWheel: wheel => {
                         wheel.accepted = false;
                       }
            }
          }
          NIconButton {
            id: clearButton
            icon: "x"
            tooltipText: (input.text.length > 0 && !root.readOnly && root.enabled) ? I18n.tr("common.clear") : ""

            Layout.alignment: Qt.AlignVCenter
            customRadius: root.luminous ? Luminous.radius : -1
            border.width: 0

            colorBg: "transparent"
            colorBgHover: "transparent"
            colorFg: HydraColor.mOnSurface
            colorFgHover: HydraColor.mError

            visible: root.showClearButton && input.text.length > 0 && !root.readOnly
            enabled: input.text.length > 0 && !root.readOnly && root.enabled

            onClicked: {
              input.clear();
              input.forceActiveFocus();
            }
          }
        }
      }
    }
  }
}
