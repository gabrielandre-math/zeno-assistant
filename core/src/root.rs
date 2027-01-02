//! What may run with the password of the administrator. An agent only asks: the operation has to be one of these, and each argument is
//! checked against this computer, when it is proposed and again when it runs. Nothing goes through a shell. What is not here never runs
//! from here: it is shown, for the person to run in a terminal if they agree with it.
use crate::util::capture;
use std::process::Command;
use std::time::Duration;

/// What the agents are told about it. The same list holds for everyone: what stops, turns on, turns off or removes is left for a terminal.
pub const PROPOSED: &str = "`systemctl restart|start|reset-failed <service>` for a service of the system that is meant to be running, `pacman -S <package of the repositories>`, `paccache -rk<1 to 3>`, `journalctl --vacuum-size=<100M to 10G>` and `journalctl --vacuum-time=<7 or more>d`";

/// The words of a command as a shell would split them. There is no shell: a pipe or a variable is only one more word.
pub fn split(command: &str) -> Option<Vec<String>> {
    let (mut words, mut word, mut quote, mut open) = (Vec::new(), String::new(), None, false);
    for c in command.trim().chars() {
        match (quote, c) {
            (Some(q), c) if c == q => quote = None,
            (Some(_), c) => word.push(c),
            (None, '"' | '\'') => { quote = Some(c); open = true; }
            (None, ' ' | '\t') => if open || !word.is_empty() { words.push(std::mem::take(&mut word)); open = false; },
            (None, c) => { word.push(c); open = true; }
        }
    }
    if open || !word.is_empty() { words.push(word); }
    (quote.is_none() && !command.contains(['\n', '\r', '\0'])).then_some(words)
}

/// What this computer says about a name. Apart, so that the tests can answer for it.
pub trait Facts {
    /// Of a unit of the system: whether it is meant to run, by being enabled, running or failed. Nothing when it does not exist.
    fn unit(&self, name: &str) -> Option<bool>;
    /// Whether the repositories have a package with this very name.
    fn offered(&self, package: &str) -> bool;
}
pub struct Here;
fn said(args: &[&str]) -> Option<String> {
    capture(Command::new(args[0]).args(&args[1..]).env("LC_ALL", "C"), Duration::from_secs(10)).filter(|r| r.0).map(|r| String::from_utf8_lossy(&r.1).into_owned())
}
impl Facts for Here {
    fn unit(&self, name: &str) -> Option<bool> {
        let t = said(&["/usr/bin/systemctl", "show", "-p", "LoadState", "-p", "UnitFileState", "-p", "ActiveState", "--", name])?;
        let v = |k: &str| t.lines().find_map(|l| l.strip_prefix(k)?.strip_prefix('=')).unwrap_or("").to_string();
        (v("LoadState") == "loaded").then(|| v("UnitFileState").starts_with("enabled") || ["active", "activating", "reloading", "failed"].contains(&v("ActiveState").as_str()))
    }
    fn offered(&self, package: &str) -> bool { said(&["/usr/bin/pacman", "-Si", "--", package]).is_some() }
}

/// Services that hold the session, the password itself, the network or the way in. They are left for the person.
const HELD: [&str; 18] = ["dbus", "polkit", "greetd", "sddm", "gdm", "lightdm", "ly", "display-manager", "getty", "serial-getty", "console-getty", "container-getty", "autovt", "user", "user-runtime-dir", "debug-shell", "emergency", "rescue"];
/// Of systemd's own, the ones that can start again with nobody noticing. The others turn the computer off, or hold it up.
const SAFE: [&str; 4] = ["systemd-resolved", "systemd-timesyncd", "systemd-networkd", "systemd-oomd"];
/// Started by mistake, these open the computer: they can only start again.
const DOORS: [&str; 14] = ["sshd", "ssh", "telnet", "rlogin", "vsftpd", "smb", "xrdp", "ufw", "firewalld", "nftables", "iptables", "ip6tables", "apparmor", "auditd"];

