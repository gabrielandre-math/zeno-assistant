use std::ffi::CString;
use std::io::Write;
use std::os::unix::ffi::OsStrExt;
use std::path::Path;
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

/// The most that is kept of each thing a program says. The rest is read and thrown away, so that it does not stop halfway.
const MOST: usize = 16 << 20;

/// The same, with whatever the program was given to read. It comes back by `limit` whatever happens: what the program left running and still
/// holds its output is not waited for.
pub fn out_of(cmd: &mut Command, limit: Duration) -> Option<(bool, Vec<u8>, Vec<u8>)> {
    use std::os::fd::{AsRawFd, FromRawFd, OwnedFd};
    let mut child = cmd.stdout(Stdio::piped()).stderr(Stdio::piped()).spawn().ok()?;
    let (out, err) = (child.stdout.take()?, child.stderr.take()?);
    let pid = unsafe { libc::syscall(libc::SYS_pidfd_open, child.id() as libc::pid_t, 0) } as i32;
    let pid = (pid >= 0).then(|| unsafe { OwnedFd::from_raw_fd(pid) });
    let mut from = [out.as_raw_fd(), err.as_raw_fd()];
    for fd in from { unsafe { libc::fcntl(fd, libc::F_SETFL, libc::fcntl(fd, libc::F_GETFL) | libc::O_NONBLOCK); } }
    let (mut said, mut piece) = ([Vec::new(), Vec::new()], vec![0u8; 64 << 10]);
    let (mut end, mut left) = (Instant::now() + limit, None);
    loop {
        if left.is_none() && let Ok(Some(s)) = child.try_wait() {
            left = Some(s.success());
            end = end.min(Instant::now() + Duration::from_millis(500));
        }
        let now = Instant::now();
        if left.is_some() && from == [-1, -1] || now >= end { break; }
        // Without the descriptor of the program, which old kernels do not have, its end is looked for now and then.
        let wait = (end - now).as_millis().min(if pid.is_some() || left.is_some() { 60_000 } else { 50 }) as i32 + 1;
        let gone = if left.is_some() { -1 } else { pid.as_ref().map_or(-1, |p| p.as_raw_fd()) };
        let mut p = [from[0], from[1], gone].map(|fd| libc::pollfd { fd, events: libc::POLLIN, revents: 0 });
        unsafe { libc::poll(p.as_mut_ptr(), 3, wait) };
        for i in 0..2 {
            if p[i].revents == 0 { continue; }
            let n = unsafe { libc::read(from[i], piece.as_mut_ptr().cast(), piece.len()) };
            if n > 0 {
                let room = MOST.saturating_sub(said[i].len()).min(n as usize);
                said[i].extend_from_slice(&piece[..room]);
            } else if n == 0 || ![libc::EAGAIN, libc::EINTR].contains(&std::io::Error::last_os_error().raw_os_error().unwrap_or(0)) {
                from[i] = -1;
            }
        }
    }
    if left.is_none() {
        // One that became the administrator's cannot be stopped from here, and is not waited for either.
        let end = Instant::now() + Duration::from_secs(1);
        if child.kill().is_ok() { while Instant::now() < end && matches!(child.try_wait(), Ok(None)) { std::thread::sleep(Duration::from_millis(5)); } }
        return None;
    }
    let [out, err] = said;
    Some((left?, out, err))
}

/// What a command printed, trimmed; nothing when it is missing or takes too long.
pub fn out(cmd: &[&str]) -> String {
    match capture(Command::new(cmd[0]).args(&cmd[1..]), Duration::from_secs(10)) {
        Some((_, o, _)) => String::from_utf8_lossy(&o).trim().to_string(),
        None => String::new(),
    }
}

