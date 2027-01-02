![A conversation with an answer waiting for approval and a chart, and the card on the wallpaper](preview.webp)

# Zeno Assistant

One conversation for the coding agents that you already have in [Omarchy](https://omarchy.org). It answers, shares the work among the accounts you allow, looks after the computer, and tells you what matters in your mail, calendar and projects.

It is off until you turn it on. It asks before anything is sent, and leaves with one command.

[Install](#install) | [How to use it](#how-to-use-it) | [What it may do](#what-it-may-do) | [How to leave](#how-to-leave) | [Privacy](#privacy) | [Limits](#limits)

## See it

![The card goes through what came, a click opens the conversation, and it goes back into the card](docs/images/moving.webp)

| | |
|---|---|
| ![The card on the wallpaper](docs/images/card.webp)<br>**On the wallpaper.** One thing at a time. It opens when something new comes, and folds into a line. | ![A notice in the corner](docs/images/notice.webp)<br>**A notice.** Answer it right there. |

## Install

You need Omarchy 4.6 or newer, with Hyprland 0.57 or newer.

```bash
git clone https://github.com/gabrielandre-math/zeno-assistant
cd zeno-assistant
./install
```

Or bring it as a plugin, and click the button "Set up Zeno Assistant" that appears in the bar:

```bash
omarchy plugin add https://github.com/gabrielandre-math/zeno-assistant --enable
```

The installer shows what will change and asks before it starts. To only read the list:

```bash
./install --dry-run
```

`./install --no-watch` leaves out what looks after the computer in the background.

### What it needs

| | |
|---|---|
| Rust | A small program is compiled on your computer. If Rust is not there, the installer offers the package `rust` |
| An agent signed in to Omarchy | One that can work without a terminal. [plugin/agents.json](plugin/agents.json) says which ones, and how each is called |
| `grim`, `slurp`, `wl-clipboard` | Only to ask about the screen or the selected text. They come with Omarchy |

`zeno doctor` says what is missing. It changes nothing and sends nothing.

### What changes in your files

- `~/.config/hypr/hyprland.lua` gets one line, for the glass and the keys.
- `~/.config/omarchy/shell.json` gets the mark in the bar, through `omarchy bar put`.
- The crash watcher of Omarchy, `omarchy-crash-watch.service`, runs the program of Zeno Assistant instead. This is the part that `--no-watch` leaves out.

A copy of each one is kept first. When one of them is a link, a file takes its place, what it leads to is not changed, and the uninstall puts the link back. The rest lives in folders of its own. If you have already given one of its keys another job, the installer asks before taking it.

## How to use it

Click the mark in the bar. The first time it opens the settings: turn it on and pick the accounts. After that a click opens the conversation, and the right button opens the settings.

| Keys | What happens |
|---|---|
| `SUPER` `U` | The conversation |
| `SUPER` `SHIFT` `U` | Ask about the selected text |
| `SUPER` `ALT` `U` | Ask about a piece of the screen |
| `CTRL` `ENTER`, in the conversation | Approve what is waiting |

From a terminal:

```bash
make 2>&1 | zeno ask input
zeno ask files report.pdf notes/
zeno --help
```

Things to ask:

- "What do I have to answer today?"
- "Every Friday at five, tell me what I left open"
- "Tell me when the build of my pull request ends"
- "Which programs take the most memory, against yesterday?"

When an answer is easier to see than to read, it comes as a chart or a table. Close the conversation and it keeps working. The mark in the bar and the card show how it goes.

![An e-mail waiting for approval, and an answer with a chart](docs/images/conversation.webp)

## What it may do

You decide, in the settings:

- **Accounts.** Pick the ones that work for it, at most one of each company. The others are never touched.
- **Models.** The smallest one that does each request, or a more capable one.
- **Reach on this computer.** With "Propose only" it looks, explains and changes only the look of the desktop. With "Do it" it carries out what you type, with your own reach as a user. What starts by itself never has this reach.
- **The password of the computer.** An agent never gets to run a command of its own as the administrator. It can only ask for one of the operations below. The name of each service and package is checked on this computer when it is proposed and again when it runs, there is no shell, and the system shows the exact line before it asks for your password. Any other command is only shown, with a button that copies it, for you to run in a terminal if you agree.

| Operation | When |
|---|---|
| `systemctl restart`, `start`, `reset-failed` of a service that is already meant to run, and `daemon-reload` | Proposed by an agent, after you press Apply |
| `pacman -S` of packages that your repositories have, by name | The same |
| `paccache -rk1` to `-rk3`, `journalctl --vacuum-size` from 100 MB and `--vacuum-time` from 7 days | The same |

Nothing goes further than this list, whoever asks. To stop, enable or disable a service, or to remove a package, the answer shows the exact command and a button that copies it, and you run it yourself in a terminal.

Left out of all of them: the services that hold the session and the password. Remote access and the firewall can only be restarted, and only when they are already meant to run.
- **Sending, creating and deleting in your services** always waits. You see exactly what goes out, you can edit it, and nothing is sent before you approve.

![The accounts, the reach and the subjects it takes care of](docs/images/settings.webp)

**Connections.** 1,316 services are listed in Settings, by subject and with a search: Gmail, Google Calendar and Drive, Jira, GitHub, Notion, Linear, Slack, Figma, Zoom, Spotify and the rest. Most connect at their own address, which answered on January 1, 2027. Some only connect on the site of your agent, and the button opens that page. Any other address that speaks MCP works too. You sign in on the site of the service, and the program of your agent keeps the sign-in. Each one is off, used when you ask, or also allowed to tell you things.

![The brief of the day, what it remembers and the connections](docs/images/connections.webp)

Routines and lookouts are listed in the settings, where you can stop each one. A brief of the day comes when you arrive, if you want it.

## The computer

It keeps a record of use, temperatures, fans and disk for 30 days, on your disk only. The Health page shows it and says what is out of the ordinary for this computer.

![A score and the graphs of the day](docs/images/health.webp)

A small program looks at the computer every 15 seconds. It calls no agent, and speaks only when something stays out of the ordinary: memory running short, a program that keeps growing, a disk that fills up, a service that stopped, heat with little to do, a mistake in the Hyprland settings that you have just saved.

When a program crashes, it is opened again and the notice leaves by itself. If you gave crashes to an account, it looks for the cause. What it changes in your settings is copied first, and goes back if the check afterwards finds something worse.

Each kind of notice has a switch, and each notice has a "Don't tell me again".

## How to leave

```bash
zeno uninstall
```

Your configuration files go back to what they were, and what you changed in them since then stays. Everything that was added goes to the trash, in one folder. If it came with `omarchy plugin add`, finish with:

```bash
omarchy plugin remove io.github.gabrielandre-math.zeno-assistant
```

## Privacy

There is no telemetry. The conversation, the notes and the record of the computer stay in `~/.local/state/zeno`.

- The account that does a job receives what you asked and the facts about it: names of programs, windows and files, parts of the system log and, for a crash, its stack. It goes to the company behind that account. About the disk, it receives the folder you named, or only sums: a job that runs by itself never gets the name of a folder, and when you ask about the whole computer a word like `name_1` goes in the place of each name, which is put back on your screen. When a question runs out of time, what was found until then goes as numbers, without the text of files, logs or pages, and only with the names listed in `core/src/standard.rs`: folders of the system and programs, services and packages that everybody knows.
- While it works, an agent can read files of yours to find the cause. It is told to leave passwords, keys, browser profiles and messages alone.
- The services you connect are read through the account you connected them to.
- Codes and passwords in notifications are masked before the assistant sees them.
- Each agent's own program does the signing in. Zeno Assistant never sees a password or a token, and never hands a job to another account because a limit ended.
- The installer downloads the Rust libraries listed in `core/Cargo.lock`.

## Limits

- It is made for Omarchy 4.6 and Hyprland 0.57. It does not run on other desktops.
- I use it on one computer, with an NVIDIA card and two screens. If yours is different, your report helps a lot.
- An agent can be wrong. Read what it proposes before you approve it.
- The interface is in 40 languages and follows the one of Omarchy. The translations were not read by native speakers yet: if one is wrong, open an issue.
- [Skerry](https://github.com/gabrielandre-math/skerry) already has this assistant inside. Use one or the other.

## License

The code is [MIT](LICENSE). The logos of the services and the photo in the pictures have their own terms, in [CREDITS.md](CREDITS.md).
