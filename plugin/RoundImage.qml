import QtQuick
import Quickshell.Widgets
import qs.Commons
import "."

ClippingRectangle {
  id: frame
  property string source: ""
  property alias status: image.status
  property int pixels: 192
  // How much of the picture, from 0 to 1, is empty margin to leave outside.
  property real trim: 0
  // The picture that was here stays until the next one is ready, and melts into it. For covers, not for icons.
  property bool melts: false
  property string last: ""
  property string shown: ""
  color: "transparent"
  visible: image.status === Image.Ready || last !== ""
  onSourceChanged: {
    if (melts && shown !== "" && source !== "" && frame.opacity > 0 && !Style.reduceMotion) { last = shown; melt.jump(0) }
    else last = ""
    image.source = source
  }
  function ready() { if (image.status === Image.Error) last = ""; if (image.status !== Image.Ready) return; shown = source; if (last !== "") melt.running = true }
  Spring { id: melt; value: 1; target: 1; kind: Pace.unfold; running: false; onRunningChanged: if (!running && value > 0.5) frame.last = "" }
  Loader {
    anchors.fill: parent; active: frame.last !== ""
    sourceComponent: Image { source: frame.last; fillMode: Image.PreserveAspectCrop; asynchronous: false; smooth: true; mipmap: frame.pixels < 192; sourceSize.width: frame.pixels; sourceSize.height: frame.pixels }
  }
  Image {
    id: image
    anchors.centerIn: parent; width: parent.width / (1 - frame.trim); height: parent.height / (1 - frame.trim)
    opacity: frame.last !== "" ? Math.max(0, Math.min(1, melt.value)) : 1
    fillMode: Image.PreserveAspectCrop; asynchronous: true; smooth: true; mipmap: frame.trim > 0 || frame.pixels < 192
    sourceSize.width: frame.pixels; sourceSize.height: frame.pixels
    onStatusChanged: frame.ready()
  }
}
