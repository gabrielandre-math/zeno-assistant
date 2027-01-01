// What this computer is like over time. The watcher already looks around every few seconds: here one line is kept for every
// five minutes, and one for every day that ended. From that comes what is usual for this machine, and so what stopped
// being usual. Nothing of it leaves the computer by itself: names of programs and numbers, no windows and no content.
use crate::guard;
use crate::nvml::Nvml;
use crate::repair::{load, now, text};
use crate::util::{capture, home, out, read, save, which};
use crate::{load, machine};
use serde_json::{Map, Value, json};
use std::collections::BTreeMap;
use std::io::Write;
use std::path::PathBuf;
use std::process::Command;
use std::time::Duration;

/// Looks in one line, and lines in an hour.
pub const EVERY: u64 = 20;
const HOUR: usize = 12;
const KEEP: i64 = 35 * 86400;
const MB: f64 = 1048576.0;
/// Days it takes to know what is usual.
const ENOUGH: usize = 5;

fn base() -> PathBuf {
    PathBuf::from(home()).join(".local/state/zeno/history")
}
fn file(name: &str) -> PathBuf {
    base().join(name)
}
fn local(t: i64) -> libc::tm {
    unsafe {
        let mut tm = std::mem::zeroed();
        libc::localtime_r(&t, &mut tm);
        tm
    }
}
fn day_of(t: i64) -> String {
    let d = local(t);
    format!("{:04}-{:02}-{:02}", d.tm_year + 1900, d.tm_mon + 1, d.tm_mday)
}
fn tenth(v: f64) -> f64 {
    (v * 10.0).round() / 10.0
}
fn middle(mut v: Vec<f64>) -> f64 {
    v.sort_by(f64::total_cmp);
    v.get(v.len() / 2).copied().unwrap_or(0.0)
}
fn mean(v: &[f64]) -> f64 {
    if v.is_empty() { 0.0 } else { v.iter().sum::<f64>() / v.len() as f64 }
}
fn stall(kind: &str) -> f64 {
    read(&format!("/proc/pressure/{kind}")).lines().find(|l| l.starts_with("some")).and_then(|l| l.split("avg10=").nth(1)?.split(' ').next()?.parse().ok()).unwrap_or(0.0)
}
fn degrees(p: &str) -> Option<f64> {
    read(p).trim().parse::<f64>().ok().map(|v| v / 1000.0).filter(|v| *v > 0.0)
}

enum Card { None, Nvidia(String), Files(machine::Meter) }

/// The line being written.
pub struct Log { pub full: f64, pub temps: BTreeMap<&'static str, f64>, card: Card, chip: Option<String>, cool: load::Cooling, busy: (f64, f64), sums: BTreeMap<&'static str, (f64, f64, u32)>, looks: u64, day: String }

