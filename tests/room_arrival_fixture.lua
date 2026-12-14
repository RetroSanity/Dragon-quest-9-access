local file = assert(io.open((os.getenv("DQ9_TEST_MOD") or "mod") .. "/dq9-access.lua", "rb"))
local source = file:read("a")
file:close()

local function section(first, after)
  local start = assert(source:find(first, 1, true))
  return source:sub(start, assert(source:find(after, start + 1, true)) - 1)
end

local room, x, y, z, fall_speed = 5707, 5, 1, 8, 0
local spoken, walking, reads, loaded = nil, nil, 0, true
local door_open, progress = false, 1406
local board = [[DQ9-ROOM-ROUTES 2
X 5707 5701 1406 5703 0 0 0 0 5702 4096 8192 0 5701 0 0 0
X 5700 5707 1406 5701 1 0 0 0 5707 0 0 0
J 5707 5702 4096 8192 0 20480 4096 32768
T 5707 1406 24576 4096 36864 5702 4096 8192 0 5707 8192 0 0 @90
K 5707 1406 90 5702 3 4096 8192 0 12288 8192 0
J 5702 5707 8192 0 0 24576 4096 36864
X 404 401 1406 402 1 12288 4096 16384 403 -12288 0 0 401 0 0 8192 !0 8192 0 8192
X 4501 4507 1406 4505 0 0 0 38912 4507 0 20480 124928 !0 0 4096 139264
J 4501 4507 0 20480 124928 0 691 69222
C 5500 1406 4096 8192 0 5501 4096 8192 0 5500 8192 0 0
J 4401 4413 24932 184320 -183763 39485 16794 -137298
J 4413 4401 -1229 8192 17203 -15401 152822 -169574
4401 -15401 152822 -169574 4413 24932 184320 -183763 4401 -1229 8192 17203
J 400 407 45056 -4096 -16384 40960 1024 -8192
J 407 406 32768 1024 -12288 32768 512 -32768
J 406 400 -40960 4096 49152 -45056 -15974 36864
C 400 1601 -57344 -8192 -98304 407 45056 -4096 -16384 406 32768 1024 -12288 400 -40960 4096 49152
C 400 1602 -57344 -8192 -98304 407 45056 -4096 -16384 406 32768 1024 -12288 400 -40960 4096 49152
C 400 1902 -57344 -8192 -98304 407 45056 -4096 -16384 406 32768 1024 -12288 400 -40960 4096 49152
G 8701 8 container -33054 -2088 -8888 -27451 -2867 12771
G 8701 9 container -33054 -2088 -8888 -27451 -2867 12771
G 8701 10 chest 4096 0 4096 -27451 -2867 12771
G 8701 11 cupboard 8192 0 4096 -27451 -2867 12771
]]
local env
env = setmetatable({
  DIR = "",
  io = {open = function()
    return {read = function() return board end, close = function() end}
  end},
  MAPID = 10,
  PLAYER_PTR = 20,
  u16 = function(address) return address == 1000 + 0xAC and fall_speed or room end,
  u32 = function(address) return address == 20 and 1000 or 0 end,
  inram = function(address) return address == 1000 end,
  here_code = function() return room end,
  u8 = function() return 1 end,
  in_battle = function() return false end,
  fading = function() return not loaded end,
  navigation_field_ready = function() return loaded end,
  player_pos = function() reads = reads + 1 return x, y, z end,
  observe_nav_layout = function() end,
  story_now = function() return progress end,
  STORY_BASE = 3000,
  KEY_NAMES = {"the Thief Key", "the Magic Key", "the Ultimate Key"},
  flag_bit = function(address, flag) return address == 3000 + 0x8C and flag == 90 and door_open end,
  room_live_warp = function(leg) return leg end,
  room_itinerary_door = function(plan, stage) return plan.legs[stage] end,
  start_walk = function(_, leg) walking = leg end,
  stop_walk = function(message) spoken = message env.ROOM_WALK = nil end,
  sel_item = {},
}, {__index = _G})
assert(load(section("function room_plan_link(", "do\nlocal itinerary_catalog")
  .. "\ndo\n" .. section("local itinerary_catalog, gate_catalog", "local function room_key_action(") .. "\nend\n"
  .. section("function room_walk_step(", "function enters_other_warp("), "room arrival", "t", env))()

do
  local original_warp, original_catalog = env.room_live_warp, env.native_room_itineraries
  local cell = {same_room_door = true, lock_key = 3}
  env.room_live_warp = function(marker, action)
    assert(action and marker.from_room == 8701 and marker.x == -27451 / 4096)
    return cell
  end
  assert(load("do\n" .. section("local itinerary_catalog, gate_catalog", "-- A closed panel can hide"),
    "locked loot in an original room", "t", env))()
  room = 8701
  local function component(part)
    return string.pack("<I2", part) .. string.rep("\0", 12)
  end
  local other_panels = component(10) .. component(11)
  local map = {scene_revision = component(8) .. component(9) .. other_panels}
  local pot = {container = 40, x = -33054 / 4096, fy = -2088 / 4096, z = -8888 / 4096}
  local adjacent = {container = 68, x = pot.x + 0.01, fy = pot.fy, z = pot.z}
  assert(env.native_route_gate(map, pot) == cell)
  assert(not env.native_route_gate(map, adjacent))
  assert(env.native_route_gate(map, {chest = 40, x = 1, fy = 0, z = 1}) == cell)
  assert(env.native_route_gate(map, {gkind = 5, use_volume = {x = 2, z = 1}, fy = 0}) == cell)
  map.scene_revision = component(9) .. other_panels
  assert(env.native_route_gate(map, pot) == cell)
  map.scene_revision = other_panels
  assert(not env.native_route_gate(map, pot))

  local original_items = env.map_items
  room = 4413
  local middle = {container = 80, container_id = 524,
    x = -32808 / 4096, fy = 16793 / 4096, z = -185794 / 4096}
  local front = {container = 90, container_id = 526,
    x = -31989 / 4096, fy = 16793 / 4096, z = -182108 / 4096}
  local side = {container = 100, container_id = 525,
    x = -29532 / 4096, fy = 16793 / 4096, z = -185794 / 4096}
  local intact = {middle, front, side}
  env.map_items = function() return intact end
  assert(not env.navigation_breakable_prerequisite({scene_revision = component(7)}, middle))
  local open = {scene_revision = component(6)}
  assert(env.navigation_breakable_prerequisite(open, middle) == front)
  assert(not env.navigation_breakable_prerequisite(open, side))
  intact = {middle, side}
  assert(env.navigation_breakable_prerequisite(open, middle) == side)
  intact = {middle, front}
  assert(env.navigation_breakable_prerequisite(open, middle) == front)
  intact = {middle}
  assert(not env.navigation_breakable_prerequisite(open, middle))
  local west = {container = 10, container_id = 529, x = 19537 / 4096, fy = 409 / 4096, z = -38830 / 4096}
  local back = {container = 11, container_id = 530, x = 22814 / 4096, fy = 409 / 4096, z = -40427 / 4096}
  local south = {container = 12, container_id = 531, x = 22814 / 4096, fy = 409 / 4096, z = -38010 / 4096}
  local terrain = {name = "X04A1800"}
  local original_selected = env.selected_container
  local original_x, original_y, original_z, original_reads = x, y, z, reads
  env.selected_container = function() return false end
  env.map_items = function() return {west, back, south} end
  room, x, y, z = 4418, 2, 1.6, -10
  assert(env.navigation_breakable_prerequisite(terrain, back) == west)
  assert(env.navigation_breakable_prerequisite(terrain, south) == west)
  x, y, z = 4, 0.1, 0.5
  assert(env.navigation_breakable_prerequisite(terrain, back) == south)
  assert(not env.navigation_breakable_prerequisite(terrain, south))
  env.map_items = function() return {back, south} end
  x, y, z = 3.9976, 0.1, -9.4026
  assert(not env.navigation_breakable_prerequisite(terrain, back))
  assert(not env.navigation_breakable_prerequisite(terrain, south))
  room = 4417
  local front = {container = 21, container_id = 528, x = 5980 / 4096, fy = 409 / 4096, z = -39034 / 4096}
  local rear = {container = 22, container_id = 527, x = 5980 / 4096, fy = 409 / 4096, z = -41492 / 4096}
  env.map_items = function() return {rear, front} end
  assert(env.navigation_breakable_prerequisite({name = "X04A1700"}, rear) == front)
  y = 1.6
  assert(not env.navigation_breakable_prerequisite({name = "X04A1700"}, rear))
  assert(not env.navigation_breakable_prerequisite(terrain, rear))
  local wind_front = {container = 23, container_id = 532, x = 12165 / 4096, fy = 327 / 4096, z = 21053 / 4096}
  local wind_rear = {container = 24, container_id = 533, x = 14622 / 4096, fy = 327 / 4096, z = 19415 / 4096}
  room = 4421
  env.map_items = function() return {wind_front, wind_rear} end
  assert(env.navigation_breakable_prerequisite({name = "X04A2100"}, wind_rear) == wind_front)
  env.map_items = function() return {wind_rear} end
  assert(not env.navigation_breakable_prerequisite({name = "X04A2100"}, wind_rear))
  env.selected_container = original_selected
  x, y, z, reads = original_x, original_y, original_z, original_reads
  env.map_items = original_items
  env.room_live_warp, env.native_room_itineraries = original_warp, original_catalog
  room = 5707
