import QtQuick
import QtQuick.Layouts
import "Helpers/LauncherArtwork.js" as LauncherArtwork
import qs.Commons
import qs.Widgets

FocusScope {
  id: root
  required property var launcher
  property var folder: null
  property string appId: ""
  property string parentId: ""
  property string chosenIcon: "folder"
  property string chosenColor: "primary"
  property string folderName: ""
  property var selectedApps: []
  property string iconQuery: ""
  property string appQuery: ""
  property bool confirmDelete: false
  property bool pickingApps: false

  readonly property bool editing: !!folder
  readonly property bool smart: folder?.mode === "smart"
  readonly property int previewCount: selectedApps.length
  readonly property var previewEntries: launcher ? launcher.browseModel.entriesForIds(selectedApps) : []
  readonly property var previewFolder: ({ "mode": "manual", "icon": root.chosenIcon, "color": root.chosenColor, "entries": root.previewEntries })
  readonly property var filteredIcons: {
    const query = root.iconQuery.trim().toLowerCase();
    if (query === "")
      return LauncherArtwork.folderIconChoices;
    return LauncherArtwork.folderIconChoices.filter(name => name.toLowerCase().includes(query));
  }
  readonly property var visibleApps: launcher ? launcher.browseModel.visibleApps : []
  readonly property var filteredApps: {
    const query = root.appQuery.trim().toLowerCase();
    const apps = root.visibleApps;
    if (query === "")
      return apps;
    return apps.filter(app => {
      const name = String(app.name || "").toLowerCase();
      const desc = String(app.genericName || app.comment || "").toLowerCase();
      const identity = launcher && launcher.defaultProvider ? String(launcher.defaultProvider.getAppKey(app) || "").toLowerCase() : "";
      return name.includes(query) || desc.includes(query) || identity.includes(query);
    });
  }
  readonly property string titleText: I18n.tr(folder ? "launcher-home.edit-folder" : (parentId ? "launcher-home.new-subfolder" : "launcher-home.new-folder"))

  function reset() {
    folderName = folder?.name || "";
    chosenIcon = folder?.icon || "folder";
    chosenColor = folder ? LauncherArtwork.folderColor(folder) : "primary";
    selectedApps = folder ? (folder.apps || []).slice() : (appId ? [String(appId)] : []);
    iconQuery = "";
    appQuery = "";
    confirmDelete = false;
    pickingApps = false;
    Qt.callLater(() => {
      const field = pickingApps ? appSearch : nameInput;
      field.inputItem.forceActiveFocus();
      field.inputItem.selectAll();
    });
  }
  Component.onCompleted: reset()

  function appKey(app) {
    return launcher && launcher.defaultProvider && launcher.defaultProvider.getAppKey ? launcher.defaultProvider.getAppKey(app) : String(app?.id || app?.name || "");
  }
  function isSelectedApp(app) {
    return root.selectedApps.includes(appKey(app));
  }
  function toggleApp(app) {
    const key = appKey(app);
    const next = root.selectedApps.slice();
    const index = next.indexOf(key);
    if (index >= 0)
      next.splice(index, 1);
    else
      next.push(key);
    root.selectedApps = next;
  }
  function save() {
    if (root.folderName.trim() === "")
      return;
    const palette = root.selectedApps.slice();
    const identity = root.launcher.browseModel.saveFolder(root.folder?.id || "", root.folderName, root.chosenIcon, root.appId, root.parentId, {
      "color": root.chosenColor,
      "apps": palette
    });
    if (!identity)
      return;
    root.launcher.finishFolderEditor(identity, root.parentId, !root.folder);
  }
  function deleteFolder() {
    if (!root.folder)
      return;
    if (!root.confirmDelete) {
      root.confirmDelete = true;
      return;
    }
    root.launcher.finishFolderDelete(root.folder.id, root.parentId);
  }

  Accessible.role: Accessible.Dialog
  Accessible.name: root.titleText
  Keys.onEscapePressed: root.launcher.closeFolderEditor()

  Rectangle {
    anchors.fill: parent
    color: Qt.alpha(HydraColor.mSurface, 0.88)
    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.AllButtons
      onWheel: wheel => wheel.accepted = true
    }
  }

  NBox {
    id: dialog
    anchors.centerIn: parent
    width: Math.max(1, Math.min(root.width - Style.margin2L, Math.round(640 * Style.uiScaleRatio)))
    height: Math.max(1, Math.min(root.height - Style.margin2L, Math.round(620 * Style.uiScaleRatio)))
    color: Luminous.surface
    forceOpaque: true
    radius: Style.radiusL
    border.width: 0
    focus: true

    ColumnLayout {
      anchors.fill: parent
      anchors.margins: Style.marginL
      spacing: Style.marginM

      RowLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS
        NIcon { icon: root.editing ? "edit" : "folder-plus"; pointSize: Style.fontSizeL; color: Luminous.accent }
        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: root.titleText
          pointSize: Style.fontSizeL
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mOnSurface
          elide: Text.ElideRight
        }
        NIconButton {
          icon: "x"
          tooltipText: I18n.tr("common.close")
          baseSize: Math.round(Luminous.height / Style.uiScaleRatio * 0.82)
          colorBg: "transparent"
          colorBorder: "transparent"
          colorFg: HydraColor.mOnSurfaceVariant
          colorBgHover: HydraColor.mPrimaryContainer
          colorFgHover: HydraColor.mOnPrimaryContainer
          onClicked: root.launcher.closeFolderEditor()
        }
      }

      RowLayout {
        Layout.fillWidth: true
        NButton {
          Layout.fillWidth: true
          luminous: true
          outlined: root.pickingApps
          icon: "palette"
          text: I18n.tr("common.appearance")
          onClicked: { root.pickingApps = false; bodyFlickable.contentY = 0; }
        }
        NButton {
          Layout.fillWidth: true
          luminous: true
          outlined: !root.pickingApps
          icon: "apps"
          text: I18n.tr("launcher-home.select-apps") + " · " + root.previewCount
          onClicked: { root.pickingApps = true; bodyFlickable.contentY = 0; }
        }
      }

      Flickable {
        id: bodyFlickable
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentWidth: width
        contentHeight: bodyColumn.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        interactive: contentHeight > height

        ColumnLayout {
          id: bodyColumn
          width: bodyFlickable.width
          spacing: Style.marginM

          NTextInput {
            id: nameInput
            Layout.fillWidth: true
            luminous: true
            label: I18n.tr("launcher-home.folder-name")
            text: root.folderName
            onTextChanged: root.folderName = text
            onAccepted: root.save()
          }

          // Live preview answers before the folder is saved.
          NBox {
            Layout.fillWidth: true
            Layout.preferredHeight: previewRow.implicitHeight + Style.margin2M
            color: HydraColor.mSurfaceContainerHighest
            forceOpaque: true
            radius: Style.radiusM
            border.width: 0
            RowLayout {
              id: previewRow
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: Style.marginM
              anchors.rightMargin: Style.marginM
              spacing: Style.marginM
              LauncherFolderIcon {
                folder: root.previewFolder
                Layout.preferredWidth: implicitWidth * 1.25
                Layout.preferredHeight: Layout.preferredWidth
              }
              ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: Style.marginXXS
                NText {
                  Layout.fillWidth: true
                  text: root.folderName.trim() !== "" ? root.folderName : I18n.tr("launcher-home.folder-preview")
                  pointSize: Style.fontSizeM
                  font.weight: Style.fontWeightSemiBold
                  color: HydraColor.mOnSurface
                  elide: Text.ElideRight
                }
                NText {
                  Layout.fillWidth: true
                  text: I18n.trp("launcher-home.app-count", root.previewCount) + " · " + I18n.tr("launcher-home.folder-type-personal")
                  pointSize: Style.fontSizeXS
                  color: HydraColor.mOnSurfaceVariant
                  elide: Text.ElideRight
                }
                RowLayout {
                  spacing: Style.marginXS
                  Repeater {
                    model: root.previewEntries.slice(0, 5)
                    LauncherAppIcon {
                      required property var modelData
                      Layout.preferredWidth: Math.round(18 * Style.uiScaleRatio)
                      Layout.preferredHeight: Layout.preferredWidth
                      appIcon: modelData.icon || ""
                      Accessible.ignored: true
                    }
                  }
                }
              }
            }
          }

          NText {
            visible: !root.pickingApps
            text: I18n.tr("launcher-home.folder-color")
            pointSize: Style.fontSizeS
            font.weight: Style.fontWeightSemiBold
            color: HydraColor.mOnSurface
          }
          Flow {
            visible: !root.pickingApps
            Layout.fillWidth: true
            spacing: Style.marginS
            Repeater {
              model: LauncherArtwork.folderColorKeys
              LauncherHomeButton {
                id: colorChoice
                required property string modelData
                readonly property bool selected: root.chosenColor === modelData
                launcher: root.launcher
                text: I18n.tr("launcher-home.color." + modelData)
                implicitHeight: Math.round(root.launcher.metrics.pillHeight)
                padding: Style.marginS
                leftPadding: Style.marginM
                rightPadding: Style.marginM
                surface: selected ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainerHigh
                foreground: selected ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurface
                cornerRadius: height / 2
                Accessible.selected: selected
                onClicked: root.chosenColor = modelData
                contentItem: RowLayout {
                  spacing: Style.marginXS
                  Rectangle {
                    width: Math.round(14 * Style.uiScaleRatio)
                    height: width
                    radius: width / 2
                    color: root.launcher.folderColorAccent(colorChoice.modelData)
                    border.width: Style.borderS
                    border.color: Qt.alpha(HydraColor.mOnSurface, 0.25)
                  }
                  NText { text: colorChoice.text; pointSize: Style.fontSizeS; font.weight: colorChoice.selected ? Style.fontWeightSemiBold : Style.fontWeightRegular; color: colorChoice.foreground }
                }
              }
            }
          }

          RowLayout {
            visible: !root.pickingApps
            Layout.fillWidth: true
            spacing: Style.marginM
            NText { text: I18n.tr("launcher-home.folder-icon"); pointSize: Style.fontSizeS; font.weight: Style.fontWeightSemiBold; color: HydraColor.mOnSurface }
            Item { Layout.fillWidth: true }
            NTextInput {
              id: iconSearch
              Layout.fillWidth: true
              Layout.minimumWidth: Math.round(120 * Style.uiScaleRatio)
              Layout.maximumWidth: Math.round(240 * Style.uiScaleRatio)
              Layout.preferredWidth: Math.round(200 * Style.uiScaleRatio)
              Layout.preferredHeight: Luminous.height
              luminous: true
              placeholderText: I18n.tr("launcher-home.search-icons")
              text: root.iconQuery
              inputIconName: "search"
              onTextChanged: root.iconQuery = text
            }
          }
          Flow {
            visible: !root.pickingApps
            Layout.fillWidth: true
            spacing: Style.marginXS
            Repeater {
              model: root.filteredIcons
              LauncherHomeButton {
                id: iconChoice
                required property string modelData
                readonly property bool selected: root.chosenIcon === modelData
                launcher: root.launcher
                text: modelData
                implicitWidth: Math.round(40 * Style.uiScaleRatio)
                implicitHeight: implicitWidth
                padding: 0
                cornerRadius: Style.radiusM
                surface: selected ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainerHigh
                foreground: selected ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurfaceVariant
                Accessible.name: I18n.tr("launcher-home.icon", { "name": modelData })
                Accessible.selected: selected
                onClicked: root.chosenIcon = modelData
                contentItem: NIcon { icon: iconChoice.modelData; pointSize: Style.fontSizeL; color: iconChoice.foreground }
              }
            }
          }
          NText {
            visible: !root.pickingApps && root.filteredIcons.length === 0
            Layout.fillWidth: true
            text: I18n.tr("launcher-home.no-icon-results")
            pointSize: Style.fontSizeS
            color: HydraColor.mOnSurfaceVariant
          }

          NTextInput {
            id: appSearch
            visible: root.pickingApps
            Layout.fillWidth: true
            luminous: true
            placeholderText: I18n.tr("launcher-home.search-apps")
            text: root.appQuery
            inputIconName: "search"
            onTextChanged: root.appQuery = text
          }
          NText {
            visible: root.pickingApps && root.filteredApps.length === 0
            text: I18n.tr("common.no-results")
            color: HydraColor.mOnSurfaceVariant
          }
          Flow {
            visible: root.pickingApps
            Layout.fillWidth: true
            spacing: Style.marginXS
            Repeater {
              model: root.pickingApps ? root.filteredApps : []
              LauncherHomeButton {
                id: appChoice
                required property var modelData
                readonly property string key: root.appKey(modelData)
                readonly property bool selected: root.selectedApps.includes(key)
                launcher: root.launcher
                text: modelData.name || ""
                implicitHeight: Math.round(root.launcher.metrics.pillHeight)
                padding: Style.marginS
                leftPadding: Style.marginS
                rightPadding: Style.marginM
                surface: selected ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainerHigh
                foreground: selected ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurface
                cornerRadius: height / 2
                Accessible.selected: selected
                onClicked: root.toggleApp(modelData)
                contentItem: RowLayout {
                  spacing: Style.marginXS
                  LauncherAppIcon { Layout.preferredWidth: Math.round(18 * Style.uiScaleRatio); Layout.preferredHeight: Layout.preferredWidth; appIcon: appChoice.modelData.icon || "" }
                  NText { text: appChoice.text; pointSize: Style.fontSizeS; color: appChoice.foreground; elide: Text.ElideRight; maximumLineCount: 1 }
                  NIcon { visible: appChoice.selected; icon: "check"; pointSize: Style.fontSizeXS; color: appChoice.foreground }
                }
              }
            }
          }
        }
      }

      RowLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS
        LauncherHomeButton {
          visible: root.editing
          launcher: root.launcher
          text: I18n.tr(root.confirmDelete ? "launcher-home.confirm-delete" : "launcher-home.delete-folder")
          implicitHeight: Luminous.height
          padding: Style.marginS
          leftPadding: Style.marginM
          rightPadding: Style.marginM
          surface: root.confirmDelete ? HydraColor.mErrorContainer : "transparent"
          foreground: root.confirmDelete ? HydraColor.mOnErrorContainer : HydraColor.mError
          cornerRadius: Luminous.radius
          onClicked: root.deleteFolder()
        }
        Item { Layout.fillWidth: true }
        NButton {
          luminous: true
          text: I18n.tr("common.cancel")
          outlined: true
          onClicked: root.launcher.closeFolderEditor()
        }
        NButton {
          luminous: true
          text: I18n.tr("common.save")
          icon: "check"
          enabled: root.folderName.trim() !== ""
          onClicked: root.save()
        }
      }
    }
  }
}