impl Log {
    pub fn new(chip: Option<String>) -> Log {
        // Asking the card of a laptop would keep it from sleeping.
        let portable = std::fs::read_dir("/sys/class/power_supply").into_iter().flatten().flatten().any(|e| e.file_name().to_string_lossy().starts_with("BAT"));
        let card = if portable { None } else { Some(machine::library("libnvidia-ml.so.1")).filter(|l| Nvml::open(l).is_some()) };
        let card = match card { Some(l) => Card::Nvidia(l), None => machine::Meter::find().map_or(Card::None, Card::Files) };
        let _ = std::fs::create_dir_all(base());
        let _ = capture(Command::new("chmod").arg("700").arg(base()), Duration::from_secs(5));
        Log { full: 0.0, temps: BTreeMap::new(), card, chip, cool: load::cooling_files(), busy: (0.0, 0.0), sums: BTreeMap::new(), looks: 0, day: String::new() }
    }
    fn add(&mut self, k: &'static str, v: f64) {
        let s = self.sums.entry(k).or_insert((0.0, f64::MIN, 0));
        *s = (s.0 + v, s.1.max(v), s.2 + 1);
        if ["heat", "vrm", "board", "ssd", "gpuHeat"].contains(&k) { self.temps.insert(k, v); }
    }
    /// One look. The programs are only asked for when a line is complete.
    pub fn look(&mut self, programs: impl FnOnce() -> Vec<(String, f64, f64)>) -> bool {
        let line: Vec<f64> = read("/proc/stat").lines().next().unwrap_or("").split_whitespace().skip(1).filter_map(|n| n.parse().ok()).take(8).collect();
        let (all, idle) = (line.iter().sum::<f64>(), line.get(3).unwrap_or(&0.0) + line.get(4).unwrap_or(&0.0));
        if self.busy.0 > 0.0 && all > self.busy.0 { self.add("cpu", (1.0 - (idle - self.busy.1) / (all - self.busy.0)).clamp(0.0, 1.0) * 100.0); }
        self.busy = (all, idle);
        let m = read("/proc/meminfo");
        let g = |k: &str| m.lines().find_map(|l| l.strip_prefix(k)?.split_whitespace().next()?.parse::<f64>().ok()).unwrap_or(0.0);
        self.add("memory", (1.0 - g("MemAvailable:") / g("MemTotal:").max(1.0)) * 100.0);
        if g("SwapTotal:") > 0.0 { self.add("swap", (g("SwapTotal:") - g("SwapFree:")) / 1048576.0); }
        self.add("wait", stall("memory"));
        self.add("queue", stall("io"));
        if let Some(t) = self.chip.as_deref().and_then(degrees) { self.add("heat", t); }
        for (k, f) in self.cool.temps.clone() { if let Some(t) = degrees(&f) { self.add(k, t); } }
        // A header with nothing on it reads zero for ever.
        for (_, f, _) in self.cool.fans.clone() { if let Some(n) = read(&f).trim().parse::<f64>().ok().filter(|n| *n > 0.0) { self.add("fan", n); } }
        if let Some(c) = match &self.card { Card::Nvidia(l) => Nvml::open(l).and_then(|n| n.read()), Card::Files(m) => Some(m.read()), Card::None => None } {
            self.add("gpu", c.usage);
            self.add("gpuHeat", c.temp);
            if c.total > 0.0 { self.full = c.used / c.total * 100.0; self.add("gpuMemory", self.full); }
            if c.power > 0.0 { self.add("power", c.power); }
        }
        self.looks += 1;
        if !self.looks.is_multiple_of(EVERY) { return false; }
        if let Some((total, free)) = load::statvfs(&home()) { self.add("disk", (1.0 - free as f64 / (total as f64).max(1.0)) * 100.0); }
        let t = now();
        let mut o = Map::new();
        o.insert("t".into(), json!(t));
        for (k, (sum, top, n)) in std::mem::take(&mut self.sums) { o.insert(k.into(), json!([tenth(sum / n as f64), tenth(top)])); }
        let mut apps = programs();
        // The five that weigh most and the five that work most.
        apps.sort_by(|a, b| b.2.total_cmp(&a.2));
        let mut kept: Vec<_> = apps.iter().take(5).cloned().collect();
        apps.sort_by(|a, b| b.1.total_cmp(&a.1));
        for a in apps.into_iter().take(5) { if a.1 > 0.2 && !kept.iter().any(|k| k.0 == a.0) { kept.push(a); } }
        o.insert("apps".into(), json!(kept.iter().map(|a| json!([a.0, (a.1 * 100.0).round() / 100.0, (a.2 / MB).round()])).collect::<Vec<_>>()));
        let today = day_of(t);
        if let Ok(mut f) = std::fs::OpenOptions::new().create(true).append(true).open(file(&format!("{today}.jsonl"))) { let _ = writeln!(f, "{}", Value::Object(o)); }
        if self.day != today { self.day = today; tidy(); }
        true
    }
}

fn lines(day: &str) -> Vec<Value> {
    read(&file(&format!("{day}.jsonl")).to_string_lossy()).lines().filter_map(|l| serde_json::from_str(l).ok()).collect()
}
/// Average of a measure in a line, and its highest.
fn of(l: &Value, k: &str) -> Option<f64> { l[k][0].as_f64() }
fn top(l: &Value, k: &str) -> Option<f64> { l[k][1].as_f64() }

const KINDS: [&str; 16] = ["cpu", "memory", "swap", "wait", "queue", "heat", "vrm", "board", "ssd", "fan", "pump", "gpu", "gpuHeat", "gpuMemory", "power", "disk"];

