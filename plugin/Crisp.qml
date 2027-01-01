import QtQuick

// The picture of a program or of a file, sharp at any size.
Item {
  id: crisp
  property alias source: picture.source
  property alias status: picture.status
  // The side of the picture that is kept, in pixels of the screen.
  property int pixels: 128
  // How much of it, from 0 to 1, is empty margin to leave outside, and how round its corners are, from 0 to 0.5 of the side.
  property real trim: 0
  property real curve: 0
  Image {
    id: picture
    readonly property int side: Math.round(crisp.pixels * Math.max(1, Screen.devicePixelRatio || 1))
    visible: false; asynchronous: true; smooth: true; mipmap: true; sourceSize: Qt.size(side, side); fillMode: Image.PreserveAspectFit
  }
  ShaderEffect {
    anchors.centerIn: parent
    readonly property real shape: picture.implicitHeight > 0 ? picture.implicitWidth / picture.implicitHeight : 1
    readonly property real across: shape >= 1 ? parent.width : parent.width * shape
    readonly property real down: shape >= 1 ? parent.height / shape : parent.height
    property point grow: Qt.point(across > 0 ? 2 / across : 0, down > 0 ? 2 / down : 0)
    width: across + 2; height: down + 2
    visible: picture.status === Image.Ready
    property var art: picture
    property real trim: crisp.trim
    property real curve: crisp.curve
    fragmentShader: Qt.resolvedUrl("shaders/crisp.frag.qsb")
  }
}
