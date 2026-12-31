// The sentinels: small checks that run all the time inside the watcher and use no agent. Each one looks at a single
// thing, says something only when it stays out of the ordinary, and then wakes whoever was picked to look into it.
use crate::load;
use crate::team;
use crate::guard::{self, Entry, Words, words};
use crate::repair::{self, load, now, prefs, text};
use crate::util::{capture, home, hypr, me, out, read, save};
use serde_json::{Value, json};
use std::collections::{BTreeSet, HashMap, HashSet, VecDeque};
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::{Duration, Instant};

const TICK: Duration = Duration::from_secs(15);
const MINUTE: u64 = 4;
const GB: f64 = 1073741824.0;
const GLYPHS: [(&str, &str); 9] = [("health", "\u{f05f6}"), ("memory", "\u{f035b}"), ("cpu", "\u{f0ee0}"), ("disk", "\u{f02ca}"), ("services", "\u{f08bb}"), ("heat", "\u{f050f}"), ("config", "\u{f0493}"), ("boot", "\u{f0954}"), ("update", "\u{f06b0}")];
/// The same thing is not said again before this long.
const QUIET: i64 = 6 * 3600;

fn base() -> PathBuf {
    PathBuf::from(home()).join(".local/state/bosun/sentinel")
}
fn file(name: &str) -> PathBuf {
    base().join(format!("{name}.json"))
}
fn on(duty: &str) -> bool {
    prefs()["watch"][duty] != false
}
fn glyph(duty: &str) -> &'static str {
    GLYPHS.iter().find(|g| g.0 == duty).map_or("\u{f06a9}", |g| g.1)
}
/// 1.4 GB, 320 MB, with the comma where the language uses one.
fn size(w: &Words, b: f64) -> String {
    let s = if b >= GB { format!("{:.1} GB", b / GB) } else { format!("{:.0} MB", b / 1048576.0) };
    if w.get("g.code") == "pt_BR" { s.replace('.', ",") } else { s }
}
fn fill(s: &str, with: &[&str]) -> String {
    with.iter().enumerate().fold(s.to_string(), |s, (i, v)| s.replace(&format!("%{}", i + 1), v))
}

// ---- saying it

/// The buttons that came with what was noticed.
pub fn acts_of(job: &Value) -> Vec<Vec<String>> {
    job["acts"].as_array().into_iter().flatten().map(|a| a.as_array().into_iter().flatten().filter_map(Value::as_str).map(String::from).collect()).collect()
}
fn button(label: &str, args: &[&str]) -> Vec<String> {
    let mut a = vec![label.to_string(), me().map(|p| p.to_string_lossy().into_owned()).unwrap_or_default()];
    a.extend(args.iter().map(|s| s.to_string()));
    a
}
/// Shows it as the script saw it, without anybody having looked into it.
pub fn say(w: &Words, duty: &str, job: &Value) {
    let mut acts = acts_of(job);
    let key = text(job, "key");
    if job["ask"].is_null() && team::who(duty).or_else(|| team::who("ask")).is_some() {
        // Kept for the button, for as long as somebody may still press it.
        for f in std::fs::read_dir(base()).into_iter().flatten().flatten().filter(|f| f.file_name().to_string_lossy().starts_with("notice-")) {
            if f.metadata().ok().and_then(|m| m.modified().ok()?.elapsed().ok()).is_some_and(|t| t.as_secs() > 3 * 86400) { let _ = std::fs::remove_file(f.path()); }
        }
        let kept = file(&format!("notice-{}", crate::util::md5(format!("{duty} {key}").as_bytes())));
        let mut plain = job.clone();
        if let Some(o) = plain.as_object_mut() { for k in ["plain", "id", "auto", "tries", "began"] { o.remove(k); } }
        if save(&kept, plain.to_string().as_bytes(), ".new").is_ok() {
            acts.push(button(w.get("n.explain"), &["team", "ask", "--kind", duty, "--facts", &kept.to_string_lossy()]));
        }
    }
    if !key.is_empty() { acts.push(button(w.get("n.mute"), &["sentinel", "mute", duty, &key, &text(job, "name")])); }
    guard::notify("", &text(&job["plain"], "title"), &text(&job["plain"], "body"), glyph(duty), 14, &acts);
}

