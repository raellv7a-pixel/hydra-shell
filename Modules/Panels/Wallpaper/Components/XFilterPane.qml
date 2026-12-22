import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

// Collapsible, source-aware filter pane for XExplore. It owns presentation and
// emits changed filter values; the explorer owns persistence and searching.
Item {
  id: root

  property string sourceId: "wallhaven"
  property var filters: ({})
  property string screenResolution: "1920x1080"

  signal filterChanged(string key, var value)
  signal resetRequested
  signal closeRequested

  readonly property real scale: Style.uiScaleRatio
  readonly property var colorSwatches: ["660000", "990000", "cc0000", "cc3333", "ea4c88", "993399", "663399", "333399", "0066cc", "0099cc", "66cccc", "77cc33", "669900", "336600", "666600", "999900", "cccc33", "ffff00", "ffcc33", "ff9900", "ff6600", "cc6633", "996633", "663300", "000000", "999999", "cccccc", "ffffff", "424153"]

  function t(key, fallback) {
    const value = I18n.tr(key);
    return (!I18n.isLoaded || value === key || value.indexOf("!!") === 0) ? fallback : value;
  }

  function valueOf(key) {
    return (root.filters && root.filters[key] !== undefined && root.filters[key] !== null) ? String(root.filters[key]) : "";
  }

  function bitSelected(key, bit) {
    const value = (root.valueOf(key) + "000").substring(0, 3);
    return value.charAt(bit) === "1";
  }

  function toggleBit(key, bit) {
    const parts = ((root.valueOf(key) || "000") + "000").substring(0, 3).split("");
    parts[bit] = parts[bit] === "1" ? "0" : "1";
    const next = parts.join("");
    if (next === "000") {
      return;
    }
    root.filterChanged(key, next);
  }

  function setValue(key, value) {
    if (root.valueOf(key) === String(value)) {
      return;
    }
    root.filterChanged(key, value);
  }

  function toggleOrClear(key, value) {
    root.filterChanged(key, root.valueOf(key) === value ? "" : value);
  }

  function toggleListValue(key, value) {
    const current = root.valueOf(key).split(",").filter(item => item !== "");
    const index = current.indexOf(value);
    if (index >= 0) {
      current.splice(index, 1);
    } else {
      current.push(value);
    }
    root.filterChanged(key, current.join(","));
  }

  ColumnLayout {
    anchors.fill: parent
    spacing: Style.marginM

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      NText {
        Layout.fillWidth: true
        text: root.t("wallpaper.x-explore.filters", "Filtros")
        pointSize: Style.fontSizeL
        font.weight: Style.fontWeightBold
        color: HydraColor.mOnSurface
      }

      NIconButton {
        icon: "close"
        tooltipText: I18n.tr("common.close")
        baseSize: 28
        colorBg: HydraColor.mSurfaceContainerHigh
        colorBgHover: HydraColor.mSurfaceContainerHighest
        colorFg: HydraColor.mOnSurfaceVariant
        colorFgHover: HydraColor.mOnSurface
        colorBorder: "transparent"
        colorBorderHover: "transparent"
        onClicked: root.closeRequested()
      }
    }

    NScrollView {
      id: scroll
      Layout.fillWidth: true
      Layout.fillHeight: true
      Layout.preferredHeight: 1
      Layout.minimumHeight: 0
      horizontalPolicy: ScrollBar.AlwaysOff
      verticalPolicy: ScrollBar.AsNeeded
      reserveScrollbarSpace: true
      showGradientMasks: false
      boundsBehavior: Flickable.StopAtBounds

      ColumnLayout {
        width: scroll.availableWidth
        spacing: Style.marginL

        // ------------------------------------------------------------
        // Wallhaven
        // ------------------------------------------------------------
        XFilterSection {
          visible: root.sourceId === "wallhaven"
          title: root.t("wallpaper.x-explore.content", "Conteúdo")

          Flow {
            Layout.fillWidth: true
            spacing: Style.marginS

            Repeater {
              model: [
                {
                  "bit": 0,
                  "label": I18n.tr("common.general")
                },
                {
                  "bit": 1,
                  "label": I18n.tr("wallpaper.panel.categories-anime")
                },
                {
                  "bit": 2,
                  "label": I18n.tr("wallpaper.panel.categories-people")
                }
              ]

              delegate: XFilterChip {
                required property var modelData
                label: modelData.label
                selected: root.bitSelected("categories", modelData.bit)
                onActivated: root.toggleBit("categories", modelData.bit)
              }
            }
          }
        }

        XFilterSection {
          visible: root.sourceId === "wallhaven"
          title: root.t("wallpaper.x-explore.order", "Ordem")

          Flow {
            Layout.fillWidth: true
            spacing: Style.marginS

            Repeater {
              model: [
                {
                  "value": "toplist",
                  "label": root.t("wallpaper.x-explore.sort-top", "Topo")
                },
                {
                  "value": "views",
                  "label": root.t("wallpaper.x-explore.sort-views", "Em alta")
                },
                {
                  "value": "date_added",
                  "label": root.t("wallpaper.x-explore.sort-new", "Novo")
                },
                {
                  "value": "relevance",
                  "label": I18n.tr("wallpaper.panel.sorting-relevance")
                },
                {
                  "value": "favorites",
                  "label": I18n.tr("wallpaper.panel.sorting-favorites")
                },
                {
                  "value": "random",
                  "label": root.t("wallpaper.x-explore.sort-random", "Aleatório")
                }
              ]

              delegate: XFilterChip {
                required property var modelData
                label: modelData.label
                selected: root.valueOf("sorting") === modelData.value
                onActivated: root.setValue("sorting", modelData.value)
              }
            }
          }

          Flow {
            Layout.fillWidth: true
            spacing: Style.marginS
            visible: root.valueOf("sorting") === "toplist"

            Repeater {
              model: [
                {
                  "value": "1d",
                  "label": I18n.tr("wallpaper.panel.range-1d")
                },
                {
                  "value": "3d",
                  "label": I18n.tr("wallpaper.panel.range-3d")
                },
                {
                  "value": "1w",
                  "label": I18n.tr("wallpaper.panel.range-1w")
                },
                {
                  "value": "1M",
                  "label": I18n.tr("wallpaper.panel.range-1m")
                },
                {
                  "value": "3M",
                  "label": I18n.tr("wallpaper.panel.range-3m")
                },
                {
                  "value": "6M",
                  "label": I18n.tr("wallpaper.panel.range-6m")
                },
                {
                  "value": "1y",
                  "label": I18n.tr("wallpaper.panel.range-1y")
                }
              ]

              delegate: XFilterChip {
                required property var modelData
                label: modelData.label
                selected: root.valueOf("topRange") === modelData.value
                onActivated: root.setValue("topRange", modelData.value)
              }
            }
          }

          Flow {
            Layout.fillWidth: true
            spacing: Style.marginS

            Repeater {
              model: [
                {
                  "value": "desc",
                  "label": I18n.tr("wallpaper.panel.order-desc")
                },
                {
                  "value": "asc",
                  "label": I18n.tr("wallpaper.panel.order-asc")
                }
              ]

              delegate: XFilterChip {
                required property var modelData
                label: modelData.label
                selected: root.valueOf("order") === modelData.value
                onActivated: root.setValue("order", modelData.value)
              }
            }
          }
        }

        XFilterSection {
          visible: root.sourceId === "wallhaven"
          title: root.t("wallpaper.x-explore.content-color", "Conteúdo e cor")

          Flow {
            Layout.fillWidth: true
            spacing: Style.marginS

            Repeater {
              model: [
                {
                  "bit": 0,
                  "label": I18n.tr("wallpaper.panel.purity-sfw")
                },
                {
                  "bit": 1,
                  "label": I18n.tr("wallpaper.panel.purity-sketchy")
                },
                {
                  "bit": 2,
                  "label": I18n.tr("wallpaper.panel.purity-nsfw")
                }
              ]

              delegate: XFilterChip {
                required property var modelData
                label: modelData.label
                selected: root.bitSelected("purity", modelData.bit)
                onActivated: root.toggleBit("purity", modelData.bit)
              }
            }
          }

          Flow {
            Layout.fillWidth: true
            spacing: Style.marginS

            XFilterChip {
              label: root.t("wallpaper.x-explore.any", "Qualquer")
              selected: root.valueOf("colors") === ""
              onActivated: root.setValue("colors", "")
            }

            Repeater {
              model: root.colorSwatches

              delegate: XFilterChip {
                required property string modelData
                swatch: true
                swatchColor: "#" + modelData
                label: "#" + modelData
                selected: root.valueOf("colors") === modelData
                onActivated: root.toggleOrClear("colors", modelData)
              }
            }
          }
        }

        XFilterSection {
          visible: root.sourceId === "wallhaven"
          title: root.t("wallpaper.x-explore.format", "Formato")

          ColumnLayout {
            Layout.fillWidth: true
            spacing: Style.marginXS

            NText {
              text: root.t("wallpaper.x-explore.min-size", "Tamanho mínimo")
              pointSize: Style.fontSizeXS
              color: HydraColor.mOnSurfaceVariant
            }

            Flow {
              Layout.fillWidth: true
              spacing: Style.marginS

              Repeater {
                model: [
                  {
                    "value": "",
                    "label": root.t("wallpaper.x-explore.any", "Qualquer")
                  },
                  {
                    "value": "1920x1080",
                    "label": "1080p"
                  },
                  {
                    "value": "2560x1440",
                    "label": "2K"
                  },
                  {
                    "value": "3840x2160",
                    "label": "4K"
                  },
                  {
                    "value": "5120x2880",
                    "label": "5K"
                  },
                  {
                    "value": "7680x4320",
                    "label": "8K"
                  }
                ]

                delegate: XFilterChip {
                  required property var modelData
                  label: modelData.label
                  selected: root.valueOf("atleast") === modelData.value
                  onActivated: root.setValue("atleast", modelData.value)
                }
              }

              XFilterChip {
                label: root.t("wallpaper.x-explore.my-screen", "Sua tela")
                selected: root.valueOf("atleast") === root.screenResolution && root.screenResolution !== ""
                onActivated: root.setValue("atleast", root.screenResolution)
              }
            }
          }

          ColumnLayout {
            Layout.fillWidth: true
            spacing: Style.marginXS

            NText {
              text: root.t("wallpaper.x-explore.exact-size", "Resolução exata")
              pointSize: Style.fontSizeXS
              color: HydraColor.mOnSurfaceVariant
            }

            Flow {
              Layout.fillWidth: true
              spacing: Style.marginS

              Repeater {
                model: [
                  {
                    "value": "",
                    "label": root.t("wallpaper.x-explore.any", "Qualquer")
                  },
                  {
                    "value": "1920x1080",
                    "label": "1080p"
                  },
                  {
                    "value": "2560x1440",
                    "label": "2K"
                  },
                  {
                    "value": "3840x2160",
                    "label": "4K"
                  }
                ]

                delegate: XFilterChip {
                  required property var modelData
                  label: modelData.label
                  selected: root.valueOf("resolutions") === modelData.value
                  onActivated: root.setValue("resolutions", modelData.value)
                }
              }
            }
          }

          ColumnLayout {
            Layout.fillWidth: true
            spacing: Style.marginXS

            NText {
              text: I18n.tr("wallpaper.panel.ratios-label")
              pointSize: Style.fontSizeXS
              color: HydraColor.mOnSurfaceVariant
            }

            Flow {
              Layout.fillWidth: true
              spacing: Style.marginS

              XFilterChip {
                label: root.t("wallpaper.x-explore.any", "Qualquer")
                selected: root.valueOf("ratios") === ""
                onActivated: root.setValue("ratios", "")
              }

              Repeater {
                model: ["16x9", "16x10", "21x9", "32x9", "4x3", "5x4", "3x2"]

                delegate: XFilterChip {
                  required property string modelData
                  label: modelData.replace("x", ":")
                  selected: ("," + root.valueOf("ratios") + ",").indexOf("," + modelData + ",") >= 0
                  onActivated: root.toggleListValue("ratios", modelData)
                }
              }
            }
          }
        }

        XFilterSection {
          visible: root.sourceId === "wallhaven"
          title: root.t("wallpaper.x-explore.limit", "Limite")

          Flow {
            Layout.fillWidth: true
            spacing: Style.marginS

            Repeater {
              model: [
                {
                  "value": "",
                  "label": root.t("wallpaper.x-explore.any", "Qualquer")
                },
                {
                  "value": "1920x1080",
                  "label": "1080p"
                },
                {
                  "value": "2560x1440",
                  "label": "2K"
                },
                {
                  "value": "3840x2160",
                  "label": "4K"
                },
                {
                  "value": "5120x2880",
                  "label": "5K"
                },
                {
                  "value": "7680x4320",
                  "label": "8K"
                }
              ]

              delegate: XFilterChip {
                required property var modelData
                label: modelData.label
                selected: root.valueOf("atmost") === modelData.value
                onActivated: root.setValue("atmost", modelData.value)
              }
            }
          }
        }

        // ------------------------------------------------------------
        // Deck providers
        // ------------------------------------------------------------
        XFilterSection {
          visible: root.sourceId === "unsplash"
          title: root.t("wallpaper.x-explore.order", "Ordem")

          Flow {
            Layout.fillWidth: true
            spacing: Style.marginS

            Repeater {
              model: [
                {
                  "value": "relevant",
                  "label": I18n.tr("wallpaper.panel.sorting-relevance")
                },
                {
                  "value": "latest",
                  "label": root.t("wallpaper.x-explore.sort-new", "Novo")
                }
              ]

              delegate: XFilterChip {
                required property var modelData
                label: modelData.label
                selected: (root.valueOf("order_by") || "relevant") === modelData.value
                onActivated: root.setValue("order_by", modelData.value)
              }
            }
          }
        }

        XFilterSection {
          visible: root.sourceId === "unsplash" || root.sourceId === "pexels"
          title: root.t("wallpaper.x-explore.orientation", "Orientação")

          Flow {
            Layout.fillWidth: true
            spacing: Style.marginS

            Repeater {
              model: root.sourceId === "pexels" ? [
                {
                  "value": "",
                  "label": root.t("wallpaper.x-explore.any", "Qualquer")
                },
                {
                  "value": "landscape",
                  "label": root.t("wallpaper.x-explore.landscape", "Ampla")
                },
                {
                  "value": "portrait",
                  "label": root.t("wallpaper.x-explore.portrait", "Retrato")
                },
                {
                  "value": "square",
                  "label": root.t("wallpaper.x-explore.square", "Quadrada")
                }
              ] : [
                {
                  "value": "",
                  "label": root.t("wallpaper.x-explore.any", "Qualquer")
                },
                {
                  "value": "landscape",
                  "label": root.t("wallpaper.x-explore.landscape", "Ampla")
                },
                {
                  "value": "portrait",
                  "label": root.t("wallpaper.x-explore.portrait", "Retrato")
                },
                {
                  "value": "squarish",
                  "label": root.t("wallpaper.x-explore.square", "Quadrada")
                }
              ]

              delegate: XFilterChip {
                required property var modelData
                label: modelData.label
                selected: root.valueOf("orientation") === modelData.value
                onActivated: root.setValue("orientation", modelData.value)
              }
            }
          }
        }

        XFilterSection {
          visible: root.sourceId === "pexels"
          title: root.t("wallpaper.x-explore.size", "Tamanho")

          Flow {
            Layout.fillWidth: true
            spacing: Style.marginS

            Repeater {
              model: [
                {
                  "value": "",
                  "label": root.t("wallpaper.x-explore.any", "Qualquer")
                },
                {
                  "value": "large",
                  "label": root.t("wallpaper.x-explore.size-large", "Grande")
                },
                {
                  "value": "medium",
                  "label": root.t("wallpaper.x-explore.size-medium", "Média")
                },
                {
                  "value": "small",
                  "label": root.t("wallpaper.x-explore.size-small", "Pequena")
                }
              ]

              delegate: XFilterChip {
                required property var modelData
                label: modelData.label
                selected: root.valueOf("size") === modelData.value
                onActivated: root.setValue("size", modelData.value)
              }
            }
          }
        }

        XFilterSection {
          visible: root.sourceId === "unsplash" || root.sourceId === "pexels"
          title: root.t("wallpaper.x-explore.color", "Cor")

          Flow {
            Layout.fillWidth: true
            spacing: Style.marginS

            XFilterChip {
              label: root.t("wallpaper.x-explore.any", "Qualquer")
              selected: root.valueOf("color") === ""
              onActivated: root.setValue("color", "")
            }

            Repeater {
              model: root.sourceId === "pexels" ? [
                {
                  "value": "red",
                  "label": root.t("wallpaper.x-explore.color-red", "Vermelho")
                },
                {
                  "value": "orange",
                  "label": root.t("wallpaper.x-explore.color-orange", "Laranja")
                },
                {
                  "value": "yellow",
                  "label": root.t("wallpaper.x-explore.color-yellow", "Amarelo")
                },
                {
                  "value": "green",
                  "label": root.t("wallpaper.x-explore.color-green", "Verde")
                },
                {
                  "value": "turquoise",
                  "label": root.t("wallpaper.x-explore.color-turquoise", "Turquesa")
                },
                {
                  "value": "blue",
                  "label": root.t("wallpaper.x-explore.color-blue", "Azul")
                },
                {
                  "value": "violet",
                  "label": root.t("wallpaper.x-explore.color-violet", "Violeta")
                },
                {
                  "value": "pink",
                  "label": root.t("wallpaper.x-explore.color-pink", "Rosa")
                },
                {
                  "value": "black",
                  "label": root.t("wallpaper.x-explore.color-black", "Preto")
                },
                {
                  "value": "white",
                  "label": root.t("wallpaper.x-explore.color-white", "Branco")
                },
                {
                  "value": "gray",
                  "label": root.t("wallpaper.x-explore.color-gray", "Cinza")
                }
              ] : [
                {
                  "value": "black_and_white",
                  "label": root.t("wallpaper.x-explore.color-bw", "Preto e branco")
                },
                {
                  "value": "red",
                  "label": root.t("wallpaper.x-explore.color-red", "Vermelho")
                },
                {
                  "value": "orange",
                  "label": root.t("wallpaper.x-explore.color-orange", "Laranja")
                },
                {
                  "value": "yellow",
                  "label": root.t("wallpaper.x-explore.color-yellow", "Amarelo")
                },
                {
                  "value": "green",
                  "label": root.t("wallpaper.x-explore.color-green", "Verde")
                },
                {
                  "value": "teal",
                  "label": root.t("wallpaper.x-explore.color-teal", "Azul-petróleo")
                },
                {
                  "value": "blue",
                  "label": root.t("wallpaper.x-explore.color-blue", "Azul")
                },
                {
                  "value": "purple",
                  "label": root.t("wallpaper.x-explore.color-purple", "Roxo")
                },
                {
                  "value": "magenta",
                  "label": root.t("wallpaper.x-explore.color-magenta", "Magenta")
                }
              ]

              delegate: XFilterChip {
                required property var modelData
                label: modelData.label
                selected: root.valueOf("color") === modelData.value
                onActivated: root.setValue("color", modelData.value)
              }
            }
          }
        }

        XFilterSection {
          visible: root.sourceId === "unsplash"
          title: root.t("wallpaper.x-explore.content", "Conteúdo")

          Flow {
            Layout.fillWidth: true
            spacing: Style.marginS

            Repeater {
              model: [
                {
                  "value": "high",
                  "label": root.t("wallpaper.x-explore.safe", "Seguro")
                },
                {
                  "value": "low",
                  "label": root.t("wallpaper.x-explore.low", "Amplo")
                }
              ]

              delegate: XFilterChip {
                required property var modelData
                label: modelData.label
                selected: (root.valueOf("content_filter") || "high") === modelData.value
                onActivated: root.setValue("content_filter", modelData.value)
              }
            }
          }
        }

        XFilterSection {
          visible: root.sourceId === "youtube"
          title: root.t("wallpaper.x-explore.duration", "Duração")

          Flow {
            Layout.fillWidth: true
            spacing: Style.marginS

            Repeater {
              model: [
                {
                  "value": 0,
                  "label": root.t("wallpaper.x-explore.any", "Qualquer")
                },
                {
                  "value": 60,
                  "label": root.t("wallpaper.x-explore.upto-1m", "Até 1 min")
                },
                {
                  "value": 240,
                  "label": root.t("wallpaper.x-explore.upto-4m", "Até 4 min")
                },
                {
                  "value": 1200,
                  "label": root.t("wallpaper.x-explore.upto-20m", "Até 20 min")
                }
              ]

              delegate: XFilterChip {
                required property var modelData
                label: modelData.label
                selected: Number(root.valueOf("max_duration") || 0) === Number(modelData.value)
                onActivated: root.setValue("max_duration", modelData.value)
              }
            }
          }
        }

        XFilterSection {
          visible: root.sourceId === "steam"
          title: root.t("wallpaper.x-explore.period", "Período")

          Flow {
            Layout.fillWidth: true
            spacing: Style.marginS

            Repeater {
              model: [
                {
                  "value": 7,
                  "label": root.t("wallpaper.x-explore.days-7", "7 dias")
                },
                {
                  "value": 30,
                  "label": root.t("wallpaper.x-explore.days-30", "30 dias")
                },
                {
                  "value": 90,
                  "label": root.t("wallpaper.x-explore.days-90", "90 dias")
                }
              ]

              delegate: XFilterChip {
                required property var modelData
                label: modelData.label
                selected: Number(root.valueOf("days") || 7) === Number(modelData.value)
                onActivated: root.setValue("days", modelData.value)
              }
            }
          }
        }
      }
    }

    NButton {
      Layout.fillWidth: true
      text: root.t("wallpaper.x-explore.reset", "Redefinir")
      icon: "refresh"
      fontSize: Style.fontSizeS
      backgroundColor: HydraColor.mSurfaceContainerHigh
      textColor: HydraColor.mOnSurface
      hoverColor: HydraColor.mSurfaceContainerHighest
      textHoverColor: HydraColor.mOnSurface
      onClicked: root.resetRequested()
    }
  }
}
