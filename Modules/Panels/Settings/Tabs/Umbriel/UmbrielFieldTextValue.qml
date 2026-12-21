import QtQuick
import qs.Widgets

NTextInput {
  id: root

  property var value
  property bool emptyRemoves: true

  signal committed(var value)

  readonly property string valueText: value === undefined || value === null ? "" : String(value)

  Component.onCompleted: text = valueText
  onValueTextChanged: {
    if (typeof inputItem !== "undefined" && inputItem && !inputItem.activeFocus)
      text = valueText;
  }
  onEditingFinished: {
    const trimmed = text.trim();
    committed(trimmed === "" && emptyRemoves ? undefined : (emptyRemoves ? trimmed : text));
  }
}