/// Something is out of the ordinary. Whoever takes care of it looks into it first, and what they find is what is shown;
/// with nobody on it, or when it cannot wait, it is shown right away.
pub fn event(duty: &str, key: &str, title: &str, body: &str, extra: Value, acts: Vec<Vec<String>>) {
    if !on(duty) || guard::list_at(&file("muted")).iter().any(|m| m["duty"] == duty && m["key"] == key && !key.is_empty()) { return; }
    let _ = std::fs::create_dir_all(base());
    let _ = capture(Command::new("chmod").arg("700").arg(base()), Duration::from_secs(5));
    let mut job = extra;
    let more = text(&job, "facts");
    job["kind"] = json!(duty);
    job["key"] = json!(key);
    job["title"] = json!(title);
    job["facts"] = json!(format!("{title}\n{body}\n\n{more}"));
    job["plain"] = json!({ "title": title, "body": body });
    job["acts"] = json!(acts);
    guard::edit_at(&file("notices"), |all| { all.insert(0, json!({ "at": now(), "duty": duty, "title": title, "body": body })); all.truncate(40); });
    let taken = team::alone(duty).is_some_and(|m| team::give(&m, job.clone(), true).is_some());
    if !taken || job["urgent"] == true { say(&words(), duty, &job); }
}

// ---- programs

fn slices() -> Vec<PathBuf> {
    let uid = unsafe { libc::getuid() };
    let root = PathBuf::from(format!("/sys/fs/cgroup/user.slice/user-{uid}.slice/user@{uid}.service"));
    ["app.slice", "app-graphical.slice", "background.slice", "background-graphical.slice"].iter().map(|s| root.join(s)).filter(|p| p.is_dir()).collect()
}
/// Every unit with programs of the session in it, by name.
fn groups() -> Vec<(String, PathBuf)> {
    let mut all = Vec::new();
    let mut todo = slices();
    while let Some(d) = todo.pop() {
        for e in std::fs::read_dir(&d).into_iter().flatten().flatten() {
            let name = e.file_name().to_string_lossy().into_owned();
            if name.ends_with(".slice") { todo.push(e.path()) } else if name.ends_with(".scope") || name.ends_with(".service") { all.push((name, e.path())) }
        }
    }
    all
}
fn group(unit: &str) -> Option<PathBuf> {
    groups().into_iter().find(|g| g.0 == unit).map(|g| g.1)
}
fn number(p: &Path) -> f64 {
    read(&p.to_string_lossy()).trim().parse().unwrap_or(0.0)
}
fn field(p: &Path, k: &str) -> f64 {
    read(&p.to_string_lossy()).lines().find_map(|l| l.strip_prefix(k)?.strip_prefix(' ')?.trim().parse().ok()).unwrap_or(0.0)
}
/// What the unit really holds: its own memory and what of it went to swap, without the files the system keeps at hand.
fn weight(g: &Path) -> f64 {
    field(&g.join("memory.stat"), "anon") + number(&g.join("memory.swap.current"))
}
fn pids(g: &Path) -> Vec<String> {
    let (mut todo, mut all) = (vec![g.to_path_buf()], Vec::new());
    while let Some(d) = todo.pop() {
        all.extend(read(&d.join("cgroup.procs").to_string_lossy()).lines().map(String::from));
        todo.extend(std::fs::read_dir(&d).into_iter().flatten().flatten().filter(|e| e.file_type().is_ok_and(|t| t.is_dir())).map(|e| e.path()));
    }
    all
}
/// The processes of a unit for whoever looks into it. Command lines may carry passwords: only what tells the kind stays.
pub fn inside(unit: &str, most: usize) -> String {
    let Some(g) = group(unit).filter(|_| !unit.is_empty()) else { return String::new() };
    let all = pids(&g);
    if all.is_empty() { return String::new(); }
    let table = out(&["ps", "-o", "pid=,pcpu=,rss=,etimes=,comm=", "--sort=-rss", "-p", &all.join(",")]);
    table.lines().take(most).map(|l| {
        let mut f = l.split_whitespace();
        let (pid, cpu, rss, age) = (f.next().unwrap_or(""), f.next().unwrap_or(""), f.next().and_then(|r| r.parse::<f64>().ok()).unwrap_or(0.0), f.next().unwrap_or(""));
        let line = read(&format!("/proc/{pid}/cmdline"));
        let kind: Vec<&str> = line.split('\0').filter(|a| a.starts_with("--type=") || a.starts_with("--utility-sub-type=") || a.starts_with('/') && !a.contains([' ', '@', '?'])).take(3).collect();
        format!("{} | {} | cpu {cpu}% | {:.0} MB | {age} s old", f.collect::<Vec<_>>().join(" "), kind.join(" "), rss / 1024.0)
    }).collect::<Vec<_>>().join("\n")
}

