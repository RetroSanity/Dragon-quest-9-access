-- Two coasts with no navigable water between them and one tight boarding pose.
local mod = os.getenv("DQ9_TEST_MOD") or "mod"
local script = assert(io.open(mod .. "/dq9-access.lua", "rb"))
local source = script:read("a"):gsub("\r\n", "\n")
script:close()
local first = assert(source:find("do\nlocal coasts, shores_by_place", 1, true))
local after = assert(source:find("-- Where the ship is:", first, true))
local grid = string.rep("\0", 576 * 448)
local function assign(x, z, basin)
  local cell = (224 + z * 2) * 576 + 289 + x * 2
  grid = grid:sub(1, cell - 1) .. string.char(basin) .. grid:sub(cell + 1)
end
assign(0, 0, 1)
assign(1, 0, 1)
assign(-2, 0, 2)
local bake = "DQ9-SAILING 2\nA 20002 1 8192 0 0\nA 20002 1 16384 0 0\nL 20002 2 -16384 0 4\nA 20003 2 -8192 0 4\nA 20027 1 12288 0 0 1\nL 20027 1 4096 0 4 1\nL 20027 2 -12288 0 4 1\nL 20027 1 24576 0 0 2\nL 20061 1 -20480 0 4 1\nP 100 20002\nR -4096 0 4096 0 0 1\n\0" .. grid
local x, z = 0, 0
local context = setmetatable({DIR = "/fixture/", MAPID = 1, MAPIDS = {[20002] = {"", "West"}, [20003] = {"", "East"}, [20061] = {"F61", "Western Wormwood"}},
  MAP_NAMES_FROM_GAME = {[20027] = "Western Wormwood", [20061] = "Western Wormwood"},
  WORLD_PLACES = {{100, 2, 2, 0, "Town"}}, player_pos = function() return x, 0, z end,
  u16 = function() return 10000 end, NEIGH = {}, io = {open = function(path)
    assert(path == "/fixture/dq9-access-sailing.bin")
    return {read = function() return bake end, close = function() end}
  end}}, {__index = _G})
assert(load(source:sub(first, after - 1), "sailing contexts", "t", context))()
local destinations = {}
for _, item in ipairs(context.sea_places()) do destinations[item.label] = item end
local west, west_second, west_other_basin = destinations["shore in West, landing 1"],
  destinations["shore in West, landing 2"], destinations["shore in West, landing 3"]
local east, town = destinations["shore in East"], destinations["Town"]
local mainland = assert(destinations["shore in Western Wormwood, landing 1"])
local detached = assert(destinations["shore in Western Wormwood, landing 2"])
local island = assert(destinations["shore in Western Wormwood Island"])
assert(not destinations["shore in Western Wormwood, landing 3"])
assert(context.choose_sailing_approach(mainland, {}, 0, 0).x == 1)
assert(context.choose_sailing_approach(mainland, {}, -2, 0).x == -3)
assert(context.choose_sailing_approach(detached, {}, 0, 0).x == 6)
assert(not context.choose_sailing_approach(detached, {}, -2, 0))
local approach, correction = context.choose_sailing_approach(mainland, {}, -1, 0)
assert(approach.x == 1 and correction and correction.x == 1)
assert(context.choose_sailing_approach(island, {}, 0, 0).x == -5)
assert(not context.choose_sailing_approach(island, {}, -2, 0))
assert(west and west_second and west_other_basin and east and town, "The sea list dropped a supported landing")
assert(context.choose_sailing_approach(west_second, {}, 0, 0).x == 4, "The second landing was replaced by the first")
assert(not context.choose_sailing_approach(west_other_basin, {}, 0, 0))
assert(context.choose_sailing_approach(west_other_basin, {}, -2, 0).x == -4)
assert(context.choose_sailing_approach(west, {}, 0, 0).x == 2)
assert(context.choose_sailing_approach(town, {}, 0, 0).x == 2)
assert(not context.choose_sailing_approach(town, {}, -2, 0), "A shore-only approach changed the town route")
assert(not context.choose_sailing_approach(east, {}, 0, 0), "Selected an unrelated coast or crossed a closed waterway")
assert(context.choose_sailing_approach(east, {}, -2, 0).x == -2)
local shore, departure = context.choose_sailing_approach(west, {}, -1, 0)
assert(shore.x == 2 and departure and departure.x == 1)
assert(context.choose_sailing_approach(west_second, {}, -1, 0).x == 4,
  "The steering recovery must keep the selected landing")
