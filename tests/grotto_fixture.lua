local fixture_mod, entrance_output
if DQ9_FIXTURE_DATA then fixture_mod, entrance_output = string.unpack('<s2s2', DQ9_FIXTURE_DATA) end
local mod = (fixture_mod or os.getenv('DQ9_TEST_MOD') or 'mod') .. '/'
local grotto = dofile(mod .. 'dq9-access-grotto.lua')
local file = assert(io.open(mod .. 'dq9-access.lua', 'rb'))
local source = file:read('a')
file:close()
local function extract(before, after)
  local first = assert(source:find(before, 1, true))
  local last = assert(source:find(after, first, true))
  return source:sub(first, last - 1)
end

-- Execute the production snapshot gate, triangle/bucket consumers, and A* with an invented floor.
DQ9_GROTTO = grotto
DIR = mod .. 'fixture-without-catalog/'
dofile(mod .. 'dq9-access-nav.lua')
local gate = assert(load(extract('function grotto_navigation_room(', 'local function map_name()')
  .. extract('-- The field owns the native floor buffer.', 'local nav_for')
  .. extract('-- Navigation jobs are cooperatively', '-- Exits at the top or bottom')))
gate()
local straight = line_ok

local cells = {}
for i = 1, 256 do cells[i] = 1 end
local function put(x, z, tile) cells[1 + x + 16 * z] = tile end
put(1, 1, 4)
put(1, 2, 2)
put(1, 3, 0)
put(2, 3, 0)
put(3, 3, 6)
put(3, 2, 8)
put(3, 1, 5)
put(5, 1, 4) -- extra type-four tile without the native stair
local tiles = string.char(table.unpack(cells))
assert(grotto.is_generated(40001) and grotto.is_generated(40096))
assert(not grotto.is_generated(40000) and not grotto.is_generated(40097))
assert(grotto.standing_on_floor(tiles, 8, 8, 8, 8))
assert(not grotto.standing_on_floor(tiles, 8, 8, 16, 8))

MAPID, frame, doors_cache = 0x020FB3F0, 1, {}
local script_data = MAPID + 0x25B4
local memory = { [script_data] = 0x02308000, [script_data + 8] = 8, [script_data + 12] = 8,
  [script_data + 0x10] = 1 | 1 << 8 | 3 << 16 | 1 << 24 }
local loading, reads, controls = true, 0, 0
MAPIDS = {[40001] = {"Z00M01"}, [40002] = {"Z00M02"}, [41101] = {"Z01M95"}}
local room, scene_code = 40001, ""
function u16(address)
  if address == MAPID then return room end
  assert(address == 0x02109DA4)
  return controls
end
function cstring() return scene_code end
map_code_frame, map_code_val = -1, ""
local current_code = assert(load(extract('function grotto_navigation_room(', 'local function map_name()') .. 'return map_code'))()
assert(current_code() == "Z00M0100")
room, scene_code, frame = 40002, "F02M0000", frame + 1
assert(current_code() == "Z00M0200")
room, scene_code, frame = 41101, "Z01M95", frame + 1
assert(current_code() == "Z01M9500")
room, frame = 40001, frame + 1
function u32(address)
  if address == MAPID + 0x424 then return loading and 1 or 0 end
  return memory[address] or 0
end
function u8(address)
  if address == 0x020F97C1 then return 1 end
  return controls & 255
end
function inram(address, size) return address == 0x02308000 and size == 256 end
function fading() return false end
function in_battle() return false end
function ladder_list() return {} end
function town_doors() return {} end
function player_pos() return 8, 0, 8 end
function mem_str()
  reads = reads + 1
  return tiles
end
grotto_nav_tick(40001)
assert(reads == 0 and not grotto.current)
loading, pending = false, true
grotto_nav_tick(40001)
assert(reads == 0 and not grotto.current)
pending = nil
for _, occupied in ipairs({1, 0x100, 0x101}) do
  controls = occupied
  local not_ready = not navigation_controls_ready()
  grotto_nav_tick(40001)
  assert(not_ready and reads == 0 and not grotto.current)
end
controls = 0
for _ = 1, 12 do
  grotto_nav_tick(40001)
  frame = frame + 1
