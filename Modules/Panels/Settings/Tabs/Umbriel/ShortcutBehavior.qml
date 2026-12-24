pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "Chords.js" as Chords
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root

  property var row: ({})
  property var rows: []
  property var catalog: []
  property bool ready: false
  property bool advancedOpen: false

  signal changed(string field, var value)

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  spacing: Style.marginM

  readonly property var blockers: compactBlockers(root.row || {})
  readonly property bool hasErrors: root.submapInvalid !== "" || root.releaseInvalid !== "" || root.releaseWheelError !== "" || (root.row && root.row.compact === true && root.blockers.length > 0)
  readonly property var knownSubmaps: {
    const names = [];
    function add(value) {
      const name = String(value || "").trim();
      if (name !== "" && names.indexOf(name) === -1)
        names.push(name);
    }
    add(root.row && root.row.submap);
    for (const item of (root.rows || [])) {
      if (!item)
        continue;
      add(item.submap);
      if (item.type === "umbriel") {
        const match = /^submap\s+(.+)$/.exec(String(item.action || "").trim());
        if (match && match[1] !== "reset")
          add(match[1]);
      }
    }
    for (const item of (root.catalog || [])) {
      if (!item)
        continue;
      add(item.submap);
      if (item.type === "umbriel") {
        const match = /^submap\s+(.+)$/.exec(String(item.action || "").trim());
        if (match && match[1] !== "reset")
          add(match[1]);
      }
    }
    return names.sort();
  }
  readonly property string submapInvalid: (String((root.row && root.row.submap) || "") !== "" && !Chords.isValidSubmap(root.row.submap)) ? StudioText.t("The submap cannot be empty, be called \"disable\" or contain \"]\" or control characters.", "O submapa não pode ser vazio, chamar-se \"disable\" nem conter \"]\" ou caracteres de controle.") : ""
  readonly property string releaseInvalid: (String((root.row && root.row.release) || "") !== "" && !Chords.isValidRelease(root.row.release)) ? StudioText.t("Use a valid action name for the release action.", "Use um nome de ação válido para a ação ao soltar.") : ""
  readonly property string releaseWheelError: (String((root.row && root.row.release) || "") !== "" && String((root.row && root.row.chord) || "") !== "" && !Chords.releaseAllowedForChord(root.row.release, root.row.chord)) ? StudioText.t("An action on release is not supported for mouse wheel shortcuts.", "Ação ao soltar não é suportada para combinações com a roda do mouse.") : ""

  onHasErrorsChanged: if (root.hasErrors)
                        root.advancedOpen = true
  onAdvancedOpenChanged: advanced.expanded = root.advancedOpen

  function compactBlockers(value) {
    const result = [];
    if (!value)
      return result;
    if (String(value.release || "") !== "")
      result.push("release");
    if (String(value.submap || "") !== "")
      result.push("submap");
    if (value.repeat !== true)
      result.push("repeat");
    if (value.allow_when_locked === true)
      result.push("allow_when_locked");
    if (value.allow_when_inhibited === true)
      result.push("allow_when_inhibited");
    if (Number(value.cooldown_ms || 0) !== 0)
      result.push("cooldown_ms");
    return result;
  }

  function rowText(field) {
    return String((root.row && root.row[field]) || "");
  }

  Component.onCompleted: {
    root.ready = true;
    if (root.hasErrors)
      root.advancedOpen = true;
  }

  function commitCooldown() {
    const parsed = Math.max(0, Math.floor(Number(cooldownInput.text) || 0));
    const current = Number((root.row && root.row.cooldown_ms) || 0);
    if (parsed !== current || String(cooldownInput.text || "") !== String(parsed))
      root.changed("cooldown_ms", parsed);
  }

  function blockerLabel(field) {
    if (field === "release")
      return StudioText.t("release action", "ação ao soltar");
    if (field === "submap")
      return StudioText.t("submap", "submapa");
    if (field === "repeat")
      return StudioText.t("repeat", "repetição");
    if (field === "allow_when_locked")
      return StudioText.t("allow when locked", "permitir quando bloqueado");
    if (field === "allow_when_inhibited")
      return StudioText.t("allow when inhibited", "permitir quando inibido");
    if (field === "cooldown_ms")
      return StudioText.t("cooldown", "intervalo mínimo");
    return String(field);
  }

  ColumnLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginS

    NCheckbox {
      Layout.fillWidth: true
      label: StudioText.t("Active", "Ativo")
      description: String((root.row && root.row.chord) || "") === "" ? StudioText.t("Record a shortcut before activating this binding.", "Grave uma combinação antes de ativar este atalho.") : StudioText.t("Disabled shortcuts stay saved but do not respond.", "Atalhos desativados continuam salvos, mas não respondem.")
      checked: root.row ? root.row.enabled === true : false
      enabled: String((root.row && root.row.chord) || "") !== "" || (root.row && root.row.enabled === true)
      onToggled: checked => root.changed("enabled", checked)
    }

    NCheckbox {
      Layout.fillWidth: true
      label: StudioText.t("Repeat while held", "Repetir enquanto pressionado")
      description: StudioText.t("Keeps running the action again while the keys stay held down.", "Continua executando a ação enquanto as teclas permanecem pressionadas.")
      checked: root.row ? root.row.repeat === true : false
      onToggled: checked => root.changed("repeat", checked)
    }
  }

  NCollapsible {
    id: advanced
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    expanded: root.advancedOpen
    label: StudioText.t("Advanced options", "Opções avançadas")
    description: StudioText.t("Submap, action on release, blocking, wait time and compact form.", "Submapa, ação ao soltar, bloqueio, tempo de espera e forma compacta.")
    onToggled: expanded => root.advancedOpen = expanded

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: StudioText.t("Scope and action on release", "Alcance e ação ao soltar")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      font.weight: Style.fontWeightMedium
      wrapMode: Text.WordWrap
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginS

      NTextInput {
        id: submapInput
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        label: StudioText.t("Submap (optional)", "Submapa (opcional)")
        description: StudioText.t("Runs this shortcut only after you enter this mode. Leave empty for normal use.", "Usa este atalho só depois de entrar neste modo. Deixe vazio para o uso normal.")
        placeholderText: StudioText.t("e.g. resize", "ex.: resize")
        text: root.rowText("submap")
        onTextChanged: if (root.ready && root.rowText("submap") !== text)
                         root.changed("submap", text)
      }

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: root.submapInvalid !== ""
        text: root.submapInvalid
        color: HydraColor.mError
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Flow {
        Layout.fillWidth: true
        visible: root.knownSubmaps.length > 0
        spacing: Style.marginS

        Repeater {
          model: root.knownSubmaps

          delegate: NButton {
            required property string modelData
            text: modelData
            fontSize: Style.fontSizeS
            iconSize: Style.fontSizeM
            backgroundColor: modelData === String((root.row && root.row.submap) || "") ? HydraColor.mSecondaryContainer : HydraColor.mSurfaceContainerHigh
            textColor: modelData === String((root.row && root.row.submap) || "") ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurface
            hoverColor: HydraColor.mSecondaryContainer
            textHoverColor: HydraColor.mOnSecondaryContainer
            onClicked: root.changed("submap", modelData)
          }
        }
      }

      NButton {
        visible: String((root.row && root.row.submap) || "") !== ""
        text: StudioText.t("Clear submap", "Limpar submapa")
        icon: "x"
        fontSize: Style.fontSizeS
        iconSize: Style.fontSizeM
        backgroundColor: HydraColor.mSurfaceContainerHigh
        textColor: HydraColor.mOnSurface
        hoverColor: HydraColor.mSecondaryContainer
        textHoverColor: HydraColor.mOnSecondaryContainer
        onClicked: root.changed("submap", "")
      }
    }

    NTextInput {
      id: releaseInput
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      label: StudioText.t("Action on release (optional)", "Ação ao soltar (opcional)")
      description: StudioText.t("Runs a second action when you let go of the keys. Not available for mouse wheel shortcuts.", "Executa uma segunda ação ao soltar as teclas. Não está disponível para atalhos com a roda do mouse.")
      placeholderText: StudioText.t("e.g. workspace-switch 1", "ex.: workspace-switch 1")
      text: root.rowText("release")
      onTextChanged: if (root.ready && root.rowText("release") !== text)
                       root.changed("release", text)
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      visible: root.releaseInvalid !== "" || root.releaseWheelError !== ""
      text: root.releaseInvalid !== "" ? root.releaseInvalid : root.releaseWheelError
      color: HydraColor.mError
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: StudioText.t("When keys are blocked or held", "Quando as teclas são bloqueadas ou seguradas")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      font.weight: Style.fontWeightMedium
      wrapMode: Text.WordWrap
    }

    NCheckbox {
      Layout.fillWidth: true
      label: StudioText.t("Allow when the session is locked", "Permitir quando a sessão estiver bloqueada")
      description: StudioText.t("Lets this shortcut run on the lock screen. Use only for actions that are safe without unlocking.", "Permite executar este atalho na tela de bloqueio. Use só para ações seguras sem desbloquear.")
      checked: root.row ? root.row.allow_when_locked === true : false
      onToggled: checked => root.changed("allow_when_locked", checked)
    }

    NCheckbox {
      Layout.fillWidth: true
      label: StudioText.t("Allow when actions are inhibited", "Permitir quando as ações estiverem inibidas")
      description: StudioText.t("Keeps working when an app asks to block shortcuts, such as a game or fullscreen video. Use only when needed.", "Continua funcionando quando um aplicativo pede para bloquear atalhos, como jogos ou vídeo em tela cheia. Use só quando necessário.")
      checked: root.row ? root.row.allow_when_inhibited === true : false
      onToggled: checked => root.changed("allow_when_inhibited", checked)
    }

    NTextInput {
      id: cooldownInput
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      Layout.maximumWidth: Math.round(260 * Style.uiScaleRatio)
      label: StudioText.t("Minimum wait (milliseconds)", "Espera mínima (milissegundos)")
      description: StudioText.t("Time to wait before this shortcut can run again. 0 turns it off. 1000 = 1 second.", "Tempo de espera antes deste atalho poder rodar de novo. 0 desliga. 1000 = 1 segundo.")
      text: String((root.row && root.row.cooldown_ms) || 0)
      onEditingFinished: root.commitCooldown()
      onAccepted: root.commitCooldown()
    }

    NToggle {
      Layout.fillWidth: true
      label: StudioText.t("Compact form", "Forma compacta")
      description: StudioText.t("Saves this shortcut as a shorter text in the file. It does not change how it looks on screen.", "Salva este atalho como um texto mais curto no arquivo. Não muda como ele aparece na tela.")
      checked: root.row ? root.row.compact === true : false
      enabled: root.blockers.length === 0 || (root.row && root.row.compact === true)
      onToggled: checked => root.changed("compact", checked)
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      visible: root.row && root.row.compact === true && root.blockers.length > 0
      text: StudioText.t("Compact form is incompatible with: ", "A forma compacta é incompatível com: ") + root.blockers.map(field => root.blockerLabel(field)).join(", ")
      color: HydraColor.mError
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }
}
