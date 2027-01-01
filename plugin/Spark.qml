import QtQuick
import QtQuick.Shapes
import qs.Commons
import "."

// A short line of the recent past, filled below.
Item {
  id: spark
  property var values: []
  property real ceiling: 100
  property int span: 26
  property color ink: Look.accent
  property int pace: 2000
  property real slip: 0
  onValuesChanged: if (visible && values.length > 1 && !Style.reduceMotion && !Look.prefs.calm) slip = 1
  // It walks half a pixel at a time: every frame of the monitor would show nothing more.
  Timer { interval: 100; repeat: true; running: spark.slip > 0 && spark.visible; onTriggered: spark.slip = Math.max(0, spark.slip - interval / spark.pace) }
  clip: true
  readonly property var line: {
    var v = values, n = span - 1, out = []
    for (var i = 0; i < v.length; i++) out.push(Qt.point(width * (n - (v.length - 1 - i)) / n, height - 1 - (height - 2) * Math.max(0, Math.min(1, v[i] / ceiling))))
    if (out.length === 1) out.unshift(Qt.point(out[0].x - 1, out[0].y))
    return out
  }
  Shape {
    x: spark.slip * spark.width / (spark.span - 1); width: spark.width; height: spark.height; preferredRendererType: Shape.CurveRenderer
    ShapePath {
      strokeColor: "transparent"
      fillGradient: LinearGradient { x1: 0; y1: 0; x2: 0; y2: spark.height; GradientStop { position: 0; color: Qt.alpha(spark.ink, 0.45) } GradientStop { position: 1; color: Qt.alpha(spark.ink, 0.04) } }
      PathPolyline { path: spark.line.length ? [Qt.point(spark.line[0].x, spark.height)].concat(spark.line, [Qt.point(spark.width, spark.height), Qt.point(spark.line[0].x, spark.height)]) : [] }
    }
    ShapePath { strokeColor: spark.ink; strokeWidth: 1.6; fillColor: "transparent"; joinStyle: ShapePath.RoundJoin; PathPolyline { path: spark.line } }
  }
}