struct App { name: String, host: bool, window: bool }
/// The name people know it by, and whether it is a place where the person runs things of their own.
fn app(w: &Words, unit: &str) -> App {
    let (ident, path) = guard::app_of(unit);
    let program = unit.starts_with("app-");
    // The number of a process at the end says nothing, and neither does the address a name was made from.
    let own = load::unit_name(unit).unwrap_or_else(|| unit.trim_end_matches(".service").trim_end_matches(".scope").trim_end_matches(|c: char| c.is_ascii_digit() || c == '-').to_string());
    let short = if own.matches('.').count() > 1 { own.rsplit('.').next().unwrap_or(&own).to_string() } else { own.clone() };
    let path = path.or_else(|| [&own, &short, &short.to_lowercase()].iter().map(|n| PathBuf::from(format!("/usr/share/applications/{n}.desktop"))).find(|p| program && p.is_file()));
    let Some(path) = path else { return App { name: ident.filter(|i| !i.bytes().all(|c| c.is_ascii_digit())).filter(|_| program).unwrap_or(short), host: !program && unit.ends_with(".scope"), window: program } };
    let entry = read(&path.to_string_lossy());
    let entry = entry.split("\n[Desktop Action").next().unwrap_or("");
    let field = |k: &str| entry.lines().find_map(|l| l.strip_prefix(k)).unwrap_or("");
    let host = field("Terminal=") == "true" || ["TerminalEmulator", "IDE"].iter().any(|c| field("Categories=").split(';').any(|x| x == *c));
    App { name: guard::name_of(w, &path, &short), host, window: true }
}

/// Windows by unit, whether each unit is in sight, and whether something takes the whole screen.
#[derive(Default)]
struct Sight { windows: HashMap<String, Vec<String>>, seen: HashSet<String>, full: bool }
fn sight() -> Option<Sight> {
    let ask = |r: &str| hypr(r).and_then(|t| serde_json::from_str::<Value>(&t).ok());
    let (clients, monitors) = (ask("j/clients")?, ask("j/monitors")?);
    // Numbers in some versions, text in others.
    let same = |v: &Value| v.to_string().trim_matches('"').to_string();
    let shown: HashSet<String> = monitors.as_array()?.iter().flat_map(|m| [same(&m["activeWorkspace"]["name"]), same(&m["specialWorkspace"]["name"])]).filter(|s| !s.is_empty() && s != "null").collect();
    let mut s = Sight::default();
    for c in clients.as_array()? {
        let Some(pid) = c["pid"].as_i64() else { continue };
        let here = c["mapped"] != false && c["hidden"] != true && shown.contains(&same(&c["workspace"]["name"]));
        if here && c["fullscreen"].as_i64().unwrap_or(0) >= 2 { s.full = true; }
        let path = read(&format!("/proc/{pid}/cgroup"));
        let Some(unit) = path.trim().rsplit('/').find(|p| p.ends_with(".scope") || p.ends_with(".service")) else { continue };
        s.windows.entry(unit.into()).or_default().push(text(c, "address"));
        if here { s.seen.insert(unit.into()); }
    }
    Some(s)
}

// ---- each of them

struct One { cpu: f64, at: Instant, hot: f64, since: Option<Instant>, seen: Instant, past: VecDeque<f64>, squeezed: Option<Instant> }

#[derive(Default)]
struct Watch { units: HashMap<String, One>, said: HashMap<String, i64>, free: VecDeque<f64>, warm: u32, dry: u32, pumped: bool, busy: (f64, f64), stamp: u64, checked: u64 }

fn pressure() -> f64 {
    read("/proc/pressure/memory").lines().find(|l| l.starts_with("some")).and_then(|l| l.split("avg60=").nth(1)?.split(' ').next()?.parse().ok()).unwrap_or(0.0)
}
/// Total and available memory, in bytes.
fn memory() -> (f64, f64) {
    let m = read("/proc/meminfo");
    let g = |k: &str| m.lines().find_map(|l| l.strip_prefix(k)?.split_whitespace().next()?.parse::<f64>().ok()).unwrap_or(0.0) * 1024.0;
    (g("MemTotal:"), g("MemAvailable:"))
}
/// Growth that never paused in the last hour: the samples are five minutes apart.
fn grows(past: &VecDeque<f64>, least: f64) -> Option<(f64, f64)> {
    let n = past.len();
    if n < 13 { return None; }
    let q: Vec<f64> = (0..5).map(|i| past[n - 13 + i * 3]).collect();
    (q.windows(2).all(|w| w[1] - w[0] > least / 10.0) && q[4] - q[0] >= least && q[4] > q[0] * 1.5).then_some((q[0], q[4]))
}

impl Watch {
    /// Whether it is time to say this. Marks it as said.
    fn may(&mut self, key: &str, quiet: i64) -> bool {
        if self.said.get(key).is_some_and(|t| now() - t < quiet) { return false; }
        self.said.insert(key.into(), now());
        true
    }

