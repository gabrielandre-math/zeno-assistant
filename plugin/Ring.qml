import QtQuick
import QtQuick.Shapes
import "."

Item {
  id: ring
  property real value: 0
  property color color: Look.accent
  property real thickness: 2.5
  implicitWidth: 22
  implicitHeight: 22

  Shape {
    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
      strokeWidth: ring.thickness; strokeColor: Look.line; fillColor: "transparent"
      PathAngleArc { centerX: ring.width / 2; centerY: ring.height / 2; radiusX: ring.width / 2 - ring.thickness / 2; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
    }
    ShapePath {
      strokeWidth: ring.thickness; strokeColor: ring.color; fillColor: "transparent"; capStyle: ShapePath.RoundCap
      PathAngleArc { centerX: ring.width / 2; centerY: ring.height / 2; radiusX: ring.width / 2 - ring.thickness / 2; radiusY: radiusX; startAngle: -90; sweepAngle: 360 * sweep.value }
    }
  }
  Spring { id: sweep; target: Math.max(0, Math.min(1, ring.value)); frequency: 9; damping: 0.95 }
}
