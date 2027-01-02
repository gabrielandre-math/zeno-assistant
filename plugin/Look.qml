pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons

QtObject {
  id: look

  // What the settings window writes; the bar and every window read the same file.
  readonly property var defaults: ({ glass: 0.5, accent: "", calm: false, speed: 1, light: true, apps: 12, clock: true, status: true, load: true, desk: true, aide: true, deskAide: true, aideFold: true, places: ({}), deskFiles: true, deskSort: "", bin: true, hide: false, menubar: true, tiles: true, wrap: "need", suit: true, dock: 1, swell: true, colors: "auto", rotate: 30, paperBehind: false, auto: false, lang: "", font: "omarchy", corner: "tl", sounds: false, soundLevel: 0.8, soundTone: "pebble", soundRing: "veranda", soundOff: ["volume"], repairAgent: "off", search: "https://www.google.com/search?q=", power: "auto" })
  property var prefs: defaults
  readonly property FileView prefsFile: FileView {
    path: Quickshell.env("ZENO_SETTINGS") || Quickshell.env("HOME") + "/.config/omarchy/zeno/settings.json"
    watchChanges: true; printErrors: false; blockLoading: true; atomicWrites: true
    onFileChanged: reload()
    onLoaded: { try { look.prefs = Object.assign({}, look.defaults, JSON.parse(text())) } catch (e) { look.prefs = look.defaults } }
  }
  // A day without its year: 05/11 is another day for whoever reads the month first.
  readonly property string shortDay: {
    var l = String(prefs.lang || Commons.I18n.language)
    return /^(en|fil)/.test(l) ? "MMM d" : /^(ja|ko|zh)/.test(l) ? "M/d" : /^hu/.test(l) ? "MM.dd." : /^lt/.test(l) ? "MM-dd" : /^nl/.test(l) ? "dd-MM"
      : /^(bg|cs|da|de|et|fi|hr|is|lv|no|pl|ro|ru|sk|sl|sr|tr|uk)/.test(l) ? "dd.MM" : "dd/MM"
  }
  function choose(key, value) {
    var n = Object.assign({}, prefs); n[key] = value
    if (key === "accent") n.auto = false
    prefs = n
    prefsFile.setText(JSON.stringify(n, null, 1) + "\n")
  }

  // How much the islands may ask of this computer: full, light or low, as `zeno level` settled it.
  property string level: "full"
  // The name of the system: Omarchy, an edition of it that brings this desktop in place, or what the person calls it.
  readonly property FileView calledFile: FileView { path: Quickshell.env("HOME") + "/.config/omarchy/branding/name.txt"; blockLoading: true; printErrors: false }
  readonly property FileView editionFile: FileView { path: "/usr/share/zensphere-os/name"; blockLoading: true; printErrors: false }
  readonly property string system: calledFile.text().trim() || editionFile.text().trim() || "Omarchy"
  readonly property FileView numberFile: FileView { path: "/usr/share/zensphere-os/version"; blockLoading: true; printErrors: false }
  // Its version, as 1.0; empty where this desktop was put over Omarchy by its person.
  readonly property string edition: numberFile.text().trim().split("-")[0]
  readonly property FileView levelFile: FileView {
    path: Quickshell.env("HOME") + "/.local/state/zeno/level"; watchChanges: true; printErrors: false; blockLoading: true
    onFileChanged: reload()
    onLoaded: look.level = text().trim() || "full"
  }

  // What the theme in use asks for (zeno.json in its folder); a change made in the settings wins while it is on.
  readonly property string current: Quickshell.env("HOME") + "/.local/state/omarchy/current"
  property var hints: ({})
  property string paper: ""
  property string theme: ""
  // How bright the wallpaper is behind the menu bar of each size of screen: left, middle and right.
  property var skies: ({})
  readonly property FileView themeFile: FileView {
    path: look.current + "/theme.generation"; watchChanges: true; printErrors: false
    onFileChanged: { reload(); look.lookProc.running = true }
  }
  readonly property Process lookProc: Process {
    running: true
    command: ["bash", "-c", "cd \"$1\" && f=$(readlink -f background); case $f in */loops/*) n=${f##*/}; for e in jpg jpeg png webp; do [ -f \"${f%/loops/*}/${n%.*}.$e\" ] && f=${f%/loops/*}/${n%.*}.$e; done;; esac; echo \"$f\"; cat theme.name; echo; cat theme/zeno.json 2>/dev/null || echo '{}'", "bash", look.current]
    stdout: StdioCollector { onStreamFinished: {
      var at = text.indexOf("{"), head = text.slice(0, at).trim().split("\n")
      look.paper = head[0] ? "file://" + head[0] : ""
      look.theme = (head[1] || "").trim()
      try { look.hints = JSON.parse(text.slice(at)) } catch (e) { look.hints = ({}) }
    } }
  }
  // The wallpaper is a link that is pointed elsewhere, so it is its folder that changes.
  readonly property FileView paperWatch: FileView { path: look.current; watchChanges: true; printErrors: false; preload: false; onFileChanged: look.paperWait.restart() }
  readonly property Timer paperWait: Timer { interval: 300; onTriggered: look.lookProc.running = true }
  readonly property string sizes: Quickshell.screens.map(function(s) { return s.width + "x" + s.height }).filter(function(v, i, all) { return all.indexOf(v) === i }).join(" ")
  function measure() {
    if (paper === "" || sizes === "") return
    skyProc.exec(["nice", "bash", "-c", "f=$1; shift; for s; do w=${s%x*} h=${s#*x}; v=240x$((240 * h / w)); echo \"$s $(magick -define jpeg:size=640x640 \"${f}[0]\" -resize \"$v^\" -gravity center -extent $v +repage -colorspace Gray -write mpr:p +delete '(' mpr:p -gravity north -crop 240x$((240 * 34 / w + 2))+0+0 +repage -scale '3x1!' ')' '(' mpr:p -gravity north -crop 110x$((48 * h / w))+0+$((34 * h / w)) +repage -scale '1x1!' ')' '(' mpr:p -gravity north -crop 40x$((14 * h / w))+0+$((128 * h / w)) +repage -scale '1x1!' ')' +append -format '%[fx:p{0,0}] %[fx:p{1,0}] %[fx:p{2,0}] %[fx:p{3,0}] %[fx:p{4,0}]' info:)\"; done", "bash", paper.replace("file://", "")].concat(sizes.split(" ")))
  }
  onPaperChanged: measure()
  onSizesChanged: measure()
  readonly property Process skyProc: Process {
    stdout: StdioCollector { onStreamFinished: {
      var all = {}
      text.split("\n").forEach(function(l) { var p = l.trim().split(" "); if (p.length === 6) all[p[0]] = p.slice(1).map(Number) })
      if (Object.keys(all).length) look.skies = all
    } }
  }
  // Text and icons that lie straight on the wallpaper. One colour for the whole bar, unless a part of it asks for the other out loud.
  function inkDark(screen, zone) {
    var v = screen ? skies[screen.width + "x" + screen.height] : null
    if (!v) return false
    // The hour and the name of the locked screen: a patch each.
    if (zone > 2) return v[zone] > 0.6
    var whole = (v[0] + v[1] + v[2]) / 3 > 0.62
    return whole ? v[zone] > 0.5 : v[zone] > 0.7
  }
  function inkOn(screen, zone) { return inkDark(screen, zone) ? "#141416" : "#ffffff" }
  readonly property real glass: {
    var own = prefs.themes && prefs.themes[theme]
    return own !== undefined ? own : hints.glass !== undefined ? hints.glass : prefs.glass
  }
  function setGlass(v) {
    if (hints.glass === undefined) { choose("glass", v); return }
    var t = Object.assign({}, prefs.themes); t[theme] = v; choose("themes", t)
  }

  // The Mac's typeface is only licensed for Apple's machines; Inter is the free one drawn after it, with its own cut for large text.
  readonly property bool ownFont: prefs.font !== "omarchy"
  readonly property string font: ownFont ? "Inter" : "Adwaita Sans"
  readonly property string display: ownFont ? "Inter Display" : font
  readonly property string icons: Commons.Style.font.resolvedFamily
  readonly property color text: Commons.Color.foreground
  readonly property color dim: Commons.Util.alpha(Commons.Color.foreground, 0.64)
  readonly property color faint: Commons.Util.alpha(Commons.Color.foreground, 0.4)
  readonly property color accent: prefs.accent ? prefs.accent : Commons.Color.accent
  // Whichever of the two reads better on it.
  readonly property color accentText: weight(accent) > 0.26 ? "#10121c" : "#ffffff"
  function weight(c) {
    function l(v) { return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4) }
    return 0.2126 * l(c.r) + 0.7152 * l(c.g) + 0.0722 * l(c.b)
  }
  readonly property color fill: Commons.Util.alpha(Commons.Color.foreground, 0.075)
  // A switch that is on: a light in the dark, the accent on a pale page.
  readonly property color lit: pale ? accent : "#f4f4f6"
  readonly property color litText: pale ? accentText : weight(accent) > 0.5 ? "#16161a" : accent
  readonly property color fillHover: Commons.Util.alpha(Commons.Color.foreground, 0.14)
  readonly property color line: Commons.Util.alpha(Commons.Color.foreground, 0.13)
  // The rim of the glass, from the lit top to the bottom.
  readonly property bool pale: Commons.Util.luminance(Commons.Color.background) > 0.5
  readonly property color shine: Qt.rgba(1, 1, 1, pale ? 0.95 : 0.5)
  readonly property color shineClear: Qt.rgba(1, 1, 1, pale ? 0.7 : 0.3)
  readonly property color edge: pale ? Qt.rgba(0, 0, 0, 0.1) : "transparent"
  readonly property color warn: "#f2b441"
  readonly property color crit: "#ff5d5d"
  // The body of the glass: a little lighter than the theme, about three quarters of it over whatever is behind.
  readonly property color pane: Qt.tint(Commons.Color.background, Commons.Util.alpha(Commons.Color.foreground, pale ? 0 : 0.1))
  readonly property color island: Commons.Util.alpha(Commons.Color.background, Math.min(1, (pale ? 0.3 : 0.17) + 0.75 * Math.pow(glass, 3.2)))
  readonly property color panel: Commons.Util.alpha(pane, Math.min(1, 0.56 + 0.4 * glass))
  readonly property color block: panel
  // The body of our own windows, over the blur of the compositor.
  readonly property color body: Commons.Util.alpha(Commons.Color.background, Math.min(1, (pale ? 0.8 : 0.72) + 0.26 * Math.pow(glass, 1.4)))
  readonly property color solid: Qt.tint(Commons.Color.background, Commons.Util.alpha(Commons.Color.foreground, pale ? 0.02 : 0.07))
  // Every program on the same rounded square, whatever shape its icon has.
  readonly property bool tiles: prefs.tiles !== false && hints.tiles !== false
  // "need": only the icons that would be lost on the glass get a square. "all": every one of them.
  readonly property string wrap: prefs.wrap === "all" ? "all" : "need"
  readonly property int islandHeight: tiles ? 54 : 38
  // How large the dock is, 1 being as it comes.
  property real dock: Math.max(0.8, Math.min(1.6, prefs.dock || 1))
  Behavior on dock { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
  readonly property real dockHeight: islandHeight * dock
  readonly property int menuHeight: 30
  readonly property int sideWidth: 46
  readonly property int sideMargin: 8
  readonly property int panelRadius: 28
}
