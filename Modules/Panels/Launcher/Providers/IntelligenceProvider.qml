import QtQuick
import qs.Commons
import qs.Modules.Panels.Settings
import qs.Services.Hydra
import qs.Services.UI

Item {
  id: root

  property string name: I18n.tr("launcher.providers.intelligence")
  property var launcher: null
  property bool handleSearch: false
  property string supportedLayouts: "list"

  function init() {
    Logger.d("IntelligenceProvider", "Initialized");
  }

  function handleCommand(searchText) {
    return searchText.startsWith(">intel");
  }

  function commands() {
    return [
          {
            "name": ">intel",
            "description": I18n.tr("launcher.providers.intelligence-description"),
            "icon": "sparkles",
            "isTablerIcon": true,
            "isImage": false,
            "onActivate": function () {
              if (root.launcher)
                root.launcher.setSearchText(">intel ");
            }
          },
          {
            "name": ">intel ask",
            "description": I18n.tr("launcher.providers.intelligence-ask-description"),
            "icon": "message",
            "isTablerIcon": true,
            "isImage": false,
            "onActivate": function () {
              if (root.launcher)
                root.launcher.setSearchText(">intel ask ");
            }
          },
          {
            "name": ">intel agent",
            "description": I18n.tr("launcher.providers.intelligence-agent-description"),
            "icon": "terminal",
            "isTablerIcon": true,
            "isImage": false,
            "onActivate": function () {
              if (root.launcher)
                root.launcher.setSearchText(">intel agent ");
            }
          }
        ];
  }

  function openIntelligence(screen) {
    SettingsPanelService.openToTab(SettingsPanel.Tab.Intelligence, -1, screen);
  }

  function openResult(name, description, icon, onActivate) {
    return {
      "name": name,
      "description": description,
      "icon": icon,
      "isTablerIcon": true,
      "isImage": false,
      "_score": 0,
      "provider": root,
      "onActivate": onActivate
    };
  }

  function getResults(searchText) {
    if (!searchText || !searchText.startsWith(">intel"))
      return [];

    const trimmed = searchText.trim();
    const rest = trimmed.slice(">intel".length).trim();
    const screen = root.launcher ? root.launcher.screen : null;

    if (rest === "") {
      return [
            openResult(I18n.tr("launcher.providers.intelligence-open"), I18n.tr("launcher.providers.intelligence-open-description"), "sparkles", function () {
              if (root.launcher)
                root.launcher.close();
              Qt.callLater(() => root.openIntelligence(screen));
            }),
            openResult(I18n.tr("launcher.providers.intelligence-ask-suggestion"), I18n.tr("launcher.providers.intelligence-ask-description"), "message", function () {
              if (root.launcher)
                root.launcher.setSearchText(">intel ask ");
            }),
            openResult(I18n.tr("launcher.providers.intelligence-agent-suggestion"), I18n.tr("launcher.providers.intelligence-agent-description"), "terminal", function () {
              if (root.launcher)
                root.launcher.setSearchText(">intel agent ");
            })
          ];
    }

    if (rest === "ask" || rest.startsWith("ask ")) {
      const query = rest.slice(3).trim();
      if (query === "") {
        return [
              openResult(I18n.tr("launcher.providers.intelligence-ask-suggestion"), I18n.tr("launcher.providers.intelligence-ask-description"), "message", function () {
                if (root.launcher)
                  root.launcher.setSearchText(">intel ask ");
              })
            ];
      }
      return [
            openResult(I18n.tr("launcher.providers.intelligence-ask-result", {
                                 "query": query
                               }), I18n.tr("launcher.providers.intelligence-ask-readonly"), "message", function () {
              if (root.launcher)
                root.launcher.close();
              Qt.callLater(() => {
                             root.openIntelligence(screen);
                             IntelligenceService.requestAsk(query);
                           });
            })
          ];
    }

    if (rest === "agent" || rest.startsWith("agent ")) {
      const query = rest.slice(5).trim();
      if (query === "") {
        return [
              openResult(I18n.tr("launcher.providers.intelligence-agent-suggestion"), I18n.tr("launcher.providers.intelligence-agent-description"), "terminal", function () {
                if (root.launcher)
                  root.launcher.setSearchText(">intel agent ");
              })
            ];
      }
      return [
            openResult(I18n.tr("launcher.providers.intelligence-agent-result", {
                                 "query": query
                               }), I18n.tr("launcher.providers.intelligence-agent-consent"), "terminal", function () {
              if (root.launcher)
                root.launcher.close();
              Qt.callLater(() => {
                             root.openIntelligence(screen);
                             IntelligenceService.requestAgentConsent(query);
                           });
            })
          ];
    }

    return [
          openResult(I18n.tr("launcher.providers.intelligence-open"), I18n.tr("launcher.providers.intelligence-open-description"), "sparkles", function () {
            if (root.launcher)
              root.launcher.close();
            Qt.callLater(() => root.openIntelligence(screen));
          })
        ];
  }
}
