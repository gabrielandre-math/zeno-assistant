import QtQuick
import QtQuick.Shapes
import "."

// One measure over time: the average as a line, the highest as a light band above it, and what it was under the pointer.
Item {
  id: chart
  property string title: ""
  property string unit: ""
  // [when, average, highest], the oldest first.
  property var line: []
  property color ink: Look.accent
  property real tall: 92
  // What the bottom and the top stand for; worked out from the numbers when not given.
  property real low: NaN
  property real high: NaN
  implicitHeight: head.height + tall + 26
  width: parent ? parent.width : 300

  readonly property bool percent: unit === "%"
  readonly property var range: {
    if (!isNaN(low) && !isNaN(high)) return [low, high]
    var a = Infinity, b = -Infinity
    line.forEach(function(p) { a = Math.min(a, p[1]); b = Math.max(b, p[2] === undefined ? p[1] : p[2]) })
    if (!isFinite(a)) return [0, 1]
    // A share starts at nothing and goes up to the next round step above it, so that a quiet day is still a line that can be read.
    if (percent) return [0, [5, 10, 20, 40, 60, 80, 100].find(function(t) { return t >= b * 1.05 }) || 100]
    var room = Math.max(1, b - a), step = Math.pow(10, Math.floor(Math.log(room) / Math.LN10))
    step = room / step > 5 ? step * 2 : room / step > 2 ? step : step / 2
    // Degrees and turns say more close up; an amount starts at nothing.
    var from = unit === "°C" || unit === "rpm" ? Math.floor((a - room * 0.25) / step) * step : Math.min(0, Math.floor(a / step) * step)
    return [from, Math.ceil((b + room * 0.1) / step) * step]
  }
  readonly property real t0: line.length ? line[0][0] : 0
  readonly property real t1: line.length ? line[line.length - 1][0] : 1
  readonly property real step: { var d = []; for (var i = 1; i < line.length; i++) d.push(line[i][0] - line[i - 1][0]); d.sort(function(a, b) { return a - b }); return d.length ? d[Math.floor(d.length / 2)] : 1 }
  function px(t) { return plot.width * (t1 > t0 ? (t - t0) / (t1 - t0) : 0.5) }
  function py(v) { return plot.height * (1 - Math.max(0, Math.min(1, (v - range[0]) / (range[1] - range[0] || 1)))) }
  // The time the computer was off is a gap, not a line across it.
  readonly property var pieces: {
    var out = [], now = []
    for (var i = 0; i < line.length; i++) { if (i && line[i][0] - line[i - 1][0] > step * 3.5) { if (now.length) out.push(now); now = [] } now.push(line[i]) }
    if (now.length) out.push(now)
    return out
  }
  readonly property var mids: pieces.map(function(p) { var l = p.map(function(o) { return Qt.point(chart.px(o[0]), chart.py(o[1])) }); return l.length > 1 ? l : [l[0], Qt.point(l[0].x + 1.5, l[0].y)] })
  readonly property var bands: pieces.map(function(p) { var up = p.map(function(o) { return Qt.point(chart.px(o[0]), chart.py(o[2] === undefined ? o[1] : o[2])) }), down = p.map(function(o) { return Qt.point(chart.px(o[0]), chart.py(o[1])) }).reverse(); return up.concat(down, [up[0]]) })
  readonly property int at: { if (!area.containsMouse || !line.length) return -1; var t = t0 + (t1 - t0) * area.mouseX / plot.width, best = 0; for (var i = 1; i < line.length; i++) if (Math.abs(line[i][0] - t) < Math.abs(line[best][0] - t)) best = i; return best }
  readonly property var one: line.length ? line[at < 0 ? line.length - 1 : at] : null
  function written(v) { var d = Math.abs(v) >= 100 || Math.round(v * 10) % 10 === 0 ? 0 : 1; return Store.locale.toString(Number(v), "f", d) + (unit === "%" || unit === "°C" ? "" : " ") + unit }
  function when(t) { var d = new Date(t * 1000); return t1 - t0 > 172800 ? Qt.formatDate(d, Look.shortDay) + (step < 80000 ? " " + Qt.formatTime(d, "HH:mm") : "") : Qt.formatTime(d, "HH:mm") }

  Item {
    id: head
    width: parent.width; height: 24
    Label { height: 20; width: parent.width - read.width - 12; text: chart.title; font.pixelSize: 12; font.weight: Font.DemiBold }
    Row {
      id: read
      anchors.right: parent.right; height: 20; spacing: 8
      Label { height: 20; text: chart.one ? chart.when(chart.one[0]) : ""; font.pixelSize: 11; color: Look.dim; visible: chart.at >= 0 }
      Label { height: 20; text: chart.one ? chart.written(chart.one[1]) : ""; font.pixelSize: 13; font.weight: Font.DemiBold; font.features: ({ tnum: 1 }) }
      Label { height: 20; visible: chart.at >= 0 && chart.one[2] !== undefined && chart.one[2] - chart.one[1] >= 0.5; text: visible ? Store.t("as.peak").replace("%1", chart.written(chart.one[2])) : ""; font.pixelSize: 11; color: Look.dim }
    }
  }
  Item {
    id: plot
    y: head.height + 2; width: parent.width - 38; height: chart.tall
    Repeater {
      model: 3
      Item {
        required property int index
        readonly property real v: chart.range[0] + (chart.range[1] - chart.range[0]) * index / 2
        y: chart.py(v); width: plot.width; height: 1
        Rectangle { width: parent.width; height: 1; color: Look.line }
        Label { x: plot.width + 8; y: -8; height: 16; font.pixelSize: 10; color: Look.faint; text: Store.locale.toString(parent.v, "f", parent.v % 1 ? 1 : 0) }
      }
    }
    Shape {
      anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
      ShapePath { strokeColor: "transparent"; fillColor: Qt.alpha(chart.ink, 0.2); PathMultiline { paths: chart.bands } }
      ShapePath { strokeColor: chart.ink; strokeWidth: 2; fillColor: "transparent"; joinStyle: ShapePath.RoundJoin; capStyle: ShapePath.RoundCap; PathMultiline { paths: chart.mids } }
    }
    // With few measurements each one is a point: a line alone would look like more than it is.
    Repeater { model: chart.line.length <= 14 ? chart.line.length : 0; Rectangle { required property int index; readonly property var p: chart.line[index] || [0, 0]; x: chart.px(p[0]) - 3; y: chart.py(p[1]) - 3; width: 6; height: 6; radius: 3; color: chart.ink } }
    Rectangle { visible: chart.at >= 0; x: chart.one ? chart.px(chart.one[0]) : 0; width: 1; height: parent.height; color: Look.faint }
    Rectangle { visible: chart.one !== null; x: chart.one ? chart.px(chart.one[0]) - 4 : 0; y: chart.one ? chart.py(chart.one[1]) - 4 : 0; width: 8; height: 8; radius: 4; color: chart.ink; border.width: 2; border.color: Look.pale ? "#ffffff" : "#23262d" }
    MouseArea { id: area; anchors.fill: parent; anchors.topMargin: -6; anchors.bottomMargin: -20; hoverEnabled: true; acceptedButtons: Qt.NoButton }
  }
  Label { y: plot.y + plot.height + 5; height: 16; font.pixelSize: 10; color: Look.faint; text: chart.line.length ? chart.when(chart.t0) : "" }
  Label { y: plot.y + plot.height + 5; x: plot.width - width; height: 16; font.pixelSize: 10; color: Look.faint; text: chart.line.length ? chart.when(chart.t1) : "" }
}
