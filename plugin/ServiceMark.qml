import QtQuick
import QtQuick.Shapes
import "."

// The mark of a service: its own drawing, or its outline in the colour of the text when the mark is of one colour.
Item {
  id: mark
  property string service: ""
  property real size: 22
  // What is known of it, when it is not among the ones everybody has at hand.
  property var given: null
  readonly property var about: given || Services.of(service)
  implicitWidth: size; implicitHeight: size
  Image { visible: !!mark.about.art; anchors.fill: parent; source: mark.about.art ? Qt.resolvedUrl("brands/" + mark.service + ".svg") : ""; sourceSize: Qt.size(96, 96); fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true }
  Image { visible: !!mark.about.logo; anchors.fill: parent; source: (Look.pale ? mark.about.logo : mark.about.night || mark.about.logo) || ""; sourceSize: Qt.size(96, 96); fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true }
  Shape {
    visible: !!mark.about.draw
    width: 24; height: 24; scale: mark.size / 24; transformOrigin: Item.TopLeft
    preferredRendererType: Shape.CurveRenderer
    ShapePath { strokeWidth: -1; fillColor: Look.text; fillRule: ShapePath.WindingFill; PathSvg { path: mark.about.draw || "" } }
  }
  Rectangle {
    visible: !mark.about.art && !mark.about.draw && !mark.about.logo
    anchors.fill: parent; radius: width * 0.28; color: "transparent"; border.width: 1.2; border.color: Look.faint
    Label { anchors.centerIn: parent; text: String(mark.about.name || "").charAt(0).toUpperCase(); font.pixelSize: mark.size * 0.52; font.weight: Font.DemiBold }
  }
}
