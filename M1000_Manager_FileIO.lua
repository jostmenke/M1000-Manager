-- M1000 Manager File I/O bridge
-- version: 0.9
-- Optional REAPER ReaScript helper for M1000_Manager.jsfx.
-- Keep this script running (Actions window) to enable the LOAD .SYX... and
-- SAVE .SYX... buttons in the JSFX. Drag-and-drop loading works without it.
--
-- This helper only reads and writes the file the user selects. It does not
-- modify project or REAPER configuration files.

local BRIDGE_NAME = "M1000_Manager_Bridge"
local MAGIC       = 0x4D313030 -- 'M1000'
local DATA_BASE   = 8
local DUMP_LEN    = 275

local gfx = rawget(_G, "gfx") -- REAPER's graphics library for the status window
local gfx_ok = gfx ~= nil

local attached = false
local last_jsfx_hb = -1
local jsfx_seen = 0
local request_count = 0
local last_text = "Waiting for the M1000 editor..."
local last_error = false
local need_redraw = true

local function now()
  return reaper.time_precise()
end

local function attach()
  attached = reaper.gmem_attach(BRIDGE_NAME)
  return attached
end

local function sanitize_name(s)
  s = s:gsub("^%s+", ""):gsub("%s+$", "")
  s = s:gsub("[/'%*%\":%?%.%s\\]", "_")
  s = s:gsub("_+", "_")
  if s == "" then s = "unnamed" end
  return s
end

local function find_patch(data)
  if not data or #data < DUMP_LEN then return nil end
  for i = 1, #data - (DUMP_LEN - 1) do
    if data:byte(i) == 0xF0
       and data:byte(i + 1) == 0x10
       and data:byte(i + 2) == 0x06 then
      local cmd = data:byte(i + 3)
      local patch_ok = cmd == 0x0D or (cmd == 0x01 and data:byte(i + 4) <= 99)
      if patch_ok and data:byte(i + 274) == 0xF7 then
        local sum = 0
        local nibbles_ok = true
        for j = 0, 133 do
          local lo = data:byte(i + 5 + j * 2)
          local hi = data:byte(i + 6 + j * 2)
          if not lo or not hi or lo > 15 or hi > 15 then
            nibbles_ok = false
            break
          end
          sum = sum + lo + hi * 16
        end
        if nibbles_ok and (sum % 128) == data:byte(i + 273) then
          return data:sub(i, i + 274)
        end
      end
    end
  end
  return nil
end

