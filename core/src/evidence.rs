//! What a task that was stopped had already found, in a closed form: one line for each command, with only the numbers and the
//! names this program knows how to read. The text of files, logs, pages and services never leaves this computer, and neither
//! does a name that is not in the closed lists this program carries, be it of a folder, a file, a program, a service or a package: a number
//! goes in its place, and the real one comes back on the screen.
use crate::{standard, hush::cover, util::home};
use serde_json::{Value, json};
use std::collections::BTreeMap;

/// How many rows one command may have, and all of them together. The newest commands come first.
const ROWS: usize = 40;
const ALL: usize = 240;
/// The folders every home has. What is inside them was named by the person.
const SHELVES: [&str; 8] = ["Desktop", "Documents", "Downloads", "Music", "Pictures", "Public", "Templates", "Videos"];
/// The hidden folders that programs make. Any other could have been named by the person.
const TOLD: [&str; 65] = [".android", ".bun", ".cache", ".cargo", ".claude", ".codex", ".conda", ".config", ".docker", ".dotnet", ".gradle", ".local", ".m2", ".mozilla", ".npm", ".nuget", ".nvm", ".ollama", ".pub-cache", ".pyenv", ".rustup", ".steam", ".thunderbird", ".var", ".vscode", ".wine", "share", "state", "Trash", "Steam", "app",
    "chromium", "containers", "fontconfig", "flatpak", "go-build", "google-chrome", "huggingface", "JetBrains", "lutris", "mesa_shader_cache", "mise", "models", "mozilla", "nvidia", "nvim", "packages", "paru", "pip", "pnpm", "ms-playwright", "pypoetry", "registry", "spotify", "thumbnails", "toolchains", "torch", "tracker3", "typescript", "uv", "vscode", "waydroid", "yarn", "yay", "zed"];
/// The programs whose answer is read here. Of any other, only how many lines came back is told.
const KNOWN: [&str; 17] = ["du", "find", "df", "btrfs", "free", "ps", "top", "systemctl", "journalctl", "coredumpctl", "pacman", "checkupdates", "sensors", "uptime", "uname", "docker", "podman"];

/// The other words that may be told: the state of a unit and the reason of a crash.
const STATES: [&str; 5] = ["active", "inactive", "failed", "activating", "deactivating"];
const NOW: [&str; 18] = ["running", "exited", "failed", "dead", "waiting", "listening", "mounted", "mounting", "plugged", "elapsed", "active", "start", "start-pre", "start-post", "stop", "stop-sigterm", "auto-restart", "condition"];
const SIGNALS: [&str; 12] = ["SIGABRT", "SIGBUS", "SIGFPE", "SIGILL", "SIGKILL", "SIGQUIT", "SIGSEGV", "SIGSYS", "SIGTERM", "SIGTRAP", "SIGXCPU", "SIGXFSZ"];

