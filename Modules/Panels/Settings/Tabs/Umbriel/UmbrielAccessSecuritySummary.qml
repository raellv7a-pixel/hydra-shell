pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "UmbrielAccessPatterns.js" as Patterns
import qs.Commons
import qs.Widgets

// Page-level overview of sandbox permission rules: combined scope, risk
// balance, inherited guarantees and validation/review counts.
Rectangle {
  id: root

  property var rules: []
  property var catalog: []

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  implicitHeight: summaryContent.implicitHeight + Style.marginM * 2
  radius: Luminous.radius
  color: Luminous.surface
  visible: Array.isArray(root.rules) && root.rules.length > 0

  readonly property var summary: Patterns.securitySummary(root.rules, root.catalog)
  readonly property bool needsReview: root.summary.overlaps > 0 || root.summary.issues > 0

  ColumnLayout {
    id: summaryContent
    anchors.fill: parent
    anchors.margins: Style.marginM
    spacing: Style.marginS

    RowLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginS

      NIcon {
        icon: "shield-lock"
        color: Luminous.accent
        pointSize: Style.fontSizeM
        Layout.alignment: Qt.AlignTop
        Accessible.ignored: true
      }

      NText {
        Layout.fillWidth: true
        text: I18n.tr("panels.umbriel.studioReview.security.page-summary-title")
        pointSize: Style.fontSizeS
        font.weight: Style.fontWeightSemiBold
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }

    NText {
      Layout.fillWidth: true
      text: I18n.tr("panels.umbriel.studioReview.security.page-summary-scope", {
                      "rules": String(root.summary.rules),
                      "apps": String(root.summary.apps),
                      "engines": String(root.summary.engines),
                      "capabilities": String(root.summary.capabilities.length)
                    })
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurface
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      visible: root.summary.capabilities.length > 0
      text: I18n.tr("panels.umbriel.studioReview.security.page-summary-risk", {
                      "high": String(root.summary.risk.high || 0),
                      "medium": String(root.summary.risk.medium || 0),
                      "low": String(root.summary.risk.low || 0)
                    })
      pointSize: Style.fontSizeS
      color: Number(root.summary.risk.high || 0) > 0 ? HydraColor.mTertiary : HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      visible: Number(root.summary.risk.unknown || 0) > 0
      text: I18n.tr("panels.umbriel.studioReview.security.scope-risk-unknown", {
                      "count": String(root.summary.risk.unknown || 0)
                    })
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      text: I18n.tr("panels.umbriel.studioReview.security.page-summary-inherited")
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      text: root.needsReview
        ? I18n.tr("panels.umbriel.studioReview.security.page-summary-review", {
                    "overlaps": String(root.summary.overlaps),
                    "issues": String(root.summary.issues)
                  })
        : I18n.tr("panels.umbriel.studioReview.security.page-summary-clean")
      pointSize: Style.fontSizeS
      font.weight: root.needsReview ? Style.fontWeightMedium : Style.fontWeightRegular
      color: root.needsReview ? HydraColor.mTertiary : HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }
}
