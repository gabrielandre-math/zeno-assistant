import QtQuick
import Quickshell
import "."

// Everything of one screen that is not the mark: the conversation, the settings, the notice and the card on the wallpaper.
Item {
  id: deck
  required property Item mark
  property var bar: null
  property var screen: null
  property string screenName: ""
  property string shown: ""
  visible: false

  Connections {
    target: Store
    function onPanelRequested(panel, screen) { if (screen === deck.screenName) deck.shown = deck.shown === panel ? "" : panel; else deck.shown = "" }
  }
  Drawer {
    open: deck.shown === "assistant"; onDismissed: if (deck.shown === "assistant") deck.shown = ""
    source: Component { Talk { anchorItem: deck.mark; bar: deck.bar } }
  }
  Drawer {
    id: options
    readonly property bool wanted: ["settings", "health", "crashes"].indexOf(deck.shown) >= 0
    open: wanted; onDismissed: if (wanted) deck.shown = ""
    source: Component { Options { anchorItem: deck.mark; bar: deck.bar; page: options.wanted ? deck.shown : "settings"; onTurned: function(to) { deck.shown = to } } }
  }
  Loader { active: Services.on; sourceComponent: Notice { screen: deck.screen; screenName: deck.screenName } }
  Loader { active: Services.on && Look.prefs.deskAide !== false && Store.homeScreen === deck.screenName; sourceComponent: Perch { screen: deck.screen; screenName: deck.screenName } }
}
