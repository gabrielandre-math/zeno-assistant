// Watches for programs that crash or run out of memory: brings them back, says so briefly, and gives up on loops.
use crate::load::unescape;
use crate::util::{capture, home, out, read};
use serde_json::{Map, Value, json};
use std::collections::HashMap;
use std::ffi::{CStr, CString, c_char, c_int, c_void};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::Mutex;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

const CORE: &str = "fc2e22bc6ee647b6b90729ab34a250b1";
const OOMD: &str = "d989611b15e44c9dbf31e3c81256e4ed";
const OOM: &str = "fe6faa94e7774663a0da52717891d8ef";
/// A unit that ended badly.
const FAILED: &str = "d9b373ed55a64feb8242e02dbe79a49c";
/// A second crash inside this window is not reopened.
const LOOP: f64 = 600.0;
/// Time a program gets to come back on its own.
const SETTLE: Duration = Duration::from_millis(2500);
const CRASH_GLYPH: &str = "\u{f16a1}";
const OOM_GLYPH: &str = "\u{f035b}";
const COMMON: [&str; 6] = ["libc.so", "libstdc++", "ld-linux", "libgcc", "libpthread", "linux-vdso"];
const FIELDS: [&str; 13] = ["MESSAGE_ID", "_UID", "USER_UNIT", "UNIT", "UNIT_RESULT", "COREDUMP_UID", "COREDUMP_PID", "COREDUMP_COMM", "COREDUMP_EXE", "COREDUMP_SIGNAL_NAME", "COREDUMP_ENVIRON", "COREDUMP_USER_UNIT", "COREDUMP_CMDLINE"];

#[derive(Default)]
struct State { reopened: HashMap<String, f64>, notes: HashMap<String, String> }
static STATE: Mutex<Option<State>> = Mutex::new(None);
static LAST_OOM: Mutex<f64> = Mutex::new(0.0);

pub type Entry = HashMap<String, String>;
type Action = Vec<String>;

fn now() -> f64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map_or(0.0, |d| d.as_secs_f64())
}
fn list(parts: &[&str]) -> Action {
    parts.iter().map(|s| s.to_string()).collect()
}
fn digits(s: &str) -> bool {
    !s.is_empty() && s.bytes().all(|c| c.is_ascii_digit())
}

pub struct Words { all: Map<String, Value>, speaks: String, comma: bool, names: Vec<String> }
impl Words {
    /// The name of the language in English, which is how the agents are told about it.
    pub fn speaks(&self) -> &str { &self.speaks }
    /// A number with the comma where the language uses one.
    pub fn number(&self, n: String) -> String { if self.comma { n.replace('.', ",") } else { n } }
    pub fn get(&self, k: &str) -> &str {
        self.all.get(k).and_then(Value::as_str).unwrap_or("")
    }
    pub fn with(&self, k: &str, title: &str) -> String {
        self.get(k).replace("%1", title)
    }
}

pub fn words() -> Words {
    let prefs: Value = serde_json::from_str(&read(&format!("{}/.config/omarchy/zeno/settings.json", home()))).unwrap_or(Value::Null);
    let system = || Some(read(&format!("{}/.config/omarchy/language", home())).trim().to_string()).filter(|s| !s.is_empty()).or_else(|| std::env::var("LANG").ok());
    let lang = prefs["lang"].as_str().filter(|s| !s.is_empty()).map(String::from).or_else(system).unwrap_or_default();
    // The words live beside the program; the variable is for tests.
    let here = std::env::var_os("ZENO_APPS").map(PathBuf::from).or_else(|| Some(crate::util::me()?.parent()?.to_path_buf())).unwrap_or_default();
    let file = |p: PathBuf| std::fs::read(p).ok().and_then(|b| serde_json::from_slice::<Value>(&b).ok()).and_then(|v| v.as_object().cloned()).unwrap_or_default();
    let code = tongue(&lang, &|c| here.join(format!("i18n/{c}.json")).is_file());
    // What a language lacks comes from English.
    let mut all = file(here.join("i18n/en.json"));
    if code != "en" { all.extend(file(here.join(format!("i18n/{code}.json")))); }
    let known = file(PathBuf::from(std::env::var("OMARCHY_PATH").unwrap_or_else(|_| "/usr/share/omarchy".into())).join("default/i18n/locales.json"));
    Words { all, speaks: known.get(&code).and_then(|l| l["englishName"].as_str()).unwrap_or("English").to_string(), comma: known.get(&code).is_some_and(|l| l["decimal"] == ","), names: names(known.get(&code).and_then(|l| l["locale"].as_str()).unwrap_or(""), &code) }
}
/// How the entries of the programs call a language: "pt_BR" and then "pt".
fn names(locale: &str, code: &str) -> Vec<String> {
    let full = locale.split(['.', '@']).next().unwrap_or("");
    let mut all: Vec<String> = [full, full.split('_').next().unwrap_or(""), code].into_iter().filter(|c| !c.is_empty()).map(String::from).collect();
    all.dedup();
    all
}
/// The file of texts for a language, said as Omarchy says it ("pt-BR") or as the system does ("pt_BR.UTF-8").
fn tongue(lang: &str, has: &dyn Fn(&str) -> bool) -> String {
    let full = lang.split(['.', '@']).next().unwrap_or("").replace('_', "-");
    let first = full.split('-').next().unwrap_or("").to_lowercase();
    let near = match first.as_str() { "nb" | "nn" => "no", "tl" => "fil", "es" => "es-MX", "zh" => if ["HK", "MO", "TW", "Hant"].iter().any(|p| full.contains(p)) { "zh-TW" } else { "zh-CN" }, "pt" => "pt-BR", f => f };
    [full.as_str(), first.as_str(), near].into_iter().find(|c| !c.is_empty() && c.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'-') && has(c)).unwrap_or("en").to_string()
}