/// Degrees at each amount of work: none, some, half and full. Hotter at the same work is what tells a problem from a busy day.
const WORK: [f64; 4] = [10.0, 30.0, 60.0, 101.0];
fn under(all: &[Value], heat: &str, work: &str) -> Value {
    let mut by: [Vec<f64>; 4] = Default::default();
    for l in all { if let (Some(t), Some(w)) = (of(l, heat), of(l, work)) { by[WORK.iter().position(|m| w < *m).unwrap_or(3)].push(t); } }
    json!(by.iter().map(|v| (v.len() >= 4).then(|| tenth(mean(v)))).collect::<Vec<_>>())
}
/// A day in one line: average, what it reached for a while, and the highest.
fn day(name: &str, all: &[Value]) -> Value {
    let mut m = Map::new();
    for k in KINDS {
        let mut v: Vec<f64> = all.iter().filter_map(|l| of(l, k)).collect();
        if v.is_empty() { continue; }
        let (avg, peak) = (mean(&v), all.iter().filter_map(|l| top(l, k)).fold(0.0, f64::max));
        v.sort_by(f64::total_cmp);
        m.insert(k.into(), json!([tenth(avg), tenth(v[(v.len() * 95 / 100).min(v.len() - 1)]), tenth(peak)]));
    }
    // The temperature with nearly nothing to do is what dust, paste and a tired fan change.
    let calm: Vec<&Value> = all.iter().filter(|l| of(l, "cpu").is_some_and(|c| c < 10.0) && of(l, "gpu").is_none_or(|g| g < 20.0)).collect();
    let rest = |k: &str| { let v: Vec<f64> = calm.iter().filter_map(|l| of(l, k)).collect(); (v.len() >= 6).then(|| tenth(mean(&v))) };
    let mut apps: BTreeMap<String, (f64, f64, f64, u32)> = BTreeMap::new();
    for l in all {
        for a in l["apps"].as_array().into_iter().flatten() {
            let (cores, mb) = (a[1].as_f64().unwrap_or(0.0), a[2].as_f64().unwrap_or(0.0));
            let e = apps.entry(a[0].as_str().unwrap_or("").into()).or_default();
            *e = (e.0 + cores, e.1 + mb, e.2.max(mb), e.3 + 1);
        }
    }
    let mut apps: Vec<Value> = apps.into_iter().map(|(n, (c, mb, peak, k))| json!([n, (c / k as f64 * 100.0).round() / 100.0, (mb / k as f64).round(), peak, tenth(k as f64 / HOUR as f64)])).collect();
    apps.sort_by(|a, b| b[2].as_f64().unwrap_or(0.0).total_cmp(&a[2].as_f64().unwrap_or(0.0)));
    // The heaviest, and whoever worked for real.
    let hard: Vec<Value> = apps.iter().skip(8).filter(|a| a[1].as_f64().unwrap_or(0.0) >= 0.4).cloned().collect();
    apps.truncate(8);
    apps.extend(hard);
    json!({ "day": name, "hours": tenth(all.len() as f64 / HOUR as f64), "calm": { "heat": rest("heat"), "gpuHeat": rest("gpuHeat"), "power": rest("power") }, "under": { "heat": under(all, "heat", "cpu"), "vrm": under(all, "vrm", "cpu"), "gpuHeat": under(all, "gpuHeat", "gpu") }, "m": m, "apps": apps })
}
fn days() -> Vec<Value> {
    load(&file("days.json")).as_array().cloned().unwrap_or_default()
}
/// The days that ended become one line each; the detail of a month ago goes.
fn tidy() {
    let today = day_of(now());
    let mut all = days();
    let mut names: Vec<String> = std::fs::read_dir(base()).into_iter().flatten().flatten().filter_map(|e| e.file_name().to_string_lossy().strip_suffix(".jsonl").map(String::from)).collect();
    names.sort();
    for n in names.iter().filter(|n| **n < today) {
        if !all.iter().any(|d| d["day"] == n.as_str()) { all.push(day(n, &lines(n))); }
        if *n < day_of(now() - KEEP) { let _ = std::fs::remove_file(file(&format!("{n}.jsonl"))); }
    }
    all.sort_by_key(|d| text(d, "day"));
    let extra = all.len().saturating_sub(400);
    let _ = save(&file("days.json"), json!(all[extra..]).to_string().as_bytes(), ".new");
}
/// The lines since a moment.
fn since(t: i64) -> Vec<Value> {
    let mut all = Vec::new();
    let mut at = t;
    loop {
        all.extend(lines(&day_of(at)).into_iter().filter(|l| l["t"].as_i64().unwrap_or(0) >= t));
        if day_of(at) == day_of(now()) { return all; }
        at += 86400;
        if at > now() { at = now(); }
    }
}

// ---- what stopped being usual

/// Who holds the memory of the graphics card, by name, and how much of it nobody holds: the driver keeps what passed from
/// one program to another, and only gives it back when the session starts again.
fn holders() -> (String, f64) {
    if !which("nvidia-smi") { return (String::new(), 0.0); }
    let mut all: Vec<(f64, String)> = out(&["nvidia-smi"]).lines().filter_map(|l| {
        let f: Vec<&str> = l.split_whitespace().collect();
        let mb: f64 = f.iter().rev().find_map(|w| w.strip_suffix("MiB"))?.parse().ok()?;
        let pid = f.iter().skip(2).find(|w| w.len() > 1 && w.bytes().all(|c| c.is_ascii_digit()))?;
        let name = read(&format!("/proc/{pid}/comm")).trim().to_string();
        (!name.is_empty() && !l.contains('/') || !name.is_empty() && !l.contains("Default")).then_some((mb, name))
    }).collect();
    let used = holders_used();
    let stuck = (used - all.iter().map(|a| a.0).sum::<f64>()).max(0.0);
    all.sort_by(|a, b| b.0.total_cmp(&a.0));
    let mut by: Vec<(f64, String)> = Vec::new();
    for (mb, n) in all { match by.iter_mut().find(|b| b.1 == n) { Some(b) => b.0 += mb, None => by.push((mb, n)) } }
    (by.iter().take(4).map(|(mb, n)| format!("{n} {mb:.0} MB")).collect::<Vec<_>>().join(", "), stuck)
}
fn holders_used() -> f64 {
    out(&["nvidia-smi", "--query-gpu=memory.used", "--format=csv,noheader,nounits"]).lines().next().and_then(|l| l.trim().parse().ok()).unwrap_or(0.0)
}

