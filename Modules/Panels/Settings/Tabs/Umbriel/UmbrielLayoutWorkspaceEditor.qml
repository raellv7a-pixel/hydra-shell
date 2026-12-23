pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "Studio.js" as Studio
import "UmbrielRulePatterns.js" as Patterns

// Row editor for one [[workspace]] entry. The summary stays light; the body
// (including the schema-driven layout fields) is created only while expanded.
Item {
  id: root

  property var workspace: ({})
  property int entryIndex: -1
  property bool expanded: false
  property bool first: false
  property bool last: false
  property string inheritedMode: "scrolling"

  readonly property bool named: workspace.name !== undefined || workspace.index === undefined
  readonly property var layoutData: workspace.layout && typeof workspace.layout === "object" && !Array.isArray(workspace.layout) ? workspace.layout : ({})
  readonly property var layoutModes: ["scrolling", "dwindle", "master", "stacking"]
  readonly property string ownMode: typeof root.layoutData.mode === "string" && root.layoutModes.indexOf(root.layoutData.mode) >= 0 ? root.layoutData.mode : ""
  readonly property bool hasOwnMode: root.ownMode !== ""
  readonly property string effectiveMode: root.hasOwnMode
    ? root.ownMode
    : (root.layoutModes.indexOf(root.inheritedMode) >= 0 ? root.inheritedMode : "scrolling")
  readonly property real previewDiagramWidth: Math.round(80 * Style.uiScaleRatio)
  readonly property real previewDiagramHeight: Math.round(root.previewDiagramWidth * 0.62)

  signal changed(var updatedWorkspace)
  signal removed()
  signal moveRequested(int delta)
  signal toggleRequested()

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  implicitHeight: contentColumn.implicitHeight + Style.margin2M

  function applyField(key, value) {
    let next = Studio.updated(root.workspace, key, value);
    next = Patterns.pruneTables(next);
    root.changed(next);
  }

  function modeLabel(mode) {
    switch (mode) {
    case "scrolling":
      return I18n.tr("studioRules.layout-mode-scrolling");
    case "dwindle":
      return I18n.tr("studioRules.layout-mode-dwindle");
    case "master":
      return I18n.tr("studioRules.layout-mode-master");
    case "stacking":
      return I18n.tr("studioRules.layout-mode-stacking");
    default:
      return "";
    }
  }

  function summaryTitle() {
    if (root.named) {
      const name = typeof root.workspace.name === "string" ? root.workspace.name.trim() : "";
      return name !== "" ? I18n.tr("studioRules.layout-workspace-named", {
                                    "name": name
                                  }) : I18n.tr("studioRules.layout-workspace-unnamed");
    }
    return I18n.tr("studioRules.layout-workspace-index", {
                     "index": String(root.workspace.index !== undefined ? root.workspace.index : "?")
                   });
  }

  function summarySubtitle() {
    const parts = [];
    if (root.named) {
      if (typeof root.workspace.home_output === "string" && root.workspace.home_output !== "")
        parts.push(I18n.tr("studioRules.layout-workspace-summary-output", {
                             "name": root.workspace.home_output
                           }));
      if (root.workspace.order !== undefined)
        parts.push(I18n.tr("studioRules.layout-workspace-summary-order", {
                             "order": String(root.workspace.order)
                           }));
      if (root.workspace.persistent === false)
        parts.push(I18n.tr("studioRules.layout-workspace-summary-temporary"));
    } else if (typeof root.workspace.output === "string" && root.workspace.output !== "") {
      parts.push(I18n.tr("studioRules.layout-workspace-summary-only-output", {
                           "name": root.workspace.output
                         }));
    }
    return parts.join(" · ");
  }

  function setType(type) {
    let next = root.workspace;
    if (type === "index") {
      next = Studio.updated(next, "name", undefined);
      next = Studio.updated(next, "home_output", undefined);
      next = Studio.updated(next, "order", undefined);
      next = Studio.updated(next, "persistent", undefined);
      if (typeof next.index !== "number")
        next = Studio.updated(next, "index", 1);
    } else {
      next = Studio.updated(next, "index", undefined);
      next = Studio.updated(next, "output", undefined);
      if (typeof next.name !== "string")
        next = Studio.updated(next, "name", "");
    }
    root.changed(Patterns.pruneTables(next));
  }

  function commitOrder(input) {
    const raw = input.text.trim();
    if (raw === "") {
      root.applyField("order", undefined);
      return;
    }
    const value = Number(raw);
    if (!Number.isInteger(value) || value < -100000 || value > 100000) {
      input.text = root.workspace.order !== undefined ? String(root.workspace.order) : "";
      return;
    }
    root.applyField("order", value);
  }

  Rectangle {
    anchors.fill: parent
    radius: Style.iRadiusM
    color: root.expanded ? HydraColor.mSurfaceContainerLow : rowHover.hovered ? HydraColor.mSurfaceContainerHigh : HydraColor.mSurfaceContainerLow
    Behavior on color {
      enabled: !HydraColor.isTransitioning
      ColorAnimation { duration: rowHover.hovered ? Style.hoverEnterDuration : Style.hoverLeaveDuration }
    }
  }

  HoverHandler { id: rowHover }

  ColumnLayout {
    id: contentColumn
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: Style.marginM
    spacing: Style.marginM

    RowLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginS

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXXS
        NText {
          Layout.fillWidth: true
          text: root.summaryTitle()
          pointSize: Style.fontSizeM
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
        RowLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginS

          Rectangle {
            implicitHeight: Math.max(Math.round(20 * Style.uiScaleRatio), typePillText.implicitHeight + Style.marginXXS * 2)
            implicitWidth: typePillText.implicitWidth + Style.marginM
            radius: height / 2
            color: root.named ? HydraColor.mPrimaryContainer : HydraColor.mSecondaryContainer
            NText {
              id: typePillText
              anchors.centerIn: parent
              text: root.named
                ? I18n.tr("panels.umbriel.visual-guides.layout-role-create")
                : I18n.tr("panels.umbriel.visual-guides.layout-role-assign")
              pointSize: Style.fontSizeXS
              font.weight: Style.fontWeightSemiBold
              color: root.named ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSecondaryContainer
              elide: Text.ElideNone
            }
          }

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            visible: root.summarySubtitle() !== ""
            text: root.summarySubtitle()
            pointSize: Style.fontSizeS
            color: HydraColor.mOnSurfaceVariant
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }
        }
      }

      NIconButton {
        icon: "arrow-up"
        tooltipText: I18n.tr("studioRules.move-up")
        baseSize: Style.baseWidgetSize * 0.8
        enabled: !root.first
        onClicked: root.moveRequested(-1)
      }
      NIconButton {
        icon: "arrow-down"
        tooltipText: I18n.tr("studioRules.move-down")
        baseSize: Style.baseWidgetSize * 0.8
        enabled: !root.last
        onClicked: root.moveRequested(1)
      }
      NButton {
        icon: root.expanded ? "chevron-up" : "pencil"
        text: root.expanded ? I18n.tr("studioRules.close-editor") : I18n.tr("studioRules.edit")
        backgroundColor: HydraColor.mSurfaceContainerHigh
        textColor: HydraColor.mOnSurface
        hoverColor: HydraColor.mSurfaceContainerHighest
        textHoverColor: HydraColor.mOnSurface
        onClicked: root.toggleRequested()
      }
      NButton {
        icon: "trash"
        text: I18n.tr("studioRules.remove")
        backgroundColor: HydraColor.mSurfaceContainerHigh
        textColor: HydraColor.mError
        hoverColor: HydraColor.mSurfaceContainerHighest
        textHoverColor: HydraColor.mError
        onClicked: root.removed()
      }
    }

    RowLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginM

      UmbrielLayoutDiagram {
        Layout.alignment: Qt.AlignTop
        Layout.preferredWidth: root.previewDiagramWidth
        Layout.preferredHeight: root.previewDiagramHeight
        Layout.maximumWidth: root.previewDiagramWidth
        mode: root.effectiveMode
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXXS

        NText {
          Layout.fillWidth: true
          text: root.hasOwnMode
                ? I18n.tr("studioDiagrams.workspace-own-mode", {
                            "mode": root.modeLabel(root.ownMode)
                          })
                : I18n.tr("studioDiagrams.workspace-inherits-mode", {
                            "mode": root.modeLabel(root.effectiveMode)
                          })
          pointSize: Style.fontSizeS
          font.weight: Style.fontWeightMedium
          color: HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          visible: !root.named
          text: I18n.tr("studioDiagrams.position-rule-summary", {
                          "index": String(root.workspace.index !== undefined ? root.workspace.index : "?")
                        })
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }

    Loader {
      id: bodyLoader
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      active: root.expanded
      visible: active
      asynchronous: true
      sourceComponent: ColumnLayout {
        width: bodyLoader.width
        spacing: Style.marginM

        NComboBox {
          Layout.fillWidth: true
          label: I18n.tr("studioRules.layout-workspace-type-label")
          description: root.named ? I18n.tr("studioRules.layout-workspace-type-name-description") : I18n.tr("studioRules.layout-workspace-type-index-description")
          model: [
            {
              key: "name",
              name: I18n.tr("studioRules.layout-workspace-type-name")
            },
            {
              key: "index",
              name: I18n.tr("studioRules.layout-workspace-type-index")
            }
          ]
          currentKey: root.named ? "name" : "index"
          onSelected: key => root.setType(key)
        }

        ColumnLayout {
          Layout.fillWidth: true
          visible: root.named
          spacing: Style.marginM
          NTextInput {
            id: nameInput
            Layout.fillWidth: true
            label: I18n.tr("studioRules.layout-workspace-name-label")
            description: I18n.tr("studioRules.layout-workspace-name-description")
            placeholderText: I18n.tr("studioRules.layout-workspace-name-placeholder")
            text: typeof root.workspace.name === "string" ? root.workspace.name : ""
            onEditingFinished: root.applyField("name", text.trim())
          }
          NText {
            Layout.fillWidth: true
            visible: nameInput.text.trim() === ""
            text: I18n.tr("studioRules.layout-workspace-name-required")
            pointSize: Style.fontSizeS
            color: HydraColor.mError
            wrapMode: Text.Wrap
            elide: Text.ElideNone
          }
          UmbrielOutputPicker {
            label: I18n.tr("studioRules.layout-workspace-home-output-label")
            description: I18n.tr("studioRules.layout-workspace-home-output-description")
            value: typeof root.workspace.home_output === "string" ? root.workspace.home_output : ""
            onPicked: name => root.applyField("home_output", name === "" ? undefined : name)
          }
          NTextInput {
            id: orderInput
            Layout.fillWidth: true
            label: I18n.tr("studioRules.layout-workspace-order-label")
            description: I18n.tr("studioRules.layout-workspace-order-description")
            placeholderText: I18n.tr("studioRules.layout-workspace-order-placeholder")
            text: root.workspace.order !== undefined ? String(root.workspace.order) : ""
            onEditingFinished: root.commitOrder(orderInput)
          }
          NToggle {
            Layout.fillWidth: true
            label: I18n.tr("studioRules.layout-workspace-persistent-label")
            description: I18n.tr("studioRules.layout-workspace-persistent-description")
            checked: root.workspace.persistent !== false
            onToggled: checked => root.applyField("persistent", checked ? undefined : false)
          }
        }

        ColumnLayout {
          Layout.fillWidth: true
          visible: !root.named
          spacing: Style.marginM
          NText {
            Layout.fillWidth: true
            text: I18n.tr("studioRules.layout-workspace-index-hint")
            pointSize: Style.fontSizeS
            color: HydraColor.mOnSurfaceVariant
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }
          NValueSlider {
            Layout.fillWidth: true
            label: I18n.tr("studioRules.layout-workspace-index-label")
            description: I18n.tr("studioRules.layout-workspace-index-description")
            from: 1
            to: 64
            stepSize: 1
            value: typeof root.workspace.index === "number" && root.workspace.index >= 1 ? root.workspace.index : 1
            text: String(Math.round(value))
            onMoved: value => root.applyField("index", Math.round(value))
          }
          UmbrielOutputPicker {
            label: I18n.tr("studioRules.layout-workspace-output-label")
            description: I18n.tr("studioRules.layout-workspace-output-description")
            value: typeof root.workspace.output === "string" ? root.workspace.output : ""
            onPicked: name => root.applyField("output", name === "" ? undefined : name)
          }
        }

        NText {
          Layout.fillWidth: true
          text: I18n.tr("studioRules.layout-workspace-layout-note")
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          visible: !root.named
          text: I18n.tr("studioDiagrams.position-inheritance-note")
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        UmbrielLayoutModePicker {
          compact: true
          allowInherit: true
          inheritedMode: root.inheritedMode
          label: I18n.tr("studioRules.layout-workspace-mode-label")
          description: I18n.tr("studioRules.layout-workspace-mode-description")
          value: typeof root.layoutData.mode === "string" ? root.layoutData.mode : ""
          onPicked: mode => root.applyField("layout.mode", mode === "" ? undefined : mode)
        }

        UmbrielStudioFields {
          path: "workspace[].layout"
          values: root.layoutData
          exclude: ["mode"]
          onEdited: (key, value) => root.applyField("layout." + key, value)
        }
      }
    }
  }
}
