pragma Singleton
import QtQuick
import "."

// What every place to write in shares: the words of its menu, and the one the pointer is on.
QtObject {
  id: pen
  property var over: null
  property Words words: Words { directory: Qt.resolvedUrl("i18n") }
  function t(key) { return words.t(key) }
}
