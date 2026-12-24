pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Hardware
import qs.Widgets
import "DisplayProfiles.js" as Logic

// Persistent layout profiles and named resolution presets. Preparing a profile
// or preset only edits MonitorService's draft through commitLayout/updateOutput;
// applying stays in the existing Layout confirmation transaction.
ColumnLayout {
  id: root

  property var store: null
  property string selectedLayoutId: ""
  property string selectedPresetId: ""
  property string layoutName: ""
  property string presetName: ""
  property string layoutFeedback: ""
  property bool layoutFeedbackError: false
  property string presetFeedback: ""
  property bool presetFeedbackError: false
  property string deletingKey: ""

  signal openLayoutRequested()

  Layout.fillWidth: true
  spacing: Style.marginL

  readonly property var outputs: MonitorService.draftOutputs || []
  readonly property string selectedOutputId: MonitorService.selectedOutputId || ""
  readonly property var selectedOutput: Logic.findOutput(root.outputs, root.selectedOutputId) ||
    (root.outputs.length > 0 ? root.outputs[0] : null)
  readonly property var layouts: root.store ? (root.store.layouts || []) : []
  readonly property var presets: root.store ? (root.store.resolutions || []) : []
  readonly property var selectedLayout: root.store ? root.store.layoutById(root.selectedLayoutId) : null
  readonly property var selectedPreset: root.store ? root.store.resolutionById(root.selectedPresetId) : null
  readonly property var layoutCheck: Logic.validateLayoutProfile(root.selectedLayout, root.outputs)
  readonly property var presetCheck: Logic.validateResolutionPreset(root.selectedPreset, root.selectedOutput)
  readonly property bool pendingChanges: Logic.hasPendingOutputChanges(
    MonitorService.draftOutputs, MonitorService.originalOutputs)
  readonly property bool busy: MonitorService.isBusy
  readonly property bool storeReady: root.store ? root.store.loaded : false

  readonly property var layoutOptions: {
    const items = [];
    for (let i = 0; i < root.layouts.length; ++i) {
      const layout = root.layouts[i];
      if (!layout)
        continue;
      items.push({ key: layout.id, name: layout.name });
    }
    return items;
  }
  readonly property var presetOptions: {
    const items = [];
    for (let i = 0; i < root.presets.length; ++i) {
      const preset = root.presets[i];
      if (!preset)
        continue;
      items.push({ key: preset.id, name: preset.name });
    }
    return items;
  }

  function outputLabel(output) {
    if (!output)
      return "";
    return String(output.name || output.outputId || "");
  }

  function reasonText(check) {
    if (!check || !check.reasonKey)
      return "";
    return I18n.tr(check.reasonKey, check.params || ({}));
  }

  function layoutAvailabilityText() {
    if (!root.selectedLayout)
      return "";
    if (root.layoutCheck.available)
      return I18n.tr("panels.display.profiles-layout-available");
    return I18n.tr("panels.display.profiles-layout-unavailable", {
                     "reason": root.reasonText(root.layoutCheck)
                   });
  }

  function layoutSummaryText() {
    if (!root.selectedLayout)
      return "";
    const names = [];
    for (let i = 0; i < root.selectedLayout.outputs.length; ++i) {
      const entry = root.selectedLayout.outputs[i];
      if (entry)
        names.push(String(entry.name || entry.outputId || ""));
    }
    return I18n.tr("panels.display.profiles-layout-outputs", {
                     "outputs": names.filter(function (name) { return name !== ""; }).join(", ")
                   });
  }

  function presetSummaryText() {
    if (!root.selectedPreset)
      return "";
    return root.selectedPreset.width + "×" + root.selectedPreset.height + " @ " +
           Logic.formatRefresh(root.selectedPreset.refresh) + " Hz · " +
           Math.round(Number(root.selectedPreset.scale) * 100) + "% · " +
           Logic.aspectLabel(root.selectedPreset.width, root.selectedPreset.height);
  }

  function presetAvailabilityText() {
    if (!root.selectedPreset)
      return "";
    if (root.presetCheck.available)
      return I18n.tr("panels.display.presets-available", {
                       "output": root.outputLabel(root.selectedOutput)
                     });
    const reason = root.reasonText(root.presetCheck);
    if (!root.selectedOutput)
      return I18n.tr("panels.display.presets-unavailable-generic", { "reason": reason });
    return I18n.tr("panels.display.presets-unavailable", {
                     "output": root.outputLabel(root.selectedOutput),
                     "reason": reason
                   });
  }

  function prepareLayout() {
    if (!root.storeReady || !root.selectedLayout || root.busy)
      return;
    root.deletingKey = "";
    const prepared = Logic.prepareLayoutProfile(root.selectedLayout, root.outputs);
    if (!prepared.ok) {
      root.layoutFeedback = I18n.tr("panels.display.profiles-layout-unavailable", {
                                      "reason": root.reasonText(prepared)
                                    });
      root.layoutFeedbackError = true;
      return;
    }
    MonitorService.commitLayout(prepared.outputs, prepared.primaryId);
    root.layoutFeedback = I18n.tr("panels.display.profiles-layout-prepared");
    root.layoutFeedbackError = false;
  }

  function saveLayout() {
    if (!root.storeReady)
      return;
    const name = root.layoutName.trim();
    if (name === "") {
      root.layoutFeedback = I18n.tr("panels.display.profiles-layout-name-required");
      root.layoutFeedbackError = true;
      return;
    }
    if (root.store.layoutNameExists(name, "")) {
      root.layoutFeedback = I18n.tr("panels.display.profiles-layout-name-duplicate");
      root.layoutFeedbackError = true;
      return;
    }
    if (root.outputs.length === 0) {
      root.layoutFeedback = I18n.tr("panels.display.profiles-layout-no-outputs");
      root.layoutFeedbackError = true;
      return;
    }
    const id = Logic.uniqueId("layout", root.store.layouts, name);
    const profile = Logic.makeLayoutProfile(id, name, root.outputs, MonitorService.primaryOutputId,
                                            new Date().toISOString());
    if (!profile || !root.store.addLayout(profile)) {
      root.layoutFeedback = I18n.tr("panels.display.profiles-layout-no-outputs");
      root.layoutFeedbackError = true;
      return;
    }
    root.selectedLayoutId = profile.id;
    root.layoutName = "";
    root.deletingKey = "";
    root.layoutFeedback = I18n.tr("panels.display.profiles-layout-saved");
    root.layoutFeedbackError = false;
  }

  function deleteLayout() {
    if (!root.storeReady || !root.selectedLayout)
      return;
    const id = root.selectedLayout.id;
    if (!root.store.removeLayout(id))
      return;
    root.selectedLayoutId = "";
    root.deletingKey = "";
    root.layoutFeedback = I18n.tr("panels.display.profiles-layout-deleted");
    root.layoutFeedbackError = false;
  }

  function preparePreset() {
    if (!root.storeReady || !root.selectedPreset || root.busy)
      return;
    root.deletingKey = "";
    const prepared = Logic.prepareResolutionPreset(root.selectedPreset, root.selectedOutput);
    if (!prepared.ok) {
      root.presetFeedback = I18n.tr("panels.display.presets-unavailable", {
                                      "output": root.selectedOutput ? root.outputLabel(root.selectedOutput) : "—",
                                      "reason": root.reasonText(prepared)
                                    });
      root.presetFeedbackError = true;
      return;
    }
    MonitorService.updateOutput(prepared.outputId, prepared.changes);
    root.presetFeedback = I18n.tr("panels.display.presets-prepared");
    root.presetFeedbackError = false;
  }

  function savePreset() {
    if (!root.storeReady)
      return;
    const name = root.presetName.trim();
    if (name === "") {
      root.presetFeedback = I18n.tr("panels.display.presets-name-required");
      root.presetFeedbackError = true;
      return;
    }
    if (root.store.resolutionNameExists(name, "")) {
      root.presetFeedback = I18n.tr("panels.display.presets-name-duplicate");
      root.presetFeedbackError = true;
      return;
    }
    if (!root.selectedOutput) {
      root.presetFeedback = I18n.tr("panels.display.presets-no-output");
      root.presetFeedbackError = true;
      return;
    }
    const id = Logic.uniqueId("preset", root.store.resolutions, name);
    const preset = Logic.makeResolutionPreset(id, name, root.selectedOutput, new Date().toISOString());
    if (!preset || !root.store.addResolution(preset)) {
      root.presetFeedback = I18n.tr("panels.display.presets-save-invalid");
      root.presetFeedbackError = true;
      return;
    }
    root.selectedPresetId = preset.id;
    root.presetName = "";
    root.deletingKey = "";
    root.presetFeedback = I18n.tr("panels.display.presets-saved");
    root.presetFeedbackError = false;
  }

  function deletePreset() {
    if (!root.storeReady || !root.selectedPreset)
      return;
    const id = root.selectedPreset.id;
    if (!root.store.removeResolution(id))
      return;
    root.selectedPresetId = "";
    root.deletingKey = "";
    root.presetFeedback = I18n.tr("panels.display.presets-deleted");
    root.presetFeedbackError = false;
  }

  onSelectedLayoutIdChanged: {
    root.deletingKey = "";
    root.layoutFeedback = "";
    root.layoutFeedbackError = false;
  }

  onSelectedPresetIdChanged: {
    root.deletingKey = "";
    root.presetFeedback = "";
    root.presetFeedbackError = false;
  }

  NSettingsSection {
    Layout.fillWidth: true
    title: I18n.tr("panels.display.profiles-layout-title")
    description: I18n.tr("panels.display.profiles-layout-description")
    icon: "bookmark"

    NText {
      Layout.fillWidth: true
      visible: root.store && root.store.loadFailed
      text: I18n.tr("panels.display.profiles-load-error")
      color: HydraColor.mTertiary
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
      Accessible.role: Accessible.AlertMessage
    }

    RowLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      visible: root.pendingChanges
      spacing: Style.marginS

      NText {
        Layout.fillWidth: true
        text: I18n.tr("panels.display.profiles-draft-pending")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NButton {
        text: I18n.tr("panels.display.profiles-review-layout")
        icon: "layout-grid"
        outlined: true
        onClicked: root.openLayoutRequested()
      }
    }

    NText {
      Layout.fillWidth: true
      visible: root.layouts.length === 0
      text: I18n.tr("panels.display.profiles-layout-empty")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NComboBox {
      Layout.fillWidth: true
      visible: root.layouts.length > 0
      minimumWidth: Math.round(220 * Style.uiScaleRatio)
      label: I18n.tr("panels.display.profiles-layout-select-label")
      description: I18n.tr("panels.display.profiles-layout-select-description")
      placeholder: I18n.tr("panels.display.profiles-layout-placeholder")
      model: root.layoutOptions
      currentKey: root.selectedLayoutId
      onSelected: key => {
        root.selectedLayoutId = key;
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      visible: root.selectedLayout !== null
      spacing: Style.marginS

      DisplayLayoutMap {
        Layout.fillWidth: true
        outputs: root.selectedLayout ? root.selectedLayout.outputs : []
        selectedOutputId: ""
        primaryOutputId: root.selectedLayout ? root.selectedLayout.primaryId : ""
      }

      RowLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS

        NIcon {
          Layout.alignment: Qt.AlignTop
          icon: root.layoutCheck.available ? "check" : "alert-triangle"
          pointSize: Style.fontSizeS
          color: root.layoutCheck.available ? HydraColor.mPrimary : HydraColor.mTertiary
        }

        NText {
          Layout.fillWidth: true
          text: root.layoutAvailabilityText()
          color: root.layoutCheck.available ? HydraColor.mOnSurfaceVariant : HydraColor.mTertiary
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
          Accessible.role: root.layoutCheck.available ? Accessible.StaticText : Accessible.AlertMessage
        }
      }

      NText {
        Layout.fillWidth: true
        text: root.layoutSummaryText()
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeXS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Flow {
        Layout.fillWidth: true
        spacing: Style.marginS

        NButton {
          text: I18n.tr("panels.display.profiles-layout-prepare")
          icon: "download"
          enabled: root.storeReady && root.layoutCheck.available && !root.busy
          onClicked: root.prepareLayout()
        }

        NButton {
          text: I18n.tr("panels.display.profiles-layout-delete")
          icon: "trash"
          outlined: true
          enabled: root.storeReady && !root.busy
          onClicked: root.deletingKey = "layout"
        }
      }

      RowLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: root.deletingKey === "layout"
        spacing: Style.marginS

        NText {
          Layout.fillWidth: true
          text: I18n.tr("panels.display.profiles-confirm-delete", {
                          "name": root.selectedLayout ? root.selectedLayout.name : ""
                        })
          color: HydraColor.mOnSurface
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NButton {
          text: I18n.tr("panels.display.profiles-confirm-cancel")
          outlined: true
          onClicked: root.deletingKey = ""
        }

        NButton {
          text: I18n.tr("panels.display.profiles-confirm-delete-action")
          backgroundColor: HydraColor.mError
          textColor: HydraColor.mOnError
          onClicked: root.deleteLayout()
        }
      }
    }

    NText {
      Layout.fillWidth: true
      visible: root.layoutFeedback !== ""
      text: root.layoutFeedback
      color: root.layoutFeedbackError ? HydraColor.mTertiary : HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
      Accessible.role: root.layoutFeedbackError ? Accessible.AlertMessage : Accessible.StaticText
    }

    NTextInput {
      Layout.fillWidth: true
      label: I18n.tr("panels.display.profiles-layout-name-label")
      description: I18n.tr("panels.display.profiles-layout-save-description")
      placeholderText: I18n.tr("panels.display.profiles-layout-name-placeholder")
      text: root.layoutName
      onTextChanged: root.layoutName = text
      onAccepted: root.saveLayout()
    }

    NButton {
      Layout.alignment: Qt.AlignLeft
      text: I18n.tr("panels.display.profiles-layout-save")
      icon: "plus"
      outlined: true
      enabled: root.storeReady && !root.busy && root.outputs.length > 0
      onClicked: root.saveLayout()
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    title: I18n.tr("panels.display.presets-title")
    description: I18n.tr("panels.display.presets-description")
    icon: "aspect-ratio"

    NText {
      Layout.fillWidth: true
      visible: root.presets.length === 0
      text: I18n.tr("panels.display.presets-empty")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NComboBox {
      Layout.fillWidth: true
      visible: root.presets.length > 0
      minimumWidth: Math.round(220 * Style.uiScaleRatio)
      label: I18n.tr("panels.display.presets-select-label")
      description: I18n.tr("panels.display.presets-select-description")
      placeholder: I18n.tr("panels.display.presets-placeholder")
      model: root.presetOptions
      currentKey: root.selectedPresetId
      onSelected: key => {
        root.selectedPresetId = key;
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      visible: root.selectedPreset !== null
      spacing: Style.marginS

      RowLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginM

        NMaterialSurface {
          Layout.preferredWidth: Math.round(96 * Style.uiScaleRatio)
          Layout.preferredHeight: Math.round(66 * Style.uiScaleRatio)
          color: HydraColor.mSurfaceContainerLow
          radius: Style.iRadiusS
          Accessible.ignored: true

          Rectangle {
            id: presetShape
            readonly property real sourceAspect: {
              const preset = root.selectedPreset;
              if (!preset || !(preset.width > 0) || !(preset.height > 0))
                return 16 / 9;
              return Math.max(0.4, Math.min(3, preset.width / preset.height));
            }
            readonly property real innerWidth: Math.max(1, parent.width - Style.margin2S)
            readonly property real innerHeight: Math.max(1, parent.height - Style.margin2S)
            width: Math.min(innerWidth, innerHeight * sourceAspect)
            height: width / sourceAspect
            anchors.centerIn: parent
            radius: Style.iRadiusXXS
            color: Qt.alpha(HydraColor.mPrimary, 0.22)
            border.width: Style.borderS
            border.color: HydraColor.mPrimary
          }
        }

        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginXXS

          NText {
            Layout.fillWidth: true
            text: root.selectedPreset ? root.selectedPreset.name : ""
            pointSize: Style.fontSizeM
            font.weight: Style.fontWeightSemiBold
            color: HydraColor.mOnSurface
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          NText {
            Layout.fillWidth: true
            text: root.presetSummaryText()
            pointSize: Style.fontSizeS
            color: HydraColor.mOnSurfaceVariant
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }
        }
      }

      RowLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS

        NIcon {
          Layout.alignment: Qt.AlignTop
          icon: root.presetCheck.available ? "check" : "alert-triangle"
          pointSize: Style.fontSizeS
          color: root.presetCheck.available ? HydraColor.mPrimary : HydraColor.mTertiary
        }

        NText {
          Layout.fillWidth: true
          text: root.presetAvailabilityText()
          color: root.presetCheck.available ? HydraColor.mOnSurfaceVariant : HydraColor.mTertiary
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
          Accessible.role: root.presetCheck.available ? Accessible.StaticText : Accessible.AlertMessage
        }
      }

      Flow {
        Layout.fillWidth: true
        spacing: Style.marginS

        NButton {
          text: I18n.tr("panels.display.presets-prepare")
          icon: "download"
          enabled: root.storeReady && root.presetCheck.available && !root.busy
          onClicked: root.preparePreset()
        }

        NButton {
          text: I18n.tr("panels.display.presets-delete")
          icon: "trash"
          outlined: true
          enabled: root.storeReady && !root.busy
          onClicked: root.deletingKey = "preset"
        }
      }

      RowLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: root.deletingKey === "preset"
        spacing: Style.marginS

        NText {
          Layout.fillWidth: true
          text: I18n.tr("panels.display.profiles-confirm-delete", {
                          "name": root.selectedPreset ? root.selectedPreset.name : ""
                        })
          color: HydraColor.mOnSurface
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NButton {
          text: I18n.tr("panels.display.profiles-confirm-cancel")
          outlined: true
          onClicked: root.deletingKey = ""
        }

        NButton {
          text: I18n.tr("panels.display.profiles-confirm-delete-action")
          backgroundColor: HydraColor.mError
          textColor: HydraColor.mOnError
          onClicked: root.deletePreset()
        }
      }
    }

    NText {
      Layout.fillWidth: true
      visible: root.presetFeedback !== ""
      text: root.presetFeedback
      color: root.presetFeedbackError ? HydraColor.mTertiary : HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
      Accessible.role: root.presetFeedbackError ? Accessible.AlertMessage : Accessible.StaticText
    }

    NTextInput {
      Layout.fillWidth: true
      label: I18n.tr("panels.display.presets-name-label")
      description: I18n.tr("panels.display.presets-save-description")
      placeholderText: I18n.tr("panels.display.presets-name-placeholder")
      text: root.presetName
      onTextChanged: root.presetName = text
      onAccepted: root.savePreset()
    }

    NButton {
      Layout.alignment: Qt.AlignLeft
      text: I18n.tr("panels.display.presets-save")
      icon: "plus"
      outlined: true
      enabled: root.storeReady && !root.busy && root.selectedOutput !== null
      onClicked: root.savePreset()
    }
  }
}
