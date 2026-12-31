import QtQuick
import "."

Item {
  id: gadget
  property bool preview: false
  property bool seen: true
  property bool held: false
  readonly property bool shown: Services.on && Look.prefs.deskAide !== false
  implicitHeight: preview ? 242 : aide.item ? aide.item.implicitHeight : 62
  signal wanted()
  Aura { radius: 28; busy: Services.busy > 0; lit: gadget.held; calling: !gadget.preview && (Services.fresh > 0 || Services.waiting > 0) }
  Loader {
    id: aide
    anchors.fill: parent; active: !gadget.preview
    sourceComponent: Teller { open: gadget.held; hovered: over.hovered; seen: gadget.seen; onWanted: gadget.wanted() }
  }
  HoverHandler { id: over; enabled: !gadget.preview }
  Column {
    visible: gadget.preview; anchors.centerIn: parent; spacing: 14
    Sigil { size: 46; anchors.horizontalCenter: parent.horizontalCenter }
    Label { text: Services.name; font.pixelSize: 15; font.weight: Font.DemiBold; anchors.horizontalCenter: parent.horizontalCenter }
    Label { text: Store.t(Services.on ? "g.assistant.on" : "g.assistant.off"); font.pixelSize: 12; color: Look.dim; anchors.horizontalCenter: parent.horizontalCenter }
  }
}