/// The names that stayed here. `name_1` is the first of them.
#[derive(Default)]
pub struct Names(Vec<String>);
impl Names {
    fn hide(&mut self, name: &str) -> String {
        let at = self.0.iter().position(|n| n == name).unwrap_or_else(|| { self.0.push(name.into()); self.0.len() - 1 });
        format!("name_{}", at + 1)
    }
    /// A place on the disk, with the part that the person named left out.
    pub fn place(&mut self, path: &str, home: &str) -> String {
        let p = path.trim().trim_end_matches('/');
        let inside = if p == home || p == "~" { Some("") } else { p.strip_prefix("~/").or_else(|| p.strip_prefix(home).and_then(|r| r.strip_prefix('/'))) };
        let split = |rest: &str, keep: usize| { let parts: Vec<&str> = rest.split('/').collect(); let keep = keep.min(parts.len()); (parts[..keep].join("/"), parts[keep..].join("/")) };
        let (start, known, rest) = match inside {
            Some("") => return "~".into(),
            Some(r) if r.starts_with('.') => { let (a, b) = split(r, r.split('/').take_while(|p| TOLD.contains(p)).count()); ("~/", a, b) }
            Some(r) if SHELVES.contains(&r.split('/').next().unwrap_or("")) => { let (a, b) = split(r, 1); ("~/", a, b) }
            Some(r) => ("~/", String::new(), r.to_string()),
            None if p.is_empty() && path.trim().starts_with('/') => return "/".into(),
            None => match p.strip_prefix('/') {
                Some(r) => {
                    let ends = r.match_indices('/').map(|(i, _)| i).chain([r.len()]);
                    let (a, b) = split(r, ends.take_while(|i| standard::folder(&r[..*i])).count());
                    ("/", a, b)
                }
                None => ("", String::new(), p.to_string()),
            },
        };
        let end = if rest.is_empty() { String::new() } else { self.hide(&rest) };
        cover(&format!("{start}{known}{}{end}", if known.is_empty() || end.is_empty() { "" } else { "/" }))
    }
    /// A program or a package: by its name when everybody knows it.
    fn called(&mut self, w: &str) -> Option<String> {
        let n = title(w)?;
        Some(if standard::name(&n) { n } else { self.hide(&n) })
    }
    /// What systemd runs. Of one that is made for something (`getty@tty1`), what it is for stays.
    fn unit(&mut self, w: &str) -> Option<String> {
        let n = title(w)?;
        if standard::unit(&n) { return Some(n); }
        let (stem, kind) = n.rsplit_once('.')?;
        Some(match stem.split_once('@') {
            Some((of, own)) if !own.is_empty() && standard::unit(&format!("{of}@.{kind}")) => format!("{of}@{}.{kind}", self.hide(own)),
            _ => format!("{}.{kind}", self.hide(stem)),
        })
    }
    /// The answer as the person reads it, with the real names.
    pub fn back(&self, text: &str) -> String {
        let (mut o, mut left) = (String::new(), text);
        while let Some(i) = left.find("name_") {
            let digits = left[i + 5..].bytes().take_while(u8::is_ascii_digit).count();
            let own = left[i + 5..i + 5 + digits].parse::<usize>().ok().and_then(|n| self.0.get(n.checked_sub(1)?));
            o.push_str(&left[..i]);
            match own { Some(n) => o.push_str(n), None => o.push_str(&left[i..i + 5 + digits]) }
            left = &left[i + 5 + digits..];
        }
        o + left
    }
}

/// A number with at most a unit beside it: 12G, 3.4GiB, 1024, 73%.
fn amount(w: &str) -> bool {
    let digits = w.trim_end_matches(|c: char| "KMGTPEkiB%".contains(c));
    w.len() <= 20 && w.len() - digits.len() <= 3 && digits.starts_with(|c: char| c.is_ascii_digit()) && digits.chars().all(|c| c.is_ascii_digit() || c == '.' || c == ',')
}
/// The numbers of a version. What a person wrote after them stays.
fn version(w: &str) -> String { w.chars().take_while(|c| c.is_ascii_digit() || ".:-".contains(*c)).collect::<String>().trim_end_matches(['.', ':', '-']).into() }
/// The name of a program, a service or a package: one short word, without a folder.
fn title(w: &str) -> Option<String> {
    let n = w.rsplit('/').next().unwrap_or("").trim_matches(|c| c == '[' || c == ']' || c == ':');
    (!n.is_empty() && n.len() <= 64 && n.chars().all(|c| c.is_ascii_alphanumeric() || "._-+@".contains(c)) && cover(n) == n).then(|| n.to_string())
}

