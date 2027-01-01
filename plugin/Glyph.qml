import QtQuick
import "."

// A symbol of the screens, named by its character in the icon font. What we draw comes from Strokes; the font is left
// for what came from elsewhere, and there what is centred is the drawing itself, as the font gives each another place.
Item {
  id: glyph
  property string text: ""
  property color color: Look.text
  property font font
  font.family: Look.icons
  font.pixelSize: 16
  readonly property string drawn: Strokes.of[text] || ""
  implicitWidth: Math.round(font.pixelSize * 0.6); implicitHeight: Math.round(font.pixelSize * 1.32)
  Symbol { visible: glyph.drawn !== ""; anchors.centerIn: parent; name: glyph.drawn; size: glyph.font.pixelSize * 1.08; color: glyph.color; stroke: 1.7 }
  Loader {
    anchors.centerIn: parent
    active: glyph.drawn === "" && glyph.text !== ""
    sourceComponent: Text {
      id: letter
      textFormat: Text.PlainText
      text: glyph.text; font: glyph.font; color: glyph.color
      readonly property rect ink: metrics.tightBoundingRect
      TextMetrics { id: metrics; font: letter.font; text: letter.text }
      FontMetrics { id: line; font: letter.font }
      transform: Translate {
        x: letter.ink.width > 0 ? metrics.advanceWidth / 2 - letter.ink.x - letter.ink.width / 2 : 0
        y: letter.ink.height > 0 ? (line.ascent + line.descent) / 2 - line.ascent - letter.ink.y - letter.ink.height / 2 : 0
      }
    }
  }
}
