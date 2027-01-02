import QtQuick

// What is being done for a request, and for how long
Row {
  id: doing
  property var job: ({})
  readonly property bool going: Services.going(job)
  readonly property int since: (job.state === "working" ? job.at : job.began) || 0
  property int past: 0
  function count() { past = since ? Math.max(0, Math.floor(Date.now() / 1000 - since)) : 0 }
  onSinceChanged: count()
  onVisibleChanged: count()
  spacing: 10
  Timer { interval: doing.past < 60 ? 1000 : 10000; repeat: true; running: doing.visible && doing.going && doing.since > 0; onTriggered: doing.count() }
  Beat { anchors.verticalCenter: parent.verticalCenter; on: doing.going }
  Label {
    font.pixelSize: 12; color: Look.dim
    text: Store.t("as." + (!doing.going || doing.job.state === "working" ? "step." + (doing.going && doing.job.step || "read") : doing.job.state))
      + (doing.going && doing.past >= 15 ? ", " + Store.t(doing.past < 60 ? "as.for.s" : "as.for.min").replace("%1", doing.past < 60 ? doing.past : Math.floor(doing.past / 60)) : "")
  }
}
