import QtQuick
import "."

// A few options in a row. The highlight runs to the chosen one and takes its width.
Rectangle {
  id: seg
  property var options: []
  property var value
  property int size: 13
  property real pad: 26
  property real cell: 30
  signal chosen(var to)
  width: line.width + 6; height: cell + 6; radius: 10; color: Look.fill
  readonly property int at: options.findIndex(function(o) { return o[0] === value })
  readonly property Item spot: { line.width; return at >= 0 && at < all.count ? all.itemAt(at) : null }
  Rectangle { visible: seg.spot !== null; x: 3 + left.value; y: 3; width: broad.value; height: seg.cell; radius: 10; color: Look.fillHover }
  Spring { id: left; target: seg.spot ? seg.spot.x : 0; frequency: 27; damping: 0.74; rest: 0.05 }
  Spring { id: broad; target: seg.spot ? seg.spot.width : 0; frequency: 27; damping: 0.8; rest: 0.05 }
  Row {
    id: line
    x: 3; y: 3
    Repeater {
      id: all
      model: seg.options
      Press {
        id: one
        required property var modelData
        required property int index
        readonly property bool on: seg.at === index
        width: word.implicitWidth + seg.pad; height: seg.cell; radius: 10; hover: on ? "transparent" : Look.fill
        onClicked: seg.chosen(modelData[0])
        Label { id: word; anchors.centerIn: parent; text: one.modelData[1]; font.pixelSize: seg.size; color: one.on ? Look.text : Look.dim; Behavior on color { ColorAnimation { duration: 140 } } }
      }
    }
  }
}
