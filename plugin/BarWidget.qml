import QtQuick
import Quickshell
import qs.Ui
import "."

// The mark of the assistant in the bar. A click talks to it, the right button opens its settings, and its light says when it
// works or has something to tell. Before the installer ran, it is the button that opens it.
BarWidget {
  id: root
  moduleName: "io.github.gabrielandre-math.zeno-assistant"
  readonly property var screen: QsWindow.window ? QsWindow.window.screen : null
  readonly property string screenName: screen ? screen.name : ""
  readonly property string installer: decodeURIComponent(String(Qt.resolvedUrl("../install")).replace(/^file:\/\//, ""))
  readonly property bool calls: Services.on && (Services.fresh > 0 || Services.waiting > 0)
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  function stand() {
    Store.edge = bar && bar.position ? bar.position : "top"
    Store.band = barSize
    if (screenName) Store.marks[screenName] = signet
  }
  onScreenNameChanged: stand()
  onBarSizeChanged: stand()
  Connections { target: root.bar; ignoreUnknownSignals: true; function onPositionChanged() { root.stand() } }
  Component.onCompleted: { Store.standing++; stand() }
  Component.onDestruction: { Store.standing--; if (Store.marks[screenName] === signet) delete Store.marks[screenName] }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: Store.ready || root.vertical ? " " : Store.t("setup")
    labelVisible: !Store.ready && !root.vertical
    fixedWidth: Store.ready && !root.vertical ? 32 : -1
    fixedHeight: root.vertical ? 32 : -1
    tooltipText: !Store.ready ? Store.t("setup.note") : !Services.on ? Store.t("bar.off") : Services.task || (root.calls ? Services.speech.text : Store.t("bar.talk"))
    onPressed: function(which) {
      if (!Store.ready) Quickshell.execDetached(["omarchy-launch-floating-terminal-with-presentation", "'" + root.installer.replace(/'/g, "'\\''") + "'"])
      else if (which === Qt.RightButton) Store.panelRequested("settings", root.screenName)
      else Store.talk(signet)
    }
  }
  Item {
    id: signet
    anchors.centerIn: parent; width: 22; height: 22
    visible: Store.ready || root.vertical
    Sigil { anchors.centerIn: parent; size: 17; busy: Services.busy > 0; calling: root.calls; opacity: Services.on ? 1 : 0.6 }
    // Something came and was not seen, or waits for a yes.
    Rectangle {
      visible: scale > 0.02; x: parent.width - 6; y: 0; width: 7; height: 7; radius: 4; color: Services.waiting ? Look.warn : Look.accent
      scale: come.value
      Spring { id: come; target: root.calls ? 1 : 0; frequency: 16; damping: 0.55 }
    }
  }

  Loader { active: Store.ready && root.screenName !== ""; sourceComponent: Deck { mark: signet; bar: root.bar; screen: root.screen; screenName: root.screenName } }
}