/// One line of what a program printed, when it is of a form that is known.
fn row(program: &str, line: &str, names: &mut Names, home: &str) -> Option<Value> {
    let w: Vec<&str> = line.split_whitespace().collect();
    match program {
        "du" | "find" => {
            let (size, place) = line.trim().split_once(|c: char| c.is_whitespace())?;
            let place = place.trim();
            (amount(size) && !place.is_empty() && (program == "du" || place.starts_with(['/', '.', '~']))).then(|| json!({ "size": size, "place": names.place(place, home) }))
        }
        "df" => {
            let n = w.len();
            (n >= 6 && w[n - 1].starts_with('/') && w[n - 2].ends_with('%') && w[n - 5..n - 1].iter().all(|x| amount(x))).then(|| json!({ "size": w[n - 5], "used": w[n - 4], "free": w[n - 3], "full": w[n - 2], "place": names.place(w[n - 1], home) }))
        }
        "btrfs" => {
            let (what, rest) = line.trim().split_once(':')?;
            let size = rest.split_whitespace().next()?;
            (["Device size", "Device allocated", "Device unallocated", "Used", "Free (estimated)"].contains(&what) && amount(size)).then(|| json!({ "what": what, "size": size }))
        }
        "free" => {
            let what = match *w.first()? { "Mem:" => "memory", "Swap:" => "swap", _ => return None };
            (w.len() >= 4 && w[1..].iter().all(|x| amount(x))).then(|| json!({ "what": what, "total": w[1], "used": w[2], "free": w[3], "available": w.get(6) }))
        }
        "systemctl" => {
            let w = if w.first().is_some_and(|x| !x.contains('.')) { &w[1..] } else { &w[..] };
            let (unit, kind) = (w.first()?, w.first()?.rsplit('.').next()?);
            (w.len() >= 4 && ["service", "timer", "socket", "mount", "target", "slice", "scope", "path"].contains(&kind) && STATES.contains(&w[2])).then(|| names.unit(unit).map(|u| json!({ "unit": u, "state": w[2], "now": NOW.iter().find(|n| **n == w[3]) })))?
        }
        "coredumpctl" => {
            let day = w.iter().find(|x| x.len() == 10 && x.bytes().enumerate().all(|(i, b)| if i == 4 || i == 7 { b == b'-' } else { b.is_ascii_digit() }))?;
            let at = w.iter().position(|x| SIGNALS.contains(x))?;
            let program = names.called(w[at..].iter().find(|x| x.starts_with('/'))?)?;
            Some(json!({ "day": day, "program": program, "signal": w[at] }))
        }
        "pacman" | "checkupdates" => {
            let is = |v: &str| v.len() <= 48 && v.contains('-') && v.starts_with(|c: char| c.is_ascii_alphanumeric()) && v.contains(|c: char| c.is_ascii_digit()) && v.chars().all(|c| c.is_ascii_alphanumeric() || ".-+_:~".contains(c));
            match w[..] {
                [n, v] if is(v) => Some(json!({ "package": names.called(n)?, "version": version(v) })),
                [n, v, "->", to] if is(v) && is(to) => Some(json!({ "package": names.called(n)?, "version": version(v), "newer": version(to) })),
                _ => None,
            }
        }
        "sensors" => {
            let (_, rest) = line.split_once(':')?;
            let heat = rest.split_whitespace().next()?.strip_suffix("°C")?.trim_start_matches('+');
            heat.parse::<f32>().ok().map(|h| json!({ "celsius": h }))
        }
        "uptime" => {
            let load: Vec<&str> = line.split_once("load average:")?.1.split(", ").map(str::trim).collect();
            (load.len() == 3 && load.iter().all(|x| amount(x))).then(|| json!({ "load": load }))
        }
        "uname" => w.iter().find(|x| x.len() <= 48 && x.starts_with(|c: char| c.is_ascii_digit()) && x.matches('.').count() >= 2).map(|x| json!({ "kernel": version(x) })),
        "docker" | "podman" => {
            let (what, rest) = ["Images", "Containers", "Local Volumes", "Build Cache"].iter().find_map(|k| Some((*k, line.trim().strip_prefix(k)?)))?;
            let w: Vec<&str> = rest.split_whitespace().collect();
            (w.len() >= 4 && w[..4].iter().all(|x| amount(x))).then(|| json!({ "what": what, "size": w[2], "can go": w[3] }))
        }
        _ => None,
    }
}
/// The table of processes: the name of each program and its numbers. What it was called with is left out.
fn processes(said: &str, names: &mut Names) -> Vec<Value> {
    let mut heads: Vec<&str> = Vec::new();
    said.lines().filter_map(|l| {
        let w: Vec<&str> = l.split_whitespace().collect();
        let is = |x: &&str| ["COMMAND", "COMM", "CMD"].contains(x);
        if heads.is_empty() { if w.iter().any(is) && w.iter().any(|x| ["%CPU", "%MEM", "RSS", "RES"].contains(x)) { heads = w; } return None; }
        let name = heads.iter().position(is)?;
        // With the name in the middle, one that has spaces would move the numbers.
        if w.len() < heads.len() || name + 1 < heads.len() && w.len() != heads.len() { return None; }
        let get = |h: &str| heads.iter().position(|x| *x == h).and_then(|i| w.get(i)).filter(|x| amount(x));
        // What is in brackets is a part of the kernel, and many of them have the name of a disk or of a network card.
        let program = if w[name].starts_with('[') { "a part of the kernel".into() } else { names.called(w[name])? };
        Some(json!({ "program": program, "cpu %": get("%CPU"), "memory %": get("%MEM"), "memory": get("RSS").or(get("RES")) }))
    }).collect()
}
/// How many lines each program wrote in the journal. What the lines say stays here.
fn voices(said: &str, names: &mut Names) -> Vec<Value> {
    let mut count: BTreeMap<String, usize> = BTreeMap::new();
    for l in said.lines() {
        let w: Vec<&str> = l.split_whitespace().take(5).collect();
        let at = if w.get(2).is_some_and(|t| t.matches(':').count() == 2) { 4 } else if w.first().is_some_and(|t| t.contains('T') && t.matches(':').count() >= 2) { 2 } else { continue };
        if let Some(n) = w.get(at).filter(|n| n.ends_with(':')).and_then(|n| title(n.split(['[', ':']).next()?)) { *count.entry(n).or_default() += 1; }
    }
    let mut all: Vec<(String, usize)> = count.into_iter().collect();
    all.sort_by(|a, b| b.1.cmp(&a.1).then(a.0.cmp(&b.0)));
    all.into_iter().take(ROWS).filter_map(|(n, c)| Some(json!({ "program": names.called(&n)?, "lines": c }))).collect()
}

