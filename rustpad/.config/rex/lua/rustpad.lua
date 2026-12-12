-- Rustpad keys for Rex. Loaded from ~/.config/rex/init.lua; lives in dotfiles (rustpad package).
-- Shift-Cmd-U pastes the pad into the pane, Shift-Cmd-Y pushes the clipboard to it,
-- Shift-Cmd-I picks which pad. Uses ~/.local/bin/rp, whose background helper keeps
-- the pad connected so both keys answer in well under a second.
-- Feedback is a sound (Glass = done, Basso = failed); errors also show in the palette.
local RP = os.getenv("HOME") .. "/.local/bin/rp"
local PAD_FILE = os.getenv("HOME") .. "/.config/rp/pad"
local UTF8 = { env = { LANG = "en_US.UTF-8" } } -- or pbcopy/pbpaste turn non-ASCII into ?

local function rp_sound(name)
  rex.exec.start({ "afplay", "/System/Library/Sounds/" .. name .. ".aiff" }, { detach = true })
end

local function rp_fail(text)
  rp_sound("Basso")
  text = (text or "failed"):gsub("^rp: ", ""):gsub("%s+$", "")
  rex.ui.pick{ title = "Rustpad", items = { { id = "ok", title = text } }, timeout = 60 }
end

-- Pick a pad rp has used (current one first) or type a new one, and save it.
-- Returns true when one was saved.
local function rp_ask_pad()
  local items, current = {}, nil
  local list = rex.exec({ RP, "pads" })
  for line in ((list and list.ok and list.stdout) or ""):gmatch("[^\n]+") do
    local mark, url = line:match("^(.) (%S+)")
    if url then
      local locked = line:find("(encrypted)", 1, true) ~= nil
      local item = { id = url, title = url:match("#(.+)$") or url,
        subtitle = locked and (url .. "  ·  encrypted") or url }
      if mark == "*" then current, item.detail = item, "current" else table.insert(items, item) end
    end
  end
  table.insert(items, 1, { id = "\0secret", title = "New secret pad",
    subtitle = "Encrypted; secret link copied to the clipboard, send it privately" })
  table.insert(items, 1, { id = "\0new", title = "New private pad",
    subtitle = "Random, unguessable link; copied to the clipboard" })
  if current then table.insert(items, 1, current) end
  local choice = rex.ui.pick{
    title = "Rustpad pad",
    placeholder = current and ("Current: " .. current.title .. ". Pick another or type a new name") or "Type a pad name, e.g. eken1337",
    items = items,
    allow_other = true,
  }
  local pad = type(choice) == "table" and choice.text or choice
  if not pad or pad == "" then return false end
  local r
  if pad == "\0new" or pad == "\0secret" then
    r = rex.exec(pad == "\0new" and { RP, "new" } or { RP, "new", "--secret" })
    if r and r.ok then rex.exec({ "pbcopy" }, { stdin = (r.stdout:gsub("%s+$", "")), env = UTF8.env }) end
  else
    r = rex.exec({ RP, "use", pad })
  end
  if not (r and r.ok) then rp_fail(r and r.stderr) return false end
  rex.exec.start({ RP, "pull" }, { detach = true, stdout = false, stderr = false }) -- connect it now
  return true
end

local function rp_have_pad()
  local f = io.open(PAD_FILE, "r")
  if f then f:close() return true end
  return rp_ask_pad()
end

rex.action{
  name = "rustpad_pull",
  title = "Rustpad: Paste Pad",
  keywords = "rustpad pad pull paste",
  run = function()
    if not rp_have_pad() then return end
    local r = rex.exec({ RP, "pull" }, { timeout = 20 })
    if not (r and r.ok) then return rp_fail(r and r.stderr) end
    if r.stdout == "" then return rp_fail("The pad is empty") end
    rex.exec({ "pbcopy" }, { stdin = r.stdout, env = UTF8.env })
    rex.client.queue("pane.paste")
  end,
}

rex.action{
  name = "rustpad_push",
  title = "Rustpad: Push Clipboard to Pad",
  keywords = "rustpad pad push copy upload",
  run = function()
    local clip = rex.exec({ "pbpaste" }, UTF8)
    if not (clip and clip.ok) or clip.stdout == "" then return rp_fail("The clipboard is empty") end
    if not rp_have_pad() then return end
    local r = rex.exec({ RP, "push" }, { stdin = clip.stdout, timeout = 30 })
    if not (r and r.ok) then return rp_fail(r and r.stderr) end
    rp_sound("Glass")
  end,
}

rex.action{
  name = "rustpad_use",
  title = "Rustpad: Set Pad",
  keywords = "rustpad pad set url default",
  run = function()
    if rp_ask_pad() then rp_sound("Glass") end
  end,
}

rex.bind("shift+cmd+u", "rustpad_pull")
rex.bind("shift+cmd+y", "rustpad_push")
rex.bind("shift+cmd+i", "rustpad_use")

-- Start rp's helper and connect it to the current pad now, so the first key press is fast too.
local pad_file = io.open(PAD_FILE, "r")
if pad_file then
  pad_file:close()
  rex.exec.start({ RP, "pull" }, { detach = true, stdout = false, stderr = false })
end
