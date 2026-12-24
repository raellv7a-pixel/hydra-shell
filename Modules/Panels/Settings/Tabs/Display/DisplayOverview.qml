pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Services.Hardware
import qs.Widgets
import "DisplayProfiles.js" as Logic

// Initial Display view: a visual summary of the selected display, shared
// output selection, pending draft notice and a live workspace illustration.
ColumnLayout {
  id: root

  property var store: null
  signal openLayoutRequested()
  signal openStudioRequested()

  Layout.fillWidth: true
  Layout.fillHeight: true
  spacing: Style.marginL

  readonly property var outputs: MonitorService.draftOutputs || []
  readonly property string selectedOutputId: MonitorService.selectedOutputId || ""
  readonly property var selectedOutput: {
    const list = root.outputs;
    const id = root.selectedOutputId;
    for (let i = 0; i < list.length; ++i) {
      if (String(list[i].outputId || list[i].name || "") === id)
        return list[i];
    }
    return list.length > 0 ? list[0] : null;
  }
  readonly property var selectedConfig: {
    const output = root.selectedOutput;
    if (!output)
      return {};
    const name = output.name || output.outputId || "";
    const draft = UmbrielStudioStore.draft || null;
    if (!draft || !draft.output || !draft.output[name])
      return {};
    return draft.output[name] || {};
  }
  readonly property var policy: Logic.workspacePolicy(
    root.selectedConfig.workspaces,
    {
      minimum: root.selectedConfig.min_workspaces,
      axis: root.selectedConfig.workspace_axis,
      cyclic: root.selectedConfig.cyclic_workspaces === true,
      layoutMode: root.selectedConfig.layout ? root.selectedConfig.layout.mode : ""
    })
  readonly property bool pendingChanges: Logic.hasPendingOutputChanges(
    MonitorService.draftOutputs, MonitorService.originalOutputs)
  readonly property bool busy: MonitorService.isBusy

  function outputId(output) {
    return output ? String(output.outputId || output.name || "") : "";
  }

  function outputLabel(output) {
    if (!output)
      return "";
    return String(output.name || output.outputId || "");
  }

  function outputModel(output) {
    if (!output)
      return "";
    const make = String(output.make || "").trim();
    const model = String(output.model || "").trim();
    const description = String(output.description || "").trim();
    const parts = [];
    if (make !== "")
      parts.push(make);
    if (model !== "")
      parts.push(model);
    else if (description !== "")
      parts.push(description);
    return parts.length > 0 ? parts.join(" · ") : I18n.tr("panels.display.overview-model-fallback");
  }

  function resolutionText(output) {
    if (!output || !(Number(output.width) > 0) || !(Number(output.height) > 0))
      return "—";
    return Math.round(Number(output.width)) + "×" + Math.round(Number(output.height));
  }

  function refreshText(output) {
    if (!output)
      return "";
    const refresh = Logic.formatRefresh(output.refresh);
    return refresh === "" ? "" : refresh + " Hz";
  }

  function scaleText(output) {
    if (!output)
      return "";
    const scale = Number(output.scale);
    if (!(scale > 0))
      return "—";
    const percent = Math.round(scale * 100);
    return percent + "% (" + (Math.round(scale * 100) / 100) + "x)";
  }

  function aspectText(output) {
    if (!output)
      return "";
    return Logic.aspectLabel(output.width, output.height);
  }

  function outputStatusKey(output) {
    if (!output)
      return "panels.display.output-status-configured";
    if (output.active === false || output.disabled === true)
      return "panels.display.output-status-disabled";
    return "panels.display.output-status-connected";
  }

  function outputSummary(output) {
    if (!output)
      return "";
    const parts = [
      root.outputLabel(output),
      root.outputModel(output),
      root.resolutionText(output),
      root.refreshText(output),
      root.scaleText(output),
      I18n.tr(root.outputStatusKey(output))
    ].filter(function (part) { return String(part || "").trim() !== ""; });
    return parts.join(", ");
  }

  function selectOutput(output) {
    const name = root.outputId(output);
    if (name === "")
      return;
    MonitorService.selectOutput(name);
    if (root.store)
      root.store.setLastSelectedOutput(name);
  }

  function refreshOutputs() {
    if (root.busy || !CompositorService.isUmbriel)
      return;
    MonitorService.fetchOutputs();
  }

  readonly property var selectedFacts: {
    const output = root.selectedOutput;
    if (!output)
      return [];
    const facts = [];
    facts.push({
      key: "resolution",
      label: I18n.tr("panels.display.overview-resolution"),
      value: root.resolutionText(output)
    });
    facts.push({
      key: "refresh",
      label: I18n.tr("panels.display.overview-refresh-rate"),
      value: root.refreshText(output) || "—"
    });
    facts.push({
      key: "scale",
      label: I18n.tr("panels.display.overview-scale"),
      value: root.scaleText(output)
    });
    facts.push({
      key: "aspect",
      label: I18n.tr("panels.display.overview-aspect"),
      value: root.aspectText(output) || "—"
    });
    return facts;
  }

  Component {
    id: refreshAction
    NIconButton {
      icon: "refresh"
      tooltipText: I18n.tr("panels.display.overview-refresh")
      enabled: CompositorService.isUmbriel && !root.busy
      onClicked: root.refreshOutputs()
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    title: I18n.tr("panels.display.overview-selected-title")
    description: I18n.tr("panels.display.overview-selected-description")
    icon: "device-desktop"
    headerAction: refreshAction

    NText {
      Layout.fillWidth: true
      visible: root.busy && root.outputs.length === 0
      text: I18n.tr("panels.display.overview-loading")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    ColumnLayout {
      Layout.fillWidth: true
      visible: !root.busy && root.outputs.length === 0
      spacing: Style.marginS

      NText {
        Layout.fillWidth: true
        text: I18n.tr("panels.display.overview-no-outputs")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NButton {
        Layout.alignment: Qt.AlignLeft
        outlined: true
        icon: "refresh"
        text: I18n.tr("panels.display.overview-refresh")
        enabled: CompositorService.isUmbriel && !root.busy
        onClicked: root.refreshOutputs()
      }
    }

    GridLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      visible: root.selectedOutput !== null
      columns: root.width > Math.round(660 * Style.uiScaleRatio) ? 2 : 1
      columnSpacing: Style.marginL
      rowSpacing: Style.marginM

      DisplayMonitorPreview {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: Math.round(260 * Style.uiScaleRatio)
        output: root.selectedOutput
        selected: true
        workspaceCount: root.policy.mode === "dynamic" ? 4 : Math.min(6, root.policy.count)
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS

        NText {
          Layout.fillWidth: true
          text: root.outputLabel(root.selectedOutput)
          pointSize: Style.fontSizeL
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          text: root.outputModel(root.selectedOutput)
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        Flow {
          Layout.fillWidth: true
          spacing: Style.marginS

          Repeater {
            model: root.selectedFacts

            delegate: Rectangle {
              required property var modelData
              width: Math.max(Math.round(112 * Style.uiScaleRatio), factColumn.implicitWidth + Style.margin2M)
              height: factColumn.implicitHeight + Style.marginM
              radius: Style.iRadiusS
              color: HydraColor.mSurfaceContainerLow

              ColumnLayout {
                id: factColumn
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.marginM
                anchors.rightMargin: Style.marginM
                spacing: Style.marginXXS

                NText {
                  Layout.fillWidth: true
                  text: modelData.label
                  pointSize: Style.fontSizeXS
                  color: HydraColor.mOnSurfaceVariant
                  elide: Text.ElideRight
                }

                NText {
                  Layout.fillWidth: true
                  text: modelData.value
                  pointSize: Style.fontSizeM
                  font.weight: Style.fontWeightSemiBold
                  color: HydraColor.mOnSurface
                  elide: Text.ElideRight
                }
              }
            }
          }
        }

        Flow {
          Layout.fillWidth: true
          spacing: Style.marginS
          visible: root.selectedOutput !== null

          RowLayout {
            visible: root.selectedOutput && root.selectedOutput.isPrimary === true
            spacing: Style.marginXS
            NIcon {
              icon: "star"
              pointSize: Style.fontSizeS
              color: HydraColor.mPrimary
            }
            NText {
              text: I18n.tr("panels.display.overview-primary-badge")
              pointSize: Style.fontSizeXS
              color: HydraColor.mOnSurface
            }
          }

          RowLayout {
            visible: root.selectedOutput && (root.selectedOutput.active === false || root.selectedOutput.disabled === true)
            spacing: Style.marginXS
            NIcon {
              icon: "alert-triangle"
              pointSize: Style.fontSizeS
              color: HydraColor.mTertiary
            }
            NText {
              text: I18n.tr("panels.display.overview-disabled-badge")
              pointSize: Style.fontSizeXS
              color: HydraColor.mOnSurface
            }
          }
        }
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      visible: root.pendingChanges
      spacing: Style.marginS

      RowLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS

        NIcon {
          icon: "info-circle"
          pointSize: Style.fontSizeM
          color: HydraColor.mTertiary
        }

        NText {
          Layout.fillWidth: true
          text: I18n.tr("panels.display.overview-pending-description")
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }

      NButton {
        Layout.alignment: Qt.AlignLeft
        outlined: true
        icon: "layout-grid"
        text: I18n.tr("panels.display.overview-review-layout")
        onClicked: root.openLayoutRequested()
      }
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    visible: root.outputs.length > 0
    title: I18n.tr("panels.display.overview-outputs-title")
    description: I18n.tr("panels.display.overview-outputs-description")
    icon: "devices"

    Repeater {
      model: root.outputs

      delegate: NStateLayer {
        id: outputCard

        required property var modelData
        required property int index

        readonly property string outputId: String(modelData.outputId || modelData.name || "")
        readonly property bool selected: outputCard.outputId !== "" && outputCard.outputId === root.selectedOutputId

        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredHeight: cardContent.implicitHeight + Style.margin2M
        radius: Style.iRadiusM
        baseColor: outputCard.selected ? Qt.alpha(HydraColor.mPrimary, 0.14) : HydraColor.mSurfaceContainerLow
        stateColor: HydraColor.mOnSurface
        focusColor: HydraColor.mPrimary
        hovering: cardMouse.containsMouse
        pressed: cardMouse.pressed
        focusPolicy: Qt.StrongFocus
        Accessible.role: Accessible.RadioButton
        Accessible.name: root.outputSummary(outputCard.modelData)
        Accessible.checkable: true
        Accessible.checked: outputCard.selected
        Keys.onSpacePressed: root.selectOutput(outputCard.modelData)
        Keys.onReturnPressed: root.selectOutput(outputCard.modelData)
        Keys.onEnterPressed: root.selectOutput(outputCard.modelData)

        RowLayout {
          id: cardContent
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          anchors.leftMargin: Style.marginM
          anchors.rightMargin: Style.marginM
          spacing: Style.marginM

          NIcon {
            icon: "device-desktop"
            pointSize: Style.fontSizeM
            color: outputCard.selected ? HydraColor.mPrimary : HydraColor.mOnSurfaceVariant
          }

          ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginXXS

            NText {
              Layout.fillWidth: true
              text: root.outputLabel(outputCard.modelData)
              pointSize: Style.fontSizeM
              font.weight: Style.fontWeightSemiBold
              color: HydraColor.mOnSurface
              elide: Text.ElideRight
            }

            NText {
              Layout.fillWidth: true
              text: root.outputModel(outputCard.modelData) + " · " + root.resolutionText(outputCard.modelData) +
                    (root.refreshText(outputCard.modelData) !== "" ? " @ " + root.refreshText(outputCard.modelData) : "") +
                    " · " + root.scaleText(outputCard.modelData)
              pointSize: Style.fontSizeXS
              color: HydraColor.mOnSurfaceVariant
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            NText {
              Layout.fillWidth: true
              visible: !(outputCard.modelData.active !== false && outputCard.modelData.disabled !== true)
              text: I18n.tr(root.outputStatusKey(outputCard.modelData))
              pointSize: Style.fontSizeXS
              color: HydraColor.mTertiary
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }
          }

          ColumnLayout {
            Layout.alignment: Qt.AlignVCenter
            spacing: Style.marginXXS

            RowLayout {
              Layout.alignment: Qt.AlignRight
              visible: outputCard.selected
              spacing: Style.marginXS

              NIcon {
                icon: "check"
                pointSize: Style.fontSizeS
                color: HydraColor.mPrimary
              }

              NText {
                text: I18n.tr("panels.display.overview-selected-badge")
                pointSize: Style.fontSizeXS
                color: HydraColor.mPrimary
                font.weight: Style.fontWeightSemiBold
              }
            }

            RowLayout {
              Layout.alignment: Qt.AlignRight
              visible: outputCard.modelData.isPrimary === true
              spacing: Style.marginXS

              NIcon {
                icon: "star"
                pointSize: Style.fontSizeS
                color: HydraColor.mOnSurfaceVariant
              }

              NText {
                text: I18n.tr("panels.display.overview-primary-badge")
                pointSize: Style.fontSizeXS
                color: HydraColor.mOnSurfaceVariant
              }
            }
          }
        }

        MouseArea {
          id: cardMouse
          anchors.fill: parent
          hoverEnabled: true
          acceptedButtons: Qt.LeftButton
          cursorShape: Qt.PointingHandCursor
          onClicked: root.selectOutput(outputCard.modelData)
        }
      }
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    visible: root.selectedOutput !== null
    title: I18n.tr("panels.display.overview-spaces-title")
    description: I18n.tr("panels.display.overview-spaces-description", {
                           "name": root.outputLabel(root.selectedOutput)
                         })
    icon: "layout-grid"

    DisplayWorkspacesPreview {
      Layout.fillWidth: true
      mode: root.policy.mode
      count: root.policy.count
      names: root.policy.names
      cyclic: root.policy.cyclic
      axis: root.policy.axis
      minimum: root.policy.minimum
      layoutMode: root.policy.layoutMode
    }

    NButton {
      Layout.alignment: Qt.AlignLeft
      outlined: true
      icon: "adjustments-horizontal"
      text: I18n.tr("panels.display.overview-open-studio")
      onClicked: root.openStudioRequested()
    }
  }
}
