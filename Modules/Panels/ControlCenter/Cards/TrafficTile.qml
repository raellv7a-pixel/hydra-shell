import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

DashboardCard {
  id: trafficTile

  property string iconName: ""
  property string titleText: ""
  property string valueText: ""
  property var numericValue: null
  property var valueFormatter: null
  property var history: []
  property color fillColor: HydraColor.mPrimary

  readonly property bool hasNumeric: numericValue !== null && numericValue !== undefined && Number.isFinite(Number(numericValue))
  property real animatedValue: 0
  readonly property string resolvedValueText: hasNumeric ? (valueFormatter ? String(valueFormatter(animatedValue)) : Number(animatedValue).toFixed(1)) : valueText

  Layout.preferredHeight: Math.round(64 * panelRoot.panelUnit)
  color: Qt.alpha(fillColor, 0.09)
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
    enabled: trafficTile.motionActive
    NumberAnimation {
      duration: Style.animationNormal
      easing.type: Easing.OutCubic
    }
  }

  RowLayout {
    anchors.fill: parent
    anchors.margins: Style.marginM
    spacing: Style.marginS

    NIcon {
      Layout.alignment: Qt.AlignVCenter
      icon: trafficTile.iconName
      pointSize: Style.fontSizeM
      color: trafficTile.fillColor
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginXXS

      NText {
        Layout.fillWidth: true
        text: trafficTile.titleText
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
      }

      NText {
        Layout.fillWidth: true
        text: trafficTile.resolvedValueText
        color: HydraColor.mOnSurface
        font.weight: Style.fontWeightSemiBold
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
    visible: trafficTile.history && trafficTile.history.length > 1
    property var points: trafficTile.history
    property color lineColor: trafficTile.fillColor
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
      ctx.strokeStyle = "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + ",0.72)";
      ctx.lineWidth = Math.max(1, Math.round(1.1 * Style.uiScaleRatio));
      ctx.lineJoin = "round";
      ctx.lineCap = "round";
      ctx.stroke();
    }
  }
}
