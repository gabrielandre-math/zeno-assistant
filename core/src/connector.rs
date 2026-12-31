//! Connectors that are programs of this computer: a folder each in the settings, with a `connector.json` that says what they are
//! called and how they are asked. They bring text and things to be told, and nothing else. Any of them can beat by itself:
//! then what is new about the person comes at once, without a model and without cost.
use crate::assistant::{base, level, name};
use crate::guard::{self, Words, words};
use crate::repair::{load, now, text};
use crate::util::{capture, home, save};
use serde_json::{Value, json};
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::Duration;

/// Under which key they stand among the connections of the accounts.
pub const LOCAL: &str = "local";

pub fn list(v: &Value) -> Vec<String> { v.as_array().into_iter().flatten().filter_map(|x| x.as_str().map(String::from)).collect() }
/// Every one there is, with what a connection needs to be shown and asked.
pub fn all() -> Vec<Value> {
    let mut all: Vec<Value> = std::fs::read_dir(PathBuf::from(home()).join(".config/omarchy/bosun/connectors")).into_iter().flatten().flatten().filter_map(|d| {
        let mut v = load(&d.path().join("connector.json"));
        if !v["name"].is_string() || list(&v["run"]).is_empty() { return None; }
        let id: String = d.file_name().to_string_lossy().chars().map(|c| if c.is_ascii_alphanumeric() { c.to_ascii_lowercase() } else { '-' }).collect();
        // How it is right now comes from its last beat: one that was never asked counts as there.
        let state = if load(&kept(&id))["state"] == "login" { "login" } else { "on" };
        for (k, x) in [("key", json!(LOCAL)), ("id", json!(id)), ("state", json!(state)), ("at", json!(d.path()))] { v[k] = x; }
        Some(v)
    }).collect();
    all.sort_by_key(|l| text(l, "name").to_lowercase());
    all
}
fn kept(id: &str) -> PathBuf { base().join("connectors").join(format!("{id}.json")) }
fn run(l: &Value, args: &[&str], secs: u64) -> Option<(bool, Vec<u8>, Vec<u8>)> {
    let run = list(&l["run"]);
    let mut c = Command::new(PathBuf::from(text(l, "at")).join(run.first()?));
    capture(c.args(&run[1..]).args(args), Duration::from_secs(secs))
}
/// Asks one of them. Nothing back means that it could not be reached; an empty text, that there is nothing.
pub fn ask(l: &Value, args: &[&str]) -> Option<String> {
    let r = run(l, args, 90)?;
    r.0.then(|| String::from_utf8_lossy(&r.1).into_owned())
}
/// The person signs in, in the window that the connector itself opens.
pub fn enter(id: &str) -> i32 {
    let Some(l) = all().into_iter().find(|l| l["id"] == id) else { return 1 };
    let good = run(&l, &["enter"], 700).is_some_and(|r| r.0);
    beat(&l);
    i32::from(!good)
}

