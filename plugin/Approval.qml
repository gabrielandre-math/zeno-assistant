import QtQuick
import "."

// What waits for a yes: who it goes to and every word of it in sight before, and any of them can be rewritten.
Rectangle {
  id: card
  required property var job
  required property int at
  readonly property var one: (job.acts || [])[at] || ({ args: {} })
  // The usual names in the language of the person; the rest as the service calls it.
  function label(k) { var n = k.replace(/_/g, " ").replace(/([a-z])([A-Z])/g, "$1 $2").toLowerCase(), key = "f." + n.replace(/ /g, "-"), w = card.t(key); return !w || w.indexOf(key) >= 0 ? n : w }
  readonly property bool open: !one.state
  property bool writing: false
  property var fresh: ({})
  function t(k) { return Store.t("as." + k) }
  function agree() {
    if (!open) return
    if (Object.keys(fresh).length) Services.run(["reword", job.id, String(at), JSON.stringify(fresh)])
    writing = false
    Services.run(["do", job.id, String(at)])
  }
  width: parent ? parent.width : 0; height: inner.height + 28; radius: 16; color: Look.fill
  border.width: open ? 1 : 0; border.color: Look.accent
  Column {
    id: inner
    x: 16; y: 14; width: parent.width - 32; spacing: 12
    Item {
      width: parent.width; height: Math.max(20, what.height)
      ServiceMark { service: card.one.link || ""; size: 20 }
      Column {
        id: what
        x: 32; width: parent.width - 32; spacing: 3
        Label { width: parent.width; wrapMode: Text.Wrap; elide: Text.ElideNone; font.weight: Font.DemiBold; text: card.one.what || "" }
        Label { visible: text !== ""; width: parent.width; wrapMode: Text.Wrap; elide: Text.ElideNone; font.pixelSize: 11; color: Look.dim; text: card.one.why || "" }
      }
    }
    Column {
      x: 32; width: parent.width - 32; spacing: card.writing ? 6 : 4
      Repeater {
        model: Object.keys(card.one.args || {})
        Item {
          id: arg
          required property string modelData
          readonly property var v: card.one.args[modelData]
          readonly property bool words: typeof v === "string"
          readonly property bool live: card.writing && words
          width: parent ? parent.width : 0; height: value.height + (live ? 12 : 0)
          Rectangle { visible: arg.live; x: 104; width: parent.width - 104; height: parent.height; radius: 9; color: Look.fill; border.width: value.activeFocus ? 1 : 0; border.color: Look.accent }
          Label { y: arg.live ? 6 : 0; width: 100; font.pixelSize: 11; color: Look.dim; text: card.label(arg.modelData) }
          TextEdit {
            id: value
            x: 112; y: arg.live ? 6 : 0; width: parent.width - 120
            readOnly: !arg.live; selectByMouse: true; wrapMode: TextEdit.Wrap; textFormat: TextEdit.PlainText
            color: Look.text; selectionColor: Look.accent; selectedTextColor: Look.accentText; font.family: Look.font; font.pixelSize: 12
            Component.onCompleted: text = arg.words ? arg.v : JSON.stringify(arg.v)
            onTextChanged: if (arg.live && text !== arg.v) { var f = Object.assign({}, card.fresh); f[arg.modelData] = text; card.fresh = f }
          }
          EditMenu { anchors.fill: value; edit: value }
        }
      }
    }
    Row {
      x: 32; spacing: 8
      Chip { visible: card.open; strong: true; text: card.t("yes"); onClicked: card.agree() }
      Chip { visible: card.open && !card.writing && Object.keys(card.one.args || {}).some(function(k) { return typeof card.one.args[k] === "string" }); text: card.t("edit"); onClicked: card.writing = true }
      Chip { visible: card.open; text: card.t("no"); onClicked: Services.run(["refuse", card.job.id, String(card.at)]) }
      Beat { visible: card.one.state === "working"; anchors.verticalCenter: parent.verticalCenter }
      Label { visible: !card.open; font.pixelSize: 12; color: card.one.state === "failed" ? Look.warn : card.one.state === "done" ? Look.accent : Look.dim; text: visible ? card.t("act." + card.one.state) : "" }
    }
    Label { visible: card.one.state === "failed" && !!card.one.said; x: 32; width: parent.width - 32; wrapMode: Text.Wrap; elide: Text.ElideNone; font.pixelSize: 11; color: Look.dim; text: card.one.said || "" }
  }
}
