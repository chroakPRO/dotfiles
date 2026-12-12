rex.mode("repeat", { exclusive = true })
rex.bind("=>r", "client.mode.enter", { name = "repeat" })
rex.bind("repeat/enter", "client.mode.exit")
rex.bind("repeat/escape", "client.mode.exit")

rex.bind("=>=", "pane.send_key", { key = "=" })
rex.bind("=>c", "client.tab.new")
rex.bind("=>v", "pane.split", { direction = "right" })
rex.bind("=>b", "pane.split", { direction = "down" })
rex.bind("=>h", "pane.focus", { direction = "left" })
rex.bind("repeat/h", "pane.focus", { direction = "left" })
rex.bind("=>j", "pane.focus", { direction = "down" })
rex.bind("repeat/j", "pane.focus", { direction = "down" })
rex.bind("=>k", "pane.focus", { direction = "up" })
rex.bind("repeat/k", "pane.focus", { direction = "up" })
rex.bind("=>l", "pane.focus", { direction = "right" })
rex.bind("repeat/l", "pane.focus", { direction = "right" })
-- [Equal] is the ´ key on Swedish layouts; bound physically since ´ is a dead key
rex.bind("[Equal]>h", "pane.focus", { direction = "left" })
rex.bind("[Equal]>j", "pane.focus", { direction = "down" })
rex.bind("[Equal]>k", "pane.focus", { direction = "up" })
rex.bind("[Equal]>l", "pane.focus", { direction = "right" })
rex.bind("[Equal]>f", "pane.zoom")

-- >>> rex-agent-restore >>>
local ok_rar, rar = pcall(require, "rex_agent_restore")
if ok_rar and type(rar) == "table" then rar.setup({ bin = "/opt/homebrew/bin/rex-agent-restore" }) end
-- <<< rex-agent-restore <<<

-- >>> md-viewer: Cmd-F binding (managed by md-viewer setup; edits are replaced) >>>
local function md_viewer_pane(block)
  if block == nil then return false end
  local terminal = "com.superlogical.terminal"
  local process = rex.block.call(terminal, "process", { block_id = block })
  if process ~= nil then
    return process.foreground ~= nil and process.foreground.name == "md-viewer"
  end
  local listed = rex.session.list_blocks{}
  for _, entry in ipairs((listed or {}).blocks or {}) do
    if entry.block_id == block then return entry.label == "md-viewer" end
  end
  return false
end

rex.action{
  name = "md_viewer_find",
  title = "Find (md-viewer aware)",
  description = "Opens md-viewer's find in an md-viewer pane and Rex's Find everywhere else.",
  run = function(ctx, args)
    if md_viewer_pane(ctx.block_id) then
      local _, err = rex.block.call(
        "com.superlogical.terminal", "write", { block_id = ctx.block_id, data = "\27[102;9u" })
      if err == nil then return { target = "md-viewer" } end
    end
    rex.client.queue("client.find.open")
    return { target = "rex" }
  end,
}

rex.bind("cmd+f", "md_viewer_find")
-- <<< md-viewer <<<

-- >>> sshpick >>>
-- Cmd-Shift-S opens the SSH host picker in a floating Rex pane.
local function sshpick_popups(ctx)
  rex.call("session.attach", { session_id = ctx.session_id })
  local view = rex.call("session.view", { session_id = ctx.session_id }) or {}
  local win
  for _, w in ipairs(view.windows or {}) do
    if w.window_id == view.active_window_id and not win then win = w end
    for _, layer in ipairs(w.layers or {}) do
      for _, b in ipairs(layer.blocks or {}) do
        if b.block_id == ctx.block_id then win = w end
      end
    end
  end
  local found = {}
  for _, layer in ipairs((win and win.layers) or {}) do
    for _, b in ipairs(layer.blocks or {}) do
      if layer.kind == "floating" and b.label == "sshpick" then
        table.insert(found, layer.layer_id)
        break
      end
    end
  end
  return found
end

rex.action{
  name = "sshpick",
  title = "SSH: Pick Host",
  keywords = "ssh connect host",
  run = function(ctx)
    local open = sshpick_popups(ctx)
    if #open > 0 then
      for _, id in ipairs(open) do
        rex.call("session.close_layer", { session_id = ctx.session_id, layer_id = id })
      end
      return
    end
    local _, err = rex.session.new_layer{
      bounds = { 0.15, 0.12, 0.7, 0.7 },
      focus = true,
      layout = rex.layout.block{
        flavor = "com.superlogical.terminal.shell",
        label = "sshpick",
        options = { command = { os.getenv("HOME") .. "/.local/bin/sshpick", "--here" } },
      },
    }
    if err then rex.log("error", "sshpick: " .. err) end
  end,
}
rex.bind("cmd+shift+s", "sshpick")
-- <<< sshpick <<<

require("rexweb").setup{}

-- >>> lazy.rex >>>
local rex_config = assert(package.path:match("^(.-)%?%.lua;"), "cannot locate Rex config")
package.path = rex_config .. "lua/?.lua;" .. rex_config .. "lua/?/init.lua;" .. package.path
require("config.lazy")
-- <<< lazy.rex <<<

-- >>> rustpad >>>
-- Rustpad keys (Shift-Cmd-Y/U/I) live in dotfiles: rustpad/.config/rex/lua/rustpad.lua
local ok_rp, err_rp = pcall(dofile, os.getenv("HOME") .. "/.config/rex/lua/rustpad.lua")
if not ok_rp then rex.log("error", "rustpad: " .. tostring(err_rp)) end
-- <<< rustpad <<<
