pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "Chords.js" as Chords
import qs.Commons
import qs.Services.UI
import qs.Widgets

ColumnLayout {
  id: root

  property string chord: ""
  property string mod: "Super"
  property string submap: ""
  property var rows: []
  property bool conflict: false
  property string conflictLabel: ""
  property bool recording: false
  property string forming: ""
  property string feedback: ""
  property bool manualOpen: false
  property string manualText: ""
  property bool virtualOpen: false
  property string heldModifiers: ""

  signal captured(string chord)
  signal cleared()

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  spacing: Style.marginS

  readonly property string waitingText: StudioText.t("Preparing the keyboard…", "Preparando o teclado…")
  readonly property string manualNormalized: Chords.normalize(root.manualText)
  readonly property bool manualInvalid: root.manualText.trim() !== "" && root.manualNormalized === ""

  function isModifierKey(key) {
    return key === Qt.Key_Control || key === Qt.Key_Shift || key === Qt.Key_Alt || key === Qt.Key_Meta;
  }

  function heldModifiersFor(event) {
    let modifiers = event.modifiers;
    if (event.key === Qt.Key_Control)
      modifiers |= Qt.ControlModifier;
    else if (event.key === Qt.Key_Shift)
      modifiers |= Qt.ShiftModifier;
    else if (event.key === Qt.Key_Alt)
      modifiers |= Qt.AltModifier;
    else if (event.key === Qt.Key_Meta)
      modifiers |= Qt.MetaModifier;
    return modifiers;
  }

  function modifiersAfterRelease(event) {
    let modifiers = event.modifiers;
    if (event.key === Qt.Key_Control)
      modifiers &= ~Qt.ControlModifier;
    else if (event.key === Qt.Key_Shift)
      modifiers &= ~Qt.ShiftModifier;
    else if (event.key === Qt.Key_Alt)
      modifiers &= ~Qt.AltModifier;
    else if (event.key === Qt.Key_Meta)
      modifiers &= ~Qt.MetaModifier;
    return modifiers;
  }

  function modifierNames(modifiers) {
    const names = [];
    if (modifiers & Qt.MetaModifier)
      names.push("Super");
    if (modifiers & Qt.ControlModifier)
      names.push("Ctrl");
    if (modifiers & Qt.AltModifier)
      names.push("Alt");
    if (modifiers & Qt.ShiftModifier)
      names.push("Shift");
    return names;
  }

  function updateHeld(modifiers) {
    const names = root.modifierNames(modifiers);
    root.heldModifiers = names.join("+");
    if (!root.recording)
      return;
    root.forming = names.length > 0
      ? StudioText.t("Currently held modifiers: ", "Modificadores pressionados: ") + root.heldModifiers
      : StudioText.t("Hold the modifiers and press a key…", "Segure os modificadores e pressione uma tecla…");
  }

  function chordFromEvent(event) {
    if (root.mod !== "Alt")
      return Chords.normalize(Chords.fromEvent(event));
    if (event.modifiers & Qt.MetaModifier)
      return "";
    const key = Chords.keyName(event);
    if (!key)
      return "";
    const mods = [];
    if (event.modifiers & Qt.AltModifier)
      mods.push("Mod");
    if (event.modifiers & Qt.ControlModifier)
      mods.push("Ctrl");
    if (event.modifiers & Qt.ShiftModifier)
      mods.push("Shift");
    return Chords.normalize(mods.concat(key).join("+"));
  }

  function startRecording() {
    if (!root.enabled || root.recording)
      return;
    root.feedback = "";
    root.heldModifiers = "";
    root.forming = root.waitingText;
    root.recording = true;
    PanelService.isKeybindRecording = true;
    capturePopup.open();
    captureTimer.restart();
  }

  function stopRecording() {
    captureTimer.stop();
    root.recording = false;
    root.forming = "";
    root.heldModifiers = "";
    PanelService.isKeybindRecording = false;
    if (capturePopup.opened)
      capturePopup.close();
  }

  function cancelRecording() {
    if (!root.recording)
      return;
    root.stopRecording();
    root.feedback = StudioText.t("Recording cancelled.", "Gravação cancelada.");
  }

  function commitRecording(value) {
    root.stopRecording();
    const normalized = Chords.normalize(value);
    if (!normalized) {
      root.feedback = StudioText.t("That shortcut is not valid.", "Essa combinação não é válida.");
      return;
    }
    root.feedback = "";
    root.captured(normalized);
  }

  function acceptManual() {
    if (root.manualInvalid)
      return;
    if (root.manualNormalized === "") {
      root.feedback = StudioText.t("That shortcut is not valid.", "Essa combinação não é válida.");
      return;
    }
    root.feedback = "";
    root.manualOpen = false;
    root.captured(root.manualNormalized);
  }

  function acceptVirtual(value) {
    const normalized = Chords.normalize(value);
    if (!normalized || normalized.split("+").length < 2) {
      root.feedback = StudioText.t("Choose at least one modifier and a key.", "Escolha pelo menos um modificador e uma tecla.");
      return;
    }
    root.feedback = "";
    root.virtualOpen = false;
    root.captured(normalized);
  }

  onManualOpenChanged: {
    if (root.manualOpen) {
      root.manualText = root.chord || "";
      root.virtualOpen = false;
      manualInput.forceActiveFocus();
    }
  }
  onVirtualOpenChanged: {
    if (root.virtualOpen)
      root.manualOpen = false;
  }

  Component.onDestruction: {
    captureTimer.stop();
    if (root.recording) {
      root.recording = false;
      PanelService.isKeybindRecording = false;
    }
  }

  ShortcutInhibitor {
    id: inhibitor
    window: root.QsWindow ? root.QsWindow.window : null
    enabled: root.recording
    onActiveChanged: {
      if (active && root.recording && capturePopup.opened) {
        captureScope.forceActiveFocus();
        root.updateHeld(0);
      }
    }
    onCancelled: root.cancelRecording()
  }

  Connections {
    target: root.Window.window
    function onActiveChanged() {
      if (root.recording && root.Window.window && !root.Window.window.active)
        root.cancelRecording();
    }
  }

  Timer {
    id: captureTimer
    interval: 15000
    onTriggered: {
      if (!root.recording)
        return;
      root.stopRecording();
      root.feedback = StudioText.t("Time ran out after 15 seconds. Try again.", "O tempo acabou após 15 segundos. Tente novamente.");
    }
  }

  RowLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginS

    NText {
      visible: String(root.submap || "") !== ""
      text: StudioText.t("Submap: ", "Submapa: ") + String(root.submap || "")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
    }
  }

  Rectangle {
    id: stage
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    implicitHeight: stageLayout.implicitHeight + Style.marginL * 2
    radius: Style.radiusM
    color: HydraColor.mSurfaceContainerHigh
    border.color: root.conflict ? HydraColor.mError : (root.recording ? HydraColor.mPrimary : "transparent")
    border.width: root.conflict || root.recording ? Style.borderM : 0
    clip: true
    Accessible.role: Accessible.Grouping
    Accessible.name: String(root.chord || "") !== ""
                     ? StudioText.t("Shortcut %1", "Atalho %1").arg(root.chord)
                     : StudioText.t("No shortcut assigned", "Sem atalho atribuído")
    Accessible.description: root.conflict && root.conflictLabel !== ""
                            ? StudioText.t("Conflicts with: ", "Conflita com: ") + root.conflictLabel
                            : ""

    ColumnLayout {
      id: stageLayout
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.marginL
      spacing: Style.marginS

      Item {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        implicitHeight: Math.max(Math.round(48 * Style.uiScaleRatio), chordStage.implicitHeight)

        NKeyChord {
          id: chordStage
          anchors.centerIn: parent
          width: Math.min(implicitWidth, parent.width)
          visible: String(root.chord || "") !== ""
          chord: root.chord || ""
          mod: root.mod || "Super"
        }

        NText {
          anchors.centerIn: parent
          width: Math.min(implicitWidth, parent.width)
          visible: String(root.chord || "") === ""
          text: StudioText.t("No shortcut assigned", "Sem atalho atribuído")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeM
          horizontalAlignment: Text.AlignHCenter
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: root.recording || root.feedback !== ""
        text: root.recording ? (root.forming !== "" ? root.forming : root.waitingText) : root.feedback
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    text: StudioText.t("Click Record shortcut and press the keys, or choose an option below.", "Clique em Gravar combinação e pressione as teclas, ou escolha uma opção abaixo.")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  Flow {
    Layout.fillWidth: true
    spacing: Style.marginS

    NButton {
      text: root.recording ? StudioText.t("Cancel recording", "Cancelar gravação") : StudioText.t("Record shortcut", "Gravar combinação")
      icon: root.recording ? "x" : "keyboard"
      backgroundColor: root.recording ? HydraColor.mErrorContainer : HydraColor.mPrimary
      textColor: root.recording ? HydraColor.mOnErrorContainer : HydraColor.mOnPrimary
      hoverColor: root.recording ? HydraColor.mErrorContainer : HydraColor.mPrimary
      textHoverColor: root.recording ? HydraColor.mOnErrorContainer : HydraColor.mOnPrimary
      enabled: root.enabled
      onClicked: {
        if (root.recording)
          root.cancelRecording();
        else
          root.startRecording();
      }
    }

    NButton {
      text: StudioText.t("Type manually", "Digitar manualmente")
      icon: "pencil"
      backgroundColor: root.manualOpen ? HydraColor.mSecondaryContainer : HydraColor.mSurfaceContainerHigh
      textColor: root.manualOpen ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurface
      hoverColor: HydraColor.mSecondaryContainer
      textHoverColor: HydraColor.mOnSecondaryContainer
      enabled: root.enabled && !root.recording
      onClicked: root.manualOpen = !root.manualOpen
    }

    NButton {
      text: StudioText.t("Virtual keyboard", "Teclado virtual")
      icon: "keyboard"
      backgroundColor: root.virtualOpen ? HydraColor.mSecondaryContainer : HydraColor.mSurfaceContainerHigh
      textColor: root.virtualOpen ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurface
      hoverColor: HydraColor.mSecondaryContainer
      textHoverColor: HydraColor.mOnSecondaryContainer
      enabled: root.enabled && !root.recording
      onClicked: root.virtualOpen = !root.virtualOpen
    }

    NButton {
      visible: String(root.chord || "") !== ""
      text: StudioText.t("Clear", "Limpar")
      icon: "x"
      backgroundColor: HydraColor.mSurfaceContainerHigh
      textColor: HydraColor.mOnSurface
      hoverColor: HydraColor.mErrorContainer
      textHoverColor: HydraColor.mOnErrorContainer
      enabled: root.enabled && !root.recording
      onClicked: root.cleared()
    }
  }

  ColumnLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.manualOpen
    spacing: Style.marginS

    NTextInput {
      id: manualInput
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      label: StudioText.t("Type the shortcut", "Digite a combinação")
      description: StudioText.t("Join the keys with +, for example Super+Space or Ctrl+Alt+T. Press Enter to use it.", "Junte as teclas com +, por exemplo Super+Space ou Ctrl+Alt+T. Pressione Enter para usar.")
      placeholderText: "Super+Space"
      text: root.manualText
      onTextChanged: if (root.manualText !== text)
                       root.manualText = text
      onAccepted: root.acceptManual()
    }

    Item {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      implicitHeight: Math.round(44 * Style.uiScaleRatio)
      visible: root.manualNormalized !== ""

      NKeyChord {
        anchors.centerIn: parent
        width: Math.min(implicitWidth, parent.width)
        chord: root.manualNormalized
        mod: root.mod || "Super"
      }
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      visible: root.manualInvalid
      text: StudioText.t("Invalid shortcut. Use modifiers plus one key.", "Combinação inválida. Use modificadores mais uma tecla.")
      color: HydraColor.mError
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NButton {
      text: StudioText.t("Use this shortcut", "Usar esta combinação")
      enabled: root.manualNormalized !== ""
      onClicked: root.acceptManual()
    }
  }

  ColumnLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.virtualOpen
    spacing: Style.marginS

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: StudioText.t("Click the modifiers you want, then click a key. Use Clear to start over.", "Clique nos modificadores desejados e depois em uma tecla. Use Limpar para recomeçar.")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    Item {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      implicitHeight: virtualKeyboard.implicitHeight
      clip: true

      NVirtualKeyboard {
        id: virtualKeyboard
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: implicitHeight
        chord: root.chord || ""
        mod: root.mod || "Super"
        rows: root.rows || []
        submap: root.submap || ""
        onChosen: value => root.acceptVirtual(value)
      }
    }
  }

  Popup {
    id: capturePopup
    anchors.centerIn: Overlay.overlay
    width: Overlay.overlay ? Math.min(500 * Style.uiScaleRatio, Overlay.overlay.width - Style.marginXL * 2) : 460
    height: Math.min(Overlay.overlay ? Overlay.overlay.height - Style.marginXL * 2 : 520, captureLayout.implicitHeight + padding * 2)
    padding: Style.marginL
    modal: true
    focus: true
    closePolicy: Popup.NoAutoClose
    background: NMaterialSurface {
      color: HydraColor.mSurface
      radius: Style.radiusL
      border.color: HydraColor.mPrimary
      border.width: Style.borderS
    }
    onOpened: captureScope.forceActiveFocus()
    onClosed: if (root.recording)
                root.cancelRecording()

    contentItem: FocusScope {
      id: captureScope
      focus: true

      onActiveFocusChanged: {
        if (!activeFocus && root.recording)
          root.cancelRecording();
      }

      Keys.onPressed: event => {
        event.accepted = true;
        if (!root.recording || event.isAutoRepeat)
          return;
        if (event.key === Qt.Key_Escape) {
          root.cancelRecording();
          return;
        }
        if (root.isModifierKey(event.key)) {
          root.updateHeld(root.heldModifiersFor(event));
          return;
        }
        if (!inhibitor.active)
          return;
        const chord = root.chordFromEvent(event);
        if (chord !== "") {
          root.commitRecording(chord);
          return;
        }
        root.forming = StudioText.t("That shortcut is not valid. Try again.", "Essa combinação não é válida. Tente novamente.");
      }

      Keys.onReleased: event => {
        if (!root.recording)
          return;
        event.accepted = true;
        if (!event.isAutoRepeat)
          root.updateHeld(root.modifiersAfterRelease(event));
      }

      ColumnLayout {
        id: captureLayout
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.marginM

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: StudioText.t("Record shortcut", "Gravar combinação")
          color: HydraColor.mOnSurface
          pointSize: Style.fontSizeL
          font.weight: Style.fontWeightSemiBold
          horizontalAlignment: Text.AlignHCenter
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        Rectangle {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          implicitHeight: Math.max(Math.round(60 * Style.uiScaleRatio), popupKeys.implicitHeight) + Style.marginM * 2
          radius: Style.radiusM
          color: HydraColor.mSurfaceContainerHigh
          border.color: HydraColor.mPrimary
          border.width: Style.borderS
          clip: true

          NKeyChord {
            id: popupKeys
            anchors.centerIn: parent
            width: Math.min(implicitWidth, parent.width - Style.marginM * 2)
            visible: root.heldModifiers !== ""
            chord: root.heldModifiers
            mod: root.mod || "Super"
          }

          NText {
            anchors.centerIn: parent
            width: Math.min(implicitWidth, parent.width - Style.marginM * 2)
            visible: root.heldModifiers === ""
            text: StudioText.t("Waiting for keys…", "Aguardando teclas…")
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeM
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }
        }

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: inhibitor.active ? (root.forming !== "" ? root.forming : root.waitingText) : root.waitingText
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeM
          horizontalAlignment: Text.AlignHCenter
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: StudioText.t("Press the keys on your physical keyboard. Press Esc to cancel. Recording stops on its own after 15 seconds.", "Pressione as teclas no teclado físico. Pressione Esc para cancelar. A gravação para sozinha após 15 segundos.")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          horizontalAlignment: Text.AlignHCenter
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NButton {
          Layout.fillWidth: true
          text: StudioText.t("Cancel", "Cancelar")
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mOnSurface
          hoverColor: HydraColor.mSurfaceContainerHighest
          textHoverColor: HydraColor.mOnSurface
          onClicked: root.cancelRecording()
        }
      }
    }
  }
}