    fn programs(&mut self, turn: u64, s: &Sight) {
        let w = words();
        let all = groups();
        self.units.retain(|u, _| all.iter().any(|g| g.0 == *u));
        let (total, free) = memory();
        let short = free < total * 0.15 || pressure() > 10.0;
        let mut heavy: Vec<(f64, String)> = Vec::new();
        for (unit, g) in &all {
            if unit.starts_with("bosun-") { continue; }
            let t = Instant::now();
            let used = field(&g.join("cpu.stat"), "usage_usec") / 1e6;
            let shown = s.seen.contains(unit);
            let one = self.units.entry(unit.clone()).or_insert_with(|| One { cpu: used, at: t, hot: 0.0, since: None, seen: t, past: VecDeque::new(), squeezed: None });
            let span = (t - one.at).as_secs_f64();
            if span > 1.0 {
                // Averaged over about two minutes, so that a short pause does not start the count again.
                let cores = ((used - one.cpu) / span).max(0.0);
                one.hot += (cores - one.hot) * (span / 60.0).min(1.0);
                (one.cpu, one.at) = (used, t);
            }
            if shown { one.seen = t; }
            if one.hot > 1.5 && !shown { one.since.get_or_insert(t); } else { one.since = None; }
            let hot = one.hot;
            let long = one.since.map(|a| t - a);
            // Five samples a minute would say nothing new about memory.
            let mut leak = None;
            if turn.is_multiple_of(5 * MINUTE) {
                let now = weight(g);
                one.past.push_back(now);
                if one.past.len() > 37 { one.past.pop_front(); }
                leak = grows(&one.past, if shown { 3.0 * GB } else { 1.5 * GB });
            }
            if short && turn.is_multiple_of(MINUTE) { heavy.push((weight(g), unit.clone())); }
            // Memory is short: what has been out of sight goes to compressed memory before anything has to be closed.
            if short && !shown && s.windows.contains_key(unit) && t - one.seen > Duration::from_secs(600) && one.squeezed.is_none_or(|a| t - a > Duration::from_secs(900)) && on("memory") {
                one.squeezed = Some(t);
                self.squeeze(&w, unit, g);
            }
            if let Some(long) = long && !s.full && on("cpu") {
                let a = app(&w, unit);
                if long > Duration::from_secs(if a.host { 1800 } else if a.window { 300 } else { 600 }) && self.may(&format!("cpu {unit}"), QUIET) {
                    let mut acts = vec![button(w.get("n.limit"), &["sentinel", "limit", unit])];
                    if a.window && !a.host { acts.push(button(w.get("n.close"), &["sentinel", "close", unit])); }
                    let title = w.with("n.cpu", &a.name);
                    let cores = format!("{hot:.1}");
                    let cores = if w.get("g.code") == "pt_BR" { cores.replace('.', ",") } else { cores };
                    event("cpu", &a.name, &title, &fill(w.get("n.cpuBody"), &[&cores, &(long.as_secs() / 60).to_string()]), json!({ "unit": unit, "name": a.name }), acts);
                }
            }
            if let Some((was, is)) = leak && !s.full && on("memory") {
                let a = app(&w, unit);
                if (!a.host || is - was > 6.0 * GB) && self.may(&format!("leak {unit}"), QUIET) {
                    let left = ((free / (is - was).max(1.0)) * 60.0).min(5999.0);
                    let acts = if a.window && !a.host { vec![button(w.get("n.close"), &["sentinel", "close", unit])] } else { vec![] };
                    let time = if left >= 120.0 { w.with("n.hours", &format!("{:.0}", left / 60.0)) } else { w.with("n.minutes", &format!("{left:.0}")) };
                    event("memory", &a.name, &w.with("n.leak", &a.name), &fill(w.get("n.leakBody"), &[&size(&w, was), &size(&w, is), &time]), json!({ "unit": unit, "name": a.name }), acts);
                }
            }
        }
        // The last warning before the system starts to close programs by itself.
        if !heavy.is_empty() && (free < total * 0.07 || pressure() > 25.0) && on("memory") && self.may("short", 1800) {
            heavy.sort_by(|a, b| b.0.total_cmp(&a.0));
            let named: Vec<(App, &String, f64)> = heavy.iter().take(3).map(|h| (app(&w, &h.1), &h.1, h.0)).collect();
            let body = named.iter().map(|(a, _, b)| format!("{}: {}", a.name, size(&w, *b))).collect::<Vec<_>>().join("\n");
            let acts = named.iter().find(|(a, u, _)| a.window && !a.host && !s.seen.contains(*u)).map(|(a, u, _)| vec![button(&w.with("n.closeApp", &a.name), &["sentinel", "close", u])]).unwrap_or_default();
            event("memory", "", w.get("n.short"), &body, json!({ "urgent": true, "unit": heavy[0].1 }), acts);
        }
        // Someone was held back while out of sight: in sight again, it gets the whole processor.
        for l in guard::list_at(&file("limited")) {
            let unit = text(&l, "unit");
            if s.seen.contains(&unit) || !all.iter().any(|g| g.0 == unit) { release(&unit); }
        }
    }

