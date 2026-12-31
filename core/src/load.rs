// Where the numbers of this machine are: temperatures, fans and disks, and the names of the programs.
use crate::util::read;
use std::collections::HashMap;

fn hex(b: &[u8]) -> bool {
    b.iter().all(|c| matches!(c, b'0'..=b'9' | b'a'..=b'f'))
}

/// The name inside app-<launcher>-<name>-<random>@<instance>.scope.
pub fn unit_name(part: &str) -> Option<String> {
    let stem = part.strip_suffix(".scope").or_else(|| part.strip_suffix(".service"))?.strip_prefix("app-")?;
    let dot = stem.rfind('.').map_or(0, |i| i + 1);
    let first = stem.chars().next()?.len_utf8();
    let end = stem.char_indices().find(|(i, c)| *c == '@' && *i >= first && *i >= dot).map_or(stem.len(), |(i, _)| i);
    let mut name = unescape(&stem[..end]);
    for p in ["Hyprland-", "gnome-", "uwsm-", "graphical-"] {
        if let Some(n) = name.strip_prefix(p) {
            name = n.to_string();
            break;
        }
    }
    if let Some(i) = name.rfind('-') {
        let tail = &name.as_bytes()[i + 1..];
        if tail.len() >= 6 && hex(tail) || !tail.is_empty() && tail.iter().all(u8::is_ascii_digit) {
            name.truncate(i);
        }
    }
    Some(name)
}

/// systemd writes odd characters of a unit name as \x2d.
pub fn unescape(s: &str) -> String {
    let b = s.as_bytes();
    let (mut out, mut i) = (String::new(), 0);
    while i < b.len() {
        if b[i] == b'\\' && b.len() >= i + 4 && b[i + 1] == b'x' && hex(&b[i + 2..i + 4]) {
            out.push(u8::from_str_radix(&s[i + 2..i + 4], 16).unwrap_or(b'?') as char);
            i += 4;
        } else {
            let c = s[i..].chars().next().unwrap_or('?');
            out.push(c);
            i += c.len_utf8();
        }
    }
    out
}

fn hwmons() -> Vec<String> {
    let mut v: Vec<String> = std::fs::read_dir("/sys/class/hwmon").into_iter().flatten().flatten().map(|e| e.path().to_string_lossy().into_owned()).collect();
    v.sort();
    v
}

/// Sensor files once: the package and the one of each thread.
pub fn sensors(cores: usize) -> (Option<String>, Vec<Option<String>>) {
    for d in hwmons() {
        if !["coretemp", "k10temp", "zenpower"].contains(&read(&format!("{d}/name")).trim()) {
            continue;
        }
        let mut by = HashMap::new();
        for e in std::fs::read_dir(&d).into_iter().flatten().flatten() {
            let f = e.file_name().to_string_lossy().into_owned();
            let Some(n) = f.strip_prefix("temp").and_then(|f| f.strip_suffix("_label")) else { continue };
            if let Some(core) = read(&format!("{d}/{f}")).trim().strip_prefix("Core ") {
                by.insert(core.to_string(), format!("{d}/temp{n}_input"));
            }
        }
        let inside = (0..cores).map(|n| by.get(read(&format!("/sys/devices/system/cpu/cpu{n}/topology/core_id")).trim()).cloned()).collect();
        return (Some(format!("{d}/temp1_input")), inside);
    }
    (None, Vec::new())
}

fn degrees(path: Option<&str>) -> i64 {
    path.and_then(|p| read(p).trim().parse::<i64>().ok()).map_or(0, |v| (v as f64 / 1000.0).round_ties_even() as i64)
}

/// The sensors of this computer that have a plain meaning, and every fan that turns or has turned.
pub struct Cooling { pub temps: Vec<(&'static str, String)>, pub fans: Vec<(String, String, bool)> }

pub fn cooling_files() -> Cooling {
    let mut c = Cooling { temps: Vec::new(), fans: Vec::new() };
    for d in hwmons() {
        let kind = read(&format!("{d}/name"));
        let kind = kind.trim();
        if kind == "nvme" && !c.temps.iter().any(|(k, _)| *k == "ssd") {
            c.temps.push(("ssd", format!("{d}/temp1_input")));
        }
        // The chips that watch a board, and the makers' own drivers. The first sensor is the board itself.
        let board = ["it8", "nct", "w83", "f71", "asus", "thinkpad", "dell_smm", "hp", "applesmc", "cros_ec"].iter().any(|k| kind.starts_with(k));
        if !board {
            continue;
        }
        if !c.temps.iter().any(|(k, _)| *k == "board") && (1..=120).contains(&degrees(Some(&format!("{d}/temp1_input")))) {
            c.temps.push(("board", format!("{d}/temp1_input")));
        }
        for n in 1..=12 {
            let f = format!("{d}/fan{n}_input");
            if std::path::Path::new(&f).exists() {
                let label = read(&format!("{d}/fan{n}_label")).trim().to_string();
                c.fans.push((if label.is_empty() { n.to_string() } else { label }, f, false));
            }
        }
    }
    c
}

pub fn statvfs(at: &str) -> Option<(u64, u64)> {
    let c = std::ffi::CString::new(at).ok()?;
    let mut v: libc::statvfs = unsafe { std::mem::zeroed() };
    (unsafe { libc::statvfs(c.as_ptr(), &mut v) } == 0).then(|| (v.f_blocks * v.f_frsize, v.f_bavail * v.f_frsize))
}

