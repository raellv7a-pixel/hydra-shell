import QtQuick

UmbrielSettingsPage {
  id: page
  showStoreHeader: false
  property bool customOnly: false
  UmbrielKeybindsCard {
    customOnly: page.customOnly
  }
}