    fn squeeze(&mut self, w: &Words, unit: &str, g: &Path) {
        let was = field(&g.join("memory.stat"), "anon") + field(&g.join("memory.stat"), "file");
        if was < 200.0 * 1048576.0 { return; }
        // A third at a time: the system picks what was touched longest ago.
        let _ = std::fs::write(g.join("memory.reclaim"), format!("{:.0}", was / 3.0));
        let got = was - field(&g.join("memory.stat"), "anon") - field(&g.join("memory.stat"), "file");
        if got > 50.0 * 1048576.0 {
            let name = app(w, unit).name;
            guard::edit_at(&file("notices"), |all| { all.insert(0, json!({ "at": now(), "duty": "memory", "title": w.with("n.stored", &name), "body": w.with("n.storedBody", &size(w, got)) })); all.truncate(40); });
        }
    }

    /// Every program with a name: cores in use and what it holds.
    fn heaviest(&self) -> Vec<(String, f64, f64)> {
        let w = words();
        let mut all: Vec<(String, f64, f64)> = Vec::new();
        for (unit, g) in groups() {
            let (cores, held) = (self.units.get(&unit).map_or(0.0, |o| o.hot), weight(&g));
            if cores < 0.05 && held < 100.0 * 1048576.0 { continue; }
            let name = app(&w, &unit).name;
            match all.iter_mut().find(|a| a.0 == name) { Some(a) => { a.1 += cores; a.2 += held; } None => all.push((name, cores, held)) }
        }
        all
    }
    fn disk(&mut self) {
        let Some((total, free)) = load::statvfs(&home()).map(|v| (v.0 as f64, v.1 as f64)) else { return };
        self.free.push_back(free);
        if self.free.len() > 61 { self.free.pop_front(); }
        let w = words();
        let part = free / total;
        if part < 0.04 && self.may("disk full", QUIET) || part < 0.10 && self.may("disk", 3 * 86400) {
            self.said.insert("disk".into(), now());
            event("disk", "", w.get("n.disk"), &fill(w.get("n.diskBody"), &[&size(&w, free), &format!("{:.0}", part * 100.0)]), json!({ "urgent": part < 0.02 }), vec![]);
        } else if let Some(was) = self.free.front().copied().filter(|was| was - free > (total * 0.04).max(20.0 * GB)) && self.may("disk fast", QUIET) {
            event("disk", "", &w.with("n.diskFast", &size(&w, was - free)), &w.with("n.diskFastBody", &size(&w, free)), json!({}), vec![]);
        }
    }

    fn heat(&mut self, chip: Option<&str>, pump: Option<&str>) {
        let w = words();
        // Share of the processor in use since the last look.
        let line: Vec<f64> = read("/proc/stat").lines().next().unwrap_or("").split_whitespace().skip(1).filter_map(|n| n.parse().ok()).take(8).collect();
        let (all, idle) = (line.iter().sum::<f64>(), line.get(3).unwrap_or(&0.0) + line.get(4).unwrap_or(&0.0));
        let used = if self.busy.0 > 0.0 { 1.0 - (idle - self.busy.1) / (all - self.busy.0).max(1.0) } else { 1.0 };
        self.busy = (all, idle);
        let hot = chip.map_or(0.0, |f| number(Path::new(f)) / 1000.0);
        self.warm = if hot >= 92.0 || hot >= 78.0 && used < 0.25 { self.warm + 1 } else { 0 };
        if self.warm >= 3 * MINUTE as u32 && self.may("heat", QUIET) {
            let body = fill(w.get(if used < 0.25 { "n.heatIdle" } else { "n.heatBusy" }), &[&format!("{hot:.0}"), &format!("{:.0}", used * 100.0)]);
            event("heat", "", w.get("n.heat"), &body, json!({}), vec![]);
        }
        // A pump that was turning and stopped is the one thing here that cannot wait.
        if let Some(turns) = pump.map(|p| number(Path::new(p))) {
            if turns > 300.0 { (self.pumped, self.dry) = (true, 0); } else if self.pumped { self.dry += 1; }
            if self.dry == 3 && self.may("pump", 1800) { event("heat", "", w.get("n.pump"), &fill(w.get("n.pumpBody"), &[&format!("{hot:.0}")]), json!({ "urgent": true }), vec![]); }
        }
    }

