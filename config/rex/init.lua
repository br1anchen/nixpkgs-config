-- Shared Rex config for macOS and Omarchy.
--
-- Mirrors config/herdr/config.toml (itself a tmux mirror), so the same keys
-- work in Rex, herdr and tmux. Prefix is herdr's ctrl+a, written as a key
-- sequence: "ctrl+a>c" is prefix then c.
-- tmux session -> rex session, tmux window -> rex tab, tmux pane -> rex pane
--
-- The server reads this file, so a remote host (blade) uses its own copy.
-- After a change: `rex config check`, then `rex config reload` on that host.
--
-- No equivalent in Rex, so not mirrored: detach, last pane, rename pane and
-- agent navigation.

local P = "ctrl+a>"

-- A split's command starts in a login shell, whose profile doesn't put the
-- nix profile on PATH (zshrc does), so commands from it need this.
local nix_bin = { (os.getenv("HOME") or "") .. "/.nix-profile/bin" }

-- Press the prefix twice to send it to the terminal
rex.bind(P .. "ctrl+a", "pane.send_key", { key = "ctrl+a" })

-- Config and help
rex.bind(P .. "r", "client.config.reload")
rex.bind(P .. "shift+/", "client.palette.toggle")

-- Panes. herdr's split_horizontal stacks panes (tmux split-window -v).
for _, key in ipairs({ P .. "h", "alt+enter" }) do
  rex.bind(key, "pane.split.down")
end
for _, key in ipairs({ P .. "v", "alt+shift+enter" }) do
  rex.bind(key, "pane.split.right")
end
rex.bind(P .. "x", "pane.close")
rex.bind(P .. "z", "pane.zoom")

local arrows = { left = "h", down = "j", up = "k", right = "l" }
for dir, vim in pairs(arrows) do
  rex.bind("ctrl+alt+" .. dir, "pane.focus." .. dir)
  rex.bind("ctrl+alt+shift+" .. dir, "pane.resize", { direction = dir })
  rex.bind(P .. "shift+" .. vim, "pane.move." .. dir)
end

-- vim-tmux-navigator style: ctrl+hjkl goes to (n)vim when it is in front,
-- and smart-splits' at_edge runs `rex focus` at its last split
local terminal = "com.superlogical.terminal"
for dir, vim in pairs(arrows) do
  rex.bind("ctrl+" .. vim, function(ctx)
    local p = rex.block.call(terminal, "process", { block_id = ctx.block_id })
    local fg = p and p.foreground and p.foreground.name or ""
    if fg:match("^n?vim$") then
      return false
    end
    rex.session.focus_direction({ session_id = ctx.session_id, direction = dir })
    return true
  end)
end

-- Like herdr's resize_mode: arrows resize until escape or enter
rex.mode("resize", { exclusive = true })
rex.bind(P .. "ctrl+r", "client.mode.enter", { name = "resize" })
for dir, vim in pairs(arrows) do
  rex.bind("resize/" .. dir, "pane.resize", { direction = dir })
  rex.bind("resize/" .. vim, "pane.resize", { direction = dir })
end
rex.bind("resize/=", "pane.balance")
rex.bind("resize/enter", "client.mode.exit")

-- Copy mode (tmux copy-mode-vi). Built-in copy/ defaults already match tmux:
-- v/V/ctrl+v select, y/enter yank, q/esc exit, hjkl w b e 0 ^ $ g G H M L,
-- ctrl+u/d/b/f/y/e, / ? n N, f F t T ; ,, o swap ends, D yank to line end.
rex.bind(P .. "[", "pane.copy_mode.enter")
rex.bind(P .. "]", "pane.paste")
rex.bind("copy/space", "pane.copy_mode.select", { mode = "char" })

-- Artifact viewer: split right, pick an HTML file from the focused pane's
-- directory, show it in terminal-browser. Quitting the browser closes the pane.
rex.bind(P .. "b", function(ctx)
  local p = rex.block.call(terminal, "process", { block_id = ctx.block_id })
  local cwd = p and p.foreground and p.foreground.cwd
  rex.session.new_split({
    session_id = ctx.session_id,
    anchor_id = ctx.block_id,
    direction = "horizontal",
    side = "after",
    focus = true,
    layout = {
      block = {
        flavor = "com.superlogical.terminal.shell",
        options = { command = { "artifact-view" }, cwd = cwd, path_prepend = nix_bin },
      },
    },
  })
  return true
end)

-- Link viewer: split right and open the link in the clipboard in
-- terminal-browser; quitting the browser closes the split. Copy on Selection
-- puts mouse selections there; in copy mode, shift+o yanks first. Clicked
-- links go through link-view-watch.lua (a `rex do` service).
rex.action({
  name = "link_view",
  title = "Open Link in Terminal Browser",
  run = function(ctx)
    rex.session.new_split({
      session_id = ctx.session_id,
      anchor_id = ctx.block_id,
      direction = "horizontal",
      side = "after",
      focus = true,
      layout = {
        block = {
          flavor = "com.superlogical.terminal.shell",
          options = { command = { "link-view" }, path_prepend = nix_bin },
        },
      },
    })
  end,
})
rex.action({
  name = "link_view_copy_mode",
  title = "Open Copy Mode Selection in Terminal Browser",
  run = function()
    rex.client.queue("pane.copy_mode.yank")
    rex.client.queue("link_view")
  end,
})
rex.bind(P .. "o", "link_view")
rex.bind("copy/shift+o", "link_view_copy_mode")

-- Windows -> tabs
rex.bind(P .. "c", "client.tab.new")
rex.bind(P .. ",", "client.tab.rename")
rex.bind(P .. "k", "client.tab.close")
rex.bind(P .. "w", "client.sidebar.filter.focus") -- tmux choose-window
for i = 1, 9 do
  rex.bind(P .. i, "client.tab.goto", { index = i })
  rex.bind("alt+" .. i, "client.tab.goto", { index = i })
end
for _, key in ipairs({ P .. "p", "alt+left" }) do
  rex.bind(key, "client.tab.previous")
end
for _, key in ipairs({ P .. "n", "alt+right" }) do
  rex.bind(key, "client.tab.next")
end
rex.bind("alt+shift+left", "client.tab.move.backward")
rex.bind("alt+shift+right", "client.tab.move.forward")

-- Sessions -> sessions
rex.bind(P .. "shift+c", "session.new")
rex.bind(P .. "shift+r", "session.rename")
rex.bind(P .. "q", "session.close")
rex.bind(P .. "s", "session.switch") -- tmux choose-session
rex.bind(P .. "a", "pane.view_activity") -- agents by state, type to filter
for _, key in ipairs({ P .. "shift+p", "alt+up" }) do
  rex.bind(key, "session.previous")
end
for _, key in ipairs({ P .. "shift+n", "alt+down" }) do
  rex.bind(key, "session.next")
end

-- pstack actions (kitchen/pair/trio/fleet/sync) from the checkout
-- home-manager/pstack.nix links at ~/.local/share/pstack. Skipped when absent.
local pstack = (os.getenv("HOME") or "") .. "/.local/share/pstack"
local f = io.open(pstack .. "/plugins/rex/pstack.lua")
if f then
  f:close()
  dofile(pstack .. "/plugins/rex/pstack.lua")(pstack)
end
