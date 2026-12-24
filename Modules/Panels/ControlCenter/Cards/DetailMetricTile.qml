import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

DashboardCard {
  id: detailMetric

  styleKey: panelRoot.inheritedStyleKey(parent)

  property string titleText: ""
  property string valueText: ""
  property real valuePointSize: Style.fontSizeXL
  property string detailText: ""
  property string iconName: ""
  property color fillColor: panelRoot.componentAccent(styleKey)
  property var numericValue: null
  property string numericPrefix: ""
  property string numericSuffix: ""
  property int numericDecimals: 0
  property var valueFormatter: null
  property var history: []

  readonly property bool hasNumeric: numericValue !== null && numericValue !== undefined && Number.isFinite(Number(numericValue))
  property real animatedValue: 0
  readonly property string resolvedValueText: {
    if (!hasNumeric)
      return valueText;
    if (valueFormatter)
      return String(valueFormatter(animatedValue));
    return numericPrefix + Number(animatedValue).toFixed(numericDecimals) + numericSuffix;
  }

  Layout.preferredHeight: Math.round(78 * panelRoot.panelUnit)
  color: panelRoot.m3SurfaceContainerHigh
  radius: Style.radiusS

  onNumericValueChanged: {
    if (hasNumeric)
      animatedValue = Number(numericValue);
  }

  Component.onCompleted: {
    if (hasNumeric)
      animatedValue = Number(numericValue);
  }

  Behavior on animatedValue {
    enabled: detailMetric.motionActive
    NumberAnimation {
      duration: Style.animationNormal
      easing.type: Easing.OutCubic
    }
  }

  RowLayout {
    anchors.fill: parent
    anchors.margins: Style.marginM
    spacing: Style.marginM

    Rectangle {
      Layout.preferredWidth: Math.round(38 * panelRoot.panelUnit)
      Layout.preferredHeight: Layout.preferredWidth
      radius: width / 2
      color: Qt.alpha(detailMetric.fillColor, 0.16)

      NIcon {
        anchors.centerIn: parent
        icon: detailMetric.iconName
        pointSize: Style.fontSizeL
        color: detailMetric.fillColor
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginXXS

      NText {
        Layout.fillWidth: true
        text: detailMetric.titleText
        color: panelRoot.componentText(detailMetric.styleKey, false)
        pointSize: Style.fontSizeS
      }

      NText {
        Layout.fillWidth: true
        text: detailMetric.resolvedValueText
        color: panelRoot.componentText(detailMetric.styleKey, true)
        pointSize: detailMetric.valuePointSize
        font.weight: Style.fontWeightSemiBold
        elide: Text.ElideRight
      }

      NText {
        Layout.fillWidth: true
        text: detailMetric.detailText
        color: panelRoot.componentText(detailMetric.styleKey, false)
        pointSize: Style.fontSizeXS
        elide: Text.ElideRight
      }
    }
  }

  Canvas {
    id: historySpark
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: Style.marginM
    anchors.rightMargin: Style.marginM
    anchors.bottom: parent.bottom
    anchors.bottomMargin: Math.max(1, Math.round(1 * panelRoot.panelUnit))
    height: Math.round(7 * panelRoot.panelUnit)
    visible: detailMetric.history && detailMetric.history.length > 1
    property var points: detailMetric.history
    property color lineColor: detailMetric.fillColor
    onPointsChanged: if (visible)
                       requestPaint()
    onLineColorChanged: if (visible)
                          requestPaint()
    onWidthChanged: if (visible)
                      requestPaint()
    onHeightChanged: if (visible)
                       requestPaint()
    onVisibleChanged: if (visible)
                        requestPaint()

    onPaint: {
      const ctx = getContext("2d");
      ctx.clearRect(0, 0, width, height);
      const values = points;
      if (!values || values.length < 2 || width <= 1 || height <= 1)
        return;

      const count = Math.min(values.length, 60);
      const start = values.length - count;
      let min = Infinity;
      let max = -Infinity;
      for (let i = start; i < values.length; i++) {
        const value = Number(values[i]);
        if (Number.isFinite(value)) {
          min = Math.min(min, value);
          max = Math.max(max, value);
        }
      }
      if (!Number.isFinite(min) || !Number.isFinite(max))
        return;
      if (max - min < 0.0001) {
        min -= 0.5;
        max += 0.5;
      }

      const pad = Math.max(0.75, Math.round(1 * Style.uiScaleRatio));
      const usableHeight = Math.max(1, height - pad * 2);
      const step = width / Math.max(1, count - 1);
      ctx.beginPath();
      for (let i = 0; i < count; i++) {
        const value = Number(values[start + i] || 0);
        const normalized = Math.max(0, Math.min(1, (value - min) / (max - min)));
        const x = i * step;
        const y = pad + usableHeight * (1 - normalized);
        if (i === 0)
          ctx.moveTo(x, y);
        else
          ctx.lineTo(x, y);
      }
      const c = lineColor;
      ctx.strokeStyle = "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + ",0.62)";
      ctx.lineWidth = Math.max(1, Math.round(1.1 * Style.uiScaleRatio));
      ctx.lineJoin = "round";
      ctx.lineCap = "round";
      ctx.stroke();
    }
  }
}
