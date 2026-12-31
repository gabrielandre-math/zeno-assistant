import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons

// Windows of their own do not hear about a new theme, as the shell does.
Item {
  id: follow
  visible: false
  signal changed()
  FileView {
    path: Quickshell.env("HOME") + "/.local/state/omarchy/current/theme.generation"
    watchChanges: true; printErrors: false
    onFileChanged: { reload(); settle.restart() }
  }
  Timer { id: settle; interval: 200; onTriggered: { Commons.Color.colorsFile.reload(); Commons.Color.shellFile.reload(); follow.changed() } }
}
