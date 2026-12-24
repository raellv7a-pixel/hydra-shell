import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.System
import qs.Widgets

Rectangle {
  id: root

  Layout.fillWidth: true
  implicitHeight: Math.max(Math.round(255 * Style.uiScaleRatio), content.implicitHeight + Style.marginXL * 2)
  radius: Luminous.radius
  color: Luminous.surface
  clip: true

  readonly property real sideMargin: 30 * Style.uiScaleRatio
  readonly property bool narrowBanner: root.width < 660 * Style.uiScaleRatio
  readonly property int portraitSide: Math.round((root.narrowBanner ? 72 : 88) * Style.uiScaleRatio)
  readonly property int portraitBorder: Style.borderS
  readonly property int portraitPadding: Style.marginXS
  readonly property int portraitInset: root.portraitBorder + root.portraitPadding
  readonly property int portraitRadius: Math.round(root.portraitSide * 0.24)
  readonly property int portraitGap: Math.round(16 * Style.uiScaleRatio)
  readonly property int portraitHoverDuration: Math.max(1, Math.round(180 * Style.motionTimeScale))
  readonly property real monogramPointSize: Math.max(1, Math.round(((root.portraitSide - 2 * root.portraitInset) / Math.max(0.01, Style.uiScaleRatio)) * 0.46))
  readonly property string avatarPath: {
    const path = Settings.preprocessPath(Settings.data.general.avatarImage);
    return typeof path === "string" ? path : "";
  }
  readonly property string profileInitial: {
    const name = (HostService.displayName || "").trim();
    return name.length > 0 ? name.charAt(0).toUpperCase() : "?";
  }

  function displayValue(value) {
    return value && value.length > 0 ? value : I18n.tr("panels.general.profile-system-info-unavailable");
  }

  ProfileHalftone {
    anchors.fill: parent
  }

  ProfileSystemInfo {
    id: info
  }

  ColumnLayout {
    id: content
    anchors.left: parent.left
    anchors.leftMargin: root.sideMargin
    anchors.verticalCenter: parent.verticalCenter
    width: Math.max(0, root.width * 0.6 - root.sideMargin)
    spacing: Style.marginS

    RowLayout {
      Layout.fillWidth: true
      spacing: root.portraitGap

      Rectangle {
        id: portraitFrame

        Layout.preferredWidth: root.portraitSide
        Layout.preferredHeight: root.portraitSide
        Layout.alignment: Qt.AlignVCenter
        radius: root.portraitRadius
        color: HydraColor.mSurfaceContainerHigh
        border.width: root.portraitBorder
        border.color: contourColor
        Accessible.ignored: true

        property color contourColor: portraitHover.hovered
          ? HydraColor.mPrimary
          : HydraColor.blend(HydraColor.mSurfaceContainerHigh, HydraColor.mPrimary, 0.55)

        Behavior on contourColor {
          enabled: Luminous.motion
          ColorAnimation {
            duration: root.portraitHoverDuration
            easing.type: Easing.OutCubic
          }
        }

        gradient: Gradient {
          GradientStop { position: 0.0; color: HydraColor.mSurfaceContainerHigh }
          GradientStop { position: 1.0; color: HydraColor.mSurfaceContainerHighest }
        }

        NImageRounded {
          id: portrait

          anchors.fill: parent
          anchors.margins: root.portraitInset
          radius: Math.max(0, portraitFrame.radius - root.portraitInset)
          imagePath: root.avatarPath
          borderWidth: 0
          Accessible.ignored: true
        }

        NText {
          anchors.fill: portrait
          visible: root.avatarPath.length === 0 || portrait.status !== Image.Ready
          horizontalAlignment: Text.AlignHCenter
          verticalAlignment: Text.AlignVCenter
          text: root.profileInitial
          pointSize: root.monogramPointSize
          font.weight: Style.fontWeightBold
          color: HydraColor.mOnSurface
          elide: Text.ElideNone
          wrapMode: Text.NoWrap
          Accessible.ignored: true
        }

        HoverHandler {
          id: portraitHover
          blocking: false
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXXS

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: HostService.displayName
          pointSize: Style.fontSizeXXXL + 6
          font.weight: Style.fontWeightBold
          color: HydraColor.mOnSurface
          elide: Text.ElideRight
          wrapMode: Text.NoWrap
        }

        RowLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginXS

          Image {
            visible: HostService.osLogo !== ""
            source: HostService.osLogo
            sourceSize.height: Math.round(32 * Style.uiScaleRatio)
            Layout.preferredWidth: Math.round(18 * Style.uiScaleRatio)
            Layout.preferredHeight: Math.round(18 * Style.uiScaleRatio)
            Layout.alignment: Qt.AlignVCenter
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            asynchronous: true
            Accessible.ignored: true
          }

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: {
              const parts = [];
              if (HostService.osPretty)
                parts.push(HostService.osPretty);
              parts.push(root.displayValue(info.kernel));
              return parts.join(" · ");
            }
            pointSize: Style.fontSizeS
            color: HydraColor.mOnSurfaceVariant
            elide: Text.ElideRight
            wrapMode: Text.NoWrap
          }
        }
      }
    }

    GridLayout {
      Layout.fillWidth: true
      Layout.topMargin: Style.marginXS
      columns: 2
      columnSpacing: Style.marginM
      rowSpacing: Style.marginXXS

      NText {
        text: I18n.tr("panels.about.system-cpu")
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        Layout.alignment: Qt.AlignLeft | Qt.AlignTop
      }
      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: root.displayValue(info.cpu)
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
      }

      NText {
        text: I18n.tr("panels.about.system-gpu")
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        Layout.alignment: Qt.AlignLeft | Qt.AlignTop
      }
      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: root.displayValue(info.gpu)
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
      }

      NText {
        text: I18n.tr("panels.about.system-memory")
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        Layout.alignment: Qt.AlignLeft | Qt.AlignTop
      }
      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: root.displayValue(info.ram)
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
      }
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      Layout.topMargin: Style.marginXS
      text: info.age !== "" ? I18n.tr("panels.general.profile-installation-age", {
        days: Number(info.age)
      }) : I18n.tr("panels.general.profile-installation-age-unavailable")
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      elide: Text.ElideRight
      wrapMode: Text.NoWrap
    }
  }
}
