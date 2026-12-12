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

-- Ask for a pad's shared key and save it; true when rp accepted it.
local function rp_ask_key(pad, why)
  local key = rex.ui.input{ title = "Shared key", confirm = "Use this key",
    placeholder = (why or "The key you both know") .. (pad and ("  ·  " .. (pad:match("#(.+)$") or pad)) or "") }
  if key == nil or key == "" then return false end
  local args = { RP, "key" }
  if pad then table.insert(args, pad) end
  local r = rex.exec(args, { stdin = key .. "\n", timeout = 30 })
  if not (r and r.ok) then rp_fail(r and r.stderr) return false end
  return true
end

-- Run rp; if the pad needs its shared key (or the saved one is wrong), ask for
-- it once and try again.
local function rp_run(args, opts)
  local r = rex.exec(args, opts)
  local err = r and r.stderr or ""
  if r and not r.ok and (err:find("key needed", 1, true) or err:find("wrong key", 1, true)) then
    local pad = err:match("rp key (%S+)")
    if rp_ask_key(pad, err:find("wrong key", 1, true) and "Wrong key, try again" or "This pad is encrypted: type its key") then
      r = rex.exec(args, opts)
    end
  end
  return r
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

-- Tick the pads to pin; deleting empties them but keeps them in the list.
local function rp_choose_pins(pads)
  local items = {}
  for _, p in ipairs(pads) do
    table.insert(items, { id = p.url, title = p.title, subtitle = p.url, selected = p.pinned,
      detail = p.current and "current" or nil })
  end
  local chosen = rex.ui.pick{ title = "Pinned pads", placeholder = "Tick the pads to keep in the list, then press Enter",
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

-- Empty every pad, the current one too, after asking. Pinned pads stay in the
-- list; the rest are forgotten (if the current one goes, no pad is set).
local function rp_delete_all(pads)
  if #pads == 0 then return rp_fail("rp has not used any pads yet") end
  local gone, kept = {}, {}
  for _, p in ipairs(pads) do table.insert(p.pinned and kept or gone, p.title) end
  local what = "Empty all " .. #pads .. " pad" .. (#pads == 1 and "" or "s")
  local details = {}
  if #gone > 0 then table.insert(details, "drop " .. table.concat(gone, ", ")) end
  if #kept > 0 then table.insert(details, "keep pinned " .. table.concat(kept, ", ")) end
  local answer = rex.ui.pick{ title = "Delete all pads", items = {
    { id = "no", title = "Cancel" },
    { id = "yes", title = what, subtitle = table.concat(details, "  ·  ") },
  } }
  if answer ~= "yes" then return end
  local r = rex.exec({ RP, "delete", "all", "-y" }, { timeout = 60 })
  if not (r and r.ok) then return rp_fail(r and r.stderr) end
  rp_sound("Glass")
end

-- Make a new random pad (encrypted if secret), switch to it, copy its link.
local function rp_new(secret)
  local r
  if secret then
    local key = rex.ui.input{ title = "Shared key for the new pad",
      placeholder = "A key you both know (empty: make a secret link instead)", confirm = "Create encrypted pad" }
    if key == nil then return false end
    r = rex.exec({ RP, "new", "--secret", "--password" }, { stdin = key .. "\n" })
  else
    r = rex.exec({ RP, "new" })
  end
  if not (r and r.ok) then rp_fail(r and r.stderr) return false end
  rex.exec({ "pbcopy" }, { stdin = (r.stdout:gsub("%s+$", "")), env = UTF8.env })
  rex.exec.start({ RP, "pull" }, { detach = true, stdout = false, stderr = false }) -- connect it now
  return true
end

-- Pick a pad rp has used (current one first, then pinned) or type a new one, and
-- save it. Also the place to pin pads and delete them all. Returns true when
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
  table.insert(items, { id = "\0secret", title = "New encrypted pad (shared key)",
    subtitle = "Type a key you both know; the link is copied to send" })
  for _, item in ipairs(pinned) do table.insert(items, item) end
  for _, item in ipairs(rest) do table.insert(items, item) end
  if #pads > 0 then
    table.insert(items, { id = "\0key", title = "Set shared key…",
      subtitle = "Type the key for the current pad (when someone else made it)" })
    table.insert(items, { id = "\0pins", title = "Pinned pads…", subtitle = "Choose which pads stay in the list after deleting" })
    table.insert(items, { id = "\0purge", title = "Delete all pads…",
      subtitle = "Empty every pad; unpinned ones are dropped from the list" })
  end
  local choice = rex.ui.pick{
    title = "Rustpad pad",
    placeholder = current and ("Current: " .. current.title .. ". Pick another or type a new name") or "Type a pad name, e.g. eken1337",
    items = items,
    allow_other = true,
  }
  local pad = type(choice) == "table" and choice.text or choice
  if not pad or pad == "" then return false end
  if pad == "\0key" then if rp_ask_key(nil) then rp_sound("Glass") end return false end
  if pad == "\0pins" then rp_choose_pins(pads) return false end
  if pad == "\0purge" then rp_delete_all(pads) return false end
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
    local r = rp_run({ RP, "pull" }, { timeout = 20 })
    if not (r and r.ok) then return rp_fail(r and r.stderr) end
    if r.stdout == "" then return rp_fail("The pad is empty") end
    rex.exec({ "pbcopy" }, { stdin = r.stdout, env = UTF8.env })
    rex.client.queue("pane.paste")
  end,
}