/// The library of a stack line such as "#3  0x00007f3e abort (libc.so.6 + 0x2f0)".
fn library(line: &str) -> Option<&str> {
    let rest = &line[line.find('#')? + 1..];
    let mut w = rest.split_whitespace();
    let (n, at, _, lib, plus) = (w.next()?, w.next()?, w.next()?, w.next()?, w.next()?);
    (digits(n) && at.starts_with("0x") && plus.starts_with('+')).then(|| lib.strip_prefix('('))?
}

fn plain(s: &str) -> String {
    let (mut o, mut rest) = (String::new(), s);
    while let Some(i) = rest.find("\x1b[") {
        o.push_str(&rest[..i]);
        let tail = &rest[i + 2..];
        let end = tail.find(|c: char| !(c.is_ascii_digit() || c == ';')).unwrap_or(tail.len());
        if tail[end..].starts_with('m') {
            rest = &tail[end + 1..];
        } else {
            o.push_str("\x1b[");
            rest = tail;
        }
    }
    o.push_str(rest);
    o.trim().to_string()
}

/// Where it broke and the last thing it said, for the history.
fn evidence(e: &Entry) -> (String, String) {
    let pid = e.get("COREDUMP_PID").map_or("", String::as_str);
    if !digits(pid) {
        return Default::default();
    }
    let info = out(&["coredumpctl", "info", pid, "--no-pager"]);
    let trace = info.split("Stack trace of thread").nth(1).unwrap_or("");
    let place = trace.lines().filter_map(library).find(|l| !COMMON.iter().any(|c| l.starts_with(c))).unwrap_or("");
    let log = out(&["journalctl", "--user", "-b", &format!("_PID={pid}"), "-n", "3", "-o", "cat", "--no-pager"]);
    let said = log.lines().rev().map(plain).find(|l| !l.is_empty() && !l.contains("called without an active exception")).unwrap_or_default();
    (place.to_string(), said.chars().take(180).collect())
}

fn history() -> PathBuf {
    PathBuf::from(home()).join(".local/state/zeno/crashes.json")
}
pub fn list_of() -> Vec<Value> {
    list_at(&history())
}
pub fn list_at(path: &Path) -> Vec<Value> {
    std::fs::read(path).ok().and_then(|b| serde_json::from_slice(&b).ok()).unwrap_or_default()
}

/// Changes the history. Repairs write to it from another process, so there is a lock.
fn edit(change: impl FnOnce(&mut Vec<Value>)) {
    edit_at(&history(), change);
}
/// The same for any list kept in a file.
pub fn edit_at(path: &Path, change: impl FnOnce(&mut Vec<Value>)) {
    use std::os::fd::AsRawFd;
    use std::os::unix::fs::OpenOptionsExt;
    let _ = std::fs::create_dir_all(path.parent().unwrap_or(Path::new("/")));
    let lock = std::fs::OpenOptions::new().write(true).create(true).truncate(false).mode(0o600).open(path.with_extension("lock"));
    if let Ok(l) = &lock {
        unsafe { libc::flock(l.as_raw_fd(), libc::LOCK_EX) };
    }
    let mut past = list_at(path);
    change(&mut past);
    let side = path.with_extension("json.new");
    let _ = std::fs::remove_file(&side);
    let kept = (|| {
        let mut f = std::fs::OpenOptions::new().write(true).create_new(true).mode(0o600).open(&side)?;
        std::io::Write::write_all(&mut f, Value::Array(past).to_string().as_bytes())?;
        std::fs::rename(&side, path)
    })();
    if let Err(x) = kept {
        println!("could not keep a list: {x}");
    }
}

