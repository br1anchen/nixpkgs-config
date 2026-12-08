# link-view [TEXT]: open the link in TEXT in terminal-browser, in this pane.
#
# TEXT is the argument, else $LINK_VIEW_TEXT, else the clipboard. The first
# URL wins, then a www. or localhost:port address, then an existing path, then
# a bare domain such as google.com. Rex binds it to ctrl+a o and opens clicked
# links with it (config/rex/link-view-watch.lua);
# herdr binds prefix+o through link-view-split. Quitting the browser closes
# the pane.

text="${1:-${LINK_VIEW_TEXT:-}}"
if [[ -z "$text" ]]; then
  if command -v pbpaste >/dev/null 2>&1; then
    text=$(pbpaste 2>/dev/null || true)
  elif command -v wl-paste >/dev/null 2>&1; then
    text=$(wl-paste --no-newline 2>/dev/null || true)
  fi
fi

first() { grep -oE "$1" <<<"$text" | head -n 1 || true; }

target=$(first '(https?|file)://[^][:space:]<>"'\''`()]+')
if [[ -z "$target" ]]; then
  target=$(first 'www\.[^][:space:]<>"'\''`()]+')
  [[ -n "$target" ]] && target="https://$target"
fi
[[ -z "$target" ]] && target=$(first '(localhost|127\.0\.0\.1|0\.0\.0\.0|\[::1\]):[0-9]+[^][:space:]<>"'\''`()]*')
if [[ -z "$target" ]]; then
  path="${text#"${text%%[![:space:]]*}"}"
  path="${path%"${path##*[![:space:]]}"}"
  path="${path/#\~/$HOME}"
  [[ -n "$path" && -e "$path" ]] && target=$(realpath "$path")
fi
# Last, a bare domain; after the path check so flake.nix stays a file
if [[ -z "$target" ]]; then
  target=$(first '([[:alnum:]-]+\.)+[[:alpha:]]{2,}(/[^][:space:]<>"'\''`()]*)?')
  [[ -n "$target" ]] && target="https://$target"
fi
# Trailing sentence punctuation is almost never part of the link
target="${target%%[.,;:!?]}"

if [[ -z "$target" ]]; then
  printf 'link-view: no link in clipboard: %.80s\n(press a key)' "$text" >&2
  read -rsn1 -t 10 || true
  exit 1
fi

# tb-vim attaches vim keys to the browser this pane is about to open and exits with it
tb-vim --tty "$(tty)" >/dev/null 2>>"${XDG_STATE_HOME:-$HOME/.local/state}/tb-vim.log" &
exec terminal-browser open "$target"