    /// The settings of Hyprland, looked at a little after somebody saved them.
    fn config(&mut self) {
        let (mut todo, mut last) = (vec![PathBuf::from(home()).join(".config/hypr")], 0u64);
        while let Some(d) = todo.pop() {
            for e in std::fs::read_dir(&d).into_iter().flatten().flatten() {
                let Ok(m) = std::fs::metadata(e.path()) else { continue };
                if m.is_dir() { todo.push(e.path()); continue; }
                if e.path().extension().is_some_and(|x| x == "lua" || x == "conf") {
                    last = last.max(m.modified().ok().and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok()).map_or(0, |d| d.as_secs()));
                }
            }
        }
        // The first look of a session: news is what was not there in the last one, as after an update of Hyprland.
        if self.stamp == 0 {
            (self.stamp, self.checked) = (last.max(1), last.max(1));
            return self.settings();
        }
        // Still being edited: waits for a quiet minute.
        if last != self.stamp { self.stamp = last; return; }
        if last == self.checked || (now() as u64).saturating_sub(last) < 45 || repair::held() { return; }
        self.checked = last;
        self.settings();
    }
    fn settings(&mut self) {
        let new = fresh_mistakes(&base());
        if !new.is_empty() {
            let w = words();
            event("config", "", w.get("n.config"), &repair::cut(&new[0], 180), json!({ "facts": format!("mistakes found by Hyprland:\n{}", new.join("\n")) }), vec![]);
        }
    }
}

/// What Hyprland finds wrong now and did not before. The first time ever only takes note: some of what the closed check
/// says is there from the start, and is nobody's mistake.
pub fn fresh_mistakes(desk: &Path) -> Vec<String> {
    let _ = std::fs::create_dir_all(base());
    let Some(bad) = repair::mistakes(desk, &[]) else { return Vec::new() };
    let old = load(&file("known"));
    let known: BTreeSet<String> = old.as_array().into_iter().flatten().filter_map(Value::as_str).map(String::from).collect();
    let _ = save(&file("known"), json!(bad).to_string().as_bytes(), ".new");
    if old.is_null() { Vec::new() } else { bad.difference(&known).cloned().collect() }
}

/// How long this start took, against the ones before it. The time a person takes to type a password does not count.
fn boot() {
    let id = read("/proc/sys/kernel/random/boot_id").trim().to_string();
    if guard::list_at(&file("starts")).iter().any(|b| b["id"] == id.as_str()) { return; }
    let said = out(&["systemd-analyze", "time"]);
    let seconds = |part: &str| -> f64 {
        let Some(t) = said.split(&format!(" ({part})")).next().filter(|t| t.len() < said.len()) else { return 0.0 };
        let mut sum = 0.0;
        for word in t.rsplit(['+', '=']).next().unwrap_or("").trim_start_matches("Startup finished in ").split_whitespace() {
            sum += if let Some(m) = word.strip_suffix("min") { m.parse::<f64>().unwrap_or(0.0) * 60.0 } else if let Some(m) = word.strip_suffix("ms") { m.parse::<f64>().unwrap_or(0.0) / 1000.0 } else { word.trim_end_matches('s').parse().unwrap_or(0.0) };
        }
        sum
    };
    let took: f64 = ["firmware", "loader", "kernel", "userspace"].iter().map(|p| seconds(p)).sum();
    if took <= 0.0 { return; }
    let _ = std::fs::create_dir_all(base());
    let mut past: Vec<f64> = guard::list_at(&file("starts")).iter().filter_map(|b| b["took"].as_f64()).collect();
    guard::edit_at(&file("starts"), |all| { all.insert(0, json!({ "id": id, "at": now(), "took": took })); all.truncate(20); });
    if past.len() < 3 { return; }
    past.sort_by(f64::total_cmp);
    let usual = past[past.len() / 2];
    if took > usual * 1.6 && took > usual + 10.0 {
        let w = words();
        event("boot", "", w.get("n.boot"), &fill(w.get("n.bootBody"), &[&format!("{took:.0}"), &format!("{usual:.0}")]), json!({}), vec![]);
    }
}

