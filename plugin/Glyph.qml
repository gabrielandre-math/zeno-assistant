import QtQuick
import "."

// The symbols are wider than the space the font gives them and each starts elsewhere,
// so what is centred is the drawing itself.
Text {
  id: glyph
  textFormat: Text.PlainText
  color: Look.text
  font.family: Look.icons
  font.pixelSize: 16
  horizontalAlignment: Text.AlignHCenter
  verticalAlignment: Text.AlignVCenter
  readonly property rect ink: metrics.tightBoundingRect
  readonly property real advance: metrics.advanceWidth
  TextMetrics { id: metrics; font: glyph.font; text: glyph.text }
  FontMetrics { id: line; font: glyph.font }
  transform: Translate {
    x: glyph.ink.width > 0 ? glyph.advance / 2 - glyph.ink.x - glyph.ink.width / 2 : 0
    y: glyph.ink.height > 0 ? (line.ascent + line.descent) / 2 - line.ascent - glyph.ink.y - glyph.ink.height / 2 : 0
  }
}
