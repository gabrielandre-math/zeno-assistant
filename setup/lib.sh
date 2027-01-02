# What install, uninstall and doctor share. Loaded by them, never run by itself.
name=zeno title="Zeno Assistant" id=io.github.gabrielandre-math.zeno-assistant
omarchy=${OMARCHY_PATH:-/usr/share/omarchy}
export OMARCHY_PATH=$omarchy             # not set when one comes in through ssh
config=$HOME/.config
own=$config/omarchy/$name                 # settings and the Hyprland files
share=$HOME/.local/share/$name            # windows and programs
state=$HOME/.local/state/$name
cache=$HOME/.cache/$name
bin=$HOME/.local/bin
plugins=$config/omarchy/plugins
kept=$state/install                       # what was here before, and what was added
command=$bin/$name

bold=$'\e[1m' dim=$'\e[2m' red=$'\e[31m' green=$'\e[32m' yellow=$'\e[33m' plain=$'\e[0m'
[[ -t 1 && -z ${NO_COLOR:-} ]] || bold= dim= red= green= yellow= plain=
head_() { printf '\n%s%s%s\n' "$bold" "$*" "$plain"; }
say() { printf '  %s\n' "$*"; }
warn() { printf '  %s%s%s\n' "$yellow" "$*" "$plain"; }
die() { printf '%s%s%s\n' "$red" "$*" "$plain" >&2; exit 1; }
has() { command -v "$1" >/dev/null 2>&1; }
short() { printf '%s' "${1/#"$HOME"/\~}"; }

# A yes or no question. With --yes the answer is the one given as second argument ("y" when missing).
ask() {
  local usual=${2:-y} answer
  if [[ -n ${yes:-} ]]; then [[ $usual == y ]]; return; fi
  [[ -t 0 ]] || die "There is nobody to ask. Run it in a terminal, or with --yes."
  if has gum; then
    if [[ $usual == y ]]; then gum confirm "$1"; else gum confirm --default=false "$1"; fi
    return
  fi
  read -rp "$1 [$([[ $usual == y ]] && echo Y/n || echo y/N)] " answer
  answer=${answer:-$usual}
  [[ ${answer,,} == y* ]]
}

