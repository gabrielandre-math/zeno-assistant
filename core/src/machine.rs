// The graphics cards of this computer, read without root and without waking one that is asleep.
use crate::util::read;
use std::path::Path;

/// Where the files of the system are; the tests give a computer of their own.
fn at(path: &str) -> String {
    std::env::var("BOSUN_ROOT").unwrap_or_default() + path
}
pub fn library(name: &str) -> String {
    if at("").is_empty() { name.into() } else { at("/lib/") + name }
}
fn line(path: &str) -> String {
    read(path).trim().to_string()
}
fn number(path: &str) -> u64 {
    line(path).parse().unwrap_or(0)
}
fn names(dir: &str) -> Vec<String> {
    let mut all: Vec<String> = std::fs::read_dir(dir).into_iter().flatten().flatten().map(|e| e.file_name().to_string_lossy().into_owned()).collect();
    all.sort();
    all
}
fn last(link: &str) -> String {
    std::fs::canonicalize(link).ok().and_then(|p| Some(p.file_name()?.to_string_lossy().into_owned())).unwrap_or_default()
}

#[derive(Default)]
struct Card { at: String, id: String, maker: &'static str, kind: &'static str, name: String, memory: u64, slot: String, node: String, plugged: usize, inner: usize, first: bool, asleep: bool, main: bool }

/// What the list of devices calls it: the name in brackets when there is one.
fn known(vendor: &str, device: &str) -> String {
    let all = read(&at("/usr/share/hwdata/pci.ids"));
    let mut ours = false;
    for l in all.lines() {
        if !l.starts_with(['\t', '#']) {
            if ours {
                break;
            }
            ours = l.starts_with(vendor);
        } else if ours && let Some(n) = l.strip_prefix('\t').filter(|l| !l.starts_with('\t')).and_then(|l| l.strip_prefix(device)) {
            let n = n.trim();
            return n.rsplit_once('[').and_then(|(_, n)| n.strip_suffix(']')).unwrap_or(n).into();
        }
    }
    String::new()
}

fn cards() -> Vec<Card> {
    let drm = at("/sys/class/drm");
    let all = names(&drm);
    let mut cards: Vec<Card> = Vec::new();
    for n in all.iter().filter(|n| n.strip_prefix("card").is_some_and(|d| !d.is_empty() && d.bytes().all(|c| c.is_ascii_digit()))) {
        let dev = format!("{drm}/{n}/device");
        let hex = |f: &str| line(&format!("{dev}/{f}")).trim_start_matches("0x").to_lowercase();
        let (vendor, id, slot) = (hex("vendor"), hex("device"), last(&dev));
        let mut c = Card { at: n.clone(), slot, first: line(&format!("{dev}/boot_vga")) == "1", asleep: line(&format!("{dev}/power/runtime_status")) == "suspended", ..Card::default() };
        c.node = all.iter().filter(|r| r.starts_with("renderD")).find(|r| last(&format!("{drm}/{r}/device")) == c.slot).map(|r| at("/dev/dri/") + r).unwrap_or_default();
        for o in all.iter().filter(|o| o.starts_with(&format!("{n}-")) && line(&format!("{drm}/{o}/status")) == "connected") {
            c.plugged += 1;
            c.inner += ["eDP", "LVDS", "DSI"].iter().any(|k| o[n.len() + 1..].starts_with(k)) as usize;
        }
        (c.maker, c.kind) = match vendor.as_str() {
            "10de" => ("NVIDIA", "dedicated"),
            // Only what is on a board of its own sleeps or has a limit of power; its table of measures is of the first family.
            "1002" => ("AMD", if c.asleep || own_board(&dev) { "dedicated" } else { "integrated" }),
            "8086" => ("Intel", if c.slot == "0000:00:02.0" { "integrated" } else { "dedicated" }),
            _ => ("", "virtual"),
        };
        if c.maker == "AMD" && c.kind == "dedicated" && !c.asleep {
            c.memory = number(&format!("{dev}/mem_info_vram_total")) >> 20;
        }
        if !c.maker.is_empty() {
            let n = known(&vendor, &id);
            c.name = if n.is_empty() { c.maker.into() } else if n.starts_with(c.maker) { n } else { format!("{} {n}", c.maker) };
        }
        c.id = id;
        cards.push(c);
    }
    // The same choice Hyprland makes: the one asked for, the one with the laptop's own screen, the one the computer started on.
    let asked = std::env::var("AQ_DRM_DEVICES").unwrap_or_default();
    let asked = asked.split(':').filter(|s| !s.is_empty()).find_map(|p| cards.iter().position(|c| c.at == last(&at(p))));
    let most = |f: fn(&Card) -> usize| cards.iter().enumerate().filter(|(_, c)| f(c) > 0).max_by_key(|(i, c)| (f(c), std::cmp::Reverse(*i))).map(|(i, _)| i);
    let main = asked.or_else(|| most(|c| c.inner)).or_else(|| most(|c| c.first as usize)).or_else(|| most(|c| c.plugged)).unwrap_or(0);
    if let Some(c) = cards.get_mut(main) {
        c.main = true;
    }
    cards
}
fn own_board(dev: &str) -> bool {
    match std::fs::read(format!("{dev}/gpu_metrics")).ok().and_then(|b| b.get(2).copied()) {
        Some(family) => family == 1,
        None => names(&format!("{dev}/hwmon")).iter().any(|h| Path::new(&format!("{dev}/hwmon/{h}/power1_cap")).exists()),
    }
}

/// The readings of a card that tells them in files, as amdgpu does. Intel keeps its own behind root.
pub struct Meter { name: String, dev: String, sensors: String, shares: bool }

impl Meter {
    pub fn find() -> Option<Meter> {
        let c = cards().into_iter().find(|c| c.main && c.maker == "AMD" && !c.asleep)?;
        let dev = format!("{}/{}/device", at("/sys/class/drm"), c.at);
        let sensors = names(&format!("{dev}/hwmon")).first().map(|h| format!("{dev}/hwmon/{h}")).unwrap_or_default();
        Path::new(&format!("{dev}/gpu_busy_percent")).exists().then_some(Meter { name: c.name, dev, sensors, shares: c.kind == "integrated" })
    }
    pub fn read(&self) -> crate::nvml::Card {
        let of = |f: &str| number(&format!("{}/{f}", self.dev)) as f64;
        let feel = |f: &str| number(&format!("{}/{f}", self.sensors)) as f64;
        // An integrated card has little of its own and takes the rest from the computer's memory.
        let memory = |f: &str| ((of(&format!("mem_info_vram_{f}")) + if self.shares { of(&format!("mem_info_gtt_{f}")) } else { 0.0 }) / 1048576.0).round();
        let power = feel("power1_average").max(feel("power1_input"));
        crate::nvml::Card { name: self.name.clone(), usage: of("gpu_busy_percent"), temp: (feel("temp1_input") / 1000.0).round(), used: memory("used"), total: memory("total"), power: (power / 10000.0).round() / 100.0, clock: (feel("freq1_input") / 1e6).round(), fan: (feel("pwm1") / 2.55).round() }
    }
}

