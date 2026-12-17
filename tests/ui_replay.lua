-- A windowless US host for the unmodified Lua entry point. Replay data is
-- expressed as guest RAM writes, native buttons, and keyboard observations.
local function new(mod)
  local host = {utterances = {}, pad_writes = {}, frame = 0, battle_scan_bytes = 0}
  local bytes, keys, buttons = {}, {}, {}
  local base, limit = 0x02000000, 0x02400000

  local function write(address, data)
    assert(address >= base and address + #data <= limit)
    for i = 1, #data do
      local byte = data:byte(i)
      bytes[address + i - 1] = byte ~= 0 and byte or nil
    end
  end
  function host:u8(address, value) write(address, string.pack("<I1", value)) end
  function host:u16(address, value) write(address, string.pack("<I2", value)) end
  function host:u32(address, value) write(address, string.pack("<I4", value)) end
  function host:text(address, value) write(address, value .. "\0") end

  local function read(address, size)
    assert(address >= base and address + size <= limit)
    local result = {}
    for i = 0, size - 1 do result[i + 1] = bytes[address + i] or 0 end
    return result
  end
  local function read_string(offset, size)
    local result = {}
    for i = 0, size - 1, 512 do
      local chunk = read(base + offset + i, math.min(512, size - i))
      result[#result + 1] = string.char(table.unpack(chunk))
    end
    return table.concat(result)
  end
  local function word(address)
    local a, b, c, d = table.unpack(read(address, 4))
    return a | b << 8 | c << 16 | d << 24
  end
  local function find(offset, length, max, match)
    local start, result = base + offset, {}
    for address in pairs(bytes) do
      if address >= start and address + 4 <= start + length and (address - start) % 4 == 0
          and match(address, word(address)) then
        result[#result + 1] = address - base
      end
    end
    table.sort(result)
    for i = #result, max + 1, -1 do result[i] = nil end
    return result
  end

  local env = setmetatable({}, {__index = _G})
  env._G, env.ACCESS_DIR, env.DQIX_PC = env, mod .. "/", true
  env.mainmemory = {
    read_u8 = function(offset) return bytes[base + offset] or 0 end,
    read_u16_le = function(offset)
      local a, b = table.unpack(read(base + offset, 2))
      return a | b << 8
    end,
    read_u32_le = function(offset) return word(base + offset) end,
    read_s32_le = function(offset)
      local n = word(base + offset)
      return n >= 0x80000000 and n - 0x100000000 or n
    end,
    read_string = read_string,
    read_bytes_as_array = function(offset, size)
      if offset >= 0x300000 and size == 4096 then host.battle_scan_bytes = host.battle_scan_bytes + size end
      return read(base + offset, size)
    end,
    find_u32 = function(offset, size, value, max)
      if value == 0 then
        local result = {}
        for i = offset, offset + size - 4, 4 do
          if word(base + i) == 0 then result[#result + 1] = i end
          if #result == max then break end
        end
        return result
      end
      return find(offset, size, max, function(_, n) return n == value end)
    end,
    find_rel = function(offset, size, relative, max)
      return find(offset, size, max, function(a, n) return n == (a + relative) & 0xFFFFFFFF end)
    end,
    hash_region = read_string,
  }
  env.memory = {
    read_u8 = function(address, domain)
      if domain == "ROM" then return ("YDQE"):byte(address - 0x0B) or 0 end
      return bytes[address] or 0
    end,
    read_u16_le = function(address)
      return (bytes[address] or 0) | (bytes[address + 1] or 0) << 8
    end,
    read_u32_le = function(address)
      return (bytes[address] or 0) | (bytes[address + 1] or 0) << 8
        | (bytes[address + 2] or 0) << 16 | (bytes[address + 3] or 0) << 24
    end,
  }
  env.console = {log = function(message)
    if message:find("^dq9%-access error:") then error(("Frame %d: %s"):format(host.frame, message)) end
  end}
  env.speech = {
    say = function(text, interrupt)
      host.utterances[#host.utterances + 1] = {text = text, interrupt = interrupt, frame = host.frame}
    end,
    stop = function() host.utterances[#host.utterances + 1] = {stop = true, frame = host.frame} end,
  }
  env.event = {onexit = function() end}
  env.input = {get = function() return keys end}
  local dialogue_serial = 0
  function host:publish_dialogue(owner, start, finish)
    dialogue_serial = dialogue_serial + 1
    env.access_dialogue_page_serial = function(current_owner, current_start, current_finish)
      if current_owner == owner and current_start == start and current_finish == finish then
        return dialogue_serial
      end
    end
  end
  function host:records(focus, summary)
    env.access_visible_records_focus, env.access_visible_records_summary = focus, summary
  end
  function host:quest_offer(card, selection, body)
    env.access_visible_quest_offer = function(candidate, record)
      if candidate == card and record == selection then return body end
    end
  end
  function host:recipe(owner, record, mask)
    env.access_visible_alchemy_card = function() return owner end
    env.access_visible_recipe_vocations = function(card, item)
      if owner and card == owner + 0xAE4 and item == record then return mask end
    end
  end
  function host:erinn_choices(opening, labels, cursor)
    env.access_visible_erinn_choices = function() return opening, labels, cursor end
  end
  function host:canvass_prompt(opening)
    env.access_visible_canvass_prompt = function() return opening end
  end
  local visible_quest
  env.access_visible_quest_card = function(card, quest)
    if visible_quest and card == visible_quest.card and quest == visible_quest.quest then
      return visible_quest.body, visible_quest.label, visible_quest.date, visible_quest.title, visible_quest.number
    end
  end
  function host:quest_card(card, quest, body, label, date, title, number)
    visible_quest = {card = card, quest = quest, body = body, label = label, date = date, title = title, number = number}
  end
  function host:inventory_sources(card, record, entries)
    env.access_visible_inventory_sources = function(a, b)
      if a == card and b == record then return entries end
    end
  end
  function host:seed_target(owner, item, cursor, member, current, gain)
    env.access_visible_seed_target = function() return owner, item, cursor, member, current, gain end
  end
  function host:lift_menu(opening, cursor, first, count, names)
    env.access_visible_lift_menu = function() return opening, cursor, first, count, names end
  end
  function host:records_focus(owner, cursor, opening)
    env.access_visible_records_focus = function() return owner, cursor, opening or 1 end
  end
  function host:records_summary(owner, summary)
    env.access_visible_records_summary = function(candidate)
      if owner == candidate then return summary end
    end
  end
  function host:skill_rewards(owner, title, rows)
    env.access_skill_rewards = function(candidate)
      if candidate == owner then return title, rows end
    end
  end
  function host:level_up_rows(values, panel, actor, owner)
    env.access_level_up_rows = function(identity_only)
      if not identity_only then return values, panel, actor, owner end
      return nil, panel, actor, owner
    end
  end
  function host:action_focus(mode, owner, slot, revision, ...)
    local data = table.pack(...)
    env.access_action_focus = function(active_mode, active_owner, active_slot, previous)
      if active_mode ~= mode or active_owner ~= owner or active_slot ~= slot then return end
      if previous == revision then return revision end
      return revision, table.unpack(data, 1, data.n)
    end
  end
  function host:target_name(hud, slot, cursor, token, name)
    env.access_battle_individual_name = function(active_hud, active_slot, active_cursor, active_token)
      if active_hud == hud and active_slot == slot and active_cursor == cursor and active_token == token then
        return name
      end
    end
  end
  function host:item_description(name, description)
    env.item_desc_of = function(item)
      if item == name then return description end
    end
  end
  env.joypad = {
    get = function() return buttons end,
    getraw = function() return buttons end,
    set = function(pad) host.pad_writes[#host.pad_writes + 1] = {frame = host.frame, pad = pad} end,
  }
  env.emu = {frameadvance = function() coroutine.yield("frame") end}
  local action_catalog, flight_catalog
  function host:use_flight_catalog(content)
    assert(self.frame == 0, "Set the flight catalogue before the mod starts")
    flight_catalog = content
  end
  function host:use_action_catalog(path)
    assert(self.frame == 0, "Set the action catalog before the mod starts")
    action_catalog = path
  end
  function host:use_route_worker(bindings)
    assert(self.frame == 0, "Set the route worker before the mod starts")
    env.access_routes = bindings
  end
  env.io = setmetatable({open = function(path, mode)
    if path == mod .. "/dq9-access-guide.txt" and mode == "w" then
      return {write = function() end, close = function() end}
    end
    assert(not mode or mode == "r" or mode == "rb", "A replay must not write gameplay or mod files")
    if path == mod .. "/dq9-access-maps.bin" or path == mod .. "/dq9-access-sailing.bin"
        or path == mod .. "/dq9-access-motion-links.txt" then
      return io.open(path, mode)
    end
    if env.access_routes and path == mod .. "/dq9-access-local-maps.bin" then return io.open(path, mode) end
    if flight_catalog and path == mod .. "/dq9-access-starflight.txt" then
      return {read = function() return flight_catalog end, close = function() end}
    end
    if action_catalog and path == mod .. "/dq9-access-actions.txt" then return io.open(action_catalog, mode) end
    return nil
  end}, {__index = io})
  env.dofile = function(path) return assert(loadfile(path, "t", env))() end
  local thread = coroutine.create(assert(loadfile(mod .. "/dq9-access.lua", "t", env)))

  function host:advance(count, keyboard, pad)
    keys, buttons = keyboard or {}, pad or {}
    for _ = 1, count or 1 do
      self.frame = self.frame + 1
      local ok, result = coroutine.resume(thread)
      if not ok then error(debug.traceback(thread, tostring(result)), 2) end
      assert(result == "frame", "The production entry point did not advance a frame")
    end
  end

  function host:expect(...)
    local wanted, observed = {...}, {}
    local expected_text = {}
    for i, entry in ipairs(self.utterances) do
      local text = entry.text or "(stop)"
      observed[i] = type(wanted[i]) == "table" and ("%s [interrupt=%s]"):format(text, tostring(entry.interrupt)) or text
    end
    for i, entry in ipairs(wanted) do
      expected_text[i] = type(entry) == "table" and ("%s [interrupt=%s]"):format(entry[1], tostring(entry[2])) or entry
    end
    local wanted_text, observed_text = table.concat(expected_text, "\n"), table.concat(observed, "\n")
    assert(#observed == #wanted and observed_text == wanted_text,
      ("Frame %d\nExpected:\n%s\nObserved:\n%s"):format(self.frame, wanted_text, observed_text))
    self.utterances = {}
  end
  return host
end

return new
