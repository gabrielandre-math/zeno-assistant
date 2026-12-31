// What an answer shows besides words: a line over time, bars side by side, a table. The numbers of this computer are taken
// from its own record here, and not written by the one who answers; everything else is checked before it is drawn.
use crate::assistant::{cut, many, object, word};
use crate::guard;
use crate::history;
use crate::repair::text;
use serde_json::{Value, json};

/// What the record keeps, with its unit.
const MEASURES: [(&str, &str); 15] = [
    ("cpu", "%"), ("memory", "%"), ("heat", "°C"), ("gpu", "%"), ("gpuMemory", "%"), ("gpuHeat", "°C"), ("power", "W"), ("vrm", "°C"), ("board", "°C"), ("ssd", "°C"), ("fan", "rpm"), ("pump", "rpm"), ("disk", "%"), ("swap", "GB"), ("queue", "%"),
];
const SPANS: [&str; 4] = ["hour", "day", "week", "month"];

pub fn unit(k: &str) -> &'static str {
    MEASURES.iter().find(|m| m.0 == k).map_or("", |m| m.1)
}
pub fn shape() -> Value {
    let number = json!({ "type": "number" });
    many(object(&[
        ("kind", json!({ "type": "string", "enum": ["line", "bars", "table"] })), ("title", word()), ("unit", word()),
        ("measures", many(json!({ "type": "string", "enum": MEASURES.map(|m| m.0) }))), ("span", json!({ "type": "string", "enum": SPANS })),
        ("names", many(word())), ("points", many(object(&[("label", word()), ("values", many(number))]))),
        ("columns", many(word())), ("rows", many(many(word()))),
    ]))
}
pub fn words() -> String {
    format!("- shows: charts and tables, only when a change over time, a comparison or several numbers are easier to see than to read, or when one is asked for; at most 3, usually none. `kind`: line for how something changed over time, bars to compare amounts, table for several facts about several things. `title`: what it shows, at most 6 words. For what this computer records, a line has only `measures` (heat is the processor, vrm the regulator of the board, board the air in the case; each one becomes its own chart, at most 3) and `span`, and the numbers are filled in from the record, which {}. For anything else leave `measures` empty and give `points`: each one a short `label` and one number in `values`, or two when two things are compared, with what they are in `names`. `unit`: short (%, °C, GB, h, R$), empty for a count. A table has `columns` and `rows`, with short cells, at most 5 columns and 15 rows. What does not apply stays empty. Every number is one you read: never fill a gap or round to make it look better. The text says what it means and does not go through the numbers again.", history::began())
}
/// Only what can be drawn, with the numbers of the record in place.
pub fn sound(v: &Value) -> Vec<Value> {
    let w = guard::words();
    let mut all = Vec::new();
    for s in v.as_array().into_iter().flatten().take(3) {
        let title = cut(text(s, "title").trim(), 60);
        let unit_of = cut(text(s, "unit").trim(), 6);
        match text(s, "kind").as_str() {
            "line" if s["measures"].as_array().is_some_and(|m| !m.is_empty()) => {
                let span = Some(text(s, "span")).filter(|x| SPANS.contains(&x.as_str())).unwrap_or("day".into());
                for k in s["measures"].as_array().into_iter().flatten().filter_map(Value::as_str).filter(|k| !unit(k).is_empty()).take(3) {
                    let line = history::series(k, &span);
                    if line.len() >= 3 { all.push(json!({ "kind": "line", "title": w.get(&format!("h.m.{k}")), "unit": unit(k), "span": span, "line": line })); }
                }
            }
            "table" => {
                let cols: Vec<String> = s["columns"].as_array().into_iter().flatten().filter_map(Value::as_str).take(6).map(|c| cut(c, 40)).collect();
                let rows: Vec<Vec<String>> = s["rows"].as_array().into_iter().flatten().filter_map(Value::as_array).take(20).map(|r| (0..cols.len()).map(|i| cut(r.get(i).and_then(Value::as_str).unwrap_or(""), 90)).collect()).collect();
                if cols.len() > 1 && !rows.is_empty() { all.push(json!({ "kind": "table", "title": title, "columns": cols, "rows": rows })); }
            }
            kind @ ("bars" | "line") => {
                let points: Vec<Value> = s["points"].as_array().into_iter().flatten().filter_map(|p| {
                    let v: Vec<f64> = p["values"].as_array()?.iter().filter_map(Value::as_f64).filter(|n| n.is_finite()).take(if kind == "bars" { 2 } else { 1 }).collect();
                    (!v.is_empty()).then(|| json!({ "label": cut(&text(p, "label"), 40), "values": v }))
                }).take(if kind == "bars" { 12 } else { 120 }).collect();
                let two = points.iter().all(|p| p["values"].as_array().is_some_and(|v| v.len() == 2));
                let names: Vec<String> = s["names"].as_array().into_iter().flatten().filter_map(Value::as_str).take(if two { 2 } else { 0 }).map(|n| cut(n, 24)).collect();
                if points.len() >= if kind == "bars" { 2 } else { 3 } { all.push(json!({ "kind": kind, "title": title, "unit": unit_of, "names": names, "points": points })); }
            }
            _ => {}
        }
    }
    all.truncate(4);
    all
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn keeps_what_can_be_drawn() {
        let v = json!([
            { "kind": "bars", "title": "Memory", "unit": "GB", "names": ["now", "before"], "points": [{ "label": "a", "values": [3, 2] }, { "label": "b", "values": [1, 4] }], "measures": [], "columns": [], "rows": [], "span": "day" },
            { "kind": "table", "title": "T", "columns": ["a", "b"], "rows": [["1", "2", "3"], ["4"]] },
            { "kind": "bars", "title": "one alone", "points": [{ "label": "a", "values": [3] }] }
        ]);
        let s = sound(&v);
        assert_eq!(s.len(), 2);
        assert_eq!((s[0]["names"][1].as_str(), &s[1]["rows"][1]), (Some("before"), &json!(["4", ""])));
        assert!(shape()["items"]["required"].as_array().unwrap().len() == 9);
    }
}