assert(not context.choose_sailing_approach(west_other_basin, {}, -1, 0))
assert(context.sailing_departure_complete(departure, 1, 0))
assert(not context.sailing_departure_complete(departure, -1, 0))
assert(not context.choose_sailing_approach(east, {}, -1, 0), "The boarding correction enables a different waterway")

-- Read the complete candidate list from the exact sailing chart. Relabeling
-- must keep every verified approach and preserve distinct landmass groups.
do
  local function from_script(name, values)
    local contents = assert(source:match("\n" .. name .. " = (%{.-\n%})"))
    values[name] = assert(load("return " .. contents))()
  end
  local real = {
    DIR = mod .. "/", MAPID = 1, u16 = function() return 10000 end,
  }
  for _, name in ipairs({"MAPIDS", "MAP_NAMES_FROM_GAME", "AREAS", "WORLD_PLACES"}) do
    from_script(name, real)
  end
  setmetatable(real, {__index = _G})
  local labels = assert(source:match("(SAILING_LANDING_NAMES = {}.-)\n%-%- The ocean sidecar"))
  assert(load(labels, "local landing labels", "t", real))()
  assert(load(source:sub(first, after - 1), "installed sailing chart", "t", real))()
  local expected_groups, expected_approaches = {}, 0
  local chart = assert(io.open(mod .. "/dq9-access-sailing.bin", "rb"))
  local rows = assert(chart:read("a"):match("^(.-)%z"))
  chart:close()
  local approach_key = function(x, z) return x .. ":" .. z end
  local expected_by_position = {}
  for kind, region, basin, px, pz, direction, group in rows:gmatch("\n([AL]) (%d+) (%d+) (%-?%d+) (%-?%d+) ([0-7]) ?(%d*)") do
    expected_approaches = expected_approaches + 1
    local key = group == "" and "dock:" .. expected_approaches or region .. ":" .. group
    local expected = expected_groups[key]
    local position = approach_key(tonumber(px), tonumber(pz))
    if not expected then
      expected = {region = tonumber(region), approaches = {}}
      expected_groups[key], expected_by_position[position] = expected, expected
    end
    expected.approaches[#expected.approaches + 1] = {position, tonumber(basin), tonumber(direction)}
  end

  local named, count, approaches = {}, 0, 0
  for _, item in ipairs(real.sea_places()) do
    if item.shore then
      local key = approach_key(math.floor(item.x * 4096), math.floor(item.z * 4096))
      local expected = assert(expected_by_position[key], "A shore moved or was duplicated")
      expected_by_position[key] = nil
      local native = assert(real.SAILING_LANDING_NAMES[expected.region])
      assert(native ~= "" and not native:match("^[A-Z]%d+$"))
      local label = expected.region == 20061 and "Western Wormwood Island"
        or expected.region == 20010 and "the fields around Bloomingdale" or native
      assert((item.label:gsub(", landing %d+$", "")) == "shore in " .. label, item.label)
      assert(not named[item.label], "A separate landmass lost its distinct list label")
      named[item.label] = true
      count = count + 1
      assert(#item.shore_approaches == #expected.approaches)
      for index, point in ipairs(item.shore_approaches) do
        local dock = expected.approaches[index]
        local position = approach_key(math.floor(point.x * 4096), math.floor(point.z * 4096))
        local heading = math.floor(math.atan(point.dz, point.dx) / (math.pi / 4) + 0.5) % 8
        assert(position == dock[1] and point.basin == dock[2] and heading == dock[3])
        approaches = approaches + 1
      end
    end
  end
  assert(next(expected_by_position) == nil and approaches == expected_approaches)
  assert(named["shore in Pluvi Isle (small island)"] and named["shore in Pluvi Isle"])
  assert(named["shore in Western Wormwood Island"] and named["shore in Bloomingdale"])
  print(string.format("All %d shoreline entries have named destinations and preserve %d exact approaches.", count, approaches))
end

-- Exercise the whole mod at sea, including worker admission and controller
-- output. The verified departure below is from the installed sailing chart.
local replay_host = dofile("tests/ui_replay.lua")
local worker = setmetatable({route_checkpoint = function() end,
  io = false, os = false, package = false, loadfile = false, dofile = false}, {__index = _G})
assert(loadfile(mod .. "/dq9-access-nav.lua", "t", worker))()
local wire = assert(loadfile(mod .. "/dq9-access-nav-request.lua", "t", worker))()
local grotto = assert(loadfile(mod .. "/dq9-access-grotto.lua", "t", worker))()
assert(loadfile(mod .. "/dq9-access-nav-worker.lua", "t", worker))(wire, grotto)
local player, map_id, scene_code, hud, controls = 0x02210000, 0x020FB3F0, 0x020FB3FC, 0x022A4266, 0x02109DA4
local function heard(replay, text)
  for _, event in ipairs(replay.utterances) do
    if event.text and event.text:find(text, 1, true) then return true end
  end
end

for _, code in ipairs({"O00", "O00M0000", ""}) do
  local replay, request, courses = replay_host(mod), nil, 0
  local native_ready = false
  replay:use_route_worker({
    gate = function(ready) if ready and native_ready then return 1 end end,
    submit = function(bytes, bake, scale, generation)
      assert(generation == 1 and not request)
      request = {bytes, bake, scale}
      return 1
    end,
    poll = function(ticket)
      assert(ticket == 1 and request)
      if not request.delayed then request.delayed = true return end
      local result = worker.access_route_run(table.unpack(request))
      local points, remaining = wire.route(result)
      assert(points and #points > 0 and remaining == 0, "The water search did not reach its coast")
      courses, request = courses + 1, nil
      return true, result
    end,
    cancel = function() request = nil end,
  })
  -- Actual idle ocean control has an empty control and phase stack.
  replay:u8(controls, 0)
  replay:u8(controls + 1, 0)
  replay:u32(0x020F33E0, player)
  replay:text(scene_code, code)
  replay:u16(map_id, 10000)
  replay:text(hud, "")
  replay:u32(player + 0x44, 85197)
  replay:u32(player + 0x4C, 166707)
  replay:advance(34)
  for _ = 1, 240 do
    replay:advance(1, {N = true})
    if heard(replay, "The Bad Cave") then break end
    replay:advance()
  end
  assert(heard(replay, "The Bad Cave"), "The named destination should remain selectable")
  replay:advance(1, {D = true})
  replay:advance(5)
  assert(courses == 0 and not request, "Directions submitted work before the native gate was ready")
  native_ready = true
  for _ = 1, 90 do
    if heard(replay, "until the game offers to disembark") then break end
    replay:advance()
  end
  assert(courses == 1 and heard(replay, "until the game offers to disembark"), "Directions never reached the water route")
  assert(heard(replay, "Ocean"), "Ocean entry should be announced")
  replay:advance(1, {J = true})
  local function steering(first)
    for i = first, #replay.pad_writes do
      local pad = replay.pad_writes[i].pad
      if pad.Up or pad.Down or pad.Left or pad.Right then return true end
    end
  end
  for _ = 1, 90 do
    if steering(1) then break end
    replay:advance()
  end
  assert(courses == 2 and heard(replay, "Sailing to The Bad Cave") and steering(1), "Autowalk never steered the ship")
  local before = #replay.pad_writes + 1
  replay:u8(controls, 1)
  replay:u8(controls + 1, 2)
  replay:advance(3)
  assert(not steering(before), "Autowalk kept steering while the ship's native menu owned input")
end

local replay = replay_host(mod)
local actor, descriptor = 0x02220000, 0x02230000
replay:u8(controls, 1)
replay:u32(0x020F33E0, player)
replay:u32(player + 0x44, 6 * 4096)
replay:u32(player + 0x48, 3 * 4096)
replay:u32(player + 0x4C, 3 * 4096)
replay:text(scene_code, "S09M0000")
replay:u16(map_id, 5900)
replay:text(hud, "Ship - Deck")
replay:u32(0x02107600, actor)
replay:u32(0x02107680, 1)
replay:u32(actor + 0x0C, descriptor)
replay:u8(descriptor, 1)
replay:u32(actor + 0x24, 21463)
replay:u32(actor + 0x28, 13804)
replay:u32(actor + 0x2C, 1556)
replay:advance(40)
replay:advance(1, {N = true})
assert(heard(replay, "steering wheel") and not heard(replay, "something,"), "The live deck action needs its steering wheel label")
print("Ocean map publication, Directions, autowalk, native prompt ownership and the deck wheel passed.")
