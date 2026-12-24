pragma Singleton

import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import Quickshell.Wayland
import "../../Helpers/sha256.js" as Checksum
import qs.Commons
import qs.Services.Compositor
import qs.Services.Media
import qs.Services.Power
import qs.Services.System
import qs.Services.UI

Singleton {
  id: root

  // Configuration
  property int maxPopups: 5
  property int maxHistory: 100
  property string historyFile: Quickshell.env("HYDRA_NOTIF_HISTORY_FILE") || (Settings.cacheDir + "notifications.json")

  // State
  property real lastSeenTs: 0
  // Volatile property that doesn't persist to settings (similar to hydraPerformanceMode)
  property bool doNotDisturb: false

  // Expanded app groups for the grouped control center dashboard.
  // Null prototype so arbitrary app keys ("constructor", "__proto__", ...)
  // never collide with Object.prototype. Replaced as a whole object so
  // bindings and list sync observe changes.
  property var expandedAppKeys: Object.create(null)

  function normalizeAppKey(appName) {
    const value = String(appName || "").trim().toLowerCase();
    return value !== "" ? value : "unknown";
  }

  function notificationAppKey(entry) {
    if (!entry)
      return "unknown";
    const desktopEntry = String(entry.desktopEntry || "").trim();
    const appKey = String(entry.appKey || "").trim();
    const appName = String(entry.appName || "").trim();
    return normalizeAppKey(desktopEntry !== "" ? desktopEntry : (appKey !== "" ? appKey : appName));
  }

  function isNotificationAppExpanded(appKey) {
    const key = String(appKey || "");
    const current = root.expandedAppKeys;
    if (key === "" || !current)
      return false;
    return Object.prototype.hasOwnProperty.call(current, key) && Boolean(current[key]);
  }

  function setNotificationAppExpanded(appKey, expanded) {
    const key = String(appKey || "");
    if (key === "")
      return;
    const current = root.expandedAppKeys;
    if (root.isNotificationAppExpanded(key) === Boolean(expanded))
      return;
    const next = Object.create(null);
    if (current) {
      for (const existingKey in current) {
        if (existingKey !== key && Object.prototype.hasOwnProperty.call(current, existingKey))
          next[existingKey] = current[existingKey];
      }
    }
    if (expanded)
      next[key] = true;
    root.expandedAppKeys = next;
  }

  function toggleNotificationAppExpanded(appKey) {
    root.setNotificationAppExpanded(appKey, !root.isNotificationAppExpanded(appKey));
  }

  // Android SystemUI GroupExpansionManagerImpl equivalent: folding a group
  // when its last remaining child leaves, never on replacement/update.
  function clearAppExpansionIfEmpty(appKey) {
    const key = String(appKey || "");
    if (key === "")
      return;
    for (let i = 0; i < historyModel.count; i++) {
      const entry = historyModel.get(i);
      if (entry && notificationAppKey(entry) === key)
        return;
    }
    setNotificationAppExpanded(key, false);
  }

  // Models
  property ListModel popupModel: ListModel {}
  property ListModel historyModel: ListModel {}
  signal historyEntryUpdated()

  // Internal state
  property var popupState: ({}) // Maps internal ID to {notification, watcher, cachedActions, metadata}
  property var quickshellIdToInternalId: ({})
  property var imageRequestTokens: ({})
  property var quietImageHolds: ({})
  property var pendingHistoryData: ({})
  property int historyGeneration: 0

  // Rate limiting for notification sounds (minimum 100ms between sounds)
  property var lastSoundTime: 0
  readonly property int minSoundInterval: 100

  // Notification server
  property var notificationServerLoader: null

  Component {
    id: notificationServerComponent
    NotificationServer {
      keepOnReload: false
      imageSupported: true
      actionsSupported: true
      onNotification: notification => handleNotification(notification)
    }
  }

  Component {
    id: notificationWatcherComponent
    Connections {
      property var targetNotification
      property var targetDataId
      target: targetNotification

      function onSummaryChanged() {
        updateNotificationFromObject(targetDataId);
      }
      function onBodyChanged() {
        updateNotificationFromObject(targetDataId);
      }
      function onAppNameChanged() {
        updateNotificationFromObject(targetDataId);
      }
      function onUrgencyChanged() {
        updateNotificationFromObject(targetDataId);
      }
      function onAppIconChanged() {
        updateNotificationFromObject(targetDataId);
      }
      function onImageChanged() {
        updateNotificationFromObject(targetDataId, true);
      }
      function onActionsChanged() {
        updateNotificationFromObject(targetDataId);
      }
    }
  }

  function updateNotificationServer() {
    if (notificationServerLoader) {
      notificationServerLoader.destroy();
      notificationServerLoader = null;
    }

    if (Settings.isLoaded && Settings.data.notifications.enabled !== false) {
      notificationServerLoader = notificationServerComponent.createObject(root);
    }
  }

  Component.onCompleted: {
    if (Settings.isLoaded) {
      updateNotificationServer();
    }

    // Load state from ShellState
    Qt.callLater(() => {
                   if (typeof ShellState !== 'undefined' && ShellState.isLoaded) {
                     loadState();
                   }
                 });
  }

  Connections {
    target: typeof ShellState !== 'undefined' ? ShellState : null
    function onIsLoadedChanged() {
      if (ShellState.isLoaded) {
        loadState();
      }
    }
  }

  Connections {
    target: Settings
    function onSettingsLoaded() {
      updateNotificationServer();
    }
    function onSettingsSaved() {
      updateNotificationServer();
    }
  }

  // Helper function to generate content-based ID for deduplication
  function getContentId(summary, body, appName) {
    return Checksum.sha256(JSON.stringify({
                                            "summary": summary || "",
                                            "body": body || "",
                                            "app": appName || ""
                                          }));
  }

  // Main handler
  function handleNotification(notification) {
    const quickshellId = notification.id;
    const mappedInternalId = quickshellIdToInternalId[quickshellId] || "";
    if (mappedInternalId !== "" && !hasNotificationEntry(mappedInternalId))
      return;

    const existingInternalId = mappedInternalId;
    const data = createData(notification, existingInternalId || null);
    const ruleAction = NotificationRulesService.evaluate(data.appName, data.summary, data.body);
    if (ruleAction === "block")
      return;

    const quiet = ruleAction === "hide" || root.doNotDisturb || PowerProfileService.hydraPerformanceMode;
    let hasActivePopup = false;
    let hasHistoryTarget = false;

    if (existingInternalId !== "") {
      if (updateHistoryEntry(data))
        hasHistoryTarget = true;
      if (findPopupIndex(existingInternalId) >= 0) {
        updatePopup(existingInternalId, notification, data);
        hasActivePopup = true;
      }
    } else {
      quickshellIdToInternalId[quickshellId] = data.id;
      hasHistoryTarget = trySaveToHistory(data, notification);
      if (!quiet) {
        const duplicateId = findDuplicateNotification(data);
        if (duplicateId)
          removePopup(duplicateId);

        addPopup(quickshellId, notification, data);
        hasActivePopup = true;
        if (ruleAction !== "mute")
          playNotificationSound(data.urgency, data.appName);
      }
    }

    if (!hasActivePopup && !hasHistoryTarget)
      return;

    const holdNotification = hasActivePopup ? null : notification;
    queueImage(extractNotificationImage(notification), data.id, holdNotification);
  }

  function hasNotificationEntry(internalId) {
    if (findPopupIndex(internalId) >= 0)
      return true;
    if (findHistoryIndex(internalId) >= 0)
      return true;
    return Boolean(pendingHistoryData[internalId]);
  }

  function playNotificationSound(urgency, appName) {
    if (!SoundService.multimediaAvailable) {
      return;
    }
    if (!Settings.data.notifications?.sounds?.enabled) {
      return;
    }
    if (AudioService.muted) {
      return;
    }
    if (appName) {
      const excludedApps = Settings.data.notifications.sounds.excludedApps || "";
      if (excludedApps.trim() !== "") {
        const excludedList = excludedApps.toLowerCase().split(',').map(app => app.trim());
        const normalizedName = appName.toLowerCase();

        if (excludedList.includes(normalizedName)) {
          Logger.i("NotificationService", `Skipping sound for excluded app: ${appName}`);
          return;
        }
      }
    }

    // Get the sound file for this urgency level
    const soundFile = getNotificationSoundFile(urgency);
    if (!soundFile || soundFile.trim() === "") {
      // No sound file configured for this urgency level
      Logger.i("NotificationService", `No sound file configured for urgency ${urgency}`);
      return;
    }

    // Rate limiting - prevent sound spam
    const now = Date.now();
    if (now - lastSoundTime < minSoundInterval) {
      return;
    }
    lastSoundTime = now;

    // Play sound using existing SoundService
    const volume = Settings.data.notifications?.sounds?.volume ?? 0.5;
    SoundService.playSound(soundFile, {
                             volume: volume,
                             fallback: false,
                             repeat: false
                           });
  }

  // Get the appropriate sound file path for a given urgency level
  function getNotificationSoundFile(urgency) {
    const settings = Settings.data.notifications?.sounds;
    if (!settings) {
      return "";
    }

    // Default sound file path
    const defaultSoundFile = Quickshell.shellDir + "/Assets/Sounds/notification-generic.wav";

    // If separate sounds is disabled, always use normal sound for all urgencies
    if (!settings.separateSounds) {
      const soundFile = settings.normalSoundFile;
      if (soundFile && soundFile.trim() !== "") {
        return soundFile;
      }
      // Return default if no sound file configured
      return defaultSoundFile;
    }

    // Map urgency levels to sound file keys (when separate sounds is enabled)
    let soundKey;
    switch (urgency) {
    case 0:
      soundKey = "lowSoundFile";
      break;
    case 1:
      soundKey = "normalSoundFile";
      break;
    case 2:
      soundKey = "criticalSoundFile";
      break;
    default:
      // Default to normal urgency for invalid values
      soundKey = "normalSoundFile";
      break;
    }

    const soundFile = settings[soundKey];
    if (soundFile && soundFile.trim() !== "") {
      return soundFile;
    }

    // Return default sound file if none configured for this urgency level
    return defaultSoundFile;
  }

  function applyPopupData(index, data) {
    popupModel.setProperty(index, "summary", data.summary);
    popupModel.setProperty(index, "summaryMarkdown", data.summaryMarkdown);
    popupModel.setProperty(index, "body", data.body);
    popupModel.setProperty(index, "bodyMarkdown", data.bodyMarkdown);
    popupModel.setProperty(index, "appName", data.appName);
    popupModel.setProperty(index, "urgency", data.urgency);
    popupModel.setProperty(index, "expireTimeout", data.expireTimeout);
    popupModel.setProperty(index, "appKey", data.appKey);
    popupModel.setProperty(index, "desktopEntry", data.desktopEntry);
    popupModel.setProperty(index, "appIcon", data.appIcon);
    popupModel.setProperty(index, "avatarImage", data.avatarImage);
    popupModel.setProperty(index, "originalImage", data.originalImage);
    popupModel.setProperty(index, "cachedImage", data.cachedImage);
    popupModel.setProperty(index, "actionsJson", data.actionsJson);
  }

  function applyHistoryData(index, data) {
    historyModel.setProperty(index, "summary", data.summary);
    historyModel.setProperty(index, "summaryMarkdown", data.summaryMarkdown);
    historyModel.setProperty(index, "body", data.body);
    historyModel.setProperty(index, "bodyMarkdown", data.bodyMarkdown);
    historyModel.setProperty(index, "appName", data.appName);
    historyModel.setProperty(index, "appKey", data.appKey);
    historyModel.setProperty(index, "desktopEntry", data.desktopEntry);
    historyModel.setProperty(index, "appIcon", data.appIcon);
    historyModel.setProperty(index, "avatarImage", data.avatarImage);
    historyModel.setProperty(index, "urgency", data.urgency);
    historyModel.setProperty(index, "originalImage", data.originalImage);
    historyModel.setProperty(index, "cachedImage", data.cachedImage);
    historyModel.setProperty(index, "actionsJson", data.actionsJson);
    historyModel.setProperty(index, "originalId", data.originalId);
  }

  function applyHistoryFields(target, data) {
    target.summary = data.summary;
    target.summaryMarkdown = data.summaryMarkdown;
    target.body = data.body;
    target.bodyMarkdown = data.bodyMarkdown;
    target.appName = data.appName;
    target.appKey = data.appKey;
    target.desktopEntry = data.desktopEntry;
    target.appIcon = data.appIcon;
    target.avatarImage = data.avatarImage;
    target.urgency = data.urgency;
    target.originalImage = data.originalImage;
    target.cachedImage = data.cachedImage;
    target.actionsJson = data.actionsJson;
    target.originalId = data.originalId;
  }

  function snapshotActions(notification) {
    var actions = [];
    if (notification && notification.actions) {
      for (var i = 0; i < notification.actions.length; i++) {
        actions.push({
                       "identifier": notification.actions[i].identifier,
                       "actionObject": notification.actions[i]
                     });
      }
    }
    return actions;
  }

  function updatePopup(internalId, notification, data) {
    const notifData = popupState[internalId];
    if (!notifData || notifData.dismissed)
      return;

    if (notifData.data && notifData.data.timestamp)
      data.timestamp = notifData.data.timestamp;

    const index = findPopupIndex(internalId);
    if (index >= 0)
      applyPopupData(index, data);

    notifData.data = data;

    if (notifData.notification && notifData.onClosed) {
      try {
        notifData.notification.closed.disconnect(notifData.onClosed);
      } catch (e) {}
    }

    function onClosed() {
      const current = popupState[internalId];
      if (!current || current.notification !== notification)
        return;
      dismissPopup(internalId);
    }

    if (notifData.watcher) {
      notifData.watcher.targetNotification = notification;
      notifData.watcher.targetDataId = internalId;
    } else {
      notifData.watcher = notificationWatcherComponent.createObject(root, {
        "targetNotification": notification,
        "targetDataId": internalId
      });
    }

    notifData.notification = notification;
    notifData.cachedActions = snapshotActions(notification);
    notifData.onClosed = onClosed;
    notification.closed.connect(onClosed);
    notification.tracked = true;

    notifData.metadata.originalId = data.originalId;
    notifData.metadata.urgency = data.urgency;
    notifData.metadata.duration = calculateDuration(data);
    notifData.metadata.timestamp = Date.now();
    if (notifData.metadata.paused)
      notifData.metadata.pauseTime = Date.now();
    if (index >= 0)
      popupModel.setProperty(index, "progress", 1.0);
  }

  function addPopup(quickshellId, notification, data) {
    // Map IDs
    quickshellIdToInternalId[quickshellId] = data.id;

    // Create watcher
    const watcher = notificationWatcherComponent.createObject(root, {
                                                                "targetNotification": notification,
                                                                "targetDataId": data.id
                                                              });

    const state = {
      "notification": notification,
      "watcher": watcher,
      "cachedActions": snapshotActions(notification),
      "data": data,
      "dismissed": false,
      "metadata": {
        "originalId": data.originalId,
        "timestamp": data.timestamp.getTime(),
        "duration": calculateDuration(data),
        "urgency": data.urgency,
        "paused": false,
        "pauseTime": 0
      }
    };
    popupState[data.id] = state;

    notification.tracked = true;

    function onClosed() {
      const current = popupState[data.id];
      if (!current || current.notification !== notification)
        return;
      dismissPopup(data.id);
    }
    notification.closed.connect(onClosed);
    state.onClosed = onClosed;

    // Defer list insertion to prevent re-entrant QML incubation crash.
    // Direct insert triggers Repeater.modelUpdated synchronously, which
    // incubates delegates whose signal handlers can re-enter the V4 engine
    // and crash in QV4::Object::insertMember.
    Qt.callLater(() => {
                   if (popupState[data.id] !== state || state.dismissed)
                     return;
                   const entry = state.data || data;
                   if (findPopupIndex(entry.id) >= 0)
                     return;
                   popupModel.insert(0, entry);

                   // Remove overflow
                   while (popupModel.count > maxPopups) {
                     const last = popupModel.get(popupModel.count - 1);
                     const lastId = last ? last.id : "";
                     const lastState = popupState[lastId];
                     // Overflow only removes from ACTIVE view, but keeps it for history
                     lastState?.notification?.dismiss(); // Visually dismiss
                     popupModel.remove(popupModel.count - 1);
                     if (lastState)
                       lastState.dismissed = true;
                     // DO NOT call cleanupNotification here, we want to keep it for history actions
                   }
                 });
  }

  function findDuplicateNotification(data) {
    const contentId = getContentId(data.summary, data.body, data.appName);

    for (var i = 0; i < popupModel.count; i++) {
      const existing = popupModel.get(i);
      const existingContentId = getContentId(existing.summary, existing.body, existing.appName);
      if (existingContentId === contentId) {
        return existing.id;
      }
    }
    return null;
  }

  function calculateDuration(data) {
    const durations = [Settings.data.notifications?.lowUrgencyDuration * 1000 || 3000, Settings.data.notifications?.normalUrgencyDuration * 1000 || 8000, Settings.data.notifications?.criticalUrgencyDuration * 1000 || 15000];

    if (Settings.data.notifications?.respectExpireTimeout) {
      if (data.expireTimeout === 0)
        return -1; // Never expire
      if (data.expireTimeout > 0)
        return data.expireTimeout;
    }

    return durations[data.urgency];
  }

  function isRemoteImageSource(value) {
    const lower = String(value || "").trim().toLowerCase();
    return lower.startsWith("http://") || lower.startsWith("https://") || lower.startsWith("ftp://") || lower.startsWith("//");
  }

  function safeImageSource(value) {
    if (value === undefined || value === null)
      return "";
    const source = String(value).trim();
    if (source === "" || source.length > 8 * 1024 * 1024)
      return "";
    const lower = source.toLowerCase();
    if (lower.startsWith("image://qsimage/") || lower.startsWith("data:image/")) {
      if (source.indexOf("..") >= 0 || source.indexOf("\u0000") >= 0)
        return "";
      if (source.indexOf("%") >= 0) {
        try {
          if (decodeURIComponent(source).indexOf("..") >= 0)
            return "";
        } catch (e) {
          return "";
        }
      }
      return source;
    }
    if (isRemoteImageSource(source) || lower.startsWith("qrc:") || lower.startsWith("resource:"))
      return "";
    let path = source;
    if (lower.startsWith("file://")) {
      path = source.substring(7);
    } else if (source.indexOf("://") >= 0) {
      return "";
    }
    if (path.indexOf("%") >= 0) {
      try {
        path = decodeURIComponent(path);
      } catch (e) {
        return "";
      }
    }
    if (!path.startsWith("/") || path.indexOf("..") >= 0 || path.indexOf("\u0000") >= 0)
      return "";
    let dir = String(ImageCacheService.notificationsDir || "");
    if (dir !== "" && !dir.endsWith("/"))
      dir += "/";
    if (dir === "" || !path.startsWith(dir) || path.length <= dir.length)
      return "";
    return source;
  }

  function isSafeAvatarSource(value) {
    return safeImageSource(value) !== "";
  }

  function extractNotificationImage(n) {
    const candidates = [];
    if (n && n.image !== undefined && n.image !== null) {
      const imageValue = String(n.image).trim();
      // Quickshell wraps bare image-path hints as theme icons. Keep the
      // original hint for validated temporary-file caching instead.
      if (imageValue !== "" && !imageValue.startsWith("image://icon/"))
        candidates.push(imageValue);
    }
    const hints = n ? n.hints : null;
    if (hints && typeof hints === "object") {
      const keys = ["image-path", "image_path", "image-data", "image_data"];
      for (let i = 0; i < keys.length; i++) {
        const hint = hints[keys[i]];
        if (typeof hint === "string" && hint.trim() !== "")
          candidates.push(hint);
      }
    }
    for (let i = 0; i < candidates.length; i++) {
      const candidate = String(candidates[i] || "").trim();
      if (candidate !== "" && !isRemoteImageSource(candidate))
        return candidate;
    }
    return "";
  }

  function resolveAppLabel(n) {
    const rawName = n ? String(n.appName || "").trim() : "";
    if (rawName !== "")
      return rawName;
    return getAppName(n ? String(n.desktopEntry || "").trim() : "");
  }

  function createData(n, existingId) {
    const time = new Date();
    const id = existingId || Checksum.sha256(JSON.stringify({
                                                "summary": n.summary,
                                                "body": n.body,
                                                "app": n.appName,
                                                "time": time.getTime()
                                              }));

    const desktopEntry = String(n.desktopEntry || "").trim();
    const appName = resolveAppLabel(n);
    const appKey = normalizeAppKey(desktopEntry !== "" ? desktopEntry : appName);
    const appIcon = getIcon(n.appIcon);
    const payloadImage = extractNotificationImage(n);
    const senderImage = safeImageSource(payloadImage);

    return {
      "id": id,
      "summary": processNotificationText(n.summary || ""),
      "summaryMarkdown": processNotificationMarkdown(n.summary || ""),
      "body": processNotificationText(n.body || ""),
      "bodyMarkdown": processNotificationMarkdown(n.body || ""),
      "appName": appName,
      "appKey": appKey,
      "desktopEntry": desktopEntry,
      "appIcon": appIcon,
      "avatarImage": senderImage,
      "urgency": n.urgency < 0 || n.urgency > 2 ? 1 : n.urgency,
      "expireTimeout": n.expireTimeout,
      "timestamp": time,
      "progress": 1.0,
      "originalImage": senderImage,
      "cachedImage": senderImage // Start with sender payload only, never the app icon
                     ,
      "originalId": n.originalId || n.id || 0 // Ensure originalId is passed through
                    ,
      "actionsJson": JSON.stringify((n.actions || []).map(a => ({
                                                                  "text": (a.text || "").trim() || "Action",
                                                                  "identifier": a.identifier || ""
                                                                })))
    };
  }

  function findPopupIndex(internalId) {
    for (var i = 0; i < popupModel.count; i++) {
      if (popupModel.get(i).id === internalId) {
        return i;
      }
    }
    return -1;
  }

  function updateNotificationFromObject(internalId, imageChanged) {
    const notifData = popupState[internalId];
    if (!notifData || notifData.dismissed)
      return;
    const notification = notifData.notification;
    if (!notification)
      return;
    const data = createData(notification, internalId);
    if (notifData.data && notifData.data.timestamp)
      data.timestamp = notifData.data.timestamp;

    const index = findPopupIndex(internalId);
    if (!imageChanged) {
      const existing = index >= 0 ? popupModel.get(index) : notifData.data;
      if (existing) {
        data.avatarImage = existing.avatarImage;
        data.originalImage = existing.originalImage;
        data.cachedImage = existing.cachedImage;
      }
    }

    notifData.data = data;
    if (index >= 0)
      applyPopupData(index, data);

    notifData.cachedActions = snapshotActions(notification);
    notifData.metadata.urgency = data.urgency;
    notifData.metadata.duration = calculateDuration(data);
    notifData.metadata.timestamp = Date.now();
    if (notifData.metadata.paused)
      notifData.metadata.pauseTime = Date.now();
    if (index >= 0)
      popupModel.setProperty(index, "progress", 1.0);

    updateHistoryEntry(data);

    if (imageChanged)
      queueImage(extractNotificationImage(notification), internalId, null);
  }

  function removePopup(id) {
    const index = findPopupIndex(id);
    if (index >= 0) {
      popupModel.remove(index);
    }
    cleanupNotification(id);
  }

  function cleanupNotification(id) {
    const notifData = popupState[id];
    if (notifData) {
      if (notifData.notification && notifData.onClosed) {
        try {
          notifData.notification.closed.disconnect(notifData.onClosed);
        } catch (e) {}
      }
      notifData.watcher?.destroy();
      delete popupState[id];
    }

    delete imageRequestTokens[id];
    const hold = quietImageHolds[id];
    if (hold) {
      delete quietImageHolds[id];
      try {
        hold.notification.tracked = false;
      } catch (e) {}
    }

    // Clean up quickshell ID mapping
    for (const qsId in quickshellIdToInternalId) {
      if (quickshellIdToInternalId[qsId] === id) {
        delete quickshellIdToInternalId[qsId];
        break;
      }
    }
  }

  // Progress updates
  Timer {
    interval: 50
    repeat: true
    running: popupModel.count > 0
    onTriggered: updateAllProgress()
  }

  function updateAllProgress() {
    const now = Date.now();
    const toRemove = [];

    for (var i = 0; i < popupModel.count; i++) {
      const notif = popupModel.get(i);
      const notifData = popupState[notif.id];
      if (!notifData || notifData.dismissed)
        continue;
      const meta = notifData.metadata;
      if (meta.duration === -1 || meta.paused)
        continue;
      const elapsed = now - meta.timestamp;
      const progress = Math.max(1.0 - (elapsed / meta.duration), 0.0);

      if (progress <= 0) {
        toRemove.push(notif.id);
      } else if (Math.abs(notif.progress - progress) > 0.005) {
        popupModel.setProperty(i, "progress", progress);
      }
    }

    if (toRemove.length > 0 && findPopupIndex(toRemove[0]) >= 0) {
      animateAndRemove(toRemove[0]);
    }
  }

  // Image handling
  function acquireQuietImageHold(notificationId, notification, token) {
    if (!notification)
      return;
    const existing = quietImageHolds[notificationId];
    if (existing && existing.notification && existing.notification !== notification) {
      try {
        existing.notification.tracked = false;
      } catch (e) {}
    }
    quietImageHolds[notificationId] = {
      "notification": notification,
      "token": token
    };
    try {
      notification.tracked = true;
    } catch (e) {}
  }

  function releaseQuietImageHold(notificationId, notification, token) {
    const hold = quietImageHolds[notificationId];
    if (!hold || hold.notification !== notification || hold.token !== token)
      return;
    delete quietImageHolds[notificationId];
    try {
      notification.tracked = false;
    } catch (e) {}
  }

  function queueImage(path, notificationId, holdNotification) {
    // Replacing an image with no image must invalidate the earlier request too.
    const token = (imageRequestTokens[notificationId] || 0) + 1;
    imageRequestTokens[notificationId] = token;
    if (!path)
      return;

    const source = String(path).trim();
    if (source === "" || isRemoteImageSource(source))
      return;

    // Cache image:// provider URIs and temporary file paths (e.g. /tmp/ from Chromium)
    const lower = source.toLowerCase();
    const isImageUri = lower.startsWith("image://qsimage/");
    let filePath = source;
    if (lower.startsWith("file://"))
      filePath = source.substring(7);
    else if (source.indexOf("://") >= 0 && !isImageUri)
      return;

    if (filePath.indexOf("%") >= 0) {
      try {
        filePath = decodeURIComponent(filePath);
      } catch (e) {
        return;
      }
    }
    if (filePath.indexOf("..") >= 0 || filePath.indexOf("\u0000") >= 0 || filePath.indexOf("\\") >= 0 || filePath.indexOf("\n") >= 0 || filePath.indexOf("\r") >= 0)
      return;
    const isTempFile = filePath.startsWith("/tmp/") && filePath.length > 5;

    if (!isImageUri && !isTempFile)
      return;

    if (holdNotification)
      acquireQuietImageHold(notificationId, holdNotification, token);

    try {
      ImageCacheService.getNotificationIcon(source, notificationId + ":" + token, function (cachedPath, success) {
        const current = imageRequestTokens[notificationId] === token;
        if (current && success && cachedPath) {
          const cachedSource = String(cachedPath).startsWith("file://") ? String(cachedPath) : "file://" + String(cachedPath);
          updateImagePath(notificationId, cachedSource);
        }
        if (holdNotification)
          releaseQuietImageHold(notificationId, holdNotification, token);
      });
    } catch (e) {
      Logger.e("NotificationService", "Failed to request notification image:", e);
      if (holdNotification)
        releaseQuietImageHold(notificationId, holdNotification, token);
    }
  }

  function updateImagePath(notificationId, path) {
    const source = safeImageSource(path);
    if (source === "")
      return;
    const fields = ["cachedImage", "originalImage", "avatarImage"];
    let historyModelUpdated = false;
    for (let i = 0; i < fields.length; i++) {
      const field = fields[i];
      if (!updateModel(popupModel, notificationId, field, source)) {
        const popupData = popupState[notificationId]?.data;
        if (popupData)
          popupData[field] = source;
      }
      if (updateModel(historyModel, notificationId, field, source)) {
        historyModelUpdated = true;
      } else {
        const pending = pendingHistoryData[notificationId];
        if (pending)
          pending[field] = source;
      }
    }
    if (historyModelUpdated)
      saveHistory();
  }

  function updateModel(model, notificationId, prop, value) {
    for (var i = 0; i < model.count; i++) {
      if (model.get(i).id === notificationId) {
        model.setProperty(i, prop, value);
        if (model === historyModel)
          root.historyEntryUpdated();
        return true;
      }
    }
    return false;
  }

  function findHistoryIndex(notificationId) {
    for (var i = 0; i < historyModel.count; i++) {
      if (historyModel.get(i).id === notificationId)
        return i;
    }
    return -1;
  }

  function updateHistoryEntry(data) {
    const index = findHistoryIndex(data.id);
    if (index >= 0) {
      applyHistoryData(index, data);
      root.historyEntryUpdated();
      saveHistory();
      return true;
    }
    const pending = pendingHistoryData[data.id];
    if (pending) {
      applyHistoryFields(pending, data);
      return true;
    }
    return false;
  }

  // History management
  function shouldSaveToHistory(data, notification) {
    if (notification && notification.transient)
      return false;
    const s = Settings.data.notifications?.saveToHistory;
    if (!s)
      return true;
    if (data.urgency === 0)
      return s.low !== false;
    if (data.urgency === 1)
      return s.normal !== false;
    if (data.urgency === 2)
      return s.critical !== false;
    return true;
  }

  function trySaveToHistory(data, notification) {
    if (!shouldSaveToHistory(data, notification))
      return false;
    addToHistory(data);
    return true;
  }

  function cachedImagePath(cachedImage) {
    const source = safeImageSource(cachedImage);
    if (source === "" || source.startsWith("image://") || source.startsWith("data:"))
      return "";
    let path = source.toLowerCase().startsWith("file://") ? source.substring(7) : source;
    if (path.indexOf("%") >= 0) {
      try {
        path = decodeURIComponent(path);
      } catch (e) {
        return "";
      }
    }
    let dir = String(ImageCacheService.notificationsDir || "");
    if (dir !== "" && !dir.endsWith("/"))
      dir += "/";
    if (dir === "" || !path.startsWith(dir) || path.length <= dir.length || path.indexOf("..") >= 0)
      return "";
    return path;
  }

  function deleteCachedImageIfUnused(cachedImage) {
    const cachedPath = cachedImagePath(cachedImage);
    if (cachedPath === "")
      return;
    for (let i = 0; i < historyModel.count; i++) {
      const other = historyModel.get(i);
      if (other && cachedImagePath(other.cachedImage) === cachedPath)
        return;
    }
    for (let i = 0; i < popupModel.count; i++) {
      const other = popupModel.get(i);
      if (other && cachedImagePath(other.cachedImage) === cachedPath)
        return;
    }
    Quickshell.execDetached(["rm", "-f", cachedPath]);
  }

  function addToHistory(data) {
    const id = data.id;
    pendingHistoryData[id] = data;
    const generation = historyGeneration;
    // Defer list insertion to prevent re-entrant QML incubation crash.
    // See addPopup for full explanation.
    Qt.callLater(() => {
                   if (generation !== historyGeneration)
                     return;
                   const pending = pendingHistoryData[id];
                   if (!pending)
                     return;
                   delete pendingHistoryData[id];
                   const existingIndex = findHistoryIndex(id);
                   if (existingIndex >= 0) {
                     applyHistoryData(existingIndex, pending);
                     root.historyEntryUpdated();
                   } else {
                     historyModel.insert(0, pending);
                   }

                   while (historyModel.count > maxHistory) {
                     const old = historyModel.get(historyModel.count - 1);
                     const oldCachedImage = old ? String(old.cachedImage || "") : "";
                     const oldAppKey = old ? notificationAppKey(old) : "";
                     historyModel.remove(historyModel.count - 1);
                     deleteCachedImageIfUnused(oldCachedImage);
                     if (oldAppKey !== "")
                       clearAppExpansionIfEmpty(oldAppKey);
                   }
                   saveHistory();
                 });
  }

  // Persistence - History
  FileView {
    id: historyFileView
    path: historyFile
    printErrors: false
    onLoaded: loadHistory()
    onLoadFailed: error => {
      if (error === 2)
      writeAdapter();
    }

    JsonAdapter {
      id: adapter
      property var notifications: []
    }
  }

  Timer {
    id: saveTimer
    interval: 200
    onTriggered: performSaveHistory()
  }

  function saveHistory() {
    saveTimer.restart();
  }

  function performSaveHistory() {
    try {
      const items = [];
      for (var i = 0; i < historyModel.count; i++) {
        const n = historyModel.get(i);
        const copy = Object.assign({}, n);
        copy.timestamp = n.timestamp.getTime();
        items.push(copy);
      }
      adapter.notifications = items;
      historyFileView.writeAdapter();
    } catch (e) {
      Logger.e("Notifications", "Save history failed:", e);
    }
  }

  function loadHistory() {
    try {
      historyModel.clear();
      for (const item of adapter.notifications || []) {
        const time = new Date(item.timestamp);

        // Keep the cached sender image when it is a validated local source;
        // never fall back to the app icon or an arbitrary path.
        const originalImage = safeImageSource(item.originalImage);
        const cachedCandidate = safeImageSource(item.cachedImage);
        const cachedImage = cachedCandidate !== "" ? cachedCandidate : originalImage;
        const avatarCandidate = safeImageSource(item.avatarImage);
        const avatarImage = avatarCandidate !== "" ? avatarCandidate : cachedImage;

        const desktopEntry = String(item.desktopEntry || "").trim();
        const appName = String(item.appName || "");
        historyModel.append({
                              "id": item.id || "",
                              "summary": item.summary || "",
                              "summaryMarkdown": processNotificationMarkdown(item.summary || ""),
                              "body": item.body || "",
                              "bodyMarkdown": processNotificationMarkdown(item.body || ""),
                              "appName": appName,
                              "appKey": notificationAppKey({
                                                             "desktopEntry": desktopEntry,
                                                             "appKey": item.appKey || "",
                                                             "appName": appName
                                                           }),
                              "desktopEntry": desktopEntry,
                              "appIcon": getIcon(String(item.appIcon || "")),
                              "avatarImage": avatarImage,
                              "urgency": item.urgency < 0 || item.urgency > 2 ? 1 : item.urgency,
                              "timestamp": time,
                              "originalImage": originalImage,
                              "cachedImage": cachedImage,
                              "actionsJson": item.actionsJson || "[]",
                              "originalId": item.originalId || 0
                            });
      }
    } catch (e) {
      Logger.e("Notifications", "Load failed:", e);
    }
  }

  function loadState() {
    try {
      const notifState = ShellState.getNotificationsState();
      root.lastSeenTs = notifState.lastSeenTs || 0;

      // Migration is now handled in Settings.qml
      Logger.d("Notifications", "Loaded state from ShellState");
    } catch (e) {
      Logger.e("Notifications", "Load state failed:", e);
    }
  }

  function saveState() {
    try {
      ShellState.setNotificationsState({
                                         lastSeenTs: root.lastSeenTs
                                       });
      Logger.d("Notifications", "Saved state to ShellState");
    } catch (e) {
      Logger.e("Notifications", "Save state failed:", e);
    }
  }

  function updateLastSeenTs() {
    root.lastSeenTs = Time.timestamp * 1000;
    saveState();
  }

  // Utility functions
  function getAppName(name) {
    if (!name || name.trim() === "")
      return "Unknown";
    name = name.trim();

    if (name.includes(".") && (name.startsWith("com.") || name.startsWith("org.") || name.startsWith("io.") || name.startsWith("net."))) {
      const parts = name.split(".");
      let appPart = parts[parts.length - 1];

      if (!appPart || appPart === "app" || appPart === "desktop") {
        appPart = parts[parts.length - 2] || parts[0];
      }

      if (appPart)
        name = appPart;
    }

    if (name.includes(".")) {
      const parts = name.split(".");
      let displayName = parts[parts.length - 1];

      if (!displayName || /^\d+$/.test(displayName)) {
        displayName = parts[parts.length - 2] || parts[0];
      }

      if (displayName) {
        displayName = displayName.charAt(0).toUpperCase() + displayName.slice(1);
        displayName = displayName.replace(/([a-z])([A-Z])/g, '$1 $2');
        displayName = displayName.replace(/app$/i, '').trim();
        displayName = displayName.replace(/desktop$/i, '').trim();
        displayName = displayName.replace(/flatpak$/i, '').trim();

        if (!displayName) {
          displayName = parts[parts.length - 1].charAt(0).toUpperCase() + parts[parts.length - 1].slice(1);
        }
      }

      return displayName || name;
    }

    let displayName = name.charAt(0).toUpperCase() + name.slice(1);
    displayName = displayName.replace(/([a-z])([A-Z])/g, '$1 $2');
    displayName = displayName.replace(/app$/i, '').trim();
    displayName = displayName.replace(/desktop$/i, '').trim();

    return displayName || name;
  }

  function getIcon(icon) {
    const value = icon === undefined || icon === null ? "" : String(icon).trim();
    if (value === "")
      return "";
    const lower = value.toLowerCase();
    if (lower.startsWith("image://qsimage/") || lower.startsWith("image://icon/") || lower.startsWith("data:image/")) {
      if (value.indexOf("..") >= 0 || value.indexOf("\u0000") >= 0)
        return "";
      if (value.indexOf("%") >= 0) {
        try {
          if (decodeURIComponent(value).indexOf("..") >= 0)
            return "";
        } catch (e) {
          return "";
        }
      }
      return value;
    }
    if (value.startsWith("/") || lower.startsWith("file://")) {
      let path = lower.startsWith("file://") ? value.substring(7) : value;
      if (path.indexOf("%") >= 0) {
        try {
          path = decodeURIComponent(path);
        } catch (e) {
          return "";
        }
      }
      if (path.indexOf("..") >= 0 || path.indexOf("\u0000") >= 0)
        return "";
      const roots = ["/usr/share/icons/", "/usr/share/pixmaps/", "/usr/local/share/icons/", "/usr/local/share/pixmaps/", ImageCacheService.notificationsDir];
      for (let i = 0; i < roots.length; i++) {
        if (path.startsWith(roots[i]) && path.length > roots[i].length)
          return value;
      }
      return "";
    }
    if (isRemoteImageSource(value))
      return "";
    if (!ThemeIcons.iconExists(value))
      return "";
    return ThemeIcons.iconFromName(value);
  }

  function escapeHtml(text) {
    if (!text)
      return "";
    return text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
  }

  function sanitizeMarkdownUrl(url) {
    if (!url)
      return "";
    const trimmed = url.trim();
    if (trimmed === "")
      return "";
    const lower = trimmed.toLowerCase();
    if (lower.startsWith("http://") || lower.startsWith("https://") || lower.startsWith("mailto:")) {
      return encodeURI(trimmed);
    }
    return "";
  }

  function sanitizeMarkdown(text) {
    if (!text)
      return "";

    let input = String(text);

    // Strip images entirely
    input = input.replace(/!\[([^\]]*)\]\(([^)]+)\)/g, function (match, alt) {
      return alt ? alt : "";
    });

    // Extract links into placeholders
    const links = [];
    input = input.replace(/\[([^\]]+)\]\(([^)]+)\)/g, function (match, label, urlAndTitle) {
      const urlPart = (urlAndTitle || "").trim().split(/\s+/)[0] || "";
      const safeUrl = sanitizeMarkdownUrl(urlPart);
      const safeLabel = escapeHtml(label);
      if (!safeUrl)
        return safeLabel;
      const token = "__MDLINK_" + links.length + "__";
      links.push({
                   "label": safeLabel,
                   "url": safeUrl
                 });
      return token;
    });

    // Escape any remaining HTML
    input = escapeHtml(input);

    // Restore sanitized links
    for (let i = 0; i < links.length; i++) {
      const token = "__MDLINK_" + i + "__";
      const link = links[i];
      input = input.split(token).join("[" + link.label + "](" + link.url + ")");
    }

    return input;
  }

  function processNotificationText(text) {
    if (!text)
      return "";

    // Split by tags to process segments separately
    const parts = text.split(/(<[^>]+>)/);
    let result = "";
    const allowedTags = ["b", "i", "u", "a", "br"];

    for (let i = 0; i < parts.length; i++) {
      const part = parts[i];
      if (part.startsWith("<") && part.endsWith(">")) {
        const content = part.substring(1, part.length - 1);
        const firstWord = content.split(/[\s/]/).filter(s => s.length > 0)[0]?.toLowerCase();

        if (allowedTags.includes(firstWord)) {
          // Preserve valid HTML tag
          result += part;
        } else {
          // Unknown tag: drop tag without leaking attributes
          result += "";
        }
      } else {
        // Normal text: escape everything
        result += escapeHtml(part);
      }
    }
    return result;
  }

  function processNotificationMarkdown(text) {
    return sanitizeMarkdown(text);
  }

  function pauseTimeout(id) {
    const notifData = popupState[id];
    if (notifData && !notifData.metadata.paused) {
      notifData.metadata.paused = true;
      notifData.metadata.pauseTime = Date.now();
    }
  }

  function resumeTimeout(id) {
    const notifData = popupState[id];
    if (notifData && notifData.metadata.paused) {
      notifData.metadata.timestamp += Date.now() - notifData.metadata.pauseTime;
      notifData.metadata.paused = false;
    }
  }

  // Dismiss a popup notification (e.g. clicked close, swipe, or overflow).
  // Removes from popup list but KEEPS data for history.
  function dismissPopup(id) {
    const index = findPopupIndex(id);
    if (index >= 0) {
      popupModel.remove(index);
    }
    const state = popupState[id];
    if (state)
      state.dismissed = true;
  }

  function dismissOldestPopup() {
    if (popupModel.count > 0) {
      const lastNotif = popupModel.get(popupModel.count - 1);
      dismissPopup(lastNotif.id);
    }
  }

  function dismissAllPopups() {
    for (const id in popupState) {
      popupState[id].notification?.dismiss();
      popupState[id].watcher?.destroy();
    }
    popupModel.clear();
    popupState = {};
    quickshellIdToInternalId = {};
  }

  function invokeActionAndSuppressClose(id, actionId) {
    const notifData = popupState[id];
    const notification = notifData?.notification;
    const onClosed = notifData?.onClosed;
    let restoreClosedHandler = false;

    if (notification && onClosed) {
      try {
        // A successful action may synchronously close the notification. Disconnect
        // our close handler first so the popup is only dismissed by the action path.
        notification.closed.disconnect(onClosed);
        restoreClosedHandler = true;
      } catch (e) {}
    }

    const invoked = invokeAction(id, actionId);

    if (!invoked && restoreClosedHandler && notification && onClosed) {
      try {
        // If invoking the action failed, restore normal close handling for this popup.
        notification.closed.connect(onClosed);
      } catch (e) {}
    }

    return invoked;
  }

  function invokeAction(id, actionId) {
    let invoked = false;
    const notifData = popupState[id];

    if (notifData && notifData.notification) {
      const actionsToUse = (notifData.notification.actions && notifData.notification.actions.length > 0) ? notifData.notification.actions : (notifData.cachedActions || []);

      if (actionsToUse && actionsToUse.length > 0) {
        for (const item of actionsToUse) {
          const itemId = item.identifier;
          const actionObj = item.actionObject ? item.actionObject : item;

          if (itemId === actionId) {
            if (actionObj.invoke) {
              try {
                actionObj.invoke();
                invoked = true;
              } catch (e) {
                Logger.w("NotificationService", "invoke() failed, trying manual fallback: " + e);
                if (manualInvoke(notifData.metadata.originalId, itemId)) {
                  invoked = true;
                }
              }
            } else {
              if (manualInvoke(notifData.metadata.originalId, itemId)) {
                invoked = true;
              }
            }
            break;
          }
        }
      }

      if (!invoked && notifData.metadata.originalId) {
        Logger.w("NotificationService", "Action objects exhausted, trying manual invoke for id=" + id + " action=" + actionId);
        invoked = manualInvoke(notifData.metadata.originalId, actionId);
      }
    } else if (!notifData) {
      Logger.w("NotificationService", "No active notification data for id=" + id + ", searching history for manual invoke");
      for (var i = 0; i < historyModel.count; i++) {
        if (historyModel.get(i).id === id) {
          const histEntry = historyModel.get(i);
          if (histEntry.originalId) {
            invoked = manualInvoke(histEntry.originalId, actionId);
          }
          break;
        }
      }
    }

    if (!invoked) {
      Logger.w("NotificationService", "Failed to invoke action '" + actionId + "' for notification " + id);
      return false;
    }

    // Clear actions after use
    updateModel(popupModel, id, "actionsJson", "[]");
    updateModel(historyModel, id, "actionsJson", "[]");
    saveHistory();

    return true;
  }

  function manualInvoke(originalId, actionId) {
    if (!originalId) {
      return false;
    }

    try {
      // Construct the signal emission using dbus-send
      // dbus-send --session --type=signal /org/freedesktop/Notifications org.freedesktop.Notifications.ActionInvoked uint32:ID string:"KEY"
      const args = ["dbus-send", "--session", "--type=signal", "/org/freedesktop/Notifications", "org.freedesktop.Notifications.ActionInvoked", "uint32:" + originalId, "string:" + actionId];

      Quickshell.execDetached(args);
      return true;
    } catch (e) {
      Logger.e("NotificationService", "Manual invoke failed: " + e);
      return false;
    }
  }

  function focusSenderWindow(appName) {
    if (!appName || appName === "" || appName === "Unknown")
      return false;

    const normalizedName = appName.toLowerCase().replace(/\s+/g, "");

    for (var i = 0; i < CompositorService.windows.count; i++) {
      const win = CompositorService.windows.get(i);
      const winAppId = (win.appId || "").toLowerCase();

      const segments = winAppId.split(".");
      const lastSegment = segments[segments.length - 1] || "";

      if (winAppId === normalizedName || lastSegment === normalizedName || winAppId.includes(normalizedName) || normalizedName.includes(lastSegment)) {
        CompositorService.focusWindow(win);
        return true;
      }
    }

    Logger.d("NotificationService", "No window found for app: " + appName);
    return false;
  }

  function removeFromHistory(notificationId) {
    if (pendingHistoryData[notificationId])
      delete pendingHistoryData[notificationId];
    for (var i = 0; i < historyModel.count; i++) {
      const notif = historyModel.get(i);
      if (notif.id === notificationId) {
        const appKey = notificationAppKey(notif);
        const cachedImage = String(notif.cachedImage || "");
        historyModel.remove(i);
        deleteCachedImageIfUnused(cachedImage);
        clearAppExpansionIfEmpty(appKey);
        saveHistory();
        return true;
      }
    }
    return false;
  }

  function removeOldestHistory() {
    if (historyModel.count > 0) {
      const oldest = historyModel.get(historyModel.count - 1);
      const appKey = oldest ? notificationAppKey(oldest) : "";
      const cachedImage = oldest ? String(oldest.cachedImage || "") : "";
      historyModel.remove(historyModel.count - 1);
      deleteCachedImageIfUnused(cachedImage);
      if (appKey !== "")
        clearAppExpansionIfEmpty(appKey);
      saveHistory();
      return true;
    }
    return false;
  }

  function clearHistory() {
    try {
      Quickshell.execDetached(["sh", "-c", `rm -rf "${ImageCacheService.notificationsDir}"*`]);
    } catch (e) {
      Logger.e("Notifications", "Failed to clear cache directory:", e);
    }

    historyGeneration++;
    pendingHistoryData = ({});
    for (const id in quietImageHolds) {
      const hold = quietImageHolds[id];
      if (hold && hold.notification) {
        try {
          hold.notification.tracked = false;
        } catch (e) {}
      }
    }
    quietImageHolds = ({});
    historyModel.clear();
    expandedAppKeys = Object.create(null);
    saveHistory();
  }

  function getHistorySnapshot() {
    const items = [];
    for (var i = 0; i < historyModel.count; i++) {
      const entry = historyModel.get(i);
      items.push({
                   "id": entry.id,
                   "summary": entry.summary,
                   "body": entry.body,
                   "appName": entry.appName,
                   "appKey": notificationAppKey(entry),
                   "desktopEntry": entry.desktopEntry || "",
                   "appIcon": entry.appIcon || "",
                   "avatarImage": entry.avatarImage || "",
                   "urgency": entry.urgency,
                   "timestamp": entry.timestamp instanceof Date ? entry.timestamp.getTime() : entry.timestamp,
                   "originalImage": entry.originalImage,
                   "cachedImage": entry.cachedImage
                 });
    }
    return items;
  }

  // Signals
  signal animateAndRemove(string notificationId)

  onDoNotDisturbChanged: {
    ToastService.showNotice(doNotDisturb ? I18n.tr("toast.do-not-disturb.enabled") : I18n.tr("toast.do-not-disturb.disabled"), doNotDisturb ? I18n.tr("toast.do-not-disturb.enabled-desc") : I18n.tr("toast.do-not-disturb.disabled-desc"), doNotDisturb ? "bell-off" : "bell");
  }

  // Media toast functionality
  property string previousMediaTitle: ""
  property string previousMediaArtist: ""
  property bool previousMediaIsPlaying: false
  property bool mediaToastInitialized: false

  Timer {
    id: mediaToastInitTimer
    interval: 3000 // Wait 3 seconds after startup to avoid initial toast
    running: true
    onTriggered: {
      root.mediaToastInitialized = true;
      root.previousMediaTitle = MediaService.trackTitle;
      root.previousMediaArtist = MediaService.trackArtist;
      root.previousMediaIsPlaying = MediaService.isPlaying;
    }
  }

  Timer {
    id: mediaToastDebounce
    interval: 250 // Dynamic interval based on player
    onTriggered: {
      checkMediaToast();
    }
  }

  function checkMediaToast() {
    if (!Settings.data.notifications.enableMediaToast || !mediaToastInitialized)
      return;

    if (doNotDisturb || PowerProfileService.hydraPerformanceMode)
      return;

    // Re-evaluate player identity here to handle race conditions where
    // the identity wasn't updated yet when the timer started.
    const player = (MediaService.playerIdentity || "").toLowerCase();
    const browsers = ["firefox", "chromium", "chrome", "brave", "edge", "opera", "vivaldi", "zen"];
    const isBrowser = browsers.some(b => player.includes(b));

    // Safety check: If it's a browser, ensure we waited long enough.
    // If we started with a short interval (e.g. 250ms because we thought it was Spotify),
    // correct it now and wait the full duration.
    if (isBrowser && mediaToastDebounce.interval < 1500) {
      mediaToastDebounce.interval = 1500;
      mediaToastDebounce.restart();
      return;
    }

    const title = MediaService.trackTitle || "";
    const artist = MediaService.trackArtist || "";
    const isPlaying = MediaService.isPlaying;

    // Only show toast if something meaningful changed
    const titleChanged = title !== previousMediaTitle && title !== "";
    const playStateChanged = isPlaying !== previousMediaIsPlaying;
    const hasMedia = title !== "" || artist !== "";

    // Browser Specific Logic:
    // If a browser reports a new title but is PAUSED, ignore it.
    if (isBrowser && !isPlaying && titleChanged) {
      previousMediaTitle = title;
      previousMediaArtist = artist;
      previousMediaIsPlaying = isPlaying;
      return;
    }

    if (hasMedia && (titleChanged || playStateChanged)) {
      const icon = isPlaying ? "media-play" : "media-pause";
      let message = "";

      if (artist && title) {
        message = artist + " — " + title;
      } else if (title) {
        message = title;
      } else if (artist) {
        message = artist;
      }

      if (message !== "") {
        const toastTitle = isPlaying ? I18n.tr("common.play") : I18n.tr("common.pause");
        ToastService.showNotice(toastTitle, message, icon, 3000);
      }
    }

    previousMediaTitle = title;
    previousMediaArtist = artist;
    previousMediaIsPlaying = isPlaying;
  }

  Connections {
    target: MediaService

    function onTrackTitleChanged() {
      restartDebounce();
    }

    function onTrackArtistChanged() {
      restartDebounce();
    }

    function onIsPlayingChanged() {
      restartDebounce();
    }

    function onPlayerIdentityChanged() {
      restartDebounce();
    }
  }

  function restartDebounce() {
    const player = (MediaService.playerIdentity || "").toLowerCase();
    const browsers = ["firefox", "chromium", "chrome", "brave", "edge", "opera", "vivaldi"];
    const isBrowser = browsers.some(b => player.includes(b));

    // Use long delay for browsers to filter hover previews, short for music apps
    mediaToastDebounce.interval = isBrowser ? 1500 : 250;
    mediaToastDebounce.restart();
  }
}