end

local itinerary = assert(env.native_room_itineraries(5707))[1]
local expected = assert(itinerary.legs[1].landing)
assert(expected.x == 5 and expected.y == 1 and expected.z == 8)
assert(itinerary.legs[2].landing == nil)

do
  local returning = assert(env.native_room_itineraries(5707)[2])
  local goal = {container = 40}
  local destination = assert(returning.legs[2].landing)
  assert(returning.terminal == nil and returning.ax == destination.x and returning.ay == destination.y
    and returning.az == destination.z)
  assert(not env.room_itinerary_available(returning, {}, goal))
  local stage, key = env.room_itinerary_unlock(returning, {}, goal)
  assert(stage == 1 and key.flag == 90 and key.key == 3)
  door_open = true
  assert(env.room_itinerary_available(returning, {}, goal))
  assert(not env.room_itinerary_unlock(returning, {}, goal))
  progress = 1902
  assert(env.room_itinerary_available(returning, {}, goal))
  door_open = false
  assert(not env.room_itinerary_available(returning, {}, goal))
  local late_stage, late_key = env.room_itinerary_unlock(returning, {}, goal)
  assert(late_stage == 1 and late_key == key)
  progress = 2000
  assert(not env.room_itinerary_unlock(returning, {}, goal))
  progress = 1405
  assert(not env.room_itinerary_available(returning, {}, goal))
  assert(not env.room_itinerary_unlock(returning, {}, goal))
  progress = 1406
end

