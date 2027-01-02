//! What an agent has running under it: the commands that walk through the disk have a time, and nothing of them is left behind.
//! And what it had already found, for when the time of the whole task is over.
use crate::{hush::cover, util::read};
use serde_json::Value;
use std::collections::{HashMap, HashSet};
use std::os::unix::fs::FileTypeExt;
use std::path::Path;

/// How long one command may walk through folders. What it printed until then goes on to whoever reads it.
const WALK: u64 = 75;

struct One { pid: i32, parent: i32, name: String, age: u64 }

fn all() -> Vec<One> {
    let up = read("/proc/uptime").split(' ').next().and_then(|s| s.parse::<f64>().ok()).unwrap_or(0.0);
    let beat = (unsafe { libc::sysconf(libc::_SC_CLK_TCK) } as f64).max(1.0);
    std::fs::read_dir("/proc").into_iter().flatten().flatten().filter_map(|e| {
        let pid = e.file_name().to_str()?.parse().ok()?;
        let s = read(&format!("/proc/{pid}/stat"));
        let (open, close) = (s.find('(')?, s.rfind(')')?);
        let f: Vec<&str> = s[close + 2..].split(' ').collect();
        Some(One { pid, parent: f.get(1)?.parse().ok()?, name: s[open + 1..close].into(), age: (up - f.get(19)?.parse::<f64>().ok()? / beat).max(0.0) as u64 })
    }).collect()
}
fn under(top: i32) -> Vec<One> {
    let mut left = all();
    let (mut edge, mut got) = (HashSet::from([top]), Vec::new());
    while !edge.is_empty() {
        let (mine, rest): (Vec<One>, Vec<One>) = left.into_iter().partition(|p| edge.contains(&p.parent));
        edge = mine.iter().map(|p| p.pid).collect();
        got.extend(mine);
        left = rest;
    }
    got
}
/// Whether it only walks through folders and reads. One that deletes or runs something on what it finds is left to end by itself.
fn walks(p: &One) -> bool {
    let line = read(&format!("/proc/{}/cmdline", p.pid));
    let words: Vec<&str> = line.split('\0').skip(1).collect();
    let fed = || std::fs::metadata(format!("/proc/{}/fd/0", p.pid)).is_ok_and(|m| m.file_type().is_fifo());
    match p.name.as_str() {
        "du" | "ncdu" | "dust" | "tree" => true,
        "find" | "bfs" => !words.iter().any(|w| ["-delete", "-exec", "-execdir", "-ok", "-okdir"].contains(w)),
        "fd" | "fdfind" => !words.iter().any(|w| ["-x", "-X", "--exec", "--exec-batch"].contains(w)),
        "grep" => words.iter().any(|w| *w == "--recursive" || w.starts_with('-') && !w.starts_with("--") && w.contains(['r', 'R'])),
        "rg" | "ag" => !fed(),
        _ => endless(&p.name, &words),
    }
}
/// Whether it shows something that goes on for ever, and so never comes back to whoever asked.
fn endless(name: &str, words: &[&str]) -> bool {
    let short = |c: char| words.iter().any(|w| w.starts_with('-') && !w.starts_with("--") && w.contains(c));
    let long = |l: &str| words.iter().any(|w| w.starts_with(l));
    match name {
        "tail" => short('f') || short('F') || long("--follow") || long("--retry"),
        "journalctl" => short('f') || long("--follow"),
        "dmesg" => short('w') || short('W') || long("--follow"),
        "top" | "iotop" | "nethogs" => !short('n'),
        "ping" => !short('c'),
        "watch" | "htop" | "btop" | "nvtop" | "less" | "more" | "udevadm" | "inotifywait" | "dbus-monitor" => name != "udevadm" || words.contains(&"monitor"),
        "vmstat" | "iostat" | "pidstat" | "mpstat" => words.iter().filter(|w| w.parse::<u32>().is_ok()).count() == 1,
        _ => false,
    }
}
/// Whether a command of the agent is running under `top`.
pub fn busy(top: u32) -> bool { under(top as i32).iter().any(|p| ["bash", "sh", "zsh", "fish"].contains(&p.name.as_str())) }
/// Ends the walks under `top` that took longer than they may, or all of them when the task is over.
pub fn rein(top: u32, over: bool) -> usize {
    let long: Vec<One> = under(top as i32).into_iter().filter(|p| (over || p.age >= WALK) && walks(p)).collect();
    for p in &long { unsafe { libc::kill(p.pid, libc::SIGTERM); } }
    long.len()
}

