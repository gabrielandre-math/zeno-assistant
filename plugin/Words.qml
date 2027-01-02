import QtQuick
import qs.Commons as Commons
import "."

// The texts of the islands, in the language chosen in the settings or, without
// a choice, in the system's. What a language lacks comes from English.
QtObject {
  id: words
  property var directory: ""
  readonly property string language: Look.prefs.lang || Commons.I18n.language
  readonly property string formats: Look.prefs.lang ? (Commons.I18n.parseCatalog(Commons.I18n.registryFile.text)[Look.prefs.lang] || ({})).formatLocale || Look.prefs.lang : Commons.I18n.formatLocale
  readonly property string at: String(directory).replace(/^file:\/\//, "").replace(/\/+$/, "")
  property Commons.WatchedFile base: Commons.WatchedFile { path: words.at ? words.at + "/en.json" : "" }
  property Commons.WatchedFile own: Commons.WatchedFile { path: words.at && words.language !== "en" ? words.at + "/" + words.language + ".json" : "" }
  function read(raw) { try { return JSON.parse(raw || "{}") } catch (e) { return ({}) } }
  readonly property var all: Object.assign({}, read(base.text), read(own.text))
  function t(key) { return all[key] || key }
}
