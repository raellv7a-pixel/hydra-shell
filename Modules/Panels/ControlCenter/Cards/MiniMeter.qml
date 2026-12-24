import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

DashboardCard {
  id: miniMeter

  styleKey: panelRoot.inheritedStyleKey(parent)

  property string labelText: ""
  property string iconName: ""
  property string valueText: ""
  property string detailText: ""
  property color fillColor: panelRoot.componentAccent(styleKey)
  property var history: []
  property var numericValue: null
  property string numericSuffix: ""
  property int numericDecimals: 0
  property var valueFormatter: null

  readonly property bool hasNumeric: numericValue !== null && numericValue !== undefined && Number.isFinite(Number(numericValue))
  property real animatedValue: 0
  readonly property string resolvedValueText: {
    if (!hasNumeric)
      return valueText;
    if (valueFormatter)
      return String(valueFormatter(animatedValue));
    return Number(animatedValue).toFixed(numericDecimals) + numericSuffix;
  }

  Layout.preferredHeight: Math.round(62 * panelRoot.panelUnit)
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
    enabled: miniMeter.motionActive
    NumberAnimation {
      duration: Style.animationNormal
      easing.type: Easing.OutCubic
    }
  }

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: Style.marginM
    spacing: Style.marginXXS

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      NIcon {
        icon: miniMeter.iconName
        pointSize: Style.fontSizeM
        color: miniMeter.fillColor
      }

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: miniMeter.labelText
        color: panelRoot.componentText(miniMeter.styleKey, false)
        pointSize: Style.fontSizeS
      }

      NText {
        text: miniMeter.resolvedValueText
        color: panelRoot.componentText(miniMeter.styleKey, true)
        pointSize: Style.fontSizeS
        font.weight: Style.fontWeightSemiBold
      }
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      visible: miniMeter.detailText !== ""
      text: miniMeter.detailText
      color: Qt.alpha(panelRoot.componentText(miniMeter.styleKey, false), 0.74)
      pointSize: Style.fontSizeXXS
      elide: Text.ElideRight
    }

    Canvas {
      id: historySpark
      Layout.fillWidth: true
      Layout.preferredHeight: Math.round(12 * miniMeter.panelRoot.panelUnit)
      visible: miniMeter.history && miniMeter.history.length > 1
      property var points: miniMeter.history
      property color lineColor: miniMeter.fillColor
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
        ctx.strokeStyle = "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + ",0.80)";
        ctx.lineWidth = Math.max(1, Math.round(1.1 * Style.uiScaleRatio));
        ctx.lineJoin = "round";
        ctx.lineCap = "round";
        ctx.stroke();
      }
    }
  }
}