/// What the repair of a crash is at, by the pid that crashed.
pub fn note(pid: &str, fix: Value) {
    edit(|past| if let Some(p) = past.iter_mut().find(|p| p["ref"][0] == pid) { p["fix"] = fix });
}
/// The same, by the repair's own name.
pub fn renote(id: &str, fix: Value) {
    edit(|past| if let Some(p) = past.iter_mut().find(|p| p["fix"]["id"] == id) { p["fix"] = fix });
}

/// Keeps the last crashes, one line per program and streak, and has the cause looked into.
fn remember(e: &Entry, title: &str, done: &str) -> bool {
    let get = |k: &str| e.get(k).filter(|s| !s.is_empty()).cloned().unwrap_or_else(|| "unknown".into());
    let (mut place, mut said, mut why, mut refs) = (String::new(), String::new(), "oom", Vec::new());
    if e.get("MESSAGE_ID").is_some_and(|m| m == CORE) {
        (place, said) = evidence(e);
        why = match get("COREDUMP_SIGNAL_NAME").as_str() { "SIGSEGV" | "SIGBUS" => "memory", "SIGABRT" => "gaveUp", _ => "check" };
        refs = ["COREDUMP_PID", "COREDUMP_COMM", "COREDUMP_EXE", "COREDUMP_SIGNAL_NAME"].map(get).to_vec();
    }
    let at = e.get("__REALTIME_TIMESTAMP").and_then(|t| t.parse::<i64>().ok()).unwrap_or((now() * 1e6) as i64) / 1_000_000;
    edit(|past| {
        let mut times = 1;
        if past.first().is_some_and(|p| p["title"] == title && p["why"] == why && p["fix"].is_null() && ((at - p["at"].as_i64().unwrap_or(0)) as f64) < LOOP) {
            times += past.remove(0)["times"].as_i64().unwrap_or(1);
        }
        past.insert(0, json!({ "at": at, "times": times, "title": title, "why": why, "where": place, "said": said, "done": done, "ref": refs }));
        past.truncate(120);
    });
    refs.len() == 4 && ours(e) && crate::repair::ask(&json!({ "pid": refs[0], "comm": refs[1], "exe": refs[2], "signal": refs[3], "title": title, "place": place, "at": at }), false)
}

/// Part of the desktop, or the program of an open window. What somebody runs in a terminal is their own work.
fn ours(e: &Entry) -> bool {
    let get = |k: &str| e.get(k).map_or("", String::as_str);
    let (exe, unit) = (get("COREDUMP_EXE"), get("COREDUMP_USER_UNIT"));
    if !["/usr/", "/opt/"].iter().any(|d| exe.starts_with(d)) {
        return false;
    }
    if unit.ends_with(".service") && !unit.starts_with("app-") || get("COREDUMP_CMDLINE").contains("/omarchy/shell") {
        return true;
    }
    let (_, Some(path)) = app_of(unit) else { return false };
    let entry = read(&path.to_string_lossy());
    let main = entry.split("\n[Desktop Action").next().unwrap_or("");
    let field = |k: &str| main.lines().find_map(|l| l.strip_prefix(k)).unwrap_or("").to_string();
    let run = field("Exec=");
    let first = run.split_whitespace().find(|w| !w.contains('=') && *w != "env").unwrap_or("").trim_matches('"').to_string();
    // In a terminal or an editor, only the program itself: the rest is what the person is running there.
    let host = field("Terminal=") == "true" || ["TerminalEmulator", "IDE"].iter().any(|c| field("Categories=").split(';').any(|x| x == *c)) || first.contains("terminal") || first.contains("omarchy-agent");
    let own = Path::new(exe).file_name().unwrap_or_default().to_string_lossy().into_owned();
    !run.is_empty() && (!host || run.split_whitespace().any(|w| w.trim_matches('"').rsplit('/').next() == Some(own.as_str())))
}

/// Shows a notification, in place of `old` when there is one, and gives back its number.
pub fn notify(old: &str, title: &str, body: &str, glyph: &str, seconds: u32, actions: &[Action]) -> String {
    notify_as("", old, title, body, glyph, seconds, actions)
}

