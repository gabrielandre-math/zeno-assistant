// The program behind the assistant. Each subcommand does one job and leaves, except `guard`, which watches.
mod assistant;
mod connector;
mod figure;
mod guard;
mod history;
mod evidence;
mod hush;
mod load;
mod machine;
mod measure;
mod nvml;
mod repair;
mod root;
mod running;
mod sentinel;
mod standard;
mod team;
mod util;

fn main() {
    let words: Vec<String> = std::env::args_os().skip(1).map(|a| a.to_string_lossy().into_owned()).collect();
    let rest = words.get(1..).unwrap_or(&[]);
    std::process::exit(match words.first().map(String::as_str) {
        Some("guard") => guard::run(rest),
        Some("repair") => repair::run(rest),
        Some("team") => team::run(rest),
        Some("sentinel") => sentinel::run(rest),
        Some("version") => { println!("{}", env!("CARGO_PKG_VERSION")); 0 }
        _ => {
            eprintln!("usage: zeno-core guard | repair ... | team ... | sentinel ... | version");
            2
        }
    });
}
