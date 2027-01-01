import QtQuick
import QtQuick.Shapes
import qs.Commons
import "."

// One drawing of Strokes, in any size. Under 20 pixels the stroke gains weight, so it reads the same.
Item {
  id: symbol
  property string name: ""
  property real size: 18
  property color color: Look.text
  property real stroke: 1.85
  // One drawing turns into the next instead of being swapped for it.
  property bool lively: false
  implicitWidth: size; implicitHeight: size
  property string here: ""
  property string gone: ""
  Component.onCompleted: { here = name; pass.jump(1) }
  onNameChanged: {
    if (here === "" || !lively || Style.reduceMotion) { here = name; gone = ""; pass.jump(1); return }
    if (name === here) return
    gone = here; here = name; pass.jump(0); pass.running = true
  }
  onVisibleChanged: if (lively && visible && !Style.reduceMotion) { gone = ""; pass.jump(0.3); pass.running = true }
  Spring { id: pass; target: 1; kind: Pace.pop; onRunningChanged: if (!running) symbol.gone = "" }

  component Drawing: Shape {
    id: drawing
    property string what: ""
    property real grown: 1
    x: (symbol.width - symbol.size) / 2; y: (symbol.height - symbol.size) / 2
    width: 24; height: 24
    transform: [Scale { origin.x: 12; origin.y: 12; xScale: drawing.grown; yScale: drawing.grown }, Scale { xScale: symbol.size / 24; yScale: symbol.size / 24 }]
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
      strokeWidth: symbol.stroke * (symbol.size < 20 ? 18 / symbol.size : 1); strokeColor: symbol.color; fillColor: Strokes.solid[drawing.what] ? symbol.color : "transparent"
      capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
      PathSvg { path: Strokes.paths[drawing.what] || "" }
    }
  }
  // The one that was there sinks while the new one comes up in its place.
  Loader { active: symbol.gone !== ""; sourceComponent: Drawing { what: symbol.gone; grown: 1 - 0.5 * Math.max(0, Math.min(1, pass.value * 1.6)); opacity: Math.max(0, 1 - pass.value * 2.2) } }
  Drawing { what: symbol.here; grown: 0.45 + 0.55 * pass.value; opacity: symbol.gone === "" ? 1 : Math.max(0, Math.min(1, pass.value * 1.8)) }
}