/// The same, with the icon of the program it is about when that is known.
fn notify_as(icon: &str, old: &str, title: &str, body: &str, glyph: &str, seconds: u32, actions: &[Action]) -> String {
    let mut cmd = Command::new("omarchy-notification-send");
    cmd.args(["-p", "-u", "normal", if icon.is_empty() { "-g" } else { "-i" }, if icon.is_empty() { glyph } else { icon }, "-t", &(seconds * 1000).to_string()]);
    if !old.is_empty() {
        cmd.args(["-r", old]);
    }
    cmd.args([title, body]);
    for a in actions {
        cmd.arg("--action").args(a);
    }
    if crate::util::which("omarchy-notification-wait") && capture(&mut Command::new("omarchy-notification-wait"), Duration::from_secs(60)).is_none() {
        println!("could not handle a crash: no place for notifications");
        return String::new();
    }
    let told = capture(&mut cmd, Duration::from_secs(10)).map(|(_, o, _)| String::from_utf8_lossy(&o).into_owned()).unwrap_or_default();
    told.split(|c: char| !c.is_ascii_digit()).filter(|d| !d.is_empty()).next_back().unwrap_or("").to_string()
}

fn say(s: &mut State, icon: &str, key: &str, title: &str, body: &str, glyph: &str, seconds: u32, actions: &[Action]) {
    let old = s.notes.get(key).cloned().unwrap_or_default();
    let id = notify_as(icon, &old, title, body, glyph, seconds, actions);
    if !id.is_empty() {
        s.notes.insert(key.into(), id);
    }
}

/// The <id> of app-<launcher>-<id>-<random>@<instance>.scope, where only the id is always there.
fn ident(unit: &str) -> Option<&str> {
    let stem = unit.strip_prefix("app-")?;
    let stem = stem.strip_suffix(".scope").or_else(|| stem.strip_suffix(".service"))?;
    let instance = |s: &str| s.is_empty() || s.starts_with('@') && !s.contains('.');
    let ends = |s: &str| {
        instance(s) || s.strip_prefix('-').is_some_and(|r| {
            let n = r.bytes().take_while(|c| matches!(c, b'0'..=b'9' | b'a'..=b'f')).count();
            n > 0 && instance(&r[n..])
        })
    };
    let cut = |s: &'_ str| {
        let most = s.find('-').unwrap_or(s.len());
        s.char_indices().map(|(i, c)| i + c.len_utf8()).take_while(|i| *i <= most).find(|i| ends(&s[*i..]))
    };
    if let Some(i) = stem.find('-').filter(|i| *i > 0) && let Some(n) = cut(&stem[i + 1..]) {
        return Some(&stem[i + 1..i + 1 + n]);
    }
    cut(stem).map(|n| &stem[..n])
}

fn data_dirs() -> Vec<PathBuf> {
    let first = std::env::var("XDG_DATA_HOME").ok().filter(|s| !s.is_empty()).unwrap_or_else(|| format!("{}/.local/share", home()));
    let rest = std::env::var("XDG_DATA_DIRS").ok().filter(|s| !s.is_empty()).unwrap_or_else(|| "/usr/local/share:/usr/share".into());
    std::iter::once(first.as_str()).chain(rest.split(':')).map(|d| PathBuf::from(d).join("applications")).collect()
}

/// A field of the entry itself, not of its extra actions.
fn field(path: &Path, key: &str) -> String {
    let all = read(&path.to_string_lossy());
    all.split("\n[Desktop Action").next().unwrap_or("").lines().find_map(|l| l.strip_prefix(key)).unwrap_or("").trim().to_string()
}

/// The entry of a program that was started some other way, by the file it runs.
fn entry_for(exe: &str) -> Option<PathBuf> {
    let own = exe.rsplit('/').next().filter(|n| n.len() > 2)?.to_lowercase();
    if ["electron", "python", "node", "java", "bash", "sh"].iter().any(|h| own.starts_with(h)) { return None; }
    let runs = |p: &Path| {
        let run = field(p, "Exec=");
        let first = run.split_whitespace().find(|w| !w.contains('=') && *w != "env").unwrap_or("").trim_matches('"').to_lowercase();
        first.rsplit('/').next() == Some(own.as_str()) && field(p, "NoDisplay=") != "true" && field(p, "Terminal=") != "true"
    };
    data_dirs().iter().filter_map(|d| std::fs::read_dir(d).ok()).flat_map(|d| d.flatten().map(|f| f.path())).find(|p| p.extension().is_some_and(|x| x == "desktop") && runs(p))
}