/// What was looked at with a tool that is not read here, in one word of a short list.
fn sort(did: &str) -> &'static str {
    match did.split(' ').next().unwrap_or("") {
        "WebSearch" | "WebFetch" => "web",
        "Read" | "Grep" | "Glob" | "Edit" | "Write" => "files",
        t if t.starts_with("mcp__") => "service",
        _ => crate::repair::kind_of(did),
    }
}
/// The evidence of each thing that was done, from the newest. The names that stay go to `names`.
pub fn of(steps: &[(String, String)], names: &mut Names) -> String {
    let (home, mut left, mut o) = (home(), ALL, Vec::new());
    for (did, said) in steps.iter().rev() {
        let tool = ["Read ", "Grep ", "Glob ", "WebSearch ", "WebFetch ", "Edit ", "Write ", "mcp__"].iter().any(|t| did.starts_with(t));
        let words: Vec<&str> = did.split(|c: char| !c.is_ascii_alphanumeric() && c != '-' && c != '_').collect();
        let lines = said.lines().filter(|l| !l.trim().is_empty()).count();
        let (mut told, mut rows) = (0, serde_json::Map::new());
        for p in KNOWN.iter().filter(|p| !tool && words.contains(p)) {
            let most = ROWS.min(left);
            let got: Vec<Value> = match *p {
                "ps" | "top" => processes(said, names).into_iter().take(most).collect(),
                "journalctl" => voices(said, names).into_iter().take(most).collect(),
                _ => said.lines().filter_map(|l| row(p, l, names, &home)).take(most).collect(),
            };
            if got.is_empty() { continue; }
            left -= got.len();
            told += if *p == "journalctl" { 0 } else { got.len() };
            rows.insert((*p).into(), got.into());
        }
        let mut one = json!({ "looked at": sort(did), "lines": lines, "lines not told": lines.saturating_sub(told) });
        if !rows.is_empty() {
            // Without a letter beside it, du counts in KiB and find in bytes.
            if rows.contains_key("du") { one["size without a letter"] = if words.iter().any(|w| *w == "-b" || *w == "--bytes" || w.starts_with('-') && !w.starts_with("--") && w.contains('b')) { "bytes" } else { "KiB" }.into(); }
            one["found"] = Value::Object(rows);
        }
        o.push(one.to_string());
    }
    o.reverse();
    o.join("\n")
}

