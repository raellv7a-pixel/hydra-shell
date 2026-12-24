pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root

  property var rows: []
  property var conversions: ({})
  property string mod: "Super"
  property bool interactive: true

  signal conversionToggled(int index, bool accepted)

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  spacing: Style.marginS

  function rowMeta(row) {
    if (!row)
      return "";
    const parts = [];
    if (typeof row.category === "string" && row.category !== "")
      parts.push(StudioText.category(row.category));
    const type = typeof row.type === "string" ? row.type : "";
    if (type === "hydra")
      parts.push(StudioText.t("Hydra", "Hydra"));
    else if (type === "umbriel")
      parts.push(StudioText.t("Umbriel", "Umbriel"));
    else if (type === "command")
      parts.push(StudioText.t("Command", "Comando"));
    else if (type !== "")
      parts.push(type);
    return parts.join(" · ");
  }

  function hasConversion(row) {
    return !!(row && typeof row.conversion === "string" && row.conversion.trim() !== "");
  }

  function conversionAccepted(index) {
    return !!(root.conversions && root.conversions[String(index)] === true);
  }

  function issueText(row) {
    return row && typeof row.issue === "string" ? row.issue.trim() : "";
  }

  function releaseText(row) {
    return row && typeof row.release === "string" ? row.release : "";
  }

  function risk(row, index) {
    if (!row)
      return false;
    const converted = root.hasConversion(row) && root.conversionAccepted(index);
    if (converted)
      return root.issueText(row) !== "" || root.releaseText(row).trim() !== "";
    return row.review === true || root.issueText(row) !== "";
  }

  NText {
    Layout.fillWidth: true
    visible: !root.rows || root.rows.length === 0
    text: StudioText.t("No shortcuts found in this preview.", "Nenhum atalho encontrado nesta prévia.")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  Repeater {
    model: root.rows || []

    delegate: Rectangle {
      id: itemCard

      required property var modelData
      required property int index

      readonly property string chord: itemCard.modelData && typeof itemCard.modelData.chord === "string" ? itemCard.modelData.chord : ""
      readonly property string chordText: itemCard.chord !== "" ? StudioText.chord(itemCard.chord, root.mod) : ""
      readonly property string originalAction: itemCard.modelData && typeof itemCard.modelData.action === "string" ? itemCard.modelData.action.trim() : ""
      readonly property string subtitle: root.rowMeta(itemCard.modelData)
      readonly property string issue: root.issueText(itemCard.modelData)
      readonly property string releaseAction: root.releaseText(itemCard.modelData)
      readonly property bool hasConversion: root.hasConversion(itemCard.modelData)
      readonly property bool conversionAccepted: root.conversionAccepted(itemCard.index)
      readonly property bool risky: root.risk(itemCard.modelData, itemCard.index)

      Layout.fillWidth: true
      Layout.minimumWidth: 0
      implicitHeight: cardColumn.implicitHeight + Style.marginM * 2
      radius: Style.radiusM
      color: HydraColor.mSurfaceContainerLow
      border.width: 0

      ColumnLayout {
        id: cardColumn
        anchors.fill: parent
        anchors.margins: Style.marginM
        spacing: Style.marginS

        RowLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginM

          NText {
            visible: itemCard.chordText !== ""
            text: itemCard.chordText
            color: HydraColor.mOnSurface
            pointSize: Style.fontSizeXS
            font.weight: Style.fontWeightMedium
            Layout.alignment: Qt.AlignVCenter
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          NText {
            visible: itemCard.chordText === ""
            text: StudioText.t("No shortcut", "Sem atalho")
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            Layout.alignment: Qt.AlignVCenter
          }

          ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginXXS

            NText {
              Layout.fillWidth: true
              text: StudioText.rowName(itemCard.modelData)
              color: HydraColor.mOnSurface
              pointSize: Style.fontSizeM
              font.weight: Style.fontWeightSemiBold
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            NText {
              Layout.fillWidth: true
              visible: itemCard.subtitle !== ""
              text: itemCard.subtitle
              color: HydraColor.mOnSurfaceVariant
              pointSize: Style.fontSizeXXS
              family: Settings.data.ui.fontFixed
              wrapMode: Text.WrapAnywhere
              elide: Text.ElideNone
            }
          }

          NText {
            visible: itemCard.risky
            text: StudioText.t("Review required", "Revisão necessária")
            color: HydraColor.mTertiary
            pointSize: Style.fontSizeXS
            font.weight: Style.fontWeightSemiBold
            Layout.alignment: Qt.AlignTop
          }
        }

        NText {
          Layout.fillWidth: true
          visible: itemCard.originalAction !== ""
          text: (itemCard.hasConversion
                 ? StudioText.t("Original command: ", "Comando original: ")
                 : StudioText.t("Command or action: ", "Comando ou ação: ")) + itemCard.originalAction
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          family: Settings.data.ui.fontFixed
          wrapMode: Text.WrapAnywhere
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          visible: itemCard.releaseAction !== ""
          text: StudioText.t("On release: ", "Ao soltar: ") + itemCard.releaseAction
          color: HydraColor.mOnSurface
          pointSize: Style.fontSizeS
          family: Settings.data.ui.fontFixed
          wrapMode: Text.WrapAnywhere
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          visible: itemCard.issue !== ""
          text: itemCard.issue
          color: HydraColor.mError
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NCheckbox {
          Layout.fillWidth: true
          visible: itemCard.hasConversion
          enabled: root.interactive
          label: StudioText.t("Convert to Hydra", "Converter para Hydra")
          description: StudioText.t("Suggested Hydra conversion: ", "Conversão sugerida para Hydra: ") + (itemCard.modelData && typeof itemCard.modelData.conversion === "string" ? itemCard.modelData.conversion : "")
          checked: itemCard.conversionAccepted
          onToggled: accepted => root.conversionToggled(itemCard.index, accepted)
        }

        NText {
          Layout.fillWidth: true
          visible: itemCard.risky
          text: itemCard.hasConversion
                ? StudioText.t("Converting to Hydra does not skip explicit risk confirmation before importing.", "Converter para Hydra não dispensa a confirmação explícita de risco antes de importar.")
                : StudioText.t("This shortcut needs explicit confirmation before importing.", "Este atalho exige confirmação explícita antes de importar.")
          color: HydraColor.mTertiary
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }
  }
}