local function send_response(cmd, seq, status, data)
  reaper.gmem_write(6, status or 1)
  reaper.gmem_write(7, seq)
  reaper.gmem_write(5, data and #data or 0)
  if data then
    for i = 1, #data do
      reaper.gmem_write(DATA_BASE + i - 1, data:byte(i))
    end
  end
  reaper.gmem_write(3, cmd)
end

local function load_file()
  request_count = request_count + 1
  local seq = reaper.gmem_read(4)
  local ok, fn = reaper.GetUserFileName(1, "Open Matrix-1000 patch",
    "", "Matrix-1000 SysEx (*.syx)|*.syx;*.SYX|All files|*.*")
  if not ok or not fn or fn == "" then
    last_text = "Open canceled"
    last_error = false
    send_response(2, seq, 2)
    return
  end

  local f = io.open(fn, "rb")
  if not f then
    last_text = "Could not open file"
    last_error = true
    send_response(2, seq, 3)
    return
  end
  local data = f:read("*a")
  f:close()

  local patch = find_patch(data)
  if not patch then
    last_text = "No valid Matrix-1000 patch in file"
    last_error = true
    send_response(2, seq, 3)
    return
  end

  last_text = "Loaded " .. fn:match("[^/\\]+$")
  last_error = false
  send_response(2, seq, 1, patch)
end

local function save_file()
  request_count = request_count + 1
  local seq = reaper.gmem_read(4)

  local data = {}
  for i = 0, DUMP_LEN - 1 do
    data[i + 1] = string.char(reaper.gmem_read(DATA_BASE + i) & 0xFF)
  end
  data = table.concat(data)

  local name = {}
  for i = 0, 7 do
    local v = reaper.gmem_read(DATA_BASE + 5 + i * 2)
            + reaper.gmem_read(DATA_BASE + 6 + i * 2) * 16
    name[i + 1] = string.char(v & 0x7F)
  end
  name = sanitize_name(table.concat(name))

  local ok, fn = reaper.GetUserFileName(0, "Save Matrix-1000 patch",
    "M1000-" .. name .. ".syx",
    "Matrix-1000 SysEx (*.syx)|*.syx|All files|*.*")
  if not ok or not fn or fn == "" then
    last_text = "Save canceled"
    last_error = false
    send_response(4, seq, 2)
    return
  end

  if not fn:lower():match("%.syx$") then
    fn = fn .. ".syx"
  end

  local f, err = io.open(fn, "wb")
  if not f then
    last_text = "Could not write file: " .. tostring(err)
    last_error = true
    send_response(4, seq, 3)
    return
  end
  f:write(data)
  f:close()

  last_text = "Saved " .. fn:match("[^/\\]+$")
  last_error = false
  send_response(4, seq, 1)
end

local function draw_window()
  if not gfx_ok then return end
  local w, h = gfx.w, gfx.h
  if not w or w <= 0 or h <= 0 then return end

  gfx.set(0.12, 0.12, 0.13, 1)
  gfx.rect(0, 0, w, h, true)
  gfx.set(0.71, 0.90, 1, 1)
  gfx.setfont(1, "Sans", 15, "b")
  gfx.x, gfx.y = 12, 10
  gfx.drawstr("M1000 File Bridge")

  gfx.setfont(1, "Sans", 11)
  gfx.set(last_error and 0.95 or 0.75, last_error and 0.45 or 0.85, last_error and 0.4 or 0.75, 1)
  gfx.x, gfx.y = 12, 34
  gfx.drawstr(last_text or "")

  gfx.set(0.65, 0.65, 0.65, 1)
  gfx.x, gfx.y = 12, 56
  gfx.drawstr(string.format("Requests: %d   Heartbeat: %d   %s",
    request_count, jsfx_seen, attached and "connected" or "not connected"))

  gfx.set(0.55, 0.55, 0.55, 1)
  gfx.x, gfx.y = 12, h - 22
  gfx.drawstr("Close this window to stop the bridge.")

  gfx.update()
end

local function loop()
  if not attached then attach() end

  local hb = reaper.gmem_read(1) or 0
  if hb ~= last_jsfx_hb then
    last_jsfx_hb = hb
    jsfx_seen = jsfx_seen + 1
    if last_text == "Waiting for the M1000 editor..." then
      last_text = "Bridge active. Waiting for requests."
    end
    need_redraw = true
  end

  -- Heartbeat for the JSFX. Increment rather than write an absolute clock so
  -- the two sides do not depend on matching clock origins.
  local lua_hb = (reaper.gmem_read(2) or 0) + 1
  if lua_hb > 0x3FFFFFFF then lua_hb = 1 end
  reaper.gmem_write(2, lua_hb)

  if attached and reaper.gmem_read(0) == MAGIC then
    local cmd = reaper.gmem_read(3) or 0
    if cmd == 1 then
      load_file()
      need_redraw = true
    elseif cmd == 3 then
      save_file()
      need_redraw = true
    end
  end

  if gfx_ok and gfx.getchar and gfx.getchar() == -1 then
    return -- status window closed; stop the bridge
  end

  if need_redraw then
    draw_window()
    need_redraw = false
  end

  reaper.defer(loop)
end

if gfx_ok then
  -- keep the status window out of the way of the plug-in UI
  gfx.init("M1000 File Bridge", 430, 100, 0, 1440, 930)
  gfx.clear = 0
end
reaper.defer(loop)