/// Writes beside and renames, so nobody ever reads half a file. The one beside has a random name and is always a new one. A link stays a
/// link: what changes is the file it leads to, and only when that is a file of this person.
pub fn save(path: &Path, text: &[u8]) -> std::io::Result<()> {
    use std::os::unix::fs::{MetadataExt, OpenOptionsExt, PermissionsExt};
    let path = &path.canonicalize().unwrap_or_else(|_| path.to_path_buf());
    let was = path.metadata().ok();
    if was.as_ref().is_some_and(|m| !m.is_file() || m.uid() != unsafe { libc::geteuid() }) { return Err(std::io::ErrorKind::PermissionDenied.into()); }
    let mut some = [0u8; 8];
    if unsafe { libc::getrandom(some.as_mut_ptr().cast(), some.len(), 0) } != some.len() as isize { return Err(std::io::Error::last_os_error()); }
    let side = path.with_file_name(format!(".{}.{:016x}", path.file_name().unwrap_or_default().to_string_lossy(), u64::from_ne_bytes(some)));
    let mode = was.map_or(0o666, |m| m.mode() & 0o777);
    let done = (|| {
        let mut f = std::fs::OpenOptions::new().write(true).create_new(true).mode(mode).open(&side)?;
        f.write_all(text)?;
        if mode != 0o666 { f.set_permissions(std::fs::Permissions::from_mode(mode))?; }
        std::fs::rename(&side, path)
    })();
    if done.is_err() { let _ = std::fs::remove_file(&side); }
    done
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

#[cfg(test)]
mod tests {
    use super::*;
    fn sh(t: &str, ms: u64) -> (Option<(bool, Vec<u8>, Vec<u8>)>, Duration) { let at = Instant::now(); (capture(Command::new("sh").args(["-c", t]), Duration::from_millis(ms)), at.elapsed()) }
    #[test]
    fn a_program_never_holds_us() {
        let (r, _) = sh("echo one; echo two >&2; exit 3", 5000);
        assert_eq!(r, Some((false, b"one\n".to_vec(), b"two\n".to_vec())));
        let (r, t) = sh("sleep 30 & echo here", 20_000);
        assert!(t < Duration::from_secs(3), "{t:?}");
        assert_eq!(r.unwrap().1, b"here\n");
        let (r, t) = sh("sleep 30", 300);
        assert!(r.is_none() && t < Duration::from_secs(3), "{t:?}");
        let (r, t) = sh("sleep 30 & sleep 30", 300);
        assert!(r.is_none() && t < Duration::from_secs(3), "{t:?}");
        let (r, t) = sh("yes", 700);
        assert!(r.is_none() && t < Duration::from_secs(3), "{t:?}");
    }
    #[test]
    fn what_it_says_has_a_size() {
        let (r, _) = sh("head -c 40000000 /dev/zero; echo end >&2", 20_000);
        let (good, out, err) = r.unwrap();
        assert_eq!((good, out.len(), err), (true, MOST, b"end\n".to_vec()));
        let (r, _) = sh("head -c 3000000 /dev/zero", 20_000);
        assert_eq!(r.unwrap().1.len(), 3_000_000);
    }
    #[test]
    fn a_file_is_written_whole_or_not_at_all() {
        use std::os::unix::fs::PermissionsExt;
        let d = std::env::temp_dir().join(format!("util-{}", std::process::id()));
        std::fs::create_dir_all(&d).unwrap();
        let (real, name, other) = (d.join("real"), d.join("name"), d.join("other"));
        std::fs::write(&real, "a").unwrap(); std::fs::write(&other, "mine").unwrap();
        std::fs::set_permissions(&real, std::fs::Permissions::from_mode(0o600)).unwrap();
        std::os::unix::fs::symlink(&real, &name).unwrap();
        std::os::unix::fs::symlink(&other, d.join("real.new")).unwrap();
        save(&name, b"b").unwrap();
        assert!(name.is_symlink() && read(&real.to_string_lossy()) == "b" && read(&other.to_string_lossy()) == "mine");
        assert_eq!(real.metadata().unwrap().permissions().mode() & 0o777, 0o600);
        std::os::unix::fs::symlink("/etc/passwd", d.join("far")).unwrap();
        assert!(save(&d.join("far"), b"x").is_err() && save(&d, b"x").is_err());
        assert_eq!(std::fs::read_dir(&d).unwrap().count(), 5);
        std::fs::remove_dir_all(&d).unwrap();
    }
}
