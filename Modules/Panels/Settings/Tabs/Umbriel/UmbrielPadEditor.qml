pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "UmbrielPadLogic.js" as PadLogic
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root

  property var controller: null
  property var pad: ({})
  property int padIndex: 0
  property var diagnostics: ({})
  property var liveWindows: []
  property bool padsEditable: false
  property bool rulesEditable: false
  property bool bindsEditable: false
  property bool liveAvailable: false
  property bool liveReady: false
  property bool liveBusy: false

  property bool appPickerOpen: false
  property bool spawnPickerOpen: false
  property bool windowsOpen: false
  property bool windowPickerOpen: false
  property bool advancedOpen: false

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  spacing: Style.marginL

  readonly property string padName: root.pad ? String(root.pad.name ?? "") : ""
  readonly property bool duplicateName: !!(root.diagnostics && root.diagnostics.duplicateName)
  readonly property bool rulesOwned: root.controller ? root.controller.rulesOwned : false
  readonly property bool bindsOwned: root.controller ? root.controller.bindsOwned : false
  readonly property var appsDiag: root.diagnostics && Array.isArray(root.diagnostics.apps)
                                  ? root.diagnostics.apps : []
  readonly property var duplicateAppsList: root.diagnostics && Array.isArray(root.diagnostics.duplicateApps)
                                           ? root.diagnostics.duplicateApps : []
  readonly property var conflictingList: root.diagnostics && Array.isArray(root.diagnostics.conflictingApps)
                                         ? root.diagnostics.conflictingApps : []
  readonly property var externalRules: root.diagnostics && Array.isArray(root.diagnostics.externalRules)
                                       ? root.diagnostics.externalRules : []
  readonly property var externalKeybinds: root.diagnostics && Array.isArray(root.diagnostics.externalKeybinds)
                                          ? root.diagnostics.externalKeybinds : []
  readonly property string externalKeybindText: root.externalKeybinds.map(binding => binding.chord).join(" · ")
  readonly property var toggleManaged: PadLogic.managedForCommand(root.diagnostics || ({}), "toggle")
  readonly property string toggleCommand: PadLogic.commandForKind("toggle")
  readonly property var toggleExternal: root.externalKeybinds.filter(binding => binding && binding.command === root.toggleCommand)
  readonly property var linkedAppIds: root.diagnostics && Array.isArray(root.diagnostics.appIds)
                                      ? root.diagnostics.appIds : root.appsDiag.map(app => app.appId)
  readonly property var liveMembers: {
    const name = root.padName;
    if (!name || !Array.isArray(root.liveWindows))
      return [];
    return root.liveWindows.filter(window => window && window.scratchpad === name);
  }
  readonly property string spawnCommand: root.pad ? String(root.pad.spawn_when_empty ?? "") : ""
  readonly property string spawnDesktopId: PadLogic.desktopIdFromSpawn(root.spawnCommand)
  readonly property string spawnAppName: (root.spawnDesktopId !== "" && root.controller)
                                         ? root.controller.appLabelForDesktop(root.spawnDesktopId) : ""
  readonly property bool spawnCustom: root.spawnCommand !== "" && root.spawnDesktopId === ""
  readonly property bool topWarnings: root.duplicateName || root.externalRules.length > 0 ||
                                      root.externalKeybinds.length > 0
  readonly property bool saved: root.controller && root.controller.store
                                ? (root.controller.store.loaded && !root.controller.store.dirty && !root.controller.store.busy)
                                : false
  readonly property bool dirty: root.controller && root.controller.store ? root.controller.store.dirty : false
  readonly property bool storeBusy: root.controller && root.controller.store ? root.controller.store.busy : false
  readonly property bool hasToggleShortcut: root.toggleManaged.length > 0 || root.toggleExternal.length > 0

  readonly property var appsNotice: root.controller
                                     ? root.controller.noticeFor(root.padIndex, "apps")
                                     : ({
                                         "text": "",
                                         "error": false
                                       })
  readonly property var spawnNotice: root.controller
                                      ? root.controller.noticeFor(root.padIndex, "spawn")
                                      : ({
                                          "text": "",
                                          "error": false
                                        })
  readonly property var liveNotice: root.controller
                                     ? root.controller.noticeFor(root.padIndex, "live")
                                     : ({
                                         "text": "",
                                         "error": false
                                       })
  readonly property var windowsNotice: root.controller
                                        ? root.controller.noticeFor(root.padIndex, "windows")
                                        : ({
                                            "text": "",
                                            "error": false
                                          })

  Component.onCompleted: root.resetPickers()

  onPadIndexChanged: root.resetPickers()

  function resetPickers() {
    root.spawnPickerOpen = false;
    root.windowsOpen = false;
    root.windowPickerOpen = false;
    root.advancedOpen = false;
    root.appPickerOpen = root.rulesEditable && !root.duplicateName && root.appsDiag.length === 0;
  }

  function conflictingPadsFor(appId) {
    for (let i = 0; i < root.conflictingList.length; i++) {
      const entry = root.conflictingList[i];
      if (entry && entry.appId === appId)
        return Array.isArray(entry.otherPads) ? entry.otherPads : [];
    }
    return [];
  }
  function appTitle(appId) {
    return root.controller ? root.controller.appLabel(appId) : "";
  }
  function toggleAppPicker() {
    if (!root.rulesEditable || root.duplicateName)
      return;
    root.appPickerOpen = !root.appPickerOpen;
  }
  function revealLoaderNow(loader) {
    if (!loader || !root.controller)
      return;
    const view = root.controller.scrollView;
    if (!view || !view.contentItem)
      return;
    const content = view.contentItem;
    const top = loader.mapToItem(content, 0, 0).y;
    const height = loader.height || loader.implicitHeight || 0;
    const viewport = view.height;
    const current = content.contentY;
    const margin = Style.marginM;
    if (top < current + margin)
      content.contentY = view.clampScrollY(top - margin);
    else if (top + height > current + viewport - margin)
      content.contentY = view.clampScrollY(Math.min(top - margin, top + height - viewport + margin));
  }
  function revealLoader(loader) {
    Qt.callLater(() => root.revealLoaderNow(loader));
  }

  ColumnLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginS
    visible: root.topWarnings

    NText {
      visible: root.duplicateName
      Layout.fillWidth: true
      text: I18n.tr("studioPadGuide.duplicate-warning")
      pointSize: Style.fontSizeS
      color: HydraColor.mError
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      visible: root.externalRules.length > 0
      Layout.fillWidth: true
      text: I18n.tr("studioPadGuide.external-rules", {
                      "count": String(root.externalRules.length)
                    })
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NButton {
      visible: root.externalRules.length > 0
      text: I18n.tr("studioPadGuide.open-rules")
      icon: "code"
      backgroundColor: HydraColor.mSurfaceContainerHigh
      textColor: HydraColor.mOnSurface
      hoverColor: HydraColor.mSurfaceContainerHighest
      textHoverColor: HydraColor.mOnSurface
      onClicked: root.controller.openRules()
    }

    NText {
      visible: root.externalKeybinds.length > 0
      Layout.fillWidth: true
      text: I18n.tr("studioPadGuide.external-keybinds", {
                      "chords": root.externalKeybindText
                    })
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }

  UmbrielPadGuideSteps {
    Layout.fillWidth: true
    appCount: root.appsDiag.length
    hasShortcut: root.hasToggleShortcut
    saved: root.saved
    dirty: root.dirty
    busy: root.storeBusy
    liveReady: root.liveAvailable && root.liveReady
    duplicateName: root.duplicateName
    onSaveRequested: {
      if (root.controller && typeof root.controller.saveDraft === "function")
        root.controller.saveDraft();
    }
  }

  NSettingsSection {
    title: I18n.tr("studioPadGuide.apps-title")
    description: I18n.tr("studioPadGuide.apps-description")
    icon: "apps"

    NText {
      visible: root.rulesOwned
      Layout.fillWidth: true
      text: I18n.tr("studioPadGuide.rules-owned")
      pointSize: Style.fontSizeS
      color: HydraColor.mError
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      visible: root.appsDiag.length === 0
      Layout.fillWidth: true
      text: I18n.tr("studioPadGuide.apps-empty")
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    Repeater {
      model: root.appsDiag
      delegate: Item {
        id: appItem
        required property var modelData

        readonly property string appId: String(appItem.modelData.appId || "")
        readonly property var otherPads: root.conflictingPadsFor(appItem.appId)
        readonly property bool duplicated: root.duplicateAppsList.indexOf(appItem.appId) !== -1

        Layout.fillWidth: true
        Layout.minimumWidth: 0
        implicitHeight: appContent.implicitHeight + Style.marginM * 2

        Rectangle {
          anchors.fill: parent
          radius: Style.iRadiusM
          color: HydraColor.mSurfaceContainerHigh
        }

        ColumnLayout {
          id: appContent
          anchors.fill: parent
          anchors.margins: Style.marginM
          spacing: Style.marginS

          RowLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginM

            NIcon {
              icon: "app-window"
              color: HydraColor.mPrimary
              pointSize: Style.fontSizeM
              Layout.alignment: Qt.AlignTop
            }

            ColumnLayout {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              spacing: Style.marginXXS

              NText {
                Layout.fillWidth: true
                text: root.appTitle(appItem.appId)
                pointSize: Style.fontSizeM
                font.weight: Style.fontWeightMedium
                color: HydraColor.mOnSurface
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }

              NText {
                visible: appItem.duplicated
                Layout.fillWidth: true
                text: I18n.tr("studioPads.warning-duplicate-app", {
                                "app": root.appTitle(appItem.appId)
                              })
                pointSize: Style.fontSizeS
                color: HydraColor.mError
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }

              NText {
                visible: appItem.otherPads.length > 0
                Layout.fillWidth: true
                text: I18n.tr("studioPads.warning-conflicting-app", {
                                "app": root.appTitle(appItem.appId),
                                "pads": appItem.otherPads.join(", ")
                              })
                pointSize: Style.fontSizeS
                color: HydraColor.mError
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }
            }
          }

          Flow {
            Layout.fillWidth: true
            spacing: Style.marginS

            NButton {
              visible: root.liveAvailable && !root.duplicateName
              text: I18n.tr("studioPads.app-launch")
              icon: "rocket"
              backgroundColor: HydraColor.mSurfaceContainerHighest
              textColor: HydraColor.mOnSurface
              hoverColor: HydraColor.mSecondaryContainer
              textHoverColor: HydraColor.mOnSecondaryContainer
              enabled: root.liveReady && !root.liveBusy
              onClicked: root.controller.launchPadApp(root.padIndex, appItem.appId)
            }

            NButton {
              text: I18n.tr("studioPads.app-remove")
              backgroundColor: HydraColor.mSurfaceContainerHighest
              textColor: HydraColor.mOnSurfaceVariant
              hoverColor: HydraColor.mErrorContainer
              textHoverColor: HydraColor.mOnErrorContainer
              enabled: root.rulesEditable && !root.duplicateName
              onClicked: root.controller.removePadApp(root.padIndex, appItem.appId)
            }
          }
        }
      }
    }

    Flow {
      Layout.fillWidth: true
      spacing: Style.marginS

      NButton {
        text: root.appPickerOpen ? I18n.tr("studioPadGuide.apps-done") : I18n.tr("studioPadGuide.apps-add")
        icon: root.appPickerOpen ? "check" : "add"
        backgroundColor: HydraColor.mSurfaceContainerHigh
        textColor: HydraColor.mOnSurface
        hoverColor: HydraColor.mSecondaryContainer
        textHoverColor: HydraColor.mOnSecondaryContainer
        enabled: root.rulesEditable && !root.duplicateName
        onClicked: root.toggleAppPicker()
      }
    }

    Loader {
      id: appPickerLoader
      Layout.fillWidth: true
      active: root.appPickerOpen && root.rulesEditable && !root.duplicateName
      visible: active
      sourceComponent: appPickerComponent
      onLoaded: root.revealLoader(appPickerLoader)
    }

    NText {
      visible: (root.appsNotice.text || "") !== ""
      Layout.fillWidth: true
      text: root.appsNotice.text || ""
      pointSize: Style.fontSizeS
      color: root.appsNotice.error ? HydraColor.mError : HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }

  NSettingsSection {
    title: I18n.tr("studioPadGuide.shortcut-section-title")
    description: I18n.tr("studioPadGuide.shortcut-section-description")
    icon: "keyboard"

    NText {
      visible: root.bindsOwned
      Layout.fillWidth: true
      text: I18n.tr("studioPadGuide.binds-owned")
      pointSize: Style.fontSizeS
      color: HydraColor.mError
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      visible: root.duplicateName && !root.bindsOwned
      Layout.fillWidth: true
      text: I18n.tr("studioPadGuide.shortcut-duplicate")
      pointSize: Style.fontSizeS
      color: HydraColor.mError
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    UmbrielPadShortcutRow {
      controller: root.controller
      padIndex: root.padIndex
      kind: "toggle"
      title: ""
      description: ""
      managedBindings: root.toggleManaged
      externalBindings: root.toggleExternal
      editable: root.bindsEditable && !root.duplicateName
    }
  }

  NSettingsSection {
    title: I18n.tr("studioPadGuide.use-title")
    description: I18n.tr("studioPadGuide.use-description")
    icon: "bolt"

    NText {
      visible: !root.liveAvailable
      Layout.fillWidth: true
      text: root.duplicateName ? I18n.tr("studioPadGuide.use-blocked-duplicate") : I18n.tr("studioPadGuide.use-blocked-draft")
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    Flow {
      Layout.fillWidth: true
      spacing: Style.marginS

      NButton {
        text: root.liveBusy ? I18n.tr("studioPads.live-busy") : I18n.tr("studioPadGuide.use-toggle")
        icon: "app-window"
        enabled: root.liveReady && !root.liveBusy
        onClicked: root.controller.togglePad(root.padIndex)
      }

      NButton {
        text: root.windowsOpen ? I18n.tr("studioPadGuide.move-hide") : I18n.tr("studioPadGuide.move-show")
        icon: "layout-grid"
        backgroundColor: HydraColor.mSurfaceContainerHigh
        textColor: HydraColor.mOnSurface
        hoverColor: HydraColor.mSecondaryContainer
        textHoverColor: HydraColor.mOnSecondaryContainer
        enabled: root.liveAvailable
        onClicked: root.windowsOpen = !root.windowsOpen
      }
    }

    NText {
      visible: (root.liveNotice.text || "") !== ""
      Layout.fillWidth: true
      text: root.liveNotice.text || ""
      pointSize: Style.fontSizeS
      color: root.liveNotice.error ? HydraColor.mError : HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      visible: root.windowsOpen && root.liveAvailable
      Layout.fillWidth: true
      text: I18n.tr("studioPadGuide.move-title")
      pointSize: Style.fontSizeM
      font.weight: Style.fontWeightMedium
      color: HydraColor.mOnSurface
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    Loader {
      id: windowsLoader
      Layout.fillWidth: true
      active: root.windowsOpen && root.liveAvailable
      visible: active
      sourceComponent: windowsComponent
    }
  }

  NButton {
    text: root.advancedOpen ? I18n.tr("studioPadGuide.more-hide") : I18n.tr("studioPadGuide.more-show")
    icon: root.advancedOpen ? "chevron-up" : "chevron-down"
    backgroundColor: HydraColor.mSurfaceContainerHigh
    textColor: HydraColor.mOnSurface
    hoverColor: HydraColor.mSecondaryContainer
    textHoverColor: HydraColor.mOnSecondaryContainer
    onClicked: root.advancedOpen = !root.advancedOpen
  }

  Loader {
    id: advancedLoader
    Layout.fillWidth: true
    active: root.advancedOpen
    visible: active
    sourceComponent: advancedComponent
  }

  Component {
    id: appPickerComponent

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      UmbrielPadGuideAppPicker {
        Layout.fillWidth: true
        linkedIds: root.linkedAppIds
        openWindows: root.liveWindows
        labelFor: appId => root.appTitle(appId)
        onPicked: (appId, desktopId, label) => {
                    root.controller.addPadApp(root.padIndex, appId, desktopId, label);
                  }
      }
    }
  }

  Component {
    id: spawnPickerComponent

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      UmbrielPadGuideAppPicker {
        Layout.fillWidth: true
        linkedIds: []
        openWindows: root.liveWindows
        labelFor: appId => root.appTitle(appId)
        onPicked: (appId, desktopId, label) => {
                    root.spawnPickerOpen = false;
                    root.controller.setSpawnEmpty(root.padIndex, appId, desktopId);
                  }
      }
    }
  }

  Component {
    id: windowsComponent

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginS

      NText {
        visible: root.liveMembers.length === 0
        Layout.fillWidth: true
        text: I18n.tr("studioPadGuide.move-empty")
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Repeater {
        model: root.liveMembers
        delegate: Item {
          id: windowItem
          required property var modelData

          readonly property string windowId: String(windowItem.modelData.id ?? "")
          readonly property string title: String(windowItem.modelData.title || "")
          readonly property string appId: String(windowItem.modelData.appId || "")

          Layout.fillWidth: true
          Layout.minimumWidth: 0
          implicitHeight: windowContent.implicitHeight + Style.marginM * 2

          Rectangle {
            anchors.fill: parent
            radius: Style.iRadiusM
            color: HydraColor.mSurfaceContainerHigh
          }

          ColumnLayout {
            id: windowContent
            anchors.fill: parent
            anchors.margins: Style.marginM
            spacing: Style.marginS

            NText {
              Layout.fillWidth: true
              text: windowItem.title !== "" ? windowItem.title : root.appTitle(windowItem.appId)
              pointSize: Style.fontSizeM
              font.weight: Style.fontWeightMedium
              color: HydraColor.mOnSurface
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            NText {
              Layout.fillWidth: true
              text: root.appTitle(windowItem.appId)
              pointSize: Style.fontSizeS
              color: HydraColor.mOnSurfaceVariant
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            Flow {
              Layout.fillWidth: true
              spacing: Style.marginS

              NButton {
                text: I18n.tr("studioPadGuide.move-remove")
                icon: "restore"
                backgroundColor: HydraColor.mSurfaceContainerHighest
                textColor: HydraColor.mOnSurfaceVariant
                hoverColor: HydraColor.mErrorContainer
                textHoverColor: HydraColor.mOnErrorContainer
                enabled: root.liveReady && !root.liveBusy
                onClicked: root.controller.removeWindowFromPad(root.padIndex, windowItem.windowId)
              }
            }
          }
        }
      }

      Flow {
        Layout.fillWidth: true
        spacing: Style.marginS

        NButton {
          text: root.windowPickerOpen ? I18n.tr("studioPadGuide.move-picker-hide") : I18n.tr("studioPadGuide.move-add")
          icon: "app-window"
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mOnSurface
          hoverColor: HydraColor.mSecondaryContainer
          textHoverColor: HydraColor.mOnSecondaryContainer
          enabled: root.liveReady && !root.liveBusy
          onClicked: root.windowPickerOpen = !root.windowPickerOpen
        }
      }

      Loader {
        id: windowPickerLoader
        Layout.fillWidth: true
        active: root.windowPickerOpen && root.liveAvailable
        visible: active
        sourceComponent: windowPickerComponent
        onLoaded: root.revealLoader(windowPickerLoader)
      }

      NText {
        visible: (root.windowsNotice.text || "") !== ""
        Layout.fillWidth: true
        text: root.windowsNotice.text || ""
        pointSize: Style.fontSizeS
        color: root.windowsNotice.error ? HydraColor.mError : HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }
  }

  Component {
    id: windowPickerComponent

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      NText {
        Layout.fillWidth: true
        text: I18n.tr("studioPadGuide.move-picker-help")
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      UmbrielPadGuideWindowPicker {
        Layout.fillWidth: true
        windows: root.liveWindows
        excludeScratchpad: root.padName
        labelFor: appId => root.appTitle(appId)
        enabled: root.liveReady && !root.liveBusy
        onPicked: windowId => {
                    root.windowPickerOpen = false;
                    if (!windowId) {
                      root.controller.setNotice(root.padIndex, "windows", I18n.tr("studioPads.error-pick-window"), true);
                      return;
                    }
                    root.controller.addWindowToPad(root.padIndex, windowId);
                  }
      }
    }
  }

  Component {
    id: advancedComponent

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginL

      NSettingsSection {
        title: I18n.tr("studioPadGuide.spawn-title")
        description: I18n.tr("studioPadGuide.spawn-description")
        icon: "rocket"

        NText {
          visible: root.spawnCommand === ""
          Layout.fillWidth: true
          text: I18n.tr("studioPadGuide.spawn-empty")
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          visible: root.spawnDesktopId !== ""
          Layout.fillWidth: true
          text: I18n.tr("studioPadGuide.spawn-current", {
                          "app": root.spawnAppName
                        })
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          visible: root.spawnCustom
          Layout.fillWidth: true
          text: I18n.tr("studioPadGuide.spawn-custom")
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        Flow {
          Layout.fillWidth: true
          spacing: Style.marginS

          NButton {
            text: root.spawnPickerOpen ? I18n.tr("studioPadGuide.spawn-picker-hide") : I18n.tr("studioPadGuide.spawn-choose")
            icon: root.spawnPickerOpen ? "check" : "rocket"
            backgroundColor: HydraColor.mSurfaceContainerHigh
            textColor: HydraColor.mOnSurface
            hoverColor: HydraColor.mSecondaryContainer
            textHoverColor: HydraColor.mOnSecondaryContainer
            enabled: root.padsEditable
            onClicked: root.spawnPickerOpen = !root.spawnPickerOpen
          }

          NButton {
            visible: root.spawnCommand !== ""
            text: I18n.tr("studioPadGuide.spawn-clear")
            backgroundColor: HydraColor.mSurfaceContainerHigh
            textColor: HydraColor.mOnSurfaceVariant
            hoverColor: HydraColor.mSurfaceContainerHighest
            textHoverColor: HydraColor.mOnSurface
            enabled: root.padsEditable
            onClicked: root.controller.clearSpawnEmpty(root.padIndex)
          }
        }

        Loader {
          id: spawnPickerLoader
          Layout.fillWidth: true
          active: root.spawnPickerOpen && root.padsEditable
          visible: active
          sourceComponent: spawnPickerComponent
          onLoaded: root.revealLoader(spawnPickerLoader)
        }

        NText {
          visible: (root.spawnNotice.text || "") !== ""
          Layout.fillWidth: true
          text: root.spawnNotice.text || ""
          pointSize: Style.fontSizeS
          color: root.spawnNotice.error ? HydraColor.mError : HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }

      UmbrielPadAdvanced {
        controller: root.controller
        pad: root.pad
        padIndex: root.padIndex
        diagnostics: root.diagnostics
        padsEditable: root.padsEditable
        bindsEditable: root.bindsEditable
        duplicateName: root.duplicateName
      }
    }
  }
}
