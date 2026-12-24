pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons

// Adapter for the external skwd-walld daemon (Deck beta.29 "wall" protocol).
// It speaks newline-delimited JSON-RPC over a Unix socket. Availability is
// false when the daemon is absent so WallpaperService can keep its native
// renderer as the fallback path.
Singleton {
  id: root

  readonly property string socketPath: {
    var override = Quickshell.env("SKWD_WALL_V2_SOCK");
    if (override && override.length > 0)
      return override;
    var runtime = Quickshell.env("XDG_RUNTIME_DIR");
    if (!runtime || runtime.length === 0)
      runtime = "/tmp";
    return runtime + "/skwd-wall-v2/wall.sock";
  }

  // 44 concrete transitions from wall-proto::transitions (plus "random" as a
  // selectable option). Only valid IDs are ever sent to wall.apply.
  readonly property var transitions: [
    "chromatic-bloom", "circle-crop", "colour-distance", "crossfade", "crosswarp",
    "crop-relay", "crosshatch", "directional", "directional-scaled", "directional-wipe",
    "fadecolor", "glitch", "glitch-displace", "heat-melt", "ink-splash",
    "inkwell-drop", "iris", "morph", "mosaic-tumble", "parametric-glitch",
    "paper-heart", "perlin", "pixelate", "pixelfade-wave", "plasma-flow",
    "photo-cutout", "polka-dots-curtain", "puzzle-right", "randomsquares", "sand-bloom",
    "sand-donut", "sand-galaxy", "sand-globe", "sand-helix", "sand-maelstrom",
    "sand-mobius", "sand-murmuration", "sand-tornado", "slat-turn", "smoke",
    "soft-warp-fade", "sunlit-arcade", "voronoi-shatter", "zoom-blur-pull"
  ]

  readonly property var transitionFamilies: ({
    "fade": ["colour-distance", "crossfade", "fadecolor", "perlin", "pixelfade-wave", "soft-warp-fade"],
    "wipe": ["circle-crop", "crosshatch", "directional", "directional-scaled", "directional-wipe", "iris", "polka-dots-curtain", "puzzle-right", "randomsquares"],
    "warp": ["crosswarp", "heat-melt", "morph", "zoom-blur-pull"],
    "break": ["chromatic-bloom", "glitch", "glitch-displace", "ink-splash", "inkwell-drop", "mosaic-tumble", "parametric-glitch", "pixelate", "plasma-flow", "smoke", "voronoi-shatter"],
    "sand": ["sand-bloom", "sand-donut", "sand-galaxy", "sand-globe", "sand-helix", "sand-maelstrom", "sand-mobius", "sand-murmuration", "sand-tornado"],
    "studio": ["crop-relay", "paper-heart", "photo-cutout", "slat-turn", "sunlit-arcade"]
  })

  property bool available: false
  property string version: ""
  property var capabilities: []
  property var outputs: []
  property var outputMap: ({})
  property string lastError: ""

  // Configured transition/duration are client preferences, persisted in
  // Settings and forwarded to wall.apply. Motion profile + reduced motion are
  // applied through effectiveDurationMs/buildApplyParams.
  property string transition: root._normalizeTransition(Settings.data.wallpaper.xwallpaperTransition)
  property int durationMs: root._normalizeDuration(Settings.data.wallpaper.xwallpaperDurationMs)
  // User intent, restored from Settings before the daemon handshake completes.
  property bool paused: !!Settings.data.wallpaper.xwallpaperPaused

  readonly property bool motionEnabled: Style.motionEnabled
  readonly property int effectiveDurationMs: {
    if (!Style.motionEnabled)
      return 0;
    var factor = 1.0;
    switch (Style.motionProfile) {
    case "minimal":
      factor = 0.5;
      break;
    case "fluid":
      factor = 0.9;
      break;
    case "expressive":
      factor = 1.1;
      break;
    case "liquid":
      factor = 1.2;
      break;
    default:
      factor = 1.0;
      break;
    }
    var speed = Style.motionTimeScale > 0 ? Style.motionTimeScale : 1.0;
    return Math.max(50, Math.min(10000, Math.round(root.durationMs * factor * speed)));
  }

  readonly property bool audioMute: !!Settings.data.wallpaper.xwallpaperMute
  readonly property int audioVolume: root._clampVolume(Settings.data.wallpaper.xwallpaperVolume)

  signal applied(var data)
  signal applyResult(var data)
  signal eventReceived(string name, var data)

  property bool _initialized: false
  // Policy/solid-color suspension requested by WallpaperService. Kept apart
  // from `paused` (the user's explicit preference) so restoring resumes per
  // that preference.
  property bool _suspended: false
  property bool _transportUp: false
  property bool _handshaking: false
  property bool _refreshQueued: false
  property bool _launching: false
  property double _lastLaunchAt: 0
  property int _nextId: 1
  property int _applySeq: 0
  property int _pendingCount: 0
  property int _applyCount: 0
  property bool _hasBinary: true
  property bool _hasSocket: false
  property int _reconnectBackoffMs: 3000
  property bool _loggedUnavailable: false
  property var _pending: ({})
  property var _applies: ({})
  readonly property int _requestTimeoutMs: 10000
  readonly property int _applyRequestTimeoutMs: 20000
  readonly property int _applyEventTimeoutMs: 5000
  readonly property int _applyTotalTimeoutMs: 26000

  // -------------------------------------------------------
  // Lifecycle / transport
  // -------------------------------------------------------
  function init() {
    if (root._initialized)
      return;
    root._initialized = true;
    root.paused = !!Settings.data.wallpaper.xwallpaperPaused;
    root._probeEnvironment();
  }

  function _probeEnvironment() {
    if (!root._initialized || environmentProbe.running || rpcSocket.connected)
      return;
    environmentProbe.running = true;
  }

  function _openSocket() {
    if (!root._initialized || rpcSocket.connected)
      return;
    rpcSocket.path = root.socketPath;
    rpcSocket.connected = true;
    connectGuard.restart();
  }

  function _scheduleReconnect(delayMs) {
    if (!root._initialized)
      return;
    var delay = delayMs !== undefined ? delayMs : root._reconnectBackoffMs;
    if (delay < 1000)
      delay = 1000;
    if (!root._hasBinary && delay < 15000)
      delay = 15000;
    reconnectTimer.stop();
    reconnectTimer.interval = delay;
    root._reconnectBackoffMs = Math.min(60000, Math.round(Math.max(root._reconnectBackoffMs, delay) * 1.6));
    reconnectTimer.restart();
  }

  function _handleSocketConnected() {
    root._transportUp = true;
    root._handshaking = true;
    root.lastError = "";
    root._reconnectBackoffMs = 3000;
    root._loggedUnavailable = false;
    connectGuard.stop();
    reconnectTimer.stop();
    Logger.i("XWallpaper", "Connected to socket", root.socketPath);
    // Subscribe first so apply_result events for our next apply are delivered.
    root.request("subscribe", {}, null);
    root.request("status", {}, function (result, error) {
      if (!root._transportUp)
        return;
      if (error || !result || result.ok === false) {
        root._failHandshake(error || "X-Wallpaper status failed");
        return;
      }
      if (result.protocol && result.protocol.name && result.protocol.name !== "skwd-wall") {
        root._failHandshake("Unsupported X-Wallpaper protocol: " + result.protocol.name);
        return;
      }
      root.version = String(result.version || "");
      root.capabilities = Array.isArray(result.capabilities) ? result.capabilities : [];
      root._handshaking = false;
      root.available = true;
      root.lastError = "";
      Logger.i("XWallpaper", "Daemon ready", root.version);
      root._refreshOutputs(null);
    });
  }

  function _failHandshake(message) {
    root.lastError = message || "X-Wallpaper handshake failed";
    if (!root._loggedUnavailable)
      Logger.w("XWallpaper", root.lastError);
    root._handshaking = false;
    root._transportUp = false;
    rpcSocket.connected = false;
    root._handleTransportLost();
  }

  function _handleSocketDisconnected() {
    if (!root._transportUp && !root.available && !root._handshaking)
      return;
    root._transportUp = false;
    root._handshaking = false;
    root._handleTransportLost();
  }

  function _handleTransportLost() {
    connectGuard.stop();
    var wasAvailable = root.available;
    root.available = false;
    root._failAllPending("X-Wallpaper daemon disconnected");
    root._failAllApplies("X-Wallpaper daemon disconnected");
    if (wasAvailable) {
      Logger.w("XWallpaper", "Daemon connection lost; native wallpaper fallback active");
      root._reconnectBackoffMs = 3000;
    }
    if (root._initialized && !rpcSocket.connected)
      root._scheduleReconnect();
  }

  function _failAllPending(reason) {
    var pending = root._pending;
    root._pending = {};
    root._pendingCount = 0;
    Object.keys(pending).forEach(function (key) {
      var entry = pending[key];
      if (entry)
        root._deliver(entry.callback, null, reason);
    });
  }

  function _failAllApplies(reason) {
    var applies = root._applies;
    root._applies = {};
    root._applyCount = 0;
    Object.keys(applies).forEach(function (key) {
      var op = applies[key];
      if (op)
        root._invokeApplyCallback(op.callback, null, reason);
    });
  }

  function _maybeLaunchDaemon() {
    if (!root._initialized || root._transportUp || root._launching || !root._hasBinary)
      return;
    var now = Date.now();
    if (now - root._lastLaunchAt < 20000)
      return;
    root._lastLaunchAt = now;
    root._launching = true;
    // Only launch when the daemon binary is installed and no other instance
    // is running. Never installs anything.
    Quickshell.execDetached(["sh", "-c", "if ! pgrep -x skwd-walld >/dev/null 2>&1; then nohup skwd-walld >/dev/null 2>&1 & fi"]);
    Qt.callLater(function () {
      root._launching = false;
    });
  }

  function _onEnvironmentProbe(mode) {
    if (!root._initialized || root._transportUp)
      return;
    var kind = String(mode || "").trim();
    root._hasSocket = kind === "socket";
    root._hasBinary = kind === "binary";
    if (kind === "socket") {
      root._loggedUnavailable = false;
      root._openSocket();
      return;
    }
    if (kind === "binary") {
      root._loggedUnavailable = false;
      root._maybeLaunchDaemon();
      root._scheduleReconnect(1500);
      return;
    }
    if (!root._loggedUnavailable) {
      root._loggedUnavailable = true;
      Logger.i("XWallpaper", "Daemon not installed; keeping native wallpaper");
    }
    // Slow polling: pick up an externally started daemon without spamming
    // failed socket connects or launches while the binary is absent.
    root._scheduleReconnect(30000);
  }

  // -------------------------------------------------------
  // JSON-RPC transport
  // -------------------------------------------------------
  function _timeoutFor(method) {
    if (method === "wall.apply")
      return root._applyRequestTimeoutMs;
    if (method === "wall.list" || method === "wall.outputs" || method === "wall.monitors")
      return 12000;
    return root._requestTimeoutMs;
  }

  function request(method, params, callback) {
    if (typeof method !== "string" || method.length === 0) {
      root._deliver(callback, null, "Invalid X-Wallpaper request method");
      return -1;
    }
    if (!rpcSocket.connected || !root._transportUp) {
      root._deliver(callback, null, "X-Wallpaper daemon unavailable");
      return -1;
    }
    var id = root._nextId++;
    var payload = {
      "method": method,
      "params": (params === undefined || params === null) ? {} : params,
      "id": id
    };
    root._pending[id] = {
      "callback": callback,
      "method": method,
      "deadline": Date.now() + root._timeoutFor(method)
    };
    root._pendingCount = Object.keys(root._pending).length;
    rpcSocket.write(JSON.stringify(payload) + "\n");
    rpcSocket.flush();
    return id;
  }

  function _deliver(callback, result, error) {
    if (typeof callback !== "function")
      return;
    try {
      callback(result === undefined ? null : result, error || "");
    } catch (e) {
      Logger.w("XWallpaper", "Request callback failed:", e);
    }
  }

  function _invokeApplyCallback(callback, result, error) {
    root._deliver(callback, result, error);
  }

  function _onLine(line) {
    var text = String(line || "").trim();
    if (text.length === 0)
      return;
    var message;
    try {
      message = JSON.parse(text);
    } catch (e) {
      Logger.w("XWallpaper", "Ignoring malformed daemon line:", e);
      return;
    }
    if (!message || typeof message !== "object")
      return;
    if (message.id !== undefined && message.id !== null && (message.result !== undefined || message.error !== undefined)) {
      root._onResponse(message);
      return;
    }
    if (typeof message.event === "string") {
      root._onEvent(message.event, message.data || {});
    }
  }

  function _onResponse(message) {
    var id = message.id;
    var entry = root._pending[id];
    if (!entry)
      return;
    delete root._pending[id];
    root._pendingCount = Object.keys(root._pending).length;
    if (message.error) {
      var errText = "";
      if (typeof message.error === "string")
        errText = message.error;
      else
        errText = message.error.message || JSON.stringify(message.error);
      root._deliver(entry.callback, null, errText || "X-Wallpaper request failed");
      return;
    }
    root._deliver(entry.callback, message.result === undefined ? null : message.result, "");
  }

  function _onEvent(name, data) {
    if (name === "skwd.wall.apply_result")
      root._onApplyResult(data || {});
    else if (name === "skwd.wall.outputs_changed")
      root._queueRefreshOutputs();
    else if (name === "skwd.wall.playback")
      root._queueRefreshOutputs();
    if (name === "skwd.wall.applied")
      root.applied(data || {});
    root.eventReceived(name, data || {});
  }

  function _queueRefreshOutputs() {
    if (root._refreshQueued)
      return;
    root._refreshQueued = true;
    Qt.callLater(function () {
      root._refreshQueued = false;
      root._refreshOutputs();
    });
  }

  // -------------------------------------------------------
  // Outputs, pause, audio, transition configuration
  // -------------------------------------------------------
  function outputForScreen(screenName) {
    if (!screenName)
      return null;
    var byName = root.outputMap[screenName];
    if (byName)
      return byName;
    for (var i = 0; i < root.outputs.length; i++) {
      var out = root.outputs[i];
      if (!out)
        continue;
      if (out.monitor === screenName || out.target === screenName)
        return out;
    }
    return null;
  }

  function _refreshOutputs(callback) {
    if (!rpcSocket.connected || !root._transportUp) {
      if (typeof callback === "function")
        callback();
      return;
    }
    root.request("wall.outputs", {}, function (result, error) {
      if (!error && result && Array.isArray(result.outputs)) {
        root.outputs = result.outputs;
        var map = {};
        result.outputs.forEach(function (out) {
          if (out && out.name)
            map[out.name] = out;
        });
        root.outputMap = map;
        root._applyPersistedPause(false);
      } else if (error) {
        Logger.w("XWallpaper", "wall.outputs failed:", error);
      }
      if (typeof callback === "function")
        callback();
    });
  }

  function _applyPersistedPause(force) {
    if (!root.available || !root._transportUp)
      return;
    // `paused` is the explicit user preference; suspension is an independent
    // override that must not edit Settings or `paused`.
    root.paused = !!Settings.data.wallpaper.xwallpaperPaused;
    var desired = root.paused || root._suspended;
    var needsRequest = !!force;
    if (!needsRequest) {
      // manual_paused is user intent; paused may also reflect automatic
      // battery/power pauses, which must not flip the Hydra pause switch.
      for (var i = 0; i < root.outputs.length; i++) {
        var out = root.outputs[i];
        if (!out || out.connected === false)
          continue;
        var manualPaused = !!out.manual_paused;
        if (root._suspended) {
          // Suspension must cover every output so nothing keeps covering the
          // native solid/policy surface after a reconnect.
          if (!manualPaused) {
            needsRequest = true;
            break;
          }
        } else if (desired) {
          if (out.type !== "video" && out.type !== "we")
            continue;
          if (!manualPaused) {
            needsRequest = true;
            break;
          }
        } else if (manualPaused) {
          needsRequest = true;
          break;
        }
      }
    }
    if (needsRequest)
      root._sendPaused(desired, null);
  }

  function _sendPaused(pause, callback) {
    var target = !!pause;
    root.request("wall.set_paused", {
                   "paused": target,
                   "output": "*"
                 }, function (result, error) {
                   if (error || !result) {
                     if (typeof callback === "function")
                       callback(false, error || "Failed to update X-Wallpaper pause state");
                     return;
                   }
                   // Never copy manual_paused back into `paused`: a suspension
                   // request also sets it on the daemon side.
                   if (typeof callback === "function")
                     callback(true, "");
                 });
  }

  function setSuspended(suspend) {
    var target = !!suspend;
    if (root._suspended === target)
      return;
    root._suspended = target;
    if (!root.available || !root._transportUp)
      return;
    root._applyPersistedPause(true);
  }

  function setPaused(pause) {
    var target = !!pause;
    var previous = root.paused;
    root.paused = target;
    Settings.data.wallpaper.xwallpaperPaused = target;
    if (!root.available || !root._transportUp)
      return;
    if (root._suspended)
      return;
    root._sendPaused(target, function (ok, error) {
      if (!ok) {
        root.paused = previous;
        Settings.data.wallpaper.xwallpaperPaused = previous;
        root.lastError = error || "Failed to update X-Wallpaper pause state";
        Logger.w("XWallpaper", root.lastError);
      }
    });
  }

  function setAudio(mute, volume, outputs) {
    var m = !!mute;
    var v = root._clampVolume(volume);
    Settings.data.wallpaper.xwallpaperMute = m;
    Settings.data.wallpaper.xwallpaperVolume = v;
    if (!root.available || !root._transportUp)
      return;
    var params = {
      "mute": m,
      "volume": v
    };
    if (Array.isArray(outputs) && outputs.length > 0)
      params.outputs = outputs;
    root.request("wall.set_audio", params, function (result, error) {
      if (error) {
        root.lastError = error;
        Logger.w("XWallpaper", "wall.set_audio failed:", error);
        return;
      }
      root._refreshOutputs();
    });
  }

  function _clampVolume(value) {
    var v = Math.round(Number(value));
    if (!isFinite(v))
      return 100;
    return Math.max(0, Math.min(100, v));
  }

  function _clampDuration(value) {
    var d = Math.round(Number(value));
    if (!isFinite(d))
      return 900;
    return Math.max(50, Math.min(10000, d));
  }

  function _normalizeDuration(value) {
    return root._clampDuration(value);
  }

  function _normalizeTransition(value) {
    return root.isTransitionId(value) ? value : "crossfade";
  }

  function isTransitionId(id) {
    if (typeof id !== "string" || id.length === 0)
      return false;
    if (id === "random")
      return true;
    return root.transitions.indexOf(id) !== -1;
  }

  function setTransition(id, ms) {
    if (!root.isTransitionId(id)) {
      root.lastError = "Unknown X-Wallpaper transition: " + String(id);
      Logger.w("XWallpaper", root.lastError);
      return;
    }
    var duration = root._clampDuration(ms === undefined || ms === null ? root.durationMs : ms);
    Settings.data.wallpaper.xwallpaperTransition = id;
    Settings.data.wallpaper.xwallpaperDurationMs = duration;
  }

  function _localPath(path) {
    if (!path || typeof path !== "string")
      return "";
    if (path.startsWith("file://")) {
      try {
        return decodeURIComponent(path.substring(7));
      } catch (e) {
        return path.substring(7);
      }
    }
    return path;
  }

  function buildApplyParams(path, output) {
    var normalized = root._localPath(path);
    var lower = normalized.toLowerCase();
    var isVideo = /\.(webm|mp4|mkv|mov)$/.test(lower);
    var target = (output === undefined || output === null || output === "") ? "*" : String(output);
    var params = {
      "type": isVideo ? "video" : "static",
      "path": normalized,
      "output": target,
      "mute": root.audioMute,
      "volume": root.audioVolume
    };
    var trans = root.transition;
    var effectiveDuration = root.effectiveDurationMs;
    if (!Style.motionEnabled || effectiveDuration <= 0) {
      params["transition"] = false;
      params["no_transition"] = true;
    } else if (trans === "random" || root.transitions.indexOf(trans) !== -1) {
      params["transition"] = true;
      params["transition_shader"] = trans;
      params["transition_duration_ms"] = effectiveDuration;
    } else {
      params["transition"] = false;
      params["no_transition"] = true;
    }
    return params;
  }

  // -------------------------------------------------------
  // Confirmed application (RPC response + apply_result event)
  // -------------------------------------------------------
  function _outputsOverlap(a, b) {
    if (!a || !b)
      return true;
    return a === "*" || b === "*" || a === b;
  }

  function apply(params, callback) {
    if (!rpcSocket.connected || !root._transportUp) {
      root._invokeApplyCallback(callback, null, "X-Wallpaper daemon unavailable");
      return 0;
    }
    var output = (params && typeof params.output === "string" && params.output.length > 0) ? params.output : "*";
    // Supersede earlier in-flight applies that target an overlapping output.
    Object.keys(root._applies).forEach(function (key) {
      var previous = root._applies[key];
      if (!previous)
        return;
      if (root._outputsOverlap(previous.output, output)) {
        delete root._applies[key];
        root._applyCount = Object.keys(root._applies).length;
        root._invokeApplyCallback(previous.callback, null, "superseded");
      }
    });
    var token = ++root._applySeq;
    var op = {
      "token": token,
      "requestId": 0,
      "output": output,
      "callback": callback,
      "rpcDone": false,
      "rpcResult": null,
      "eventSeen": false,
      "eventOk": false,
      "eventData": null,
      "eventDeadline": 0,
      "deadline": Date.now() + root._applyTotalTimeoutMs
    };
    var reqId = root.request("wall.apply", params || {}, function (result, error) {
      var active = root._applies[op.requestId];
      if (!active || active !== op)
        return;
      if (error) {
        root._settleApply(op.requestId, false, null, error);
        return;
      }
      op.rpcDone = true;
      op.rpcResult = result || {};
      if (op.rpcResult.noop === true && op.rpcResult.locked !== undefined && op.rpcResult.locked !== null && op.rpcResult.locked !== "") {
        root._settleApply(op.requestId, false, null, "Output is locked in X-Wallpaper: " + String(op.rpcResult.locked));
        return;
      }
      if (op.eventSeen) {
        if (op.eventOk)
          root._settleApply(op.requestId, true, op.rpcResult, "");
        else
          root._settleApply(op.requestId, false, null, "X-Wallpaper application rejected");
      } else {
        op.eventDeadline = Date.now() + root._applyEventTimeoutMs;
      }
    });
    if (reqId <= 0) {
      root._invokeApplyCallback(callback, null, root.lastError || "Failed to send X-Wallpaper apply");
      return 0;
    }
    op.requestId = reqId;
    root._applies[reqId] = op;
    root._applyCount = Object.keys(root._applies).length;
    return token;
  }

  function _onApplyResult(data) {
    var requestId = data && data.request_id !== undefined ? data.request_id : null;
    if (requestId !== null) {
      var op = root._applies[requestId];
      if (op) {
        op.eventSeen = true;
        op.eventData = data;
        if (data.ok === false) {
          root._settleApply(requestId, false, null, data.detail || "X-Wallpaper application failed");
        } else {
          op.eventOk = true;
          if (op.rpcDone)
            root._settleApply(requestId, true, op.rpcResult, "");
        }
      }
    }
    root.applyResult(data || {});
  }

  function _settleApply(requestId, ok, result, error) {
    var op = root._applies[requestId];
    if (!op)
      return;
    delete root._applies[requestId];
    root._applyCount = Object.keys(root._applies).length;
    if (ok) {
      root.lastError = "";
      // A fresh apply may resume playback; restore the user's pause intent.
      root._applyPersistedPause(true);
      root._invokeApplyCallback(op.callback, {
                                  "rpc": result,
                                  "event": op.eventData
                                }, "");
    } else {
      root.lastError = error || "X-Wallpaper application failed";
      root._invokeApplyCallback(op.callback, null, root.lastError);
    }
  }

  function _checkTimeouts() {
    var now = Date.now();
    Object.keys(root._pending).forEach(function (key) {
      var entry = root._pending[key];
      if (!entry || now <= entry.deadline)
        return;
      delete root._pending[key];
      root._pendingCount = Object.keys(root._pending).length;
      root._deliver(entry.callback, null, "X-Wallpaper request timed out: " + entry.method);
    });
    Object.keys(root._applies).forEach(function (key) {
      var op = root._applies[key];
      if (!op)
        return;
      if (!op.rpcDone && now > op.deadline) {
        root._settleApply(key, false, null, "X-Wallpaper apply timed out");
      } else if (op.rpcDone && op.eventDeadline > 0 && now > op.eventDeadline) {
        root._settleApply(key, false, null, "Timed out waiting for X-Wallpaper application confirmation");
      } else if (now > op.deadline && !op.eventSeen) {
        root._settleApply(key, false, null, "X-Wallpaper apply timed out");
      }
    });
  }

  Process {
    id: environmentProbe

    running: false
    command: ["sh", "-c", "if test -S \"$1\"; then printf 'socket\\n'; elif command -v skwd-walld >/dev/null 2>&1; then printf 'binary\\n'; else printf 'none\\n'; fi", "sh", root.socketPath]
    stdout: StdioCollector {}

    onExited: function (exitCode) {
      root._onEnvironmentProbe(exitCode === 0 ? environmentProbe.stdout.text : "none");
    }
  }

  Socket {
    id: rpcSocket

    parser: SplitParser {
      onRead: line => root._onLine(line)
    }

    onConnectionStateChanged: {
      if (connected)
        root._handleSocketConnected();
      else
        root._handleSocketDisconnected();
    }

    onError: function (error) {
      if (root._transportUp || root.available || root._handshaking) {
        root._transportUp = false;
        root._handshaking = false;
        root.available = false;
        root._handleTransportLost();
      } else if (root._initialized && !reconnectTimer.running) {
        root._scheduleReconnect();
      }
    }
  }

  Timer {
    id: reconnectTimer
    interval: 3000
    repeat: false
    running: false
    onTriggered: {
      if (rpcSocket.connected || !root._initialized)
        return;
      if (!root._hasSocket && !root._hasBinary) {
        root._probeEnvironment();
        return;
      }
      if (!root._transportUp && root._hasBinary) {
        root._maybeLaunchDaemon();
      }
      root._openSocket();
    }
  }

  Timer {
    id: connectGuard
    interval: 1800
    repeat: false
    onTriggered: {
      if (!rpcSocket.connected) {
        rpcSocket.connected = false;
        if (!root._transportUp)
          root._handleTransportLost();
      }
    }
  }

  Timer {
    id: timeoutTimer
    interval: 500
    repeat: true
    running: rpcSocket.connected || root._pendingCount > 0 || root._applyCount > 0
    onTriggered: root._checkTimeouts()
  }

  Connections {
    target: Settings

    function onSettingsLoaded() {
      root.paused = !!Settings.data.wallpaper.xwallpaperPaused;
      if (root.available)
        root._applyPersistedPause(false);
    }
  }

  Component.onCompleted: root.init()
}
