import QtQuick
import Quickshell
import "."

// One thing the assistant brought: whose it is, what it says, and what could be done about it.
Item {
  id: matter
  required property var one
  // On the desktop only the two lines; the rest is in the conversation.
  property bool brief: false
  // With room for a line about it.
  property bool spoken: false
  readonly property bool over: Services.dealt.indexOf(Services.keyOf(one)) >= 0
  signal picked()
  signal went()
  signal asked(string text)
  width: parent ? parent.width : 0
  height: lines.height + (brief ? spoken ? 14 : 10 : 16)
  opacity: over ? 0.45 : 1
  Behavior on opacity { NumberAnimation { duration: Pace.fade } }
  // Lit for a moment, when this is the one that was touched outside.
  property bool lit: false
  transformOrigin: Item.Center
  scale: squeeze.value
  Give { id: squeeze; touch: area }

  Rectangle { anchors.fill: parent; anchors.leftMargin: -10; anchors.rightMargin: -10; radius: 12; color: Look.fill; opacity: matter.lit || area.containsMouse ? 1 : 0; Behavior on opacity { id: veil; NumberAnimation { duration: veil.targetValue > 0 ? Pace.lit : Pace.unlit } } }
  Splash { id: splash; anchors.fill: parent; anchors.leftMargin: -10; anchors.rightMargin: -10; radius: 12; held: area.containsPress }
  MouseArea { id: area; anchors.fill: parent; enabled: matter.brief; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onPressed: function(m) { splash.at(m.x + 10, m.y) } onClicked: matter.picked() }
  ServiceMark { y: lines.y + 1; service: matter.one.service || ""; size: matter.brief ? 17 : 20 }
  Column {
    id: lines
    x: matter.brief ? 28 : 34; y: matter.brief ? matter.spoken ? 7 : 5 : 8; width: parent.width - x; spacing: 2
    Item {
      width: parent.width; height: title.height
      Label { id: title; width: parent.width - (when.visible ? when.width + 10 : 0); text: matter.one.title || ""; font.pixelSize: matter.brief ? 12 : 13; font.weight: Font.DemiBold; font.strikeout: matter.over }
      Label { id: when; visible: text !== ""; anchors.right: parent.right; anchors.baseline: title.baseline; text: matter.one.when || ""; font.pixelSize: 11; color: matter.one.urgent && !matter.over ? Look.warn : Look.dim }
    }
    Label { visible: text !== ""; width: parent.width; text: matter.one.line || ""; font.pixelSize: matter.brief ? 11 : 12; color: Qt.tint(Look.dim, Qt.alpha(Look.text, 0.3)); wrapMode: matter.brief && !matter.spoken ? Text.NoWrap : Text.Wrap; maximumLineCount: matter.brief ? matter.spoken ? 2 : 1 : 3 }
    Row {
      visible: !matter.brief; spacing: 16; topPadding: 2
      Link { visible: !!matter.one.ask && !matter.over; text: matter.one.ask || ""; tone: Look.accent; onClicked: matter.asked(Services.about(matter.one)) }
      // Where it is narrow, only "Open": the mark at the left says where.
      Link { visible: !!matter.one.url; text: matter.width < 330 ? Store.t("app.open") : Store.t("as.goto").replace("%1", Services.of(matter.one.service || "").name || Store.t("as.browser")); onClicked: { Quickshell.execDetached(["xdg-open", matter.one.url]); matter.went() } }
      Link { text: Store.t(matter.over ? "as.reopen" : "as.dealt"); onClicked: Services.deal(matter.one, !matter.over) }
    }
  }
  // Under the pointer it can be opened where it lives, or put away, without going into the conversation.
  HoverHandler { id: near; enabled: matter.brief }
  Rectangle {
    readonly property bool on: near.hovered && !area.pressed || see.activeFocus || deal.activeFocus
    visible: matter.brief; opacity: on ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Pace.tint } }
    anchors.right: parent.right; anchors.rightMargin: -5; anchors.verticalCenter: parent.verticalCenter
    width: tools.width + 8; height: 34; radius: 17; color: Look.pale ? "#f4f5f8" : "#3a3f49"
    Row {
      id: tools
      x: 4; y: 4; spacing: 2
      component Tool: Press { width: say.implicitWidth + 22; height: 26; radius: 13; property alias text: say.text; Label { id: say; anchors.centerIn: parent; font.pixelSize: 11; font.weight: Font.DemiBold } }
      Tool { id: see; visible: !!matter.one.url; text: Store.t("as.see"); onClicked: { Quickshell.execDetached(["xdg-open", matter.one.url]); matter.went() } }
      Tool { id: deal; text: Store.t(matter.over ? "as.reopen" : "as.dealt"); onClicked: Services.deal(matter.one, !matter.over) }
    }
  }
}
