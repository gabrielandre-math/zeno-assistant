// What looks like a secret is covered before anything gathered on this computer goes to an agent.

const COVER: &str = "[hidden]";
/// Names that say their value is a secret, as a whole word or at the end of one (PGPASSWORD, githubToken).
const NAMES: [&str; 16] = ["password", "passwd", "passphrase", "passcode", "secret", "token", "apikey", "credential", "credentials", "authorization", "cookie", "psk", "senha", "contraseña", "passwort", "kennwort"];
const PAIRS: [(&str, &str); 10] = [("api", "key"), ("access", "key"), ("private", "key"), ("secret", "key"), ("encryption", "key"), ("signing", "key"), ("auth", "key"), ("account", "key"), ("session", "id"), ("recovery", "code")];
/// How the keys of known services begin.
const KEYS: [&str; 27] = ["ghp_", "gho_", "ghu_", "ghs_", "ghr_", "github_pat_", "glpat-", "sk-", "sk_live_", "sk_test_", "rk_live_", "xoxb-", "xoxp-", "xoxa-", "xoxs-", "xapp-", "AKIA", "ASIA", "AIza", "ya29.", "hf_", "npm_", "dop_v1_", "whsec_", "tskey-", "AGE-SECRET-KEY-", "SG."];

fn word(c: char) -> bool { c.is_alphanumeric() || c == '_' || c == '-' || c == '.' }
fn quote(c: char) -> bool { c == '"' || c == '\'' || c == '`' }

/// Whether a name says that its value is a secret.
fn tells(name: &str) -> bool {
    if name == "PWD" || name == "OLDPWD" { return false; }
    let (mut parts, mut low) = (vec![String::new()], false);
    for c in name.chars() {
        if c == '_' || c == '-' || c == '.' { parts.push(String::new()); low = false; continue; }
        if c.is_uppercase() && low { parts.push(String::new()); }
        low = c.is_lowercase() || c.is_ascii_digit();
        parts.last_mut().unwrap().extend(c.to_lowercase());
    }
    parts.iter().any(|p| p == "pwd" || NAMES.iter().any(|n| p.ends_with(n))) || parts.windows(2).any(|w| PAIRS.contains(&(w[0].as_str(), w[1].as_str())))
}
/// Whether a word is a key by its own looks: the start of a known one, a signed token, or a long mix nobody would write.
fn is_key(w: &str) -> bool {
    if w.len() >= 16 && KEYS.iter().any(|k| w.starts_with(k)) || w.len() >= 30 && w.starts_with("eyJ") && w.contains('.') { return true; }
    // The name of a function as the compiler writes it is as long and as mixed, and says where a program fell.
    if w.starts_with("_Z") || w.starts_with("_R") { return false; }
    let digits = w.as_bytes().windows(2).filter(|p| p[0].is_ascii_digit() != p[1].is_ascii_digit()).count();
    w.len() >= 32 && !w.contains('.') && digits >= 5 && w.chars().any(|c| c.is_ascii_uppercase()) && w.chars().any(|c| c.is_ascii_lowercase())
}

/// Where the value that starts at `i` ends: at its closing quote, or where the word does. A header goes up to the end of the line.
fn value(t: &[char], i: usize, whole: bool) -> (usize, usize) {
    let mut from = i;
    while from < t.len() && t[from] == '\\' { from += 1; }
    let shut = t.get(from).copied().filter(|c| quote(*c));
    if shut.is_some() { from += 1; }
    let mut to = from;
    while to < t.len() && t[to] != '\n' {
        let c = t[to];
        if shut.map_or(!whole && (c.is_whitespace() || ",;&|)}]<>".contains(c)) || quote(c), |q| c == q && t[to - 1] != '\\' || c == '\\' && t.get(to + 1) == Some(&q) && t[i] == '\\') { break; }
        to += 1;
    }
    (from, to)
}