/// Whether its gadget is on the desktop.
fn shown(id: &str) -> bool { list(&crate::repair::prefs()["gadgets"]).contains(&format!("link:{id}")) }
/// Once a minute: whoever is due beats, apart from everything else, because each one may take its time.
pub fn minute() {
    for l in all() {
        let (id, every) = (text(&l, "id"), l["pulse"].as_i64().unwrap_or(0));
        if every <= 0 || level(&l) != "tell" && !shown(&id) { continue; }
        let last = std::fs::metadata(kept(&id)).and_then(|m| m.modified()).ok().and_then(|t| t.elapsed().ok()).map_or(i64::MAX, |d| d.as_secs() as i64);
        if last < every * 60 - 20 { continue; }
        std::thread::spawn(move || beat(&l));
    }
}
pub fn beat(l: &Value) -> bool {
    let id = text(l, "id");
    let file = kept(&id);
    let _ = std::fs::create_dir_all(file.parent().unwrap_or(Path::new("/")));
    let Some(v) = run(l, &["beat"], 90).filter(|r| r.0).and_then(|r| serde_json::from_slice::<Value>(&r.1).ok()).filter(Value::is_object) else { return false };
    let before = load(&file);
    if v["state"] != "on" {
        // What was known stays on the screen, with the word that it is not of now.
        let mut old = if before.is_object() { before } else { json!({}) };
        old["state"] = v["state"].clone();
        let good = save(&file, old.to_string().as_bytes(), ".new").is_ok();
        crate::assistant::locals();
        return good;
    }
    let (fresh, seen) = news(&v, &before);
    let mut keep = v.clone();
    keep["seen"] = json!(seen);
    let good = save(&file, keep.to_string().as_bytes(), ".new").is_ok();
    if before["state"] != "on" { crate::assistant::locals(); }
    if level(l) == "tell" && !fresh.is_empty() { tell(l, &fresh); }
    good
}
/// What is about the person and was not there before, and every name already seen. The first beat only learns.
fn news(v: &Value, before: &Value) -> (Vec<Value>, Vec<String>) {
    let items: Vec<&Value> = v["items"].as_array().into_iter().flatten().collect();
    let old = list(&before["seen"]);
    let from = before["at"].as_i64().unwrap_or(0) - 86400;
    let fresh = if before["seen"].is_array() { items.iter().filter(|i| i["mine"] == true && !old.contains(&text(i, "id")) && i["at"].as_i64().unwrap_or(0) > from).map(|i| (*i).clone()).collect() } else { Vec::new() };
    let mut seen: Vec<String> = items.iter().map(|i| text(i, "id")).collect();
    for o in old { if seen.len() < 400 && !seen.contains(&o) { seen.push(o); } }
    (fresh, seen)
}
fn cause(w: &Words, called: &str, all: &[Value]) -> String {
    match all {
        [one] => [text(one, "title"), text(one, "line")].iter().filter(|s| !s.is_empty()).cloned().collect::<Vec<_>>().join(": "),
        _ => w.with("as.link.many", &all.len().to_string()).replace("%2", called),
    }
}
/// The same place as any other news: the conversation, the card, the gadget and the bar.
fn tell(l: &Value, fresh: &[Value]) {
    let w = words();
    let (n, id) = (now(), text(l, "id"));
    let own = format!("{}-news", std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |d| d.as_millis()));
    let items: Vec<Value> = fresh.iter().take(6).map(|i| json!({ "service": id, "title": text(i, "title"), "line": text(i, "line"), "when": "", "start": "", "url": text(i, "url"), "urgent": i["urgent"] == true, "ask": text(i, "ask") })).collect();
    let told = cause(&w, &text(l, "name"), fresh);
    let entry = json!({ "id": own, "kind": "news", "title": text(l, "name"), "ask": "", "who": format!("{LOCAL}:{id}"), "name": name(&w), "voice": name(&w), "agent": "", "auto": true, "state": "found", "began": n, "at": n, "step": "", "cause": told, "details": "", "items": items, "acts": [], "shows": [] });
    guard::edit_at(&crate::team::list(), |all| all.insert(0, entry));
    if crate::assistant::in_sight() || crate::assistant::card(&own) { return; }
    let mut acts = Vec::new();
    if let [one] = fresh && !text(one, "url").is_empty() { acts.push(vec![w.get("as.soon.open").to_string(), "xdg-open".into(), text(one, "url")]); }
    guard::notify("", &text(l, "name"), &told, "󰂚", 20, &acts);
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn only_what_is_new_and_of_the_person() {
        let item = |id: &str, mine: bool, at: i64| json!({ "id": id, "title": id, "mine": mine, "at": at });
        let first = json!({ "at": 1_000_000, "items": [item("a", true, 999_000)] });
        let (fresh, seen) = news(&first, &Value::Null);
        assert!(fresh.is_empty() && seen == ["a"]);
        let mut had = first.clone();
        had["seen"] = json!(seen);
        let next = json!({ "at": 1_000_300, "items": [item("b", true, 1_000_100), item("c", false, 1_000_100), item("d", true, 1_000), item("a", true, 999_000)] });
        let (fresh, seen) = news(&next, &had);
        assert!(fresh.len() == 1 && fresh[0]["id"] == "b" && seen.len() == 4);
    }
}
