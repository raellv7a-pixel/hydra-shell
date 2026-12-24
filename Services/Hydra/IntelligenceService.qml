pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons

Singleton {
  id: root

  readonly property string script: Quickshell.shellDir + "/Scripts/python/hydra_intelligence.py"

  property bool loaded: false
  property bool statusLoading: false
  property bool tasksLoading: false
  property bool ready: false
  property var agents: []
  property string vault: ""
  property var health: []
  property bool prowl: false
  property var tasks: []
  property string statusError: ""
  property string tasksError: ""

  property bool actionBusy: false
  property string activeAction: ""
  property string actionMessage: ""
  property string actionError: ""

  property string doctorOutput: ""
  property string doctorError: ""

  property bool askBusy: false
  property string askOutput: ""
  property string askError: ""

  property bool resumeBusy: false
  property string resumeOutput: ""
  property string resumeError: ""
  property string resumingId: ""

  property string pendingAskText: ""
  property string pendingAgentText: ""

  property bool _refreshQueued: false
  property var _queue: []
  property var _currentAction: null
  property bool _refreshAfterActions: false

  signal askFinished(bool ok, string output)
  signal askRequested(string text)
  signal agentConsentRequested(string text)

  function _cleanError(primary, secondary) {
    let text = String(primary || "").trim();
    if (text === "")
      text = String(secondary || "").trim();
    if (text === "")
      return "";
    const lines = text.split(/\r?\n/).map(line => line.trim()).filter(line => line.length > 0);
    return lines.length > 0 ? lines[lines.length - 1] : text;
  }

  function _failureText(primary, secondary) {
    const raw = root._cleanError(primary, secondary);
    if (raw === "")
      return I18n.tr("panels.intelligence.error-request");
    if (raw.startsWith("{")) {
      try {
        const payload = JSON.parse(raw);
        if (payload && typeof payload.error === "string" && payload.error.trim() !== "")
          return payload.error.trim();
      } catch (error) {}
    }
    return raw;
  }

  function _formatDoctorOutput(text) {
    const raw = String(text || "").trim();
    if (!raw.startsWith("{"))
      return null;
    let payload = null;
    try {
      payload = JSON.parse(raw);
    } catch (error) {
      return null;
    }
    if (!payload || typeof payload !== "object" || !Array.isArray(payload.checks))
      return null;
    const lines = [];
    if (typeof payload.vault === "string" && payload.vault !== "")
      lines.push(I18n.tr("panels.intelligence.vault", { "path": payload.vault }));
    for (let i = 0; i < payload.checks.length; i++) {
      const check = payload.checks[i];
      if (!check || typeof check !== "object")
        continue;
      const status = check.ok === true ? I18n.tr("panels.intelligence.health-ok") : I18n.tr("panels.intelligence.health-failed");
      const name = typeof check.name === "string" ? check.name : "";
      const detail = typeof check.detail === "string" ? check.detail : "";
      lines.push("[" + status + "] " + name + (detail !== "" ? ": " + detail : ""));
    }
    return lines.join("\n");
  }

  function _formatAskOutput(text) {
    const raw = String(text || "").trim();
    if (!raw.startsWith("{"))
      return raw;
    try {
      const payload = JSON.parse(raw);
      if (payload && typeof payload.answer === "string" && payload.answer.trim() !== "")
        return payload.answer.trim();
    } catch (error) {}
    return raw;
  }

  function _formatResumeOutput(text) {
    const raw = String(text || "").trim();
    if (!raw.startsWith("{"))
      return raw;
    let payload = null;
    try {
      payload = JSON.parse(raw);
    } catch (error) {
      return raw;
    }
    if (!payload || typeof payload !== "object" || !payload.handoff || typeof payload.handoff !== "object")
      return raw;
    const handoff = payload.handoff;
    const lines = [];
    const header = [String(payload.id || ""), String(payload.title || "")].filter(value => value !== "").join(" · ");
    if (header !== "" || typeof payload.state === "string") {
      const state = typeof payload.state === "string" ? I18n.tr("panels.intelligence.resume-state", { "state": payload.state }) : "";
      lines.push([header, state].filter(value => value !== "").join(" · "));
    }
    if (typeof handoff.objective === "string" && handoff.objective !== "")
      lines.push(I18n.tr("panels.intelligence.resume-objective", { "objective": handoff.objective }));
    const fields = [["evidence", "panels.intelligence.resume-evidence"], ["changes", "panels.intelligence.resume-changes"], ["results", "panels.intelligence.resume-results"], ["constraints", "panels.intelligence.resume-constraints"], ["next_steps", "panels.intelligence.resume-next-steps"]];
    for (let i = 0; i < fields.length; i++) {
      const values = handoff[fields[i][0]];
      if (Array.isArray(values) && values.length > 0)
        lines.push(I18n.tr(fields[i][1], { "items": values.join("; ") }));
    }
    if (typeof payload.interruption_reason === "string" && payload.interruption_reason !== "")
      lines.push(I18n.tr("panels.intelligence.resume-interruption", { "reason": payload.interruption_reason }));
    return lines.length > 0 ? lines.join("\n") : raw;
  }

  function _normalizeAgents(value) {
    if (!Array.isArray(value))
      return [];
    const result = [];
    for (let i = 0; i < value.length; i++) {
      const agent = value[i];
      if (!agent || typeof agent !== "object")
        continue;
      const id = typeof agent.id === "string" ? agent.id.trim() : "";
      if (id === "")
        continue;
      const name = typeof agent.name === "string" ? agent.name.trim() : "";
      result.push({
                    "id": id,
                    "name": name !== "" ? name : id,
                    "present": agent.present === true,
                    "wired": agent.wired === true
                  });
    }
    return result;
  }

  function _normalizeHealth(value) {
    if (!Array.isArray(value))
      return [];
    const result = [];
    for (let i = 0; i < value.length; i++) {
      const entry = value[i];
      if (!entry || typeof entry !== "object")
        continue;
      result.push({
                    "name": typeof entry.name === "string" ? entry.name : "",
                    "ok": entry.ok === true,
                    "detail": typeof entry.detail === "string" ? entry.detail : ""
                  });
    }
    return result;
  }

  function _normalizeTasks(value) {
    if (!Array.isArray(value))
      return [];
    const result = [];
    for (let i = 0; i < value.length; i++) {
      const task = value[i];
      if (!task || typeof task !== "object")
        continue;
      const id = typeof task.id === "string" ? task.id.trim() : String(task.id ?? "").trim();
      if (id === "")
        continue;
      const title = typeof task.title === "string" ? task.title.trim() : "";
      result.push({
                    "id": id,
                    "title": title !== "" ? title : id,
                    "state": typeof task.state === "string" ? task.state : ""
                  });
    }
    return result;
  }

  function refresh() {
    if (statusProcess.running || tasksProcess.running) {
      root._refreshQueued = true;
      return;
    }
    root._refreshQueued = false;
    root.statusLoading = true;
    root.tasksLoading = true;
    statusProcess.running = true;
    tasksProcess.running = true;
  }

  function _finishRefresh() {
    if (statusProcess.running || tasksProcess.running)
      return;
    root.loaded = true;
    if (root._refreshQueued) {
      root._refreshQueued = false;
      root.refresh();
    }
  }

  function _applyStatusFailure(message) {
    root.ready = false;
    root.agents = [];
    root.vault = "";
    root.health = [];
    root.prowl = false;
    root.statusError = message;
  }

  function _applyStatusPayload(payload) {
    root.ready = payload.ready === true;
    root.agents = root._normalizeAgents(payload.agents);
    root.vault = typeof payload.vault === "string" ? payload.vault : "";
    root.health = root._normalizeHealth(payload.health);
    root.prowl = payload.prowl === true;
    root.statusError = "";
  }

  function _applyStatusText(text) {
    let payload = null;
    try {
      payload = JSON.parse(String(text || ""));
    } catch (error) {
      payload = null;
    }
    if (!payload || typeof payload !== "object" || Array.isArray(payload)) {
      root._applyStatusFailure(I18n.tr("panels.intelligence.error-invalid-response"));
      return;
    }
    root._applyStatusPayload(payload);
  }

  function _applyTasksText(text) {
    let payload = null;
    try {
      payload = JSON.parse(String(text || ""));
    } catch (error) {
      payload = null;
    }
    if (!Array.isArray(payload)) {
      root.tasks = [];
      root.tasksError = I18n.tr("panels.intelligence.error-invalid-response");
      return;
    }
    root.tasks = root._normalizeTasks(payload);
    root.tasksError = "";
  }

  function _enqueue(kind, args) {
    root._queue = root._queue.concat([{
                                         "kind": kind,
                                         "args": args
                                       }]);
    if (!root.actionBusy)
      root._runNextAction();
  }

  function _runNextAction() {
    if (actionProcess.running)
      return;
    if (root._queue.length === 0) {
      root.actionBusy = false;
      root.activeAction = "";
      root._currentAction = null;
      if (root._refreshAfterActions) {
        root._refreshAfterActions = false;
        root.refresh();
      }
      return;
    }
    const next = root._queue[0];
    root._queue = root._queue.slice(1);
    root._currentAction = next;
    root.activeAction = next.kind;
    root.actionBusy = true;
    actionProcess.command = ["python3", root.script].concat(next.args);
    actionProcess.running = true;
  }

  function _actionExited(code, output, failure) {
    const item = root._currentAction;
    root._currentAction = null;
    if (!item) {
      root._runNextAction();
      return;
    }
    if (item.kind === "doctor") {
      const formatted = root._formatDoctorOutput(output);
      if (formatted !== null) {
        root.doctorOutput = formatted;
        root.doctorError = "";
      } else if (code === 0) {
        root.doctorOutput = String(output || "").trim();
        root.doctorError = "";
      } else {
        root.doctorOutput = "";
        root.doctorError = root._failureText(failure, output);
      }
    } else if (code !== 0) {
      root.actionError = root._failureText(failure, output);
      root._refreshAfterActions = true;
      root._queue = [];
    } else if (item.kind === "index") {
      root.actionMessage = I18n.tr("panels.intelligence.index-done");
      root._refreshAfterActions = true;
    } else if (item.kind === "wire") {
      root.actionMessage = I18n.tr("panels.intelligence.wire-done");
      root._refreshAfterActions = true;
    } else if (item.kind === "unwire") {
      root.actionMessage = I18n.tr("panels.intelligence.unwire-done");
      root._refreshAfterActions = true;
    }
    Qt.callLater(() => root._runNextAction());
  }

  function reindex() {
    if (root.actionBusy || root._queue.length > 0)
      return false;
    root.actionMessage = "";
    root.actionError = "";
    root._enqueue("index", ["index"]);
    return true;
  }

  function diagnose() {
    if (root.actionBusy || root._queue.length > 0)
      return false;
    root.actionMessage = "";
    root.actionError = "";
    root.doctorOutput = "";
    root.doctorError = "";
    root._enqueue("doctor", ["doctor"]);
    return true;
  }

  function wireAgent(id) {
    const agentId = String(id || "").trim();
    if (agentId === "" || root.actionBusy || root._queue.length > 0)
      return false;
    root.actionMessage = "";
    root.actionError = "";
    root._enqueue("wire", ["wire", agentId]);
    return true;
  }

  function unwireAgent(id) {
    const agentId = String(id || "").trim();
    if (agentId === "" || root.actionBusy || root._queue.length > 0)
      return false;
    root.actionMessage = "";
    root.actionError = "";
    root._enqueue("unwire", ["unwire", agentId]);
    return true;
  }

  function wireAgents(ids) {
    const list = Array.isArray(ids) ? ids.map(id => String(id || "").trim()).filter(id => id !== "") : [];
    if (list.length === 0 || root.actionBusy || root._queue.length > 0)
      return false;
    root.actionMessage = "";
    root.actionError = "";
    for (let i = 0; i < list.length; i++)
      root._enqueue("wire", ["wire", list[i]]);
    return true;
  }

  function unwireAgents(ids) {
    const list = Array.isArray(ids) ? ids.map(id => String(id || "").trim()).filter(id => id !== "") : [];
    if (list.length === 0 || root.actionBusy || root._queue.length > 0)
      return false;
    root.actionMessage = "";
    root.actionError = "";
    for (let i = 0; i < list.length; i++)
      root._enqueue("unwire", ["unwire", list[i]]);
    return true;
  }

  function ask(text) {
    const value = String(text || "").trim();
    if (value === "" || root.askBusy)
      return false;
    root.askBusy = true;
    root.askOutput = "";
    root.askError = "";
    askProcess.command = ["python3", root.script, "ask", "--", value];
    askProcess.running = true;
    return true;
  }

  function resume(id) {
    const taskId = String(id || "").trim();
    if (taskId === "" || root.resumeBusy)
      return false;
    root.resumeBusy = true;
    root.resumingId = taskId;
    root.resumeOutput = "";
    root.resumeError = "";
    resumeProcess.command = ["python3", root.script, "resume", "--", taskId];
    resumeProcess.running = true;
    return true;
  }

  function agent(text, consent, agentId) {
    const value = String(text || "").trim();
    if (value === "" || consent !== true)
      return false;
    const command = ["kitty", "python3", root.script, "agent"];
    const selected = String(agentId || "").trim();
    if (selected !== "") {
      command.push("--agent", selected);
    }
    command.push("--yes", "--", value);
    Quickshell.execDetached(command);
    return true;
  }

  function requestAsk(text) {
    const value = String(text || "").trim();
    if (value === "")
      return false;
    root.pendingAskText = value;
    root.askRequested(value);
    return true;
  }

  function takePendingAsk() {
    const value = root.pendingAskText;
    root.pendingAskText = "";
    return value;
  }

  function requestAgentConsent(text) {
    const value = String(text || "").trim();
    if (value === "")
      return false;
    root.pendingAgentText = value;
    root.agentConsentRequested(value);
    return true;
  }

  function takePendingAgent() {
    const value = root.pendingAgentText;
    root.pendingAgentText = "";
    return value;
  }

  Process {
    id: statusProcess
    command: ["python3", root.script, "status", "--json"]
    stdout: StdioCollector {
      id: statusOutput
    }
    stderr: StdioCollector {
      id: statusFailure
    }
    onExited: code => {
      root.statusLoading = false;
      if (code !== 0)
        root._applyStatusFailure(root._failureText(statusFailure.text, statusOutput.text));
      else
        root._applyStatusText(statusOutput.text);
      root._finishRefresh();
    }
  }

  Process {
    id: tasksProcess
    command: ["python3", root.script, "tasks", "--json"]
    stdout: StdioCollector {
      id: tasksOutput
    }
    stderr: StdioCollector {
      id: tasksFailure
    }
    onExited: code => {
      root.tasksLoading = false;
      if (code !== 0) {
        root.tasks = [];
        root.tasksError = root._failureText(tasksFailure.text, tasksOutput.text);
      } else {
        root._applyTasksText(tasksOutput.text);
      }
      root._finishRefresh();
    }
  }

  Process {
    id: actionProcess
    stdout: StdioCollector {
      id: actionOutput
    }
    stderr: StdioCollector {
      id: actionFailure
    }
    onExited: code => root._actionExited(code, actionOutput.text, actionFailure.text)
  }

  Process {
    id: askProcess
    stdout: StdioCollector {
      id: askOut
    }
    stderr: StdioCollector {
      id: askErr
    }
    onExited: code => {
      root.askBusy = false;
      let ok = code === 0;
      let output = "";
      if (ok) {
        output = root._formatAskOutput(askOut.text);
        root.askOutput = output;
        root.askError = "";
      } else {
        output = root._failureText(askErr.text, askOut.text);
        root.askOutput = "";
        root.askError = output;
      }
      root.askFinished(ok, output);
    }
  }

  Process {
    id: resumeProcess
    stdout: StdioCollector {
      id: resumeOut
    }
    stderr: StdioCollector {
      id: resumeErr
    }
    onExited: code => {
      root.resumeBusy = false;
      root.resumingId = "";
      if (code === 0) {
        root.resumeOutput = root._formatResumeOutput(resumeOut.text);
        root.resumeError = "";
        root.refresh();
      } else {
        root.resumeOutput = "";
        root.resumeError = root._failureText(resumeErr.text, resumeOut.text);
      }
    }
  }
}
