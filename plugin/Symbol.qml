import QtQuick
import QtQuick.Shapes
import "."

// The icons of the bar: one hand, one stroke, on a 24 unit grid.
Item {
  id: symbol
  property string name: ""
  property real size: 18
  property color color: Look.text
  property real stroke: 1.85
  // Jumps a little when it changes.
  property bool lively: false
  implicitWidth: size; implicitHeight: size
  scale: jump.value
  onNameChanged: if (lively) { jump.jump(0.55); jump.running = true }
  onVisibleChanged: if (lively && visible) { jump.jump(0.3); jump.running = true }
  Spring { id: jump; target: 1; frequency: 22; damping: 0.42 }

  readonly property var paths: ({
    cpu: "M9 6h6a3 3 0 0 1 3 3v6a3 3 0 0 1-3 3H9a3 3 0 0 1-3-3V9a3 3 0 0 1 3-3zM10.500 10.500h3v3h-3zM9.500 3v3M14.500 3v3M9.500 18v3M14.500 18v3M3 9.500h3M3 14.500h3M18 9.500h3M18 14.500h3",
    memory: "M4.500 7h15a1.500 1.500 0 0 1 1.500 1.500V16H3V8.500A1.500 1.500 0 0 1 4.500 7zM7.500 10.500v2M12 10.500v2M16.500 10.500v2M6 16v2.500M10 16v2.500M14 16v2.500M18 16v2.500",
    disk: "M6.200 5h11.600L21 13v4.500a1.500 1.500 0 0 1-1.500 1.500h-15A1.500 1.500 0 0 1 3 17.500V13zM3 13h18M17 16h.01",
    wifi: "M2.800 9.300a13.500 13.500 0 0 1 18.400 0M6 12.800a8.800 8.800 0 0 1 12 0M9.200 16.200a4.200 4.200 0 0 1 5.600 0M12 19.300h.01",
    wired: "M10 3.500h4A1.500 1.500 0 0 1 15.500 5v2A1.500 1.500 0 0 1 14 8.500h-4A1.500 1.500 0 0 1 8.500 7V5A1.500 1.500 0 0 1 10 3.500zM4 15.500h3.500V20H4zM16.500 15.500H20V20h-3.500zM12 8.500V12M5.750 15.500V13.500A1.500 1.500 0 0 1 7.250 12h9.500a1.500 1.500 0 0 1 1.500 1.500v2",
    offline: "M2.800 9.300a13.500 13.500 0 0 1 4-2.600M11 5.800a13.500 13.500 0 0 1 10.200 3.500M6 12.800a8.800 8.800 0 0 1 4.500-2.200M9.200 16.200a4.200 4.200 0 0 1 5.600 0M12 19.300h.01M4 4l16 16",
    volume0: "M4 9.500v5h3.500L12 18.500v-13L7.500 9.500z",
    volume1: "M4 9.500v5h3.500L12 18.500v-13L7.500 9.500zM15.300 9.300a4 4 0 0 1 0 5.400",
    volume2: "M4 9.500v5h3.500L12 18.500v-13L7.500 9.500zM15.300 9.300a4 4 0 0 1 0 5.400M18 6.500a7.900 7.900 0 0 1 0 11",
    muted: "M4 9.500v5h3.500L12 18.500v-13L7.500 9.500zM15.800 9.800l4.400 4.400M20.200 9.800l-4.400 4.400",
    moon: "M19.800 14.300A8.200 8.200 0 1 1 9.700 4.200a6.600 6.600 0 0 0 10.100 10.100z",
    mic: "M12 3a3 3 0 0 1 3 3v5a3 3 0 0 1-6 0V6a3 3 0 0 1 3-3zM5.500 11a6.500 6.500 0 0 0 13 0M12 17.500V21",
    event: "M7 5h10a3 3 0 0 1 3 3v9a3 3 0 0 1-3 3H7a3 3 0 0 1-3-3V8a3 3 0 0 1 3-3zM4 10h16M8.500 3v4M15.500 3v4",
    music: "M9 17.500V6.500L19 4.500v11M9 17.500a2.500 2.500 0 1 1-5 0 2.500 2.500 0 0 1 5 0zM19 15.500a2.500 2.500 0 1 1-5 0 2.500 2.500 0 0 1 5 0z",
    sun: "M12 8a4 4 0 1 1 0 8 4 4 0 0 1 0-8zM12 2.800v1.700M12 19.500v1.700M2.800 12h1.700M19.500 12h1.700M5.500 5.500l1.200 1.200M17.300 17.300l1.200 1.200M5.500 18.500l1.200-1.200M17.300 6.700l1.200-1.200",
    partly: "M8.200 7.700a3.600 3.600 0 0 1 6.700-.3M10.800 2.500v1.200M5 5.200l.9.900M16.600 5.200l-.9.900M3.200 10.500h1.300M8 20h8.800a3.900 3.900 0 0 0 .7-7.700 5.500 5.500 0 0 0-10.600 1.200A3.300 3.300 0 0 0 8 20z",
    cloudmoon: "M16.500 3.500a4.600 4.600 0 0 0 4.200 6.300 4.600 4.600 0 0 1-2 1.900M16.500 3.500a4.600 4.600 0 0 0-2.700 3.200M7.500 20h8.800a3.900 3.900 0 0 0 .7-7.700 5.500 5.500 0 0 0-10.600 1.200A3.300 3.300 0 0 0 7.500 20z",
    cloud: "M7.300 18.500h9.600a4.200 4.200 0 0 0 .6-8.350 6 6 0 0 0-11.500 1.350 3.550 3.550 0 0 0 1.300 7z",
    fog: "M7.300 14.500h9.600a4.200 4.200 0 0 0 .6-8.350A6 6 0 0 0 6 7.500a3.550 3.550 0 0 0 1.300 7zM5 18h14M8 21h8",
    rain: "M7.300 14.800h9.600a4.200 4.200 0 0 0 .6-8.350A6 6 0 0 0 6 7.800a3.550 3.550 0 0 0 1.300 7zM8.500 18l-.9 2.300M12.500 18l-.9 2.300M16.500 18l-.9 2.300",
    storm: "M7.300 14.500h9.600a4.200 4.200 0 0 0 .6-8.350A6 6 0 0 0 6 7.500a3.550 3.550 0 0 0 1.300 7zM12.800 13.500L10.500 17.500h3L11.500 21.500",
    snow: "M7.300 14.800h9.600a4.200 4.200 0 0 0 .6-8.350A6 6 0 0 0 6 7.800a3.550 3.550 0 0 0 1.300 7zM8 18.300h.01M12 18.300h.01M16 18.300h.01M10 21h.01M14 21h.01"
  })

  Shape {
    x: (symbol.width - symbol.size) / 2; y: (symbol.height - symbol.size) / 2
    width: 24; height: 24
    scale: symbol.size / 24; transformOrigin: Item.TopLeft
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
      strokeWidth: symbol.stroke * (symbol.size < 20 ? 18 / symbol.size : 1); strokeColor: symbol.color; fillColor: "transparent"
      capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
      PathSvg { path: symbol.paths[symbol.name] || "" }
    }
  }
}