/// The desktop entry behind a unit, as (id, path).
pub(crate) fn app_of(unit: &str) -> (Option<String>, Option<PathBuf>) {
    let none = (None, None);
    let Some(ident) = ident(unit) else { return none };
    let ident = unescape(ident);
    if ident.is_empty() || !ident.chars().all(|c| c.is_alphanumeric() || matches!(c, '_' | '.' | '+' | '-')) {
        return none;
    }
    let path = data_dirs().iter().map(|d| d.join(format!("{ident}.desktop"))).find(|p| p.is_file());
    (Some(ident), path)
}

pub(crate) fn name_of(w: &Words, path: &Path, fallback: &str) -> String {
    let (mut name, mut inside) = (String::new(), false);
    let mut own = vec![String::new(); w.names.len()];
    for l in read(&path.to_string_lossy()).lines().map(str::trim) {
        if l.starts_with('[') {
            inside = l == "[Desktop Entry]";
        } else if inside {
            if let Some((n, i)) = l.strip_prefix("Name[").and_then(|r| r.split_once("]=")).and_then(|(c, n)| Some((n, w.names.iter().position(|m| m == c)?))) {
                own[i] = n.to_string();
            }
            if let Some(n) = l.strip_prefix("Name=") && name.is_empty() {
                name = n.to_string();
            }
        }
    }
    own.into_iter().find(|n| !n.is_empty()).unwrap_or(if name.is_empty() { fallback.to_string() } else { name })
}

fn alive(unit: &str) -> bool {
    ["active", "activating", "reloading"].contains(&out(&["systemctl", "--user", "show", "-P", "ActiveState", "--", unit]).as_str())
}

fn reopen(ident: &str) {
    use std::os::unix::process::CommandExt;
    let mut c = Command::new("uwsm-app");
    c.args(["--", &format!("{ident}.desktop")]).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null());
    unsafe { c.pre_exec(|| { libc::setsid(); Ok(()) }) };
    if let Ok(mut child) = c.spawn() {
        std::thread::spawn(move || child.wait());
    }
}

