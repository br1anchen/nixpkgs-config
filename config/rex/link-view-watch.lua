-- link-view watcher: opens a clicked link in a terminal-browser split.
-- rex.on only works in `rex do` scripts, never init.lua, so this runs as a
-- service (home-manager/rex.nix) with --all.

local home = os.getenv("HOME") or ""

local function open_split(ctx, url)
  rex.session.new_split({
    session_id = ctx.session_id,
    anchor_id = ctx.block_id,
    direction = "horizontal",
    side = "after",
    focus = true,
    layout = {
      block = {
        flavor = "com.superlogical.terminal.shell",
        options = { command = { "link-view", url }, path_prepend = { home .. "/.nix-profile/bin" } },
      },
    },
  })
end

rex.on("terminal.url_clicked", function(ctx, ev)
  if ev.url and ev.url:match("^https?://") then
    open_split(ctx, ev.url)
  end
end)
