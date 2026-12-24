import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

// Friendly four-mode layout chooser. Expanded mode presents all modes with
// plain-language descriptions and examples; compact mode shows a combo plus
// the selected mode's explanation.
ColumnLayout {
  id: root

  property string value: ""
  property string label: ""
  property string description: ""
  property bool allowInherit: false
  property bool compact: false
  property string inheritedMode: "scrolling"
  signal picked(string mode)

  Layout.fillWidth: true
  spacing: Style.marginM

  readonly property bool previewWide: root.width >= Math.round(400 * Style.uiScaleRatio)
  readonly property real previewDiagramWidth: root.previewWide
    ? Math.round(128 * Style.uiScaleRatio)
    : Math.min(Math.round(220 * Style.uiScaleRatio), Math.max(0, root.width - Style.margin2S))
  readonly property real previewDiagramHeight: Math.round(root.previewDiagramWidth * 0.62)

  readonly property var modes: [
    {
      key: "scrolling",
      labelKey: "studioRules.layout-mode-scrolling",
      descriptionKey: "studioRules.layout-mode-scrolling-description",
      exampleKey: "studioRules.layout-mode-scrolling-example"
    },
    {
      key: "dwindle",
      labelKey: "studioRules.layout-mode-dwindle",
      descriptionKey: "studioRules.layout-mode-dwindle-description",
      exampleKey: "studioRules.layout-mode-dwindle-example"
    },
    {
      key: "master",
      labelKey: "studioRules.layout-mode-master",
      descriptionKey: "studioRules.layout-mode-master-description",
      exampleKey: "studioRules.layout-mode-master-example"
    },
    {
      key: "stacking",
      labelKey: "studioRules.layout-mode-stacking",
      descriptionKey: "studioRules.layout-mode-stacking-description",
      exampleKey: "studioRules.layout-mode-stacking-example"
    }
  ]

  function displayValue(mode) {
    if (mode === "" && root.allowInherit)
      return I18n.tr("studioRules.layout-mode-inherit");
    for (const item of root.modes) {
      if (item.key === mode)
        return I18n.tr(item.labelKey);
    }
    return I18n.tr("studioRules.layout-mode-inherit");
  }

  function descriptionFor(mode) {
    for (const item of root.modes) {
      if (item.key === mode)
        return I18n.tr(item.descriptionKey);
    }
    return I18n.tr("studioRules.layout-mode-inherit-description");
  }

  function exampleFor(mode) {
    for (const item of root.modes) {
      if (item.key === mode)
        return I18n.tr(item.exampleKey);
    }
    return "";
  }

  function modeLabel(mode) {
    for (const item of root.modes) {
      if (item.key === mode)
        return I18n.tr(item.labelKey);
    }
    return "";
  }

  function diagramMode(mode) {
    if (typeof mode === "string" && mode !== "")
      return mode;
    return typeof root.inheritedMode === "string" && root.inheritedMode !== "" ? root.inheritedMode : "scrolling";
  }

  function effectiveLabel() {
    const label = root.modeLabel(root.diagramMode(root.value));
    return label !== "" ? label : I18n.tr("studioRules.layout-mode-scrolling");
  }

  NText {
    Layout.fillWidth: true
    visible: root.label !== ""
    text: root.label
    pointSize: Style.fontSizeM
    font.weight: Style.fontWeightMedium
    color: HydraColor.mOnSurface
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    Layout.fillWidth: true
    visible: root.description !== ""
    text: root.description
    pointSize: Style.fontSizeS
    color: HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NComboBox {
    Layout.fillWidth: true
    visible: root.compact
    minimumWidth: 180
    model: {
      const rows = [];
      if (root.allowInherit) {
        rows.push({
          key: "",
          name: I18n.tr("studioRules.layout-mode-inherit")
        });
      }
      for (const item of root.modes) {
        rows.push({
          key: item.key,
          name: I18n.tr(item.labelKey)
        });
      }
      return rows;
    }
    currentKey: root.value
    onSelected: key => root.picked(key)
  }

  ColumnLayout {
    Layout.fillWidth: true
    visible: root.compact
    spacing: Style.marginS

    GridLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      columns: root.previewWide ? 2 : 1
      columnSpacing: Style.marginM
      rowSpacing: Style.marginS

      UmbrielLayoutDiagram {
        mode: root.diagramMode(root.value)
        Layout.alignment: root.previewWide ? Qt.AlignTop : Qt.AlignHCenter
        Layout.preferredWidth: root.previewDiagramWidth
        Layout.preferredHeight: root.previewDiagramHeight
        Layout.maximumWidth: root.previewDiagramWidth
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXS

        NText {
          Layout.fillWidth: true
          visible: root.allowInherit && root.value === ""
          text: I18n.tr("studioDiagrams.picker-inherits-caption", {
                          "mode": root.effectiveLabel()
                        })
          pointSize: Style.fontSizeS
          font.weight: Style.fontWeightMedium
          color: HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          text: root.descriptionFor(root.value)
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          visible: root.exampleFor(root.value) !== ""
          text: root.exampleFor(root.value)
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }
  }

  ColumnLayout {
    Layout.fillWidth: true
    visible: !root.compact
    spacing: Style.marginS

    Repeater {
      model: root.allowInherit ? [{ key: "", labelKey: "studioRules.layout-mode-inherit", descriptionKey: "studioRules.layout-mode-inherit-description", exampleKey: "" }].concat(root.modes) : root.modes
      delegate: Rectangle {
        id: modeCard
        required property var modelData
        readonly property bool selected: root.value === modelData.key
        readonly property bool hovered: hover.hovered
        readonly property bool wideCard: modeCard.width >= Math.round(440 * Style.uiScaleRatio)
        readonly property real diagramWidth: modeCard.wideCard
          ? Math.round(136 * Style.uiScaleRatio)
          : Math.min(Math.round(220 * Style.uiScaleRatio), Math.max(0, modeCard.width - Style.margin2M))
        readonly property real diagramHeight: Math.round(modeCard.diagramWidth * 0.62)
        Layout.fillWidth: true
        implicitHeight: cardContent.implicitHeight + Style.margin2M
        radius: Style.iRadiusM
        color: selected ? HydraColor.mSecondaryContainer : hovered ? HydraColor.mSurfaceContainerHigh : HydraColor.mSurfaceContainerLow
        border.color: activeFocus ? HydraColor.mPrimary : "transparent"
        border.width: activeFocus ? Style.borderM : 0
        activeFocusOnTab: true
        Accessible.role: Accessible.RadioButton
        Accessible.checkable: true
        Accessible.checked: modeCard.selected
        Accessible.name: I18n.tr(modeCard.modelData.labelKey)
        Accessible.description: I18n.tr(modeCard.modelData.descriptionKey)
        Accessible.onPressAction: root.picked(modeCard.modelData.key)
        Keys.onReturnPressed: root.picked(modeCard.modelData.key)
        Keys.onEnterPressed: root.picked(modeCard.modelData.key)
        Keys.onSpacePressed: root.picked(modeCard.modelData.key)
        Behavior on color {
          enabled: !HydraColor.isTransitioning
          ColorAnimation { duration: modeCard.hovered ? Style.hoverEnterDuration : Style.hoverLeaveDuration }
        }
        HoverHandler { id: hover }
        GridLayout {
          id: cardContent
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.margins: Style.marginM
          columns: modeCard.wideCard ? 2 : 1
          columnSpacing: Style.marginM
          rowSpacing: Style.marginS

          UmbrielLayoutDiagram {
            mode: root.diagramMode(modeCard.modelData.key)
            Layout.alignment: modeCard.wideCard ? Qt.AlignTop : Qt.AlignHCenter
            Layout.preferredWidth: modeCard.diagramWidth
            Layout.preferredHeight: modeCard.diagramHeight
            Layout.maximumWidth: modeCard.diagramWidth
          }

          ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginXS
            RowLayout {
              Layout.fillWidth: true
              spacing: Style.marginS
              NIcon {
                icon: modeCard.selected ? "circle-check" : "circle"
                color: modeCard.selected ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurfaceVariant
                pointSize: Style.fontSizeM
              }
              NText {
                Layout.fillWidth: true
                text: I18n.tr(modeCard.modelData.labelKey)
                pointSize: Style.fontSizeM
                font.weight: Style.fontWeightSemiBold
                color: modeCard.selected ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurface
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }
            }
            NText {
              Layout.fillWidth: true
              text: I18n.tr(modeCard.modelData.descriptionKey)
              pointSize: Style.fontSizeS
              color: modeCard.selected ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurfaceVariant
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }
            NText {
              Layout.fillWidth: true
              visible: modeCard.modelData.exampleKey !== ""
              text: I18n.tr(modeCard.modelData.exampleKey)
              pointSize: Style.fontSizeS
              color: modeCard.selected ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurfaceVariant
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }
          }
        }
        MouseArea {
          id: modeClick
          anchors.fill: parent
          hoverEnabled: false
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            modeCard.forceActiveFocus();
            root.picked(modeCard.modelData.key);
          }
        }
      }
    }
  }
}
