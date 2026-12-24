pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root

  property string kind: "discover"
  property string action: ""
  property var actions: []
  property var ipc: ({})
  property string query: ""
  property string category: ""
  property string pendingKey: ""
  property string pendingArgument: ""
  property string selectedTarget: ""
  property string selectedMethod: ""
  property bool showTechnical: false
  property bool showOptional: false

  property string _lastEmittedAction: ""
  property string _lastEmittedMode: ""

  signal chosen(string action, string label, string mode)

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  spacing: Style.marginS

  readonly property var popularList: [
    {
      "mode": "umbriel",
      "action": "window-close"
    },
    {
      "mode": "umbriel",
      "action": "overview-toggle"
    },
    {
      "mode": "umbriel",
      "action": "workspace-next"
    },
    {
      "mode": "umbriel",
      "action": "workspace-previous"
    },
    {
      "mode": "umbriel",
      "action": "window-toggle-floating"
    },
    {
      "mode": "umbriel",
      "action": "window-toggle-maximize"
    },
    {
      "mode": "umbriel",
      "action": "window-focus-left"
    },
    {
      "mode": "umbriel",
      "action": "window-focus-right"
    },
    {
      "mode": "hydra",
      "action": "launcher toggle"
    },
    {
      "mode": "hydra",
      "action": "controlCenter toggle"
    },
    {
      "mode": "hydra",
      "action": "notifications toggleHistory"
    },
    {
      "mode": "hydra",
      "action": "windowSwitcher hold"
    },
    {
      "mode": "hydra",
      "action": "settings toggle"
    },
    {
      "mode": "hydra",
      "action": "lockScreen lock"
    }
  ]

  readonly property var umbrielEntries: {
    const list = [];
    for (const item of (root.actions || [])) {
      if (!item || !item.key)
        continue;
      const key = String(item.key);
      const fallback = String(item.name || "").trim() !== "" ? String(item.name) : root.humanize(key);
      const label = StudioText.actionName("umbriel", key, fallback);
      const categoryText = StudioText.category(item.category || "");
      list.push({
                  "type": "action",
                  "mode": "umbriel",
                  "action": key,
                  "key": key,
                  "label": label,
                  "category": categoryText,
                  "item": item,
                  "signature": String(item.signature || item.argument || ""),
                  "keywords": root.keywordText("umbriel", key, label, categoryText, item)
                });
    }
    return list;
  }
  readonly property var hydraEntries: {
    const list = [];
    const api = root.ipc || {};
    for (const target of Object.keys(api)) {
      const methods = api[target];
      if (!Array.isArray(methods))
        continue;
      for (const method of methods) {
        const actionText = String(target) + " " + String(method);
        const fallback = root.humanize(target) + " · " + root.humanize(method);
        const label = StudioText.actionName("hydra", actionText, fallback);
        const categoryText = StudioText.category("Hydra");
        list.push({
                    "type": "action",
                    "mode": "hydra",
                    "action": actionText,
                    "target": String(target),
                    "method": String(method),
                    "label": label,
                    "category": categoryText,
                    "item": null,
                    "signature": "",
                    "keywords": root.keywordText("hydra", actionText, label, categoryText, null)
                  });
      }
    }
    return list;
  }
  readonly property var applications: {
    const values = (typeof DesktopEntries !== "undefined" && DesktopEntries.applications ? DesktopEntries.applications.values : []) || [];
    return values.filter(app => app && app.id && !app.hidden && !app.noDisplay && /^[a-zA-Z0-9._+-]+(?:\.desktop)?$/.test(app.id)).sort((a, b) => String(a.name || "").localeCompare(String(b.name || "")));
  }
  readonly property var appEntries: {
    const result = [];
    const categoryText = StudioText.category("Aplicativos");
    for (const app of root.applications) {
      const name = String(app.name || app.id);
      result.push({
                    "type": "action",
                    "mode": "app",
                    "action": "gtk-launch " + app.id,
                    "appId": String(app.id),
                    "label": name,
                    "category": categoryText,
                    "app": app,
                    "signature": "",
                    "keywords": root.keywordText("app", "gtk-launch " + app.id, name, categoryText, app)
                  });
    }
    return result;
  }
  readonly property var baseEntries: {
    if (root.kind === "umbriel")
      return root.umbrielEntries;
    if (root.kind === "hydra")
      return root.hydraEntries;
    if (root.kind === "app")
      return root.appEntries;
    if (root.kind === "discover")
      return root.umbrielEntries.concat(root.hydraEntries, root.appEntries);
    return [];
  }
  readonly property var categories: {
    const values = [];
    for (const entry of root.baseEntries) {
      const value = entry.category;
      if (value !== "" && values.indexOf(value) === -1)
        values.push(value);
    }
    return values;
  }
  readonly property var categoryModel: [{
                                          "key": "",
                                          "name": StudioText.t("All categories", "Todas as categorias")
                                        }].concat(root.categories.map(value => ({
                                                                                   "key": value,
                                                                                   "name": value
                                                                                 })))
  readonly property var filteredActions: {
    const query = root.normalizeSearch(root.query);
    const tokens = query === "" ? [] : query.split(" ");
    const selectedCategory = root.category;
    const result = [];
    for (const entry of root.baseEntries) {
      if (selectedCategory !== "" && entry.category !== selectedCategory)
        continue;
      let matches = true;
      for (const token of tokens) {
        if (entry.keywords.indexOf(token) === -1) {
          matches = false;
          break;
        }
      }
      if (!matches)
        continue;
      result.push(entry);
    }
    return result;
  }
  readonly property var listModel: root.buildListModel()
  readonly property var pendingItem: {
    for (const item of (root.actions || [])) {
      if (item && item.key === root.pendingKey)
        return item;
    }
    return null;
  }
  readonly property string currentAppId: {
    const value = String(root.action || "");
    return value.indexOf("gtk-launch ") === 0 ? value.slice("gtk-launch ".length).trim() : "";
  }
  readonly property string validationError: {
    if (root.pendingItem !== null)
      return root.validateArgument(root.pendingItem, root.pendingArgument);
    return "";
  }
  readonly property string displayAction: {
    const text = String(root.action || "").trim();
    if (text === "")
      return StudioText.t("No action selected", "Nenhuma ação selecionada");
    if (text.indexOf("gtk-launch ") === 0) {
      const id = text.slice("gtk-launch ".length).trim();
      for (const app of root.applications) {
        if (app.id === id)
          return String(app.name || app.id);
      }
      return id !== "" ? id : text;
    }
    if (root.kind === "umbriel" || root.kind === "discover") {
      const key = text.split(/\s+/, 1)[0];
      for (const item of (root.actions || [])) {
        if (item && item.key === key) {
          const rest = text.slice(key.length).trim();
          const label = root.itemLabel(item);
          return label + (rest !== "" ? " · " + rest : "");
        }
      }
    }
    if (root.kind === "hydra" || root.kind === "discover") {
      const parts = text.split(/\s+/);
      if (parts.length >= 2) {
        const target = parts[0];
        const method = parts.slice(1).join(" ");
        const list = (root.ipc && root.ipc[target]) || [];
        if (list.indexOf(method) !== -1)
          return StudioText.actionName("hydra", text, root.humanize(target) + " · " + root.humanize(method));
      }
    }
    return text;
  }
  readonly property var pendingSpecs: root.pendingItem !== null ? root.argumentSpecs(root.pendingItem) : []
  readonly property var pendingOptions: {
    const values = [];
    for (const spec of root.pendingSpecs) {
      for (const option of spec.options) {
        if (values.indexOf(option) === -1)
          values.push(option);
      }
    }
    return values;
  }
  readonly property string pendingHint: root.pendingItem !== null ? root.argumentPlaceholder(root.pendingItem) : ""
  readonly property bool argumentRequired: root.pendingItem !== null && root.requiresArgument(root.pendingItem)
  readonly property bool hasDefinedArgument: String(root.pendingArgument || "").trim() !== ""
  readonly property bool hasParameterPanel: root.pendingItem !== null && (root.requiresArgument(root.pendingItem) || root.argumentHint(root.pendingItem) !== "")

  function humanize(value) {
    let text = String(value === undefined || value === null ? "" : value).trim();
    if (text === "")
      return "";
    text = text.replace(/[_-]+/g, " ").replace(/([a-z0-9])([A-Z])/g, "$1 $2").replace(/\s+/g, " ").trim();
    return text.charAt(0).toUpperCase() + text.slice(1);
  }

  function normalizeSearch(value) {
    let text = String(value === undefined || value === null ? "" : value).toLowerCase();
    if (typeof text.normalize === "function") {
      try {
        text = text.normalize("NFD").replace(/[\u0300-\u036f]/g, "");
      } catch (error) {
      }
    }
    return text.replace(/\s+/g, " ").trim();
  }

  function keywordText(mode, actionText, label, categoryText, item) {
    const parts = [label, actionText, categoryText, mode];
    if (item) {
      parts.push(String(item.name || ""), String(item.key || ""), String(item.id || ""), String(item.signature || ""), String(item.argument || ""), String(item.comment || ""));
    }
    if (mode === "umbriel" || mode === "hydra") {
      const extra = StudioText.keywords(mode, actionText);
      if (Array.isArray(extra))
        parts.push(extra.join(" "));
      else if (extra !== undefined && extra !== null)
        parts.push(String(extra));
      const english = StudioText.actionName(mode, actionText, "");
      if (english !== "")
        parts.push(String(english));
    }
    return root.normalizeSearch(parts.join(" "));
  }

  function popularRank(entry) {
    for (let i = 0; i < root.popularList.length; i++) {
      const item = root.popularList[i];
      if (item.mode === entry.mode && item.action === entry.action)
        return i;
    }
    return -1;
  }

  function buildListModel() {
    const entries = root.filteredActions;
    const result = [];
    if (root.kind !== "discover") {
      for (const entry of entries)
        result.push(entry);
      return result;
    }
    if (root.query.trim() === "") {
      const popular = [];
      const rest = [];
      for (const entry of entries) {
        if (root.popularRank(entry) >= 0)
          popular.push(entry);
        else
          rest.push(entry);
      }
      popular.sort((a, b) => root.popularRank(a) - root.popularRank(b));
      if (popular.length > 0) {
        result.push({
                      "type": "header",
                      "label": StudioText.t("Popular", "Populares")
                    });
        for (const entry of popular)
          result.push(entry);
      }
      root.appendGroup(result, rest, "umbriel", StudioText.t("Windows and system", "Janelas e sistema"));
      root.appendGroup(result, rest, "hydra", StudioText.t("Hydra functions", "Funções da Hydra"));
      root.appendGroup(result, rest, "app", StudioText.t("Applications", "Aplicativos"));
      return result;
    }
    root.appendGroup(result, entries, "umbriel", StudioText.t("Windows and system", "Janelas e sistema"));
    root.appendGroup(result, entries, "hydra", StudioText.t("Hydra functions", "Funções da Hydra"));
    root.appendGroup(result, entries, "app", StudioText.t("Applications", "Aplicativos"));
    return result;
  }

  function appendGroup(result, entries, mode, title) {
    let count = 0;
    for (const entry of entries) {
      if (entry.mode === mode)
        count++;
    }
    if (count === 0)
      return;
    result.push({
                  "type": "header",
                  "label": title
                });
    for (const entry of entries) {
      if (entry.mode === mode)
        result.push(entry);
    }
  }

  function itemLabel(item) {
    if (!item)
      return "";
    const key = String(item.key || "");
    const fallback = String(item.name || "").trim() !== "" ? String(item.name) : root.humanize(key);
    return StudioText.actionName("umbriel", key, fallback);
  }

  function firstSelectableIndex() {
    const model = root.listModel;
    for (let i = 0; i < model.length; i++) {
      if (model[i] && model[i].type === "action")
        return i;
    }
    return -1;
  }

  function moveCurrent(delta) {
    const model = root.listModel;
    if (model.length === 0)
      return;
    let index = list.currentIndex;
    if (index < 0 || index >= model.length || model[index].type !== "action")
      index = delta > 0 ? -1 : model.length;
    let next = index + delta;
    while (next >= 0 && next < model.length && model[next].type !== "action")
      next += delta;
    if (next < 0 || next >= model.length || model[next].type !== "action")
      return;
    list.currentIndex = next;
    list.positionViewAtIndex(next, ListView.Contain);
  }

  function ensureCurrent() {
    const model = root.listModel;
    if (list.currentIndex >= 0 && list.currentIndex < model.length && model[list.currentIndex].type === "action")
      return;
    list.currentIndex = root.firstSelectableIndex();
  }

  function activateCurrent() {
    root.ensureCurrent();
    const model = root.listModel;
    if (list.currentIndex >= 0 && list.currentIndex < model.length && model[list.currentIndex].type === "action")
      root.chooseEntry(model[list.currentIndex]);
  }

  function isEntrySelected(entry) {
    if (!entry || entry.type !== "action")
      return false;
    if (entry.mode === "umbriel")
      return root.pendingKey === entry.key;
    if (entry.mode === "hydra")
      return root.selectedTarget === entry.target && root.selectedMethod === entry.method;
    if (entry.mode === "app")
      return root.currentAppId === entry.appId;
    return false;
  }

  function cleanPlaceholderText(value) {
    return String(value === undefined || value === null ? "" : value).replace(/[\u200b-\u200d\ufeff]/g, "").trim();
  }

  function argumentHint(item) {
    if (!item)
      return "";
    const signature = root.cleanPlaceholderText(item.signature);
    if (signature !== "" && !/^[<\[]/.test(signature)) {
      const index = signature.search(/\s/);
      if (index !== -1)
        return signature.slice(index).trim();
      return root.cleanPlaceholderText(item.argument);
    }
    return signature !== "" ? signature : root.cleanPlaceholderText(item.argument);
  }

  function splitSignatureAlternatives(text) {
    const parts = [];
    let depth = 0;
    let angle = false;
    let start = 0;
    for (let i = 0; i < text.length; i++) {
      const ch = text.charAt(i);
      if (ch === "<") {
        angle = true;
      } else if (ch === ">") {
        angle = false;
      } else if (!angle) {
        if (ch === "[")
          depth++;
        else if (ch === "]")
          depth = Math.max(0, depth - 1);
        else if (ch === "|" && depth === 0) {
          parts.push(text.slice(start, i).trim());
          start = i + 1;
        }
      }
    }
    parts.push(text.slice(start).trim());
    return parts.filter(part => part !== "");
  }

  function parseSignatureSequence(text, insideAngle, bareTokens) {
    const nodes = [];
    let i = 0;
    while (i < text.length) {
      const ch = text.charAt(i);
      if (/\s/.test(ch)) {
        i++;
        continue;
      }
      if (ch === "[") {
        let depth = 1;
        let j = i + 1;
        while (j < text.length && depth > 0) {
          const current = text.charAt(j);
          if (current === "[")
            depth++;
          else if (current === "]")
            depth--;
          j++;
        }
        const inner = text.slice(i + 1, Math.max(i + 1, j - 1));
        nodes.push({
                     "type": "optional",
                     "alternatives": root.parseSignatureAlternatives(inner, false, insideAngle || bareTokens)
                   });
        i = j;
        continue;
      }
      if (ch === "<") {
        const j = text.indexOf(">", i + 1);
        if (j === -1) {
          nodes.push({"type": "literal", "value": text.slice(i + 1)});
          break;
        }
        const inner = root.cleanPlaceholderText(text.slice(i + 1, j));
        if (/^[^\s|\[\]<>]+$/.test(inner)) {
          if (/\.\.\.$/.test(inner))
            nodes.push({"type": "repeat", "min": 1, "name": inner.slice(0, -3)});
          else
            nodes.push({"type": "token", "name": inner});
        } else {
          nodes.push({
                       "type": "group",
                       "alternatives": root.parseSignatureAlternatives(inner, true, false)
                     });
        }
        i = j + 1;
        continue;
      }
      if (ch === "]" || ch === "|" || ch === ">") {
        i++;
        continue;
      }
      let j = i;
      while (j < text.length && !/[\s\[\]|<>]/.test(text.charAt(j)))
        j++;
      const word = text.slice(i, j);
      if (word === "...") {
        for (const existing of nodes) {
          if (existing.type === "token")
            existing.optional = true;
        }
        nodes.push({"type": "repeat", "min": 0});
      } else if (bareTokens) {
        nodes.push({"type": "token", "name": word});
      } else {
        nodes.push({"type": "literal", "value": word});
      }
      i = j;
    }
    return nodes;
  }

  function parseSignatureAlternatives(text, insideAngle, bareTokens) {
    const alternatives = [];
    const parts = root.splitSignatureAlternatives(String(text || ""));
    for (const part of parts) {
      const sequence = root.parseSignatureSequence(part, insideAngle, bareTokens);
      if (sequence.length > 0)
        alternatives.push(sequence);
    }
    return alternatives;
  }

  function matchSignatureToken(node, token) {
    const text = String(token || "");
    if (node.type === "literal")
      return text.toLowerCase() === String(node.value || "").toLowerCase();
    const name = String(node.name || "").toLowerCase();
    if (name === "1-64") {
      if (!/^\d+$/.test(text))
        return false;
      const number = Number(text);
      return number >= 1 && number <= 64;
    }
    if (name === "index")
      return /^\d+$/.test(text);
    if (["delta", "delta-x", "delta-y", "x", "y", "fraction", "nits"].indexOf(name) !== -1)
      return /^[-+]?(?:\d+(?:\.\d+)?|\.\d+)%?$/.test(text);
    return text !== "";
  }

  function matchSignatureNode(node, tokens, position) {
    if (node.type === "literal" || node.type === "token") {
      if (position < tokens.length && root.matchSignatureToken(node, tokens[position])) {
        if (node.optional)
          return [position, position + 1];
        return [position + 1];
      }
      return node.optional ? [position] : [];
    }
    if (node.type === "repeat") {
      const start = node.min === 0 ? position : position + 1;
      const ends = [];
      for (let end = start; end <= tokens.length; end++)
        ends.push(end);
      return ends;
    }
    if (node.type === "optional") {
      const ends = [position];
      const matched = root.matchSignatureAlternatives(node.alternatives, tokens, position);
      for (const end of matched) {
        if (ends.indexOf(end) === -1)
          ends.push(end);
      }
      return ends;
    }
    if (node.type === "group")
      return root.matchSignatureAlternatives(node.alternatives, tokens, position);
    return [];
  }

  function matchSignatureSequence(sequence, tokens, position) {
    let current = [position];
    for (const node of sequence) {
      const next = [];
      for (const pos of current) {
        const nodeEnds = root.matchSignatureNode(node, tokens, pos);
        for (const end of nodeEnds) {
          if (next.indexOf(end) === -1)
            next.push(end);
        }
      }
      current = next;
      if (current.length === 0)
        break;
    }
    return current;
  }

  function matchSignatureAlternatives(alternatives, tokens, position) {
    const ends = [];
    for (const sequence of alternatives) {
      const sequenceEnds = root.matchSignatureSequence(sequence, tokens, position);
      for (const end of sequenceEnds) {
        if (ends.indexOf(end) === -1)
          ends.push(end);
      }
    }
    return ends;
  }

  function collectSignatureNode(node, optional, info) {
    if (!node)
      return;
    if (node.type === "optional") {
      root.collectSignatureAlternatives(node.alternatives, true, info);
      return;
    }
    if (node.type === "group") {
      const options = [];
      for (const sequence of node.alternatives) {
        if (sequence.length > 0 && sequence[0].type === "literal") {
          const value = String(sequence[0].value || "");
          if (value !== "" && options.indexOf(value) === -1)
            options.push(value);
        }
      }
      if (options.length > 0) {
        info.specs.push({"optional": !!optional, "options": options, "name": ""});
        for (const option of options) {
          if (info.options.indexOf(option) === -1)
            info.options.push(option);
        }
        if (!optional)
          info.hasRequired = true;
      }
      root.collectSignatureAlternatives(node.alternatives, optional, info);
      return;
    }
    if (node.type === "token") {
      const name = String(node.name || "");
      info.tokens.push({"name": name, "optional": !!optional});
      info.specs.push({"optional": !!optional, "options": [], "name": name});
      if (!optional)
        info.hasRequired = true;
      return;
    }
    if (node.type === "repeat") {
      if (node.name)
        info.tokens.push({"name": String(node.name), "optional": !!optional, "repeat": true});
      if (node.min > 0 && !optional)
        info.hasRequired = true;
      return;
    }
    if (node.type === "literal" && !optional)
      info.hasRequired = true;
  }

  function collectSignatureAlternatives(alternatives, optional, info) {
    for (const sequence of alternatives) {
      for (const node of sequence)
        root.collectSignatureNode(node, optional, info);
    }
  }

  function collectArgumentInfo(item) {
    const info = {
      "specs": [],
      "options": [],
      "tokens": [],
      "hasRequired": false,
      "hasHint": false
    };
    const hint = root.argumentHint(item);
    if (hint === "")
      return info;
    info.hasHint = true;
    const alternatives = root.parseSignatureAlternatives(hint, false, false);
    root.collectSignatureAlternatives(alternatives, false, info);
    return info;
  }

  function argumentSpecs(item) {
    return root.collectArgumentInfo(item).specs;
  }

  function requiresArgument(item) {
    if (!item)
      return false;
    if (item.required !== undefined && item.required !== null)
      return item.required === true || item.required === 1 || item.required === "true" || item.required === "1";
    return root.collectArgumentInfo(item).hasRequired;
  }

  function matchesOptions(value, options) {
    const text = String(value || "").trim().toLowerCase();
    for (const option of options) {
      if (String(option).trim().toLowerCase() === text)
        return true;
    }
    return false;
  }

  function acceptedValues(options) {
    return StudioText.t("Use one of the accepted values: ", "Use um dos valores aceitos: ") + options.join(", ");
  }

  function validateArgument(item, value) {
    const text = String(value === undefined || value === null ? "" : value).trim();
    if (/[\u0000-\u001f\u007f]/.test(text))
      return StudioText.t("The argument contains invalid characters.", "O argumento contém caracteres inválidos.");
    if (!item)
      return "";
    const required = root.requiresArgument(item);
    if (text === "")
      return required ? StudioText.t("Fill in the value to continue.", "Preencha o valor para continuar.") : "";
    const hint = root.argumentHint(item);
    if (hint === "")
      return "";
    const tokens = text.split(/\s+/).filter(token => token !== "");
    const alternatives = root.parseSignatureAlternatives(hint, false, false);
    if (root.matchSignatureAlternatives(alternatives, tokens, 0).indexOf(tokens.length) !== -1)
      return "";
    const info = root.collectArgumentInfo(item);
    if (info.options.length > 0 && !root.matchesOptions(tokens[0], info.options))
      return root.acceptedValues(info.options);
    if (info.tokens.length > 0 && String(info.tokens[0].name || "") === "1-64" && tokens.length === 1)
      return StudioText.t("Use a whole number from 1 to 64.", "Use um número inteiro de 1 a 64.");
    if (String(item.key || "") === "workspace-switch")
      return StudioText.t("Enter a workspace name without spaces, or --index followed by a number from 1 to 64 (for example, --index 3).", "Digite o nome da área de trabalho sem espaços, ou --index seguido de um número de 1 a 64 (por exemplo, --index 3).");
    return StudioText.t("Check the format and try again. Use the examples shown in the field hint.", "Confira o formato e tente novamente. Use os exemplos mostrados na dica do campo.");
  }

  function argumentPlaceholder(item) {
    if (!item)
      return "";
    const key = String(item.key || "").trim();
    const info = root.collectArgumentInfo(item);
    if (info.options.length > 0) {
      if (key === "window-set-region")
        return StudioText.t("Screen region", "Região da tela");
      if (key === "column-set-display")
        return StudioText.t("Display mode", "Modo de exibição");
      return StudioText.t("Layout mode", "Modo de organização");
    }
    if (root.argumentHint(item).indexOf("cmd...") !== -1)
      return StudioText.t("Command", "Comando");
    if (key === "window-move-by")
      return StudioText.t("X and Y offset", "Deslocamento X e Y");
    if (key === "window-move-to")
      return StudioText.t("Position, X and Y", "Posição, X e Y");
    if (key === "workspace-move-to-output")
      return StudioText.t("Destination output", "Monitor de destino");
    if (key === "column-focus-tab")
      return StudioText.t("Tab position", "Posição da aba");
    if (key === "submap")
      return StudioText.t("Layer name", "Nome da camada");
    const names = [];
    for (const token of info.tokens) {
      const name = String(token.name || "");
      if (name !== "" && name.indexOf("mode") !== 0 && names.indexOf(name) === -1)
        names.push(name);
    }
    const primary = names.length > 0 ? names[0] : "";
    if ((key.indexOf("workspace-") === 0 || key.indexOf("-workspace") !== -1) && primary === "name")
      return StudioText.t("Workspace name", "Nome da área de trabalho");
    if (key.indexOf("effect-") === 0 && primary === "pool") {
      if (key.indexOf("effect-border-") === 0)
        return StudioText.t("Border pool name", "Nome do conjunto de bordas");
      if (key.indexOf("effect-cursor-") === 0)
        return StudioText.t("Cursor pool name", "Nome do conjunto de cursores");
      if (key.indexOf("effect-screen-") === 0)
        return StudioText.t("Screen pool name", "Nome do conjunto de telas");
      if (key.indexOf("effect-window-") === 0)
        return StudioText.t("Window pool name", "Nome do conjunto de janelas");
      return StudioText.t("Pool name", "Nome do conjunto");
    }
    if (key.indexOf("effect-") === 0 && primary === "name") {
      if (key.indexOf("effect-border-") === 0)
        return StudioText.t("Border name", "Nome da borda");
      if (key.indexOf("effect-cursor-") === 0)
        return StudioText.t("Cursor name", "Nome do cursor");
      if (key.indexOf("effect-screen-") === 0)
        return StudioText.t("Screen name", "Nome da tela");
      if (key.indexOf("effect-window-") === 0)
        return StudioText.t("Window name", "Nome da janela");
      return StudioText.t("Effect name", "Nome do efeito");
    }
    if (primary === "window-id")
      return info.hasRequired ? StudioText.t("Window", "Janela") : StudioText.t("Focused window", "Janela em foco");
    if (primary === "destination")
      return StudioText.t("Destination output", "Monitor de destino");
    if (primary === "scratchpad")
      return StudioText.t("Scratchpad name", "Nome da área de rascunho");
    if (primary === "output")
      return StudioText.t("Output", "Saída");
    if (primary === "anchor")
      return StudioText.t("Anchor position", "Posição de ancoragem");
    if (primary === "1-64")
      return StudioText.t("Number from 1 to 64", "Número de 1 a 64");
    if (primary === "index")
      return StudioText.t("Position", "Posição");
    if (primary === "fraction")
      return StudioText.t("Proportion", "Proporção");
    if (primary === "nits")
      return StudioText.t("Brightness (nits)", "Brilho (nits)");
    if (primary === "delta" || primary === "delta-x" || primary === "delta-y")
      return StudioText.t("Offset", "Deslocamento");
    if (primary === "x" || primary === "y")
      return StudioText.t("Coordinates", "Coordenadas");
    if (primary === "name")
      return StudioText.t("Name", "Nome");
    if (primary === "pool")
      return StudioText.t("Pool name", "Nome do conjunto");
    if (primary === "cmd")
      return StudioText.t("Command", "Comando");
    if (key === "overview-open" || key === "overview-toggle")
      return StudioText.t("spread", "spread");
    if (key === "session-quit")
      return StudioText.t("skip-confirmation", "skip-confirmation");
    return "";
  }

  function argumentDescription(item) {
    if (!item)
      return "";
    if (root.requiresArgument(item))
      return StudioText.t("Fill in the required value. It is applied automatically as you type.", "Preencha o valor obrigatório. Ele é aplicado automaticamente enquanto você digita.");
    const key = String(item.key || "");
    if (key === "overview-open" || key === "overview-toggle")
      return StudioText.t("Optional. Leave empty for the default; enter spread for the window spread.", "Opcional. Deixe vazio para o padrão; preencha com spread para as janelas espalhadas.");
    if (key === "session-quit")
      return StudioText.t("Optional. Leave empty to confirm before quitting; enter skip-confirmation to quit directly.", "Opcional. Deixe vazio para confirmar antes de sair; preencha com skip-confirmation para sair direto.");
    if (root.argumentHint(item).indexOf("window-id") !== -1)
      return StudioText.t("Optional. Leave empty to use the window in focus.", "Opcional. Deixe vazio para usar a janela em foco.");
    return StudioText.t("Optional. Leave empty to use the default behavior.", "Opcional. Deixe vazio para usar o comportamento padrão.");
  }

  function emitChosen(actionText, label, mode, force) {
    const value = String(actionText === undefined || actionText === null ? "" : actionText);
    if (!force && root._lastEmittedAction === value && root._lastEmittedMode === mode)
      return;
    root._lastEmittedAction = value;
    root._lastEmittedMode = mode;
    root.chosen(value, String(label || ""), mode);
  }

  function syncFromAction(force) {
    const text = String(root.action || "").trim();
    if (!force && text === root._lastEmittedAction)
      return;
    root.pendingKey = "";
    root.pendingArgument = "";
    root.selectedTarget = "";
    root.selectedMethod = "";
    root.showTechnical = false;
    root.showOptional = false;
    if (text !== "") {
      const detectUmbriel = () => {
        const key = text.split(/\s+/, 1)[0];
        for (const item of (root.actions || [])) {
          if (item && item.key === key) {
            root.pendingKey = key;
            root.pendingArgument = text.slice(key.length).trim();
            return true;
          }
        }
        return false;
      };
      const detectHydra = () => {
        const parts = text.split(/\s+/);
        if (parts.length < 2)
          return false;
        const target = parts[0];
        const method = parts.slice(1).join(" ");
        const list = (root.ipc && root.ipc[target]) || [];
        if (list.indexOf(method) === -1)
          return false;
        root.selectedTarget = target;
        root.selectedMethod = method;
        return true;
      };
      if (root.kind === "umbriel") {
        detectUmbriel();
      } else if (root.kind === "hydra") {
        detectHydra();
      } else if (root.kind === "discover") {
        if (text.indexOf("gtk-launch ") !== 0 && !detectUmbriel())
          detectHydra();
      }
    }
    root._lastEmittedAction = text;
    root._lastEmittedMode = root.kind === "discover" ? root.detectedMode(text) : root.kind;
  }

  function detectedMode(text) {
    if (String(text || "").indexOf("gtk-launch ") === 0)
      return "app";
    const key = String(text || "").split(/\s+/, 1)[0];
    for (const item of (root.actions || [])) {
      if (item && item.key === key)
        return "umbriel";
    }
    const parts = String(text || "").split(/\s+/);
    if (parts.length >= 2) {
      const target = parts[0];
      const method = parts.slice(1).join(" ");
      const list = (root.ipc && root.ipc[target]) || [];
      if (list.indexOf(method) !== -1)
        return "hydra";
    }
    return "command";
  }

  function chooseAction(item) {
    if (!item || !item.key)
      return;
    const key = String(item.key);
    const switching = root.pendingKey !== key;
    root.pendingKey = key;
    if (switching) {
      root.pendingArgument = "";
      root.showTechnical = false;
      root.showOptional = false;
    }
    root.selectedTarget = "";
    root.selectedMethod = "";
    const hint = root.argumentHint(item);
    const label = root.itemLabel(item);
    if (hint === "") {
      root.pendingArgument = "";
      const emptyError = root.validateArgument(item, "");
      if (emptyError !== "") {
        root.emitChosen("", "", "umbriel", true);
        return;
      }
      root.emitChosen(key, label, "umbriel");
      return;
    }
    const value = String(root.pendingArgument || "").trim();
    const error = root.validateArgument(item, value);
    if (error !== "") {
      root.emitChosen("", "", "umbriel", true);
      if (root.requiresArgument(item)) {
        Qt.callLater(() => {
          if (argumentInput.visible)
            argumentInput.inputItem.forceActiveFocus(Qt.TabFocusReason);
        });
      }
      return;
    }
    root.emitChosen(key + (value !== "" ? " " + value : ""), label, "umbriel");
  }

  function updateArgument(value) {
    const text = String(value === undefined || value === null ? "" : value);
    if (root.pendingArgument === text)
      return;
    root.pendingArgument = text;
    const item = root.pendingItem;
    if (!item)
      return;
    if (!root.requiresArgument(item))
      root.showOptional = true;
    const error = root.validateArgument(item, text);
    if (error !== "") {
      root.emitChosen("", "", "umbriel");
      return;
    }
    const trimmed = text.trim();
    root.emitChosen(String(item.key) + (trimmed !== "" ? " " + trimmed : ""), root.itemLabel(item), "umbriel");
  }

  function applyArgument() {
    root.updateArgument(root.pendingArgument);
  }

  function chooseHydra(target, method) {
    const targetText = String(target || "");
    const methodText = String(method || "");
    if (targetText === "" || methodText === "")
      return;
    root.pendingKey = "";
    root.pendingArgument = "";
    root.showTechnical = false;
    root.showOptional = false;
    root.selectedTarget = targetText;
    root.selectedMethod = methodText;
    const actionText = targetText + " " + methodText;
    const label = StudioText.actionName("hydra", actionText, root.humanize(targetText) + " · " + root.humanize(methodText));
    root.emitChosen(actionText, label, "hydra");
  }

  function chooseApp(app) {
    if (!app || !app.id)
      return;
    root.pendingKey = "";
    root.pendingArgument = "";
    root.showTechnical = false;
    root.showOptional = false;
    root.selectedTarget = "";
    root.selectedMethod = "";
    const label = String(app.name || app.id).trim();
    root.emitChosen("gtk-launch " + String(app.id), label !== "" ? label : String(app.id), "app");
  }

  function chooseEntry(entry) {
    if (!entry || entry.type !== "action")
      return;
    if (entry.mode === "umbriel")
      root.chooseAction(entry.item);
    else if (entry.mode === "hydra")
      root.chooseHydra(entry.target, entry.method);
    else if (entry.mode === "app")
      root.chooseApp(entry.app);
  }

  onActionChanged: root.syncFromAction(false)
  onKindChanged: {
    root.syncFromAction(true);
    if (root.category !== "" && root.categories.indexOf(root.category) === -1)
      root.category = "";
  }
  Component.onCompleted: {
    root.syncFromAction(true);
    if (root.kind === "command")
      commandInput.text = root.action;
  }

  // Current selection summary
  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.kind !== "command" && !root.hasParameterPanel && String(root.action || "").trim() !== ""
    text: StudioText.t("Current selection: ", "Seleção atual: ") + root.displayAction
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  // Single search field for every discoverable action
  NTextInput {
    Layout.fillWidth: true
    visible: root.kind !== "command"
    label: StudioText.t("Search actions", "Buscar ações")
    description: StudioText.t("Type a name, category, application or shortcut to filter the list.", "Digite um nome, categoria, aplicativo ou atalho para filtrar a lista.")
    placeholderText: StudioText.t("e.g. close window, browser, volume…", "ex.: fechar janela, navegador, volume…")
    text: root.query
    onTextChanged: if (root.query !== text)
                     root.query = text
  }

  NComboBox {
    Layout.fillWidth: true
    visible: root.kind !== "command" && root.categories.length > 1
    label: StudioText.t("Category", "Categoria")
    model: root.categoryModel
    currentKey: root.category
    onSelected: key => root.category = key
  }

  // Contextual parameters and human instructions, shown above the list
  ColumnLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.hasParameterPanel
    spacing: Style.marginXS

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: root.pendingItem ? root.itemLabel(root.pendingItem) : ""
      color: HydraColor.mOnSurface
      pointSize: Style.fontSizeM
      font.weight: Style.fontWeightMedium
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: root.argumentDescription(root.pendingItem)
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      visible: root.pendingOptions.length > 0
      text: StudioText.t("Accepted values: ", "Valores aceitos: ") + root.pendingOptions.join(", ")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NCheckbox {
      Layout.fillWidth: true
      visible: root.hasParameterPanel && !root.argumentRequired
      label: StudioText.t("Set optional argument", "Definir argumento opcional")
      checked: root.showOptional || root.hasDefinedArgument
      onToggled: checked => root.showOptional = checked || root.hasDefinedArgument
    }

    NTextInput {
      id: argumentInput
      Layout.fillWidth: true
      visible: root.hasParameterPanel && (root.argumentRequired || root.showOptional || root.hasDefinedArgument)
      label: root.argumentRequired ? StudioText.t("Value (required)", "Valor (obrigatório)") : StudioText.t("Value (optional)", "Valor (opcional)")
      placeholderText: root.pendingHint
      text: root.pendingArgument
      onTextChanged: if (root.pendingArgument !== text)
                       root.updateArgument(text)
      onAccepted: root.applyArgument()
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      visible: root.validationError !== ""
      text: root.validationError
      color: HydraColor.mError
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NCheckbox {
      Layout.fillWidth: true
      visible: root.pendingItem !== null && String(root.pendingItem.signature || root.pendingItem.argument || "") !== ""
      label: StudioText.t("Show technical details", "Mostrar detalhes técnicos")
      checked: root.showTechnical
      onToggled: checked => root.showTechnical = checked
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      visible: root.showTechnical && root.pendingItem !== null
      text: StudioText.t("Original signature: ", "Assinatura original: ") + String(root.pendingItem ? root.pendingItem.signature || root.pendingItem.argument || root.pendingItem.key || "" : "")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }

  // Scrollable, height-limited result list
  ListView {
    id: list
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    Layout.preferredHeight: Math.min(contentHeight, Math.round(260 * Style.uiScaleRatio))
    visible: root.listModel.length > 0
    clip: true
    model: root.listModel
    spacing: Style.marginXS
    boundsBehavior: Flickable.StopAtBounds
    flickableDirection: Flickable.VerticalFlick
    activeFocusOnTab: true
    keyNavigationWraps: false
    onActiveFocusChanged: if (activeFocus)
                             root.ensureCurrent()
    Keys.onUpPressed: root.moveCurrent(-1)
    Keys.onDownPressed: root.moveCurrent(1)
    Keys.onReturnPressed: root.activateCurrent()
    Keys.onEnterPressed: root.activateCurrent()
    Keys.onSpacePressed: root.activateCurrent()

    delegate: Item {
      id: rowItem
      required property var modelData
      required property int index

      width: ListView.view ? ListView.view.width : 0
      height: modelData.type === "header" ? headerText.implicitHeight + Style.marginS * 2 : card.implicitHeight + Style.marginXS

      NText {
        id: headerText
        visible: rowItem.modelData.type === "header"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: Style.marginXS
        anchors.topMargin: Style.marginS
        text: String(rowItem.modelData.label || "")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        font.weight: Style.fontWeightSemiBold
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Rectangle {
        id: card
        visible: rowItem.modelData.type === "action"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        implicitHeight: contentColumn.implicitHeight + Style.marginS * 2
        radius: Style.radiusM
        color: {
          const selected = root.isEntrySelected(rowItem.modelData);
          const active = list.activeFocus && list.currentIndex === rowItem.index;
          return (selected || active || actionHover.containsMouse) ? HydraColor.mSecondaryContainer : HydraColor.mSurfaceContainerHigh;
        }
        border.color: {
          const selected = root.isEntrySelected(rowItem.modelData);
          const active = list.activeFocus && list.currentIndex === rowItem.index;
          return (selected || active) ? HydraColor.mPrimary : "transparent";
        }
        border.width: (root.isEntrySelected(rowItem.modelData) || (list.activeFocus && list.currentIndex === rowItem.index)) ? Style.borderS : 0
        Accessible.role: Accessible.Button
        Accessible.name: String(rowItem.modelData.label || "")

        ColumnLayout {
          id: contentColumn
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.margins: Style.marginS
          spacing: Style.marginXS

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: String(rowItem.modelData.label || "")
            color: (root.isEntrySelected(rowItem.modelData) || (list.activeFocus && list.currentIndex === rowItem.index) || actionHover.containsMouse) ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurface
            pointSize: Style.fontSizeM
            font.weight: Style.fontWeightMedium
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            visible: String(rowItem.modelData.category || "") !== ""
            text: String(rowItem.modelData.category || "")
            color: (root.isEntrySelected(rowItem.modelData) || (list.activeFocus && list.currentIndex === rowItem.index) || actionHover.containsMouse) ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }
        }

        MouseArea {
          id: actionHover
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            list.currentIndex = rowItem.index;
            list.forceActiveFocus(Qt.MouseFocusReason);
            root.chooseEntry(rowItem.modelData);
          }
        }
      }
    }
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.kind !== "command" && root.listModel.length === 0
    text: root.kind === "discover" && String(root.query || "").trim() === ""
          ? StudioText.t("No actions are available.", "Nenhuma ação está disponível.")
          : StudioText.t("No actions match this search.", "Nenhuma ação corresponde a esta busca.")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  // Manual command or script
  ColumnLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.kind === "command"
    spacing: Style.marginS

    NTextInput {
      id: commandInput
      Layout.fillWidth: true
      label: StudioText.t("Command or script", "Comando ou script")
      description: StudioText.t("Executed directly, for example a binary path or a script.", "Executado diretamente, por exemplo um caminho de binário ou um script.")
      placeholderText: StudioText.t("e.g. kitty --single-instance", "ex.: kitty --single-instance")
      onTextChanged: {
        if (root.kind !== "command" || commandInput.text === root.action)
          return;
        root.emitChosen(commandInput.text, "", "command");
      }
    }
  }

  Connections {
    target: root
    function onActionChanged() {
      if (root.kind === "command" && commandInput.text !== root.action)
        commandInput.text = root.action;
    }
    function onKindChanged() {
      if (root.kind === "command" && commandInput.text !== root.action)
        commandInput.text = root.action;
    }
  }
}
