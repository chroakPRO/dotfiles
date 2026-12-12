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

-- The pads rp has used, as { url, title, current, pinned, encrypted } in rp's order.
local function rp_pads()
  local pads = {}
  local list = rex.exec({ RP, "pads" })
  for line in ((list and list.ok and list.stdout) or ""):gmatch("[^\n]+") do
    local mark, url = line:match("^(.) (%S+)")
    if url then
      table.insert(pads, { url = url, title = url:match("#(.+)$") or url, current = mark == "*",
        pinned = line:find("(pinned)", 1, true) ~= nil, encrypted = line:find("(encrypted)", 1, true) ~= nil })
    end
  end
  return pads
end

-- Tick the pads to pin; rp delete all keeps those.
local function rp_choose_pins(pads)
  local items = {}
  for _, p in ipairs(pads) do
    table.insert(items, { id = p.url, title = p.title, subtitle = p.url, selected = p.pinned,
      detail = p.current and "current" or nil })
  end
  local chosen = rex.ui.pick{ title = "Pinned pads", placeholder = "Tick the pads to keep, then press Enter",
    items = items, multiple = true }
  if type(chosen) ~= "table" then return end
  local want = {}
  for _, url in ipairs(chosen) do want[url] = true end
  for _, p in ipairs(pads) do
    if (want[p.url] or false) ~= p.pinned then
      local r = rex.exec({ RP, want[p.url] and "pin" or "unpin", p.url })
      if not (r and r.ok) then return rp_fail(r and r.stderr) end
    end
  end
  rp_sound("Glass")
end

-- Empty and forget every pad that is neither pinned nor current, after asking.
local function rp_delete_unpinned(pads)
  local doomed = {}
  for _, p in ipairs(pads) do
    if not p.pinned and not p.current then table.insert(doomed, p.title) end
  end
  if #doomed == 0 then return rp_fail("Nothing to delete: every pad is pinned or current") end
  local answer = rex.ui.pick{ title = "Delete unpinned pads", items = {
    { id = "no", title = "Cancel" },
    { id = "yes", title = "Empty and forget " .. #doomed .. " pad" .. (#doomed == 1 and "" or "s"),
      subtitle = table.concat(doomed, ", ") },
  } }
  if answer ~= "yes" then return end
  local r = rex.exec({ RP, "delete", "all", "-y" }, { timeout = 60 })
  if not (r and r.ok) then return rp_fail(r and r.stderr) end
  rp_sound("Glass")
end

-- Make a new random pad (encrypted if secret), switch to it, copy its link.
local function rp_new(secret)
  local r = rex.exec(secret and { RP, "new", "--secret" } or { RP, "new" })
  if not (r and r.ok) then rp_fail(r and r.stderr) return false end
  rex.exec({ "pbcopy" }, { stdin = (r.stdout:gsub("%s+$", "")), env = UTF8.env })
  rex.exec.start({ RP, "pull" }, { detach = true, stdout = false, stderr = false }) -- connect it now
  return true
end

-- Pick a pad rp has used (current one first, then pinned) or type a new one, and
-- save it. Also the place to pin pads and delete unpinned ones. Returns true when
-- a pad was saved.
local function rp_ask_pad()
  local pads, current, items, pinned, rest = rp_pads(), nil, {}, {}, {}
  for _, p in ipairs(pads) do
    local item = { id = p.url, title = p.title,
      subtitle = p.url .. (p.encrypted and "  ·  encrypted" or ""),
      detail = p.current and "current" or (p.pinned and "pinned" or nil) }
    if p.current then current = item elseif p.pinned then table.insert(pinned, item) else table.insert(rest, item) end
  end
  if current then table.insert(items, current) end
  table.insert(items, { id = "\0new", title = "New private pad",
    subtitle = "Random, unguessable link; copied to the clipboard" })
  table.insert(items, { id = "\0secret", title = "New secret pad",
    subtitle = "Encrypted; secret link copied to the clipboard, send it privately" })
  for _, item in ipairs(pinned) do table.insert(items, item) end
  for _, item in ipairs(rest) do table.insert(items, item) end
  if #pads > 0 then
    table.insert(items, { id = "\0pins", title = "Pinned pads…", subtitle = "Choose which pads Delete unpinned keeps" })
    table.insert(items, { id = "\0purge", title = "Delete unpinned pads…",
      subtitle = "Empty and forget every pad that isn't pinned or current" })
  end
  local choice = rex.ui.pick{
    title = "Rustpad pad",
    placeholder = current and ("Current: " .. current.title .. ". Pick another or type a new name") or "Type a pad name, e.g. eken1337",
    items = items,
    allow_other = true,
  }
  local pad = type(choice) == "table" and choice.text or choice
  if not pad or pad == "" then return false end
  if pad == "\0pins" then rp_choose_pins(pads) return false end
  if pad == "\0purge" then rp_delete_unpinned(pads) return false end
  if pad == "\0new" or pad == "\0secret" then return rp_new(pad == "\0secret") end
  local r = rex.exec({ RP, "use", pad })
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
  title = "Rustpad: Pads (switch, new, pin, delete)",
  keywords = "rustpad pad set url default switch new secret pin unpin delete",
  run = function()
    if rp_ask_pad() then rp_sound("Glass") end
  end,
}

rex.action{
  name = "rustpad_new",
  title = "Rustpad: New Private Pad",
  description = "Switch to a pad with a random, unguessable name and copy its link.",
  keywords = "rustpad pad new random private create",
  run = function() if rp_new(false) then rp_sound("Glass") end end,
}

rex.action{
  name = "rustpad_new_secret",
  title = "Rustpad: New Secret Pad (Encrypted)",
  description = "Switch to a new encrypted pad and copy its secret link; send that link privately.",
  keywords = "rustpad pad new secret encrypted encrypt age create",
  run = function() if rp_new(true) then rp_sound("Glass") end end,
}

rex.action{
  name = "rustpad_copy_link",
  title = "Rustpad: Copy Pad Link",
  description = "Copy the current pad's link (the secret link for an encrypted pad).",
  keywords = "rustpad pad link copy share url secret",
  run = function()
    if not rp_have_pad() then return end
    local r = rex.exec({ RP, "link" })
    if not (r and r.ok) then return rp_fail(r and r.stderr) end
    rex.exec({ "pbcopy" }, { stdin = (r.stdout:gsub("%s+$", "")), env = UTF8.env })
    rp_sound("Glass")
  end,
}

rex.action{
  name = "rustpad_pins",
  title = "Rustpad: Pinned Pads…",
  description = "Tick the pads to keep when deleting unpinned pads.",
  keywords = "rustpad pad pin unpin pinned keep",
  run = function() rp_choose_pins(rp_pads()) end,
}

rex.action{
  name = "rustpad_delete_unpinned",
  title = "Rustpad: Delete Unpinned Pads…",
  description = "Empty and forget every pad that isn't pinned or current, after asking.",
  keywords = "rustpad pad delete remove clear unpinned cleanup",
  run = function() rp_delete_unpinned(rp_pads()) end,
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
