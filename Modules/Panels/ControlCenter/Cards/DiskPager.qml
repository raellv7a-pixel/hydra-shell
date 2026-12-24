import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import qs.Services.System

DashboardCard {
  id: diskPager

  property int currentIndex: 0
  property real animatedPercent: 0
  readonly property var paths: panelRoot.diskPaths()
  readonly property int pageCount: paths.length
  readonly property int safeIndex: Math.min(currentIndex, Math.max(0, pageCount - 1))
  readonly property string currentPath: pageCount > 0 ? paths[safeIndex] : "/"
  readonly property real percent: Number(SystemStatService.diskPercents[currentPath] || 0)
  readonly property real usedGb: Number(SystemStatService.diskUsedGb[currentPath] || 0)
  readonly property real sizeGb: Number(SystemStatService.diskSizeGb[currentPath] || 0)
  readonly property var history: {
    const map = SystemStatService.diskHistories;
    return map && map[diskPager.currentPath] ? map[diskPager.currentPath] : [];
  }
  readonly property var pageLabels: {
    const labels = [];
    for (let i = 0; i < diskPager.paths.length; i++)
      labels.push(diskPager.panelRoot.diskLabel(diskPager.paths[i]));
    return labels;
  }

  Layout.preferredHeight: Math.round(76 * panelRoot.panelUnit)
  color: panelRoot.m3SurfaceContainerHigh
  radius: Style.radiusS
  activeFocusOnTab: pageCount > 1
  Accessible.role: Accessible.Grouping
  Accessible.name: panelRoot.tr("disk")
  Accessible.description: currentPath

  onPageCountChanged: currentIndex = Math.min(currentIndex, Math.max(0, pageCount - 1))
  onPercentChanged: animatedPercent = percent

  Component.onCompleted: animatedPercent = percent

  Behavior on animatedPercent {
    enabled: diskPager.motionActive
    NumberAnimation {
      duration: Style.animationNormal
      easing.type: Easing.OutCubic
    }
  }

  function previous() {
    if (pageCount <= 1)
      return;
    currentIndex = (safeIndex + pageCount - 1) % pageCount;
  }

  function next() {
    if (pageCount <= 1)
      return;
    currentIndex = (safeIndex + 1) % pageCount;
  }

  Keys.onLeftPressed: diskPager.previous()
  Keys.onRightPressed: diskPager.next()
  Keys.onUpPressed: diskPager.previous()
  Keys.onDownPressed: diskPager.next()
  Keys.onSpacePressed: event => {
    if (!event.isAutoRepeat)
      diskPager.next();
  }

  WheelHandler {
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    onWheel: event => {
               if (event.angleDelta.y > 0)
                 diskPager.previous();
               else if (event.angleDelta.y < 0)
                 diskPager.next();
               event.accepted = diskPager.pageCount > 1;
             }
  }

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: Style.marginM
    spacing: Style.marginXS

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      NIcon {
        icon: "database"
        pointSize: Style.fontSizeM
        color: HydraColor.mPrimary
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: 0

        NText {
          Layout.fillWidth: true
          text: panelRoot.diskLabel(diskPager.currentPath)
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          elide: Text.ElideRight
        }

        NText {
          Layout.fillWidth: true
          text: diskPager.currentPath
          color: Qt.alpha(HydraColor.mOnSurfaceVariant, 0.72)
          pointSize: Style.fontSizeXXS
          elide: Text.ElideMiddle
          visible: diskPager.pageCount > 1
        }
      }

      Canvas {
        id: diskHistory
        Layout.preferredWidth: visible ? Math.round(42 * panelRoot.panelUnit) : 0
        Layout.preferredHeight: Math.round(16 * panelRoot.panelUnit)
        visible: diskPager.history && diskPager.history.length > 1
        property var points: diskPager.history
        property color lineColor: SystemStatService.getDiskColor(diskPager.currentPath)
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
          ctx.strokeStyle = "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + ",0.68)";
          ctx.lineWidth = Math.max(1, Math.round(1.1 * Style.uiScaleRatio));
          ctx.lineJoin = "round";
          ctx.lineCap = "round";
          ctx.stroke();
        }
      }

      NText {
        text: Math.round(diskPager.animatedPercent) + "%"
        color: HydraColor.mOnSurface
        pointSize: Style.fontSizeS
        font.weight: Style.fontWeightSemiBold
      }
    }

    Rectangle {
      Layout.fillWidth: true
      Layout.preferredHeight: Math.max(4, Math.round(5 * panelRoot.panelUnit))
      radius: height / 2
      color: Qt.alpha(HydraColor.mOutline, 0.22)

      Rectangle {
        width: parent.width * Math.max(0, Math.min(1, diskPager.animatedPercent / 100))
        height: parent.height
        radius: parent.radius
        color: SystemStatService.getDiskColor(diskPager.currentPath)
      }
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS
      visible: diskPager.pageCount > 1

      NText {
        Layout.fillWidth: true
        text: diskPager.sizeGb > 0 ? (diskPager.usedGb.toFixed(1) + " / " + diskPager.sizeGb.toFixed(1) + " GB") : ""
        color: Qt.alpha(HydraColor.mOnSurfaceVariant, 0.72)
        pointSize: Style.fontSizeXXS
        elide: Text.ElideRight
      }

      PageDots {
        panelRoot: diskPager.panelRoot
        count: diskPager.pageCount
        currentIndex: diskPager.safeIndex
        labels: diskPager.pageLabels
        onSelected: index => diskPager.currentIndex = index
      }
    }

    TapHandler {
      acceptedButtons: Qt.LeftButton
      enabled: diskPager.pageCount > 1
      onTapped: diskPager.next()
    }
  }

  Rectangle {
    anchors.fill: parent
    radius: diskPager.radius
    color: "transparent"
    border.width: diskPager.activeFocus && diskPager.pageCount > 1 ? Style.borderM : 0
    border.color: HydraColor.mPrimary
    visible: diskPager.activeFocus && diskPager.pageCount > 1
    z: 30
    Accessible.ignored: true
  }
}