end
assert(reads == 1)
local nav = assert(grotto.current.nav)
assert(nav.nfloors == 16 and has_floor(nav, 8, 8) and not has_floor(nav, 16, 8))
local stairs = assert(grotto.current.stairs)
assert(grotto.stair_label(stairs, 8, 8) == 'Stairs up' and grotto.stair_label(stairs, 24, 8) == 'Stairs down')
assert(grotto.stair_label(stairs, 40, 8) == nil and grotto.stairs(tiles, 8, 8, 0xFFFFFFFF) == nil)
assert(not straight(nav, 8, 8, 24, 8, 0.3))
local path, remaining = plan_path(nav, 8, 0, 8, 24, 8, nil, 0.3, true)
assert(path and #path > 2 and remaining < 0.5)
local _, blocked = plan_path(nav, 8, 0, 8, 40, 8, nil, 0.3, true)
assert(blocked > 1.5)

-- The mark's centre is over the east wall, while the game's action range
-- extends back onto our floor. Use the same approach as the field.
assert(load(extract('function inside_route_trigger(', '-- Compact exits')
  .. extract('function navigation_geometry_approach(', 'function navigation_approach(')))()
local mark = {x = 13, y = 0, z = 8}
local item = {x = mark.x, fy = mark.y, z = mark.z, treasure_map = true, use_volume = grotto.entrance_volume(mark)}
local target = {x = item.x, gy = item.fy, z = item.z}
navigation_geometry_approach(nav, item, 8, 0, 8, target)
assert(target.approach == 'grotto_mark' and target.route_trigger == item.use_volume)
assert(not floor_near(nav, mark.x, mark.z, mark.y, 0.5))
local _, legacy_remaining = navigation_path(nav, 8, 0, 8, mark.x, mark.z, mark.y, {}, true)
assert(legacy_remaining > 0, 'unreachable mark centre no longer reproduces the old failure')
local function entrance_route(volume)
  return navigation_path(nav, 8, 0, 8, target.x, target.z, target.gy, {}, nil, nil, volume)
end
local entrance, left = entrance_route(target.route_trigger)
assert(left == 0 and #entrance > 0)
local last = entrance[#entrance]
assert(last[1] < 12 and inside_route_trigger(target.route_trigger, last[1], last[3], last[2]))
local _, other_height = entrance_route(grotto.entrance_volume({x = mark.x, y = 4, z = mark.z}))
assert(other_height > 0, 'grotto route ended on the wrong floor')
local wire = dofile(mod .. 'dq9-access-nav-request.lua')
local worker = setmetatable({io = false, os = false, package = false, loadfile = false, dofile = false,
  route_checkpoint = function() end}, {__index = _G})
assert(loadfile(mod .. 'dq9-access-nav.lua', 't', worker))()
assert(loadfile(mod .. 'dq9-access-nav-worker.lua', 't', worker))(wire, grotto)
local request = assert(wire.snapshot(nav, 8, 0, 8, target.x, target.z, target.gy, nil, nil, {}, {}, {}, nil, target.route_trigger))
assert(worker.access_route_run(request) == wire.result(entrance, left))
if entrance_output then
  local out = assert(io.open(entrance_output, 'w'))
  out:write(('%d %d %d\n'):format(math.floor(last[1] * 4096 + 0.5),
    math.floor(last[3] * 4096 + 410.5), math.floor(last[2] * 4096 + 0.5)))
  out:close()
end
print('Grotto entrance fixture passed: blocked centre, shared field and worker route, and wrong-floor rejection.')

loading = true
grotto_nav_tick(40001)
assert(not grotto.current and reads == 1)
print('Grotto fixture passed: native-ready guard, copied geometry, stairs, route around a wall and disconnected floor.')

local catalog = io.open(mod .. 'dq9-access-grotto-meshes.bin', 'rb')
if catalog then
  catalog:close()
  DIR = mod
  gate()
  -- The original generator supplies connected cells and the adjacent masks.
  -- Reuse the horseshoe with its deliberately isolated control cell removed.
  put(5, 1, 1)
  tiles = string.char(table.unpack(cells))
  local neighbours = {}
  local directions = {{-1, 0, 1}, {0, 1, 4}, {1, 0, 16}, {0, -1, 64}}
  local corners = {{-1, 1, 2, 5}, {1, 1, 8, 20}, {1, -1, 32, 80}, {-1, -1, 128, 65}}
  for z = 0, 15 do
    for x = 0, 15 do
      local mask = 0
      for _, d in ipairs(directions) do
        if not grotto.standing_on_floor(tiles, 8, 8, (x + d[1]) * 8, (z + d[2]) * 8) then mask = mask | d[3] end
      end
      for _, d in ipairs(corners) do
        if mask & d[4] ~= 0 or not grotto.standing_on_floor(tiles, 8, 8, (x + d[1]) * 8, (z + d[2]) * 8) then
          mask = mask | d[3]
        end
      end
      neighbours[1 + x + 16 * z] = mask
    end
  end
  local adjacent, read_tiles = string.char(table.unpack(neighbours)), mem_str
  memory[script_data + 4] = 0x02308100
  function inram(address, size) return (address == 0x02308000 or address == 0x02308100) and size == 256 end
  function mem_str(address)
    if address == 0x02308000 then return read_tiles() end
    reads = reads + 1
    if address == 0x02308100 then return adjacent end
    assert(address == script_data + 0x38)
    return string.pack('<i4i4i4i4', 8 * 4096, 0, 8 * 4096, 0)
  end
  loading, reads, frame = false, 0, frame + 30
  for _ = 1, 64 do frame = frame + 1 grotto_nav_tick(40001) end
  local exact = assert(grotto.current.nav)
  assert(reads == 3 and exact.directed_walls and exact.name == 'Z01A0000' and has_floor(exact, 8, 8))
  -- Verify that the real worker skips the expensive search after a request
  -- repeats or the player moves along or slightly away from the route.
  local function verify_cached_stair()
    local searches, plan = 0, worker.navigation_path
    worker.navigation_path = function(...)
      searches = searches + 1
      return plan(...)
    end
    local volume = {x0=23, x1=25, y0=-1.5, y1=1.5, z0=7, z1=9}
    local function route_from(x, z, boxes)
      local n = exact
      local height = assert(floor_near(n, x, z, 0, 1), ("unsupported fixture start %g, %g"):format(x, z))
      local request = assert(wire.snapshot(n, x, height, z, 24, 8, 0, nil, nil, boxes or {}, {}, {}, nil, volume))
      return wire.route(worker.access_route_run(request, n.bake, n.bake_scale))
    end
    local points, left = route_from(8, 24)
    assert(left == 0 and #points > 1 and searches == 1)
    assert(wire.result(route_from(8, 24)) == wire.result(points, left) and searches == 1)
    local ax, az, x, z, vx, vz = 8, 24
    for i = 1, #points - 1 do
      local bx, bz = table.unpack(points[i])
      local dx, dz = bx - ax, bz - az
      local length = math.sqrt(dx^2 + dz^2)
      if length >= 1 then
        local mx, mz = (ax + bx) / 2, (az + bz) / 2
        for _, side in ipairs({0.35, -0.35}) do
          local ox, oz = mx + dz / length * side, mz - dx / length * side
          local h, oh = floor_near(exact, mx, mz, 0, 1), floor_near(exact, ox, oz, 0, 1)
          if h and oh and line_ok3(exact, ox, oz, oh, mx, mz, 0.48, {}, h) then
            x, z, vx, vz = mx, mz, ox, oz
            break
          end
        end
        if x then break end
      end
      ax, az = bx, bz
    end
    assert(x, 'fixture needs a usable corridor leg')
    -- A different position can join the cached suffix through a clear connector.
    for _, origin in ipairs({{x, z}, {vx, vz}}) do
      local rejoined, rest = route_from(origin[1], origin[2])
      assert(searches == 1 and rest == 0, 'nearby origin reran the full grotto search')
      local last = rejoined[#rejoined]
      assert(inside_route_trigger(volume, last[1], last[3], last[2]))
    end
    -- A newly published blocker changes the key even if it happens to be
    -- well away from the planned route.
    route_from(vx, vz, {{x0=10, x1=11, z0=8, z1=9, y0=-1, y1=1}})
    assert(searches == 2, 'changed grotto obstructions reused a stale path')
    route_from(8, 16)
    assert(searches == 3, 'a start far from the route reused its suffix')
    worker.navigation_path = plan
  end
  verify_cached_stair()
  print('Grotto route cache passed: exact replay, two safe joins, blocker and distant-start misses.')
  room = 41101
  for _ = 1, 64 do frame = frame + 1 grotto_nav_tick(41101) end
  local boss = assert(grotto.current.nav)
  assert(reads == 3 and boss.directed_walls and not boss.grotto_tiles and boss.name == 'Z01A9900' and boss.nfloors > 0)
  print('Installed grotto catalog fixture passed: bounded live snapshot, terrain and boss room.')
  -- Drive the normal keyboard entry points with the same published floor
  -- and an authored-style stair box. The worker still plans both requests.
  local replay = dofile("tests/ui_replay.lua")(mod:sub(1, -2))
  local queued, complete, route_end = nil, 0, nil
  replay:use_route_worker({
    gate = function(ready) if ready then return 1 end end,
    submit = function(bytes, bake, scale, generation)
      assert(generation == 1 and not queued)
      queued = {bytes, bake, scale}
      return 1
    end,
    poll = function(ticket)
      assert(ticket == 1 and queued)
      local result = worker.access_route_run(table.unpack(queued))
      local points, remaining = wire.route(result)
      assert(points and #points > 0 and remaining == 0, "the selected grotto route did not reach its target")
      route_end = points[#points]
      complete, queued = complete + 1, nil
      return true, result
    end,
    cancel = function() queued = nil end,
  })
  local player, warp, tile_pointer, neighbour_pointer = 0x02210000, 0x02218000, 0x02308000, 0x02308100
  replay:u16(MAPID, 40001)
  replay:text(MAPID + 12, "F02M0000")
  replay:text(0x022A4266, "Example grotto")
  replay:u32(0x020F33E0, player)
  replay:u32(player + 0x44, 8 * 4096)
  replay:u32(player + 0x48, 410)
  replay:u32(player + 0x4C, 24 * 4096)
  replay:u8(0x020F97C1, 1)
  replay:u32(script_data, tile_pointer)
  replay:u32(script_data + 4, neighbour_pointer)
  replay:u32(script_data + 8, 8)
  replay:u32(script_data + 12, 8)
  replay:u32(script_data + 0x10, memory[script_data + 0x10])
  replay:u32(script_data + 0x38, 8 * 4096)
  replay:u32(script_data + 0x40, 8 * 4096)
  for i = 1, 256 do
    replay:u8(tile_pointer + i - 1, tiles:byte(i))
    replay:u8(neighbour_pointer + i - 1, adjacent:byte(i))
  end
  replay:u32(0x020FB474, warp)
  replay:u32(0x020FB478, 1)
  for i, value in ipairs({25, 1.5, 9, 23, -1.5, 7}) do
    replay:u32(warp + i * 4, math.floor(value * 4096) & 0xFFFFFFFF)
  end
  replay:u16(warp + 0x1C, 40002)

  local function heard(text)
    for _, entry in ipairs(replay.utterances) do
      if entry.text and entry.text:find(text, 1, true) then return true end
    end
  end
  local function moving(first)
    for i = first, #replay.pad_writes do
      local pad = replay.pad_writes[i].pad
      if pad.Up or pad.Down or pad.Left or pad.Right then return true end
    end
  end
  replay:u32(MAPID + 0x424, 1)
  replay:advance(36)
  replay:advance(1, {V = true, D = true, J = true})
  assert(complete == 0 and not moving(1))
  replay:u32(MAPID + 0x424, 0)
  replay:advance(70)
  replay:advance(1, {V = true})
  assert(heard("Stairs down"), "no stair was selectable from the grotto field")
  replay:advance(1, {D = true})
  for _ = 1, 90 do if complete > 0 then break end replay:advance() end
  assert(complete == 1 and heard("then walk through Stairs down"),
    "Directions did not give the route through the grotto stair")
  replay:advance(1, {J = true})
  for _ = 1, 90 do if moving(1) then break end replay:advance() end
  assert(heard("Walking to Stairs down") and moving(1), "autowalk did not issue grotto input")
  local first_blocked = #replay.pad_writes + 1
  replay:u16(0x02109DA4, 0x0201)
  replay:advance(3)
  assert(not moving(first_blocked), "a grotto menu kept autowalk input")
  -- Publish an ordinary native actor on the same floor and drive the
  -- same keyboard controls after the interruption released the stair walk.
  replay:u16(0x02109DA4, 0)
  local actor, entity, name = 0x02242000, 0x02244000, 0x02244040
  replay:u32(0x020F35A0, actor)
  replay:u16(actor, 0x20)
  replay:u16(actor + 2, 42)
  replay:u16(actor + 0x16A, 1)
  replay:u32(actor + 0x44, 17 * 4096)
  replay:u32(actor + 0x48, 410)
  replay:u32(actor + 0x4C, 24 * 4096)
  replay:u32(player + 0x68, 4096)
  replay:u32(actor + 0x68, 4096)
  replay:u32(actor + 0x180, entity)
  replay:u32(entity, name)
  replay:text(name, "test magus")
  replay:advance(10)
  for _ = 1, 8 do
    replay:advance(1, {V = true})
    if heard("test magus") then break end
    replay:advance()
  end
  assert(heard("test magus"), "no monster was selectable from the grotto field")
  local before_monster = complete
  replay:advance(1, {D = true})
  for _ = 1, 90 do if complete > before_monster then break end replay:advance() end
  assert(complete == before_monster + 1 and heard("then you are there"),
    "Directions did not give the route to the grotto monster")
  local first_pursuit = #replay.pad_writes + 1
  replay:advance(1, {J = true})
  for _ = 1, 90 do if moving(first_pursuit) then break end replay:advance() end
  if not (heard("Walking to test magus") and moving(first_pursuit)) then
    local lines = {}
    for i = math.max(1, #replay.utterances - 8), #replay.utterances do
      lines[#lines + 1] = replay.utterances[i].text
    end
    error("autowalk did not pursue the grotto monster: " .. table.concat(lines, " | "))
  end
  print("Grotto field replay passed: stair and monster Directions and autowalk, and menu suspension.")
  -- The live generator publishes closed blue chest records. The field
  -- list and both route commands must accept the worker's action volume.
  replay:advance()
  replay:advance(1, {J = true})
  replay:u32(0x020F35A0, 0)
  local chest_base, field = 0x02250000, 0x02260000
  replay:u32(MAPID + 0x47C, chest_base)
  replay:u8(MAPID + 0x477, 2)
  replay:u32(0x021D82E4, field)
  for i, position in ipairs({{16, 22}, {22, 24}}) do
    local record = chest_base + (i - 1) * 0x24
    replay:u32(record, position[1] * 4096)
    replay:u32(record + 8, position[2] * 4096)
    replay:u8(record + 0x16, 1)
    replay:u8(record + 0x17, 2)
  end
  local first_chest_speech = #replay.utterances + 1
  for _ = 1, 12 do
    replay:advance(1, {V = true})
    if heard("Items, 2. blue treasure chest") then break end
    replay:advance()
  end
  assert(heard("Items, 2. blue treasure chest"), "both generated chests must be listed")
  for index = 0, 1 do
    if index == 1 then
      replay:advance()
      replay:advance(1, {N = true})
      assert(heard("2 of 2"), "the second blue chest must be selectable")
    end
    local before_route = complete
    replay:advance(1, {D = true})
    for _ = 1, 90 do if complete > before_route then break end replay:advance() end
    assert(complete == before_route + 1, "Directions rejected a live generated chest before planning")
    assert(heard("then face it and press A"), "Directions did not identify the chest opening action")
    local first_input = #replay.pad_writes + 1
    replay:advance(1, {J = true})
    for _ = 1, 90 do if moving(first_input) then break end replay:advance() end
    -- Autowalk can reuse the exact route just computed by Directions.
    if not moving(first_input) then
      local lines = {}
      for i = first_chest_speech, #replay.utterances do
        lines[#lines + 1] = replay.utterances[i].text
      end
      error(("Generated chest %d autowalk, %d new plans: %s"):format(index + 1,
        complete - before_route, table.concat(lines, " | ")))
    end
    local last_action = #replay.utterances
    local end_x, end_z, end_y = table.unpack(route_end)
    replay:u32(player + 0x44, math.floor(end_x * 4096 + 0.5) & 0xFFFFFFFF)
    replay:u32(player + 0x48, (math.floor(end_y * 4096 + 0.5) + 409) & 0xFFFFFFFF)
    replay:u32(player + 0x4C, math.floor(end_z * 4096 + 0.5) & 0xFFFFFFFF)
    replay:u8(field + 0x36B4, 2)
    replay:u16(field + 0x36B6, index)
    replay:u32(field + 0x36BC, chest_base + index * 0x24)
    replay:advance(40)
    local arrived = false
    for i = last_action + 1, #replay.utterances do
      arrived = arrived or replay.utterances[i].text == "Press A to open the treasure chest."
    end
    assert(arrived, "autowalk did not acknowledge the exact selected chest")
    replay:u8(field + 0x36B4, 0)
    replay:u32(player + 0x44, 8 * 4096)
    replay:u32(player + 0x48, 410)
    replay:u32(player + 0x4C, 24 * 4096)
    replay:advance()
  end
  for i = first_chest_speech, #replay.utterances do
    local text = replay.utterances[i].text
    assert(not text or not text:find("no verified interaction position", 1, true),
      "a live generated chest was rejected by the list")
  end
  print("Both generated blue chests passed listing, Directions, autowalk, and exact action completion.")

end
