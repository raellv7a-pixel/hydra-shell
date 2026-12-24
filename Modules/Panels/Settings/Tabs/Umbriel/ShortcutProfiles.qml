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

  property string mode: "consent"

  signal closed()
  signal started()

  readonly property var store: ShortcutStudioStore

  // Consent
  property string consentPreset: "original"
  property bool consentMerge: false
  property bool consentAck: false
  property string consentName: ""

  // Profiles
  property bool renameOpen: false
  property string renameProfileId: ""
  property string renameProfileName: ""
  property string renameText: ""
  property var profilePreview: []
  property string profilePreviewId: ""
  property string profilePreviewName: ""
  property bool profilePreviewLoaded: false

  // History
  property var historyPreview: []
  property string historyPreviewId: ""
  property string historyPreviewName: ""
  property bool historyPreviewLoaded: false

  // Import / export
  property string importPath: ""
  property string importPreviewPath: ""
  property bool importMerge: true
  property var importRows: []
  property var importConversions: ({})
  property bool importRiskAcked: false
  property bool importPreviewLoaded: false
  property string exportPath: ""
  property bool exportAck: false

  // Preview request routing
  property string previewKind: ""
  property string pendingProfileId: ""
  property string pendingProfileName: ""
  property var pendingRowsCallback: null

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  spacing: Style.marginL

  readonly property bool busy: !!(root.store && root.store.busy) || root.previewKind !== ""

  readonly property bool draftActive: {
    if (!root.store)
      return false;
    if (root.store.dirty)
      return true;
    if (typeof root.store.changedCount === "number" && root.store.changedCount > 0)
      return true;
    if (root.store.canUndo === true)
      return true;
    if (root.store.editable) {
      const name = typeof root.store.name === "string" ? root.store.name : "";
      const saved = typeof root.store.profileName === "string" ? root.store.profileName : "";
      if (name !== "" && saved !== "" && name !== saved)
        return true;
      if (String(root.store.profileId || "") !== String(root.store.active || ""))
        return true;
    }
    return false;
  }

  readonly property string activeName: {
    if (!root.store)
      return "";
    if (String(root.store.active || "") === "")
      return StudioText.t("Original configuration", "Configuração original");
    const saved = typeof root.store.profileName === "string" ? root.store.profileName.trim() : "";
    if (saved !== "")
      return saved;
    const list = root.store.profiles || [];
    for (const profile of list) {
      if (profile && String(profile.id) === String(root.store.active) && profile.name)
        return String(profile.name);
    }
    return String(root.store.active);
  }

  readonly property var profileEntries: {
    const entries = [{
        "id": "",
        "name": StudioText.t("Original configuration", "Configuração original"),
        "original": true,
        "active": !!(root.store && String(root.store.active || "") === "")
      }];
    const seen = {};
    seen[""] = true;
    const profiles = root.store ? (root.store.profiles || []) : [];
    for (const profile of profiles) {
      if (!profile || profile.id === undefined || profile.id === null)
        continue;
      const id = String(profile.id);
      if (seen[id])
        continue;
      seen[id] = true;
      entries.push({
                     "id": id,
                     "name": String(profile.name || id),
                     "original": false,
                     "active": !!(root.store && String(root.store.active || "") === id)
                   });
    }
    return entries;
  }

  readonly property var sourceNovelties: {
    const result = [];
    if (!root.store)
      return result;
    const rows = root.store.rows || [];
    const original = root.store.original || [];
    const ids = ({});
    const keys = ({});
    for (const row of rows) {
      if (!row)
        continue;
      if (row.id)
        ids[String(row.id)] = true;
      const key = root.chordKey(row);
      if (key !== "")
        keys[key] = true;
    }
    const seen = ({});
    for (const row of original) {
      if (!row || !row.id)
        continue;
      if (ids[String(row.id)])
        continue;
      const key = root.chordKey(row);
      if (key === "" || keys[key] || seen[key])
        continue;
      seen[key] = true;
      result.push(row);
    }
    return result;
  }

  readonly property var sourceNoveltySlice: {
    const list = root.sourceNovelties || [];
    return list.slice(0, 12);
  }
  readonly property int sourceNoveltyExtra: Math.max(0, (root.sourceNovelties || []).length - root.sourceNoveltySlice.length)

  readonly property var profilePreviewSlice: (root.profilePreview || []).slice(0, 8)
  readonly property int profilePreviewExtra: Math.max(0, (root.profilePreview || []).length - root.profilePreviewSlice.length)
  readonly property var historyPreviewSlice: (root.historyPreview || []).slice(0, 8)
  readonly property int historyPreviewExtra: Math.max(0, (root.historyPreview || []).length - root.historyPreviewSlice.length)

  readonly property int importRiskCount: {
    if (!root.importPreviewLoaded)
      return 0;
    const rows = root.importRows || [];
    const conversions = root.importConversions || ({});
    let count = 0;
    for (let i = 0; i < rows.length; i++) {
      const row = rows[i];
      if (!row)
        continue;
      const hasConversion = typeof row.conversion === "string" && row.conversion.trim() !== "";
      const converted = hasConversion && conversions[String(i)] === true;
      const issue = typeof row.issue === "string" ? row.issue.trim() : "";
      const release = typeof row.release === "string" ? row.release.trim() : "";
      if (converted) {
        if (issue !== "" || release !== "")
          count++;
        continue;
      }
      if (row.review === true || issue !== "")
        count++;
    }
    return count;
  }

  readonly property bool hasConversions: {
    if (!root.importPreviewLoaded)
      return false;
    const rows = root.importRows || [];
    for (const row of rows) {
      if (row && typeof row.conversion === "string" && row.conversion.trim() !== "")
        return true;
    }
    return false;
  }

  readonly property bool importPathFresh: root.importPreviewLoaded && root.importPreviewPath !== "" && root.importPath.trim() === root.importPreviewPath
  readonly property bool canCreateConsent: !!(root.store && root.consentAck && root.consentName.trim() !== "" && !root.busy)
  readonly property bool canImport: !!(root.importPathFresh && root.importRows.length > 0 && (root.importRiskCount === 0 || root.importRiskAcked) && !root.busy)
  readonly property bool canExport: !!(root.store && root.exportAck && root.exportPath.trim() !== "" && !root.busy)

  readonly property var commitments: [
    StudioText.t("config.toml and all of its includes are never altered.", "O config.toml e todos os seus includes nunca são alterados."),
    StudioText.t("Editable copies live separately under hydra/shortcuts.", "As cópias editáveis ficam separadas em hydra/shortcuts."),
    StudioText.t("Apply always starts a 20-second trial; without confirmation, the change is reverted automatically.", "Aplicar sempre inicia um teste de 20 segundos; sem confirmação, a alteração é revertida automaticamente."),
    StudioText.t("You can return to the original configuration anytime via Global shortcuts → Profiles → Return to original.", "Você pode voltar à configuração original a qualquer momento em Atalhos globais → Perfis → Voltar à origem.")
  ]

  readonly property var consentHighlights: [
    StudioText.t("Independent copy: your original files stay untouched.", "Cópia independente: seus arquivos originais ficam intactos."),
    StudioText.t("Safe trial: Apply starts a 20-second test and reverts by itself without confirmation.", "Teste seguro: Aplicar inicia um teste de 20 segundos e reverte sozinho sem confirmação."),
    StudioText.t("To return later, open Global shortcuts → Profiles and choose Return to original.", "Para voltar depois, abra Atalhos globais → Perfis e escolha Voltar à origem.")
  ]

  readonly property bool commonStatusVisible: {
    if (!root.store)
      return false;
    if (root.store.error && String(root.store.error) !== "")
      return true;
    if (root.store.message && String(root.store.message) !== "")
      return true;
    if (Array.isArray(root.store.warnings) && root.store.warnings.length > 0)
      return true;
    if (String(root.store.pending || "") !== "")
      return true;
    if (root.draftActive)
      return true;
    return !root.store.loaded;
  }

  Component.onCompleted: {
    if (root.consentName === "")
      root.consentName = StudioText.t("Local copy", "Cópia local");
    if (root.store && !root.store.loaded && !root.store.busy && typeof root.store.refresh === "function")
      root.store.refresh();
  }

  onModeChanged: {
    if (root.consentName === "")
      root.consentName = StudioText.t("Local copy", "Cópia local");
  }
  onImportPathChanged: {
    root.importRiskAcked = false;
    root.importPreviewLoaded = false;
    root.importRows = [];
    root.importConversions = ({});
    root.importPreviewPath = "";
    if (root.previewKind === "import")
      root.clearPendingPreview();
  }
  onExportPathChanged: root.exportAck = false;

  function cloneRow(row) {
    if (!row || typeof row !== "object" || Array.isArray(row))
      return null;
    return Object.assign({}, row);
  }

  function cloneRows(rows) {
    const result = [];
    if (!Array.isArray(rows))
      return result;
    for (const row of rows) {
      const copy = root.cloneRow(row);
      if (copy)
        result.push(copy);
    }
    return result;
  }

  function rowLabel(row) {
    return StudioText.rowName(row);
  }

  function rowChord(row) {
    return row && typeof row.chord === "string" ? row.chord : "";
  }

  function rowChordText(row) {
    const chord = root.rowChord(row);
    if (chord === "")
      return StudioText.t("No shortcut", "Sem atalho");
    const mod = root.store && typeof root.store.mod === "string" ? root.store.mod : "Super";
    return StudioText.chord(chord, mod);
  }

  function rowTypeLabel(row) {
    const type = row && typeof row.type === "string" ? row.type : "";
    if (type === "hydra")
      return StudioText.t("Hydra", "Hydra");
    if (type === "umbriel")
      return StudioText.t("Umbriel", "Umbriel");
    if (type === "command")
      return StudioText.t("Command", "Comando");
    return type;
  }

  function rowCategory(row) {
    if (!row)
      return "";
    const parts = [];
    if (typeof row.category === "string" && row.category !== "")
      parts.push(StudioText.category(row.category));
    const type = root.rowTypeLabel(row);
    if (type !== "")
      parts.push(type);
    return parts.join(" · ");
  }

  function chordKey(row) {
    if (!row)
      return "";
    const submap = typeof row.submap === "string" ? row.submap : "";
    const mod = root.store && typeof root.store.mod === "string" ? root.store.mod : "";
    const normalized = Chords.effective(row.chord ? row.chord : "", mod);
    if (!normalized)
      return "";
    return submap + "\u0000" + normalized;
  }

  function sourceSummaryText() {
    if (!root.store)
      return "";
    const parts = [root.activeName];
    const revision = String(root.store.revision || "").trim();
    if (revision !== "")
      parts.push(StudioText.t("revision ", "revisão ") + revision.slice(0, 8));
    if (typeof root.store.mod === "string" && root.store.mod !== "")
      parts.push(StudioText.t("modifier ", "modificador ") + root.store.mod);
    if (root.store.live === true)
      parts.push(StudioText.t("live read", "leitura ao vivo"));
    return parts.join(" · ");
  }

  function draftSummaryText() {
    if (!root.store || !root.draftActive)
      return "";
    const count = typeof root.store.changedCount === "number" ? root.store.changedCount : 0;
    if (count > 0)
      return StudioText.t("Unapplied draft: ", "Rascunho não aplicado: ") + count + StudioText.t(" changed shortcut(s).", " atalho(s) alterado(s).");
    return StudioText.t("An editable local draft is open but not applied.", "Há um rascunho local editável aberto, ainda não aplicado.");
  }

  function pendingText() {
    if (!root.store || String(root.store.pending || "") === "")
      return "";
    return StudioText.t("Provisional change pending confirmation: ", "Alteração provisória aguardando confirmação: ") + Math.max(0, Number(root.store.remaining || 0)) + "s";
  }

  function confirmAction(title, body, confirmText, danger, callback) {
    confirmDialog.ask(title, body, confirmText, danger, callback);
  }

  function withDraftGuard(title, body, confirmText, callback) {
    if (root.draftActive) {
      root.confirmAction(title || StudioText.t("Replace current draft?", "Substituir o rascunho atual?"),
                         (body ? body + " " : "") + StudioText.t("Your current draft will be replaced; nothing is applied automatically.",
                                                                 "Seu rascunho atual será substituído; nada é aplicado automaticamente."),
                         confirmText || StudioText.t("Discard and continue", "Descartar e continuar"), true, callback);
    } else if (typeof callback === "function") {
      callback();
    }
  }

  function clearProfilePreview() {
    root.profilePreview = [];
    root.profilePreviewId = "";
    root.profilePreviewName = "";
    root.profilePreviewLoaded = false;
  }

  function clearHistoryPreview() {
    root.historyPreview = [];
    root.historyPreviewId = "";
    root.historyPreviewName = "";
    root.historyPreviewLoaded = false;
  }

  function beginDraft(rows, name, id) {
    if (!root.store || root.busy)
      return;
    const finalName = String(name || "").trim() || StudioText.t("Local copy", "Cópia local");
    const finalId = id === undefined || id === null ? "" : String(id);
    root.store.begin(root.cloneRows(rows), finalName, finalId);
    root.clearProfilePreview();
    root.clearHistoryPreview();
    root.started();
  }

  function consentRows() {
    if (!root.store)
      return [];
    let base = [];
    if (root.consentPreset === "empty") {
      base = [];
    } else if (root.consentPreset === "catalog") {
      base = root.cloneRows(root.store.catalog || []);
    } else {
      base = root.cloneRows(root.store.original || []);
    }
    if (root.consentPreset === "original" && root.consentMerge) {
      const ids = ({});
      const keys = ({});
      for (const row of base) {
        if (!row)
          continue;
        if (row.id)
          ids[String(row.id)] = true;
        const key = root.chordKey(row);
        if (key !== "")
          keys[key] = true;
      }
      for (const recommendation of (root.store.catalog || [])) {
        if (!recommendation || !recommendation.id || ids[String(recommendation.id)])
          continue;
        if (recommendation.enabled === false)
          continue;
        if (typeof recommendation.issue === "string" && recommendation.issue.trim() !== "")
          continue;
        if (typeof recommendation.chord !== "string" || recommendation.chord.trim() === "")
          continue;
        const key = root.chordKey(recommendation);
        if (key === "" || keys[key])
          continue;
        const copy = root.cloneRow(recommendation);
        if (!copy)
          continue;
        base.push(copy);
        ids[String(recommendation.id)] = true;
        keys[key] = true;
      }
    }
    return base;
  }

  function createConsentCopy() {
    if (!root.canCreateConsent)
      return;
    const rows = root.consentRows();
    const name = root.consentName.trim();
    root.withDraftGuard(StudioText.t("Replace current draft?", "Substituir o rascunho atual?"),
                        StudioText.t("Create a new local copy from the selected preset. ", "Criar uma nova cópia local a partir do preset selecionado. "),
                        StudioText.t("Create copy", "Criar cópia"),
                        function() {
                          root.beginDraft(rows, name, "");
                        });
  }

  function uniqueCopyName(baseName) {
    const clean = String(baseName || "").trim() || StudioText.t("Profile", "Perfil");
    const base = clean + " (" + StudioText.t("copy", "cópia") + ")";
    const names = ({});
    const profiles = root.store ? (root.store.profiles || []) : [];
    for (const profile of profiles) {
      if (profile && profile.name)
        names[String(profile.name)] = true;
    }
    if (!names[base])
      return base;
    for (let i = 2; i < 1000; i++) {
      const candidate = base + " " + i;
      if (!names[candidate])
        return candidate;
    }
    return base;
  }

  function openRename(id, name) {
    if (String(id || "") === "" || root.busy)
      return;
    root.renameOpen = true;
    root.renameProfileId = String(id);
    root.renameProfileName = String(name || "");
    root.renameText = String(name || "");
  }

  function closeRename() {
    root.renameOpen = false;
    root.renameProfileId = "";
    root.renameProfileName = "";
    root.renameText = "";
  }

  function submitRename() {
    if (!root.renameOpen || root.busy)
      return;
    const newName = root.renameText.trim();
    const id = root.renameProfileId;
    const currentName = root.renameProfileName;
    root.closeRename();
    if (newName === "" || newName === currentName)
      return;
    let body = StudioText.t("Start an editable local draft renaming the profile to ", "Iniciar um rascunho local editável renomeando o perfil para ") + "\"" + newName + "\". " + StudioText.t("Nothing is applied automatically.", "Nada é aplicado automaticamente.");
    if (root.draftActive)
      body += " " + StudioText.t("Your current draft will be replaced.", "Seu rascunho atual será substituído.");
    root.confirmAction(StudioText.t("Rename profile?", "Renomear perfil?"), body, StudioText.t("Rename", "Renomear"), false, function() {
      root.loadProfileRows(id, function(rows) {
        root.beginDraft(rows, newName, id);
      });
    });
  }

  function duplicateProfile(id, name) {
    if (!root.store || root.busy)
      return;
    const cleanName = String(name || "").trim() || StudioText.t("Original configuration", "Configuração original");
    const newName = root.uniqueCopyName(cleanName);
    let body = StudioText.t("Create a new independent draft from ", "Criar um novo rascunho independente a partir de ") + "\"" + cleanName + "\"" + StudioText.t(" named ", " com o nome ") + "\"" + newName + "\". " + StudioText.t("Nothing is applied automatically.", "Nada é aplicado automaticamente.");
    if (root.draftActive)
      body += " " + StudioText.t("Your current draft will be replaced.", "Seu rascunho atual será substituído.");
    root.confirmAction(StudioText.t("Duplicate profile?", "Duplicar perfil?"), body, StudioText.t("Duplicate", "Duplicar"), false, function() {
      root.loadProfileRows(id, function(rows) {
        root.beginDraft(rows, newName, "");
      });
    });
  }

  function deleteProfile(id, name) {
    if (!root.store || root.busy || String(id || "") === "")
      return;
    let body = StudioText.t("The profile ", "O perfil ") + "\"" + String(name || id) + "\"" + StudioText.t(" will be removed permanently. This cannot be undone.", " será removido permanentemente. Isso não pode ser desfeito.");
    if (root.draftActive && String(root.store.profileId || "") === String(id))
      body += " " + StudioText.t("Your current draft belongs to this profile and will be discarded.", "Seu rascunho atual pertence a este perfil e será descartado.");
    root.confirmAction(StudioText.t("Delete profile?", "Remover perfil?"), body,
                       StudioText.t("Delete", "Remover"), true,
                       function() {
                         if (!root.store || root.busy)
                           return;
                         if (String(root.profilePreviewId || "") === String(id))
                           root.clearProfilePreview();
                         root.store.request("delete", {
                                          "id": String(id),
                                          "revision": root.store.revision
                                        });
                       });
  }

  function returnToOriginal() {
    if (!root.store || root.busy)
      return;
    const body = StudioText.t("Restore the shortcut source to the original configuration at the current revision. Local draft changes are discarded. No profile is applied automatically.",
                              "Restaurar a origem dos atalhos para a configuração original na revisão atual. Alterações do rascunho local são descartadas. Nenhum perfil é aplicado automaticamente.");
    root.confirmAction(StudioText.t("Return to original?", "Voltar à configuração original?"), body,
                       StudioText.t("Return to original", "Voltar à origem"), true, function() {
                         if (!root.store || root.busy)
                           return;
                         root.clearProfilePreview();
                         root.clearHistoryPreview();
                         root.store.request("original", {
                                          "revision": root.store.revision
                                        });
                       });
  }

  function previewProfile(entry) {
    if (!root.store || root.busy || !entry)
      return;
    root.clearHistoryPreview();
    if (entry.id === "") {
      root.profilePreview = root.cloneRows(root.store.original || []);
      root.profilePreviewId = "";
      root.profilePreviewName = entry.name;
      root.profilePreviewLoaded = true;
      return;
    }
    root.beginPreview("profile", "preview", {
                        "id": String(entry.id)
                      }, {
                        "id": String(entry.id),
                        "name": entry.name
                      });
  }

  function previewHistory(entry) {
    if (!root.store || root.busy || !entry || entry.id === undefined || entry.id === null)
      return;
    root.clearProfilePreview();
    root.beginPreview("history", "history", {
                        "id": String(entry.id)
                      }, {
                        "id": String(entry.id),
                        "name": String(entry.name || entry.id)
                      });
  }

  function editProfilePreview() {
    if (!root.store || !root.profilePreviewLoaded || root.busy)
      return;
    const rows = root.cloneRows(root.profilePreview);
    const name = root.profilePreviewName || root.store.profileName || StudioText.t("Profile", "Perfil");
    const id = root.profilePreviewId;
    root.withDraftGuard(StudioText.t("Replace current draft?", "Substituir o rascunho atual?"),
                        StudioText.t("Open an editable local copy of this profile. ", "Abrir uma cópia local editável deste perfil. "),
                        StudioText.t("Edit copy", "Editar cópia"),
                        function() {
                          root.beginDraft(rows, name, id);
                        });
  }

  function duplicatePreviewAsNew() {
    if (!root.store || !root.profilePreviewLoaded || root.busy)
      return;
    const rows = root.cloneRows(root.profilePreview);
    const name = root.profilePreviewName || StudioText.t("Profile", "Perfil");
    const newName = root.uniqueCopyName(name);
    let body = StudioText.t("Create a new independent draft named ", "Criar um novo rascunho independente chamado ") + "\"" + newName + "\". " + StudioText.t("Nothing is applied automatically.", "Nada é aplicado automaticamente.");
    if (root.draftActive)
      body += " " + StudioText.t("Your current draft will be replaced.", "Seu rascunho atual será substituído.");
    root.confirmAction(StudioText.t("Duplicate profile?", "Duplicar perfil?"), body, StudioText.t("Duplicate", "Duplicar"), false, function() {
      root.beginDraft(rows, newName, "");
    });
  }

  function recoverHistoryPreview() {
    if (!root.store || !root.historyPreviewLoaded || root.busy)
      return;
    const rows = root.cloneRows(root.historyPreview);
    const entryName = root.historyPreviewName || StudioText.t("Version", "Versão");
    const name = (typeof root.store.name === "string" && root.store.name.trim() !== "") ? root.store.name.trim() : ((typeof root.store.profileName === "string" && root.store.profileName.trim() !== "") ? root.store.profileName.trim() : StudioText.t("Recovered copy", "Cópia recuperada"));
    const id = String(root.store.profileId || "");
    let body = StudioText.t("Replace the local draft with an editable copy of the version ", "Substituir o rascunho local por uma cópia editável da versão ") + "\"" + entryName + "\". " + StudioText.t("Nothing is applied automatically.", "Nada é aplicado automaticamente.");
    if (root.draftActive)
      body += " " + StudioText.t("Your current draft will be replaced.", "Seu rascunho atual será substituído.");
    root.confirmAction(StudioText.t("Recover version?", "Recuperar versão?"), body, StudioText.t("Recover", "Recuperar"), false, function() {
      root.beginDraft(rows, name, id);
    });
  }

  function mergeSourceNovelties() {
    if (!root.store || root.busy)
      return;
    const novelties = root.sourceNovelties || [];
    if (novelties.length === 0)
      return;
    const merged = root.cloneRows(root.store.rows || []).concat(root.cloneRows(novelties));
    let body = StudioText.t("Add ", "Adicionar ") + novelties.length + StudioText.t(" new source shortcut(s) to the local draft without replacing existing bindings. ", " novo(s) atalho(s) da origem ao rascunho local sem substituir vínculos existentes. ") + StudioText.t("Nothing is applied automatically.", "Nada é aplicado automaticamente.");
    if (root.draftActive)
      body += " " + StudioText.t("Your current draft will receive these additions.", "Seu rascunho atual receberá essas adições.");
    else
      body += " " + StudioText.t("This will create a new editable local draft.", "Isso criará um novo rascunho local editável.");
    root.confirmAction(StudioText.t("Merge source novelties?", "Mesclar novidades da origem?"), body, StudioText.t("Merge", "Mesclar"), false, function() {
      if (!root.store || root.busy)
        return;
      if (root.store.editable) {
        root.store.setRows(merged);
        return;
      }
      const name = (typeof root.store.name === "string" && root.store.name.trim() !== "") ? root.store.name.trim() : ((typeof root.store.profileName === "string" && root.store.profileName.trim() !== "") ? root.store.profileName.trim() : StudioText.t("Merged copy", "Cópia mesclada"));
      const id = String(root.store.profileId || root.store.active || "");
      root.beginDraft(merged, name, id);
    });
  }

  function analyzeImport() {
    const path = root.importPath.trim();
    if (path === "" || !root.store || root.busy)
      return;
    root.importPreviewPath = path;
    root.beginPreview("import", "import", {
                        "path": path
                      }, {});
  }

  function setImportConversion(index, accepted) {
    const next = ({});
    const current = root.importConversions || ({});
    for (const key of Object.keys(current)) {
      if (current[key])
        next[key] = true;
    }
    if (accepted)
      next[String(index)] = true;
    else
      delete next[String(index)];
    root.importConversions = next;
    root.importRiskAcked = false;
  }

  function importSummaryText() {
    const rows = root.importRows || [];
    let enabled = 0;
    let conversions = 0;
    for (const row of rows) {
      if (!row)
        continue;
      if (row.enabled !== false && typeof row.chord === "string" && row.chord.trim() !== "")
        enabled++;
      if (typeof row.conversion === "string" && row.conversion.trim() !== "")
        conversions++;
    }
    return rows.length + " " + StudioText.t("shortcut(s)", "atalho(s)") + " · " + enabled + " " + StudioText.t("enabled", "ativos") + " · " + conversions + " " + StudioText.t("suggested Hydra conversion(s)", "conversão(ões) sugerida(s) para Hydra");
  }

  function importResultRows() {
    const rows = root.importRows || [];
    const conversions = root.importConversions || ({});
    const result = [];
    for (let i = 0; i < rows.length; i++) {
      const sourceRow = rows[i];
      if (!sourceRow || typeof sourceRow !== "object")
        continue;
      const row = root.cloneRow(sourceRow);
      if (!row)
        continue;
      const hasConversion = typeof row.conversion === "string" && row.conversion.trim() !== "";
      const originalAction = typeof row.action === "string" ? row.action.trim() : "";
      const originalLabel = typeof row.label === "string" ? row.label.trim() : "";
      const originalRelease = typeof row.release === "string" ? row.release.trim() : "";
      let converted = false;
      if (hasConversion && conversions[String(i)] === true) {
        converted = true;
        row.action = row.conversion;
        row.type = "hydra";
        row.category = "Hydra";
        if (originalLabel === "" || originalLabel === originalAction)
          row.label = "Hydra · " + row.action;
        row.conversion = "";
        if (originalRelease !== "" && !root.importRiskAcked)
          row.release = "";
      }
      const safeConversion = converted && originalRelease === "";
      if (root.importRiskAcked || safeConversion) {
        if (row.review === true)
          delete row.review;
      }
      result.push(row);
    }
    return result;
  }

  function rowSemanticKey(row) {
    if (!row)
      return "";
    const chord = root.chordKey(row);
    const action = typeof row.action === "string" ? row.action : "";
    const type = typeof row.type === "string" ? row.type : "";
    if (chord === "" && action === "" && type === "")
      return "";
    return [
      chord,
      String(row.submap || ""),
      type,
      action,
      row.enabled === false ? "0" : "1",
      row.repeat === true ? "1" : "0",
      typeof row.release === "string" ? row.release : "",
      row.allow_when_locked === true ? "1" : "0",
      row.allow_when_inhibited === true ? "1" : "0",
      String(Number(row.cooldown_ms || 0)),
      row.compact === true ? "1" : "0"
    ].join("\u0001");
  }

  function mergeImportRows(current, imported) {
    const result = root.cloneRows(current);
    const ids = ({});
    const semantics = ({});
    for (const row of result) {
      if (!row)
        continue;
      if (row.id !== undefined && row.id !== null)
        ids[String(row.id)] = true;
      const key = root.rowSemanticKey(row);
      if (key !== "")
        semantics[key] = true;
    }
    for (const row of imported) {
      if (!row || typeof row !== "object")
        continue;
      const semantic = root.rowSemanticKey(row);
      if (semantic !== "" && semantics[semantic])
        continue;
      const base = row.id !== undefined && row.id !== null && String(row.id) !== "" ? String(row.id) : "imported";
      let candidate = base;
      let suffix = 2;
      while (ids[candidate]) {
        candidate = base + "-" + suffix;
        suffix++;
      }
      const copy = root.cloneRow(row);
      if (!copy)
        continue;
      copy.id = candidate;
      ids[candidate] = true;
      if (semantic !== "")
        semantics[semantic] = true;
      result.push(copy);
    }
    return result;
  }

  function uniqueImportName(baseName) {
    const clean = String(baseName || "").trim() || StudioText.t("Imported shortcuts", "Atalhos importados");
    const names = ({});
    const profiles = root.store ? (root.store.profiles || []) : [];
    for (const profile of profiles) {
      if (profile && profile.name)
        names[String(profile.name)] = true;
    }
    if (root.store && typeof root.store.name === "string" && root.store.name.trim() !== "")
      names[root.store.name.trim()] = true;
    if (!names[clean])
      return clean;
    for (let i = 2; i < 1000; i++) {
      const candidate = clean + " " + i;
      if (!names[candidate])
        return candidate;
    }
    return clean;
  }

  function confirmImport() {
    if (!root.canImport)
      return;
    const current = root.store && Array.isArray(root.store.rows) ? root.store.rows : [];
    const hasCurrent = current.length > 0;
    const merging = hasCurrent && root.importMerge;
    const imported = root.importResultRows();
    const rows = merging ? root.mergeImportRows(current, imported) : imported;
    const storedName = (typeof root.store.name === "string" && root.store.name.trim() !== "") ? root.store.name.trim() : ((typeof root.store.profileName === "string" && root.store.profileName.trim() !== "") ? root.store.profileName.trim() : "");
    let id = "";
    let name = "";
    const importedName = StudioText.t("Imported copy", "Cópia importada");
    const originalName = StudioText.t("Original configuration", "Configuração original");
    const reusableDraftName = root.store.hasDraft === true && storedName !== "" && storedName !== originalName;
    if (merging) {
      id = String(root.store.profileId || "");
      name = reusableDraftName ? storedName : root.uniqueImportName(importedName);
    } else {
      id = "";
      name = reusableDraftName
        ? root.uniqueImportName(storedName + " (" + StudioText.t("imported", "importado") + ")")
        : root.uniqueImportName(importedName);
    }
    let body = StudioText.t("Create an editable local draft with ", "Criar um rascunho local editável com ") + rows.length + StudioText.t(" shortcut(s). ", " atalho(s). ") + StudioText.t("The original file is never changed. Nothing is applied automatically; Apply always runs a 20-second trial.", "O arquivo original nunca é alterado. Nada é aplicado automaticamente; Aplicar sempre inicia um teste de 20 segundos.");
    if (merging)
      body += " " + StudioText.t("Current shortcuts are kept and imported ones are appended without overwriting; chord conflicts must be resolved before applying.", "Os atalhos atuais são mantidos e os importados são acrescentados sem sobrescrever; conflitos de combinação precisam ser resolvidos antes de aplicar.");
    else
      body += " " + StudioText.t("A new independent profile draft is created; the active profile is not replaced.", "Um novo rascunho de perfil independente é criado; o perfil ativo não é substituído.");
    if (root.importRiskCount > 0)
      body += " " + StudioText.t("Unknown or risky commands were explicitly confirmed.", "Comandos desconhecidos ou de risco foram confirmados explicitamente.");
    if (root.draftActive)
      body += " " + StudioText.t("Your current draft will be replaced.", "Seu rascunho atual será substituído.");
    root.confirmAction(StudioText.t("Import as local draft?", "Importar como rascunho local?"), body, StudioText.t("Import", "Importar"), false, function() {
      root.beginDraft(rows, name, id);
    });
  }

  function exportCurrent() {
    if (!root.canExport)
      return;
    root.store.request("export", {
                     "path": root.exportPath.trim(),
                     "rows": root.cloneRows(root.store.rows || []),
                     "name": typeof root.store.name === "string" && root.store.name.trim() !== "" ? root.store.name.trim() : (typeof root.store.profileName === "string" ? root.store.profileName : "")
                   });
  }

  function beginPreview(kind, op, args, meta) {
    if (!root.store || root.busy)
      return;
    root.previewKind = kind;
    root.pendingProfileId = meta && meta.id !== undefined && meta.id !== null ? String(meta.id) : "";
    root.pendingProfileName = meta && meta.name ? String(meta.name) : "";
    root.pendingRowsCallback = null;
    if (kind === "import") {
      root.importRows = [];
      root.importConversions = ({});
      root.importRiskAcked = false;
      root.importPreviewLoaded = false;
      root.importMerge = !!(root.store && Array.isArray(root.store.rows) && root.store.rows.length > 0);
    } else if (kind === "profile") {
      root.profilePreview = [];
      root.profilePreviewId = root.pendingProfileId;
      root.profilePreviewName = root.pendingProfileName;
      root.profilePreviewLoaded = false;
    } else if (kind === "history") {
      root.historyPreview = [];
      root.historyPreviewId = root.pendingProfileId;
      root.historyPreviewName = root.pendingProfileName;
      root.historyPreviewLoaded = false;
    }
    root.store.request(op, args || ({}));
  }

  function loadProfileRows(id, callback) {
    if (!root.store || root.busy)
      return false;
    if (String(id || "") === "") {
      callback(root.cloneRows(root.store.original || []));
      return true;
    }
    if (root.store.editable && String(root.store.profileId || "") === String(id) && Array.isArray(root.store.rows)) {
      callback(root.cloneRows(root.store.rows));
      return true;
    }
    root.previewKind = "rows";
    root.pendingProfileId = String(id);
    root.pendingProfileName = "";
    root.pendingRowsCallback = callback;
    root.store.request("preview", {
                     "id": String(id)
                   });
    return true;
  }

  function clearPendingPreview() {
    root.previewKind = "";
    root.pendingRowsCallback = null;
  }

  function invalidateImportPreview() {
    root.importRiskAcked = false;
    root.importPreviewLoaded = false;
    root.importRows = [];
    root.importConversions = ({});
  }

  function receivePreview(items) {
    if (root.previewKind === "")
      return;
    const kind = root.previewKind;
    root.previewKind = "";
    const callback = root.pendingRowsCallback;
    root.pendingRowsCallback = null;
    const list = root.cloneRows(Array.isArray(items) ? items : []);
    if (kind === "rows") {
      if (typeof callback === "function")
        callback(list);
      return;
    }
    if (kind === "profile") {
      root.profilePreview = list;
      root.profilePreviewId = root.pendingProfileId;
      root.profilePreviewName = root.pendingProfileName;
      root.profilePreviewLoaded = true;
      return;
    }
    if (kind === "history") {
      root.historyPreview = list;
      root.historyPreviewId = root.pendingProfileId;
      root.historyPreviewName = root.pendingProfileName;
      root.historyPreviewLoaded = true;
      return;
    }
    if (kind === "import") {
      if (root.importPath.trim() !== root.importPreviewPath) {
        root.invalidateImportPreview();
        return;
      }
      root.importRows = list;
      root.importConversions = ({});
      root.importRiskAcked = false;
      root.importPreviewLoaded = true;
      root.importMerge = !!(root.store && Array.isArray(root.store.rows) && root.store.rows.length > 0);
    }
  }

  Connections {
    target: root.store

    function onPreviewReady(items) {
      root.receivePreview(items);
    }

    function onBusyChanged() {
      if (root.store && !root.store.busy && root.previewKind !== "")
        settleTimer.restart();
    }

    function onErrorChanged() {
      if (root.store && !root.store.busy && root.previewKind !== "" && String(root.store.error || "") !== "")
        settleTimer.restart();
    }
  }

  Timer {
    id: settleTimer
    interval: 120
    repeat: false
    onTriggered: {
      if (root.previewKind === "")
        return;
      if (!root.store) {
        root.clearPendingPreview();
        return;
      }
      if (String(root.store.error || "") !== "") {
        root.clearPendingPreview();
        return;
      }
      if (Array.isArray(root.store.preview))
        root.receivePreview(root.store.preview);
      else
        root.clearPendingPreview();
    }
  }

  ColumnLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.commonStatusVisible
    spacing: Style.marginS

    RowLayout {
      Layout.fillWidth: true
      visible: root.busy
      spacing: Style.marginS

      NBusyIndicator {
        running: root.busy
        size: Math.round(Style.baseWidgetSize * 0.55 * Style.uiScaleRatio)
      }

      NText {
        Layout.fillWidth: true
        text: StudioText.t("Working...", "Processando...")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }

    RowLayout {
      Layout.fillWidth: true
      visible: !!(root.store && !root.store.loaded && !root.busy)
      spacing: Style.marginS

      NText {
        Layout.fillWidth: true
        text: StudioText.t("Loading shortcuts...", "Carregando atalhos...")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }

    NText {
      Layout.fillWidth: true
      visible: !!(root.store && root.store.error && String(root.store.error) !== "")
      text: root.store ? String(root.store.error || "") : ""
      color: HydraColor.mError
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NButton {
      Layout.alignment: Qt.AlignLeft
      visible: !!(root.store && root.store.error && String(root.store.error) !== "" && !root.busy)
      text: StudioText.t("Retry", "Tentar novamente")
      icon: "refresh"
      outlined: true
      backgroundColor: HydraColor.mOnSurfaceVariant
      activeFocusOnTab: true
      onClicked: {
        if (root.store && typeof root.store.refresh === "function")
          root.store.refresh();
      }
    }

    NText {
      Layout.fillWidth: true
      visible: !!(root.store && root.store.message && String(root.store.message) !== "" && !(root.store.error && String(root.store.error) !== ""))
      text: root.store ? String(root.store.message || "") : ""
      color: HydraColor.mPrimary
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    Repeater {
      model: root.store && Array.isArray(root.store.warnings) ? root.store.warnings : []

      delegate: NText {
        required property var modelData

        Layout.fillWidth: true
        text: String(modelData || "")
        color: HydraColor.mTertiary
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }

    NText {
      Layout.fillWidth: true
      visible: root.pendingText() !== ""
      text: root.pendingText()
      color: HydraColor.mTertiary
      pointSize: Style.fontSizeS
      font.weight: Style.fontWeightMedium
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      visible: root.draftSummaryText() !== ""
      text: root.draftSummaryText()
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }

  // Consent
  NSettingsSection {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.mode === "consent"
    luminous: true
    title: StudioText.t("Your original shortcuts are protected", "Seus atalhos originais estão protegidos")
    icon: "lock"
    description: StudioText.t("Create an independent copy to try changes. Your current shortcuts are not touched until you apply and confirm.", "Crie uma cópia independente para experimentar. Seus atalhos atuais não são alterados até você aplicar e confirmar.")

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginM

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS

        Repeater {
          model: root.consentHighlights

          delegate: RowLayout {
            required property var modelData

            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginS

            NSettingsIcon {
              icon: "check"
              size: Math.round(18 * Style.uiScaleRatio)
              pointSize: Style.fontSizeM
              color: HydraColor.mPrimary
              Layout.alignment: Qt.AlignTop
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: String(modelData || "")
              color: HydraColor.mOnSurface
              pointSize: Style.fontSizeM
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }
          }
        }
      }

      NCollapsible {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        label: StudioText.t("Configure my copy", "Configurar minha cópia")
        description: StudioText.t("Name, starting shortcuts, hash and technical details.", "Nome, atalhos iniciais, hash e detalhes técnicos.")
        expanded: false

        NText {
          Layout.fillWidth: true
          text: StudioText.t("Start from", "Começar a partir de")
          color: HydraColor.mOnSurface
          pointSize: Style.fontSizeM
          font.weight: Style.fontWeightSemiBold
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NRadioButton {
          Layout.fillWidth: true
          text: StudioText.t("Original configuration", "Configuração original")
          checked: root.consentPreset === "original"
          enabled: !root.busy
          onClicked: root.consentPreset = "original"
        }

        NRadioButton {
          Layout.fillWidth: true
          text: StudioText.t("Hydra catalog", "Catálogo Hydra")
          checked: root.consentPreset === "catalog"
          enabled: !root.busy
          onClicked: root.consentPreset = "catalog"
        }

        NRadioButton {
          Layout.fillWidth: true
          text: StudioText.t("Empty", "Vazio")
          checked: root.consentPreset === "empty"
          enabled: !root.busy
          onClicked: root.consentPreset = "empty"
        }

        NCheckbox {
          Layout.fillWidth: true
          visible: root.consentPreset === "original"
          enabled: !root.busy
          label: StudioText.t("Merge missing recommendations", "Mesclar recomendações faltantes")
          description: StudioText.t("Adds only catalog shortcuts that are missing and do not use a chord already bound in your copy.", "Adiciona apenas atalhos do catálogo ausentes e que não usem um atalho já vinculado na sua cópia.")
          checked: root.consentMerge
          onToggled: checked => root.consentMerge = checked
        }

        NTextInput {
          Layout.fillWidth: true
          label: StudioText.t("Local copy name", "Nome da cópia local")
          description: StudioText.t("The copy stays local and editable; use Apply in the editor to save and confirm.", "A cópia fica local e editável; use Aplicar no editor para salvar e confirmar.")
          text: root.consentName
          enabled: !root.busy
          onEditingFinished: root.consentName = root.consentName === text ? root.consentName : text
          onAccepted: root.consentName = text
        }

        NText {
          Layout.fillWidth: true
          text: StudioText.t("Technical details", "Detalhes técnicos")
          color: HydraColor.mOnSurface
          pointSize: Style.fontSizeM
          font.weight: Style.fontWeightSemiBold
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NBox {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          implicitHeight: originColumn.implicitHeight + Style.marginM * 2

          ColumnLayout {
            id: originColumn
            anchors.fill: parent
            anchors.margins: Style.marginM
            spacing: Style.marginXS

            NText {
              Layout.fillWidth: true
              text: StudioText.t("Current source", "Origem atual")
              color: HydraColor.mOnSurfaceVariant
              pointSize: Style.fontSizeS
              font.weight: Style.fontWeightMedium
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            NText {
              Layout.fillWidth: true
              text: root.activeName
              color: HydraColor.mOnSurface
              pointSize: Style.fontSizeM
              font.weight: Style.fontWeightSemiBold
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            NText {
              Layout.fillWidth: true
              text: root.sourceSummaryText()
              color: HydraColor.mOnSurfaceVariant
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            NText {
              Layout.fillWidth: true
              visible: !!(root.store && String(root.store.revision || "") !== "")
              text: StudioText.t("Revision hash: ", "Hash da revisão: ") + (root.store ? String(root.store.revision || "") : "")
              color: HydraColor.mOnSurfaceVariant
              pointSize: Style.fontSizeXS
              family: Settings.data.ui.fontFixed
              wrapMode: Text.WrapAnywhere
              elide: Text.ElideNone
            }

            NText {
              Layout.fillWidth: true
              visible: !!(root.store && root.store.sourceChanged === true)
              text: StudioText.t("The source changed since it was read. Review the source divergence before applying.", "A fonte mudou desde a leitura. Revise a divergência da fonte antes de aplicar.")
              color: HydraColor.mTertiary
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }
          }
        }

        Repeater {
          model: root.commitments

          delegate: RowLayout {
            required property var modelData

            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginS

            NSettingsIcon {
              icon: "check"
              size: Math.round(16 * Style.uiScaleRatio)
              pointSize: Style.fontSizeS
              color: HydraColor.mPrimary
              Layout.alignment: Qt.AlignTop
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: String(modelData || "")
              color: HydraColor.mOnSurfaceVariant
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }
          }
        }
      }

      NCheckbox {
        Layout.fillWidth: true
        label: StudioText.t("I understand how this works and want to create my local copy.", "Entendo como isso funciona e quero criar minha cópia local.")
        checked: root.consentAck
        onToggled: checked => root.consentAck = checked
      }

      Flow {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS

        NButton {
          text: StudioText.t("Cancel", "Cancelar")
          outlined: true
          backgroundColor: HydraColor.mOnSurfaceVariant
          activeFocusOnTab: true
          onClicked: root.closed()
        }

        NButton {
          text: StudioText.t("Create my copy and continue", "Criar minha cópia e continuar")
          icon: "check"
          activeFocusOnTab: true
          enabled: root.canCreateConsent
          onClicked: root.createConsentCopy()
        }
      }
    }
  }

  // Profiles
  NSettingsSection {
    Layout.fillWidth: true
    visible: root.mode === "profiles"
    title: StudioText.t("Independent profiles", "Perfis independentes")
    icon: "adjustments"
    description: StudioText.t("Each profile keeps its own shortcuts. Preview a profile before opening an editable local copy.", "Cada perfil mantém seus próprios atalhos. Visualize um perfil antes de abrir uma cópia local editável.")

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginM

      NText {
        Layout.fillWidth: true
        text: root.profileEntries.length <= 1 ? StudioText.t("No profiles saved yet. Duplicate the original configuration to create one.", "Nenhum perfil salvo ainda. Duplique a configuração original para criar um.") : StudioText.t("Active profile: ", "Perfil ativo: ") + root.activeName
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Repeater {
        model: root.profileEntries

        delegate: Rectangle {
          id: profileRow

          required property var modelData

          readonly property bool renaming: root.renameOpen && root.renameProfileId === String(profileRow.modelData.id)

          Layout.fillWidth: true
          Layout.minimumWidth: 0
          implicitHeight: profileRowColumn.implicitHeight + Style.marginM * 2
          radius: Style.radiusM
          color: HydraColor.mSurfaceContainerLow
          border.width: 0

          ColumnLayout {
            id: profileRowColumn
            anchors.fill: parent
            anchors.margins: Style.marginM
            spacing: Style.marginS

            RowLayout {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              spacing: Style.marginM

              ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: Style.marginXXS

                NText {
                  Layout.fillWidth: true
                  text: String(profileRow.modelData.name || "")
                  color: HydraColor.mOnSurface
                  pointSize: Style.fontSizeM
                  font.weight: Style.fontWeightSemiBold
                  wrapMode: Text.WordWrap
                  elide: Text.ElideNone
                }

                NText {
                  Layout.fillWidth: true
                  visible: !profileRow.modelData.original
                  text: String(profileRow.modelData.id || "")
                  color: HydraColor.mOnSurfaceVariant
                  pointSize: Style.fontSizeXXS
                  family: Settings.data.ui.fontFixed
                  wrapMode: Text.WrapAnywhere
                  elide: Text.ElideNone
                }
              }

              NText {
                visible: profileRow.modelData.active === true
                text: StudioText.t("Active", "Ativo")
                color: HydraColor.mPrimary
                pointSize: Style.fontSizeS
                font.weight: Style.fontWeightSemiBold
                Layout.alignment: Qt.AlignTop
              }
            }

            Flow {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              spacing: Style.marginS

              NButton {
                text: StudioText.t("Preview", "Visualizar")
                icon: "search"
                outlined: true
                backgroundColor: HydraColor.mPrimary
                activeFocusOnTab: true
                enabled: !root.busy
                onClicked: root.previewProfile(profileRow.modelData)
              }

              NButton {
                visible: profileRow.modelData.original !== true
                text: StudioText.t("Rename", "Renomear")
                outlined: true
                backgroundColor: HydraColor.mOnSurfaceVariant
                activeFocusOnTab: true
                enabled: !root.busy
                onClicked: root.openRename(profileRow.modelData.id, profileRow.modelData.name)
              }

              NButton {
                text: StudioText.t("Duplicate", "Duplicar")
                icon: "plus"
                outlined: true
                backgroundColor: HydraColor.mPrimary
                activeFocusOnTab: true
                enabled: !root.busy
                onClicked: root.duplicateProfile(profileRow.modelData.id, profileRow.modelData.name)
              }

              NButton {
                visible: profileRow.modelData.original !== true
                text: StudioText.t("Delete", "Remover")
                icon: "trash"
                outlined: true
                backgroundColor: HydraColor.mError
                activeFocusOnTab: true
                enabled: !root.busy && profileRow.modelData.active !== true
                tooltipText: profileRow.modelData.active === true ? StudioText.t("Switch to the original configuration before deleting this profile.", "Volte para a configuração original antes de remover este perfil.") : ""
                onClicked: root.deleteProfile(profileRow.modelData.id, profileRow.modelData.name)
              }
            }

            ColumnLayout {
              id: renameBox
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              visible: profileRow.renaming
              spacing: Style.marginS

              onVisibleChanged: {
                if (visible)
                  renameInput.text = root.renameText;
              }

              NTextInput {
                id: renameInput
                Layout.fillWidth: true
                label: StudioText.t("New profile name", "Novo nome do perfil")
                text: root.renameText
                enabled: !root.busy
                onEditingFinished: root.renameText = text
                onAccepted: {
                  root.renameText = text;
                  root.submitRename();
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.marginS

                Item {
                  Layout.fillWidth: true
                }

                NButton {
                  text: StudioText.t("Cancel", "Cancelar")
                  outlined: true
                  backgroundColor: HydraColor.mOnSurfaceVariant
                  activeFocusOnTab: true
                  onClicked: root.closeRename()
                }

                NButton {
                  text: StudioText.t("Save", "Salvar")
                  icon: "check"
                  activeFocusOnTab: true
                  enabled: !root.busy && root.renameText.trim() !== ""
                  onClicked: root.submitRename()
                }
              }
            }
          }
        }
      }

      Flow {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS

        NButton {
          text: StudioText.t("Return to original", "Voltar à origem")
          icon: "refresh"
          outlined: true
          backgroundColor: HydraColor.mError
          activeFocusOnTab: true
          enabled: !root.busy
          onClicked: root.returnToOriginal()
        }
      }

      NBox {
        Layout.fillWidth: true
        visible: root.profilePreviewLoaded
        implicitHeight: profilePreviewColumn.implicitHeight + Style.marginM * 2

        ColumnLayout {
          id: profilePreviewColumn
          anchors.fill: parent
          anchors.margins: Style.marginM
          spacing: Style.marginS

          NText {
            Layout.fillWidth: true
            text: StudioText.t("Preview: ", "Prévia: ") + String(root.profilePreviewName || "")
            color: HydraColor.mOnSurface
            pointSize: Style.fontSizeM
            font.weight: Style.fontWeightSemiBold
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          NText {
            Layout.fillWidth: true
            text: (root.profilePreview || []).length + " " + StudioText.t("shortcut(s)", "atalho(s)")
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          Repeater {
            model: root.profilePreviewSlice

            delegate: RowLayout {
              required property var modelData

              Layout.fillWidth: true
              Layout.minimumWidth: 0
              spacing: Style.marginS

              NText {
                Layout.alignment: Qt.AlignVCenter
                text: root.rowChordText(modelData)
                color: root.rowChord(modelData) !== "" ? HydraColor.mOnSurface : HydraColor.mOnSurfaceVariant
                pointSize: Style.fontSizeXS
                font.weight: Style.fontWeightMedium
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }

              ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 0

                NText {
                  Layout.fillWidth: true
                  text: root.rowLabel(modelData)
                  color: HydraColor.mOnSurface
                  pointSize: Style.fontSizeS
                  wrapMode: Text.WordWrap
                  elide: Text.ElideNone
                }

                NText {
                  Layout.fillWidth: true
                  visible: root.rowCategory(modelData) !== ""
                  text: root.rowCategory(modelData)
                  color: HydraColor.mOnSurfaceVariant
                  pointSize: Style.fontSizeXXS
                  wrapMode: Text.WordWrap
                  elide: Text.ElideNone
                }
              }
            }
          }

          NText {
            Layout.fillWidth: true
            visible: root.profilePreviewExtra > 0
            text: "+" + root.profilePreviewExtra + " " + StudioText.t("more shortcut(s)", "outro(s) atalho(s)")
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
              text: StudioText.t("Edit local copy", "Editar cópia local")
              icon: "adjustments"
              activeFocusOnTab: true
              enabled: !root.busy
              onClicked: root.editProfilePreview()
            }

            NButton {
              text: StudioText.t("Duplicate as new profile", "Duplicar como novo perfil")
              icon: "plus"
              outlined: true
              backgroundColor: HydraColor.mPrimary
              activeFocusOnTab: true
              enabled: !root.busy
              onClicked: root.duplicatePreviewAsNew()
            }

            NButton {
              text: StudioText.t("Close preview", "Fechar prévia")
              outlined: true
              backgroundColor: HydraColor.mOnSurfaceVariant
              activeFocusOnTab: true
              onClicked: root.clearProfilePreview()
            }
          }
        }
      }
    }
  }

  // History
  NSettingsSection {
    Layout.fillWidth: true
    visible: root.mode === "history"
    title: StudioText.t("Version history", "Histórico de versões")
    icon: "refresh"
    description: StudioText.t("Recover an earlier version as an editable local draft. Review it and apply explicitly.", "Recupere uma versão anterior como rascunho local editável. Revise-a e aplique explicitamente.")

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginM

      NText {
        Layout.fillWidth: true
        visible: !root.store || !Array.isArray(root.store.history) || root.store.history.length === 0
        text: StudioText.t("No versions saved yet.", "Nenhuma versão salva ainda.")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Repeater {
        model: root.store && Array.isArray(root.store.history) ? root.store.history : []

        delegate: Rectangle {
          id: historyRow

          required property var modelData

          Layout.fillWidth: true
          Layout.minimumWidth: 0
          implicitHeight: historyRowColumn.implicitHeight + Style.marginM * 2
          radius: Style.radiusM
          color: HydraColor.mSurfaceContainerLow
          border.width: 0

          ColumnLayout {
            id: historyRowColumn
            anchors.fill: parent
            anchors.margins: Style.marginM
            spacing: Style.marginS

            RowLayout {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              spacing: Style.marginM

              ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: Style.marginXXS

                NText {
                  Layout.fillWidth: true
                  text: String(historyRow.modelData.name || historyRow.modelData.id || "")
                  color: HydraColor.mOnSurface
                  pointSize: Style.fontSizeM
                  font.weight: Style.fontWeightSemiBold
                  wrapMode: Text.WordWrap
                  elide: Text.ElideNone
                }

                NText {
                  Layout.fillWidth: true
                  text: String(historyRow.modelData.id || "")
                  color: HydraColor.mOnSurfaceVariant
                  pointSize: Style.fontSizeXXS
                  family: Settings.data.ui.fontFixed
                  wrapMode: Text.WrapAnywhere
                  elide: Text.ElideNone
                }
              }
            }

            Flow {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              spacing: Style.marginS

              NButton {
                text: StudioText.t("Preview", "Visualizar")
                icon: "search"
                outlined: true
                backgroundColor: HydraColor.mPrimary
                activeFocusOnTab: true
                enabled: !root.busy
                onClicked: root.previewHistory(historyRow.modelData)
              }
            }
          }
        }
      }

      NBox {
        Layout.fillWidth: true
        visible: root.historyPreviewLoaded
        implicitHeight: historyPreviewColumn.implicitHeight + Style.marginM * 2

        ColumnLayout {
          id: historyPreviewColumn
          anchors.fill: parent
          anchors.margins: Style.marginM
          spacing: Style.marginS

          NText {
            Layout.fillWidth: true
            text: StudioText.t("Preview: ", "Prévia: ") + String(root.historyPreviewName || "")
            color: HydraColor.mOnSurface
            pointSize: Style.fontSizeM
            font.weight: Style.fontWeightSemiBold
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          NText {
            Layout.fillWidth: true
            text: (root.historyPreview || []).length + " " + StudioText.t("shortcut(s)", "atalho(s)")
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          Repeater {
            model: root.historyPreviewSlice

            delegate: RowLayout {
              required property var modelData

              Layout.fillWidth: true
              Layout.minimumWidth: 0
              spacing: Style.marginS

              NText {
                Layout.alignment: Qt.AlignVCenter
                text: root.rowChordText(modelData)
                color: root.rowChord(modelData) !== "" ? HydraColor.mOnSurface : HydraColor.mOnSurfaceVariant
                pointSize: Style.fontSizeXS
                font.weight: Style.fontWeightMedium
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }

              NText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: root.rowLabel(modelData)
                color: HydraColor.mOnSurface
                pointSize: Style.fontSizeS
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }
            }
          }

          NText {
            Layout.fillWidth: true
            visible: root.historyPreviewExtra > 0
            text: "+" + root.historyPreviewExtra + " " + StudioText.t("more shortcut(s)", "outro(s) atalho(s)")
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
              text: StudioText.t("Recover as draft", "Recuperar como rascunho")
              icon: "check"
              activeFocusOnTab: true
              enabled: !root.busy
              onClicked: root.recoverHistoryPreview()
            }

            NButton {
              text: StudioText.t("Close preview", "Fechar prévia")
              outlined: true
              backgroundColor: HydraColor.mOnSurfaceVariant
              activeFocusOnTab: true
              onClicked: root.clearHistoryPreview()
            }
          }
        }
      }
    }
  }

  // Sources
  NSettingsSection {
    Layout.fillWidth: true
    visible: root.mode === "sources"
    title: StudioText.t("Source and divergence", "Fonte e divergência")
    icon: "search"
    description: StudioText.t("Compare the source with the current draft by chord and submap. Merging adds only new source shortcuts and never replaces personal bindings.", "Compare a origem com o rascunho atual por combinação e submapa. A mesclagem adiciona apenas atalhos novos da origem e nunca substitui vínculos pessoais.")

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginM

      NBox {
        Layout.fillWidth: true
        implicitHeight: sourceInfoColumn.implicitHeight + Style.marginM * 2

        ColumnLayout {
          id: sourceInfoColumn
          anchors.fill: parent
          anchors.margins: Style.marginM
          spacing: Style.marginXS

          NText {
            Layout.fillWidth: true
            text: root.activeName
            color: HydraColor.mOnSurface
            pointSize: Style.fontSizeM
            font.weight: Style.fontWeightSemiBold
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          NText {
            Layout.fillWidth: true
            text: root.sourceSummaryText()
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          NText {
            Layout.fillWidth: true
            text: StudioText.t("Current draft: ", "Rascunho atual: ") + (root.store && Array.isArray(root.store.rows) ? root.store.rows.length : 0) + " · " + StudioText.t("source rows: ", "linhas da origem: ") + (root.store && Array.isArray(root.store.original) ? root.store.original.length : 0)
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          NText {
            Layout.fillWidth: true
            visible: !!(root.store && root.store.sourceChanged === true)
            text: StudioText.t("The source has diverged from the last read. Only new shortcuts can be merged.", "A fonte divergiu desde a última leitura. Apenas atalhos novos podem ser mesclados.")
            color: HydraColor.mTertiary
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }
        }
      }

      NText {
        Layout.fillWidth: true
        text: (root.sourceNovelties || []).length + " " + StudioText.t("new source shortcut(s)", "novo(s) atalho(s) na origem")
        color: HydraColor.mOnSurface
        pointSize: Style.fontSizeM
        font.weight: Style.fontWeightSemiBold
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: (root.sourceNovelties || []).length === 0
        text: StudioText.t("No new shortcuts in the source.", "Nenhuma novidade na origem.")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Repeater {
        model: root.sourceNoveltySlice

        delegate: RowLayout {
          required property var modelData

          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginS

          NText {
            Layout.alignment: Qt.AlignVCenter
            text: root.rowChordText(modelData)
            color: root.rowChord(modelData) !== "" ? HydraColor.mOnSurface : HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeXS
            font.weight: Style.fontWeightMedium
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: 0

            NText {
              Layout.fillWidth: true
              text: root.rowLabel(modelData)
              color: HydraColor.mOnSurface
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            NText {
              Layout.fillWidth: true
              visible: root.rowCategory(modelData) !== ""
              text: root.rowCategory(modelData)
              color: HydraColor.mOnSurfaceVariant
              pointSize: Style.fontSizeXXS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }
          }
        }
      }

      NText {
        Layout.fillWidth: true
        visible: root.sourceNoveltyExtra > 0
        text: "+" + root.sourceNoveltyExtra + " " + StudioText.t("more shortcut(s)", "outro(s) atalho(s)")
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
          text: StudioText.t("Merge new only", "Mesclar somente novidades")
          icon: "check"
          activeFocusOnTab: true
          enabled: !root.busy && (root.sourceNovelties || []).length > 0
          onClicked: root.mergeSourceNovelties()
        }

        NButton {
          text: StudioText.t("Return to original", "Voltar à origem")
          icon: "refresh"
          outlined: true
          backgroundColor: HydraColor.mError
          activeFocusOnTab: true
          enabled: !root.busy
          onClicked: root.returnToOriginal()
        }
      }
    }
  }

  // Import and export
  NSettingsSection {
    Layout.fillWidth: true
    visible: root.mode === "import"
    title: StudioText.t("Import shortcuts", "Importar atalhos")
    icon: "plus"
    description: StudioText.t("Analyze a configuration file first. The complete preview shows suggested conversions and any risky commands before anything is created.", "Analise um arquivo de configuração primeiro. A prévia completa mostra conversões sugeridas e comandos de risco antes de qualquer criação.")

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginM

      NTextInput {
        Layout.fillWidth: true
        label: StudioText.t("File path", "Caminho do arquivo")
        description: StudioText.t("Path to the shortcut file to import (TOML, JSON, Hyprland or Niri).", "Caminho do arquivo de atalhos a importar (TOML, JSON, Hyprland ou Niri).")
        placeholderText: StudioText.t("/path/to/shortcuts (TOML, JSON, Hyprland, Niri)", "/caminho/para/atalhos (TOML, JSON, Hyprland, Niri)")
        text: root.importPath
        enabled: !root.busy
        onTextChanged: root.importPath = text
      }

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginS

        Item {
          Layout.fillWidth: true
        }

        NButton {
          text: StudioText.t("Analyze file", "Analisar arquivo")
          icon: "search"
          activeFocusOnTab: true
          enabled: !root.busy && root.importPath.trim() !== ""
          onClicked: root.analyzeImport()
        }
      }

      NText {
        Layout.fillWidth: true
        visible: root.busy && root.previewKind === "import"
        text: StudioText.t("Analyzing file...", "Analisando arquivo...")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: root.importPreviewLoaded
        spacing: Style.marginM

        NText {
          Layout.fillWidth: true
          text: StudioText.t("Preview: ", "Prévia: ") + String(root.importPreviewPath || "")
          color: HydraColor.mOnSurface
          pointSize: Style.fontSizeM
          font.weight: Style.fontWeightSemiBold
          wrapMode: Text.WrapAnywhere
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          text: root.importSummaryText()
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NCheckbox {
          Layout.fillWidth: true
          visible: !!(root.store && Array.isArray(root.store.rows) && root.store.rows.length > 0)
          enabled: !root.busy
          label: StudioText.t("Keep current shortcuts and add imported ones", "Manter atalhos atuais e adicionar os importados")
          description: StudioText.t("Keeps current rows and appends imported rows without overwriting; chord conflicts block application until resolved. Unchecked creates a new separate profile draft instead of replacing the active profile.", "Mantém as linhas atuais e acrescenta as importadas sem sobrescrever; conflitos de combinação bloqueiam a aplicação até serem resolvidos. Desmarcado cria um novo rascunho de perfil separado em vez de substituir o perfil ativo.")
          checked: root.importMerge
          onToggled: checked => root.importMerge = checked
        }

        NText {
          Layout.fillWidth: true
          visible: root.hasConversions
          text: StudioText.t("Select which suggested conversions to Hydra to apply. The original command stays visible in the preview. Unconverted unknown or risky commands require explicit confirmation.", "Selecione quais conversões sugeridas para Hydra aplicar. O comando original permanece visível na prévia. Comandos desconhecidos ou de risco não convertidos exigem confirmação explícita.")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        ShortcutImportPreview {
          Layout.fillWidth: true
          rows: root.importRows
          conversions: root.importConversions
          mod: root.store ? String(root.store.mod || "Super") : "Super"
          interactive: !root.busy
          onConversionToggled: (index, accepted) => root.setImportConversion(index, accepted)
        }

        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: root.importRiskCount > 0
          spacing: Style.marginS

          NText {
            Layout.fillWidth: true
            text: root.importRiskCount + " " + StudioText.t("unknown or risky command(s) need explicit confirmation.", "comando(s) desconhecido(s) ou de risco precisam de confirmação explícita.")
            color: HydraColor.mTertiary
            pointSize: Style.fontSizeS
            font.weight: Style.fontWeightMedium
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          NCheckbox {
            Layout.fillWidth: true
            label: StudioText.t("I confirm importing these unknown or risky commands as they are.", "Confirmo importar estes comandos desconhecidos ou de risco como estão.")
            checked: root.importRiskAcked
            onToggled: checked => root.importRiskAcked = checked
          }
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: Style.marginS

          Item {
            Layout.fillWidth: true
          }

          NButton {
            text: StudioText.t("Import as local draft", "Importar como rascunho local")
            icon: "plus"
            activeFocusOnTab: true
            enabled: root.canImport
            onClicked: root.confirmImport()
          }
        }
      }
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    visible: root.mode === "import"
    title: StudioText.t("Export shortcuts", "Exportar atalhos")
    icon: "info-circle"
    description: StudioText.t("Export the current draft as a new JSON v1 file. The destination path must not already exist.", "Exporte o rascunho atual como um novo arquivo JSON v1. O caminho de destino não pode existir.")

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginM

      NText {
        Layout.fillWidth: true
        text: StudioText.t("Exclusive path: existing files are never overwritten.", "Caminho exclusivo: arquivos existentes nunca são sobrescritos.")
        color: HydraColor.mTertiary
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NTextInput {
        Layout.fillWidth: true
        label: StudioText.t("Export path", "Caminho de exportação")
        description: StudioText.t("A new JSON v1 file path for the exported shortcuts.", "Um caminho de arquivo JSON v1 novo para os atalhos exportados.")
        placeholderText: StudioText.t("/path/to/exported-shortcuts.json", "/caminho/para/atalhos-exportados.json")
        text: root.exportPath
        enabled: !root.busy
        onTextChanged: root.exportPath = text
      }

      NCheckbox {
        Layout.fillWidth: true
        label: StudioText.t("I understand that the destination must be a new file.", "Entendo que o destino deve ser um arquivo novo.")
        checked: root.exportAck
        onToggled: checked => root.exportAck = checked
      }

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginS

        Item {
          Layout.fillWidth: true
        }

        NButton {
          text: StudioText.t("Export", "Exportar")
          icon: "check"
          activeFocusOnTab: true
          enabled: root.canExport
          onClicked: root.exportCurrent()
        }
      }
    }
  }

  RowLayout {
    Layout.fillWidth: true
    visible: root.mode !== "consent"
    spacing: Style.marginM

    Item {
      Layout.fillWidth: true
    }

    NButton {
      text: StudioText.t("Close", "Fechar")
      outlined: true
      backgroundColor: HydraColor.mOnSurfaceVariant
      activeFocusOnTab: true
      onClicked: root.closed()
    }
  }

  Popup {
    id: confirmDialog

    property string dialogTitle: ""
    property string dialogBody: ""
    property string confirmLabel: ""
    property bool danger: true
    property var acceptCallback: null
    property bool _accepted: false

    modal: true
    focus: true
    dim: true
    closePolicy: Popup.CloseOnEscape
    anchors.centerIn: Overlay.overlay
    width: Overlay.overlay ? Math.min(480 * Style.uiScaleRatio, Overlay.overlay.width - Style.marginXL * 2) : 420
    padding: Style.marginL

    function ask(title, body, confirmText, isDanger, callback) {
      dialogTitle = title || "";
      dialogBody = body || "";
      confirmLabel = confirmText || "";
      danger = isDanger !== false;
      _accepted = false;
      acceptCallback = callback;
      if (!opened)
        open();
    }

    function accept() {
      const callback = acceptCallback;
      acceptCallback = null;
      _accepted = true;
      close();
      if (typeof callback === "function")
        callback();
    }

    function dismiss() {
      acceptCallback = null;
      close();
    }

    onClosed: {
      const accepted = _accepted;
      _accepted = false;
      if (!accepted)
        acceptCallback = null;
    }

    background: NMaterialSurface {
      color: HydraColor.mSurface
      radius: Style.radiusL
      border.color: confirmDialog.danger ? HydraColor.mError : HydraColor.mOutline
      border.width: Style.borderS
    }

    contentItem: ColumnLayout {
      spacing: Style.marginL

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginM

        NSettingsIcon {
          icon: confirmDialog.danger ? "alert-triangle" : "info-circle"
          size: Math.round(22 * Style.uiScaleRatio)
          color: confirmDialog.danger ? HydraColor.mError : HydraColor.mPrimary
        }

        NText {
          Layout.fillWidth: true
          text: confirmDialog.dialogTitle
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
        text: confirmDialog.dialogBody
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
          text: StudioText.t("Cancel", "Cancelar")
          outlined: true
          backgroundColor: HydraColor.mOnSurfaceVariant
          activeFocusOnTab: true
          onClicked: confirmDialog.dismiss()
        }

        NButton {
          text: confirmDialog.confirmLabel
          backgroundColor: confirmDialog.danger ? HydraColor.mError : HydraColor.mPrimary
          textColor: confirmDialog.danger ? HydraColor.mOnError : HydraColor.mOnPrimary
          activeFocusOnTab: true
          onClicked: confirmDialog.accept()
        }
      }
    }

    onOpened: cancelButton.forceActiveFocus()
  }
}