/// Everything that is not as it should be: what it is, how much it weighs, and the numbers for the words.
fn findings(recent: &[Value], days: &[Value], boots: &[f64], crashes: usize, failed: usize, updated: i64) -> Vec<(&'static str, i64, Vec<String>)> {
    let mut all: Vec<(&'static str, i64, Vec<String>)> = Vec::new();
    let n = |v: f64| format!("{v:.0}");
    let hour = &recent[recent.len().saturating_sub(HOUR)..];
    let avg = |of_: &[Value], k: &str| { let v: Vec<f64> = of_.iter().filter_map(|l| of(l, k)).collect(); (v.len() >= 6).then(|| mean(&v)) };
    if let Some(v) = avg(hour, "gpuMemory").filter(|v| *v >= 90.0) { all.push(("card", 12, vec![n(v)])); }
    if let Some(v) = avg(hour, "ssd").filter(|v| *v >= 68.0) { all.push(("ssd", 8, vec![n(v)])); }
    let tight = recent.iter().filter(|l| of(l, "memory").unwrap_or(0.0) >= 90.0 || of(l, "wait").unwrap_or(0.0) >= 10.0).count();
    if tight >= 6 { all.push(("memory", 12, vec![(tight * 5).to_string()])); }
    // Against the last month, once there is enough of it.
    let past = &days[days.len().saturating_sub(30)..];
    if past.len() >= ENOUGH {
        let calm: Vec<f64> = past.iter().filter_map(|d| d["calm"]["heat"].as_f64()).collect();
        let today = day("", recent)["calm"]["heat"].as_f64();
        if let Some(t) = today && calm.len() >= ENOUGH { let usual = middle(calm); if t >= usual + 7.0 && t >= 50.0 { all.push(("heat", 15, vec![n(t), n(usual)])); } }
        // Hotter at the same work, in the last hour.
        let is = day("", hour);
        for k in ["heat", "vrm", "gpuHeat"] {
            let worst = (0..4).filter_map(|i| {
                let v: Vec<f64> = past.iter().filter_map(|d| d["under"][k][i].as_f64()).collect();
                let (t, usual) = (is["under"][k][i].as_f64()?, (v.len() >= ENOUGH).then(|| middle(v))?);
                (t >= usual + 8.0 && t >= 50.0).then_some((t, usual))
            }).max_by(|a, b| (a.0 - a.1).total_cmp(&(b.0 - b.1)));
            if let Some((t, usual)) = worst && !all.iter().any(|f| f.0 == "heat" && k == "heat") { all.push(("hotter", 12, vec![format!("h.what.{k}"), n(t), n(usual)])); }
        }
        // A pump or a fan that turns much less than it does, or not at all.
        for k in ["pump", "fan"] {
            let v: Vec<f64> = past.iter().filter_map(|d| d["m"][k][0].as_f64()).collect();
            if v.len() < ENOUGH { continue; }
            let (usual, share) = (middle(v), if k == "pump" { 0.75 } else { 0.35 });
            if let Some(t) = avg(hour, k).filter(|t| usual > 300.0 && *t < usual * share) { all.push((if k == "pump" { "pump" } else { "fan" }, 20, vec![n(t), n(usual)])); }
        }
        let watts: Vec<f64> = past.iter().filter_map(|d| d["calm"]["power"].as_f64()).collect();
        if let Some(t) = day("", recent)["calm"]["power"].as_f64() && watts.len() >= ENOUGH { let usual = middle(watts); if t > usual + 15.0 { all.push(("power", 5, vec![n(t), n(usual)])); } }
        // Hours of work from a program that never did any here.
        let known: std::collections::BTreeSet<String> = past.iter().flat_map(|d| d["apps"].as_array().cloned().unwrap_or_default()).filter(|a| a[1].as_f64().unwrap_or(0.0) >= 0.4).map(|a| a[0].as_str().unwrap_or("").to_string()).collect();
        for a in day("", recent)["apps"].as_array().into_iter().flatten() {
            let name = a[0].as_str().unwrap_or("").to_string();
            if a[1].as_f64().unwrap_or(0.0) >= 1.5 && a[4].as_f64().unwrap_or(0.0) >= 1.0 && !known.contains(&name) { all.push(("new", 6, vec![name, format!("{:.1}", a[1].as_f64().unwrap_or(0.0)), n(a[4].as_f64().unwrap_or(0.0))])); }
        }
        let split = past.len().saturating_sub(3);
        let weight = |d: &Value, a: &str| d["apps"].as_array().and_then(|l| l.iter().find(|x| x[0] == a)).and_then(|x| x[2].as_f64());
        let names: Vec<String> = past[split..].iter().flat_map(|d| d["apps"].as_array().cloned().unwrap_or_default()).map(|a| a[0].as_str().unwrap_or("").to_string()).collect::<std::collections::BTreeSet<_>>().into_iter().collect();
        for a in names {
            let is: Vec<f64> = past[split..].iter().filter_map(|d| weight(d, &a)).collect();
            let was: Vec<f64> = past[..split].iter().filter_map(|d| weight(d, &a)).collect();
            if is.len() < 2 || was.len() < ENOUGH { continue; }
            let (is, was) = (mean(&is), middle(was));
            if is > was * 1.7 && is > was + 1500.0 { all.push(("grew", 6, vec![a, tenth(is / 1024.0).to_string(), tenth(was / 1024.0).to_string()])); }
        }
    }
    let used = recent.last().and_then(|l| of(l, "disk"));
    let filled: Vec<f64> = past.iter().filter_map(|d| d["m"]["disk"][0].as_f64()).collect();
    if let Some(u) = used {
        let pace = if filled.len() >= 7 { (u - filled[0]) / filled.len() as f64 } else { 0.0 };
        if u >= 90.0 { all.push(("disk", 15, vec![n(100.0 - u)])); } else if pace > 0.05 && (97.0 - u) / pace < 30.0 { all.push(("filling", 10, vec![n((97.0 - u) / pace)])); }
    }
    if boots.len() >= 7 {
        let (is, was) = (middle(boots[..3].to_vec()), middle(boots[3..].to_vec()));
        if is > was * 1.4 && is > was + 8.0 { all.push(("boot", 6, vec![n(is), n(was)])); }
    }
    if crashes >= 3 { all.push(("crashes", (crashes as i64 * 4).min(20), vec![crashes.to_string()])); }
    if failed > 0 { all.push(("services", 8, vec![failed.to_string()])); }
    if updated > 0 && now() - updated > 30 * 86400 { all.push(("update", 5, vec![((now() - updated) / 86400).to_string()])); }
    all
}
fn updated() -> i64 {
    let log = out(&["tail", "-c", "4000000", "/var/log/pacman.log"]);
    let Some(l) = log.lines().rev().find(|l| l.contains("starting full system upgrade")) else { return 0 };
    out(&["date", "-d", l.trim_start_matches('[').split(']').next().unwrap_or(""), "+%s"]).trim().parse().unwrap_or(0)
}
fn boots() -> Vec<f64> {
    guard::list_at(&PathBuf::from(home()).join(".local/state/zeno/sentinel/starts.json")).iter().filter_map(|b| b["took"].as_f64()).collect()
}

pub struct Shape { pub score: i64, pub found: Vec<Value> }
/// How it is now, from 0 to 100, and what takes from it.
pub fn shape() -> Shape {
    let w = guard::words();
    let recent = since(now() - 86400);
    let crashes = guard::list_of().iter().filter(|a| now() - a["at"].as_i64().unwrap_or(0) < 7 * 86400 && !mended(a)).count();
    let failed = [&["systemctl", "--user", "--failed", "--no-legend", "--plain"][..], &["systemctl", "--failed", "--no-legend", "--plain"][..]].iter().map(|c| out(c).lines().filter(|l| !l.trim().is_empty()).count()).sum();
    let found: Vec<Value> = findings(&recent, &days(), &boots(), crashes, failed, updated()).into_iter().map(|(id, weight, with)| {
        let with: Vec<String> = with.iter().map(|v| if v.starts_with("h.what.") { w.get(v).to_string() } else { v.clone() }).collect();
        let fill = |k: &str| with.iter().enumerate().fold(w.get(k).to_string(), |s, (i, v)| s.replace(&format!("%{}", i + 1), v));
        let mut body = fill(&format!("h.{id}.body"));
        if id == "card" { let (h, stuck) = holders(); if !h.is_empty() { body = format!("{body}. {}", w.with("h.holders", &h)); } if stuck > 1500.0 { body = format!("{body}. {}", w.with("h.stuck", &format!("{:.1}", stuck / 1024.0))); } }
        json!({ "id": id, "key": if ["grew", "new", "hotter"].contains(&id) { format!("{id} {}", with[0]) } else { id.into() }, "weight": weight, "title": fill(&format!("h.{id}")), "body": body })
    }).collect();
    Shape { score: (100 - found.iter().filter_map(|f| f["weight"].as_i64()).sum::<i64>()).max(0), found }
}

/// The same for an agent, in few lines.
pub fn summary() -> String {
    let recent = since(now() - 86400);
    if recent.is_empty() { return String::new(); }
    let days = days();
    let few = recent.len() < FEW;
    let line = |name: &str, d: &Value| format!("{name}: {}", KINDS.iter().filter_map(|k| { let m = &d["m"][*k]; Some(if few { format!("{k} {}/{}", m[0].as_f64()?, m[2].as_f64()?) } else { format!("{k} {}/{}/{}", m[0].as_f64()?, m[1].as_f64()?, m[2].as_f64()?) }) }).collect::<Vec<_>>().join(", "));
    let hour = day("", &recent[recent.len().saturating_sub(HOUR)..]);
    let last = day("", &recent);
    let mut o = format!("{}. Percent for cpu, memory, gpu, gpuMemory and disk; degrees for heat (processor), gpuHeat, vrm (the regulator of the board), board (air in the case) and ssd; GB for swap; watts for power; turns for fan and pump; share of time waiting for memory (wait) and disk (queue).\n{}\n{}\n", if few { format!("Average/highest, from only {} measurements of 5 minutes: too few to say what is usual, how it is changing or how it is most of the time", recent.len()) } else { "Average/95th percentile/highest".into() }, line("last hour", &hour), line(&format!("last 24 hours ({} h on)", last["hours"]), &last));
    let of7 = |k: &str, i: usize| { let v: Vec<f64> = days.iter().rev().take(7).filter_map(|d| d["m"][k][i].as_f64()).collect(); (!v.is_empty()).then(|| tenth(mean(&v))) };
    if days.is_empty() { o += "The record is of today only: nothing to compare it with yet.\n"; }
    else { o += &format!("last {} days before today, on average: {}\n", days.len().min(7), KINDS.iter().filter_map(|k| Some(format!("{k} {}/{}", of7(k, 0)?, of7(k, 1)?))).collect::<Vec<_>>().join(", ")); }
    let calm: Vec<String> = days.iter().rev().take(14).filter_map(|d| Some(format!("{} {}", text(d, "day"), d["calm"]["heat"].as_f64()?))).collect();
    if !calm.is_empty() { o += &format!("processor degrees with nothing to do, by day: {}\n", calm.join(", ")); }
    o += &format!("heaviest programs of the day (cores, MB, highest MB, hours seen): {}\n", last["apps"].as_array().into_iter().flatten().map(|a| format!("{} {} {} {} {}", a[0].as_str().unwrap_or(""), a[1], a[2], a[3], a[4])).collect::<Vec<_>>().join("; "));
    let s = shape();
    o + &format!("health now: {} of 100{}\n", s.score, s.found.iter().map(|f| format!("\n- {}. {}", text(f, "title"), text(f, "body"))).collect::<String>())
}

/// The lines put together so that a picture has at most a couple of hundred points.
fn gather(all: &[Value], step: i64) -> Vec<Value> {
    let mut by: BTreeMap<i64, Vec<&Value>> = BTreeMap::new();
    for l in all { by.entry(l["t"].as_i64().unwrap_or(0) / step * step).or_default().push(l); }
    by.into_values().map(|ls| {
        let mut o = Map::new();
        // The middle of what was measured, and not the round hour before it: a chart never begins before the record does.
        o.insert("t".into(), json!(ls.iter().filter_map(|l| l["t"].as_i64()).sum::<i64>() / ls.len().max(1) as i64));
        for k in KINDS {
            let v: Vec<f64> = ls.iter().filter_map(|l| of(l, k)).collect();
            if !v.is_empty() { o.insert(k.into(), json!([tenth(mean(&v)), tenth(ls.iter().filter_map(|l| top(l, k)).fold(0.0, f64::max))])); }
        }
        Value::Object(o)
    }).collect()
}
/// Everything the page of the task manager shows.
/// One measure over time, for a chart: when, average and highest.
pub fn series(k: &str, span: &str) -> Vec<Value> {
    // Every measurement while there are few of them; put together only when they are many.
    let thin = |v: Vec<Value>, step: i64| if v.len() <= 120 { v } else { gather(&v, step) };
    let all = match span { "hour" => since(now() - 3600), "week" => thin(since(now() - 7 * 86400), 3600), "month" => month(), _ => thin(since(now() - 86400), 600) };
    all.iter().filter(|l| l[k].is_array()).map(|l| json!([l["t"], l[k][0], l[k][1]])).collect()
}
/// How many measurements the last day has. Under three hours of them there is no percentile and no trend to speak of.
const FEW: usize = 3 * HOUR;
/// Since when there is a record.
pub fn began() -> String {
    let first = days().first().map(|d| text(d, "day")).or_else(|| lines(&day_of(now())).first().map(|l| out(&["date", "-d", &format!("@{}", l["t"]), "+%Y-%m-%d %H:%M"]).trim().to_string()));
    let n = since(now() - 86400).len();
    first.map_or("has nothing yet, so do not use it".into(), |d| format!("began on {d} and has {n} measurements in the last 24 hours, one for each 5 minutes{}", if n < FEW { ": too few for a trend, for what is usual or for a share of the time, so say in the text how little it covers" } else { "" }))
}
fn month() -> Vec<Value> {
    days().iter().rev().take(30).rev().map(|d| {
        let mut o = Map::new();
        o.insert("t".into(), json!(out(&["date", "-d", &format!("{} 12:00", text(d, "day")), "+%s"]).trim().parse::<i64>().unwrap_or(0)));
        for k in KINDS { if d["m"][k].is_array() { o.insert(k.into(), json!([d["m"][k][0], d["m"][k][2]])); } }
        Value::Object(o)
    }).collect()
}
pub fn page() -> Value {
    let s = shape();
    // Who was at work at the last look, when that was a moment ago.
    let apps = since(now() - 900).last().map(|l| l["apps"].clone()).unwrap_or_else(|| json!([]));
    json!({ "score": s.score, "apps": apps, "found": s.found, "done": done(), "days": days().len(), "day": gather(&since(now() - 86400), 600), "week": gather(&since(now() - 7 * 86400), 3600), "month": month() })
}

// ---- what is put right by itself

pub fn did(title: &str, body: &str) {
    guard::edit_at(&file("done.json"), |all| { all.insert(0, json!({ "at": now(), "title": title, "body": body })); all.truncate(60); });
}
/// Whether what fell down has been put right, by the one who repairs or by hand.
pub fn mended(a: &Value) -> bool {
    a["done"] == "fixed" || text(&a["fix"], "state").starts_with("fixed")
}
/// What was put right in the last month, whoever did it.
pub fn done() -> Vec<Value> {
    let state = PathBuf::from(home()).join(".local/state/zeno");
    let recent = |a: &Value| now() - a["at"].as_i64().unwrap_or(0) < 30 * 86400;
    let mut all: Vec<Value> = guard::list_at(&file("done.json"));
    all.extend(guard::list_at(&state.join("team/list.json")).into_iter().filter(|j| j["state"] == "done" && j["auto"] == true).map(|j| json!({ "at": j["at"], "title": j["title"], "body": j["cause"] })));
    all.extend(guard::list_of().into_iter().filter(mended).map(|a| json!({ "at": a["at"], "title": a["title"], "body": a["fix"]["cause"] })));
    all.retain(recent);
    all.sort_by_key(|a| -a["at"].as_i64().unwrap_or(0));
    all.truncate(12);
    all
}
/// What is out of place is told once a week for each thing: to the agent that looks after it, or to the person.
pub fn tell() {
    for f in shape().found {
        let key = text(&f, "key");
        // These have who speaks for them at the moment they happen.
        if ["services", "crashes", "disk", "memory", "boot"].contains(&text(&f, "id").as_str()) || !fresh(&key, 7) { continue; }
        crate::sentinel::event("health", &key, &text(&f, "title"), &text(&f, "body"), json!({}), vec![]);
    }
}
fn fresh(key: &str, days: i64) -> bool {
    let mut new = false;
    guard::edit_at(&file("told.json"), |all| {
        new = !all.iter().any(|d| d["key"] == key && now() - d["at"].as_i64().unwrap_or(0) < days * 86400);
        if new { all.retain(|d| d["key"] != key); all.insert(0, json!({ "key": key, "at": now() })); }
    });
    new
}
/// Once a week the whole record is read over, to see whether some setting no longer fits the use.
pub fn review() {
    if days().len() < 3 || !fresh("review", 7) { return; }
    let w = guard::words();
    let Some(m) = crate::team::alone("health") else { return };
    crate::team::give(&m, json!({ "kind": "health", "review": true, "title": w.get("h.review"), "facts": "The weekly look at the whole record. Nothing in particular was noticed." }), true);
}

/// The memory the shell of the desktop holds, and how long it has been up.
fn shell() -> Option<(String, f64, f64)> {
    let pid = out(&["pgrep", "-o", "-u", &unsafe { libc::getuid() }.to_string(), "-f", "^(/usr/bin/)?quickshell .*omarchy/shell"]).lines().next()?.trim().to_string();
    let mb = read(&format!("/proc/{pid}/status")).lines().find_map(|l| l.strip_prefix("RssAnon:")?.split_whitespace().next()?.parse::<f64>().ok())? / 1024.0;
    Some((pid.clone(), mb, out(&["ps", "-o", "etimes=", "-p", &pid]).trim().parse().ok()?))
}
/// The shell grows over days of use. With nobody at the computer it starts again, light, before that is felt.
#[derive(Default)]
pub struct Shell { pid: String, light: f64 }
impl Shell {
    pub fn care(&mut self, away: bool, card: f64) {
        let Some((pid, mb, age)) = shell() else { return };
        if pid != self.pid { *self = Shell { pid, light: 0.0 }; }
        if age > 600.0 && (self.light == 0.0 || mb < self.light) { self.light = mb; }
        let heavy = age > 6.0 * 3600.0 && self.light > 0.0 && mb > self.light * 2.0 && mb > self.light + 700.0;
        // The memory of the card that passed through it comes back too.
        let full = age > 3.0 * 3600.0 && card >= 85.0;
        if !away || !heavy && !full || !which("omarchy") { return; }
        let before = holders_used();
        out(&["omarchy", "restart", "shell"]);
        std::thread::sleep(Duration::from_secs(12));
        let w = guard::words();
        let after = holders_used();
        if full && !heavy { if before - after > 100.0 { did(w.get("h.shell"), &w.get("h.shell.card").replace("%1", &format!("{:.1}", before / 1024.0)).replace("%2", &format!("{:.1}", after / 1024.0))); } return; }
        if let Some((_, after, _)) = shell() { did(w.get("h.shell"), &w.get("h.shell.body").replace("%1", &format!("{mb:.0}")).replace("%2", &format!("{after:.0}"))); }
    }
}

pub fn run(args: &[&str]) -> i32 {
    match args { ["summary"] => print!("{}", summary()), _ => println!("{}", page()) }
    0
}

#[cfg(test)]
mod tests {
    use super::*;
    fn slot(t: i64, cpu: f64, heat: f64, card: f64) -> Value {
        json!({ "t": t, "cpu": [cpu, cpu], "heat": [heat, heat + 3.0], "gpuMemory": [card, card], "gpu": [5, 9], "memory": [40, 41], "disk": [50, 50], "apps": [["Editor", 0.4, 900]] })
    }
    #[test]
    fn what_is_usual_makes_no_noise() {
        let recent: Vec<Value> = (0..200).map(|i| slot(i * 300, 5.0, 45.0, 60.0)).collect();
        let days: Vec<Value> = (1..15).map(|i| day(&format!("2026-01-{i:02}"), &recent)).collect();
        assert!(findings(&recent, &days, &[30.0; 9], 0, 0, now()).is_empty());
    }
    #[test]
    fn drifts_are_found() {
        let usual: Vec<Value> = (0..200).map(|i| slot(i * 300, 5.0, 45.0, 60.0)).collect();
        let mut days: Vec<Value> = (1..15).map(|i| day(&format!("2026-01-{i:02}"), &usual)).collect();
        for d in days.iter_mut().rev().take(3) { d["apps"] = json!([["Editor", 0.4, 3200, 3300, 5]]); }
        let hot: Vec<Value> = (0..200).map(|i| slot(i * 300, 5.0, 58.0, 95.0)).collect();
        let ids: Vec<&str> = findings(&hot, &days, &[50.0, 52.0, 51.0, 30.0, 31.0, 30.0, 29.0], 3, 1, 1).iter().map(|f| f.0).collect();
        assert_eq!(ids, ["card", "heat", "grew", "boot", "crashes", "services", "update"]);
        // Before there is a past, only what is wrong by itself counts.
        assert_eq!(findings(&hot, &days[..2], &[], 0, 0, now()).iter().map(|f| f.0).collect::<Vec<_>>(), ["card"]);
    }
    #[test]
    fn a_day_keeps_what_matters() {
        let all: Vec<Value> = (0..24).map(|i| slot(i * 300, if i < 12 { 5.0 } else { 80.0 }, if i < 12 { 42.0 } else { 78.0 }, 50.0)).collect();
        let d = day("x", &all);
        assert_eq!((d["hours"].as_f64(), d["calm"]["heat"].as_f64(), d["m"]["heat"][2].as_f64()), (Some(2.0), Some(42.0), Some(81.0)));
        assert_eq!(gather(&all, 3600).len(), 2);
    }
}