fn crashed(e: &Entry) {
    let get = |k: &str| e.get(k).map_or("", String::as_str);
    let (exe, comm, unit, pid) = (get("COREDUMP_EXE"), get("COREDUMP_COMM"), get("COREDUMP_USER_UNIT"), get("COREDUMP_PID"));
    let whole = if exe.is_empty() { comm } else { exe };
    let name = whole.rsplit('/').next().filter(|n| !n.is_empty()).unwrap_or("?");
    // A program on another display or in a private session is somebody's test.
    let env: HashMap<&str, &str> = get("COREDUMP_ENVIRON").split('\n').filter_map(|l| l.split_once('=')).collect();
    let mine = std::env::var("WAYLAND_DISPLAY").ok();
    let run = format!("/run/user/{}", unsafe { libc::getuid() });
    if env.get("WAYLAND_DISPLAY").is_some_and(|d| Some(*d) != mine.as_deref()) || env.get("XDG_RUNTIME_DIR").is_some_and(|d| *d != run) {
        return;
    }
    // Checking a configuration, or a desktop inside a window: not the one the person is at.
    if name == "Hyprland" && (e.get("COREDUMP_CMDLINE").is_some_and(|c| c.contains("--verify-config")) || e.get("COREDUMP_CGROUP").is_some_and(|c| c.contains("/app.slice/"))) { return; }
    let muted = Path::new(&home()).join(".local/state/omarchy/toggles/crash-ignore").join(name).exists();
    if name.starts_with("omarchy-crash-") || name.starts_with("omarchy-agent-") || exe.contains("/CMakeFiles/") || muted || now() - LAST_OOM.lock().map_or(0.0, |t| *t) < 15.0 {
        return;
    }
    if out(&["systemctl", "--user", "is-system-running"]) == "stopping" {
        return;
    }
    let w = words();
    let (ident, path) = app_of(unit);
    let session = name == "Hyprland" && unit.starts_with("wayland-wm@");
    // From before this run, such as the crash that ended the session: too late to reopen, not to find out why.
    if e.contains_key("LATE") {
        let title = if session { w.get("g.desk").to_string() } else { path.as_ref().map_or(name.to_string(), |p| name_of(&w, p, name)) };
        let looking = remember(e, &title, "down");
        if session {
            let Ok(mut lock) = STATE.lock() else { return };
            say(lock.get_or_insert_default(), "", &title, &w.with("g.back", &title), w.get(if looking { "g.looking" } else { "g.deskBack" }), CRASH_GLYPH, 10, &[]);
        }
        return;
    }
    let or = |s: &str, d: &str| if s.is_empty() { d.to_string() } else { s.to_string() };
    let mut look: Vec<Action> = Vec::new();
    if digits(pid) && !ours(e) && crate::repair::agent(true).is_some() {
        let me = crate::util::me().map(|p| p.to_string_lossy().into_owned()).unwrap_or_default();
        look.push(vec![w.get("r.ask").into(), me, "repair".into(), "ask".into(), pid.into(), or(comm, name), or(exe, "unknown"), or(get("COREDUMP_SIGNAL_NAME"), "unknown")]);
    }
    let shell = name == "quickshell" && get("COREDUMP_CMDLINE").contains("/omarchy/shell");
    // One that did not come from the menu may still be a program the menu knows.
    let entry = path.clone().or_else(|| (!shell && !unit.ends_with(".service")).then(|| entry_for(exe)).flatten());
    let title = if shell { w.get("g.bar").to_string() } else { entry.as_ref().map_or(name.to_string(), |p| name_of(&w, p, name)) };
    let icon = entry.as_ref().map_or(String::new(), |p| field(p, "Icon="));
    let mut again: Vec<Action> = Vec::new();
    if path.is_none() && let Some(id) = entry.as_ref().and_then(|p| p.file_name()) {
        again.push(list(&[w.get("g.reopen"), "uwsm-app", "--", &id.to_string_lossy()]));
    }
    again.extend(look.iter().cloned());
    std::thread::sleep(SETTLE);
    let Ok(mut lock) = STATE.lock() else { return };
    let s = lock.get_or_insert_default();
    let service = unit.ends_with(".service");
    if shell || service && !unit.starts_with("app-") {
        for _ in 0..8 {
            if alive(unit) {
                remember(e, &title, "alone");
                return say(s, &icon, &title, &w.with("g.back", &title), w.get("g.backAlone"), CRASH_GLYPH, 5, &[]);
            }
            std::thread::sleep(Duration::from_secs(1));
        }
        remember(e, &title, "down");
        let mut acts = if service { vec![list(&[w.get("g.restart"), "systemctl", "--user", "restart", unit])] } else { Vec::new() };
        acts.extend(look);
        return say(s, &icon, &title, &w.with("g.down", &title), "", CRASH_GLYPH, 12, &acts);
    }
    if !unit.is_empty() && alive(unit) {
        remember(e, &title, if path.is_some() { "open" } else { "down" });
        return match path {
            Some(_) => say(s, &icon, &title, &w.with("g.part", &title), w.get("g.stillOpen"), CRASH_GLYPH, 5, &[]),
            None => say(s, &icon, &title, &w.with("g.down", &title), "", CRASH_GLYPH, 8, &again),
        };
    }
    let (Some(ident), Some(_)) = (ident, path) else {
        remember(e, &title, "down");
        return say(s, &icon, &title, &w.with("g.down", &title), "", CRASH_GLYPH, 8, &again);
    };
    if now() - s.reopened.get(&ident).copied().unwrap_or(0.0) < LOOP {
        remember(e, &title, "loop");
        let mut acts = vec![list(&[w.get("g.reopen"), "uwsm-app", "--", &format!("{ident}.desktop")])];
        acts.extend(look);
        return say(s, &icon, &title, &w.with("g.again", &title), w.get("g.noLoop"), CRASH_GLYPH, 14, &acts);
    }
    s.reopened.insert(ident.clone(), now());
    reopen(&ident);
    remember(e, &title, "reopened");
    say(s, &icon, &title, &w.with("g.back", &title), w.get("g.reopened"), CRASH_GLYPH, 6, &[]);
}

