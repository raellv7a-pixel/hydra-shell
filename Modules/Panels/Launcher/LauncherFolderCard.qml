import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

LauncherHomeButton {
  id: root
  required property var folder
  required property var homeView
  required property int folderIndex
  readonly property bool selected: launcher.folderExpanded && launcher.activeFolderId === folder.id
  readonly property bool dropActive: launcher.dropTargetKind === "folder" && launcher.dropTargetId === folder.id && launcher.dragActive
  readonly property bool createdHighlight: launcher.justCreatedFolderId === folder.id
  readonly property bool smart: folder.mode === "smart"
  readonly property string typeKey: smart ? "launcher-home.folder-type-smart" : "launcher-home.folder-type-personal"
  surface: selected ? HydraColor.mPrimaryContainer : Luminous.surface
  foreground: selected ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurface
  pressFeedback: true
  raisedSurface: true
  Accessible.selected: selected
  Accessible.description: I18n.trp("launcher-home.app-count", folder.entries.length) + " · " + I18n.tr(typeKey)
  onSelectedChanged: if (selected) launcher.folderAnchor = root
  Component.onCompleted: {
    if (selected) launcher.folderAnchor = root;
    if (folder && folder.mode === "manual")
      launcher.registerDropTarget(root, { "kind": "folder", "id": folder.id, "folderId": folder.id, "childId": "", "manual": true, "label": folder.name || "", "token": "folder:" + folder.id });
  }
  Component.onDestruction: launcher.unregisterDropTarget(root)
  text: folder.name
  padding: launcher.metrics.padding
  topPadding: padding
  bottomPadding: padding
  implicitHeight: contentItem.implicitHeight + topPadding + bottomPadding
  onClicked: selected ? launcher.closeExpandedFolder() : launcher.openFolder(folder.id, root)
  onContextRequested: if (!smart) launcher.editFolder(folder)
  Keys.onPressed: event => {
    if (event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))) {
      if (!root.smart)
        root.launcher.editFolder(root.folder);
      event.accepted = true;
      return;
    }
    if (!homeView.navigateFolder(folderIndex, event))
      launcher.handleHomeItemKey(event, root);
  }
  Rectangle {
    anchors.fill: parent
    radius: root.cornerRadius
    visible: root.selected || root.dropActive || root.createdHighlight
    color: "transparent"
    border.width: root.dropActive || root.createdHighlight ? Style.borderM : Style.borderS
    border.color: root.dropActive ? Luminous.echo : Luminous.accent
    opacity: root.dropActive ? 1.0 : (root.createdHighlight ? 0.85 : 0.7)
    z: 2
    Accessible.ignored: true
  }
  contentItem: ColumnLayout {
    spacing: root.launcher.metrics.folderGap
    RowLayout {
      Layout.fillWidth: true
      Layout.minimumHeight: root.launcher.metrics.sectionHeaderHeight
      spacing: root.launcher.metrics.gapS
      LauncherFolderIcon { folder: root.folder; Layout.preferredWidth: implicitWidth; Layout.preferredHeight: implicitHeight }
      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: 0
        NText { Layout.fillWidth: true; text: root.folder.name; color: root.foreground; font.weight: Style.fontWeightSemiBold; pointSize: Style.fontSizeL; elide: Text.ElideRight }
        RowLayout {
          Layout.fillWidth: true
          spacing: Style.marginXXS
          NIcon {
            icon: root.smart ? "star" : "user"
            pointSize: Style.fontSizeXS
            color: root.selected ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurfaceVariant
            Accessible.ignored: true
          }
          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: I18n.trp("launcher-home.app-count", root.folder.entries.length)
            pointSize: Style.fontSizeXS
            color: root.selected ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurfaceVariant
            elide: Text.ElideRight
          }
        }
      }
      NIcon { icon: root.selected ? "chevron-down" : "chevron-right"; color: root.selected ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurfaceVariant; pointSize: Style.fontSizeS; Accessible.ignored: true }
    }
    RowLayout {
      Layout.fillWidth: true
      spacing: root.launcher.metrics.gapS
      Repeater {
        model: root.folder.entries.slice(0, 4)
        LauncherAppIcon {
          required property var modelData
          Layout.preferredWidth: root.launcher.metrics.folderPreviewSize
          Layout.preferredHeight: Layout.preferredWidth
          appIcon: modelData.icon
          Accessible.ignored: true
        }
      }
      Item { Layout.fillWidth: true }
    }
  }
}