#[cfg(test)]
mod tests {
    use super::*;

    fn one(did: &str, said: &str) -> (Value, Names) {
        let mut n = Names::default();
        let t = of(&[(did.into(), said.into())], &mut n);
        (serde_json::from_str(&t).unwrap(), n)
    }

    #[test]
    fn the_text_of_a_file_or_of_a_log_stays() {
        let secret = "Dear Ana, the meeting with the lawyer is on Monday";
        for did in ["cat ~/letter.txt", "/usr/bin/bash -lc \"sed -n 1,20p notes.md\"", "Read {\"file_path\":\"/home/ana/letter.txt\"}", "Grep {\"pattern\":\"lawyer\"}", "WebFetch {\"url\":\"https://bank.example/ana\"}", "mcp__mail__search {\"q\":\"lawyer\"}", "journalctl -b -p err", "systemctl status ana.service", "du -sh x; cat ~/letter.txt", "ps aux", "docker ps", "python3 x.py"] {
            let mut names = Names::default();
            let t = of(&[(did.into(), format!("{secret}\npassword: 1234\n{secret}"))], &mut names);
            for w in ["Ana", "ana", "lawyer", "letter", "1234", "bank", "notes", "Monday"] { assert!(!t.contains(w), "{did}: {t}"); }
            assert!(names.0.is_empty() && t.contains("\"lines\":3") && t.contains("\"lines not told\":3"), "{did}: {t}");
        }
    }
    #[test]
    fn sizes_go_and_the_names_of_the_person_stay() {
        let h = home();
        let (v, names) = one("du -xh --max-depth=2 ~ | sort -rh | head; df -h /", &format!("41G\t{h}/.cache/huggingface/hub/models--x\n12G\t{h}/Downloads/divorce papers\n9,1G\t{h}/Client Smith/contract\n3G\t/var/lib/docker/overlay2/abc\n120G\t{h}\n2G\tsmith\nFilesystem Size Used Avail Use% Mounted on\n/dev/nvme0n1p5 1022G 876G 123G 88% /\n/dev/sda1 1T 1G 999G 1% /run/media/ana/Secret"));
        let t = v.to_string();
        for w in ["divorce", "Smith", "smith", "contract", "Secret", "models--x", "abc", h.as_str()] { assert!(!t.contains(w), "{w}: {t}"); }
        let du: Vec<(&str, &str)> = v["found"]["du"].as_array().unwrap().iter().map(|r| (r["size"].as_str().unwrap(), r["place"].as_str().unwrap())).collect();
        assert_eq!(du, [("41G", "~/.cache/huggingface/name_1"), ("12G", "~/Downloads/name_2"), ("9,1G", "~/name_3"), ("3G", "/var/lib/docker/overlay2/name_4"), ("120G", "~"), ("2G", "name_5")]);
        assert_eq!(v["found"]["df"][0], json!({ "size": "1022G", "used": "876G", "free": "123G", "full": "88%", "place": "/" }));
        assert_eq!(v["found"]["df"][1]["place"], "/run/media/name_6");
        let mut n = Names::default();
        for (p, want) in [("/h/.cache/uv/x", "~/.cache/uv/name_1"), ("/h/.cache/client-x/a", "~/.cache/name_2"), ("/h/.diary", "~/name_3"), ("/h/.local/share/Steam", "~/.local/share/Steam"), ("/etc/ana-app/x", "/etc/name_4"), ("/var/www/ana.example", "/var/www/name_5"), ("/", "/"), ("/var/lib/ana-app", "/var/lib/name_6"), ("/usr/share/fonts/Ana Sans", "/usr/share/fonts/name_7"), ("/opt/ana/app", "/opt/name_8"), ("/run/user/1000/ana", "/run/user/name_9"), ("/run/media/ana/Box", "/run/media/name_10"), ("/home/ana", "/home/name_11"), ("/ana", "/name_11"), ("/usr/lib/systemd/system", "/usr/lib/systemd/system")] { assert_eq!(n.place(p, "/h"), want); }
        assert_eq!(names.back("In ~/Downloads/name_2 there are 12G, in ~/name_3 9,1G, and name_99 is none"), "In ~/Downloads/divorce papers there are 12G, in ~/Client Smith/contract 9,1G, and name_99 is none");
    }
    #[test]
    fn a_process_goes_without_what_it_was_called_with() {
        let (v, _) = one("ps aux --sort=-%mem | head", "USER PID %CPU %MEM VSZ RSS TTY STAT START TIME COMMAND\nana 10 3.0 12.5 99 2048 ? Sl 10:00 0:10 /usr/lib/chromium/chromium --token=abc /home/ana/x\nroot 2 0.0 0.0 0 0 ? S 10:00 0:00 [kthreadd]");
        assert_eq!(v["found"]["ps"], json!([{ "program": "chromium", "cpu %": "3.0", "memory %": "12.5", "memory": "2048" }, { "program": "a part of the kernel", "cpu %": "0.0", "memory %": "0.0", "memory": "0" }]));
        assert!(!v.to_string().contains("abc") && !v.to_string().contains("ana"));
    }
    #[test]
    fn what_this_computer_says_of_itself_is_read() {
        let (v, _) = one("systemctl --user --failed", "  UNIT LOAD ACTIVE SUB DESCRIPTION\n● backup.service loaded failed failed Backup of the letters of Ana\n1 loaded units listed.");
        assert_eq!(v["found"]["systemctl"], json!([{ "unit": "name_1.service", "state": "failed", "now": "failed" }]));
        let (v, _) = one("journalctl -b -p warning", "Jan 02 05:12:33 box kernel: usb 1-2: reset\nJan 02 05:12:34 box kernel: again\nJan 02 05:12:35 box waybar[22]: cannot open /home/ana/x");
        assert_eq!(v["found"]["journalctl"], json!([{ "program": "kernel", "lines": 2 }, { "program": "waybar", "lines": 1 }]));
        let (v, _) = one("coredumpctl list", "TIME PID UID GID SIG COREFILE EXE SIZE\nFri 2027-01-01 10:11:12 -03 99 1000 1000 SIGSEGV present /usr/bin/folio 1.2M");
        assert_eq!(v["found"]["coredumpctl"], json!([{ "day": "2027-01-01", "program": "folio", "signal": "SIGSEGV" }]));
        let (v, _) = one("pacman -Q linux mesa; free -h; uptime; docker system df", "linux 7.3.11-2\nmesa 1:26.3.1-1\nMem: 31Gi 20Gi 3.0Gi 1Gi 11Gi 10Gi\n 05:00:00 up 1 day, 2 users, load average: 1.20, 0.90, 0.50\nLocal Volumes 428 20 72GB 65GB (90%)");
        assert_eq!(v["found"]["pacman"], json!([{ "package": "linux", "version": "7.3.11-2" }, { "package": "mesa", "version": "1:26.3.1-1" }]));
        assert_eq!((&v["found"]["free"][0]["used"], &v["found"]["uptime"][0]["load"][0], &v["found"]["docker"][0]["can go"]), (&json!("20Gi"), &json!("1.20"), &json!("65GB")));
        assert_eq!(v["lines not told"], 0);
    }
    #[test]
    fn a_name_that_is_not_in_the_lists_stays() {
        let said = [
            ("systemctl list-units", "ana-bank-sync.service loaded active running Ana\n● user@1000.service loaded active running x\nsyncthing@ana.service loaded failed anabroke x\ndocker.service loaded active running x\nana@ana.timer loaded active waiting x\nrun-media-ana-Box.mount loaded active mounted x"),
            ("ps -eo comm,%cpu,rss | head", "COMMAND %CPU RSS\nana-miner 90.0 1000\n[ana/0] 1.0 0\nfirefox 3.0 2000"),
            ("top -b -n1", "PID USER RES %CPU %MEM COMMAND\n1 ana 10 1.0 2.0 acme-ana\n2 ana 10 1.0 2.0 systemd"),
            ("journalctl -b", "Jan 02 05:12:33 ana-pc ana-app[2]: hello\n2027-01-02T05:12:33+00:00 ana-pc sshd[4]: Accepted for ana"),
            ("coredumpctl list", "Fri 2027-01-01 10:11:12 -03 99 1000 1000 SIGSEGV present /home/ana/ana-tool 1.2M\nFri 2027-01-01 10:11:12 -03 99 1000 1000 SIGANA present /usr/bin/folio 1.2M"),
            ("pacman -Qm", "ana-internal 1.2.ana-1\nlinux 7.3.11.ana-2"),
            ("checkupdates", "ana-internal 1.0-1 -> 1.1-1\nmesa 1:26.3.1-1 -> 1:26.3.2-1"),
            ("uname -a", "Linux ana-pc 7.3.11-2-ana #1 SMP"),
            ("df -h", "/dev/mapper/ana 1T 1G 999G 1% /srv/ana\nana:/export 1T 1G 999G 1% /mnt/ana"),
            ("du -sh /var/lib/* /opt/*", "1G\t/var/lib/ana\n2G\t/opt/ana\n3G\t/var/lib/docker/volumes/ana_db"),
            ("find /etc -size +1M -printf '%s %p\\n'", "100 /etc/ana/keys\n200 /etc/systemd/system/ana.service"),
        ];
        for (did, out) in said {
            let (v, names) = one(did, out);
            let t = v.to_string();
            assert!(!t.contains("ana") && !t.contains("acme") && !t.contains("1000.service"), "{did}: {t}");
            assert!(v["found"].is_object() && (did == "uname -a" || !names.0.is_empty()), "{did}: {t}");
        }
        let (v, names) = one(said[0].0, said[0].1);
        let units: Vec<&str> = v["found"]["systemctl"].as_array().unwrap().iter().map(|u| u["unit"].as_str().unwrap()).collect();
        assert_eq!(units, ["name_1.service", "user@name_2.service", "syncthing@name_3.service", "docker.service", "name_4.timer", "name_5.mount"]);
        assert!(v["found"]["systemctl"][2]["now"].is_null());
        assert_eq!(names.back("name_1.service stopped, user@name_2.service did not"), "ana-bank-sync.service stopped, user@1000.service did not");
        assert_eq!(one(said[5].0, said[5].1).0["found"]["pacman"], json!([{ "package": "name_1", "version": "1.2" }, { "package": "linux", "version": "7.3.11" }]));
        assert_eq!(one(said[7].0, said[7].1).0["found"]["uname"][0]["kernel"], "7.3.11-2");
    }
    #[test]
    fn a_long_list_has_an_end() {
        let many = (0..500).map(|i| format!("{i}M\t/var/x{i}\n")).collect::<String>();
        let (v, _) = one("du -m /var", &many);
        assert_eq!((v["found"]["du"].as_array().unwrap().len(), &v["lines"], &v["lines not told"]), (ROWS, &json!(500), &json!(460)));
        let all: Vec<(String, String)> = (0..20).map(|_| ("du -m /var".into(), many.clone())).collect();
        assert_eq!(of(&all, &mut Names::default()).matches("\"place\"").count(), ALL);
    }
}
