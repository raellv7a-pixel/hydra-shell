import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

DashboardCard {
  id: statTile

  styleKey: panelRoot.inheritedStyleKey(parent)

  property string labelText: ""
  property string valueText: ""
  property string detailText: ""
  property string iconName: ""
  property real ratio: 0
  property color fillColor: HydraColor.mPrimary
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

  Layout.preferredHeight: Math.round(104 * panelRoot.panelUnit)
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
    enabled: statTile.motionActive
    NumberAnimation {
      duration: Style.animationNormal
      easing.type: Easing.OutCubic
    }
  }

  RowLayout {
    anchors.fill: parent
    anchors.margins: Style.marginM
    spacing: Style.marginM

    NCircleStat {
      ratio: statTile.ratio
      icon: statTile.iconName
      fillColor: statTile.fillColor
      contentScale: 0.78 * panelRoot.localScale
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginXXS

      NText {
        Layout.fillWidth: true
        text: statTile.labelText
        color: panelRoot.componentText(statTile.styleKey, false)
        pointSize: Style.fontSizeS
      }

      NText {
        Layout.fillWidth: true
        text: statTile.resolvedValueText
        pointSize: Style.fontSizeXXL
        color: panelRoot.componentText(statTile.styleKey, true)
        font.weight: Style.fontWeightSemiBold
      }

      NText {
        Layout.fillWidth: true
        text: statTile.detailText
        color: panelRoot.componentText(statTile.styleKey, false)
        pointSize: Style.fontSizeS
        elide: Text.ElideRight
      }

      Canvas {
        id: historySpark
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(15 * statTile.panelRoot.panelUnit)
        visible: statTile.history && statTile.history.length > 1
        property var points: statTile.history
        property color lineColor: statTile.fillColor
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

          const pad = Math.max(1, Math.round(1.5 * Style.uiScaleRatio));
          const usableWidth = Math.max(1, width - pad);
          const usableHeight = Math.max(1, height - pad * 2);
          const step = usableWidth / Math.max(1, count - 1);
          const pointsPath = [];
          for (let i = 0; i < count; i++) {
            const value = Number(values[start + i] || 0);
            const normalized = Math.max(0, Math.min(1, (value - min) / (max - min)));
            pointsPath.push([pad * 0.5 + i * step, pad + usableHeight * (1 - normalized)]);
          }

          const c = lineColor;
          const rgb = Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255);
          const baseY = height - pad * 0.5;

          ctx.beginPath();
          ctx.moveTo(pointsPath[0][0], baseY);
          for (let i = 0; i < pointsPath.length; i++)
            ctx.lineTo(pointsPath[i][0], pointsPath[i][1]);
          ctx.lineTo(pointsPath[pointsPath.length - 1][0], baseY);
          ctx.closePath();
          const grad = ctx.createLinearGradient(0, 0, 0, height);
          grad.addColorStop(0, "rgba(" + rgb + ",0.18)");
          grad.addColorStop(1, "rgba(" + rgb + ",0)");
          ctx.fillStyle = grad;
          ctx.fill();

          ctx.beginPath();
          for (let i = 0; i < pointsPath.length; i++) {
            if (i === 0)
              ctx.moveTo(pointsPath[i][0], pointsPath[i][1]);
            else
              ctx.lineTo(pointsPath[i][0], pointsPath[i][1]);
          }
          ctx.strokeStyle = "rgba(" + rgb + ",0.86)";
          ctx.lineWidth = Math.max(1, Math.round(1.25 * Style.uiScaleRatio));
          ctx.lineJoin = "round";
          ctx.lineCap = "round";
          ctx.stroke();
        }
      }
    }
  }
}
