import QtQuick
import Quickshell
import "."

// Tint, rim, shadow and the bend of the edge, in one pass. The blur behind it is Hyprland's (looknfeel.lua).
// The edge bends the wallpaper, so only glass that lies on it does; a panel is one even tone up to its rim.
Item {
  id: glass
  property real radius: height / 2
  property color tint: Look.island
  // Panels float higher than the pills of the bar.
  property bool deep: false
  // Clear glass, as on the dock: hardly any body, and a fainter rim.
  readonly property bool clear: tint.a < 0.5
  property real shade: deep ? 0.12 : 0.1
  property bool lens: !deep && tint.a < 0.9
  readonly property var win: QsWindow.window
  readonly property var out: win && win.screen ? win.screen : null
  readonly property real least: Math.min(width, height) / 2
  readonly property real round: Math.min(radius, least)
  // Full pills stay round; anything squarer gets the continuous corner.
  readonly property real square: least > 0 ? Math.max(0, Math.min(1, (1 - round / least) * 2.5)) : 0

  Image {
    id: paper
    readonly property bool wanted: glass.lens && glass.out !== null && Look.paper !== ""
    visible: false; asynchronous: true; mipmap: true; smooth: true
    source: wanted ? Look.paper : ""
    sourceSize.width: 1280
    // The part of the picture that fills a screen of this shape.
    readonly property rect part: {
      if (status !== Image.Ready || !glass.out || !implicitHeight) return Qt.rect(0, 0, 1, 1)
      var r = (implicitWidth / implicitHeight) / (glass.out.width / glass.out.height)
      return r > 1 ? Qt.rect((1 - 1 / r) / 2, 0, 1 / r, 1) : Qt.rect(0, (1 - r) / 2, 1, r)
    }
  }
  ShaderEffect {
    id: pane
    property real pad: glass.shade > 0 ? soft + drop : 1
    anchors.fill: parent; anchors.margins: -pad
    visible: glass.width > 0.5 && glass.height > 0.5
    property size size: Qt.size(glass.width, glass.height)
    property real bow: Math.max(0.5, Math.min(glass.least, glass.round * (1 + 0.24 * glass.square)))
    property real curve: 2 + 0.9 * glass.square
    property real bezel: Math.max(4, Math.min(16, glass.least * 0.42))
    property real bend: bezel * 2.5
    property real fringe: 0.07
    property bool ready: paper.status === Image.Ready
    property real lens: glass.lens && ready ? strength : 0
    property real strength: ready ? 1 : 0
    Behavior on strength { NumberAnimation { duration: Pace.still(180) } }
    property real flip: GraphicsInfo.api === GraphicsInfo.OpenGL ? -1 : 1
    property real shade: glass.shade
    property real soft: glass.deep ? 26 : 12
    property real drop: glass.deep ? 8 : 3
    property real px: 1 / (Screen.devicePixelRatio || 1)
    property real dull: 1.1
    readonly property real step: 1.8
    property size spread: glass.out ? Qt.size(step / glass.out.width, step / glass.out.height) : Qt.size(0, 0)
    property real tone: 1
    property color tint: glass.tint
    property color shine: glass.clear ? Look.shineClear : Look.shine
    property color line: Look.edge
    property rect place: {
      if (!glass.win || !glass.out) return Qt.rect(0, 0, 1, 1)
      var w = glass.win.width, h = glass.win.height, W = glass.out.width, H = glass.out.height, a = glass.win.anchors
      var x = !a || a.left ? 0 : W - w, y = !a || a.top ? 0 : H - h
      // A window pushed in by a bar says by how much.
      if (glass.win.pushed) { x += glass.win.pushed.x; y += glass.win.pushed.y }
      return Qt.rect(x / W, y / H, w / W, h / H)
    }
    property rect crop: paper.part
    property var behind: paper
    blending: true
    vertexShader: "shaders/glass.vert.qsb"
    fragmentShader: "shaders/glass.frag.qsb"
  }
  // Should the effect ever fail to load, plain glass is still glass.
  Rectangle { anchors.fill: parent; visible: pane.status === ShaderEffect.Error; radius: glass.round; color: Qt.alpha(glass.tint, Math.min(1, glass.tint.a + 0.25)); border.width: 1; border.color: Look.line }
}
