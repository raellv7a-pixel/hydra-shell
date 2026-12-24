pragma Singleton

import QtQuick
import Quickshell
import qs.Commons
import "StudioActions.js" as StudioActions

Singleton {
  id: root

  readonly property bool _pt: {
    const code = String(I18n.langCode || "").toLowerCase();
    return code === "pt" || code.startsWith("pt-") || code.startsWith("pt_");
  }

  function t(en, pt) {
    return _pt ? pt : en;
  }

  function category(value) {
    return StudioActions.category(value, root._pt);
  }

  function actionName(kind, action, fallback) {
    return StudioActions.actionName(root._pt, kind, action, fallback);
  }

  function rowName(row) {
    return StudioActions.rowName(row, root._pt);
  }

  function chord(value, mod) {
    return StudioActions.chord(value, mod);
  }

  function keywords(kind, action) {
    return StudioActions.keywords(kind, action);
  }
}
