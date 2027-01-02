//! What takes the space of the disk. Every folder is walked once, by many hands at the same time, and it stops at its hour with what
//! it has. What was measured is kept for some minutes, so that looking into one folder after that takes no time.
use crate::{evidence::Names, repair::now};
use serde_json::{Value, json};
use std::collections::{HashMap, HashSet};
use std::os::unix::fs::MetadataExt;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, AtomicU64, AtomicUsize, Ordering::Relaxed};
use std::sync::{Condvar, Mutex};
use std::time::{Duration, Instant};

/// How deep a folder still has a line of its own. What is under it counts for it.
const DEEP: u16 = 7;
const BIG: u64 = 1 << 30;
const KEPT: i64 = 600;
const NONE: u32 = u32::MAX;

struct Node { path: PathBuf, parent: u32, whole: bool }
#[derive(Default, Clone, Copy)]
struct Sum { bytes: u64, files: u64, newest: i64 }
impl Sum {
    fn add(&mut self, o: Sum) { self.bytes += o.bytes; self.files += o.files; self.newest = self.newest.max(o.newest); }
}
struct Item { at: PathBuf, node: u32, depth: u16, made: u32, dev: u64 }

/// One folder that the tools make again, by what it is called and what lies beside it.
fn made(name: &str, beside: &HashSet<String>) -> Option<&'static str> {
    let has = |end: &str| beside.iter().any(|b| b.ends_with(end));
    match name {
        "node_modules" => Some("node_modules"),
        "target" if beside.contains("Cargo.toml") => Some("target (Rust)"),
        "bin" | "obj" if has(".csproj") || has(".fsproj") || has(".vbproj") => Some("bin and obj (.NET)"),
        ".next" | ".nuxt" | ".turbo" | ".svelte-kit" | ".angular" if beside.contains("package.json") => Some("web builds"),
        "build" | ".gradle" if ["build.gradle", "build.gradle.kts", "settings.gradle", "settings.gradle.kts", "pubspec.yaml"].iter().any(|b| beside.contains(*b)) => Some("build (Android, Flutter)"),
        "__pycache__" | ".venv" | "venv" | ".tox" | ".mypy_cache" | ".pytest_cache" => Some("Python environments and caches"),
        _ => None,
    }
}