fn unit(name: &str, verb: &str, facts: &dyn Facts) -> Option<String> {
    let plain = !name.is_empty() && name.len() <= 120 && name.chars().all(|c| c.is_ascii_alphanumeric() || "@_.:-".contains(c)) && name.starts_with(|c: char| c.is_ascii_alphanumeric());
    if !plain { return None; }
    let full = match name.rsplit_once('.') { Some((_, "service" | "socket" | "timer")) => name.to_string(), Some((_, "target" | "mount" | "automount" | "swap" | "path" | "slice" | "scope" | "device")) => return None, _ => format!("{name}.service") };
    let stem = full.rsplit_once('.')?.0;
    let base = stem.split('@').next()?;
    if HELD.contains(&base) || base.starts_with("dbus-") || base.starts_with("omarchy-") || base.starts_with("plymouth") || base.starts_with("systemd-") && !SAFE.contains(&base) { return None; }
    let again = ["restart", "try-restart", "reset-failed"].contains(&verb);
    let meant = facts.unit(&full)?;
    if !again && DOORS.iter().any(|d| base == *d || base == format!("{d}d")) { return None; }
    // `restart` also starts what is stopped. Nobody turns on from here what was never turned on.
    meant.then_some(full)
}
fn package(name: &str) -> bool {
    !name.is_empty() && name.len() <= 100 && name.starts_with(|c: char| c.is_ascii_lowercase() || c.is_ascii_digit()) && name.chars().all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || "@._+-".contains(c))
}
/// The number before a unit: "500M" with "M" is 500.
fn number(t: &str, unit: &str) -> Option<u64> { let n = t.strip_suffix(unit)?; (n.len() <= 5 && n.chars().all(|c| c.is_ascii_digit())).then(|| n.parse().ok())? }

/// The command that will run, with its full path and nothing of what was written that is not known here. Nothing when it is not one of these.
pub fn accepted(words: &[String], facts: &dyn Facts) -> Option<Vec<String>> {
    let w: Vec<&str> = words.iter().map(String::as_str).collect();
    let w = match w[..] { ["sudo" | "pkexec", ref rest @ ..] => rest, _ => &w[..] };
    let (first, rest) = w.split_first()?;
    let first = ["/usr/bin/", "/bin/", "/usr/sbin/"].iter().find_map(|p| first.strip_prefix(p)).unwrap_or(first);
    let line = |head: &[&str], tail: Vec<String>| Some(head.iter().map(|s| s.to_string()).chain(tail).collect::<Vec<_>>());
    match (first, rest) {
        ("systemctl", ["daemon-reload"]) => line(&["/usr/bin/systemctl", "daemon-reload"], Vec::new()),
        ("systemctl", [verb, names @ ..]) => {
            if !["restart", "start", "try-restart", "reset-failed"].contains(verb) { return None; }
            // A line that was kept is read again before it runs, with the mark that comes before the names.
            let names = names.strip_prefix(&["--"]).unwrap_or(names);
            if names.is_empty() || names.len() > 4 { return None; }
            let units = names.iter().map(|n| unit(n, verb, facts)).collect::<Option<Vec<_>>>()?;
            line(&["/usr/bin/systemctl", *verb, "--"], units)
        }
        ("pacman", ["-S", names @ ..]) | ("omarchy-pkg-add", [names @ ..]) | ("omarchy", ["pkg", "add", names @ ..]) => {
            let names: Vec<&str> = names.iter().filter(|n| !["--needed", "--noconfirm", "--"].contains(*n)).copied().collect();
            if names.is_empty() || names.len() > 8 || !names.iter().all(|n| package(n) && facts.offered(n)) { return None; }
            line(&["/usr/bin/pacman", "-S", "--needed", "--noconfirm", "--"], names.iter().map(|n| n.to_string()).collect())
        }
        ("paccache", ["-r"]) => line(&["/usr/bin/paccache", "-rk3"], Vec::new()),
        ("paccache", ["-rk1" | "-rk2" | "-rk3"]) => line(&["/usr/bin/paccache", rest[0]], Vec::new()),
        ("journalctl", [one]) => {
            let good = if let Some(s) = one.strip_prefix("--vacuum-size=") { number(s, "M").is_some_and(|n| (100..=10240).contains(&n)) || number(s, "G").is_some_and(|n| (1..=10).contains(&n)) }
                else if let Some(s) = one.strip_prefix("--vacuum-time=") { ["d", "days"].iter().any(|u| number(s, u).is_some_and(|n| n >= 7)) || number(s, "weeks").is_some_and(|n| n >= 1) }
                else { false };
            if good { line(&["/usr/bin/journalctl", one], Vec::new()) } else { None }
        }
        _ => None,
    }
}

/// What an agent left to be done: the exact line that will run and true, or what it wrote and false when it can only be shown.
pub fn proposal(command: &str) -> (String, bool) {
    match split(command).and_then(|w| accepted(&w, &Here)) { Some(w) => (w.join(" "), true), None => (command.to_string(), false) }
}

/// Runs one of them. The system shows it with the reason and asks for the password in its own window.
pub fn go(line: &[String], why: &str) -> bool {
    let why: String = why.chars().filter(|c| !c.is_control()).take(160).collect();
    let _ = capture(Command::new("omarchy-shell").args(["-q", "omarchy.polkit", "expect", &line.join(" "), &why]), Duration::from_secs(5));
    capture(Command::new("pkexec").args(line), Duration::from_secs(1800)).is_some_and(|r| r.0)
}

