import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

Popup {
  id: root

  property string dialogTitle: ""
  property string dialogBody: ""
  property string confirmLabel: ""
  property string cancelLabel: I18n.tr("studioAccess.common-cancel")
  property bool danger: true
  property bool _accepted: false

  signal confirmed
  signal cancelled

  modal: true
  focus: true
  dim: true
  closePolicy: Popup.CloseOnEscape
  anchors.centerIn: Overlay.overlay
  width: Overlay.overlay ? Math.min(480 * Style.uiScaleRatio, Overlay.overlay.width - Style.marginXL * 2) : 420
  height: Math.min(Overlay.overlay ? Overlay.overlay.height - Style.marginXL * 2 : 600, contentLayout.implicitHeight + padding * 2)
  padding: Style.marginL

  function ask(title, body, confirmText, isDanger) {
    dialogTitle = title || "";
    dialogBody = body || "";
    confirmLabel = confirmText || "";
    danger = isDanger !== false;
    _accepted = false;
    open();
  }

  function accept() {
    _accepted = true;
    close();
    confirmed();
  }

  function dismiss() {
    close();
  }

  onClosed: {
    const accepted = _accepted;
    _accepted = false;
    if (!accepted)
      cancelled();
  }

  background: NMaterialSurface {
    color: HydraColor.mSurface
    radius: Style.radiusL
    border.color: root.danger ? HydraColor.mError : HydraColor.mOutline
    border.width: Style.borderS
  }

  contentItem: ColumnLayout {
    id: contentLayout
    spacing: Style.marginL

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginM
      NSettingsIcon {
        icon: root.danger ? "alert-triangle" : "info-circle"
        size: Math.round(22 * Style.uiScaleRatio)
        color: root.danger ? HydraColor.mError : HydraColor.mPrimary
      }
      NText {
        Layout.fillWidth: true
        text: root.dialogTitle
        font.weight: Style.fontWeightBold
        pointSize: Style.fontSizeL
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
        Accessible.role: Accessible.Heading
      }
    }

    NText {
      Layout.fillWidth: true
      text: root.dialogBody
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginM
      Item {
        Layout.fillWidth: true
      }
      NButton {
        id: cancelButton
        text: root.cancelLabel
        outlined: true
        backgroundColor: HydraColor.mOnSurfaceVariant
        onClicked: root.dismiss()
      }
      NButton {
        text: root.confirmLabel
        backgroundColor: root.danger ? HydraColor.mError : HydraColor.mPrimary
        textColor: root.danger ? HydraColor.mOnError : HydraColor.mOnPrimary
        onClicked: root.accept()
      }
    }
  }

  onOpened: cancelButton.forceActiveFocus()
}
