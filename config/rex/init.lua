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
end

-- Move a pane: prefix shift+hjkl. With a pane on that side, Rex's own move
-- trades places with it. With none, the pane leaves its split and becomes a
-- new split on that side of the pane it sat beside, so a right pane can go
-- below when nothing is below yet.
local function panes(node, sibling, out)
  if node.block_id then
    out[#out + 1] = { id = node.block_id, rect = node.rect, sibling = sibling }
  elseif node.split then
    panes(node.split.before, node.split.after, out)
    panes(node.split.after, node.split.before, out)
  end
  return out
end

-- rect is { x, y, width, height } as fractions of the window
local function beside(a, b, dir)
  local eps = 0.01
  local ax, ay, aw, ah = a[1], a[2], a[3], a[4]
  local bx, by, bw, bh = b[1], b[2], b[3], b[4]
  local rows = by < ay + ah - eps and by + bh > ay + eps
  local cols = bx < ax + aw - eps and bx + bw > ax + eps
  if dir == "right" then
    return rows and math.abs(bx - (ax + aw)) < eps
  elseif dir == "left" then
    return rows and math.abs(bx + bw - ax) < eps
  elseif dir == "down" then
    return cols and math.abs(by - (ay + ah)) < eps
  end
  return cols and math.abs(by + bh - ay) < eps
end

-- Returns what the move would do: "swap", or the pane to split beside.
local function move_target(view, block_id, dir)
  for _, window in ipairs(view.windows or {}) do
    for _, layer in ipairs(window.layers or {}) do
      local all = layer.kind == "tiled" and panes(layer.layout, nil, {}) or {}
      local me
      for _, pane in ipairs(all) do
        if pane.id == block_id then
          me = pane
        end
      end
      if me then
        for _, pane in ipairs(all) do
          if pane.id ~= block_id and beside(me.rect, pane.rect, dir) then
            return "swap"
          end
        end
        local anchor, best
        for _, pane in ipairs(me.sibling and panes(me.sibling, nil, {}) or {}) do
          local dx = pane.rect[1] + pane.rect[3] / 2 - (me.rect[1] + me.rect[3] / 2)
          local dy = pane.rect[2] + pane.rect[4] / 2 - (me.rect[2] + me.rect[4] / 2)
          if not best or dx * dx + dy * dy < best then
            anchor, best = pane.id, dx * dx + dy * dy
          end
        end
        return anchor
      end
    end
  end
end

-- Named actions, not bound functions: rex.client.queue only runs from an
-- action.
for dir, vim in pairs(arrows) do
  rex.action({
    name = "move_pane_" .. dir,
    title = "Move Pane " .. dir:sub(1, 1):upper() .. dir:sub(2) .. " (or Split There)",
    run = function(ctx)
      local view = rex.session.view({ session_id = ctx.session_id })
      local target = view and move_target(view, ctx.block_id, dir)
      if target == "swap" then
        rex.client.queue("pane.move." .. dir)
      elseif target then
        rex.session.move_block({
          session_id = ctx.session_id,
          block_id = ctx.block_id,
          anchor_block_id = target,
          direction = (dir == "left" or dir == "right") and "horizontal" or "vertical",
          side = (dir == "left" or dir == "up") and "before" or "after",
        })
      end
    end,
  })
  rex.bind(P .. "shift+" .. vim, "move_pane_" .. dir)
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