do
  local trip = assert(env.native_room_itineraries(5500))[1]
  assert(trip.chest and #trip.legs == 2 and trip.terminal == nil)
  assert(env.room_itinerary_available(trip, {}, {chest = 12}))
  assert(not env.room_itinerary_available(trip, {}, {container = 12}))
  assert(not env.room_itinerary_available(trip, {}, {id = 5501, kind = 0}))
  progress = 1405
  assert(not env.room_itinerary_available(trip, {}, {chest = 12}))
  progress = 1406
end

local function walk()
  env.ROOM_WALK = {goal = env.sel_item, stage = 1, legs = itinerary.legs, story = 1406}
  spoken, walking = nil, nil
  return env.ROOM_WALK
end

local plan = walk()
room, loaded = 5702, false
env.room_walk_step(false)
assert(plan.stage == 1 and reads == 0)
loaded, x = true, nil
env.room_walk_step(false)
assert(plan.stage == 1 and reads == 1 and not walking)
x, y = 5, 2
env.room_walk_step(false)
assert(not env.ROOM_WALK and not walking and spoken:find("different landing", 1, true))

plan, x, y = walk(), 5.2, 1.03
env.room_walk_step(false)
assert(plan.stage == 2 and walking == itinerary.legs[2])

do
  plan, room, env.frame = walk(), 5707, 40
  plan.transfer = 0
  env.room_walk_step(false)
  assert(not walking and plan.stage == 1)
  room, loaded = 5702, false
  env.room_walk_step(false)
  assert(not walking and plan.stage == 1)
  loaded = true
  env.room_walk_step(false)
  assert(plan.stage == 2 and not plan.transfer and walking == itinerary.legs[2])
end

do
  env.ROOM_WALK = nil
  local field_generation, event, code = 1, 10, 5707
  local entry = assert(itinerary.legs[1])
  local stub = setmetatable({
    access_routes = {},
    navigation_generation = function() return field_generation end,
    access_route_event_stamp = function() return event end,
    here_code = function() return code end,
    start_walk = function(_, leg) walking = leg end,
  }, {__index = env})
  local step, begin = assert(load("local walk\n"
    .. section("local function stop_walk(", "dq9_debug = function()")
    .. section("function walk_event_started(", "function start_walk(")
    .. section("function wait_for_room_landing(", "function enters_other_warp(")
    .. section("local function walk_step(", "\tif walk.exit_report then")
    .. "\nend\nreturn walk_step, function(state, plan) walk, ROOM_WALK = state, plan end",
    "room transition frame order", "t", stub))()
  stub.say = function(message) spoken = message end
  stub.walk_prepare_step = function() error("unexpected preparation") end
  local function reset(entry_frame)
    room, code, loaded, field_generation = 5707, 5707, true, 1
    x, y, z, fall_speed = 5, 1, 8, 0
    walking, spoken = nil, nil
    stub.frame = 200
    local trip = {goal = stub.sel_item, stage = 1, legs = itinerary.legs, story = progress}
    begin({item = {id = entry.id}, code = code, room_leg = true, route_generation = 1,
      selection = stub.sel_item, event = event, room_entry_frame = entry_frame}, trip)
    return trip
  end
  local retained = reset(199)
  event = event + 1
  step(false)
  assert(stub.ROOM_WALK == retained and retained.transfer == 0 and not walking)
  step(false)
  assert(stub.ROOM_WALK == retained and retained.transfer == 1 and not walking)
  room, code, field_generation = entry.id, entry.id, nil
  step(false)
  assert(retained.stage == 1 and not walking)
  field_generation, fall_speed = 2, 1
  step(false)
  assert(retained.stage == 1 and not walking)
  fall_speed = 0
  step(false)
  assert(retained.stage == 2 and not retained.transfer and walking == itinerary.legs[2])

  reset(nil)
  event = event + 1
  step(false)
  assert(not stub.ROOM_WALK and not walking)

  reset(199)
  event = event + 1
  step(false)
  step(true)
  assert(not stub.ROOM_WALK and not walking and spoken == "Stopped.")

  reset(199)
  event = event + 1
  step(false)
  room, code = 5704, 5704
  step(false)
  assert(not stub.ROOM_WALK and not walking and spoken:find("different room", 1, true))

  local stalled = reset(199)
  event = event + 1
  step(false)
  stalled.transfer = 90
  step(false)
  assert(not stub.ROOM_WALK and not walking and spoken:find("did not take you through", 1, true))

  local direct = reset(nil)
  room, code, loaded = entry.id, entry.id, false
  step(false)
  assert(stub.ROOM_WALK == direct and direct.transfer == 0)
  loaded, field_generation = true, 2
  step(false)
  assert(direct.stage == 2 and walking == itinerary.legs[2])
end
if source:find("local parked = not room_leg and ROOM_WALK", 1, true) then
  local next_leg = env.start_walk
  env.MAPIDS = env.MAPIDS or {}
  local request = assert(load(section("function grotto_navigation_room(", "local function map_name()")
    .. section("function start_walk(", "function walk_prepare_step(")
    .. "\nreturn start_walk", "resume after door unlock", "t", env))()
  env.start_walk = function(chain, leg)
    next_leg(chain, leg)
    env.WALK_PREPARE = {}
  end
  plan = walk()
  plan.waiting = true
  local before = reads
  env.room_walk_step(true)
  assert(not walking and plan.stage == 1 and reads == before)
  request()
  assert(not plan.waiting and plan.stage == 2 and walking == itinerary.legs[2])
  assert(env.WALK_PREPARE.resume_goal == plan.goal)

  local saved = walk()
  env.ROOM_WALK, env.ROOM_DIRECTIONS, env.WALK_PREPARE = nil, saved, nil
  request()
  assert(env.ROOM_WALK == saved and saved.stage == 2 and walking == itinerary.legs[2])
  assert(env.WALK_PREPARE.resume_goal == saved.goal)
  env.ROOM_DIRECTIONS, env.WALK_PREPARE, env.start_walk = nil, nil, next_leg
end
do
  local enabled = {[13] = true}
  local scene = {ready = true, name = "C04A0600", scene = {enabled = enabled}}
  assert(load("local active_nav = ...\n" .. section("function nav_scene_components(", "local automatic_door_rules")
    .. section("function room_exit_matches(", "function room_live_warp(")
    .. section("local function room_itinerary_story_matches(", "-- A missing story flag")
    .. section("function is_realm_island_west_chest(", "function is_heights_upper_chest(")
    .. section("function realm_northwest_wing(", "function say_guide(")
    .. section("function palace_lower_reentry(", "local function prepare_walk("), "Verified field routes", "t", env))(scene)
  room = 1900
  local town = {name = "M09A0000"}
  local well = {id = 1914, kind = 1, x = 29.115, fy = 0, z = -11.377}
  local workshop = assert(env.bloomingdale_well_itinerary(town, well))
  assert(not env.bloomingdale_well_itinerary(town, {id = 1914, kind = 0, x = well.x, fy = 0, z = well.z}))
  assert(not env.bloomingdale_well_itinerary(town, {id = 1913, kind = 1, x = well.x, fy = 0, z = well.z}))
  local yard_door, street_door = table.unpack(workshop.legs)
  assert(yard_door.from_room == 1900 and yard_door.id == 1902 and yard_door.kind == 1)
  assert(street_door.from_room == 1902 and street_door.id == 1900 and street_door.kind == 0)
  room, x, y, z, fall_speed = 1902, yard_door.landing.x, yard_door.landing.y, yard_door.landing.z, 1
  assert(env.room_plan_arrived(yard_door) == nil)
  fall_speed = 0
  assert(env.room_plan_arrived(yard_door))
  room, x, y, z = 1900, 0.55, -1.29, 8.85
  assert(not env.room_plan_arrived(street_door))
  x, y, z = street_door.landing.x, street_door.landing.y, street_door.landing.z
  assert(env.room_plan_arrived(street_door))

  local palace = {name = "C04A0000"}
  local lower_west = {id = 406, kind = 0, x = -10, z = 7, y0 = -4, y1 = -3, code = 400}
  local lower_east = {id = 406, kind = 0, x = 10, z = 7, y0 = -4, y1 = -3, code = 400}
  for _, phase in ipairs({1601, 1602, 1902}) do
    progress = phase
    for _, passage in ipairs({lower_west, lower_east}) do
      local trip = assert(env.palace_lower_passage_itinerary(palace, passage))
      assert(#trip.legs == 3)
      assert(env.room_exit_matches(passage, trip.terminal))
      room = 400
      env.sel_item, env.ROOM_WALK = passage, {
        goal = passage, legs = trip.legs, terminal = trip.terminal, story = phase, stage = 1,
      }
      local plan = env.ROOM_WALK
      env.room_walk_step(false)
      assert(walking == trip.legs[1])
      for index, leg in ipairs(trip.legs) do
        room, x, y, z = leg.id, leg.landing.x, leg.landing.y, leg.landing.z
        env.room_walk_step(false)
        assert(plan.stage == index + 1)
        assert(walking == (trip.legs[index + 1] or trip.terminal))
      end
      env.ROOM_WALK = nil
    end
  end
  progress = 1406
  assert(not env.palace_lower_passage_itinerary(palace, lower_west))

  local courtyard = assert(env.native_room_itineraries(5700))[1]
  local lower_door = {id = 5701, kind = 1, x = 0, fy = 0, z = 0}
  for _, phase in ipairs({1406, 1501, 1901, 1902}) do
    progress = phase
    assert(env.room_itinerary_available(courtyard, {}, lower_door))
  end
  for _, phase in ipairs({1404, 1405, 1407, 1910, 2000}) do
    progress = phase
    assert(not env.room_itinerary_available(courtyard, {}, lower_door))
  end
  progress = 1406
  local other_entrance = assert(env.native_room_itineraries(404))[1]
  local requested = {id = 402, kind = 0, x = 2, fy = 0, z = 2}
  local terminal = assert(other_entrance.terminal)
  assert(terminal.from_room == 401 and terminal.id == 402 and terminal.kind == 1)
  assert(terminal.x == 3 and terminal.y == 1 and terminal.z == 4)
  assert(env.room_itinerary_available(other_entrance, {}, requested))
  progress = 1902
  assert(not env.room_itinerary_available(other_entrance, {}, requested))
  progress = 1406
  assert(not env.room_itinerary_available(other_entrance, {}, {id = 402, kind = 0, x = 2, fy = 0, z = 3}))
  assert(not env.room_itinerary_available(other_entrance, {}, {id = 403, kind = 0, x = 2, fy = 0, z = 2}))
  assert(not env.room_itinerary_available(other_entrance, {}, terminal))

  local one_room = assert(env.native_room_itineraries(4501))[1]
  assert(#one_room.legs == 1 and one_room.legs[1].id == 4507)
  assert(env.room_itinerary_available(one_room, {}, {id = 4505, kind = 0, x = 0, fy = 1, z = 34}))
  assert(not env.room_itinerary_available(one_room, {}, {id = 4505, kind = 0, x = 0, fy = 1, z = 35}))
  local hall = {id = 4505, kind = 0, x = 0, fy = 1, z = 34}
  one_room.goal, one_room.stage = hall, 1
  env.sel_item, env.ROOM_WALK, walking = hall, one_room, nil
  room, x, y, z, fall_speed = 4507, 0, 1, 16.9, 81
  env.room_walk_step(false)
  assert(one_room.stage == 1 and walking == nil)
  y, fall_speed = 691 / 4096, 0
  env.room_walk_step(false)
  assert(one_room.stage == 2 and walking == one_room.terminal and walking.id == 4505)
  y = 4
  assert(not env.room_plan_arrived(one_room.legs[1]))

  local stair = {id = 407, kind = 0, x = 12.063, fy = 1.969, z = -8.729}
  env.frame = 100
  room = 406
  scene.ready = false
  assert(not env.palace_lower_reentry(stair, 9.35, 0.18, 10.35))
  scene.ready = true
  assert(not env.palace_lower_reentry(stair, 9.35, 0.18, 10.35))
  enabled[13], enabled[15] = false, true
  assert(not env.palace_lower_reentry(stair, 9.35, 0.18, 10.35))
  enabled[15] = false
  assert(not env.palace_lower_reentry(stair, 9.35, 1, 10.35))
  assert(not env.palace_lower_reentry(stair, -9.35, 0.18, 10.35))
  local exit, reentry = env.palace_lower_reentry(stair, 9.35, 0.18, 10.35)
  assert(exit == reentry.legs[1] and exit.from_room == 406 and exit.id == 400)
  assert(reentry.goal == stair and reentry.legs[2].from_room == 400 and reentry.legs[2].id == 406)
  env.sel_item, env.ROOM_WALK, walking = stair, reentry, nil
  room, x, y, z = 400, 12.01, -3.8, 8.64
  env.room_walk_step(false)
  assert(reentry.stage == 2 and walking == reentry.legs[2])
  room, x, y, z = 406, -9.35, 0.18, 10.35
  assert(env.room_plan_arrived(reentry.legs[2]))

  local upper = {id = 9107, kind = 0, x = -0.136, fy = 3, z = 9.618}
  room, scene.name = 9105, "T02A0500"
  assert(not env.verified_ascent_reentry(upper, 10.87, 2.1, -6.29))
  local outside, ascent = env.verified_ascent_reentry(upper, 10.87, 0.098, -6.29)
  assert(outside == ascent.legs[1] and outside.from_room == 9105 and outside.id == 9106)
  env.sel_item, env.ROOM_WALK, walking = upper, ascent, nil
  room, x, y, z = 9106, 3.52, 0.08, 13.5
  env.room_walk_step(false)
  assert(ascent.stage == 2 and walking == ascent.legs[2])
  room, x, y, z = 9105, -11.62, 1.999, 14.64
  assert(env.room_plan_arrived(ascent.legs[2]))
  y = 0.1
  assert(not env.room_plan_arrived(ascent.legs[2]))

  -- The upper treasury arrival retains the selected chest through both original warps.
  local chest = {kind = 1, chest = 10, x = -11.2, fy = 49, z = -49.6, code = 4401}
  local old_map_items = env.map_items
  env.map_items = function() return {chest} end
  room, x, y, z = 4401, 7.1, 45.2, -42.4
  local old_can_reach = env.DQ9_REALM_VINE.can_reach_exit
  env.DQ9_REALM_VINE.can_reach_exit = function(door, sx, sy, sz)
    assert(door.id == 4413 and sy == y and sz == z)
    return sx == x
  end
  local again, circuit = env.verified_ascent_reentry(chest, x, y, z)
  assert(not env.verified_ascent_reentry(chest, x + 2, y, z))
  env.DQ9_REALM_VINE.can_reach_exit = old_can_reach
  assert(again and circuit and circuit.goal == chest)
  assert(again.id == 4413 and circuit.legs[2].id == 4401)
  assert(not env.verified_ascent_reentry(chest, -3.76, 37.1, -41.4))
  env.sel_item, env.ROOM_WALK, walking = chest, circuit, nil
  room, x, y, z = 4413, 39485 / 4096, 16794 / 4096, -137298 / 4096
  env.room_walk_step(false)
  assert(circuit.stage == 2 and walking == circuit.legs[2])
  room, x, y, z = 4401, -15401 / 4096, 152822 / 4096, -169574 / 4096
  env.room_walk_step(false)
  assert(circuit.stage == 3 and walking == chest)

  local hall_chest = {chest = 11, x = -27.36, fy = 2.6, z = -37.91, code = 4404}
  env.map_items = function() return {hall_chest} end
  room, x, y, z, scene.name = 4404, 28.96, 0.875, -17.23, "X04A0400"
  local alternatives = env.realm_hall_return_itineraries(hall_chest)
  local through_annex = alternatives[1]
  through_annex.goal, through_annex.stage = hall_chest, 1
  assert(through_annex.legs[1].id == 4407 and through_annex.legs[2].id == 4404)
  assert(alternatives[2].legs[1].id == 4405 and alternatives[3].legs[1].id == 4407)
  assert(alternatives[4].legs[1].id == 4400)
  env.sel_item, env.ROOM_WALK, walking = hall_chest, through_annex, nil
  room, x, y, z = 4407, -11.6, 0.1, 32.5
  env.room_walk_step(false)
  assert(through_annex.stage == 2 and walking == through_annex.legs[2])
  room, x, y, z = 4404, -12, 2.7, -28.7
  env.room_walk_step(false)
  assert(through_annex.stage == 3 and walking == hall_chest)
  local lower = {chest = 10, x = 27.35, fy = -3.79, z = -2.26, code = 4404}
  local treasury_return = assert(env.realm_hall_return_itineraries(lower))[1]
  assert(treasury_return.legs[3].id == 4404 and treasury_return.ay == -4.68)
  assert(treasury_return.ax == -25 and treasury_return.az == -3.2)
  assert(env.realm_hall_return_itineraries({chest = 10, x = lower.x, fy = 2.1, z = lower.z}) == nil)

  for _, wing in ipairs({
    {chest = {chest = 10, x = -14.49, fy = 0.25, z = 7.69, code = 4409},
      first_z = -12.2, landing_z = 4.49},
    {chest = {chest = 10, x = 2.52, fy = 0.25, z = -22.46, code = 4409},
      first_z = 4.22, landing_z = -12.32},
  }) do
    local trip = assert(env.realm_interior_three_treasure(wing.chest))
    local exit, back = table.unpack(trip.legs)
    assert(exit.id == 4410 and exit.z == wing.first_z and back.id == 4409)
    assert(trip.ax == back.landing.x and trip.ay == back.landing.y and trip.az == wing.landing_z)
    trip.goal, trip.stage = wing.chest, 1
    env.map_items = function() return {wing.chest} end
    env.sel_item, env.ROOM_WALK, walking = wing.chest, trip, nil
    room, x, y, z = 4410, exit.landing.x, exit.landing.y + 0.1, exit.landing.z
    env.room_walk_step(false)
    assert(trip.stage == 2 and walking == back)
    room, x, y, z = 4409, back.landing.x, back.landing.y + 0.1, back.landing.z
    env.room_walk_step(false)
    assert(trip.stage == 3 and walking == wing.chest)
  end
  assert(not env.realm_interior_three_treasure({chest = 10, x = 2.52, fy = 3, z = -22.46}))

  -- Reuse the original selection through the physical standing positions
  -- observed after each doorway and stair. The authored height alone can
  -- differ by more than the normal acceptance tolerance.
  local common = {
    {4404, 0.3501, -0.2959, -2}, {4406, 0, 0.0994, 2.25},
    {4405, -15.15, 0.0994, -16.24}, {4404, -29.6, 3.2578, -15.9},
    {4407, 12.21, 1.6987, -25}, {4404, -18.96, 0.2014, -36.7},
    {4408, 0, 0.198, 0}, {4400, -3.77, 8.1987, -28},
    {4409, 0, 0.2678, 12.2},
  }
  local function replay(requested, trip, positions)
    env.sel_item, env.ROOM_WALK, walking = requested, trip, nil
    local live = setmetatable({}, {__index = requested})
    env.map_items = function() return {live} end
    assert(#trip.legs == #positions)
    for i, pose in ipairs(positions) do
      room, x, y, z = table.unpack(pose)
      env.room_walk_step(false)
      assert(trip.stage == i + 1, ("wrong handoff at leg %d in room %d"):format(i, room))
      assert(walking == (trip.legs[i + 1] or live))
      assert(env.sel_item == (trip.legs[i + 1] and requested or live))
    end
  end
  local old_warp = env.room_live_warp
  local shortcut_open
  env.room_live_warp = function(leg)
    if leg.from_room == 4400 and leg.id == 4412 and not shortcut_open then return end
    return old_warp(leg)
  end
  local ground = {chest = 10, x = 17.55, fy = .2, z = -14.35, code = 4400}
  local high_red = {chest = 10, x = 15.84, fy = 13.1, z = -32.65, code = 4400}
  local blue = {chest = 11, x = -41.31, fy = 20.2, z = -38.16, code = 4400}
  local interior_two = {kind = 0, id = 4408, x = -3.3, fy = 8, z = -30.1, code = 4400}
  local routing = section("function navigation_prerequisite(it)", "function nav_variant_pending(")
  local old_say, old_available, old_grotto, old_probe = env.say, env.navigation_item_available, env.DQ9_GROTTO,
    env.nav_for
  env.say = function(message) spoken = message end
  env.navigation_item_available = function() return true end
  env.DQ9_GROTTO = {is_generated = function() return false end}
  env.nav_for = function() error("A guidance-only request started a movement search") end
  assert(load("local active_nav = ...\n" .. routing, "navigation prerequisites", "t", env))(scene)
  local walk_request = assert(load(section("local function prepare_walk(", "-- something at another height")
    .. "\nreturn prepare_walk", "walk request", "t", env))()
  assert(load(section("function route_prepare(", "function route_request("), "directions request", "t", env))()
  local name = scene.name
  scene.name = "X04A0000"
  for _, origin in ipairs({{-1.87, -5.8, .54}, {0, .198, -20}, {-3.77, 8.20, -28}}) do
    room = 4400
    x, y, z = table.unpack(origin)
    for _, item in ipairs({{ground, "Interior 6"}, {high_red, "Interior 3"}, {blue, "northwest passage"}}) do
      local handled, hint, target, trip = env.realm_progression_prerequisite(item[1])
      assert(handled and hint:find(item[2], 1, true) and not target and not trip)
      env.ROOM_WALK, env.ROOM_DIRECTIONS, env.walk, env.route, spoken = nil, nil, nil, nil, nil
      walk_request(item[1])
      assert(spoken == hint and not env.ROOM_WALK and not env.walk)
      spoken = nil
      env.route_prepare(item[1])
      assert(spoken == hint and not env.ROOM_DIRECTIONS and not env.route)
    end
  end
  room, x, y, z = 4400, -1.87, -5.8, .54
  local _, _, _, trip = env.realm_progression_prerequisite(interior_two)
  assert(trip and trip.terminal.id == 4408 and trip.legs[1].id == 4404)
  room, x, y, z = 4404, .35, 2.70, -2
  assert(not env.room_plan_arrived(trip.legs[1]), "must reject the wrong floor")
  room, x, y, z, fall_speed = 4404, .35, -.2959, -2, 1
  assert(env.room_plan_arrived(trip.legs[1]) == nil, "must wait for native motion")
  fall_speed = 0
  assert(env.room_plan_arrived(trip.legs[1]))

  shortcut_open = true
  room, x, y, z = 4400, -1.87, -5.8, .54
  local _, _, _, shortcut = env.realm_progression_prerequisite(ground)
  assert(shortcut and shortcut.goal == ground and shortcut.legs[1].id == 4412)
  replay(ground, shortcut, {{4412, -2.56, .1986, 1.17}, {4400, 14.12, .1977, -9.2}})

  for _, test in ipairs({
    {high_red, 11, 13.0989, -31.34},
    {blue, -.82, 20.2981, -31.47},
    {ground, 14.12, .1977, -9.2},
  }) do
    room, x, y, z = 4400, test[2], test[3], test[4]
    local _, hint, _, trip_at_approach = env.realm_progression_prerequisite(test[1])
    assert(not hint and not trip_at_approach)
  end
  room, x, y, z = 4400, -40.04, 20.30, -36.49
  local _, return_hint = env.realm_progression_prerequisite(interior_two)
  assert(return_hint and return_hint:find("east stairs into Interior 4, main section", 1, true))
  room, x, y, z = 4400, -.82, 20.2981, -31.47
  local _, red_hint = env.realm_progression_prerequisite(high_red)
  local east_entry_text = assert(red_hint:find("east stairs into Interior 4, main section", 1, true))
  local east_passage_text = assert(red_hint:find("east passage back to Interior 3", east_entry_text, true))
  assert(red_hint:find("east stairs to the red-chest ledge outside", east_passage_text, true))

  local old_reach, test_warp = env.DQ9_REALM_VINE.can_reach_exit, env.room_live_warp
  env.room_live_warp = function(leg)
    local door = test_warp(leg)
    if not door then return end
    if door.from_room == 4410 and door.z == 17 then door.label = "west stairs out toward the blue chest and next light bridge" end
    return door
  end
  local local_path = true
  env.DQ9_REALM_VINE.can_reach_exit = function(exit, sx, sy, sz)
    assert(exit.z == 17 and sx == x and sy == y and sz == z)
    return local_path
  end

  for _, exit in ipairs({
    {kind = 0, id = 4409, x = 11.18, fy = 0, z = 8.9, code = 4410},
    {kind = 0, id = 4409, x = 14, fy = 0, z = -15.1, code = 4410},
    {kind = 0, id = 4400, x = 13.04, fy = 0, z = 17.5, code = 4410},
  }) do
    room, x, y, z = 4410, -14.15, .198, 12.9
    local handled, hint, out, crossing = env.realm_progression_prerequisite(exit)
    assert(handled and out == crossing.legs[1] and out.z == 17)
    assert(hint:find("west stairs", 1, true) and crossing.onward:find("east stairs", 1, true))
    assert(#crossing.legs == 2 and crossing.legs[2].x == -.5)
    assert(crossing.goal == exit and env.room_exit_matches(exit, crossing.terminal))
    env.ROOM_WALK, env.sel_item, walking = crossing, exit, nil
    env.room_walk_step(false)
    assert(walking == out)
    room, x, y, z = 4400, -6.3301, 20.2969, -34.5100
    env.room_walk_step(false)
    assert(crossing.stage == 2 and walking == crossing.legs[2] and walking.x == -.5)
    room, x, y, z = 4410, 13.170, .0986, 13.900
    env.room_walk_step(false)
    assert(crossing.stage == 3 and walking == crossing.terminal and env.sel_item == exit)
    assert(not env.realm_progression_prerequisite(exit))
    room, x, y, z = 4410, -14.0, .198, 12.6
    assert(not env.room_plan_arrived(crossing.legs[2]), "the west stair must not satisfy the east entrance")
    local_path = false
    assert(not env.realm_progression_prerequisite(exit), "a blocked approach must not enter an automatic detour")
    local_path = true
  end
  local west_stair = {kind = 0, id = 4400, x = -15, fy = 0, z = 17, code = 4410}
  assert(not env.realm_progression_prerequisite(west_stair))
  env.ROOM_WALK, env.DQ9_REALM_VINE.can_reach_exit, env.room_live_warp = nil, old_reach, test_warp
  scene.name = name
  env.say, env.navigation_item_available, env.DQ9_GROTTO, env.nav_for =
    old_say, old_available, old_grotto, old_probe
  env.room_live_warp = old_warp

  do
    local was_progress, was_name = progress, scene.name
    local old_warp, old_reach, old_characters, old_actor_id = env.room_live_warp, env.DQ9_REALM_VINE.can_reach_exit,
      env.characters, env.navigation_actor_id
    local actor = {obj = 9000, key = "201", x = 0, fy = .267, z = -10.43, code = 4409, boss = true}
    local live_actor = setmetatable({obj = 9001}, {__index = actor})
    local stairs = {kind = 0, id = 4411, x = 0, fy = 3.03, z = -13.65, code = 4409}
    local exterior_stairs = {kind = 0, id = 4411, x = 2.303, fy = 27.596, z = -36.1, code = 4400}
    env.navigation_actor_id = function(item) if item.key == actor.key then return 201 end end
    env.characters = function() return {live_actor} end
    env.room_live_warp = function(leg, approach_only)
      if leg.from_room ~= room then return end
      local exit = old_warp(leg, approach_only)
      if exit then exit.label = "a published passage" end
      return exit
    end
    env.DQ9_REALM_VINE.can_reach_exit = function(exit, sx, sy, sz)
      assert(sx == x and sy == y and sz == z)
      return exit.id == 4410 and exit.z == -12.2
    end
    progress, room, scene.name = 1701, 4409, "X04A0900"
    enabled[18], enabled[19], enabled[20], enabled[21], enabled[23] = true, true, true, true, true
    for _, target in ipairs({actor, stairs, exterior_stairs}) do
      if target == exterior_stairs then
        room, x, y, z, scene.name = 4400, -.82, 20.2981, -31.47, "X04A0000"
      else
        room, x, y, z, scene.name = 4409, -18.13, .268, -12.32, "X04A0900"
      end
      local handled, _, exit, plan = env.realm_progression_prerequisite(target)
      assert(handled and exit == plan.legs[1] and plan.goal == target)
      assert(plan.legs[1].x == (target == exterior_stairs and -.5 or -20.1))
      assert(plan.legs[2].x == 11.18 and plan.onward:find("central hall", 1, true))
      assert((plan.terminal and plan.terminal.id) == (target ~= actor and 4411 or nil))
      env.ROOM_WALK, env.sel_item, walking = plan, target, nil
      env.room_walk_step(false)
      assert(walking == exit)
      room, x, y, z = 4410, plan.legs[1].landing.x, plan.legs[1].landing.y, plan.legs[1].landing.z
      env.room_walk_step(false)
      assert(plan.stage == 2 and walking == plan.legs[2])
      room, x, y, z = 4409, -20.8, .268, 4.49
      env.room_walk_step(false)
      assert(plan.stage == 3 and walking == (target == actor and live_actor or plan.terminal))
    end
    scene.name = "X04A0900"
    assert(not env.realm_progression_prerequisite(stairs), "the south landing must continue locally")
    assert(env.realm_goreham_guide(4409, -18.13, .268, -12.32, 1, enabled):find("Northwest passage", 1, true))
    assert(env.realm_goreham_guide(4410, 12.28, .198, -15.17, 1):find("East passage back", 1, true))
    assert(env.realm_goreham_guide(4400, -.82, 20.298, -31.47, 1):find("East stairs into Interior 4, main section", 1, true))
    assert(env.realm_goreham_guide(4409, -20.8, .268, 4.49, 1, enabled):find("central double door", 1, true))
    enabled[18], enabled[19] = nil, nil
    assert(env.realm_goreham_guide(4409, 0, .268, -8, 1, enabled):find("Goreham-Hogg", 1, true))
    enabled[20], enabled[21], enabled[23] = nil, nil, nil
    assert(env.realm_goreham_guide(4409, 0, .268, -9, 2, enabled):find("North stairs to Interior 5", 1, true))
    room, x, y, z = 4409, -18.13, .268, -12.32
    assert(not env.realm_progression_prerequisite(stairs), "the opened wing must retain its direct route")
    env.ROOM_WALK, env.room_live_warp, env.DQ9_REALM_VINE.can_reach_exit = nil, old_warp, old_reach
    env.characters, env.navigation_actor_id, progress, scene.name = old_characters, old_actor_id, was_progress, was_name
  end

  local old_connect = env.DQ9_REALM_VINE.hall_connect
  env.DQ9_REALM_VINE.hall_connect = function() end
  env.DQ9_REALM_VINE.can_reach_exit = function(door, sx, sy, sz)
    assert(sx == x and sy == y and sz == z)
    return door.id == 4407 and door.z == -29
  end
  for _, pot in ipairs({
    {container = 8, container_id = 8, x = 10.8, fy = .1, z = -28.1, code = 4404},
    {container = 9, container_id = 9, x = 11.6, fy = .1, z = -27.1, code = 4404},
  }) do
    room, x, y, z = 4404, -26.91, 2.70, -37.07
    local _, _, _, trip = env.realm_progression_prerequisite(pot)
    assert(trip and trip.goal == pot and trip.legs[1].z == -29)
    replay(pot, trip, {{4407, 5.5, .198, 28.35}, {4404, -25.7, .2014, -25.8},
      table.unpack(common, 2, 6)})
  end
  env.DQ9_REALM_VINE.hall_connect, env.DQ9_REALM_VINE.can_reach_exit = old_connect, old_can_reach

  -- The red chest shares a map ID with several disconnected walkways.
  -- Choose the initial bridge approach from the actual supported position.
  do
    local ready, clear, avoid, name = env.nav_ready, env.line_ok3, env.avoid_list, scene.name
    scene.name, room = "X04A0000", 4400
    env.nav_ready = function() return {} end
    env.line_ok3 = function() return true end
    env.avoid_list = function() return {} end
    enabled[19] = true
    local selected = {kind = 1, id = 4404, x = 0, fy = 0, z = -21}
    local shore_chest = {kind = 1, chest = 11, x = -18.01, fy = .1, z = -23.76}
    for _, target in ipairs({selected, shore_chest}) do
      local lane, climb, usable, baked = env.DQ9_REALM_VINE.route(target, -1.87, -5.8, .54, false)
      assert(lane and not climb and usable and baked)
      assert(lane[1][4] == 19 and lane[#lane][3] == -18.9)
      local motion = {realm_steps = lane}
      assert(env.DQ9_REALM_VINE.next_step(motion) and env.DQ9_REALM_VINE.waiting_for_light(motion))
    end
    enabled[19] = nil
    local resumed = assert(env.DQ9_REALM_VINE.route(selected, 0, -2.85, -8.12, false))
    assert(resumed[1][3] == -12.05)
    assert(not env.DQ9_REALM_VINE.route(selected, 0, .198, -18.9, false))
    scene.name, env.nav_ready, env.line_ok3, env.avoid_list = name, ready, clear, avoid
    room = 4404
  end
  local lower_passage = {kind = 0, id = 4407, x = -25.819, fy = 0, z = -28.377}
  local middle_passage = {kind = 0, id = 4407, x = -13.4, fy = 2.5, z = -29}
  local upper_passage = {kind = 0, id = 4407, x = -15.2, fy = 4, z = -45}
  local front_exit = {kind = 0, id = 4400, x = 0.5, fy = 0, z = 0}
  local onward = {kind = 0, id = 4408, x = 0, fy = 7.87, z = -58}
  local native_board = {}
  local previous_byte = env.u8
  env.u8 = function() return 0 end
  env.nav_ready = function() return native_board end
  env.avoid_list = function() return {} end
  env.line_ok3 = function() return false end
  local blocked
  env.route_probe = function(board,sx,sy,sz,gx,gz,gy)
    assert(board == native_board and sx == x and sy == y and sz == z)
    if blocked then return {{gx, gz, gy + 2}}, 0 end
    return {{(sx + gx) / 2, (sz + gz) / 2, (sy + gy) / 2}, {gx, gz, gy}}, 0
  end
  room = 4404
  for _, start in ipairs({{21.5, 1.35, -42.33}, {26.19, .20, -32.18}, {19.4, .20, -35.9}}) do
    x, y, z = table.unpack(start)
    for _, item in ipairs({hall_chest, lower, lower_passage, middle_passage, upper_passage, front_exit}) do
      local route, climb = env.DQ9_REALM_VINE.hall_connect(item, x, y, z)
      assert(route and not climb and math.abs(route[#route][1] + 18.96) < .001)
      local light
      for _, waypoint in ipairs(route) do
        if waypoint[4] == 10 then light = waypoint break end
      end
      assert(light and light[1] < 17)
    end
    local way = env.DQ9_REALM_VINE.hall_connect(onward, x, y, z)
    assert(way and way[#way][3] < -57)
  end
  x,y,z = 21.5,1.35,-42.33
  blocked = true
  assert(not env.DQ9_REALM_VINE.hall_connect(hall_chest, x,y,z),
    "A path on an overlapping floor must not qualify the bridge")
  local candidates = env.realm_hall_return_itineraries(upper_passage)
  assert(candidates[1].legs[1].z == -38.313 and candidates[1].terminal.z == -45)
  env.u8 = previous_byte
  env.map_items = old_map_items

  local leaf = {id = 4400, kind = 0, x = 0, z = 54}
  room = 4411
  assert(not env.DQ9_REALM_VINE.route(leaf, -22.1484, 3.2, 9.1199))
  scene.name = "X04A1100"
  blocked = false
  local east_chest = {chest = 10, x = 14.61, fy = 1.2, z = 22.11}
  enabled[15], enabled[17], enabled[20] = true, true, true
  for _, start in ipairs({{0.7, .297, -28.12}, {21.4, 2.3, -15}, {23.15, 3.798, 3.4}}) do
    x, y, z = table.unpack(start)
    local road, climb, supported, baked = env.DQ9_REALM_VINE.route(east_chest, x, y, z, true)
    assert(road and not climb and supported and baked)
    local lights = {}
    for _, waypoint in ipairs(road) do
      if waypoint[4] then lights[#lights + 1] = waypoint[4] end
    end
    assert(lights[#lights] == 20 and road[#road][1] == 15.65)
  end
  assert(not env.DQ9_REALM_VINE.route(east_chest, 23.15, 0.29, 3.4, true))
  enabled[15], enabled[17], enabled[20] = nil, nil, nil
  local realm = {realm_steps = assert(env.DQ9_REALM_VINE.route(leaf, -22.1484, 3.2, 9.1199))}
  assert(env.DQ9_REALM_VINE.next_step(realm))
  enabled[22] = true
  assert(env.DQ9_REALM_VINE.waiting_for_light(realm))
  enabled[22], scene.ready = false, false
  assert(env.DQ9_REALM_VINE.waiting_for_light(realm))
  scene.ready = true
  assert(not env.DQ9_REALM_VINE.waiting_for_light(realm))
end
print("Itineraries reuse verified landings only after the field is ready")

do
  local terminal = {from_room = 5707, id = 5701, kind = 1, x = -2, y = -2.5, z = 1}
  local door = {id = 5701, kind = 1, x = -2, fy = -2.5, z = 1, locked = true, lock_key = 3}
  local course = {goal = {}, legs = {}, terminal = terminal}
  env.doors = function() return {} end
  env.town_doors = function() return {door} end
  env.gdoor_locked = function(candidate) return candidate.locked end
  env.refresh_route_gate = function() end
  assert(load(section("function room_live_warp(", "function room_plan_link("),
    "original terminal gate selection", "t", env))()
  room = 5707
  assert(env.room_plan_goal(course) == door and door.code == room)
  door.lock_key = 2
  assert(not env.room_plan_goal(course))
  door.locked, door.lock_key = false, nil
  assert(env.room_plan_goal(course) == door)
  door.locked, door.lock_key = true, 3
  room = 5701
  assert(not env.room_plan_goal(course))
  terminal.from_room = room
  assert(not env.room_plan_goal(course))
end

-- The current report begins at the lower Realm exterior, crosses a native
-- door into Interior 1, then requests directions again while the chest is
-- still on a different map. A portal can start loading before the map ID
-- changes. Replaying the request also covers resuming a stopped itinerary.
do
  local map, scene, stamp, phrase = 4400, "X04M0000#4400", 1
  local prepared, crossing, stopped = nil, false, false
  local chest = {chest = 1, code = scene, label = "red treasure chest"}
  local first = {from_room = 4400, id = 4404}
  local second = {from_room = 4404, id = 4406, kind = 0, label = "stairs down to Interior 1-B, a side treasury"}
  local third = {from_room = 4406, id = 4405, kind = 0, x = -15.12, z = -15.70, label = "stairs up to Interior 1-A, the basement"}
  local itinerary_case = {legs = {first, second, third}, goal = chest, stage = 1}
  local stub = setmetatable({
    MAPID = 1,
    frame = 200,
    sel_item = chest,
    u16 = function() return map end,
    u32 = function() return 0 end,
    here_code = function() return scene end,
    place_key = function() return scene end,
    access_route_event_stamp = function() return stamp end,
    access_routes = true,
    navigation_generation = function() return 1 end,
    navigation_field_ready = function() return not stopped end,
    navigation_controls_ready = function() return not stopped end,
    navigation_item_available = function() return true end,
    navigation_coroutine = coroutine.create,
    navigation_resume = coroutine.resume,
    observe_nav_layout = function() end,
    in_battle = function() return false end,
    fading = function() return stopped end,
    navigation_prerequisite = function() end,
    refresh_route_gate = function() end,
    room_itinerary_door = function(plan, stage)
      local exit = plan.legs[stage]
      return exit.from_room == map and exit
    end,
    room_plan_arrived = function() if not stopped then return true end end,
    room_plan_in_destination = function(leg) return leg and leg.id == map end,
    room_plan_link = function(plan, stage) return plan.legs[stage] end,
    DQ9_GROTTO = {is_generated = function() return false end},
    doors = function() return {} end,
    town_doors = function() return {} end,
    screen_axes = function() return 0, -1, 1, 0 end,
    joypad = {set = function() crossing = true end},
    inside_route_trigger = function() return true end,
    DIRS = {{Up = true}},
    say = function(message) phrase = message end,
  }, {__index = _G})
  local step, steer = assert(load("local walk\n"
    .. section("local function stop_walk(", "dq9_debug = function()")
    .. [[
local function prepare_walk(item, _, room_leg)
  prepared_exit = item
  ROOM_WALK = ROOM_WALK or case_itinerary
  walk = {item = room_leg or {id = 4404, kind = 1}, room_leg = true,
    measured_portal = true, code = here_code(), place = place_key(),
    route_trigger = {y0 = 0, y1 = 1}}
end
]]
    .. section("function walk_event_started(", "function reach_around(")
    .. section("function wait_for_room_landing(", "function walk_door_step(") .. "\nend\n"
    .. section("local function walk_step(", "\tif walk.exit_report then")
    .. "\nend\nreturn walk_step, walk_push_direction",
    "selected trip through a measured door", "t", stub))()
  stub.case_itinerary = itinerary_case
  stub.start_walk()
  stub.walk_prepare_step(false)
  assert(stub.ROOM_DIRECTIONS == itinerary_case, "Autowalk must retain the selected route for Directions")
  assert(steer(0, 0, 0.2, 0) and crossing)
  stamp = 2
  step(false)
  assert(stub.ROOM_WALK == itinerary_case and itinerary_case.transfer == 0,
    "a measured portal must retain Autowalk while the native transfer starts")
  map, scene, stopped = 4404, "X04M0400#4404", true
  step(false)
  assert(itinerary_case.stage == 1 and stub.prepared_exit == chest)
  stopped = false
  stub.room_walk_step(false)
  stub.walk_prepare_step(false)
  assert(itinerary_case.stage == 2 and stub.prepared_exit == second and stub.sel_item == chest)
  local prepare_directions = assert(load(section("function route_prepare(", "\tlocal px, py, pz = player_pos()")
    .. "\nreturn it, detour\nend\nreturn route_prepare", "directions after a room crossing", "t", stub))()
  local aim, detour = prepare_directions(chest)
  assert(aim == second and detour.label == second.label and not phrase)
  -- Stop moving, then walk across the following stair manually. Both
  -- controls must keep using the original chest on the new floor.
  step(true)
  assert(not stub.ROOM_WALK and stub.ROOM_DIRECTIONS == itinerary_case)
  map, scene = 4406, "X04M0600#4406"
  aim = prepare_directions(chest)
  assert(aim == third and itinerary_case.stage == 3)
  stub.start_walk()
  stub.walk_prepare_step(false)
  assert(stub.prepared_exit == third and stub.sel_item == chest)
  local finish_directions = assert(load(section("local function dirs_between(", "-- The 3D beacon")
    .. "\nreturn route_step", "long route with the labelled exit", "t", stub))()
  stub.steps = function(n, direction) return math.floor(n + .5) .. " steps " .. direction end
  stub.walk_plan_complete = function() return true end
  local turns = {}
  for i = 1, 5 do
    turns[#turns + 1] = {i * 2, -(i - 1) * 2}
    turns[#turns + 1] = {i * 2, -i * 2}
  end
  stub.route = {it = third, original = chest, detour = third, code = scene,
    sx = 0, sy = .2, sz = 0, gx = 10, gz = -10, target = {}, nav = {},
    co = coroutine.create(function() return turns, 0 end)}
  finish_directions()
  assert(phrase:find(third.label, 1, true) and phrase:find("press again for the rest", 1, true))
  local palace_door = {kind = 1, id = 401, label = "South wing door", x = 2, z = 0}
  local palace_chest = {chest = 1, code = scene, label = "blue treasure chest"}
  local palace_plan = {legs = {palace_door}, goal = palace_chest, stage = 1}
  stub.ROOM_DIRECTIONS = nil
  stub.navigation_prerequisite = function(item)
    if item == palace_chest then return "Take the ramp into the South wing.", palace_door, palace_plan end
  end
  local prep_palace = assert(load(section("function route_prepare(", "\tlocal px, py, pz = player_pos()")
    .. "\nreturn it, detour, story_gate\nend\nreturn route_prepare", "Palace label through Directions", "t", stub))()
  local selected_door, named_detour, visual_hint = prep_palace(palace_chest)
  assert(selected_door == palace_door and named_detour == palace_door and not visual_hint)
  assert(stub.ROOM_DIRECTIONS == palace_plan)
  stub.sel_item = palace_chest
  stub.route = {it = palace_door, original = palace_chest, detour = named_detour, code = scene,
    sx = 0, sy = .2, sz = 0, gx = 2, gz = 0, target = {}, nav = {},
    co = coroutine.create(function() return {{0, 0}, {2, 0}}, 0 end)}
  finish_directions()
  assert(phrase:find(palace_door.label, 1, true) and not phrase:find("ramp", 1, true))

  stub.sel_item = palace_door
  stub.route = {it = palace_door, original = palace_door, code = scene,
    sx = 0, sy = .2, sz = 0, gx = 2, gz = 0, target = {}, nav = {},
    co = coroutine.create(function() return {{0, 0}, {2, 0}}, 0 end)}
  finish_directions()
  assert(phrase:find(palace_door.label, 1, true))
  print("The selected Realm chest survives automatic and manual room crossings in both navigation controls.")
end