/// A unit ended badly. One that comes back by itself, or that crashed and is already being looked into, is left alone.
pub fn fell(e: &Entry) {
    let get = |k: &str| e.get(k).map_or("", String::as_str);
    let system = get("USER_UNIT").is_empty();
    let unit = if system { get("UNIT") } else { get("USER_UNIT") };
    if !unit.ends_with(".service") || ["app-", "run-", "bosun-", "user@"].iter().any(|p| unit.starts_with(p)) || ["core-dump", "oom-kill"].contains(&get("UNIT_RESULT")) || e.contains_key("LATE") { return; }
    std::thread::sleep(Duration::from_secs(20));
    let ask = |a: &[&str]| { let mut c = vec!["systemctl"]; if !system { c.push("--user"); } c.extend(a); out(&c) };
    if ask(&["is-failed", "--", unit]) != "failed" || ask(&["is-system-running"]) == "stopping" { return; }
    // Said once a day for each.
    let key = format!("{}{unit}", if system { "system " } else { "" });
    let mut again = false;
    let _ = std::fs::create_dir_all(base());
    guard::edit_at(&file("services"), |all| {
        all.retain(|s| now() - s["at"].as_i64().unwrap_or(0) < 86400);
        again = all.iter().any(|s| s["key"] == key.as_str());
        if !again { all.insert(0, json!({ "key": key, "at": now() })); }
    });
    if again { return; }
    let w = words();
    let what = ask(&["show", "-P", "Description", "--", unit]);
    let body = if what.is_empty() || what == unit { w.get("n.serviceBody").to_string() } else { format!("{what}\n{}", w.get("n.serviceBody")) };
    let acts = if system { vec![] } else { vec![button(w.get("n.restart"), &["sentinel", "restart", unit])] };
    event("services", &key, &w.with("n.service", unit.trim_end_matches(".service")), &body, json!({ "unit": unit, "system": system, "name": unit }), acts);
}

/// Runs for as long as the watcher does.
pub fn watch() {
    let mut w = Watch::default();
    let mut chief = crate::assistant::Turn::default();
    let cores = unsafe { libc::sysconf(libc::_SC_NPROCESSORS_ONLN) }.max(1) as usize;
    let (chip, _) = load::sensors(cores);
    let pump = load::cooling_files().fans.into_iter().find(|f| f.0.to_lowercase().contains("pump")).map(|f| f.1);
    // The session is still coming up.
    std::thread::sleep(Duration::from_secs(60));
    let mut turn = 0u64;
    let mut log = crate::history::Log::new(chip.clone());
    let mut shell = crate::history::Shell::default();
    let (mut spot, mut still) = (String::new(), Instant::now());
    loop {
        let full = sight().map(|s| { w.programs(turn, &s); s.full }).unwrap_or(false);
        let at = hypr("j/cursorpos").unwrap_or_default();
        if at != spot { (spot, still) = (at, Instant::now()); }
        let full_line = on("health") && log.look(|| w.heaviest());
        if full_line {
            shell.care(!full && still.elapsed() > Duration::from_secs(1500), log.full);
            // The first hour of a session is not like the rest.
            if turn > 60 * MINUTE && turn.is_multiple_of(60 * MINUTE) { crate::history::tell(); crate::history::review(); }
        }
        if turn.is_multiple_of(MINUTE) && on("disk") { w.disk(); }
        if on("heat") { w.heat(chip.as_deref(), pump.as_deref()); }
        if turn % 2 == 1 && on("config") { w.config(); }
        if turn == 8 * MINUTE && on("boot") { boot(); }
        if turn.is_multiple_of(MINUTE) { chief.minute(); }
        turn += 1;
        std::thread::sleep(TICK);
    }
}

// ---- what the buttons do

/// Keeps every thread of a unit on one core, or gives it all of them back. A quota of systemd would be simpler, but the
/// schedulers loaded into the kernel (sched_ext) pay no attention to it. What the unit starts later inherits this.
fn hold(unit: &str, one: bool) -> bool {
    let Some(g) = group(unit) else { return false };
    let most = (unsafe { libc::sysconf(libc::_SC_NPROCESSORS_ONLN) }.max(1) as usize).min(1024);
    let mut set: libc::cpu_set_t = unsafe { std::mem::zeroed() };
    // The last one: where there are two kinds of cores, that is a small one.
    for n in if one { most - 1..most } else { 0..most } { unsafe { libc::CPU_SET(n, &mut set) }; }
    let mut done = 0;
    for pid in pids(&g) {
        for t in std::fs::read_dir(format!("/proc/{pid}/task")).into_iter().flatten().flatten() {
            let Some(id) = t.file_name().to_str().and_then(|n| n.parse().ok()) else { continue };
            done += i32::from(unsafe { libc::sched_setaffinity(id, size_of::<libc::cpu_set_t>(), &set) } == 0);
        }
    }
    done > 0
}
fn release(unit: &str) {
    hold(unit, false);
    guard::edit_at(&file("limited"), |all| all.retain(|l| l["unit"] != unit));
}
/// Asks the windows of a program to close, as a click on the X would: it may still ask about unsaved work.
fn close(unit: &str) -> i32 {
    let all = sight().and_then(|mut s| s.windows.remove(unit)).unwrap_or_default();
    for a in &all { out(&["hyprctl", "dispatch", &format!("hl.dsp.window.close({{ window = \"address:{a}\" }})")]); }
    i32::from(all.is_empty())
}