/// Each thing an agent did, from its log: the command (or the tool and what it was given) and what came back.
fn steps(log: &str) -> Vec<(String, String)> {
    let (mut did, mut at): (Vec<(String, String)>, HashMap<String, usize>) = (Vec::new(), HashMap::new());
    let plain = |v: &Value| v.as_str().map(String::from).unwrap_or_else(|| v.as_array().into_iter().flatten().filter_map(|p| p["text"].as_str()).collect::<Vec<_>>().join("\n"));
    for e in log.lines().filter_map(|l| serde_json::from_str::<Value>(l).ok()) {
        if e["type"] == "item.completed" && let Some(c) = e["item"]["command"].as_str() { did.push((c.into(), plain(&e["item"]["aggregated_output"]))); }
        for c in e["message"]["content"].as_array().into_iter().flatten() {
            match c["type"].as_str().unwrap_or("") {
                "tool_use" if c["name"] != "StructuredOutput" => {
                    at.insert(c["id"].as_str().unwrap_or("").into(), did.len());
                    did.push((c["input"]["command"].as_str().map_or_else(|| format!("{} {}", c["name"].as_str().unwrap_or(""), c["input"]), String::from), String::new()));
                }
                "tool_result" => if let Some(i) = at.get(c["tool_use_id"].as_str().unwrap_or("")) { did[*i].1 = plain(&c["content"]); },
                _ => {}
            }
        }
    }
    did
}
/// The newest of what was found, up to `most` letters, with the secrets covered.
pub fn found(log: &Path, most: usize) -> String {
    let (mut o, mut left) = (Vec::new(), most);
    for (did, said) in steps(&read(&log.to_string_lossy())).iter().rev() {
        let one = format!("$ {}\n{}", crate::assistant::cut(&cover(did), 700), if said.trim().is_empty() { "(nothing came back)".into() } else { crate::assistant::cut(&cover(said), 9000) });
        let n = one.chars().count();
        if n > left { break; }
        left -= n;
        o.push(one);
    }
    o.reverse();
    o.join("\n\n")
}
/// Whether all it did until now was to look. Any doubt counts as a no.
pub fn only_looked(log: &Path) -> bool {
    const ACTS: [&str; 40] = ["rm", "mv", "cp", "ln", "dd", "tee", "install", "remove", "uninstall", "prune", "chmod", "chown", "truncate", "kill", "pkill", "killall", "sudo", "pkexec", "pacman", "yay", "paru", "omarchy", "gio", "git", "make", "cargo", "npm", "pnpm", "pip", "curl", "wget", "set", "start", "stop", "restart", "enable", "disable", "delete", "exec", "python3"];
    steps(&read(&log.to_string_lossy())).iter().all(|(did, _)| {
        if ["Read ", "Grep ", "Glob ", "WebSearch ", "WebFetch "].iter().any(|t| did.starts_with(t) && did.ends_with('}')) { return true; }
        let words: Vec<&str> = did.split(|c: char| !c.is_ascii_alphanumeric() && c != '_').collect();
        crate::repair::kind_of(did) != "look" && !words.iter().any(|w| ACTS.contains(w)) && !did.contains("sed -i")
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::process::{Command, Stdio};

    fn log(tag: &str, text: &str) -> std::path::PathBuf {
        let p = std::env::temp_dir().join(format!("zeno-correndo-{tag}-{}", std::process::id()));
        std::fs::write(&p, text).unwrap();
        p
    }
    const ONE: &str = r#"{"type":"assistant","message":{"content":[{"type":"tool_use","id":"a","name":"Bash","input":{"command":"du -xh /home | sort -rh"}}]}}
{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"a","content":"40G /home/x"}]}}
{"type":"assistant","message":{"content":[{"type":"tool_use","id":"b","name":"Bash","input":{"command":"find / -size +1G"}}]}}"#;

    #[test]
    fn what_was_found_is_kept_with_what_found_it() {
        let p = log("found", ONE);
        assert_eq!(found(&p, 9000), "$ du -xh /home | sort -rh\n40G /home/x\n\n$ find / -size +1G\n(nothing came back)");
        // When it does not all fit, the newest stays.
        assert_eq!(found(&p, 50), "$ find / -size +1G\n(nothing came back)");
        let _ = std::fs::write(&p, r#"{"type":"item.completed","item":{"type":"command_execution","command":"df -h","aggregated_output":"90%"}}"#);
        assert_eq!(found(&p, 9000), "$ df -h\n90%");
        let _ = std::fs::remove_file(&p);
    }
    #[test]
    fn what_was_found_leaves_without_its_secrets() {
        let p = log("covered", r#"{"type":"item.completed","item":{"type":"command_execution","command":"curl -u me:pass https://x.y; cat .env","aggregated_output":"API_KEY=abc123\nPORT=80"}}"#);
        assert_eq!(found(&p, 9000), "$ curl -u [hidden] https://x.y; cat .env\nAPI_KEY=[hidden]\nPORT=80");
        let _ = std::fs::remove_file(&p);
    }
    #[test]
    fn only_what_surely_just_looked_can_be_cut() {
        let with = |c: &str| { let p = log("looked", &format!("{ONE}\n{}", serde_json::json!({ "message": { "content": [{ "type": "tool_use", "id": "c", "name": "Bash", "input": { "command": c } }] } }))); let r = only_looked(&p); let _ = std::fs::remove_file(&p); r };
        for c in ["journalctl -b -p 3", "docker system df -v | head -80; df -h", "for d in bin obj; do find ~/x -type d -name $d -printf '%s'; done"] { assert!(with(c), "{c}"); }
        for c in ["ls; rm -r old", "omarchy pkg add gimp", "find . -name x -delete", "./build.sh", "cat a | sudo tee b", "systemctl --user restart x; ls"] { assert!(!with(c), "{c}"); }
        let p = log("wrote", r#"{"message":{"content":[{"type":"tool_use","id":"c","name":"Edit","input":{"file_path":"/a"}}]}}"#);
        assert!(!only_looked(&p));
        let _ = std::fs::remove_file(&p);
    }
    #[test]
    fn what_never_ends_is_known() {
        for c in ["tail -f /var/log/x", "tail -n 5 -F x", "journalctl -fu sshd", "journalctl --user --follow", "top", "ping archlinux.org", "watch free", "vmstat 1", "udevadm monitor"] { let w: Vec<&str> = c.split(' ').collect(); assert!(endless(w[0], &w[1..]), "{c}"); }
        for c in ["tail -n 50 x", "journalctl -b -p 3", "top -b -n1", "ping -c 3 archlinux.org", "vmstat 1 5", "udevadm info x", "pacman -Syu", "make", "ffmpeg -i a b", "cargo build"] { let w: Vec<&str> = c.split(' ').collect(); assert!(!endless(w[0], &w[1..]), "{c}"); }
    }
    #[test]
    fn a_walk_ends_and_the_rest_goes_on() {
        // A pipe nobody reads keeps them from ending by themselves.
        let mut sh = Command::new("sh").args(["-c", "find /proc /sys /usr -printf '%p %p %p\\n' | { sleep 30; cat; } & find /usr -exec sleep 30 ';' & sleep 30 | grep -r x - & wait"]).stdout(Stdio::null()).stderr(Stdio::null()).spawn().unwrap();
        std::thread::sleep(std::time::Duration::from_millis(600));
        let names = || { let mut n: Vec<String> = under(sh.id() as i32).into_iter().map(|p| p.name).collect(); n.sort(); n };
        let was = names();
        assert_eq!(rein(sh.id(), false), 0);
        assert_eq!(rein(sh.id(), true), 2, "{was:?}");
        std::thread::sleep(std::time::Duration::from_millis(300));
        let left = names();
        assert!(left.iter().filter(|n| *n == "find").count() == 1 && left.contains(&"sleep".to_string()) && !left.contains(&"grep".to_string()), "{was:?} {left:?}");
        for p in under(sh.id() as i32) { unsafe { libc::kill(p.pid, libc::SIGKILL); } }
        let _ = sh.kill();
        let _ = sh.wait();
    }
}
