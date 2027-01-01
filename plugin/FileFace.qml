import QtQuick
import Quickshell
import "."

// The picture of a file: its own thumbnail, a folder, or a sheet with the mark of its kind.
// An entry may also say `empty` and `locked`, for a folder.
Item {
  id: icon
  required property var entry
  property int pixels: 96
  property string home: Quickshell.env("HOME")
  // Width over height of its own picture, once there is one.
  readonly property real shape: thumb.status === Image.Ready && thumb.implicitHeight > 0 ? thumb.implicitWidth / thumb.implicitHeight : 0
  readonly property string ext: entry && !entry.dir && entry.name.lastIndexOf(".") > 0 ? entry.name.split(".").pop().toLowerCase() : ""
  readonly property bool image: /^(png|jpe?g|webp|gif|bmp|svg|avif|ico)$/.test(ext)
  readonly property bool video: /^(mp4|mkv|webm|mov|avi|m4v)$/.test(ext)
  readonly property string url: entry ? "file://" + entry.path.split("/").map(encodeURIComponent).join("/") : ""
  readonly property var kinds: [
    [/^(txt|md|rst|log|rtf|org|tex)$/, "text"], [/^(docx?|odt|pages)$/, "document"], [/^pdf$/, "pdf"], [/^(xlsx?|ods|csv|tsv|numbers)$/, "sheet"], [/^(pptx?|odp|key)$/, "slides"],
    [/^(png|jpe?g|webp|gif|bmp|svg|avif|ico|heic|tiff?|raw|psd|kra|xcf)$/, "image"], [/^(mp3|flac|wav|ogg|opus|m4a|aac|aiff?|mid)$/, "audio"], [/^(mp4|mkv|webm|mov|avi|m4v|mpg)$/, "video"],
    [/^(zip|7z|rar|gz|xz|zst|tar|tgz|bz2)$/, "archive"], [/^(ttf|otf|woff2?)$/, "font"], [/^(appimage|deb|rpm|exe|msi|apk|flatpak|run|desktop)$/, "program"], [/^(iso|img|dmg|qcow2|vdi)$/, "disk"],
    [/^(ini|conf|cfg|env|lock|service|rules)$/, "settings"]
  ]
  // A language goes by its letters, each in one tone.
  readonly property var tongues: ({
    js: ["JS", "#a87c00"], mjs: ["JS", "#a87c00"], jsx: ["JSX", "#a87c00"], ts: ["TS", "#2b6cc4"], tsx: ["TSX", "#2b6cc4"], py: ["PY", "#2f6f9f"], rs: ["RS", "#b0552f"], go: ["GO", "#0f8ba6"], c: ["C", "#4a63a8"], h: ["H", "#4a63a8"],
    cpp: ["C++", "#4a63a8"], hpp: ["H++", "#4a63a8"], cs: ["C#", "#7a4bb5"], java: ["JAVA", "#b5502f"], kt: ["KT", "#8a4bd0"], swift: ["SWFT", "#d3582a"], dart: ["DART", "#1478a8"], lua: ["LUA", "#3b4fa0"], rb: ["RB", "#b8322f"], php: ["PHP", "#5a63a8"],
    qml: ["QML", "#2f9a4f"], sh: ["SH", "#47556e"], bash: ["SH", "#47556e"], zsh: ["SH", "#47556e"], sql: ["SQL", "#1f7f8f"], html: ["HTML", "#cf4a24"], css: ["CSS", "#2b62c9"], scss: ["SCSS", "#b84a85"], vue: ["VUE", "#2f9a6a"],
    json: ["JSON", "#6a7488"], toml: ["TOML", "#8a5a3a"], yaml: ["YAML", "#a23f4a"], yml: ["YML", "#a23f4a"], xml: ["XML", "#c0702a"]
  })
  readonly property var tongue: tongues[ext] || null
  readonly property string kind: { for (var i = 0; i < kinds.length; i++) if (kinds[i][0].test(ext)) return kinds[i][1]; return "" }
  // The folders of the home that hold one kind of thing, and the places that are not on this machine.
  readonly property string holds: {
    if (!entry || !entry.dir) return ""
    if (entry.locked) return "locked"
    if (entry.path === home) return "home"
    var n = entry.name.toLowerCase(), i
    if (/\/gvfs\/[^/]+$/.test(entry.path)) return "network"
    if (entry.path.slice(0, entry.path.lastIndexOf("/")) === home) for (i = 0; i < marks.length; i++) if (marks[i][0].test(n)) return marks[i][1]
    return entry.empty ? "empty" : ""
  }
  readonly property var marks: [[/^downloads?$/, "downloads"], [/^(documents?|documentos)$/, "documents"], [/^(desktop|área de trabalho)$/, "desktop"], [/^(pictures|imagens|fotos)$/, "pictures"], [/^(music|músicas?|musicas?)$/, "music"], // pt
    [/^(videos?|vídeos?)$/, "videos"], [/^(projects?|projetos|work|code|dev|src|build)$/, "code"], [/^(games|jogos)$/, "games"], [/^(applications|apps)$/, "apps"], [/^(dropbox|google drive|onedrive|nextcloud|icloud|nuvem|cloud)$/, "cloud"]] // pt
  readonly property bool large: width >= 40
  // Under 36 pixels the mark is drawn bigger and with a heavier line.
  readonly property bool small: width < 36 && face !== "folder" && face !== "folder-empty" && face !== "disk-image"
  readonly property string face: !entry ? "file" : entry.dir ? "folder" + (holds ? "-" + holds : "") : tongue ? (large ? "file-letters" : "file-code") : kind === "disk" ? "disk-image" : "file" + (kind ? "-" + kind : "")

  Image {
    id: thumb
    anchors.fill: parent
    visible: status === Image.Ready
    source: icon.image ? icon.url : icon.video ? "file://" + icon.home + "/.cache/thumbnails/large/" + Qt.md5(icon.url) + ".png" : ""
    asynchronous: true; fillMode: Image.PreserveAspectFit; sourceSize.width: icon.pixels * 1.6; sourceSize.height: icon.pixels * 1.6
  }
  Crisp {
    id: sheet
    readonly property real side: Math.min(width, height)
    anchors.fill: parent
    visible: !thumb.visible
    source: Qt.resolvedUrl("files/" + (icon.small ? "small/" : "") + icon.face + ".svg"); pixels: icon.pixels > 128 ? 256 : 128
    // The letters, on the sheet or on the red of a PDF. A kind nobody knows shows its own, in gray.
    Text {
      readonly property bool pdf: icon.kind === "pdf"
      visible: icon.large && text !== ""
      x: parent.width / 2 - width / 2 - sheet.side * 0.006; y: parent.height / 2 + sheet.side * (pdf ? 0.1375 : 0.115) - height / 2; width: sheet.side * 0.52; horizontalAlignment: Text.AlignHCenter
      text: !icon.entry || icon.entry.dir ? "" : pdf ? "PDF" : icon.tongue ? icon.tongue[0] : icon.kind === "" && /^[a-z0-9]{1,4}$/.test(icon.ext) ? icon.ext.toUpperCase() : ""
      color: pdf ? "#ffffff" : icon.tongue ? icon.tongue[1] : "#7b879b"
      font.family: Look.font; font.weight: Font.Bold; font.pixelSize: Math.max(6, sheet.side * (pdf ? 0.165 : text.length > 3 ? 0.17 : text.length > 2 ? 0.2 : 0.26)); font.letterSpacing: pdf ? sheet.side * 0.006 : 0
    }
  }
}