pub fn run(args: &[String]) -> i32 {
    let a: Vec<&str> = args.iter().map(String::as_str).collect();
    let _ = std::fs::create_dir_all(base());
    let w = words();
    match a[..] {
        ["mute", duty, key, ref rest @ ..] => {
            let name = rest.first().copied().filter(|n| !n.is_empty()).unwrap_or(key);
            guard::edit_at(&file("muted"), |all| { all.retain(|m| m["duty"] != duty || m["key"] != key); all.insert(0, json!({ "duty": duty, "key": key, "name": name, "at": now() })); });
            0
        }
        ["listen", duty, key] => { guard::edit_at(&file("muted"), |all| all.retain(|m| m["duty"] != duty || m["key"] != key)); 0 }
        ["limit", unit] => {
            let good = hold(unit, true);
            let name = app(&w, unit).name;
            if good { guard::edit_at(&file("limited"), |all| { all.retain(|l| l["unit"] != unit); all.insert(0, json!({ "unit": unit, "name": name, "at": now() })); }); }
            guard::notify("", &w.with(if good { "n.limited" } else { "n.notLimited" }, &name), if good { w.get("n.limitedBody") } else { "" }, glyph("cpu"), 7, &[]);
            i32::from(!good)
        }
        ["release", unit] => { release(unit); 0 }
        ["close", unit] => close(unit),
        ["restart", unit] => {
            out(&["systemctl", "--user", "reset-failed", "--", unit]);
            let good = capture(Command::new("systemctl").args(["--user", "restart", "--", unit]), Duration::from_secs(60)).is_some_and(|r| r.0);
            guard::notify("", &w.with(if good { "n.restarted" } else { "n.notRestarted" }, unit.trim_end_matches(".service")), "", glyph("services"), 7, &[]);
            i32::from(!good)
        }
        ["history", ref rest @ ..] => crate::history::run(rest),
        // One look, for the page of the agents and for tests.
        ["look"] => {
            let (total, free) = memory();
            let mut all: Vec<Value> = groups().iter().map(|(u, g)| json!({ "unit": u, "name": app(&w, u).name, "weight": weight(g) })).collect();
            all.sort_by(|a, b| b["weight"].as_f64().unwrap_or(0.0).total_cmp(&a["weight"].as_f64().unwrap_or(0.0)));
            all.truncate(6);
            println!("{}", json!({ "total": total, "free": free, "pressure": pressure(), "apps": all }));
            0
        }
        // What Hyprland finds wrong with the settings right now, or with one file standing in for another.
        ["check", ref swap @ ..] => {
            let swap: Vec<(PathBuf, PathBuf)> = swap.chunks_exact(2).map(|c| (c[0].into(), c[1].into())).collect();
            let Some(bad) = repair::mistakes(&base(), &swap) else { return 2 };
            for b in &bad { println!("{b}"); }
            i32::from(!bad.is_empty())
        }
        ["test", path] => {
            let v = load(Path::new(path));
            event(&text(&v, "duty"), &text(&v, "key"), &text(&v, "title"), &text(&v, "body"), v["extra"].clone(), acts_of(&v));
            0
        }
        _ => { eprintln!("usage: sentinel look | check | mute|listen <kind> <key> | limit|release|close|restart <unit>"); 2 }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn only_steady_growth_counts() {
        let ramp = |f: &dyn Fn(usize) -> f64| (0..13).map(f).collect::<VecDeque<f64>>();
        assert!(grows(&ramp(&|i| GB + i as f64 * 0.2 * GB), 1.5 * GB).is_some());
        // One jump and then flat: a file was opened, nothing leaks.
        assert!(grows(&ramp(&|i| if i < 6 { GB } else { 4.0 * GB }), 1.5 * GB).is_none());
        assert!(grows(&ramp(&|i| 20.0 * GB + i as f64 * 0.2 * GB), 1.5 * GB).is_none());
        assert!(grows(&ramp(&|i| GB + i as f64 * 0.2 * GB).into_iter().take(12).collect(), 1.5 * GB).is_none());
    }
}
