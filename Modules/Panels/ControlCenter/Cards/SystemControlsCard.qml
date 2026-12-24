import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Hardware
import qs.Services.Media
import qs.Widgets

DashboardCard {
  id: systemControlsCard

  styleKey: "systemControls"
  styleRoot: true
  detailTransition: true
  detailTransitionDirection: "left"


  ColumnLayout {
    anchors.fill: parent
    anchors.margins: Style.marginL
    spacing: Style.marginL

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginM

      NText {
        Layout.fillWidth: true
        text: panelRoot.tr("audio")
        pointSize: Style.fontSizeXL
        font.weight: Style.fontWeightSemiBold
        color: panelRoot.componentText("systemControls", true)
        elide: Text.ElideRight
      }

      SubmoduleButton {
        visible: panelRoot.audioControlsEnabled
        panelRoot: systemControlsCard.panelRoot
        targetView: "audio"
        tooltipText: panelRoot.tr("audioDetails")
      }
    }

    ControlSlider {
      visible: panelRoot.audioControlsEnabled
      panelRoot: systemControlsCard.panelRoot
      labelText: panelRoot.tr("volume")
      valueText: Math.round(AudioService.volume * 100) + "%"
      value: AudioService.volume
      reactiveEffect: panelRoot.audioSliderEffect
      reactiveActive: panelRoot.sliderSpectrumDemand && panelRoot.motion.activity > 0
      reactiveLevel: reactiveActive ? panelRoot.spectrumAverage() : 0
      reactiveValues: SpectrumService.values
      reactiveOverflow: true
      motion: panelRoot.motion
      options: panelRoot.motionOptions
      enabled: AudioService.sink !== null || AudioService.wpctlAvailable
      onMoved: value => AudioService.setVolume(value)
    }

    ControlSlider {
      visible: panelRoot.audioControlsEnabled
      panelRoot: systemControlsCard.panelRoot
      labelText: panelRoot.tr("microphone")
      valueText: Math.round(AudioService.inputVolume * 100) + "%"
      value: AudioService.inputVolume
      // Input capture is opt-in and limited to the audio detail view.
      reactiveEffect: "none"
      motion: null
      options: panelRoot.motionOptions
      enabled: AudioService.hasInput || AudioService.wpctlAvailable
      onMoved: value => AudioService.setInputVolume(value)
    }

    ControlSlider {
      visible: panelRoot.brightnessControlEnabled
      panelRoot: systemControlsCard.panelRoot
      labelText: panelRoot.tr("brightness")
      valueText: Math.round(panelRoot.currentBrightness() * 100) + "%"
      value: panelRoot.currentBrightness()
      reactiveEffect: "none"
      reactiveActive: false
      motion: null
      options: panelRoot.motionOptions
      enabled: BrightnessService.monitors.length > 0
      onMoved: value => BrightnessService.setBrightness(value)
    }

    Item {
      Layout.fillHeight: true
    }
  }

  TapHandler {
    acceptedButtons: Qt.RightButton
    onTapped: {
      if (panelRoot.audioControlsEnabled)
        panelRoot.activeDetailView = "audio";
    }
  }
}
