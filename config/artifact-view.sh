# artifact-view [PATH|URL]: show an HTML artifact in terminal-browser, in this pane.
#
# With no argument, fzf picks from HTML/SVG files under the current directory
# and Claude Code's scratchpads (/tmp/claude-$UID), newest first. Rex binds it
# to ctrl+a b (new split), herdr to prefix+b (zoomed pane); quitting the
# browser closes the pane.

target="${1:-}"

if [[ -z "$target" ]]; then
  roots=("$PWD")
  scratch="/tmp/claude-$(id -u)"
  [[ -d "$scratch" ]] && roots+=("$scratch")

  target=$(
    fd --type f --extension html --extension htm --extension svg \
      --exclude node_modules --exclude .git --follow . "${roots[@]}" -0 2>/dev/null |
      xargs -0 ls -t 2>/dev/null |
      head -n 500 |
      fzf --prompt 'artifact> ' --no-sort --scheme=path
  ) || exit 0
  [[ -n "$target" ]] || exit 0
fi

[[ -e "$target" ]] && target=$(realpath "$target")

# terminal-browser takes paths, URLs and host:port alike
# tb-vim attaches vim keys to the browser this pane is about to open and exits with it
tb-vim --tty "$(tty)" >/dev/null 2>>"${XDG_STATE_HOME:-$HOME/.local/state}/tb-vim.log" &
exec terminal-browser open "$target"
