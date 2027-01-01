import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "."

// The assistant speaking up. It can be answered, approved or put away right here, and it never takes the keyboard by itself.
PanelWindow {
  id: notice
  property string screenName: ""
  property string shown: ""
  property bool open: false
  // An answer given here goes on here: the card follows what comes next.
  property bool following: false
  readonly property var job: Services.said.find(function(j) { return j.id === notice.shown }) || null
  readonly property var things: job ? (job.items || []).slice(0, 4) : []
  readonly property var acts: job ? job.acts || [] : []
  readonly property bool going: job !== null && Services.going(job)
  readonly property bool asking: acts.some(function(a) { return !a.state })
  readonly property bool held: over.hovered || say.input.activeFocus || going || following || say.text !== ""
  function t(k) { return Store.t("as." + k) }
  // The conversation grows out of the card: it only fades, where it is.
  property bool merging: false
  function close() { open = false; following = false; say.text = ""; say.input.focus = false }
  // What was not answered stays with the assistant: the card is poured into its mark in the bar.
  function away() {
    if (!open) return
    var air = Store.pourers[screenName], to = Store.markOn(screenName)
    if (!air || !to || !air.idle || card.pull !== 0 || come.value < 0.9) { close(); return }
    say.input.focus = false
    air.tuck("notice", Qt.rect(origin.x + card.x, origin.y + card.y, card.width, card.height), function() { come.jump(0); notice.close() }, Qt.point(to.x, to.y), to.side)
  }
  readonly property point origin: Qt.point(left ? side : (screen ? screen.width : 0) - side - width, (screen ? screen.height : 0) - height)
  function talk() { merging = true; Store.talk(card); close() }

  Connections {
    target: Store
    function onTold(id, screen) {
      Services.listFile.reload()
      if (screen !== notice.screenName) { notice.away(); return }
      Services.heard(id)
      // Silence is kept, and the mark in the bar says that there is something.
      if (Store.dnd && !(notice.open && notice.shown === id)) return
      notice.shown = id; notice.following = false; notice.merging = false; notice.open = true; rest.restart()
    }
    // The keyboard goes to whatever was called.
    function onPanelRequested(panel) { if (panel === "assistant") { if (!notice.merging) notice.close() } else say.input.focus = false }
    function onSwitching() { say.input.focus = false }
  }
  Connections { target: Services; function onSent() { if (notice.open && notice.following) { say.text = "" } } function onSaidChanged() { if (notice.following && Services.said.length && Services.said[0].kind === "ask" && Services.said[0].id !== notice.shown && Services.said[0].began >= notice.from) { notice.shown = Services.said[0].id; notice.following = false } } }
  property real from: 0
  function send(text) { if (!text.trim()) return; from = Math.floor(Date.now() / 1000) - 1; following = true; Services.send(text) }
  Timer { id: rest; interval: notice.asking ? 60000 : notice.things.length ? 18000 : 12000; running: notice.open && !notice.held; onTriggered: notice.away() }
  onHeldChanged: if (over.hovered && open) Services.look()

  visible: open || come.value > 0.01
  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  readonly property bool left: Store.edge === "left"
  anchors { bottom: true; right: !left; left: left }
  readonly property real side: (Store.edge === "right" || Store.edge === "left") && !Look.prefs.hide ? Store.band : 0
  margins { right: left ? 0 : side; left: left ? side : 0; bottom: Store.edge === "bottom" ? Store.band : 0 }
  readonly property real wide: 396
  implicitWidth: wide + 60; implicitHeight: Math.min(760, (screen ? screen.height : 1080) - 60)
  // What a field shows over the card.
  property Item over: null
  mask: Region { item: open ? card : null; Region { item: notice.over } }
  WlrLayershell.namespace: "zeno"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: open && (over.hovered || say.input.activeFocus) ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
  HyprlandWindow.visibleMask: Region { x: card.x - 30; y: card.y - 30; width: card.width + 60; height: card.height + 60; Region { item: notice.over } }

  Spring { id: come; target: notice.open ? 1 : 0; kind: notice.open ? Pace.open : Pace.close }
  Spring { id: tall; target: Math.min(inside.height, notice.height - 40); kind: Pace.move; rest: 0.1 }

  Item {
    id: card
    property real pull: 0
    width: notice.wide; height: Math.max(1, tall.value)
    x: (notice.left ? 14 : notice.width - width - 14) + (notice.merging ? 0 : (notice.left ? -1 : 1) * (1 - come.value) * 90) + pull; y: notice.height - height - 18
    opacity: Math.max(0, Math.min(1, come.value * 1.5)) * (1 - Math.min(0.7, Math.abs(pull) / 260)); scale: 0.94 + 0.06 * come.value
    transformOrigin: notice.left ? Item.BottomLeft : Item.BottomRight
    HoverHandler { id: over }
    Tips {}
    // Pulled to the side, it goes.
    DragHandler {
      id: pulls
      target: null; yAxis.enabled: false; xAxis.enabled: true; grabPermissions: PointerHandler.CanTakeOverFromAnything
      dragThreshold: 14
      property bool spent: false
      onActiveTranslationChanged: if (active && !spent) card.pull = notice.left ? Math.min(0, activeTranslation.x) : Math.max(0, activeTranslation.x)
      onActiveChanged: if (active) spent = false; else if (!spent) { if (Math.abs(card.pull) > 90) notice.close(); back.jump(card.pull); back.running = true }
      property Connections fled: Connections { target: Store; function onEscaped() { if (pulls.active && !pulls.spent) { pulls.spent = true; back.jump(card.pull); back.running = true } } }
    }
    Spring { id: back; target: 0; kind: Pace.move; rest: 0.2; onValueChanged: card.pull = value }
    Glass { anchors.fill: parent; radius: 24; tint: Look.panel; deep: true }
    Aura { radius: 24; busy: notice.open && (notice.going || notice.following); calling: true }

    Flickable {
      id: page
      Reel { flick: page }
      anchors.fill: parent; clip: true; contentHeight: inside.height; interactive: inside.height > height + 1; boundsBehavior: Flickable.StopAtBounds
      Column {
        id: inside
        width: parent.width; topPadding: 14; bottomPadding: 14; spacing: 10
        Item {
          x: 18; width: parent.width - 32; height: 26
          Sigil { id: logo; anchors.verticalCenter: parent.verticalCenter; size: 21; busy: notice.going || notice.following; calling: true }
          Label { x: 31; height: parent.height; width: parent.width - x - 40; font.pixelSize: 12; font.weight: Font.DemiBold; text: notice.job && notice.job.kind !== "ask" && notice.job.title ? notice.job.title : Services.name }
          Press { tip: "close"; anchors.right: parent.right; width: 26; height: 26; radius: 13; onClicked: notice.away(); Glyph { anchors.centerIn: parent; text: "󰅖"; font.pixelSize: 12; color: Look.dim } }
        }
        Row { visible: notice.going || notice.following; x: 18; spacing: 10; Beat { anchors.verticalCenter: parent.verticalCenter } Label { font.pixelSize: 12; color: Look.dim; text: notice.t(notice.going && notice.job.state !== "working" ? notice.job.state : "step." + (notice.going && notice.job.step || "read")) } }
        Said {
          x: 18; width: parent.width - 36
          visible: !notice.going && said !== "" && !(notice.job.kind === "news" && notice.things.length)
          said: notice.job ? notice.job.state === "failed" ? notice.t("failed") : notice.job.cause || "" : ""
          maximumLineCount: 8; elide: Text.ElideRight
        }
        Column {
          visible: !notice.going && notice.job !== null && (notice.job.shows || []).length > 0; x: 14; width: parent.width - 28; spacing: 8
          Repeater { model: notice.job ? Math.min(2, (notice.job.shows || []).length) : 0; Figure { required property int index; one: (notice.job.shows || [])[index] || ({}) } }
        }
        Repeater { model: notice.going ? 0 : notice.acts.length; Approval { required property int index; x: 14; width: inside.width - 28; job: notice.job; at: index } }
        Link { visible: !notice.going && notice.job !== null && ((notice.job.items || []).length > 4 || (notice.job.details || "") !== ""); x: 18; tone: Look.accent; text: notice.t("rest"); onClicked: notice.talk() }
        Field { id: say; x: 14; width: parent.width - 28; height: 36; size: 13; hint: notice.t("reply"); onAccepted: notice.send(text); input.Keys.onEscapePressed: notice.away() }
      }
    }
  }
}
