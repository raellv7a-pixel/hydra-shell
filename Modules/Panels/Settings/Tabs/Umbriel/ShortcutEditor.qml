pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "Chords.js" as Chords
import qs.Commons
import qs.Services.Compositor
import qs.Widgets

ColumnLayout {
  id: root

  Layout.fillWidth: true
  Layout.fillHeight: true
  Layout.minimumWidth: 0
  spacing: Style.marginS

  property var row: null
  property bool customOnly: false
  property int initialStep: 0

  signal accepted(var item, string resolution)
  signal cancelled()

  readonly property var store: ShortcutStudioStore
  readonly property var rows: (store && store.rows) || []
  readonly property var catalog: (store && store.catalog) || []
  readonly property var actions: (store && store.actions) || []
  readonly property var ipc: (store && store.ipc) || ({})
  readonly property string modName: (store && store.mod) || "Super"
  readonly property bool writable: !!store && store.loaded !== false && store.editable !== false && store.busy !== true

  property var draft: ({})
  property string actionMode: "discover"
  property int step: 0
  property string resolutionChoice: ""
  property string resolutionKey: ""
  property string _seenConflictKey: ""
  property bool labelAuto: true
  property bool reviewConfirmed: false
  property bool validationAttempted: false
  property bool technicalOpen: false
  readonly property string pickerError: actionPicker.validationError

  readonly property string normalizedChord: Chords.effective(root.draft.chord || "", root.modName)
  readonly property var previousRow: (root.row && typeof root.row === "object") ? root.row : null
  readonly property string previousChordRaw: root.previousRow ? String(root.previousRow.chord || "") : ""
  readonly property string previousNormalizedChord: Chords.effective(root.previousChordRaw, root.modName)
  readonly property bool previousExists: {
    if (!root.previousRow)
      return false;
    const id = String(root.previousRow.id || "");
    if (id === "")
      return false;
    for (const item of root.rows) {
      if (item && String(item.id || "") === id)
        return true;
    }
    return false;
  }
  readonly property bool newDraft: {
    const id = String((root.draft && root.draft.id) || "");
    if (id === "")
      return true;
    for (const item of root.rows) {
      if (item && String(item.id || "") === id)
        return false;
    }
    return true;
  }

  readonly property var conflictRows: {
    const matches = [];
    if (root.draft.enabled === false)
      return matches;
    const normalized = root.normalizedChord;
    if (normalized === "")
      return matches;
    const submap = typeof root.draft.submap === "string" ? root.draft.submap : "";
    const id = root.draft && root.draft.id ? root.draft.id : "";
    for (const other of root.rows) {
      if (!other || other.enabled === false || (id !== "" && other.id === id))
        continue;
      if (Chords.effective(other.chord || "", root.modName) !== normalized)
        continue;
      const otherSubmap = typeof other.submap === "string" ? other.submap : "";
      if (otherSubmap === submap)
        matches.push(other);
    }
    return matches;
  }
  readonly property int conflictCount: root.conflictRows.length
  readonly property var conflictRow: root.conflictRows.length > 0 ? root.conflictRows[0] : null
  readonly property bool swapAllowed: {
    if (!root.conflictRow || !root.store || typeof root.store.canSwap !== "function")
      return false;
    return !!root.store.canSwap(root.draft);
  }
  readonly property string conflictKey: {
    const other = root.conflictRow;
    if (!other)
      return "";
    return String(other.id || "") + "\u0001"
      + String(root.draft.submap || "") + "\u0001"
      + Chords.effective(root.draft.chord || "", root.modName) + "\u0001"
      + Chords.effective(other.chord || "", root.modName) + "\u0001"
      + String(root.conflictCount) + "\u0001"
      + (root.swapAllowed ? "1" : "0");
  }
  readonly property string resolution: {
    if (root.resolutionChoice === "" || root.conflictKey === "")
      return "";
    if (root.resolutionKey !== root.conflictKey)
      return "";
    if (root.resolutionChoice === "swap" && !root.swapAllowed)
      return "";
    return root.resolutionChoice;
  }

  readonly property var blockers: compactBlockers(root.draft || {})
  readonly property string actionDisplay: root.actionTextFor(root.draft || {})
  readonly property string actionTypeLabel: {
    if (String(root.draft.action || "").trim() === "")
      return StudioText.t("Discover", "Descobrir");
    if (root.draft.type === "umbriel")
      return StudioText.t("Windows and system", "Janelas e sistema");
    if (root.draft.type === "hydra")
      return StudioText.t("Hydra functions", "Funções da Hydra");
    if (String(root.draft.action || "").indexOf("gtk-launch ") === 0)
      return StudioText.t("Application", "Aplicativo");
    return StudioText.t("Command or script", "Comando ou script");
  }
  readonly property string actionError: validateAction()
  readonly property string chordError: {
    const chord = String(root.draft.chord || "").trim();
    if (chord === "") {
      if (root.newDraft)
        return StudioText.t("Record a shortcut for this new binding.", "Grave uma combinação para este novo atalho.");
      if (root.draft.enabled === true)
        return StudioText.t("Record a shortcut or disable the binding.", "Grave uma combinação ou desative o atalho.");
      return "";
    }
    if (Chords.normalize(chord) === "")
      return StudioText.t("The shortcut is not valid. Use modifiers plus one key.", "A combinação não é válida. Use modificadores mais uma tecla.");
    return "";
  }
  readonly property string submapError: (String(root.draft.submap || "") !== "" && !Chords.isValidSubmap(root.draft.submap)) ? StudioText.t("The submap cannot be empty, be called \"disable\" or contain \"]\" or control characters.", "O submapa não pode ser vazio, chamar-se \"disable\" nem conter \"]\" ou caracteres de controle.") : ""
  readonly property string releaseError: {
    const release = String(root.draft.release || "");
    if (release !== "" && !Chords.isValidRelease(release))
      return StudioText.t("Use a valid action name for the release action.", "Use um nome de ação válido para a ação ao soltar.");
    if (release !== "" && String(root.draft.chord || "") !== "" && !Chords.releaseAllowedForChord(release, root.draft.chord))
      return StudioText.t("An action on release is not supported for mouse wheel shortcuts.", "Ação ao soltar não é suportada para combinações com a roda do mouse.");
    return "";
  }
  readonly property string compactError: (root.draft.compact === true && root.blockers.length > 0) ? StudioText.t("Compact form is incompatible with: ", "A forma compacta é incompatível com: ") + root.blockers.map(field => blockerLabel(field)).join(", ") : ""
  readonly property string cooldownError: {
    const value = Number(root.draft.cooldown_ms);
    if (!isFinite(value) || value < 0 || Math.floor(value) !== value)
      return StudioText.t("The cooldown must be a non-negative whole number of milliseconds.", "O intervalo mínimo deve ser um número inteiro não negativo de milissegundos.");
    return "";
  }
  readonly property string labelError: String(root.draft.label || "").trim() === "" ? StudioText.t("Give this shortcut a name.", "Dê um nome a este atalho.") : ""
  readonly property string conflictError: {
    if (root.conflictRow === null || root.resolution !== "")
      return "";
    if (root.swapAllowed)
      return StudioText.t("Record another combination or choose Replace or Swap.", "Grave outra combinação ou escolha Substituir ou Trocar.");
    return StudioText.t("Record another combination or choose Replace.", "Grave outra combinação ou escolha Substituir.");
  }
  readonly property string reviewError: (root.draft.review === true && !root.reviewConfirmed) ? StudioText.t("Confirm that you reviewed the imported command.", "Confirme que você revisou o comando importado.") : ""
  readonly property string validationError: {
    if (!root.writable)
      return !root.store ? StudioText.t("Shortcut Studio is unavailable.", "O Shortcut Studio está indisponível.") : (root.store.busy === true ? StudioText.t("Wait for the current operation to finish.", "Aguarde a operação atual terminar.") : StudioText.t("This profile is read-only.", "Este perfil é somente leitura."));
    const errors = [root.actionError, root.labelError, root.chordError, root.submapError, root.releaseError, root.compactError, root.cooldownError, root.conflictError, root.reviewError];
    for (const error of errors) {
      if (error !== "")
        return error;
    }
    return "";
  }
  readonly property bool basicReady: root.actionError === "" && root.labelError === ""
  readonly property bool chordStepReady: root.chordError === "" && root.conflictError === ""
  readonly property bool behaviorReady: root.submapError === "" && root.releaseError === "" && root.compactError === "" && root.cooldownError === ""
  readonly property string stepError: {
    if (!root.writable)
      return root.validationError;
    if (root.step === 0) {
      if (root.actionError !== "")
        return root.actionError;
      if (root.labelError !== "")
        return root.labelError;
      return "";
    }
    if (!root.basicReady)
      return root.actionError !== "" ? root.actionError : root.labelError;
    if (root.step === 1) {
      if (root.chordError !== "")
        return root.chordError;
      if (root.conflictError !== "")
        return root.conflictError;
      return "";
    }
    if (root.step === 2) {
      if (root.chordError !== "")
        return root.chordError;
      if (root.conflictError !== "")
        return root.conflictError;
      if (root.submapError !== "")
        return root.submapError;
      if (root.releaseError !== "")
        return root.releaseError;
      if (root.compactError !== "")
        return root.compactError;
      if (root.cooldownError !== "")
        return root.cooldownError;
      return "";
    }
    return root.validationError;
  }
  readonly property bool showFooterError: root.stepError !== "" && (root.validationAttempted || root.step === 3 || !root.writable || (root.step === 1 && root.conflictRow !== null && root.resolution === ""))

  readonly property var warnings: {
    const list = [];
    if (root.draft.issue)
      list.push(String(root.draft.issue));
    if (root.draft.conversion)
      list.push(StudioText.t("Suggested Hydra IPC conversion: ", "Conversão sugerida para IPC do Hydra: ") + String(root.draft.conversion));
    if (root.chordError !== "")
      list.push(root.chordError);
    if (root.submapError !== "")
      list.push(root.submapError);
    if (root.releaseError !== "")
      list.push(root.releaseError);
    if (root.compactError !== "")
      list.push(root.compactError);
    if (root.cooldownError !== "")
      list.push(root.cooldownError);
    if (root.draft.review === true)
      list.push(StudioText.t("This command was imported and needs an explicit review before saving.", "Este comando foi importado e exige revisão explícita antes de salvar."));
    return list;
  }
  readonly property var stepItems: [
    { "index": 0, "title": StudioText.t("Action", "Ação") },
    { "index": 1, "title": StudioText.t("Shortcut", "Combinação") },
    { "index": 2, "title": StudioText.t("Behavior", "Comportamento") },
    { "index": 3, "title": StudioText.t("Review", "Revisão") }
  ]
  readonly property var actionTypeModel: [
    { "key": "discover", "name": StudioText.t("Discover", "Descobrir") },
    { "key": "app", "name": StudioText.t("Applications", "Aplicativos") },
    { "key": "umbriel", "name": StudioText.t("Windows and system", "Janelas e sistema") },
    { "key": "hydra", "name": StudioText.t("Hydra functions", "Funções da Hydra") },
    { "key": "command", "name": StudioText.t("Advanced command", "Comando avançado") }
  ]
  readonly property string headerTitle: {
    const name = String(StudioText.rowName(root.draft || {}) || "").trim();
    if (name !== "")
      return name;
    const id = String((root.draft && root.draft.id) || "").trim();
    if (id !== "")
      return id;
    return StudioText.t("New shortcut", "Novo atalho");
  }
  readonly property string draftName: {
    const name = String(StudioText.rowName(root.draft || {}) || "").trim();
    if (name !== "")
      return name;
    return StudioText.t("This shortcut", "Este atalho");
  }
  readonly property string otherName: {
    const matches = root.conflictRows;
    if (!matches || matches.length === 0)
      return "";
    if (matches.length === 1)
      return root.nameOf(matches[0]);
    const names = matches.map(item => root.nameOf(item));
    if (names.length === 2)
      return names[0] + StudioText.t(" and ", " e ") + names[1];
    return names.slice(0, names.length - 1).join(", ") + StudioText.t(" and ", " e ") + names[names.length - 1];
  }
  readonly property string conflictUsesText: {
    if (root.conflictCount <= 0)
      return "";
    if (root.conflictCount === 1)
      return root.otherName + StudioText.t(" already uses:", " já usa:");
    const count = String(root.conflictCount);
    return StudioText.t(count + " other shortcuts already use this shortcut: ", count + " outros atalhos já usam esta combinação: ") + root.otherName;
  }
  readonly property string conflictReplaceText: {
    if (root.conflictCount <= 1)
      return StudioText.t("On save, the shortcut “", "Ao salvar, o atalho “") + root.otherName + StudioText.t("” will be disabled and keep its current combination.", "” será desativado e manterá a combinação atual.");
    const count = String(root.conflictCount);
    return StudioText.t("On save, " + count + " other shortcuts will be disabled and keep their current combinations: “", "Ao salvar, " + count + " outros atalhos serão desativados e manterão suas combinações atuais: “") + root.otherName + StudioText.t("”.", "”.");
  }
  readonly property string reviewReplaceText: {
    if (root.conflictCount <= 1)
      return StudioText.t("The shortcut “", "O atalho “") + root.otherName + StudioText.t("” will be disabled and keep its combination.", "” será desativado e manterá a combinação.");
    const count = String(root.conflictCount);
    return StudioText.t(count + " other shortcuts will be disabled and keep their combinations: “", count + " outros atalhos serão desativados e manterão suas combinações: “") + root.otherName + StudioText.t("”.", "”.");
  }
  readonly property string previousStateText: (!root.previousRow || root.previousRow.enabled !== true || String(root.previousRow.chord || "") === "") ? StudioText.t("Disabled", "Desativado") : StudioText.t("Active", "Ativo")
  readonly property string draftStateText: (root.draft.enabled !== true || String(root.draft.chord || "") === "") ? StudioText.t("Disabled", "Desativado") : StudioText.t("Active", "Ativo")
  readonly property string previousActionText: {
    if (!root.previousRow)
      return "";
    const text = root.actionTextFor(root.previousRow);
    return text !== "" ? text : StudioText.t("No action chosen", "Nenhuma ação escolhida");
  }
  readonly property var technicalItems: {
    const yes = StudioText.t("Yes", "Sim");
    const no = StudioText.t("No", "Não");
    const items = [];
    function push(label, value) {
      if (value === undefined || value === null || String(value) === "")
        return;
      items.push({ "label": label, "value": String(value) });
    }
    push(StudioText.t("Action type", "Tipo de ação"), root.actionTypeLabel);
    push(StudioText.t("Stored action", "Ação armazenada"), String(root.draft.action || ""));
    push(StudioText.t("Category", "Categoria"), StudioText.category(String(root.draft.category || "")));
    push(StudioText.t("Submap", "Submapa"), String(root.draft.submap || ""));
    push(StudioText.t("On release", "Ao soltar"), String(root.draft.release || ""));
    push(StudioText.t("Repeat while held", "Repetir enquanto pressionado"), root.draft.repeat === true ? yes : no);
    push(StudioText.t("Allow when locked", "Permitir bloqueado"), root.draft.allow_when_locked === true ? yes : no);
    push(StudioText.t("Allow when inhibited", "Permitir inibido"), root.draft.allow_when_inhibited === true ? yes : no);
    push(StudioText.t("Cooldown", "Intervalo mínimo"), String(Number(root.draft.cooldown_ms || 0)) + " ms");
    push(StudioText.t("Compact form", "Forma compacta"), root.draft.compact === true ? yes : no);
    if (String(root.draft.conversion || "") !== "")
      push(StudioText.t("Suggested conversion", "Conversão sugerida"), String(root.draft.conversion));
    return items;
  }
  readonly property string acceptLabel: root.draft.id === "" ? StudioText.t("Add to draft", "Adicionar ao rascunho") : StudioText.t("Save in draft", "Salvar no rascunho")
  readonly property string nextLabel: {
    if (root.step === 0)
      return StudioText.t("Set shortcut", "Definir combinação");
    if (root.step === 1)
      return StudioText.t("Customize", "Personalizar");
    if (root.step === 2)
      return StudioText.t("Review", "Revisar");
    return root.acceptLabel;
  }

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

  function actionTextFor(item) {
    if (!item)
      return "";
    const action = String(item.action || "").trim();
    if (action === "")
      return "";
    if (String(item.type || "") === "command" && action.indexOf("gtk-launch ") === 0) {
      const id = action.slice("gtk-launch ".length).trim();
      const apps = (typeof DesktopEntries !== "undefined" && DesktopEntries.applications ? DesktopEntries.applications.values : []) || [];
      for (const app of apps) {
        if (app && app.id === id)
          return String(app.name || app.id);
      }
      return id !== "" ? id : action;
    }
    if (item.type === "umbriel") {
      const key = action.split(/\s+/, 1)[0];
      const rest = action.slice(key.length).trim();
      const label = StudioText.actionName("umbriel", key, key);
      return label + (rest !== "" ? " · " + rest : "");
    }
    if (item.type === "hydra") {
      const parts = action.split(/\s+/);
      const fallback = parts.length >= 2 ? parts[0] + " · " + parts.slice(1).join(" ") : action;
      return StudioText.actionName("hydra", action, fallback);
    }
    return action;
  }

  function syncNameField() {
    try {
      const value = String((root.draft && root.draft.label) || "");
      if (nameInput.text !== value)
        nameInput.text = value;
    } catch (error) {}
  }

  function validateAction() {
    if (root.pickerError !== "")
      return root.pickerError;
    const action = String((root.draft && root.draft.action) || "").trim();
    if (action === "")
      return StudioText.t("Choose an action for this shortcut.", "Escolha uma ação para este atalho.");
    if (root.draft.type === "hydra") {
      const parts = action.split(/\s+/);
      if (parts.length < 2)
        return StudioText.t("Choose what Hydra should do and which action to run.", "Escolha o que o Hydra deve fazer e qual ação executar.");
      const target = parts[0];
      const method = parts.slice(1).join(" ");
      if (Object.keys(root.ipc || {}).length > 0 && (!root.ipc[target] || root.ipc[target].indexOf(method) === -1))
        return StudioText.t("This Hydra action is not available.", "Esta ação do Hydra não está disponível.");
    } else if (root.draft.type === "umbriel") {
      if (root.actions.length > 0) {
        const key = action.split(/\s+/, 1)[0];
        const item = root.actions.find(entry => entry && entry.key === key);
        if (!item)
          return StudioText.t("Choose an action from the Umbriel catalogue.", "Escolha uma ação do catálogo do Umbriel.");
        const argument = action.slice(key.length).trim();
        if (item.required === true && argument === "")
          return StudioText.t("This action requires an argument.", "Esta ação exige um argumento.");
      }
    } else if (action.indexOf("gtk-launch ") === 0) {
      const id = action.slice("gtk-launch ".length).trim();
      if (id === "")
        return StudioText.t("Choose an application.", "Escolha um aplicativo.");
    }
    return root.pickerError;
  }

  function initDraft() {
    const source = root.row && typeof root.row === "object" ? JSON.parse(JSON.stringify(root.row)) : {};
    const isNew = !source.id;
    const base = {
      "id": "",
      "label": "",
      "category": "",
      "chord": "",
      "type": "command",
      "action": "",
      "enabled": true,
      "source": "",
      "custom": isNew,
      "favorite": false,
      "repeat": false,
      "release": "",
      "submap": "",
      "allow_when_locked": false,
      "allow_when_inhibited": false,
      "cooldown_ms": 0,
      "compact": false
    };
    const merged = Object.assign(base, source);
    merged.chord = merged.chord === undefined || merged.chord === null ? "" : String(merged.chord);
    merged.label = merged.label === undefined || merged.label === null ? "" : String(merged.label);
    merged.type = merged.type === "hydra" || merged.type === "umbriel" ? merged.type : "command";
    merged.action = merged.action === undefined || merged.action === null ? "" : String(merged.action);
    merged.submap = merged.submap === undefined || merged.submap === null ? "" : String(merged.submap);
    merged.release = merged.release === undefined || merged.release === null ? "" : String(merged.release);
    merged.enabled = merged.chord !== "" && merged.enabled !== false;
    merged.repeat = merged.repeat === true;
    merged.allow_when_locked = merged.allow_when_locked === true;
    merged.allow_when_inhibited = merged.allow_when_inhibited === true;
    merged.compact = merged.compact === true;
    merged.cooldown_ms = Math.max(0, Math.floor(Number(merged.cooldown_ms) || 0));
    merged.favorite = merged.favorite === true;
    merged.custom = merged.custom === true;
    root.draft = merged;

    const actionText = String(merged.action || "").trim();
    let mode = "discover";
    if (actionText !== "") {
      if (actionText.indexOf("gtk-launch ") === 0)
        mode = "app";
      else if (merged.type === "umbriel" || merged.type === "hydra")
        mode = merged.type;
      else
        mode = "command";
    }
    root.actionMode = mode;
    root.labelAuto = String(merged.label || "").trim() === "";
    root.resolutionChoice = "";
    root.resolutionKey = "";
    root._seenConflictKey = root.conflictKey;
    root.reviewConfirmed = false;
    root.validationAttempted = false;
    root.technicalOpen = false;
    const target = Math.max(0, Math.min(3, Math.floor(Number(root.initialStep) || 0)));
    root.step = 0;
    let allowed = 0;
    for (let index = 3; index >= 0; index--) {
      if (root.canEnterStep(index)) {
        allowed = index;
        break;
      }
    }
    root.step = Math.min(target, allowed);
  }

  function setField(field, value) {
    const next = Object.assign({}, root.draft);
    next[field] = value;
    if (field === "label")
      root.labelAuto = String(value || "").trim() === "";
    if (field === "chord") {
      if (String(value || "").trim() === "")
        next.enabled = false;
      else
        next.enabled = true;
    }
    if (field === "compact" && value === true && compactBlockers(next).length > 0)
      return;
    if (field !== "label" && field !== "category")
      root.reviewConfirmed = false;
    root.draft = next;
    root.validationAttempted = false;
  }

  function changeActionMode(mode) {
    if (root.actionMode === mode)
      return;
    root.actionMode = mode;
    root.validationAttempted = false;
    if (mode === "discover")
      return;
    const nextType = mode === "umbriel" || mode === "hydra" ? mode : "command";
    const action = String((root.draft && root.draft.action) || "");
    const keep = nextType === root.draft.type && (mode !== "app" || action === "" || action.indexOf("gtk-launch ") === 0);
    if (keep)
      return;
    const next = Object.assign({}, root.draft);
    next.type = nextType;
    next.action = "";
    if (root.labelAuto)
      next.label = "";
    root.reviewConfirmed = false;
    root.draft = next;
  }

  function handleActionChosen(action, label, mode) {
    const raw = String(action || "");
    const knownMode = mode === "umbriel" || mode === "hydra" || mode === "app" || mode === "command";
    const effectiveMode = knownMode ? mode : (raw.trim().indexOf("gtk-launch ") === 0 ? "app" : (root.actionMode === "umbriel" || root.actionMode === "hydra" ? root.actionMode : "command"));
    const text = effectiveMode === "command" ? raw : raw.trim();
    const next = Object.assign({}, root.draft);
    const previous = String(next.action || "");
    const previousType = next.type;
    let nextType = next.type;
    if (knownMode)
      nextType = mode === "app" ? "command" : mode;
    else if (text.trim().indexOf("gtk-launch ") === 0)
      nextType = "command";
    let nextAction = text;
    if (effectiveMode === "app" && nextAction !== "" && nextAction.indexOf("gtk-launch ") !== 0)
      nextAction = "gtk-launch " + nextAction;
    next.type = nextType;
    next.action = nextAction;
    if (root.labelAuto) {
      const given = String(label || "").trim();
      next.label = nextAction === "" ? "" : (given !== "" ? given : root.actionTextFor({ "type": nextType, "action": nextAction }));
    }
    if (previous !== nextAction || previousType !== nextType)
      root.reviewConfirmed = false;
    root.draft = next;
    root.validationAttempted = true;
  }

  function chooseResolution(mode) {
    root.resolutionChoice = mode === "replace" || mode === "swap" ? mode : "";
    root.resolutionKey = root.resolutionChoice !== "" ? root.conflictKey : "";
    root.validationAttempted = false;
  }

  function canEnterStep(index) {
    if (index <= 0)
      return true;
    if (!root.basicReady)
      return false;
    if (index === 1)
      return true;
    if (!root.chordStepReady)
      return false;
    if (index === 2)
      return true;
    return root.behaviorReady;
  }

  function goToStep(index) {
    const target = Math.max(0, Math.min(3, Math.floor(Number(index) || 0)));
    if (target === root.step)
      return;
    if (target > root.step && !root.canEnterStep(target)) {
      let allowed = 0;
      for (let index = target; index >= 0; index--) {
        if (root.canEnterStep(index)) {
          allowed = index;
          break;
        }
      }
      root.validationAttempted = true;
      if (allowed !== root.step)
        root.step = allowed;
      return;
    }
    root.validationAttempted = false;
    root.step = target;
  }

  function nextStep() {
    if (root.step >= 3) {
      root.requestAccept();
      return;
    }
    const target = root.step + 1;
    if (!root.canEnterStep(target)) {
      root.validationAttempted = true;
      return;
    }
    root.validationAttempted = false;
    root.step = target;
  }

  function requestAccept() {
    root.validationAttempted = true;
    if (root.validationError !== "")
      return;
    const item = JSON.parse(JSON.stringify(root.draft));
    item.label = String(item.label || "").trim();
    item.action = String(item.action || "").trim();
    item.submap = String(item.submap || "").trim();
    item.release = String(item.release || "").trim();
    item.cooldown_ms = Math.max(0, Math.floor(Number(item.cooldown_ms) || 0));
    if (item.chord !== "")
      item.chord = Chords.normalize(item.chord);
    item.enabled = item.enabled === true && item.chord !== "";
    if (item.review === true && root.reviewConfirmed === true) {
      item.review = false;
      item.issue = "";
    }
    root.accepted(item, root.conflictRow !== null ? root.resolution : "");
  }

  function resetScroll() {
    try {
      if (bodyScroll._internalFlickable)
        bodyScroll._internalFlickable.contentY = 0;
      else if (bodyScroll.contentItem)
        bodyScroll.contentItem.contentY = 0;
    } catch (error) {}
  }

  function nameOf(item) {
    if (!item)
      return "";
    const name = String(StudioText.rowName(item) || "").trim();
    if (name !== "")
      return name;
    const id = String(item.id || "").trim();
    return id !== "" ? id : StudioText.t("Another shortcut", "Outro atalho");
  }

  onRowChanged: initDraft()
  Component.onCompleted: {
    initDraft();
    root.syncNameField();
  }
  onDraftChanged: {
    root.syncNameField();
  }
  onStepChanged: {
    root.resetScroll();
    Qt.callLater(root.resetScroll);
  }
  onConflictKeyChanged: {
    if (root._seenConflictKey === root.conflictKey)
      return;
    root._seenConflictKey = root.conflictKey;
    root.resolutionChoice = "";
    root.resolutionKey = "";
  }

  // Persistent header
  Rectangle {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    implicitHeight: headerColumn.implicitHeight + Style.marginM * 2
    radius: Luminous.radius
    color: Luminous.surface
    border.width: Style.borderS
    border.color: Luminous.outline

    ColumnLayout {
      id: headerColumn
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.marginM
      spacing: Style.marginS

      RowLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: root.headerTitle
          color: HydraColor.mOnSurface
          pointSize: Style.fontSizeL
          font.weight: Style.fontWeightSemiBold
          wrapMode: Text.NoWrap
          elide: Text.ElideRight
        }

        NText {
          visible: !(root.newDraft && String((root.draft && root.draft.chord) || "") === "")
          text: root.draft.enabled === true ? StudioText.t("Active", "Ativo") : StudioText.t("Disabled", "Desativado")
          color: root.draft.enabled === true ? Luminous.accent : HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          font.weight: Style.fontWeightMedium
          elide: Text.ElideNone
        }
      }

      NKeyChord {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: String((root.draft && root.draft.chord) || "") !== ""
        chord: String((root.draft && root.draft.chord) || "")
        mod: root.modName
      }

      Flow {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS

        Repeater {
          model: root.stepItems

          delegate: NButton {
            required property var modelData
            text: (modelData.index + 1) + ". " + modelData.title
            fontSize: Style.fontSizeS
            iconSize: Style.fontSizeM
            luminous: true
            backgroundColor: root.step === modelData.index ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHigh
            textColor: root.step === modelData.index ? HydraColor.mOnPrimary : HydraColor.mOnSurface
            hoverColor: root.step === modelData.index ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHighest
            textHoverColor: root.step === modelData.index ? HydraColor.mOnPrimary : HydraColor.mOnSurface
            enabled: modelData.index <= root.step || (root.writable && root.canEnterStep(modelData.index))
            onClicked: root.goToStep(modelData.index)
          }
        }
      }
    }
  }

  // Scrollable middle only
  NScrollView {
    id: bodyScroll
    Layout.fillWidth: true
    Layout.fillHeight: true
    Layout.minimumWidth: 0
    clip: true
    horizontalPolicy: ScrollBar.AlwaysOff
    verticalPolicy: ScrollBar.AsNeeded

    ColumnLayout {
      width: bodyScroll.availableWidth
      spacing: Style.marginM

      // Step 0: Action
      NSettingsSection {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: root.step === 0
        title: StudioText.t("Action", "Ação")
        icon: "bolt"
        description: StudioText.t("Choose what the shortcut does. The name is filled in automatically and can be edited.", "Escolha o que o atalho faz. O nome é preenchido automaticamente e pode ser editado.")

        NComboBox {
          Layout.fillWidth: true
          label: StudioText.t("Action type", "Tipo de ação")
          model: root.actionTypeModel
          currentKey: root.actionMode
          enabled: root.writable
          onSelected: key => root.changeActionMode(key)
        }

        NTextInput {
          id: nameInput
          Layout.fillWidth: true
          label: StudioText.t("Name", "Nome")
          description: StudioText.t("Shown in the shortcut list and cheat sheet.", "Exibido na lista de atalhos e no guia de atalhos.")
          placeholderText: StudioText.t("e.g. Open terminal", "ex.: Abrir terminal")
          text: (root.draft && root.draft.label) || ""
          enabled: root.writable
          onTextChanged: if (((root.draft && root.draft.label) || "") !== text)
                           root.setField("label", text)
        }

        ShortcutActionPicker {
          id: actionPicker
          Layout.fillWidth: true
          kind: root.actionMode
          action: (root.draft && root.draft.action) || ""
          actions: root.actions
          ipc: root.ipc
          enabled: root.writable
          onChosen: (action, label, mode) => root.handleActionChosen(action, label, mode)
        }
      }

      // Step 1: Shortcut
      NSettingsSection {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: root.step === 1
        title: StudioText.t("Shortcut", "Combinação")
        icon: "keyboard"
        description: StudioText.t("Recording changes only the draft. To activate it on the system, use Apply.", "A gravação altera só o rascunho. Para ativar no sistema, use Aplicar.")

        ShortcutCapture {
          Layout.fillWidth: true
          enabled: root.writable
          chord: (root.draft && root.draft.chord) || ""
          mod: root.modName
          submap: (root.draft && root.draft.submap) || ""
          rows: root.rows
          conflict: root.conflictRow !== null && root.resolution === ""
          conflictLabel: root.conflictRow ? root.otherName : ""
          onCaptured: chord => root.setField("chord", chord)
          onCleared: {
            root.setField("chord", "");
            root.setField("enabled", false);
          }
        }

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: String((root.draft && root.draft.chord) || "") === ""
          text: StudioText.t("With no shortcut, the binding stays disabled.", "Sem combinação, o atalho fica desativado.")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: root.previousExists && root.previousChordRaw !== "" && root.normalizedChord !== root.previousNormalizedChord
          spacing: Style.marginXS

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: root.swapAllowed ? StudioText.t("Previous combination (kept for a possible swap):", "Combinação anterior (guardada para uma possível troca):") : StudioText.t("Previous combination:", "Combinação anterior:")
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          NKeyChord {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            chord: root.previousChordRaw
            mod: root.modName
          }
        }
      }

      // Conflict card (step 1)
      Rectangle {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: root.step === 1 && root.conflictRow !== null
        implicitHeight: conflictColumn.implicitHeight + Style.marginM * 2
        radius: Luminous.radius
        color: root.resolution === "" ? Qt.alpha(HydraColor.mError, 0.08) : Luminous.surface
        border.width: Style.borderS
        border.color: root.resolution === "" ? Qt.alpha(HydraColor.mError, 0.45) : Luminous.outline

        ColumnLayout {
          id: conflictColumn
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.margins: Style.marginM
          spacing: Style.marginS

          RowLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginS

            NIcon {
              icon: root.resolution === "" ? "warning" : "check"
              pointSize: Style.fontSizeM
              color: root.resolution === "" ? HydraColor.mError : Luminous.accent
              Layout.alignment: Qt.AlignVCenter
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: root.resolution === "" ? StudioText.t("Shortcut conflict", "Conflito de combinação") : StudioText.t("Conflict resolved in this draft", "Conflito resolvido neste rascunho")
              color: HydraColor.mOnSurface
              pointSize: Style.fontSizeM
              font.weight: Style.fontWeightSemiBold
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }
          }

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            visible: root.resolution === ""
            text: StudioText.t("Record another combination or choose how to resolve the conflict.", "Grave outra combinação ou escolha como resolver o conflito.")
            color: HydraColor.mOnSurface
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: root.conflictUsesText
            color: HydraColor.mOnSurface
            pointSize: Style.fontSizeS
            font.weight: Style.fontWeightMedium
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          NKeyChord {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            chord: root.conflictRow ? String(root.conflictRow.chord || "") : ""
            mod: root.modName
          }

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            visible: String((root.draft && root.draft.submap) || "") !== ""
            text: (root.conflictCount > 1 ? StudioText.t(String(root.conflictCount) + " shortcuts are in the same submap: ", String(root.conflictCount) + " atalhos estão no mesmo submapa: ") : StudioText.t("Both are in the same submap: ", "Ambos estão no mesmo submapa: ")) + String((root.draft && root.draft.submap) || "")
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            visible: root.resolution !== ""
            text: {
              if (root.resolution === "replace")
                return root.conflictReplaceText;
              if (root.resolution === "swap")
                return StudioText.t("On save, the shortcut “", "Ao salvar, o atalho “") + root.otherName + StudioText.t("” will take this shortcut's previous combination, and “", "” passará a usar a combinação anterior deste atalho, e “") + root.draftName + StudioText.t("” keeps the new one.", "” fica com a nova.");
              return "";
            }
            color: HydraColor.mOnSurface
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            visible: root.resolution === "swap" && root.previousExists && root.previousChordRaw !== ""
            text: StudioText.t("The shortcut “", "O atalho “") + root.otherName + StudioText.t("” will get: ", "” receberá: ")
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          NKeyChord {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            visible: root.resolution === "swap" && root.previousExists && root.previousChordRaw !== ""
            chord: root.previousChordRaw
            mod: root.modName
          }

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: root.conflictCount <= 1
                  ? StudioText.t("If you replace, the shortcut “", "Se substituir, o atalho “") + root.otherName + StudioText.t("” will be disabled, but it will keep its current keys.", "” será desativado, mas manterá suas teclas.")
                  : StudioText.t("If you replace, the other shortcuts will be disabled, but they will keep their current keys: “", "Se substituir, os outros atalhos serão desativados, mas manterão suas teclas: “") + root.otherName + StudioText.t("”.", "”.")
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          Flow {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginS

            NButton {
              text: StudioText.t("Replace", "Substituir")
              fontSize: Style.fontSizeS
              iconSize: Style.fontSizeM
              luminous: true
              backgroundColor: root.resolution === "replace" ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHigh
              textColor: root.resolution === "replace" ? HydraColor.mOnPrimary : HydraColor.mOnSurface
              hoverColor: root.resolution === "replace" ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHighest
              textHoverColor: root.resolution === "replace" ? HydraColor.mOnPrimary : HydraColor.mOnSurface
              enabled: root.writable
              onClicked: root.chooseResolution("replace")
            }

            NButton {
              visible: root.swapAllowed
              text: StudioText.t("Swap", "Trocar")
              fontSize: Style.fontSizeS
              iconSize: Style.fontSizeM
              luminous: true
              backgroundColor: root.resolution === "swap" ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHigh
              textColor: root.resolution === "swap" ? HydraColor.mOnPrimary : HydraColor.mOnSurface
              hoverColor: root.resolution === "swap" ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHighest
              textHoverColor: root.resolution === "swap" ? HydraColor.mOnPrimary : HydraColor.mOnSurface
              enabled: root.writable
              onClicked: root.chooseResolution("swap")
            }

            NButton {
              visible: root.resolution !== ""
              text: StudioText.t("Choose another", "Escolher outra")
              fontSize: Style.fontSizeS
              iconSize: Style.fontSizeM
              luminous: true
              backgroundColor: HydraColor.mSurfaceContainerHigh
              textColor: HydraColor.mOnSurface
              hoverColor: HydraColor.mSurfaceContainerHighest
              textHoverColor: HydraColor.mOnSurface
              enabled: root.writable
              onClicked: root.chooseResolution("")
            }
          }
        }
      }

      // Step 2: Behavior
      NSettingsSection {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: root.step === 2
        title: StudioText.t("Behavior", "Comportamento")
        icon: "adjustments"
        description: StudioText.t("Choose when the shortcut works. The defaults fit most cases.", "Escolha quando o atalho funciona. O padrão atende à maioria dos casos.")

        ShortcutBehavior {
          Layout.fillWidth: true
          enabled: root.writable
          row: root.draft
          rows: root.rows
          catalog: root.catalog
          onChanged: (field, value) => root.setField(field, value)
        }
      }

      // Step 3: Review
      NSettingsSection {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: root.step === 3
        title: StudioText.t("Review", "Revisão")
        icon: "check"
        description: StudioText.t("Check the action, keys, state and impact before adding this shortcut to the draft.", "Confira a ação, as teclas, o estado e o impacto antes de adicionar este atalho ao rascunho.")

        Rectangle {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          implicitHeight: draftNote.implicitHeight + Style.marginM * 2
          radius: Luminous.radius
          color: Qt.alpha(Luminous.accent, 0.08)

          ColumnLayout {
            id: draftNote
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Style.marginM
            spacing: Style.marginXS

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: StudioText.t("This is still a draft", "Isto ainda é um rascunho")
              color: HydraColor.mOnSurface
              pointSize: Style.fontSizeM
              font.weight: Style.fontWeightSemiBold
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: StudioText.t("The system only changes after you click Apply. Without confirmation, it returns to the previous state in 20 seconds.", "O sistema só muda depois de clicar em Aplicar. Sem confirmação, ele volta ao estado anterior em 20 segundos.")
              color: HydraColor.mOnSurfaceVariant
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }
          }
        }

        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: root.newDraft
          spacing: Style.marginXS

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: StudioText.t("Action", "Ação")
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            font.weight: Style.fontWeightSemiBold
          }

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: root.actionDisplay
            color: HydraColor.mOnSurface
            pointSize: Style.fontSizeM
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: root.actionTypeLabel
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }
        }

        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: root.newDraft
          spacing: Style.marginXS

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: StudioText.t("Shortcut", "Combinação")
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            font.weight: Style.fontWeightSemiBold
          }

          NKeyChord {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            chord: String((root.draft && root.draft.chord) || "")
            mod: root.modName
          }
        }

        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: root.newDraft
          spacing: Style.marginXS

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: StudioText.t("State", "Estado")
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            font.weight: Style.fontWeightSemiBold
          }

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: root.draftStateText
            color: HydraColor.mOnSurface
            pointSize: Style.fontSizeM
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }
        }

        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginS

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: StudioText.t("Impact on the draft", "Impacto no rascunho")
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            font.weight: Style.fontWeightSemiBold
          }

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            visible: root.newDraft
            text: StudioText.t("New shortcut in the draft.", "Novo atalho no rascunho.")
            color: HydraColor.mOnSurface
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            visible: !root.newDraft
            spacing: Style.marginXS

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: StudioText.t("Before", "Antes")
              color: HydraColor.mOnSurface
              pointSize: Style.fontSizeS
              font.weight: Style.fontWeightSemiBold
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              visible: !root.previousExists
              text: StudioText.t("No shortcut in this profile.", "Nenhum atalho neste perfil.")
              color: HydraColor.mOnSurfaceVariant
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              visible: root.previousExists
              text: root.previousStateText
              color: HydraColor.mOnSurface
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            NKeyChord {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              visible: root.previousExists
              chord: root.previousChordRaw
              mod: root.modName
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              visible: root.previousExists
              text: root.previousActionText
              color: HydraColor.mOnSurfaceVariant
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }
          }

          ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            visible: !root.newDraft
            spacing: Style.marginXS

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: StudioText.t("After", "Depois")
              color: HydraColor.mOnSurface
              pointSize: Style.fontSizeS
              font.weight: Style.fontWeightSemiBold
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: root.draftStateText
              color: HydraColor.mOnSurface
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            NKeyChord {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              chord: String((root.draft && root.draft.chord) || "")
              mod: root.modName
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: root.actionDisplay
              color: HydraColor.mOnSurfaceVariant
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }
          }

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            visible: root.conflictRow !== null && root.resolution !== ""
            text: root.resolution === "replace"
                  ? root.reviewReplaceText
                  : (root.resolution === "swap" ? StudioText.t("The shortcut “", "O atalho “") + root.otherName + StudioText.t("” will receive this shortcut's previous combination.", "” receberá a combinação anterior deste atalho.") : "")
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }
        }

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: root.draft.review === true
          text: StudioText.t("Imported command review", "Revisão de comando importado")
          color: HydraColor.mTertiary
          pointSize: Style.fontSizeM
          font.weight: Style.fontWeightSemiBold
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NCheckbox {
          Layout.fillWidth: true
          visible: root.draft.review === true
          label: StudioText.t("I reviewed this imported command and confirm its action and behavior.", "Revisei este comando importado e confirmo sua ação e comportamento.")
          checked: root.reviewConfirmed
          enabled: root.writable
          onToggled: checked => root.reviewConfirmed = checked
        }

        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: root.warnings.length > 0
          spacing: Style.marginXS

          Repeater {
            model: root.warnings

            delegate: NText {
              required property string modelData
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: "• " + modelData
              color: HydraColor.mOnSurfaceVariant
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }
          }
        }

        NButton {
          text: (root.technicalOpen ? "▾ " : "▸ ") + StudioText.t("Technical details", "Detalhes técnicos")
          fontSize: Style.fontSizeS
          iconSize: Style.fontSizeM
          luminous: true
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mOnSurface
          hoverColor: HydraColor.mSurfaceContainerHighest
          textHoverColor: HydraColor.mOnSurface
          onClicked: root.technicalOpen = !root.technicalOpen
        }

        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: root.technicalOpen
          spacing: Style.marginS

          Repeater {
            model: root.technicalItems

            delegate: ColumnLayout {
              required property var modelData
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              spacing: Style.marginXXS

              NText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: String(modelData.label || "")
                color: HydraColor.mOnSurfaceVariant
                pointSize: Style.fontSizeXS
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }

              NText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: String(modelData.value || "")
                color: HydraColor.mOnSurface
                pointSize: Style.fontSizeS
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }
            }
          }
        }
      }

      Item {
        Layout.preferredHeight: Style.marginS
      }
    }
  }

  // Persistent footer
  Rectangle {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    implicitHeight: footerColumn.implicitHeight + Style.marginM * 2
    radius: Luminous.radius
    color: Luminous.surface
    border.width: Style.borderS
    border.color: Luminous.outline

    ColumnLayout {
      id: footerColumn
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.marginM
      spacing: Style.marginS

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: root.showFooterError
        text: root.stepError
        color: HydraColor.mError
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Flow {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS

        NButton {
          visible: root.step > 0
          text: StudioText.t("Back", "Voltar")
          fontSize: Style.fontSizeS
          iconSize: Style.fontSizeM
          luminous: true
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mOnSurface
          hoverColor: HydraColor.mSurfaceContainerHighest
          textHoverColor: HydraColor.mOnSurface
          onClicked: root.goToStep(root.step - 1)
        }

        NButton {
          text: StudioText.t("Cancel", "Cancelar")
          fontSize: Style.fontSizeS
          iconSize: Style.fontSizeM
          luminous: true
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mOnSurface
          hoverColor: HydraColor.mSurfaceContainerHighest
          textHoverColor: HydraColor.mOnSurface
          onClicked: root.cancelled()
        }

        NButton {
          text: root.nextLabel
          icon: root.step === 3 ? "check" : ""
          fontSize: Style.fontSizeS
          iconSize: Style.fontSizeM
          luminous: true
          enabled: root.writable
          onClicked: {
            if (root.step === 3)
              root.requestAccept();
            else
              root.nextStep();
          }
        }
      }
    }
  }
}
