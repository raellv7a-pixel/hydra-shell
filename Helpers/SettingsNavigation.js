.pragma library

function normalizeTabKey(tabName) {
  return String(tabName || "").toLowerCase().replace(/[-_]/g, "");
}

function resolveUmbrielRoute(tabId, subTabId, umbrielTabId, legacyPages) {
  const hasSubTab = subTabId !== null && subTabId !== undefined && subTabId >= 0;
  if (tabId !== umbrielTabId || !hasSubTab)
    return {
      "tab": tabId,
      "subTab": hasSubTab ? subTabId : -1
    };
  if (legacyPages && subTabId < legacyPages.length)
    return {
      "tab": legacyPages[subTabId],
      "subTab": -1
    };
  return {
    "tab": umbrielTabId,
    "subTab": -1
  };
}

function parseTabArg(tabArg, tabMap, defaultTab) {
  const parts = String(tabArg || "").split("/");
  const key = normalizeTabKey(parts[0]);
  const map = tabMap || {};
  const tabId = Object.prototype.hasOwnProperty.call(map, key) ? map[key] : defaultTab;
  let subTabId = -1;
  if (parts.length > 1) {
    const parsed = parseInt(parts[1], 10);
    if (!isNaN(parsed))
      subTabId = parsed;
  }
  return {
    tab: tabId,
    subTab: subTabId
  };
}

function findTabIndexById(tabs, tabId) {
  if (!tabs)
    return -1;
  for (let i = 0; i < tabs.length; ++i) {
    if (tabs[i] && tabs[i].id === tabId)
      return i;
  }
  return -1;
}

function findTabIndexByLabel(tabs, label) {
  if (!tabs)
    return -1;
  for (let i = 0; i < tabs.length; ++i) {
    if (tabs[i] && tabs[i].label === label)
      return i;
  }
  return -1;
}

function groupKeyForIndex(groups, index) {
  if (!groups || index < 0)
    return "";
  let availableIndex = 0;
  for (let i = 0; i < groups.length; ++i) {
    const group = groups[i];
    if (!group || group.available === false)
      continue;
    if (availableIndex === index)
      return group.key || "";
    availableIndex++;
  }
  return "";
}

function pendingTargetMatches(pendingTabId, pageTabId) {
  return pendingTabId !== -1 && pendingTabId !== null && pendingTabId !== undefined && pendingTabId === pageTabId;
}

function normalizeSearchText(text) {
  return String(text || "").toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/\s+/g, " ").trim();
}

function normalizePageName(text) {
  return normalizeSearchText(text).replace(/\s+/g, "");
}

function translationFunction(translate) {
  return typeof translate === "function" ? translate : function (key) {
    return key;
  };
}

function exactPageEntry(query, tabs, translate) {
  const normalized = normalizePageName(query);
  if (normalized === "" || !tabs)
    return null;
  const tr = translationFunction(translate);
  for (let i = 0; i < tabs.length; ++i) {
    const tab = tabs[i];
    if (!tab || tab.visible === false || !tab.label)
      continue;
    if (normalizePageName(tr(tab.label)) !== normalized)
      continue;
    return {
      "labelKey": tab.label,
      "descriptionKey": "",
      "widget": "",
      "tab": tab.id,
      "tabLabel": tab.label,
      "subTab": null,
      "subTabLabel": null,
      "group": "",
      "pageMatch": true
    };
  }
  return null;
}

function exactLabelEntry(query, entries, translate, isVisible) {
  const normalized = normalizePageName(query);
  if (normalized === "" || !entries)
    return null;
  const tr = translationFunction(translate);
  for (let i = 0; i < entries.length; ++i) {
    const entry = entries[i];
    if (!entry || entry.visible === false)
      continue;
    if (typeof isVisible === "function" && !isVisible(entry))
      continue;
    const label = entry.labelKey ? tr(entry.labelKey) : entry.label;
    if (normalizePageName(label) !== normalized)
      continue;
    return entry;
  }
  return null;
}

function prependExactPage(query, tabs, results, translate) {
  const page = exactPageEntry(query, tabs, translate);
  const list = results || [];
  if (!page)
    return list;
  const filtered = [];
  for (let i = 0; i < list.length; ++i) {
    const entry = list[i];
    if (entry && entry.pageMatch)
      continue;
    if (entry && entry.tabLabel === page.tabLabel && entry.labelKey === page.labelKey)
      continue;
    filtered.push(entry);
  }
  return [page].concat(filtered);
}

function sameSearchEntry(a, b) {
  if (a === b)
    return true;
  if (!a || !b)
    return false;
  return a.labelKey === b.labelKey && a.tabLabel === b.tabLabel && a.subTab === b.subTab;
}

function prependExactLabel(query, entries, results, translate, isVisible) {
  const exact = exactLabelEntry(query, entries, translate, isVisible);
  const list = results || [];
  if (!exact)
    return list;
  const filtered = [];
  for (let i = 0; i < list.length; ++i) {
    if (sameSearchEntry(list[i], exact))
      continue;
    filtered.push(list[i]);
  }
  return [exact].concat(filtered);
}

function prependExactMatches(query, tabs, entries, results, translate, isVisible) {
  const withLabel = prependExactLabel(query, entries, results, translate, isVisible);
  return prependExactPage(query, tabs, withLabel, translate);
}

function pagesFromEntries(entries, translate, isVisible) {
  const pages = [];
  const byLabel = {};
  if (!entries)
    return pages;
  for (let i = 0; i < entries.length; ++i) {
    const entry = entries[i];
    if (!entry || !entry.tabLabel)
      continue;
    let page = byLabel[entry.tabLabel];
    if (!page) {
      page = {
        "id": entry.tab,
        "label": entry.tabLabel,
        "section": entry.sectionLabel || "",
        "visible": false
      };
      byLabel[entry.tabLabel] = page;
      pages.push(page);
    }
    if (!page.section && entry.sectionLabel)
      page.section = entry.sectionLabel;
    if (!page.visible) {
      const visible = typeof isVisible === "function" ? isVisible(entry) : entry.visible !== false;
      if (visible)
        page.visible = true;
    }
  }
  return pages;
}

function searchResultPath(entry, tabs, translate) {
  if (!entry)
    return "";
  const tr = translationFunction(translate);
  let section = "";
  if (tabs) {
    for (let i = 0; i < tabs.length; ++i) {
      if (tabs[i] && tabs[i].label === entry.tabLabel) {
        section = tabs[i].section || "";
        break;
      }
    }
  }
  const parts = [];
  if (section)
    parts.push(tr(section));
  if (!entry.pageMatch) {
    parts.push(tr(entry.tabLabel));
    if (entry.subTabLabel)
      parts.push(tr(entry.subTabLabel));
  }
  return parts.join(" › ");
}
