import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons

Item {
  id: root
  required property var provider
  property bool isOpen: false
  property var documents: []
  readonly property var visibleApps: provider.entries.filter(app => !provider.isAppHidden(app))
  readonly property var pinned: (Settings.data.appLauncher.pinnedApps || []).map(id => appForAppId(id)).filter(Boolean).map(app => provider.createResultEntry(app))
  readonly property var recentApps: {
    const apps = visibleApps;
    return (ShellState.data.launcherRecentApps || []).map(record => {
      const app = apps.find(value => provider.getAppKey(value) === record.appId);
      return app ? Object.assign(provider.createResultEntry(app), { lastOpenedAt: record.lastOpenedAt }) : null;
    }).filter(Boolean);
  }
  readonly property var recentItems: documents.filter(entry => entry.modifiedAt > ShellState.data.recentDocumentsClearedAt)
  readonly property var smartDefinitions: [
    { id: "tools", icon: "tool", categories: ["System", "Utility", "Settings", "PackageManager"] },
    { id: "productivity", icon: "file-text", categories: ["Office", "TextEditor", "WordProcessor", "Spreadsheet", "Presentation", "ProjectManagement"] },
    { id: "creativity", icon: "palette", categories: ["Graphics", "2DGraphics", "3DGraphics", "Photography", "Publishing"] },
    { id: "games", icon: "device-gamepad", categories: ["Game", "Emulator", "ActionGame", "AdventureGame", "ArcadeGame", "BoardGame", "BlocksGame", "CardGame", "KidsGame", "LogicGame", "RolePlaying", "Simulation", "SportsGame", "StrategyGame"] },
    { id: "social", icon: "users", categories: ["Chat", "InstantMessaging", "Email", "IRCClient", "Telephony", "VideoConference"] },
    { id: "media", icon: "music", categories: ["AudioVideo", "Audio", "Video", "Music", "Player", "Recorder", "AudioVideoEditing"] }
  ]
  readonly property var folders: {
    const apps = visibleApps;
    // Read the usage map here so all folder previews follow changes reactively.
    const usage = ShellState.data.launcherUsage;
    const smart = smartDefinitions.map(definition => {
      const members = apps.filter(app => provider.getAppCategories(app).some(category => definition.categories.includes(category)));
      return { id: definition.id, name: I18n.tr("launcher-home.folders." + definition.id), icon: definition.icon, color: "secondary", mode: "smart", entries: orderedEntries(members, true) };
    }).filter(folder => folder.entries.length > 0);
    const manual = (Settings.data.appLauncher.userFolders || []).map(folder => {
      const children = (folder.children || []).map(child => ({
        id: child.id, parentId: folder.id, name: child.name, icon: child.icon || "folder", color: child.color || "primary", mode: "manual",
        apps: (child.apps || []).slice(),
        entries: entriesForIds(child.apps || []),
        children: []
      }));
      return {
        id: folder.id, name: folder.name, icon: folder.icon || "folder", color: folder.color || "primary", mode: "manual",
        apps: (folder.apps || []).slice(),
        children: children,
        entries: entriesForIds(folder.apps || [])
      };
    });
    return manual.concat(smart);
  }

  function normalizedId(value) {
    return provider && provider.normalizeAppId ? provider.normalizeAppId(String(value || "")) : String(value || "").trim().toLowerCase();
  }

  function appForAppId(appId) {
    const identity = String(appId || "");
    if (!identity)
      return null;
    return visibleApps.find(app => provider.getAppKey(app) === identity) || visibleApps.find(app => normalizedId(provider.getAppKey(app)) === normalizedId(identity)) || null;
  }

  function entriesForIds(ids) {
    const entries = [];
    const seen = new Set();
    for (const id of ids || []) {
      const app = appForAppId(id);
      if (!app)
        continue;
      const key = provider.getAppKey(app);
      if (seen.has(key))
        continue;
      seen.add(key);
      entries.push(provider.createResultEntry(app));
    }
    return entries;
  }

  function orderedEntries(apps, usageOrder) {
    return apps.slice().sort((a, b) => {
      const difference = usageOrder ? provider.getUsageCount(b) - provider.getUsageCount(a) : 0;
      return difference || (a.name || "").localeCompare(b.name || "");
    }).map(app => provider.createResultEntry(app));
  }

  function cleanApps(values) {
    const result = [];
    for (const value of values || []) {
      const appId = String(value || "").trim();
      if (appId !== "" && !result.includes(appId))
        result.push(appId);
    }
    return result;
  }

  function saveFolder(id, name, icon, appId, parentId, options) {
    name = String(name || "").trim();
    if (!name)
      return "";
    options = options || {};
    const folders = (Settings.data.appLauncher.userFolders || []).slice();
    const parentIndex = parentId ? folders.findIndex(folder => folder.id === parentId) : -1;
    if (parentId && parentIndex < 0)
      return "";
    const target = parentId ? (folders[parentIndex].children || []).slice() : folders;
    const index = target.findIndex(folder => folder.id === id);
    const identity = id || "user-" + Date.now() + "-" + Math.random().toString(36).slice(2, 7);
    const previous = index >= 0 ? target[index] : null;
    let apps;
    if (Array.isArray(options.apps))
      apps = cleanApps(options.apps);
    else if (previous)
      apps = (previous.apps || []).slice();
    else
      apps = appId ? [String(appId)] : [];
    const color = options.color !== undefined ? String(options.color) : (previous?.color || "primary");
    const folder = Object.assign({}, previous || {}, {
      id: identity,
      name: name,
      icon: icon || "folder",
      color: color,
      apps: apps
    });
    if (!parentId)
      folder.children = previous ? (previous.children || []).slice() : [];
    if (index >= 0)
      target[index] = folder;
    else
      target.push(folder);
    if (parentId)
      folders[parentIndex] = Object.assign({}, folders[parentIndex], { children: target });
    Settings.data.appLauncher.userFolders = folders;
    return identity;
  }

  function deleteFolder(id, parentId) {
    Settings.data.appLauncher.userFolders = (Settings.data.appLauncher.userFolders || []).map(folder => {
      if (folder.id !== parentId)
        return folder;
      return Object.assign({}, folder, { children: (folder.children || []).filter(child => child.id !== id) });
    }).filter(folder => parentId || folder.id !== id);
  }

  function toggleMembership(folderId, appId, childId) {
    appId = String(appId || "");
    if (!folderId || !appId)
      return false;
    let found = false;
    function toggle(folder) {
      const apps = (folder.apps || []).slice();
      const index = apps.indexOf(appId);
      if (index >= 0)
        apps.splice(index, 1);
      else
        apps.push(appId);
      found = true;
      return Object.assign({}, folder, { apps: apps });
    }
    Settings.data.appLauncher.userFolders = (Settings.data.appLauncher.userFolders || []).map(folder => {
      if (folder.id !== folderId)
        return folder;
      if (!childId)
        return toggle(folder);
      return Object.assign({}, folder, { children: (folder.children || []).map(child => child.id === childId ? toggle(child) : child) });
    });
    return found;
  }

  function updateFolder(folderId, childId, mutate) {
    let changed = false;
    Settings.data.appLauncher.userFolders = (Settings.data.appLauncher.userFolders || []).map(folder => {
      if (folder.id !== folderId)
        return folder;
      if (!childId) {
        const next = mutate(folder);
        if (next !== folder)
          changed = true;
        return next;
      }
      const children = (folder.children || []).map(child => {
        if (child.id !== childId)
          return child;
        const next = mutate(child);
        if (next !== child)
          changed = true;
        return next;
      });
      return changed ? Object.assign({}, folder, { children: children }) : folder;
    });
    return changed;
  }

  function addAppToFolder(folderId, appId, childId) {
    appId = String(appId || "");
    if (!folderId || !appId)
      return false;
    let changed = false;
    updateFolder(folderId, childId, folder => {
      const apps = (folder.apps || []).slice();
      if (apps.includes(appId))
        return folder;
      apps.push(appId);
      changed = true;
      return Object.assign({}, folder, { apps: apps });
    });
    return changed;
  }

  function moveAppToFolder(folderId, appId, beforeAppId, childId) {
    appId = String(appId || "");
    beforeAppId = String(beforeAppId || "");
    if (!folderId || !appId)
      return false;
    let changed = false;
    updateFolder(folderId, childId, folder => {
      const apps = (folder.apps || []).slice();
      const current = apps.indexOf(appId);
      if (current >= 0)
        apps.splice(current, 1);
      let target = beforeAppId && beforeAppId !== appId ? apps.indexOf(beforeAppId) : -1;
      if (target < 0)
        apps.push(appId);
      else
        apps.splice(target, 0, appId);
      const previous = folder.apps || [];
      changed = previous.length !== apps.length || previous.some((value, index) => value !== apps[index]);
      return changed ? Object.assign({}, folder, { apps: apps }) : folder;
    });
    return changed;
  }

  function moveAppInFolder(folderId, appId, beforeAppId, childId) {
    appId = String(appId || "");
    beforeAppId = String(beforeAppId || "");
    if (!folderId || !appId)
      return false;
    let changed = false;
    updateFolder(folderId, childId, folder => {
      const apps = (folder.apps || [])
      .slice();
      const current = apps.indexOf(appId);
      if (current < 0)
        return folder;
      if (beforeAppId === appId)
        return folder;
      apps.splice(current, 1);
      const next = beforeAppId ? apps.indexOf(beforeAppId) : -1;
      if (next < 0)
        apps.push(appId);
      else
        apps.splice(next, 0, appId);
      const previous = folder.apps || [];
      changed = previous.some((value, index) => value !== apps[index]);
      return changed ? Object.assign({}, folder, { apps: apps }) : folder;
    });
    return changed;
  }

  function movePinnedApp(appId, beforeAppId) {
    appId = String(appId || "");
    if (!appId)
      return false;
    const list = (Settings.data.appLauncher.pinnedApps || []).slice();
    const current = list.indexOf(appId);
    if (current < 0)
      return false;
    if (beforeAppId === appId)
      return false;
    list.splice(current, 1);
    const target = beforeAppId ? list.indexOf(String(beforeAppId)) : -1;
    if (target < 0)
      list.push(appId);
    else
      list.splice(target, 0, appId);
    const previous = Settings.data.appLauncher.pinnedApps || [];
    if (previous.length === list.length && previous.every((value, index) => value === list[index]))
      return false;
    Settings.data.appLauncher.pinnedApps = list;
    return true;
  }

  function movePinnedAppToIndex(appId, toIndex) {
    const list = (Settings.data.appLauncher.pinnedApps || []).slice();
    const current = list.indexOf(String(appId || ""));
    if (current < 0)
      return false;
    const target = Math.max(0, Math.min(list.length - 1, toIndex));
    if (current === target)
      return false;
    list.splice(current, 1);
    list.splice(target, 0, String(appId));
    Settings.data.appLauncher.pinnedApps = list;
    return true;
  }

  function moveManualFolder(folderId, beforeFolderId) {
    const list = (Settings.data.appLauncher.userFolders || []).slice();
    const current = list.findIndex(folder => folder.id === folderId);
    if (current < 0 || folderId === beforeFolderId)
      return false;
    const moved = list.splice(current, 1)[0];
    const target = beforeFolderId ? list.findIndex(folder => folder.id === beforeFolderId) : -1;
    if (target < 0)
      list.push(moved);
    else
      list.splice(target, 0, moved);
    Settings.data.appLauncher.userFolders = list;
    return true;
  }

  function clearRecents() {
    ShellState.clearLauncherRecents();
    documents = [];
  }

  onIsOpenChanged: if (isOpen) refreshDocuments()
  function refreshDocuments() {
    if (!reader.running) {
      reader.command = ["python3", Quickshell.shellDir + "/Scripts/python/launcher_recents.py", "--cutoff", String(ShellState.data.recentDocumentsClearedAt)];
      reader.running = true;
    }
  }
  Process {
    id: reader
    stdout: StdioCollector { id: output }
    onExited: code => {
      try { root.documents = code === 0 ? JSON.parse(output.text) : []; }
      catch (error) { root.documents = []; }
    }
  }
  Connections {
    target: ShellState
    function onIsLoadedChanged() { if (root.isOpen) root.refreshDocuments(); }
  }
}