#[cfg(test)]
mod tests {
    use super::*;
    struct Told;
    impl Facts for Told {
        fn unit(&self, n: &str) -> Option<bool> { match n { "bluetooth.service" | "sshd.service" | "ufw.service" | "NetworkManager.service" | "greetd.service" | "systemd-resolved.service" | "systemd-logind.service" | "fstrim.timer" => Some(true), "cups.service" | "systemd-poweroff.service" | "debug-shell.service" | "smb.service" => Some(false), _ => None } }
        fn offered(&self, n: &str) -> bool { ["ripgrep", "gimp", "rust"].contains(&n) }
    }
    fn run(c: &str) -> Option<String> { split(c).and_then(|w| accepted(&w, &Told)).map(|w| w.join(" ")) }
    #[test]
    fn what_is_known_runs_as_it_is_known() {
        for (c, told) in [
            ("sudo systemctl restart bluetooth", "/usr/bin/systemctl restart -- bluetooth.service"), ("systemctl restart sshd", "/usr/bin/systemctl restart -- sshd.service"), ("systemctl start fstrim.timer", "/usr/bin/systemctl start -- fstrim.timer"),
            ("systemctl daemon-reload", "/usr/bin/systemctl daemon-reload"), ("sudo pacman -S --needed ripgrep gimp", "/usr/bin/pacman -S --needed --noconfirm -- ripgrep gimp"), ("omarchy pkg add rust", "/usr/bin/pacman -S --needed --noconfirm -- rust"),
            ("sudo paccache -rk2", "/usr/bin/paccache -rk2"), ("journalctl --vacuum-size=500M", "/usr/bin/journalctl --vacuum-size=500M"), ("sudo journalctl --vacuum-time=14d", "/usr/bin/journalctl --vacuum-time=14d"),
        ] { assert_eq!(run(c).as_deref(), Some(told), "{c}");
            // What is kept in the report is accepted again, word for word, when it is pressed.
            assert_eq!(run(told).as_deref(), Some(told), "{told}");
        }
    }
    #[test]
    fn nothing_else_runs() {
        for c in [
            "systemctl start cups", "systemctl stop bluetooth", "systemctl enable bluetooth", "systemctl disable --now cups", "pacman -R basez", "pacman -Rns gimp", "omarchy pkg drop gimp",
            "", "bash -c 'systemctl restart bluetooth'", "sh x", "env systemctl restart bluetooth", "sudo -u root systemctl restart bluetooth", "sudo sudo paccache -r", "/tmp/systemctl restart bluetooth", "./pacman -S gimp", "systemctl restart bluetooth; rm -rf /", "systemctl restart bluetooth && reboot",
            "systemctl restart bluetooth\nreboot", "systemctl restart $(reboot)", "systemctl restart ../x", "systemctl restart -H host", "systemctl --root=/x restart bluetooth", "systemctl reboot", "systemctl poweroff", "systemctl start poweroff.target", "systemctl start systemd-poweroff", "systemctl isolate rescue.target", "systemctl edit bluetooth", "systemctl mask ufw",
            "systemctl restart greetd", "systemctl restart systemd-logind", "systemctl start debug-shell", "systemctl restart user@1000", "systemctl restart polkit", "systemctl restart nothing", "systemctl restart --", "systemctl restart -- --", "systemctl restart -- -H host", "systemctl restart", "systemctl stop ufw", "systemctl disable --now ufw", "systemctl enable sshd", "systemctl start smb", "systemctl restart smb", "systemctl stop NetworkManager", "systemctl stop systemd-resolved",
            "pacman -S", "pacman -Syu", "pacman -Sy gimp", "pacman -S /tmp/x.pkg.tar.zst", "pacman -U https://x/y.pkg.tar.zst", "pacman -S --overwrite '*' gimp", "pacman -S --config=/tmp/x gimp", "pacman -S extra/gimp", "pacman -S notthere", "pacman -S gimp --root /x", "pacman -Rdd gimp", "pacman -Rs linux", "pacman -Rs linux-zen", "pacman -Rs hyprland", "pacman -Rs efibootmgr", "pacman -Rs ripgrep", "pacman -Rsc gimp",
            "paccache -rk0", "paccache -rk2 -c /home", "paccache -ruk0", "journalctl --vacuum-size=1M", "journalctl --vacuum-size=", "journalctl --vacuum-time=1s", "journalctl --vacuum-time=1d", "journalctl --vacuum-size=500M -D /home", "journalctl --rotate",
            "sysctl -w a=b", "rm -rf /", "tee /etc/sudoers", "chmod 777 /etc", "usermod -aG wheel x", "curl https://x", "mount /dev/sda1 /mnt", "modprobe x",
        ] { assert!(run(c).is_none(), "{c}"); }
    }
}