# ---- where we write
# Nothing is written through a link. What we put in a folder is first made beside it under a random name, and then takes the name: a link that
# had that name is replaced, and what it led to is not touched.
tell_links() { # files: says which ones are links, before they change
  local f; for f; do [[ ! -L $f ]] || say "$(short "$f") is a link to $(readlink -- "$f"). A file takes its place, what it leads to stays as it is, and the link comes back when you uninstall."; done
}
home=$(realpath -e -- "$HOME") named=$(realpath -ms -- "$HOME")
meant() { # where a name of your home is, when neither it nor a folder above it leads elsewhere
  local at; at=$(realpath -ms -- "$1"); printf '%s%s' "$home" "${at#"$named"}"
}
yours() { # a folder that is yours, not open to everyone, and at the place its name says
  local d; d=$(realpath -e -- "$1" 2>/dev/null) && [[ $d == "$(meant "$1")" && -d $d && -O $d && $(stat -c %A -- "$d") != ????????w* ]]
}
# Before anything changes: the folders of ours are folders, never links, and the ones of yours are yours.
check_places() {
  local d
  for d in "$own" "$share" "$state" "$kept" "$kept"/* "$cache" "$cache"/* "$plugins/$id"-*; do
    [[ -L $d ]] && die "$(short "$d") is a link to $(readlink -- "$d"). That place is for files of $title only. Nothing was changed."
  done
  for d in "$HOME" "$config" "$config"/{omarchy,hypr,gtk-3.0,gtk-4.0,systemd} "$plugins" "$bin" "$HOME"/.local/{share,state} "$HOME/.cache"; do
    [[ -e $d || -L $d ]] || continue
    [[ $(realpath -m -- "$d") == "$(meant "$d")" ]] ||
      die "$(short "$d") is a link, or is inside one, and leads to $(realpath -m -- "$d"). $title only writes in the folder that has that name. Put the folder itself there and run it again. Nothing was changed."
    yours "$d" || die "$(short "$d") has to be a folder of yours, and not open to everyone. Nothing was changed."
  done
}
# A copy of a file, or of a link, in the place of whatever has that name.
copy() { # source, target
  local new done=
  yours "$(dirname -- "$2")" && new=$(mktemp -d "$(dirname -- "$2")/.$name.XXXXXX") || { warn "Left alone: $(short "$2")"; return 1; }
  cp -pP -- "$1" "$new/it" && mv -fT -- "$new/it" "$2" && done=y
  rm -rf -- "$new"
  [[ -n $done ]]
}
put() { # file, permissions (the ones it has, when missing): writes it from the standard input
  local new done=
  yours "$(dirname -- "$1")" && new=$(mktemp "$(dirname -- "$1")/.$name.XXXXXX") || { warn "Left alone: $(short "$1")"; return 1; }
  cat >"$new" && chmod "${2:-$(stat -Lc %a -- "$1" 2>/dev/null || echo 644)}" "$new" && mv -fT -- "$new" "$1" && done=y
  [[ -n $done ]] || rm -f -- "$new"
  [[ -n $done ]]
}

# ---- the record: a copy of every file that was here before, the links that were files, and the names of the ones that were not here
keep() { # file
  local at=${1#"$HOME"/}
  [[ -e $kept/before/$at || -L $kept/links/$at ]] && return
  grep -qxF -- "$at" "$kept/made" 2>/dev/null && return
  if [[ -e $1 && ! -f $1 ]]; then warn "Left alone, because it is not a file: $(short "$1")"; return 1; fi
  folder "$(dirname -- "$1")" || return 1
  if [[ -L $1 ]]; then
    mkdir -p "$(dirname -- "$kept/links/$at")"
    cp -P -- "$1" "$kept/links/$at"
  fi
  if [[ -e $1 ]]; then
    mkdir -p "$(dirname -- "$kept/before/$at")"
    cp -pL -- "$1" "$kept/before/$at" # what it said, to know later if you changed it
  else
    printf '%s\n' "$at" >>"$kept/made"
  fi
}
folder() { # makes a folder, and remembers each one that was not here
  local d=$1 new=()
  while [[ ! -d $d ]]; do new=("$d" "${new[@]}"); d=$(dirname -- "$d"); done
  yours "$d" && mkdir -p -- "$1" "$kept" || { warn "Left alone: $(short "$1")"; return 1; }
  for d in "${new[@]}"; do [[ $d == "$state"* ]] || printf '%s\n' "${d#"$HOME"/}" >>"$kept/folders"; done
}
# Writes a file from the standard input, only when it says something else.
write() {
  local text
  text=$(mktemp "$kept/.text.XXXXXX") && cat >"$text"
  if keep "$1" && ! { [[ -f $1 ]] && cmp -s -- "$text" "$1"; }; then
    put "$1" <"$text"
  fi
  rm -f -- "$text"
}
place() { # source, target: one file of ours in a folder that is not ours
  write "$2" <"$1"
  [[ -x $1 && -f $2 && ! -L $2 ]] && chmod 755 -- "$2"
  return 0
}
# Copies a folder of ours over another one, touching only what differs: open windows read from there.
# What an earlier version put there and this one does not have goes away. A file that you put there stays, and so does a folder that you linked.
mirror() { # source, target
  local from=$1 to=$2 at=${2#"$HOME"/} f new linked
  [[ ! -L $to ]] && folder "$to" && new=$(mktemp -d "$to/.$name.XXXXXX") || { warn "Left alone: $(short "$to")"; return 1; }
  mapfile -t linked < <(find "$to" -type l -xtype d -printf '%P\n')
  for f in "${linked[@]}"; do [[ ! -d $from/$f ]] || warn "Left alone, because it is a link to another folder: $(short "$to/$f")"; done
  while IFS= read -r -d '' f; do
    cmp -s -- "$from/$f" "$to/$f" && [[ ! -x $from/$f || -x $to/$f ]] && continue
    through "$f" && continue
    mkdir -p -- "$(dirname -- "$to/$f")" && cp -- "$from/$f" "$new/it" && mv -fT -- "$new/it" "$to/$f" || warn "Left alone: $(short "$to/$f")"
  done < <(cd "$from" && find . -type f -printf '%P\0')
  while IFS= read -r f; do
    [[ $f == "$at"/* && ! -e $from/${f#"$at"/} && -f $HOME/$f ]] && ! through "${f#"$at"/}" || continue
    rm -f -- "$HOME/$f" && rmdir --ignore-fail-on-non-empty -- "$(dirname -- "$HOME/$f")"
  done < <(cat "$kept/ours" 2>/dev/null)
  rm -rf -- "$new"
  { grep -vF -- "$at/" "$kept/ours" 2>/dev/null; (cd "$from" && find . -type f -printf "$at/%P\n"); } | put "$kept/ours"
}
through() { local l; for l in "${linked[@]}"; do [[ $1 == "$l" || $1 == "$l"/* ]] && return; done; return 1; } # is it inside a folder that is a link?
link() { # target, name
  [[ -L $2 && $(readlink -- "$2") == "$1" ]] && { grep -qxF -- "${2#"$HOME"/}" "$kept/made" 2>/dev/null || [[ -L $kept/links/${2#"$HOME"/} ]]; } && return
  keep "$2" && ln -sfnT -- "$1" "$2"
}

# ---- our lines in files that are not ours
# The text of a file without what we put there: lines that end in our mark, and blocks from "<mark> name ..." to "end name".
without() {
  awk -v n="$name" '
    inside { if ($0 ~ "end " n "( cards)?( \\*/)?$") inside = 0; next }
    $0 ~ "^(#|--|/\\*) " n "( cards)?:" { inside = 1; next }
    $0 ~ "(--|#) " n "$" { next }
    { print }' "$1"
}
same_json() { [[ -s $1 && -s $2 ]] && [[ $(jq -S . "$1" 2>/dev/null) == "$(jq -S . "$2" 2>/dev/null)" ]]; }

running() { [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] && hyprctl version >/dev/null 2>&1; }
# The shell keeps the code it has read until it starts again, so an update is only seen after that. Nothing happens when the code is
# the same as last time, and it does not start again under a locked screen.
renew_shell() { # folders of code...
  local now; now=$(find "$@" -type f -not -path '*/.git/*' -print0 2>/dev/null | sort -z | xargs -0 cat | cksum)
  if [[ -n $again && $now != "$(cat "$kept/code" 2>/dev/null)" ]] && running; then
    omarchy-restart-shell >/dev/null 2>&1 || { say "To see what is new in the bar: omarchy restart shell"; return; }
  fi
  echo "$now" | put "$kept/code"
}
version_of() { pacman -Q "$1" 2>/dev/null | awk '{ print $2 }'; }
older() { [[ $1 != "$2" && $(printf '%s\n' "$1" "$2" | sort -V | head -1) == "$1" ]]; } # a, b: is a older than b?
part() { grep -qx "$1" "$kept/parts" 2>/dev/null; }
