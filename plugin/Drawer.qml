import QtQuick
import "."

// Builds a panel the first time it opens, and keeps it a minute after it closes.
Item {
  id: drawer
  property bool open: false
  property alias source: panel.sourceComponent
  readonly property alias item: panel.item
  signal dismissed()
  visible: false
  onOpenChanged: if (open) { keep.stop(); if (panel.active) show(); else panel.active = true } else { if (panel.item) panel.item.open = false; keep.restart() }
  function show() { Qt.callLater(function() { if (panel.item) panel.item.open = drawer.open }) }
  Timer { id: keep; interval: 60000; onTriggered: panel.active = false }
  Loader { id: panel; active: false; onLoaded: drawer.show() }
  Connections { target: panel.item; ignoreUnknownSignals: true; function onDismissed() { drawer.dismissed() } function onTucked() { drawer.dismissed() } }
}
