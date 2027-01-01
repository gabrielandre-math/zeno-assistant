import QtQuick
import "."

// What an answer shows besides words: a line over time, bars side by side or a table.
Rectangle {
  id: figure
  required property var one
  readonly property string kind: one.kind || ""
  readonly property var points: one.points || []
  readonly property var names: one.names || []
  readonly property bool two: names.length === 2
  readonly property color other: Qt.tint(Look.dim, Qt.alpha(Look.text, 0.15))
  width: parent ? parent.width : 0; height: body.height + 28; radius: 16; color: Look.fill
  function figureOf(v) { return Store.locale.toString(Number(v), "f", Math.round(v * 100) % 100 === 0 ? 0 : Math.round(v * 100) % 10 === 0 ? 1 : 2) + (!one.unit ? "" : one.unit === "%" || one.unit[0] === "°" ? one.unit : " " + one.unit) }

  Column {
    id: body
    x: 16; y: 14; width: parent.width - 32; spacing: 10
    Item {
      visible: !(figure.kind === "line" && figure.one.line) && (figure.one.title || figure.two); width: parent.width; height: 18
      Label { height: 18; width: parent.width - legend.width - 12; text: figure.one.title || ""; font.pixelSize: 12; font.weight: Font.DemiBold }
      Row {
        id: legend
        visible: figure.two && figure.kind === "bars"; anchors.right: parent.right; height: 18; spacing: 14
        Repeater { model: figure.two ? 2 : 0; Row { required property int index; spacing: 6; Rectangle { width: 8; height: 8; radius: 4; y: 5; color: parent.index ? figure.other : Look.accent } Label { height: 18; font.pixelSize: 11; color: Look.dim; text: figure.names[parent.index] } } }
      }
    }

    // ---- over time, from the record of the computer
    Loader { active: figure.kind === "line" && !!figure.one.line; visible: active; width: parent.width; sourceComponent: Chart { title: figure.one.title; unit: figure.one.unit; line: figure.one.line } }

    // ---- over something else
    Loader {
      active: figure.kind === "line" && !figure.one.line; visible: active; width: parent.width
      sourceComponent: Item {
        id: walk
        readonly property var values: figure.points.map(function(p) { return p.values[0] })
        readonly property real high: Math.max.apply(null, values.concat([0])) || 1
        // From zero, unless all the change would be a flat line at the top: a price, a weight.
        readonly property real least: values.length ? Math.min.apply(null, values) : 0
        readonly property real low: least > 0 && high - least < high * 0.25 ? least - (high - least) * 0.3 : Math.min(0, least)
        readonly property int at: over.containsMouse ? Math.max(0, Math.min(values.length - 1, Math.round(over.mouseX / width * (values.length - 1)))) : values.length - 1
        width: parent ? parent.width : 0; height: 128
        Spark { y: 24; width: parent.width; height: 84; span: Math.max(2, walk.values.length); values: walk.values.map(function(v) { return v - walk.low }); ceiling: (walk.high - walk.low) * 1.08; pace: 1 }
        Rectangle { visible: over.containsMouse; x: walk.width * walk.at / Math.max(1, walk.values.length - 1); y: 24; width: 1; height: 84; color: Look.faint }
        Label { height: 18; font.pixelSize: 13; font.weight: Font.DemiBold; text: figure.figureOf(walk.values[walk.at]) }
        Label { anchors.right: parent.right; height: 18; font.pixelSize: 11; color: Look.dim; text: figure.points[walk.at].label }
        Label { y: 112; height: 16; font.pixelSize: 10; color: Look.faint; text: figure.points[0].label }
        Label { y: 112; anchors.right: parent.right; height: 16; font.pixelSize: 10; color: Look.faint; text: figure.points[figure.points.length - 1].label }
        MouseArea { id: over; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }
      }
    }

    // ---- amounts side by side
    Column {
      id: bars
      visible: figure.kind === "bars"; width: parent.width; spacing: figure.two ? 9 : 7
      readonly property real most: figure.kind === "bars" ? Math.max.apply(null, figure.points.reduce(function(l, p) { return l.concat(p.values) }, [0])) || 1 : 1
      readonly property real words: Math.min(width * 0.38, probe.width + 6)
      Label { id: probe; visible: false; width: implicitWidth; font.pixelSize: 12; text: figure.points.reduce(function(l, p) { return p.label.length > l.length ? p.label : l }, "") }
      Repeater {
        model: figure.kind === "bars" ? figure.points.length : 0
        Item {
          id: bar
          required property int index
          readonly property var p: figure.points[index]
          width: bars.width; height: figure.two ? 30 : 20
          Label { height: parent.height; width: bars.words; font.pixelSize: 12; text: bar.p.label }
          Column {
            x: bars.words + 10; width: parent.width - x; anchors.verticalCenter: parent.verticalCenter; spacing: 2
            Repeater {
              model: bar.p.values.length
              Item {
                id: amount
                required property int index
                width: parent.width; height: figure.two ? 14 : 18
                Rectangle {
                  anchors.verticalCenter: parent.verticalCenter; height: figure.two ? 8 : 10; topRightRadius: 4; bottomRightRadius: 4
                  color: amount.index ? figure.other : Look.accent
                  width: Math.max(2, (amount.width - 74) * Math.max(0, bar.p.values[amount.index]) / bars.most * grow.value)
                  Spring { id: grow; target: 0; kind: Pace.fill; Component.onCompleted: { jump(0); late.start() } }
                  Timer { id: late; interval: 40 + bar.index * 35; onTriggered: grow.target = 1 }
                  Label { x: parent.width + 8; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 11; font.weight: Font.DemiBold; font.features: ({ tnum: 1 }); text: figure.figureOf(bar.p.values[amount.index]) }
                }
              }
            }
          }
        }
      }
    }

    // ---- facts side by side
    Column {
      id: table
      visible: figure.kind === "table"; width: parent.width
      readonly property var cols: figure.one.columns || []
      readonly property var rows: figure.one.rows || []
      readonly property var numeric: cols.map(function(c, i) { return i > 0 && table.rows.every(function(r) { return r[i] === "" || /^[-+~]?\s*(R\$|US\$|€|\$)?\s*[\d.,:]+\s*[^\s\d]{0,5}$/.test(r[i]) }) })
      // Each column takes what its longest cell asks for, within reason.
      readonly property var shares: { var n = cols.map(function(c, i) { return Math.max(5, Math.min(34, table.rows.reduce(function(m, r) { return Math.max(m, r[i].length) }, c.length))) }), sum = n.reduce(function(a, b) { return a + b }, 0) || 1; return n.map(function(v) { return v / sum }) }
      component Cells: Row {
        id: cells
        property var list: []
        property bool heading: false
        width: table.width; topPadding: 7; bottomPadding: 7
        Repeater {
          model: cells.list.length
          Label {
            required property int index
            width: table.width * table.shares[index]; rightPadding: index < cells.list.length - 1 ? 12 : 0
            horizontalAlignment: table.numeric[index] ? Text.AlignRight : Text.AlignLeft
            wrapMode: Text.Wrap; maximumLineCount: 3; verticalAlignment: Text.AlignTop; font.features: ({ tnum: 1 })
            font.pixelSize: cells.heading ? 11 : 12; font.weight: cells.heading ? Font.DemiBold : index ? Font.Normal : Font.Medium; color: cells.heading ? Look.dim : Look.text; text: cells.list[index]
          }
        }
      }
      Cells { list: table.cols; heading: true }
      Repeater {
        model: table.visible ? table.rows.length : 0
        Item {
          id: line
          required property int index
          width: table.width; height: cell.height + 1
          Rectangle { width: parent.width; height: 1; color: Look.line }
          Rectangle { x: -8; y: 1; width: parent.width + 16; height: parent.height - 1; radius: 7; color: Look.fill; visible: at.hovered }
          HoverHandler { id: at }
          Cells { id: cell; y: 1; list: table.rows[line.index] }
        }
      }
    }
  }
}
