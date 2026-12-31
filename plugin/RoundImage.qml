import QtQuick
import Quickshell.Widgets

ClippingRectangle {
  id: frame
  property alias source: image.source
  property alias status: image.status
  property int pixels: 192
  // How much of the picture, from 0 to 1, is empty margin to leave outside.
  property real trim: 0
  color: "transparent"
  visible: image.status === Image.Ready
  Image {
    id: image
    anchors.centerIn: parent; width: parent.width / (1 - frame.trim); height: parent.height / (1 - frame.trim)
    fillMode: Image.PreserveAspectCrop; asynchronous: true; smooth: true; mipmap: frame.trim > 0 || frame.pixels < 192
    sourceSize.width: frame.pixels; sourceSize.height: frame.pixels
  }
}