/// The same text with every secret covered.
pub fn cover(text: &str) -> String {
    let t: Vec<char> = text.chars().collect();
    let has = |i: usize, s: &str| s.chars().enumerate().all(|(n, c)| t.get(i + n) == Some(&c));
    let (mut o, mut i) = (String::with_capacity(text.len()), 0);
    while i < t.len() {
        // A private key, from its first line to the last, or to the end when it was cut short.
        if has(i, "-----BEGIN ") && t[i..t.len().min(i + 60)].iter().collect::<String>().contains("PRIVATE KEY") {
            let end = (i + 11..t.len()).find(|n| has(*n, "-----END ")).and_then(|n| (n + 9..t.len()).find(|m| has(*m, "-----")).map(|m| m + 5));
            o += COVER;
            i = end.unwrap_or(t.len());
            continue;
        }
        // The password of an address: https://name:password@place
        if has(i, "://") {
            let end = (i + 3..t.len()).find(|n| t[*n].is_whitespace() || quote(t[*n]) || t[*n] == '/').unwrap_or(t.len());
            if let Some(at) = (i + 3..end).rev().find(|n| t[*n] == '@') {
                let from = (i + 3..at).find(|n| t[*n] == ':').map_or(i + 3, |n| n + 1);
                o.extend(&t[i..from]);
                o += COVER;
                i = at;
                continue;
            }
        }
        // A password as it is kept by the system: $6$salt$hash
        if t[i] == '$' && t.get(i + 1).is_some_and(char::is_ascii_alphanumeric) {
            let end = (i..t.len()).find(|n| t[*n].is_whitespace() || t[*n] == ':' || quote(t[*n])).unwrap_or(t.len());
            if end - i >= 20 && t[i..end].iter().filter(|c| **c == '$').count() >= 3 { o += COVER; i = end; continue; }
        }
        if !word(t[i]) { o.push(t[i]); i += 1; continue; }
        let end = (i..t.len()).find(|n| !word(t[*n])).unwrap_or(t.len());
        let one: String = t[i..end].iter().collect();
        let name = one.trim_matches(|c| c == '-' || c == '.');
        // What follows the name: a sign, or only a space when it is an option of a command.
        let mut n = end;
        while n < t.len() && (t[n] == '\\' || quote(t[n])) { n += 1; }
        while t.get(n) == Some(&' ') { n += 1; }
        let sign = matches!(t.get(n), Some('=' | ':')) && !has(n, "://") && !has(n, "==");
        if sign { n += 1; if t.get(n) == Some(&'>') { n += 1; } while matches!(t.get(n), Some(' ' | '\t')) { n += 1; } }
        let option = !sign && n > end && one.starts_with('-');
        let login = option && (one == "-u" || one == "--user") && { let (a, b) = value(&t, n, false); t[a..b].contains(&':') };
        let bearer = !sign && n > end && matches!(name, "Bearer" | "bearer");
        if (sign || option) && tells(name) || login || bearer || one == "-p" && o.trim_end().ends_with("sshpass") {
            let (a, b) = value(&t, n, sign && matches!(name.to_lowercase().as_str(), "authorization" | "cookie" | "set-cookie"));
            let said: String = t[a..b].iter().collect();
            if b > a && !["true", "false", "null", "none", "None", "yes", "no"].contains(&said.as_str()) {
                o.extend(&t[i..a]);
                o += COVER;
                i = b;
                continue;
            }
        }
        // `=` and `+` belong to a key too.
        let long = (end..t.len()).find(|n| !word(t[*n]) && t[*n] != '+' && t[*n] != '=').unwrap_or(t.len());
        let more = long > end && !one.contains('.') && is_key(t[i..long].iter().collect::<String>().trim_end_matches('=')) && !t[i..long - 1].iter().skip_while(|c| **c != '=').any(|c| *c != '=');
        if more || is_key(&one) { o += COVER; i = if more { long } else { end }; } else { o += &one; i = end; }
    }
    o
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn secrets_are_covered() {
        for (said, left) in [
            ("DB_PASSWORD=hunter2 npm start", "DB_PASSWORD=[hidden] npm start"),
            ("PGPASSWORD='a b c' psql", "PGPASSWORD='[hidden]' psql"),
            ("{\"apiKey\": \"abc\", \"port\": 80}", "{\"apiKey\": \"[hidden]\", \"port\": 80}"),
            ("{\\\"client_secret\\\":\\\"abc\\\",\\\"a\\\":1}", "{\\\"client_secret\\\":\\\"[hidden]\\\",\\\"a\\\":1}"),
            ("curl -H \"Authorization: Bearer abc.def\" -u me:pass https://x.y", "curl -H \"Authorization: [hidden]\" -u [hidden] https://x.y"),
            ("Set-Cookie: sid=1; Path=/\nnext", "Set-Cookie: [hidden]\nnext"),
            ("git clone https://me:tok@host/r.git", "git clone https://me:[hidden]@host/r.git"),
            ("mysql --password abc -h x", "mysql --password [hidden] -h x"),
            ("sshpass -p abc ssh x", "sshpass -p [hidden] ssh x"),
            ("found ghp_abcdefghijklmnop1234 here", "found [hidden] here"),
            ("eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.c2ln", "[hidden]"),
            ("root:$6$salt$abcdefghijklmnopqrst:19000", "root:[hidden]:19000"),
            ("k\n-----BEGIN OPENSSH PRIVATE KEY-----\nAAA\n-----END OPENSSH PRIVATE KEY-----\nz", "k\n[hidden]\nz"),
            ("-----BEGIN PRIVATE KEY-----\nAAA cut", "[hidden]"),
            ("senha: abacaxi", "senha: [hidden]"),
            ("x a9Fk2LmQ8zR4tYw7Bn3Cd6Ev1Gh5Jp0S= y", "x [hidden] y"),
        ] { assert_eq!(cover(said), left); }
    }
    #[test]
    fn what_is_not_a_secret_stays() {
        for s in [
            "40G\t/home/x/.cache\n12G\t/home/x/Work", "PWD=/home/x", "max_tokens: 4096, token_type", "asks for the password again", "token = null",
            "docker volume 3f5b1c0a9d8e7f6a5b4c3d2e1f0a9b8c7d6e5f4a3b2c1d0e9f8a7b6c5d4e3f2a", "/usr/lib/JetBrainsMonoNerdFontMono-ExtraBoldItalic.ttf",
            "core.qemu-system-x86.1000.c9b9cbbdfb234577bb5304ad218b0b73.2945549.1798770908000000.zst", "2f1c6a52-0d6c-4f5e-9b1a-7a1d5b6c7e8f", "https://themes.example.org/a@b", "a == b && c",
            "du -xh --max-depth=3 \"$HOME\" | sort -rh", "Ação: não há espaço",
            "#5  0x00007f30e4593ab4 _ZN9QtPrivate11QSlotObjectI4List7QObjectFvS2_E6invokeEiPS1_ (libQt6Core.so.6)",
        ] { assert_eq!(cover(s), s); }
    }
}
