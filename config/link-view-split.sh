# link-view-split: herdr prefix+o. Splits the focused pane right and opens the
# link in the clipboard (copy_on_select puts selections there) with link-view.
# The pane's shell execs link-view, so quitting the browser closes the pane.

text=""
if command -v pbpaste >/dev/null 2>&1; then
  text=$(pbpaste 2>/dev/null || true)
elif command -v wl-paste >/dev/null 2>&1; then
  text=$(wl-paste --no-newline 2>/dev/null || true)
fi

pane=$(
  herdr pane split ${HERDR_ACTIVE_PANE_ID:+"$HERDR_ACTIVE_PANE_ID"} \
    --direction right --focus --env "LINK_VIEW_TEXT=$text" |
    jq -r '.result.pane.pane_id'
)
[[ -n "$pane" && "$pane" != null ]] || exit 1
herdr pane run "$pane" "exec link-view"
