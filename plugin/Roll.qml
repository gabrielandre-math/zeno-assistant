import QtQuick
import qs.Commons
import "."

// Text whose characters roll when they change, each on its own.
Item {
  id: roll
  property string text: ""
  property color color: Look.text
  property int size: 13
  property int weight: Font.DemiBold
  property string family: Look.font
  readonly property real amount: { var m = /-?\d+(?:[.,:]\d+)?/.exec(text); return m ? Number(m[0].replace(/[,:]/, ".")) : 0 }
  property real before: 0
  property bool rising: true
  onAmountChanged: { rising = amount >= before; before = amount }
  // As many places as it ever had: one that comes or goes rolls too, and the others stay who they are.
  property int places: 0
  onTextChanged: places = Math.max(places, text.length)
  implicitWidth: row.implicitWidth
  implicitHeight: probe.implicitHeight
  Label { id: probe; visible: false; text: "0"; font.pixelSize: roll.size; font.weight: roll.weight; font.family: roll.family }
  Row {
    id: row
    layoutDirection: Qt.RightToLeft
    Repeater {
      model: roll.places
      Item {
        id: cell
        required property int index
        readonly property string sign: roll.text.charAt(roll.text.length - 1 - index)
        property string old: ""
        property string fresh: ""
        property bool set: false
        width: next.implicitWidth; height: roll.implicitHeight
        Behavior on width { enabled: cell.set && roll.visible; NumberAnimation { duration: Pace.turn; easing.type: Easing.OutCubic } }
        onSignChanged: {
          if (sign === fresh) return
          old = fresh; fresh = sign
          if (!set || Style.reduceMotion || Look.prefs.calm || !roll.visible) pass.jump(1)
          else { pass.jump(0); pass.running = true }
        }
        Component.onCompleted: { fresh = sign; pass.jump(1); Qt.callLater(function() { cell.set = true }) }
        Spring { id: pass; target: 1; kind: Pace.open }
        component Sign: Label { color: roll.color; font.pixelSize: roll.size; font.weight: roll.weight; font.family: roll.family; font.features: ({ tnum: 1 }) }
        Sign { visible: pass.value < 0.98; y: (roll.rising ? -1 : 1) * pass.value * roll.implicitHeight * 0.7; opacity: Math.max(0, 1 - pass.value * 1.6); text: cell.old }
        Sign { id: next; y: (roll.rising ? 1 : -1) * (1 - pass.value) * roll.implicitHeight * 0.7; opacity: Math.min(1, pass.value * 1.3); text: cell.fresh }
      }
    }
  }
}
