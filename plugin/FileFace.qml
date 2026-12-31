import QtQuick
import Quickshell
import "."

// The picture of a file: its own thumbnail, a folder, or a page with a label.
Item {
  id: icon
  required property var entry
  property int pixels: 96
  // Width over height of its own picture, once there is one.
  readonly property real shape: thumb.status === Image.Ready && thumb.implicitHeight > 0 ? thumb.implicitWidth / thumb.implicitHeight : 0
  readonly property string ext: entry && !entry.dir && entry.name.lastIndexOf(".") > 0 ? entry.name.split(".").pop().toLowerCase() : ""
  readonly property bool image: /^(png|jpe?g|webp|gif|bmp|svg|avif|ico)$/.test(ext)
  readonly property bool video: /^(mp4|mkv|webm|mov|avi|m4v)$/.test(ext)
  readonly property string url: entry ? "file://" + entry.path.split("/").map(encodeURIComponent).join("/") : ""
  readonly property var kinds: [
    [/^(js|mjs|ts|tsx|jsx|py|rs|go|c|h|cpp|hpp|cs|java|kt|dart|lua|rb|php|qml|sh|bash|zsh|sql|html|css|scss)$/, "#2b8fe0", "󰅩"],
    [/^(json|toml|ya?ml|ini|conf|xml|env|lock)$/, "#7d8794", "󰒓"], [/^(md|txt|rst|log)$/, "#8a94a3", "󰈙"],
    [/^pdf$/, "#e0483e", "󰈦"], [/^(docx?|odt|rtf)$/, "#2b67c9", "󰈬"], [/^(xlsx?|ods|csv|tsv)$/, "#1f9254", "󰈛"], [/^(pptx?|odp)$/, "#d9612b", "󰈧"],
    [/^(zip|7z|rar|gz|xz|zst|tar|tgz|bz2)$/, "#c98a1b", "󰗄"], [/^(mp3|flac|wav|ogg|opus|m4a|aac)$/, "#d1478b", "󰝚"], [/^(mp4|mkv|webm|mov|avi|m4v)$/, "#7a52d6", "󰕧"],
    [/^(png|jpe?g|webp|gif|bmp|svg|avif|ico|psd|kra|xcf)$/, "#2aa198", "󰋩"], [/^(appimage|deb|rpm|exe|msi|apk|iso|img|dmg)$/, "#5c6773", "󰏗"], [/^(ttf|otf|woff2?)$/, "#5c6773", "󰛖"]
  ]
  readonly property var kind: { for (var i = 0; i < kinds.length; i++) if (kinds[i][0].test(ext)) return kinds[i]; return null }

  Image {
    id: thumb
    anchors.fill: parent
    visible: status === Image.Ready
    source: icon.image ? icon.url : icon.video ? "file://" + icon.home + "/.cache/thumbnails/large/" + Qt.md5(icon.url) + ".png" : ""
    asynchronous: true; fillMode: Image.PreserveAspectFit; sourceSize.width: icon.pixels * 1.6; sourceSize.height: icon.pixels * 1.6
  }
  property string home: Quickshell.env("HOME")
  readonly property string art: Qt.resolvedUrl("files/")
  // The folders of the home that hold one kind of thing.
  readonly property string holds: {
    if (!entry || !entry.dir || entry.path.slice(0, entry.path.lastIndexOf("/")) !== home) return ""
    var n = entry.name.toLowerCase()
    for (var i = 0; i < marks.length; i++) if (marks[i][0].test(n)) return marks[i][1]
    return ""
  }
  readonly property var marks: [[/^downloads?$/, "downloads"], [/^(documents?|documentos)$/, "documents"], [/^(desktop|área de trabalho)$/, "desktop"], [/^(pictures|imagens|fotos)$/, "pictures"], [/^(music|músicas?|musicas?)$/, "music"],
    [/^(videos?|vídeos?)$/, "videos"], [/^(projects?|projetos|work|code|dev|src|build)$/, "code"], [/^(games|jogos)$/, "games"], [/^(applications|apps)$/, "apps"]]
  Image {
    anchors.fill: parent
    visible: !thumb.visible && (icon.entry && icon.entry.dir)
    source: icon.art + "folder" + (icon.holds ? "-" + icon.holds : "") + ".svg"; sourceSize.width: 192; sourceSize.height: 192; fillMode: Image.PreserveAspectFit; mipmap: true
  }
  Image {
    anchors.fill: parent
    visible: !thumb.visible && !(icon.entry && icon.entry.dir)
    source: icon.art + "page.svg"; sourceSize.width: 192; sourceSize.height: 192; fillMode: Image.PreserveAspectFit; mipmap: true
    Rectangle {
      visible: icon.kind !== null && parent.width >= 40
      x: parent.width / 2 - width / 2; y: parent.height * 0.42
      width: parent.width * 0.4; height: width; radius: width * 0.24
      color: icon.kind ? icon.kind[1] : "gray"
      Glyph { anchors.centerIn: parent; text: icon.kind ? icon.kind[2] : ""; font.pixelSize: parent.width * 0.66; color: "white" }
    }
    Glyph { visible: icon.kind !== null && parent.width < 40; anchors.centerIn: parent; anchors.verticalCenterOffset: parent.height * 0.1; text: icon.kind ? icon.kind[2] : ""; font.pixelSize: parent.width * 0.44; color: icon.kind ? icon.kind[1] : "gray" }
  }
}