rex.action{
  name = "rustpad_push",
  title = "Rustpad: Push Selection or Clipboard to Pad",
  description = "Sends the text selected in the pane; with nothing selected, the clipboard.",
  keywords = "rustpad pad push copy upload selection clipboard",
  run = function()
    -- Copy the selection, if any: Copy from Pane runs at once and leaves the
    -- clipboard alone when nothing is selected, so wait briefly for a change.
    local before = rex.exec({ "pbpaste" }, UTF8)
    rex.client.queue("pane.copy")
    local clip = before
    for _ = 1, 6 do
      rex.exec({ "sleep", "0.04" })
      clip = rex.exec({ "pbpaste" }, UTF8)
      if clip and before and clip.stdout ~= before.stdout then break end
    end
    if not (clip and clip.ok) or clip.stdout == "" then return rp_fail("Nothing selected and the clipboard is empty") end
    if not rp_have_pad() then return end
    local r = rp_run({ RP, "push" }, { stdin = clip.stdout, timeout = 30 })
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
  title = "Rustpad: New Encrypted Pad (Shared Key)",
  description = "Switch to a new pad encrypted with a key you both know, and copy its link to send.",
  keywords = "rustpad pad new secret encrypted encrypt key password shared age create",
  run = function() if rp_new(true) then rp_sound("Glass") end end,
}

-- Show a short message in the palette (a sound alone says too little here).
local function rp_say(text)
  rex.ui.pick{ title = "Rustpad", items = { { id = "ok", title = text } }, timeout = 60 }
end

rex.action{
  name = "rustpad_sync",
  title = "Rustpad: Universal Clipboard (On/Off)",
  description = "Copy here, paste on your other machines, and back. Same sync key on every machine.",
  keywords = "rustpad pad sync clipboard universal share live persistent",
  run = function()
    local st = rex.exec({ RP, "sync", "status" })
    local status = st and st.stdout or ""
    if status:find("^sync on") then
      rex.exec({ RP, "sync", "off" })
      rp_sound("Pop")
      return rp_say("Universal clipboard is off")
    end
    local stdin
    if status:find("no sync key", 1, true) then
      local key = rex.ui.input{ title = "Universal clipboard: sync key",
        placeholder = "Make up a phrase, e.g. 4 random words. Type the same on your other machines.",
        confirm = "Turn on" }
      if key == nil or key == "" then return end
      stdin = key .. "\n"
    end
    local r = rex.exec({ RP, "sync", "on" }, { stdin = stdin, timeout = 30 })
    if not (r and r.ok) then return rp_fail(r and r.stderr) end
    rp_sound("Glass")
    local code = (r.stderr or ""):match("code (%w+)")
    rp_say("Universal clipboard is on" .. (code and ("  ·  code " .. code .. " (same on every machine)") or ""))
  end,
}

rex.action{
  name = "rustpad_set_key",
  title = "Rustpad: Set Shared Key…",
  description = "Type the shared key for the current pad, e.g. one someone else made.",
  keywords = "rustpad pad key password shared encrypted decrypt set",
  run = function() if rp_have_pad() and rp_ask_key(nil) then rp_sound("Glass") end end,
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
  description = "Tick the pads that stay in the list when pads are deleted.",
  keywords = "rustpad pad pin unpin pinned keep",
  run = function() rp_choose_pins(rp_pads()) end,
}

rex.action{
  name = "rustpad_delete_all",
  title = "Rustpad: Delete All Pads…",
  description = "Empty every pad, after asking; unpinned ones are dropped from the list.",
  keywords = "rustpad pad delete remove clear all unpinned cleanup empty",
  run = function() rp_delete_all(rp_pads()) end,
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
