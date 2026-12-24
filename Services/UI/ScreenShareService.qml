pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Services.Compositor

Singleton {
  id: root
  property string token: ""
  property var request: null
  property var panel: null
  property var selections: []
  property bool dynamic: false
  property bool responding: false
  readonly property bool active: request !== null
  readonly property bool canDynamic: selections.length === 1 && !!selections[0] && selections[0].kind !== "region"

  function open(path, id) {
    if (token || !path.startsWith((Quickshell.env("XDG_RUNTIME_DIR") || "") + "/hydra-share-"))
      return "busy";
    token = id;
    responding = false;
    dynamic = false;
    connection.path = path;
    connection.connected = true;
    connectDeadline.restart();
    return "ok";
  }
  function reset() {
    connectDeadline.stop();
    const oldPanel = panel;
    panel = null;
    request = null;
    selections = [];
    dynamic = false;
    token = "";
    connection.connected = false;
    if (oldPanel?.isPanelOpen) oldPanel.closeImmediately();
  }
  function respond(values) {
    if (!token || responding) return;
    responding = true;
    const list = Array.isArray(values) ? values : selections;
    const useDynamic = !!dynamic && list.length === 1 && !!list[0] && list[0].kind !== "region";
    dynamic = false;
    connection.write(JSON.stringify({token: token, selections: list, dynamic: useDynamic}) + "\n");
    connection.flush();
    const oldPanel = panel;
    panel = null;
    request = null;
    if (oldPanel?.isPanelOpen) oldPanel.closeImmediately();
    // Keep the connection alive until the helper receives and closes it.
  }
  function cancel() { respond([]); }
  function resetDynamic() {
    if (dynamic) dynamic = false;
  }
  function setDynamic(enabled) {
    dynamic = enabled === true && canDynamic;
  }
  function clearSelection() {
    dynamic = false;
    selections = [];
  }
  function selected(kind, value) {
    return selections.some(row => row.kind === kind && (row.output || row.identifier) === value);
  }
  function removeSelection(index) {
    if (!request || index < 0 || index >= selections.length) return;
    dynamic = false;
    selections = selections.slice(0, index).concat(selections.slice(index + 1));
  }
  function toggle(kind, value) {
    if (!request || (kind !== "monitor" && kind !== "window")) return;
    const entry = kind === "monitor" ? {kind: kind, output: value} : {kind: kind, identifier: value};
    dynamic = false;
    if (!request.multiple) {
      selections = [entry];
    } else if (selected(kind, value)) {
      selections = selections.filter(row => !(row.kind === kind && (row.output || row.identifier) === value));
    } else {
      selections = selections.concat([entry]);
    }
  }
  function setRegion(selection) {
    if (!request || !selection || selection.kind !== "region") return false;
    const types = request.types || [];
    if (!types.includes("monitor") || request.region !== true) return false;
    const output = String(selection.output || "");
    const x = Math.round(Number(selection.x) || 0);
    const y = Math.round(Number(selection.y) || 0);
    const width = Math.round(Number(selection.width) || 0);
    const height = Math.round(Number(selection.height) || 0);
    if (!output || width <= 0 || height <= 0) return false;
    dynamic = false;
    const region = {kind: "region", output: output, x: x, y: y, width: width, height: height};
    if (!request.multiple) {
      selections = [region];
    } else if (!selections.some(row => row.kind === "region" && row.output === output
        && row.x === x && row.y === y && row.width === width && row.height === height)) {
      selections = selections.concat([region]);
    }
    return true;
  }
  function receive(line) {
    try {
      const payload = JSON.parse(line);
      if (payload.token !== token || !payload.request || request) { reset(); return; }
      const screen = CompositorService.getFocusedScreen() || PanelService.findScreenForPanels();
      const target = PanelService.getPanel("screenSharePanel", screen);
      if (!target || PanelService.modalOpen) { reset(); return; }
      request = payload.request;
      connectDeadline.stop();
      selections = [];
      dynamic = false;
      panel = target;
      target.open();
    } catch (error) { reset(); }
  }
  Socket {
    id: connection
    parser: SplitParser { onRead: line => root.receive(line) }
    onConnectionStateChanged: { if (!connected && root.token) root.reset(); }
    // Quickshell still owns the socket during error delivery. Disconnecting
    // synchronously here races its PeerClosedError cleanup.
    onError: {
      const failedToken = root.token;
      Qt.callLater(() => {
        if (failedToken && root.token === failedToken)
          root.reset();
      });
    }
  }
  Timer { id: connectDeadline; interval: 3000; onTriggered: root.reset() }
  Timer {
    interval: 1000
    repeat: true
    running: connection.connected && root.token !== ""
    onTriggered: {
      connection.write(JSON.stringify({token: root.token, alive: true}) + "\n");
      connection.flush();
    }
  }
}
