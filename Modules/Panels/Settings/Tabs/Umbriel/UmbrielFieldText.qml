pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Dialogs
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root

  property var field
  property bool dialogActive: false
  property string dialogPath: ""

  Layout.fillWidth: true
  spacing: Style.marginS

  readonly property bool numericUnion: field && field.descriptor.type === "int_or_string"
  readonly property bool isPath: field && field.descriptor.format === "path" && !numericUnion
  readonly property string syncedText: {
    if (!field || field.effectiveValue === undefined || field.effectiveValue === null) return "";
    return String(field.effectiveValue);
  }

  Component.onCompleted: {
    if (typeof textInput !== "undefined" && textInput)
      textInput.text = root.syncedText;
    root.dialogPath = root.syncedText;
  }
  onSyncedTextChanged: {
    if (typeof textInput !== "undefined" && textInput) {
      if (!textInput.inputItem.activeFocus)
        textInput.text = root.syncedText;
    }
    root.dialogPath = root.syncedText;
  }

  function commit(value) {
    if (!root.field) return;
    if (root.numericUnion) {
      const trimmed = String(value || "").trim();
      if (trimmed === "") {
        root.field.edited(undefined);
        return;
      }
      if (/^-?\d+$/.test(trimmed))
        root.field.edited(parseInt(trimmed, 10));
      else
        root.field.edited(trimmed);
      return;
    }
    root.field.edited(String(value));
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.marginS

    NTextInput {
      id: textInput
      Layout.fillWidth: true
      label: ""
      description: ""
      placeholderText: root.numericUnion
        ? I18n.tr("studioFields.ui.numberOrNamePlaceholder")
        : I18n.tr("studioFields.ui.valuePlaceholder")
      inputMethodHints: Qt.ImhNone
      onEditingFinished: root.commit(text)
    }

    NIconButton {
      visible: root.isPath
      Layout.alignment: Qt.AlignVCenter
      icon: "folder"
      tooltipText: I18n.tr("studioFields.ui.chooseFile")
      onClicked: {
        root.dialogActive = true;
        Qt.callLater(function () {
          if (fileDialogLoader.item)
            fileDialogLoader.item.open();
        });
      }
    }
  }

  Loader {
    id: fileDialogLoader
    active: root.dialogActive
    sourceComponent: fileDialogComponent
    onLoaded: {
      if (item) {
        item.title = I18n.tr("studioFields.ui.chooseFileTitle");
        item.currentFolder = root.syncedText.startsWith("/")
          ? ("file:///" + root.syncedText.slice(0, root.syncedText.lastIndexOf("/") + 1)).replace(/\/+/g, "/").replace("file:/", "file:///")
          : "file://" + Qt.resolvedUrl(".").toString().replace("file://", "").replace(/\/$/, "");
      }
    }
  }

  Component {
    id: fileDialogComponent
    FileDialog {
      fileMode: FileDialog.OpenFile
      onAccepted: {
        let path = selectedFile.toString();
        if (path.startsWith("file://"))
          path = decodeURIComponent(path.slice(7));
        root.commit(path);
        root.dialogActive = false;
      }
      onRejected: root.dialogActive = false
    }
  }
}
