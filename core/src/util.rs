use std::ffi::CString;
use std::io::Write;
use std::os::unix::ffi::OsStrExt;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::{Duration, Instant};

pub fn home() -> String {
    std::env::var("HOME").unwrap_or_else(|_| "/".into())
}

/// This program's own file. After an update the kernel names the old one "... (deleted)", and the new one sits in its place.
pub fn me() -> Option<std::path::PathBuf> {
    let p = std::env::current_exe().ok()?;
    let s = p.to_string_lossy();
    Some(s.strip_suffix(" (deleted)").map_or_else(|| p.clone(), Into::into))
}

/// Reads a small file into `buf` without asking for its size first: files of /proc have none.
pub fn slurp(path: &str, buf: &mut Vec<u8>) -> bool {
    buf.clear();
    let Ok(c) = CString::new(path) else { return false };
    unsafe {
        let fd = libc::open(c.as_ptr(), libc::O_RDONLY | libc::O_CLOEXEC);
        if fd < 0 {
            return false;
        }
        let mut good = true;
        loop {
            if buf.capacity() - buf.len() < 4096 {
                buf.reserve(16384);
            }
            let room = buf.capacity() - buf.len();
            let n = libc::read(fd, buf.as_mut_ptr().add(buf.len()).cast(), room);
            if n < 0 {
                good = false;
                buf.clear();
                break;
            }
            if n == 0 {
                break;
            }
            buf.set_len(buf.len() + n as usize);
        }
        libc::close(fd);
        good
    }
}

pub fn read(path: &str) -> String {
    let mut b = Vec::new();
    slurp(path, &mut b);
    String::from_utf8_lossy(&b).into_owned()
}

pub fn cpath(p: &Path) -> CString {
    CString::new(p.as_os_str().as_bytes()).unwrap_or_default()
}

/// Runs a program for at most `limit` and gives back whether it went well and what it printed.
pub fn capture(cmd: &mut Command, limit: Duration) -> Option<(bool, Vec<u8>, Vec<u8>)> {
    out_of(cmd.stdin(Stdio::null()), limit)
}

/// The same, with whatever the program was given to read.
pub fn out_of(cmd: &mut Command, limit: Duration) -> Option<(bool, Vec<u8>, Vec<u8>)> {
    use std::io::Read;
    let mut child = cmd.stdout(Stdio::piped()).stderr(Stdio::piped()).spawn().ok()?;
    let mut out = child.stdout.take()?;
    let mut err = child.stderr.take()?;
    let a = std::thread::spawn(move || { let mut b = Vec::new(); let _ = out.read_to_end(&mut b); b });
    let c = std::thread::spawn(move || { let mut b = Vec::new(); let _ = err.read_to_end(&mut b); b });
    let end = Instant::now() + limit;
    let fd = unsafe { libc::syscall(libc::SYS_pidfd_open, child.id() as libc::pid_t, 0) } as i32;
    if fd >= 0 {
        let mut p = libc::pollfd { fd, events: libc::POLLIN, revents: 0 };
        let left = limit.as_millis().min(i32::MAX as u128) as i32;
        unsafe { libc::poll(&mut p, 1, left); libc::close(fd); }
    }
    loop {
        match child.try_wait() {
            Ok(Some(s)) => return Some((s.success(), a.join().ok()?, c.join().ok()?)),
            Ok(None) if Instant::now() < end => std::thread::sleep(Duration::from_millis(5)),
            _ => {
                let _ = child.kill();
                let _ = child.wait();
                return None;
            }
        }
    }
}

/// What a command printed, trimmed; nothing when it is missing or takes too long.
pub fn out(cmd: &[&str]) -> String {
    match capture(Command::new(cmd[0]).args(&cmd[1..]), Duration::from_secs(10)) {
        Some((_, o, _)) => String::from_utf8_lossy(&o).trim().to_string(),
        None => String::new(),
    }
}

/// Writes beside and renames, so nobody ever reads half a file. A link stays a link: what changes is the file it leads to.
pub fn save(path: &Path, text: &[u8], ending: &str) -> std::io::Result<()> {
    let path = &path.canonicalize().unwrap_or_else(|_| path.to_path_buf());
    let path = &path.canonicalize().unwrap_or_else(|_| path.to_path_buf());
    let mut side = path.as_os_str().to_owned();
    side.push(ending);
    let side = PathBuf::from(side);
    std::fs::write(&side, text)?;
    std::fs::rename(side, path)
}

pub fn which(name: &str) -> bool {
    std::env::var_os("PATH").is_some_and(|p| std::env::split_paths(&p).any(|d| d.join(name).is_file()))
}

/// Answer of a Hyprland request, on its own socket.
pub fn hypr(request: &str) -> Option<String> {
    use std::io::Read;
    let dir = std::env::var("XDG_RUNTIME_DIR").ok()?;
    let who = std::env::var("HYPRLAND_INSTANCE_SIGNATURE").ok()?;
    let mut s = std::os::unix::net::UnixStream::connect(format!("{dir}/hypr/{who}/.socket.sock")).ok()?;
    s.set_read_timeout(Some(Duration::from_secs(5))).ok()?;
    s.write_all(request.as_bytes()).ok()?;
    let mut b = Vec::new();
    s.read_to_end(&mut b).ok()?;
    Some(String::from_utf8_lossy(&b).into_owned())
}

/// MD5 as RFC 1321 defines it; only names files here.
pub fn md5(data: &[u8]) -> String {
    const S: [[u32; 4]; 4] = [[7, 12, 17, 22], [5, 9, 14, 20], [4, 11, 16, 23], [6, 10, 15, 21]];
    let k: Vec<u32> = (0..64).map(|i| ((i as f64 + 1.0).sin().abs() * 4294967296.0) as u32).collect();
    let mut st: [u32; 4] = [0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476];
    let mut m = data.to_vec();
    m.push(0x80);
    while m.len() % 64 != 56 {
        m.push(0);
    }
    m.extend((data.len() as u64 * 8).to_le_bytes());
    for block in m.chunks(64) {
        let w: Vec<u32> = block.chunks(4).map(|c| u32::from_le_bytes([c[0], c[1], c[2], c[3]])).collect();
        let [mut a, mut b, mut c, mut d] = st;
        for i in 0..64 {
            let (f, g) = match i / 16 {
                0 => ((b & c) | (!b & d), i),
                1 => ((d & b) | (!d & c), (5 * i + 1) % 16),
                2 => (b ^ c ^ d, (3 * i + 5) % 16),
                _ => (c ^ (b | !d), 7 * i % 16),
            };
            let t = a.wrapping_add(f).wrapping_add(k[i]).wrapping_add(w[g]).rotate_left(S[i / 16][i % 4]);
            (a, d, c, b) = (d, c, b, b.wrapping_add(t));
        }
        for (s, v) in st.iter_mut().zip([a, b, c, d]) {
            *s = s.wrapping_add(v);
        }
    }
    st.iter().flat_map(|v| v.to_le_bytes()).map(|b| format!("{b:02x}")).collect()
}