pub struct Found { nodes: Vec<(PathBuf, Sum, bool)>, large: Vec<(u64, i64, PathBuf)>, made: Vec<(&'static str, u64, Sum)>, whole: bool, denied: usize, took: Duration }

struct Yard { heap: Mutex<Vec<Item>>, bell: Condvar, left: AtomicUsize, stop: AtomicBool, nodes: Mutex<Vec<Node>>, seen: Vec<Mutex<HashSet<(u64, u64)>>>, kinds: Mutex<Vec<(&'static str, u64)>>, denied: AtomicU64 }

fn hand(y: &Yard, end: Instant) -> (HashMap<u32, Sum>, HashMap<u32, Sum>, Vec<(u64, i64, PathBuf)>) {
    let (mut sums, mut kinds, mut large) = (HashMap::<u32, Sum>::new(), HashMap::<u32, Sum>::new(), Vec::new());
    loop {
        let item = {
            let mut heap = y.heap.lock().unwrap_or_else(|e| e.into_inner());
            loop {
                if y.stop.load(Relaxed) { return (sums, kinds, large); }
                if let Some(i) = heap.pop() { break i; }
                if y.left.load(Relaxed) == 0 { y.bell.notify_all(); return (sums, kinds, large); }
                heap = y.bell.wait_timeout(heap, Duration::from_millis(20)).unwrap_or_else(|e| e.into_inner()).0;
            }
        };
        if Instant::now() >= end {
            y.stop.store(true, Relaxed);
            // What was not reached is said, folder by folder.
            y.heap.lock().unwrap_or_else(|e| e.into_inner()).push(item);
            y.bell.notify_all();
            return (sums, kinds, large);
        }
        let (mut mine, mut below) = (Sum::default(), Vec::new());
        match std::fs::read_dir(&item.at) {
            Ok(all) => for e in all.flatten() {
                let Ok(m) = e.metadata() else { continue };
                if m.is_dir() { if m.dev() == item.dev { below.push(e.file_name()); } continue; }
                if m.nlink() > 1 && !y.seen[(m.ino() % 64) as usize].lock().unwrap_or_else(|e| e.into_inner()).insert((m.dev(), m.ino())) { continue; }
                let one = Sum { bytes: m.blocks() * 512, files: 1, newest: m.mtime() };
                mine.add(one);
                if one.bytes >= BIG { large.push((one.bytes, one.newest, e.path())); }
            },
            Err(_) => { y.denied.fetch_add(1, Relaxed); }
        }
        if mine.files > 0 {
            sums.entry(item.node).or_default().add(mine);
            if item.made != NONE { kinds.entry(item.made).or_default().add(mine); }
        }
        if !below.is_empty() {
            let beside: HashSet<String> = if item.made == NONE && below.iter().any(|n| n.to_str().is_some_and(|n| ["node_modules", "target", "bin", "obj", "build", "venv", "__pycache__"].contains(&n) || n.starts_with('.'))) {
                std::fs::read_dir(&item.at).into_iter().flatten().flatten().map(|e| e.file_name().to_string_lossy().into_owned()).collect()
            } else { HashSet::new() };
            let mut new = Vec::with_capacity(below.len());
            for name in below {
                let at = item.at.join(&name);
                let node = if item.depth < DEEP {
                    let mut all = y.nodes.lock().unwrap_or_else(|e| e.into_inner());
                    all.push(Node { path: at.clone(), parent: item.node, whole: true });
                    (all.len() - 1) as u32
                } else { item.node };
                let kind = if item.made != NONE { item.made } else {
                    made(&name.to_string_lossy(), &beside).map_or(NONE, |k| {
                        let mut all = y.kinds.lock().unwrap_or_else(|e| e.into_inner());
                        let i = all.iter().position(|a| a.0 == k).unwrap_or_else(|| { all.push((k, 0)); all.len() - 1 });
                        all[i].1 += 1;
                        i as u32
                    })
                };
                new.push(Item { at, node, depth: item.depth + 1, made: kind, dev: item.dev });
            }
            y.left.fetch_add(new.len(), Relaxed);
            y.heap.lock().unwrap_or_else(|e| e.into_inner()).append(&mut new);
            y.bell.notify_all();
        }
        y.left.fetch_sub(1, Relaxed);
    }
}

/// Walks the folders given, for at most `limit`.
pub fn walk(roots: &[PathBuf], limit: Duration) -> Found {
    let began = Instant::now();
    let y = Yard { heap: Mutex::default(), bell: Condvar::new(), left: AtomicUsize::new(0), stop: AtomicBool::new(false), nodes: Mutex::default(), seen: (0..64).map(|_| Mutex::default()).collect(), kinds: Mutex::default(), denied: AtomicU64::new(0) };
    for r in roots {
        let Ok(m) = std::fs::metadata(r) else { continue };
        let mut all = y.nodes.lock().unwrap_or_else(|e| e.into_inner());
        all.push(Node { path: r.clone(), parent: NONE, whole: true });
        y.left.fetch_add(1, Relaxed);
        y.heap.lock().unwrap_or_else(|e| e.into_inner()).push(Item { at: r.clone(), node: (all.len() - 1) as u32, depth: 0, made: NONE, dev: m.dev() });
    }
    let hands = std::thread::available_parallelism().map_or(4, usize::from).clamp(2, 12);
    let parts: Vec<_> = std::thread::scope(|s| (0..hands).map(|_| s.spawn(|| hand(&y, began + limit))).collect::<Vec<_>>().into_iter().filter_map(|h| h.join().ok()).collect());
    let mut nodes = y.nodes.into_inner().unwrap_or_else(|e| e.into_inner());
    let kinds = y.kinds.into_inner().unwrap_or_else(|e| e.into_inner());
    let (mut sums, mut again, mut large) = (vec![Sum::default(); nodes.len()], vec![Sum::default(); kinds.len()], Vec::new());
    for (s, k, l) in parts {
        for (i, v) in s { sums[i as usize].add(v); }
        for (i, v) in k { again[i as usize].add(v); }
        large.extend(l);
    }
    for i in y.heap.into_inner().unwrap_or_else(|e| e.into_inner()) { nodes[i.node as usize].whole = false; }
    // A folder is always written down after the one it is in.
    for i in (0..nodes.len()).rev() {
        let (p, v, whole) = (nodes[i].parent, sums[i], nodes[i].whole);
        if p != NONE { sums[p as usize].add(v); nodes[p as usize].whole &= whole; }
    }
    large.sort_by(|a, b| b.0.cmp(&a.0));
    let mut again: Vec<_> = kinds.into_iter().zip(again).map(|((k, n), s)| (k, n, s)).collect();
    again.sort_by(|a, b| b.2.bytes.cmp(&a.2.bytes));
    Found { whole: nodes.iter().all(|n| n.whole), nodes: nodes.into_iter().zip(sums).map(|(n, s)| (n.path, s, n.whole)).collect(), large, made: again, denied: y.denied.load(Relaxed) as usize, took: began.elapsed() }
}

fn size(b: u64) -> String {
    let g = b as f64 / BIG as f64;
    if g >= 10.0 { format!("{g:.0}G") } else if g >= 1.0 { format!("{g:.1}G") } else { format!("{}M", b >> 20) }
}
fn day(at: i64) -> String {
    let (t, mut d) = (at as libc::time_t, unsafe { std::mem::zeroed::<libc::tm>() });
    unsafe { libc::localtime_r(&t, &mut d) };
    format!("{}-{:02}-{:02}", d.tm_year + 1900, d.tm_mon + 1, d.tm_mday)
}

/// The folders worth a line under `top`: each one under the one it is in, the largest first, and none that only repeats the one above.
/// `call` says how a folder is written down.
fn tree(nodes: &[(PathBuf, Sum, bool)], top: &Path, lines: usize, call: &mut dyn FnMut(&Path) -> String) -> String {
    let all: HashMap<&Path, &(PathBuf, Sum, bool)> = nodes.iter().map(|n| (n.0.as_path(), n)).collect();
    let Some(root) = all.get(top) else { return String::new() };
    let mut by: Vec<&(PathBuf, Sum, bool)> = nodes.iter().filter(|n| n.0.starts_with(top) && n.0 != top && n.1.bytes >= (root.1.bytes / 200).max(100 << 20)).collect();
    by.sort_by(|a, b| b.1.bytes.cmp(&a.1.bytes).then(a.0.cmp(&b.0)));
    by.truncate(lines);
    let keep: HashSet<&Path> = by.iter().map(|n| n.0.as_path()).collect();
    let mut o = format!("{}{}  {}\n", if root.2 { "" } else { "at least " }, size(root.1.bytes), call(top));
    fn put(o: &mut String, at: &Path, deep: usize, by: &[&(PathBuf, Sum, bool)], keep: &HashSet<&Path>, call: &mut dyn FnMut(&Path) -> String) {
        for n in by.iter().filter(|n| n.0.ancestors().skip(1).find(|a| keep.contains(a) || *a == at) == Some(at)) {
            o.push_str(&format!("{}{}{}  {}  (last change {})\n", "  ".repeat(deep), if n.2 { "" } else { "at least " }, size(n.1.bytes), call(&n.0), day(n.1.newest)));
            put(o, &n.0, deep + 1, by, keep, call);
        }
    }
    put(&mut o, top, 1, &by, &keep, call);
    o
}

/// Whether the disk is one (btrfs) where a folder can take less than the sum of its files.
fn shares(at: &Path) -> bool {
    use std::os::unix::ffi::OsStrExt;
    let Ok(p) = std::ffi::CString::new(at.as_os_str().as_bytes()) else { return false };
    let mut s = unsafe { std::mem::zeroed::<libc::statfs>() };
    unsafe { libc::statfs(p.as_ptr(), &mut s) == 0 && s.f_type as i64 == 0x9123_683e }
}
fn store() -> PathBuf { crate::team::base().join("measured.json") }
/// What was measured a moment ago, when it covers the folder.
fn recent(top: &Path) -> Option<Vec<(PathBuf, Sum, bool)>> {
    let v: Value = serde_json::from_str(&crate::util::read(&store().to_string_lossy())).ok()?;
    if now() - v["at"].as_i64()? > KEPT { return None; }
    let all: Vec<(PathBuf, Sum, bool)> = v["folders"].as_array()?.iter().filter_map(|f| Some((PathBuf::from(f[0].as_str()?), Sum { bytes: f[1].as_u64()?, files: f[2].as_u64()?, newest: f[3].as_i64()? }, f[4] == true))).collect();
    all.iter().any(|n| n.0 == top && top.components().count() < 9).then_some(all)
}

fn head(f: &Found, roots: &[PathBuf], limit: Duration) -> String {
    let files: u64 = f.nodes.iter().filter(|n| roots.contains(&n.0)).map(|n| n.1.files).sum();
    format!("({files} files in {:.0} s, {})\n", f.took.as_secs_f64(), if f.whole { "everything was measured".into() } else { format!("stopped at the limit of {} s: where it says at least, there is more", limit.as_secs()) })
}
fn tail(f: &Found, at: &Path) -> String {
    let mut o = String::new();
    if shares(at) { o.push_str("this disk compresses files and shares what is equal between copies: the folders can add up to more than what is used, and deleting one can give back less than its size\n"); }
    if f.denied > 0 { o.push_str(&format!("{} folders could not be opened without the administrator and are not counted\n", f.denied)); }
    if f.made.iter().any(|m| m.2.bytes > 200 << 20) {
        o.push_str("\n===== inside those folders, what the tools make again when the project is built (already counted above)\n");
        for (k, n, s) in f.made.iter().filter(|m| m.2.bytes > 200 << 20) { o.push_str(&format!("{}  {k}, in {n} folders\n", size(s.bytes))); }
    }
    o
}

/// The report of one folder that somebody named, in words. Nothing outside it is in the report.
pub fn told(top: &Path, limit: Duration) -> String {
    let mut call = |p: &Path| p.display().to_string();
    if let Some(all) = recent(top) { return format!("===== folders, as measured some minutes ago\n{}", tree(&all, top, 40, &mut call)); }
    let roots = [top.to_path_buf()];
    let f = walk(&roots, limit);
    let mut o = format!("===== folders {}{}", head(&f, &roots, limit), tree(&f.nodes, top, 46, &mut call));
    if !f.large.is_empty() {
        o.push_str("\n===== files of 1 GB or more\n");
        for (b, at, p) in f.large.iter().take(24) { o.push_str(&format!("{}  {}  {}\n", size(*b), day(*at), p.display())); }
        if f.large.len() > 24 { o.push_str(&format!("and {} more, {} in all\n", f.large.len() - 24, size(f.large.iter().map(|l| l.0).sum()))); }
    }
    o + &tail(&f, top)
}

/// The places of the system that are the same on every computer.
const PLACES: [(&str, &str); 6] = [("/var", "the system's data (/var)"), ("/var/cache/pacman/pkg", "  of it, packages already installed (/var/cache/pacman/pkg)"), ("/var/log", "  of it, logs (/var/log)"), ("/var/lib/docker", "  of it, docker (/var/lib/docker)"), ("/usr", "programs (/usr)"), ("/opt", "programs (/opt)")];
/// The folders every person has, by the name they have in the settings.
const SHELVES: [(&str, &str); 7] = [("DESKTOP", "Desktop"), ("DOWNLOAD", "Downloads"), ("DOCUMENTS", "Documents"), ("MUSIC", "Music"), ("PICTURES", "Pictures"), ("VIDEOS", "Videos"), ("PUBLICSHARE", "Public")];

/// The sums of the whole computer, by places that every computer has. No name that the person gave is in it.
fn sums(f: &Found, house: &Path, shelves: &[(PathBuf, &str)]) -> String {
    let of = |p: &Path| f.nodes.iter().find(|n| n.0 == p).map(|n| (n.1.bytes, n.2));
    let mut o = String::new();
    let mut line = |bytes: u64, whole: bool, what: &str| if bytes >= 1 << 20 { o.push_str(&format!("{}{}  {what}\n", if whole { "" } else { "at least " }, size(bytes))); };
    if let Some((all, whole)) = of(house) {
        line(all, whole, "the person's own folder");
        let (trash, kept, mut told) = (house.join(".local/share/Trash"), house.join(".cache"), 0);
        for (p, what) in [(&kept, "  of it, what programs keep to be faster (~/.cache)"), (&trash, "  of it, the trash")].into_iter().chain(shelves.iter().map(|s| (&s.0, s.1))) {
            let Some((b, w)) = of(p) else { continue };
            line(b, w, &if what.starts_with(' ') { what.to_string() } else { format!("  of it, {what}") });
            told += b;
        }
        let inside = || f.nodes.iter().filter(|n| n.0.parent() == Some(house));
        let hidden = |n: &&(PathBuf, Sum, bool)| n.0.file_name().is_some_and(|x| x.to_string_lossy().starts_with('.'));
        let own: u64 = inside().filter(hidden).filter(|n| n.0 != kept).map(|n| n.1.bytes).sum();
        let own = own.saturating_sub(of(&trash).map_or(0, |t| t.0));
        line(own, whole, "  of it, settings and data of programs (the other hidden folders)");
        let rest: Vec<u64> = inside().filter(|n| !hidden(n) && !shelves.iter().any(|s| s.0 == n.0)).map(|n| n.1.bytes).collect();
        line(rest.iter().sum(), whole, &format!("  of it, {} other folders that the person made, the largest with {}", rest.len(), size(rest.iter().copied().max().unwrap_or(0))));
        line(all.saturating_sub(told + own + rest.iter().sum::<u64>()), whole, "  of it, files outside any folder");
    }
    for (p, what) in PLACES { if let Some((b, w)) = of(Path::new(p)) { line(b, w, what); } }
    if !f.large.is_empty() { o.push_str(&format!("{} files have 1 GB or more, {} in all\n", f.large.len(), size(f.large.iter().map(|l| l.0).sum()))); }
    o
}

/// The whole computer. With `names`, for a person who is asking, the largest folders are there too, each with a word in the
/// place of its name: the names stay here. Without it, only the sums.
pub fn whole(limit: Duration, names: Option<&mut Names>) -> String {
    let house = PathBuf::from(crate::util::home());
    let roots: Vec<PathBuf> = [house.as_path(), Path::new("/var"), Path::new("/usr"), Path::new("/opt")].into_iter().map(Path::to_path_buf).collect();
    let shelves: Vec<(PathBuf, &str)> = SHELVES.iter().map(|(k, n)| (PathBuf::from(crate::util::out(&["xdg-user-dir", k]).trim()), *n)).filter(|s| s.0.starts_with(&house) && s.0 != house).collect();
    let f = walk(&roots, limit);
    let mut o = format!("===== the whole computer, in sums {}{}", head(&f, &roots, limit), sums(&f, &house, &shelves));
    if let Some(names) = names {
        let at = house.to_string_lossy().into_owned();
        o.push_str(&format!("\n===== the largest folders of the person (a word like name_1 stands for a name that stays on this computer: write it in the answer exactly like that, never in a command, and the person sees the real one)\n{}", tree(&f.nodes, &house, 24, &mut |p| names.place(&p.to_string_lossy(), &at))));
    }
    o.push_str(&tail(&f, &house));
    let kept: Vec<Value> = f.nodes.iter().filter(|n| n.1.bytes >= 64 << 20).map(|n| json!([n.0, n.1.bytes, n.1.files, n.1.newest, n.2])).collect();
    let _ = crate::util::save(&store(), json!({ "at": now(), "folders": kept }).to_string().as_bytes());
    o
}

#[cfg(test)]
mod tests {
    use super::*;

    fn lay(tag: &str) -> PathBuf {
        let d = std::env::temp_dir().join(format!("zeno-medidor-{tag}-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&d);
        for (p, n) in [("a/b/c/d/e/f/g/h/i/deep.bin", 300), ("a/one.bin", 200), ("web/package.json", 1), ("web/node_modules/x/y.js", 150), ("web/node_modules/x/node_modules/z.js", 50), ("rust/Cargo.toml", 1), ("rust/target/debug/r", 120), ("bin/mine.sh", 90), (".gradle/caches/x", 1), ("build/mine/work.txt", 1)] {
            let f = d.join(p);
            std::fs::create_dir_all(f.parent().unwrap()).unwrap();
            std::fs::write(f, vec![7u8; n << 10]).unwrap();
        }
        std::fs::hard_link(d.join("a/one.bin"), d.join("a/b/again.bin")).unwrap();
        std::os::unix::fs::symlink("/usr", d.join("out")).unwrap();
        d
    }
    /// The blocks of a file can be settled a moment after it is written.
    fn settle(d: &Path) { for f in ["a/one.bin", "a/b/c/d/e/f/g/h/i/deep.bin", "web/node_modules/x/y.js", "web/node_modules/x/node_modules/z.js", "rust/target/debug/r", "bin/mine.sh"] { std::fs::File::open(d.join(f)).unwrap().sync_all().unwrap(); } }

    #[test]
    fn each_file_counts_once_for_every_folder_it_is_in() {
        let d = lay("sum");
        settle(&d);
        let f = walk(&[d.clone()], Duration::from_secs(20));
        let of = |p: &str| f.nodes.iter().find(|n| n.0 == d.join(p)).map_or(0, |n| n.1.bytes >> 10);
        assert!(f.whole);
        assert!((500..520).contains(&of("a")), "{}", of("a"));
        assert!((300..510).contains(&of("a/b")), "{}", of("a/b"));
        // Deeper than a line of its own, it still counts for the ones above, and links that lead out are not followed.
        assert!((300..510).contains(&of("a/b/c/d/e/f/g")) && of("out") == 0);
        assert!((910..950).contains(&of("")), "{}", of(""));
        let again: Vec<_> = f.made.iter().map(|m| (m.0, m.1, m.2.bytes >> 10)).collect();
        assert!(again.len() == 2 && again[0].0 == "node_modules" && again[0].1 == 1 && (200..215).contains(&again[0].2) && again[1].0 == "target (Rust)", "{again:?}");
        // The folder of somebody's projects is not made again because of its name, even beside the one that a tool keeps.
        assert!(made("build", &HashSet::from([".gradle".to_string()])).is_none() && made("build", &HashSet::from(["build.gradle".to_string()])).is_some());
        let _ = std::fs::remove_dir_all(&d);
    }
    #[test]
    fn it_stops_at_its_hour_and_says_so() {
        let d = lay("time");
        let f = walk(&[d.clone()], Duration::ZERO);
        assert!(!f.whole && f.nodes.iter().any(|n| n.0 == d && !n.2));
        let _ = std::fs::remove_dir_all(&d);
    }
    #[test]
    fn folders_come_under_the_one_they_are_in() {
        let n = |p: &str, g: u64| (PathBuf::from(p), Sum { bytes: g << 30, files: 1, newest: 0 }, true);
        let t = tree(&[n("/h", 100), n("/h/a", 60), n("/h/a/x/y", 50), n("/h/b", 39), n("/h/small", 0)], Path::new("/h"), 9, &mut |p| p.display().to_string());
        let l: Vec<&str> = t.lines().map(|l| l.split("  (").next().unwrap()).collect();
        assert_eq!(l, ["100G  /h", "  60G  /h/a", "    50G  /h/a/x/y", "  39G  /h/b"]);
    }
    #[test]
    fn the_sums_have_no_name_that_the_person_gave() {
        let n = |p: &str, g: u64| (PathBuf::from(p), Sum { bytes: g << 30, files: 1, newest: 0 }, true);
        let nodes = vec![n("/h", 100), n("/h/.cache", 10), n("/h/.cache/thing", 9), n("/h/.local", 9), n("/h/.local/share/Trash", 4), n("/h/Baixados", 20), n("/h/Baixados/divorce", 19), n("/h/Client Smith", 50), n("/h/Client Smith/contract", 40), n("/h/novel", 8), n("/var", 7), n("/usr", 6)];
        let f = Found { nodes, large: vec![(3 << 30, 0, PathBuf::from("/h/Client Smith/secret.iso"))], made: Vec::new(), whole: true, denied: 0, took: Duration::ZERO };
        let t = sums(&f, Path::new("/h"), &[(PathBuf::from("/h/Baixados"), "Downloads")]);
        for w in ["/h", "divorce", "Smith", "contract", "novel", "secret", "thing", "Baixados"] { assert!(!t.contains(w), "{w}: {t}"); }
        for w in ["100G  the person's own folder", "10G  ", "4.0G    of it, the trash", "20G    of it, Downloads", "5.0G    of it, settings", "58G    of it, 2 other folders that the person made, the largest with 50G", "3.0G    of it, files outside", "7.0G  the system's data", "1 files have 1 GB or more, 3.0G in all"] { assert!(t.contains(w), "{w}: {t}"); }
        let mut names = Names::default();
        let t = tree(&f.nodes, Path::new("/h"), 9, &mut |p| names.place(&p.to_string_lossy(), "/h"));
        for w in ["divorce", "Smith", "contract", "novel"] { assert!(!t.contains(w), "{w}: {t}"); }
        assert!(names.back(&t).contains("40G  ~/Client Smith/contract"), "{t}");
    }
}
