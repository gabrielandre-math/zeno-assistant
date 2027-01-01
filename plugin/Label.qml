import QtQuick
import "."

Text {
  textFormat: Text.PlainText
  color: Look.text
  font.family: Look.font
  font.pixelSize: 13
  // Letters this large are drawn from their outline: scaled from the small ones, their curves show corners.
  renderType: font.pixelSize >= 40 ? Text.CurveRendering : Text.QtRendering
  elide: Text.ElideRight
  verticalAlignment: Text.AlignVCenter
}