fn starved(e: &Entry) {
    let unit = e.get("USER_UNIT").map_or("", String::as_str);
    if unit.ends_with(".slice") {
        return;
    }
    if let Ok(mut t) = LAST_OOM.lock() {
        *t = now();
    }
    let w = words();
    let (ident, path) = app_of(unit);
    let ident = ident.unwrap_or_default();
    let title = path.as_ref().map_or(ident.clone(), |p| name_of(&w, p, &ident));
    std::thread::sleep(Duration::from_secs(1));
    let Ok(mut lock) = STATE.lock() else { return };
    let s = lock.get_or_insert_default();
    let up = !unit.is_empty() && alive(unit);
    let body = if title.is_empty() { w.get("g.oomSome").to_string() } else { w.with(if up { "g.oomPart" } else { "g.oomClosed" }, &title) };
    remember(e, if title.is_empty() { "?" } else { &title }, "down");
    let acts = if path.is_some() && !up { vec![list(&[w.get("g.reopen"), "uwsm-app", "--", &format!("{ident}.desktop")])] } else { Vec::new() };
    let icon = path.as_ref().map_or(String::new(), |p| field(p, "Icon="));
    say(s, &icon, &format!("oom{title}"), w.get("g.oom"), &body, OOM_GLYPH, 12, &acts);
}

fn take(e: Entry) -> Option<std::thread::JoinHandle<()>> {
    if e.get("MESSAGE_ID").is_some_and(|m| m == FAILED) {
        return Some(std::thread::spawn(move || crate::sentinel::fell(&e)));
    }
    let uid = unsafe { libc::getuid() }.to_string();
    let get = |k: &str| e.get(k).map_or("", String::as_str);
    let who = if get("COREDUMP_UID").is_empty() { get("_UID") } else { get("COREDUMP_UID") };
    let core = get("MESSAGE_ID") == CORE;
    (who == uid || !core && get("_UID") == uid).then(|| std::thread::spawn(move || if core { crashed(&e) } else { starved(&e) }))
}

/// The journal, read by systemd's own library in this very process.
struct Journal { lib: *mut c_void, j: *mut c_void }
impl Journal {
    fn sym(&self, name: &CStr) -> Option<*mut c_void> {
        let p = unsafe { libc::dlsym(self.lib, name.as_ptr()) };
        (!p.is_null()).then_some(p)
    }
    fn call(&self, name: &CStr) -> c_int {
        let Some(p) = self.sym(name) else { return -1 };
        let f: extern "C" fn(*mut c_void) -> c_int = unsafe { std::mem::transmute(p) };
        f(self.j)
    }
    /// Entries of these kinds from a moment on.
    fn open(kinds: &[&str], since: f64) -> Option<Journal> {
        unsafe {
            let lib = libc::dlopen(c"libsystemd.so.0".as_ptr(), libc::RTLD_LAZY | libc::RTLD_LOCAL);
            if lib.is_null() {
                return None;
            }
            let mut j = Journal { lib, j: std::ptr::null_mut() };
            let open: extern "C" fn(*mut *mut c_void, c_int) -> c_int = std::mem::transmute(j.sym(c"sd_journal_open")?);
            if open(&mut j.j, 1) < 0 {
                return None;
            }
            let add: extern "C" fn(*mut c_void, *const c_void, usize) -> c_int = std::mem::transmute(j.sym(c"sd_journal_add_match")?);
            for id in kinds {
                let m = CString::new(format!("MESSAGE_ID={id}")).ok()?;
                if add(j.j, m.as_ptr().cast(), 0) < 0 {
                    return None;
                }
            }
            let seek: extern "C" fn(*mut c_void, u64) -> c_int = std::mem::transmute(j.sym(c"sd_journal_seek_realtime_usec")?);
            (seek(j.j, (since * 1e6) as u64) >= 0).then_some(j)
        }
    }
    fn field(&self, name: &str) -> Option<String> {
        let get: extern "C" fn(*mut c_void, *const c_char, *mut *const u8, *mut usize) -> c_int = unsafe { std::mem::transmute(self.sym(c"sd_journal_get_data")?) };
        let n = CString::new(name).ok()?;
        let (mut p, mut len) = (std::ptr::null(), 0);
        if get(self.j, n.as_ptr(), &mut p, &mut len) < 0 {
            return None;
        }
        let b = unsafe { std::slice::from_raw_parts(p, len) };
        Some(String::from_utf8_lossy(&b[name.len() + 1..]).into_owned())
    }
    fn entry(&self) -> Entry {
        let mut e: Entry = FIELDS.iter().filter_map(|f| Some((f.to_string(), self.field(f)?))).collect();
        let mut at = 0u64;
        if let Some(p) = self.sym(c"sd_journal_get_realtime_usec") {
            let f: extern "C" fn(*mut c_void, *mut u64) -> c_int = unsafe { std::mem::transmute(p) };
            if f(self.j, &mut at) >= 0 {
                e.insert("__REALTIME_TIMESTAMP".into(), at.to_string());
            }
        }
        e
    }
    fn wait(&self) -> c_int {
        let Some(p) = self.sym(c"sd_journal_wait") else { return -1 };
        let f: extern "C" fn(*mut c_void, u64) -> c_int = unsafe { std::mem::transmute(p) };
        f(self.j, u64::MAX)
    }
}

