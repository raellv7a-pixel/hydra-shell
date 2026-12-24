pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Widgets

// Default applications for the current desktop. Every read and write goes
// through Scripts/python/default_apps.py with an argv list (never a shell).
ColumnLayout {
  id: root

  Layout.fillWidth: true
  spacing: Style.marginL

  readonly property string scriptPath: Quickshell.shellDir + "/Scripts/python/default_apps.py"
  readonly property bool busy: root.loading || root.saving
  readonly property var roleMeta: ({
                                     "browser": {
                                       "icon": "browser",
                                       "labelKey": "panels.default-apps.roles.browser.label",
                                       "descriptionKey": "panels.default-apps.roles.browser.description"
                                     },
                                     "files": {
                                       "icon": "folder",
                                       "labelKey": "panels.default-apps.roles.files.label",
                                       "descriptionKey": "panels.default-apps.roles.files.description"
                                     },
                                     "mail": {
                                       "icon": "mail",
                                       "labelKey": "panels.default-apps.roles.mail.label",
                                       "descriptionKey": "panels.default-apps.roles.mail.description"
                                     },
                                     "text": {
                                       "icon": "file-text",
                                       "labelKey": "panels.default-apps.roles.text.label",
                                       "descriptionKey": "panels.default-apps.roles.text.description"
                                     },
                                     "pdf": {
                                       "icon": "file-type-pdf",
                                       "labelKey": "panels.default-apps.roles.pdf.label",
                                       "descriptionKey": "panels.default-apps.roles.pdf.description"
                                     },
                                     "image": {
                                       "icon": "photo",
                                       "labelKey": "panels.default-apps.roles.image.label",
                                       "descriptionKey": "panels.default-apps.roles.image.description"
                                     },
                                     "audio": {
                                       "icon": "music",
                                       "labelKey": "panels.default-apps.roles.audio.label",
                                       "descriptionKey": "panels.default-apps.roles.audio.description"
                                     },
                                     "video": {
                                       "icon": "video",
                                       "labelKey": "panels.default-apps.roles.video.label",
                                       "descriptionKey": "panels.default-apps.roles.video.description"
                                     }
                                   })

  property var roles: []
  property bool loaded: false
  property bool loading: false
  property bool saving: false
  property bool _manualLoad: false
  property string loadError: ""
  property string refreshFeedback: ""
  property string pendingRole: ""
  property string pendingChoice: ""
  property string pendingName: ""
  property var roleStatus: ({})

  function metaFor(role) {
    if (!role || typeof role.id !== "string")
      return null;
    return Object.prototype.hasOwnProperty.call(root.roleMeta, role.id) ? root.roleMeta[role.id] : null;
  }

  function roleIcon(role) {
    const meta = root.metaFor(role);
    return meta ? meta.icon : "apps";
  }

  function roleLabel(role) {
    const meta = root.metaFor(role);
    if (meta)
      return I18n.tr(meta.labelKey);
    return role && typeof role.id === "string" ? role.id : "";
  }

  function roleDescription(role) {
    const meta = root.metaFor(role);
    return meta ? I18n.tr(meta.descriptionKey) : "";
  }

  function roleLabelById(roleId) {
    for (let i = 0; i < root.roles.length; ++i) {
      if (root.roles[i] && root.roles[i].id === roleId)
        return root.roleLabel(root.roles[i]);
    }
    return String(roleId || "");
  }

  function displayedKey(role) {
    if (!role)
      return "";
    if (root.pendingRole === role.id && root.pendingChoice !== "")
      return root.pendingChoice;
    return typeof role.current === "string" ? role.current : "";
  }

  function hasCurrentOption(role) {
    if (!role || !Array.isArray(role.options))
      return false;
    for (let i = 0; i < role.options.length; ++i) {
      if (role.options[i] && role.options[i].key === role.current)
        return true;
    }
    return false;
  }

  function currentNotice(role) {
    if (!role)
      return "";
    const current = typeof role.current === "string" ? role.current : "";
    if (current === "")
      return I18n.tr("panels.default-apps.current-none");
    if (!root.hasCurrentOption(role))
      return I18n.tr("panels.default-apps.current-missing", {
                       "app": current
                     });
    return "";
  }

  function statusFor(roleId) {
    if (!roleId)
      return null;
    const status = root.roleStatus[String(roleId)];
    return status && typeof status === "object" ? status : null;
  }

  function statusKind(roleId) {
    const status = root.statusFor(roleId);
    return status ? String(status.kind || "") : "";
  }

  function statusText(roleId) {
    const status = root.statusFor(roleId);
    return status ? String(status.text || "") : "";
  }

  function statusIcon(roleId) {
    switch (root.statusKind(roleId)) {
    case "success":
      return "check";
    case "error":
      return "alert-circle";
    default:
      return "info-circle";
    }
  }

  function statusColor(roleId) {
    switch (root.statusKind(roleId)) {
    case "success":
      return HydraColor.mPrimary;
    case "error":
      return HydraColor.mError;
    default:
      return HydraColor.mOnSurfaceVariant;
    }
  }

  function _setRoleStatus(roleId, status) {
    const next = Object.assign({}, root.roleStatus);
    if (status)
      next[String(roleId)] = status;
    else
      delete next[String(roleId)];
    root.roleStatus = next;
  }

  function _clearRoleStatuses() {
    root.roleStatus = ({});
  }

  function normalizeRoles(rawRoles) {
    if (!Array.isArray(rawRoles))
      return null;
    const result = [];
    for (let i = 0; i < rawRoles.length; ++i) {
      const raw = rawRoles[i];
      if (!raw || typeof raw !== "object")
        continue;
      const id = typeof raw.id === "string" ? raw.id.trim() : "";
      if (id === "")
        continue;
      const rawOptions = Array.isArray(raw.options) ? raw.options : [];
      const options = [];
      const seen = {};
      for (let j = 0; j < rawOptions.length; ++j) {
        const option = rawOptions[j];
        if (!option || typeof option !== "object")
          continue;
        const key = typeof option.id === "string" ? option.id.trim() : "";
        if (key === "" || seen[key])
          continue;
        seen[key] = true;
        const name = typeof option.name === "string" && option.name.trim() !== "" ? option.name.trim() : key;
        options.push({
                       "key": key,
                       "name": name
                     });
      }
      result.push({
                    "id": id,
                    "current": typeof raw.current === "string" ? raw.current : "",
                    "options": options,
                    "types": Array.isArray(raw.types) ? raw.types.filter(type => typeof type === "string") : []
                  });
    }
    return result;
  }

  function parsePayload(code, stdoutText, stderrText) {
    const out = String(stdoutText || "").trim();
    const err = String(stderrText || "").trim();
    let payload = null;
    if (out !== "") {
      try {
        payload = JSON.parse(out);
      } catch (e) {
        payload = null;
      }
    }
    if (code === 0 && payload && typeof payload === "object" && payload.ok === true) {
      const roles = root.normalizeRoles(payload.roles);
      if (roles !== null)
        return {
          "ok": true,
          "roles": roles
        };
      return {
        "ok": false,
        "error": I18n.tr("panels.default-apps.errors.invalid-response")
      };
    }
    let message = "";
    if (payload && typeof payload === "object" && typeof payload.error === "string")
      message = payload.error.trim();
    if (message === "" && err !== "")
      message = err;
    if (message === "" && out !== "" && payload === null)
      message = I18n.tr("panels.default-apps.errors.invalid-response");
    if (message === "")
      message = I18n.tr("panels.default-apps.errors.unknown");
    return {
      "ok": false,
      "error": message
    };
  }

  function load(manual) {
    if (root.busy)
      return;
    root._manualLoad = manual === true;
    root.loading = true;
    root.loadError = "";
    root.refreshFeedback = "";
    if (root._manualLoad)
      root._clearRoleStatuses();
    listProcess.running = true;
  }

  function selectDefault(roleId, desktopKey) {
    if (root.busy)
      return;
    const id = String(roleId || "");
    const key = String(desktopKey || "");
    if (id === "" || key === "")
      return;
    let role = null;
    for (let i = 0; i < root.roles.length; ++i) {
      if (root.roles[i] && root.roles[i].id === id) {
        role = root.roles[i];
        break;
      }
    }
    if (!role)
      return;
    let option = null;
    for (let j = 0; j < role.options.length; ++j) {
      if (role.options[j] && role.options[j].key === key) {
        option = role.options[j];
        break;
      }
    }
    if (!option)
      return;
    if (role.current === key) {
      root._setRoleStatus(id, null);
      return;
    }
    root.pendingRole = id;
    root.pendingChoice = key;
    root.pendingName = option.name;
    root._setRoleStatus(id, {
                          "kind": "pending",
                          "text": I18n.tr("panels.default-apps.status-pending", {
                                           "app": option.name
                                         })
                        });
    root.saving = true;
    setProcess.command = ["python3", root.scriptPath, "set", id, key];
    setProcess.running = true;
  }

  function _handleListExit(code) {
    const result = root.parsePayload(code, listOutput.text, listError.text);
    const manual = root._manualLoad;
    root._manualLoad = false;
    root.loading = false;
    root.loaded = true;
    if (result.ok) {
      root.roles = result.roles;
      root.loadError = "";
      root._clearRoleStatuses();
      root.refreshFeedback = manual ? I18n.tr("panels.default-apps.feedback-refreshed") : "";
    } else {
      root.loadError = I18n.tr("panels.default-apps.errors.load", {
                                 "error": result.error
                               });
      root.refreshFeedback = "";
    }
  }

  function _handleSetExit(code) {
    const result = root.parsePayload(code, setOutput.text, setError.text);
    const roleId = root.pendingRole;
    const roleName = root.pendingName;
    root.saving = false;
    if (result.ok) {
      root.roles = result.roles;
      root.loadError = "";
      root.refreshFeedback = "";
      root.pendingRole = "";
      root.pendingChoice = "";
      root.pendingName = "";
      root._setRoleStatus(roleId, {
                            "kind": "success",
                            "text": I18n.tr("panels.default-apps.feedback-applied", {
                                             "role": root.roleLabelById(roleId),
                                             "app": roleName
                                           })
                          });
    } else {
      root.pendingRole = "";
      root.pendingChoice = "";
      root.pendingName = "";
      root._setRoleStatus(roleId, {
                            "kind": "error",
                            "text": I18n.tr("panels.default-apps.errors.set", {
                                             "role": root.roleLabelById(roleId),
                                             "error": result.error
                                           })
                          });
    }
  }

  Component.onCompleted: root.load(false)

  Process {
    id: listProcess
    command: ["python3", root.scriptPath, "list"]
    stdout: StdioCollector {
      id: listOutput
    }
    stderr: StdioCollector {
      id: listError
    }
    onExited: code => root._handleListExit(code)
  }

  Process {
    id: setProcess
    command: ["python3", root.scriptPath]
    stdout: StdioCollector {
      id: setOutput
    }
    stderr: StdioCollector {
      id: setError
    }
    onExited: code => root._handleSetExit(code)
  }

  RowLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginM

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: I18n.tr("panels.default-apps.description")
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
    }

    NButton {
      text: root.loading ? I18n.tr("panels.default-apps.refreshing") : I18n.tr("panels.default-apps.refresh")
      icon: "refresh"
      outlined: true
      enabled: !root.busy
      onClicked: root.load(true)
    }
  }

  RowLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginS
    visible: root.loading && root.roles.length === 0

    NIcon {
      Layout.alignment: Qt.AlignTop
      icon: "refresh"
      pointSize: Style.fontSizeM
      color: HydraColor.mOnSurfaceVariant
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: I18n.tr("panels.default-apps.loading")
      pointSize: Style.fontSizeM
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
    }
  }

  RowLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginS
    visible: root.loadError !== ""

    NIcon {
      Layout.alignment: Qt.AlignTop
      icon: "alert-circle"
      pointSize: Style.fontSizeM
      color: HydraColor.mError
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: root.loadError
      pointSize: Style.fontSizeS
      color: HydraColor.mError
      wrapMode: Text.WordWrap
    }
  }

  RowLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginS
    visible: root.refreshFeedback !== "" && root.loadError === ""

    NIcon {
      Layout.alignment: Qt.AlignTop
      icon: "check"
      pointSize: Style.fontSizeM
      color: HydraColor.mPrimary
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: root.refreshFeedback
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurface
      wrapMode: Text.WordWrap
    }
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: !root.loading && root.loaded && root.loadError === "" && root.roles.length === 0
    text: I18n.tr("panels.default-apps.empty-roles")
    pointSize: Style.fontSizeM
    color: HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
  }

  Repeater {
    // Keep nested option arrays as JS arrays for NComboBox, not QVariantLists.
    model: root.roles.length

    delegate: NSettingsSection {
      id: roleSection

      required property int index
      readonly property var modelData: root.roles[index]

      Layout.fillWidth: true
      icon: root.roleIcon(roleSection.modelData)
      title: root.roleLabel(roleSection.modelData)
      description: root.roleDescription(roleSection.modelData)

      NComboBox {
        Layout.fillWidth: true
        visible: roleSection.modelData.options.length > 0
        model: roleSection.modelData.options
        currentKey: root.displayedKey(roleSection.modelData)
        placeholder: I18n.tr("panels.default-apps.choose")
        enabled: !root.busy
        Accessible.name: root.roleLabel(roleSection.modelData)
        Accessible.description: root.roleDescription(roleSection.modelData)
        onSelected: key => root.selectDefault(roleSection.modelData.id, key)
      }

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: root.currentNotice(roleSection.modelData) !== ""
        text: root.currentNotice(roleSection.modelData)
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
      }

      RowLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS
        visible: root.statusFor(roleSection.modelData.id) !== null

        NIcon {
          Layout.alignment: Qt.AlignTop
          icon: root.statusIcon(roleSection.modelData.id)
          pointSize: Style.fontSizeM
          color: root.statusColor(roleSection.modelData.id)
        }

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: root.statusText(roleSection.modelData.id)
          pointSize: Style.fontSizeS
          color: root.statusColor(roleSection.modelData.id)
          wrapMode: Text.WordWrap
        }
      }

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: roleSection.modelData.options.length === 0
        text: I18n.tr("panels.default-apps.empty-options")
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
      }
    }
  }
}