pub fn run(args: &[String]) -> i32 {
    // For tests: entries come as JSON lines, and the program ends when all were handled.
    if args.first().is_some_and(|a| a == "--input") {
        let all: Vec<_> = std::io::stdin().lines().map_while(Result::ok).filter_map(|l| match serde_json::from_str(&l) {
            Ok(Value::Object(o)) => take(o.into_iter().filter_map(|(k, v)| Some((k, v.as_str()?.to_string()))).collect()),
            _ => None,
        }).collect();
        all.into_iter().for_each(|h| drop(h.join()));
        return 0;
    }
    // Goes on from where the last run stopped, up to six hours back.
    let started = now();
    let seen = PathBuf::from(home()).join(".local/state/zeno/guard.seen");
    let last = read(&seen.to_string_lossy()).trim().parse::<f64>().unwrap_or(started);
    let from = (last + 0.001).clamp(started - 21600.0, started);
    let _ = std::fs::create_dir_all(seen.parent().unwrap_or(Path::new("/")));
    let _ = crate::util::save(&seen, started.to_string().as_bytes());
    crate::repair::resume();
    crate::team::resume();
    std::thread::spawn(crate::sentinel::watch);
    let Some(j) = Journal::open(&[CORE, OOMD, OOM, FAILED], from) else {
        eprintln!("guard: the system journal did not open");
        return 1;
    };
    loop {
        match j.call(c"sd_journal_next") {
            1.. => {
                let mut e = j.entry();
                let at = e.get("__REALTIME_TIMESTAMP").and_then(|t| t.parse::<f64>().ok()).unwrap_or(0.0) / 1e6;
                if at < started {
                    if e.get("MESSAGE_ID").is_none_or(|m| m != CORE) { continue; }
                    e.insert("LATE".into(), String::new());
                } else {
                    let _ = crate::util::save(&seen, at.to_string().as_bytes());
                }
                drop(take(e));
            }
            0 => if j.wait() < 0 { return 1 },
            _ => return 1,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn each_language_finds_its_texts() {
        let has = |c: &str| ["en", "pt-BR", "pt", "de", "no", "fil", "es-MX", "zh-CN", "zh-TW"].contains(&c);
        for (said, file) in [("pt_BR.UTF-8", "pt-BR"), ("pt-BR", "pt-BR"), ("pt_PT.UTF-8", "pt"), ("de_AT.UTF-8", "de"), ("nb_NO.UTF-8", "no"), ("tl_PH", "fil"), ("es_ES.UTF-8", "es-MX"), ("zh_HK.UTF-8", "zh-TW"), ("zh_SG", "zh-CN"), ("C.UTF-8", "en"), ("", "en"), ("../x", "en"), ("fr_FR.UTF-8", "en")] { assert_eq!(tongue(said, &has), file, "{said}"); }
        assert_eq!(names("nb_NO.UTF-8", "no"), ["nb_NO", "nb", "no"]);
        assert_eq!(names("de_DE.UTF-8", "de"), ["de_DE", "de"]);
        assert_eq!(names("", "en"), ["en"]);
    }

    /// Prints the crashes the journal already has, to be compared with journalctl.
    #[test]
    #[ignore]
    fn past() {
        let j = Journal::open(&[CORE, OOMD, OOM], 0.0).expect("journal");
        while j.call(c"sd_journal_next") > 0 {
            println!("@{}", json!(j.entry()));
        }
    }

    /// Waits for one new entry of the kind given in ZENO_KIND.
    #[test]
    #[ignore]
    fn fresh() {
        let j = Journal::open(&[&std::env::var("ZENO_KIND").expect("kind")], now()).expect("journal");
        println!("@pronto");
        while j.call(c"sd_journal_next") == 0 {
            assert!(j.wait() >= 0);
        }
        println!("@{} {}", now(), json!(j.entry()));
    }

    /// Unit names and what the first version of this program (a regular expression) made of them.
    #[test]
    fn units() {
        for l in include_str!("../tests/units.tsv").lines() {
            let f: Vec<&str> = l.split('\t').collect();
            assert_eq!(super::ident(f[0]).unwrap_or("-"), f[1], "{}", f[0]);
            assert_eq!(crate::load::unit_name(f[0]).as_deref().unwrap_or("-"), f[2], "{}", f[0]);
        }
    }
}
