-- A room can stay idle while its script changes the collision layout.
local mod = assert(os.getenv('DQ9_TEST_MOD'))
local file = assert(io.open(mod .. '/dq9-access.lua', 'rb'))
local source = file:read('a'):gsub('\r\n', '\n')
file:close()
local first = assert(source:find('function refresh_nav_scene(', 1, true))
local last = assert(source:find('local function realm_bridge_light_tile(', first, true))
local name, layout, observed, invalidations = 'fixture', {}, 0, 0
local entry = {variant = true}
local cache = {fixture = {}}
local state = {}
local env = setmetatable({
  frame = 1, nav_cache = cache, doors_cache = {list = {}, town = {}},
  nav_asset_name = function() return name end,
  nav_load_index = function() return {[name] = entry} end,
  nav_scene_snapshot = function() observed = observed + 1 return layout end,
  walkable_door_parts = function() end,
  invalidate_navigation_reach = function() invalidations = invalidations + 1 end,
}, {__index = _G})
assert(load('local active_nav = ...\n' .. source:sub(first, last - 1), 'layout fixture', 't', env))(state)

local refresh = env.refresh_nav_scene
refresh(true)
assert(state.ready and state.scene == layout and observed == 1)
local initial = layout
layout = {}
for tick = 2, 120 do
  env.frame = tick
  refresh(true)
end
assert(state.scene == initial and observed == 1, 'idle field repeated native geometry reads')
assert(refresh(true, true))
assert(state.scene == layout and observed == 2 and invalidations == 2,
  'a route did not see the changed collision before using it')
refresh(true, true)
assert(observed == 2, 'two consumers repeated the same frame snapshot')
refresh(false, true)
assert(not state.ready and observed == 2, 'a protected phase read collision geometry')
env.frame = env.frame + 1
refresh(true)
assert(state.ready and observed == 3, 'return to the field missed the first ready snapshot')
name = 'other scene'
layout = {}
refresh(true)
assert(state.scene == layout and observed == 4 and state.name == name)
print('Idle, requested, protected and changed-room layout observations passed.')

-- A closed Palace gate should point to the active native event on its side.
local gate_end = assert(source:find('function nav_variant_pending(', last, true))
local gate_factory = assert(load(
  'local active_nav, event_spots, door_cond = ...\n' .. source:sub(last, gate_end - 1)
    .. '\nreturn navigation_prerequisite'))
local marker = {key = '20034:29150:1:1', event = true}
local published, opened = {}, false
local palace = {ready = true, name = 'F34A0000', scene = {enabled = {[20] = true, [21] = true}}}
local gate = gate_factory(palace, function() return published end, function(flag)
  assert(flag == 110)
  return opened
end)
local destination = {kind = 0, id = 400}
local message, event = gate(destination)
assert(message and not event, 'a closed gate pointed to an event before it published')
published = {{key = '20034:unrelated'}, marker}
message, event = gate(destination)
assert(message and event == marker, 'the closed gate missed its active event')
assert(not gate({kind = 0, id = 5700}), 'the event obstructed a different exit')
palace.scene.enabled[20] = nil
message, event = gate(destination)
assert(message and event == marker, 'an unopened gate panel was ignored')
opened = true
message, event = gate(destination)
assert(message and not event, 'the gate pointed to an event already completed')
palace.scene.enabled[21] = nil
assert(not gate(destination), 'the open gate intercepted the Palace route')

-- The original inn ranks admit the staircase only after its collider goes away.
do
  local state = {ready = true, name = 'R01A0100', scene = {enabled = {[10] = true}}}
  local erinn = {action_obj = 0x02280000}
  local lobby = {kind = 0, id = 50201}
  local context = setmetatable({
    characters = function() return {{action_obj = 0x02280080}, erinn} end,
    u32 = function(address) return address + 0x100 end,
    u8 = function(address) return address == erinn.action_obj + 0x10C and 208 or 211 end,
    inram = function() return true end,
    doors = function() return {{kind = 1, id = 50201}, lobby} end,
  }, {__index = _G})
  local check = assert(load('local active_nav = ...\n' .. source:sub(last, gate_end - 1)
    .. '\nreturn navigation_prerequisite', 'inn prerequisites', 't', context))(state)
  local message, target = check({kind = 0, id = 50103})
  assert(message:find('seven guests', 1, true) and target == erinn)
  state.scene.enabled[10] = nil
  assert(not check({kind = 0, id = 50103}))
  state.name, state.scene.enabled[21] = 'R02A0300', true
  message, target = check({kind = 0, id = 50205})
  assert(message:find('nineteen guests', 1, true) and target == lobby)
  state.scene.enabled[21] = nil
  assert(not check({kind = 0, id = 50205}))
end

-- Both entry points must retarget to the event before looking up its approach.
local selected
local request_env = setmetatable({
  navigation_prerequisite = gate,
  navigation_item_available = function() return true end,
  refresh_route_gate = function() end,
  player_pos = function() return 1, 2, 3 end,
  here_code = function() return 'F34' end,
  fading = function() return false end,
  MAPID = 0, u16 = function() return 20034 end,
  DQ9_GROTTO = {is_generated = function() return false end},
  current_loot_action = function(it)
    selected = it
    return 'fixture checked the new target'
  end,
  stop_walk = function() end,
  say = function() end,
}, {__index = _G})
palace.scene.enabled[21], opened = true, false
local walk_start = assert(source:find('local function prepare_walk(', 1, true))
local walk_end = assert(source:find('-- Ladders on the way.', walk_start, true))
local prepare = assert(load(source:sub(walk_start, walk_end - 1) .. '\nreturn prepare_walk',
  'gate walk fixture', 't', request_env))()
prepare({via_exit = destination})
assert(selected == marker, 'autowalk kept the closed Palace threshold as its target')
selected = nil
local directions_start = assert(source:find('function route_prepare(', 1, true))
local directions_end = assert(source:find('function route_request(', directions_start, true))
local directions = assert(load(source:sub(directions_start, directions_end - 1) .. '\nreturn route_prepare',
  'gate directions fixture', 't', request_env))()
directions({via_exit = destination})
assert(selected == marker, 'directions kept the closed Palace threshold as its target')

-- Both rooftop requests share the live daytime gate on the town side.
do
  local z, spoken = -13, nil
  local town = {ready = true, name = 'C02A0000', scene = {enabled = {[33] = true}}}
  local town_env = setmetatable({
    player_pos = function() return 0, 2, z end,
  }, {__index = _G})
  local gate = assert(load('local active_nav = ...\n' .. source:sub(last, gate_end - 1)
    .. '\nreturn navigation_prerequisite', 'Gleeba balcony gate', 't', town_env))(town)
  local old_gate, old_say = request_env.navigation_prerequisite, request_env.say
  request_env.navigation_prerequisite = gate
  request_env.say = function(message) spoken = message end
  local expected = 'The palace gate opens during the day.'
  for _, x in ipairs({-10.575, 10.575}) do
    local exit = {kind = 0, id = 205, x = x, z = -28.666, y0 = 6.049, y1 = 9.049}
    selected, spoken = nil, nil
    prepare(exit)
    assert(not selected and spoken == expected, 'autowalk missed the balcony gate')
    spoken = nil
    directions(exit)
    assert(not selected and spoken == expected, 'directions missed the balcony gate')
    z = -15
    assert(not gate(exit), 'the balcony gate blocked the player inside the courtyard')
    z = -13
    town.scene.enabled[33] = nil
    assert(not gate(exit), 'the open balcony gate blocked a route')
    town.scene.enabled[33] = true
    exit.z = 28.666
    assert(not gate(exit), 'the balcony gate intercepted a different exit')
  end
  request_env.navigation_prerequisite, request_env.say = old_gate, old_say
end

-- Raw automatic marker flags alone do not open the level-two story seal.
local panels_section = assert(source:find('local automatic_door_rules', 1, true))
local panels_end = assert(source:find('-- Revisions invalidate active paths', panels_section, true))
local approved, marker_reads = false, 0
local door_memory = {[4] = 2}
local panel_marker = {
  [0x2C] = 8, [0x2E] = 0x100, [0x30] = 0,
  [8] = 14, [12] = 12, [16] = 16, [20] = 64, [24] = 64, [28] = 80,
  [0x20] = 0, [0x22] = 0,
}
local panels_env = setmetatable({
  io = {open = function() return {
    read = function() return 'DQ9-DOOR-COLLIDERS 1\nC04A0700 7 8 14 12 16 64 64 80 0 0\n' end,
    close = function() end,
  } end},
  GIMMICK_PTR = 100, GIMMICK_COUNT = 104,
  door_cond = function(flag) assert(flag == 97) return approved end,
  inram = function(ptr, size) return ptr == 200 and size == 0x74 end,
  u32 = function(ptr)
    marker_reads = marker_reads + 1
    if ptr == 100 then return 200 end
    if ptr == 104 then return 1 end
    return door_memory[ptr - 200]
  end,
  u16 = function(ptr) return panel_marker[ptr - 200] end,
  s32 = function(ptr) return panel_marker[ptr - 200] end,
}, {__index = _G})
local panels = assert(load(source:sub(panels_section, panels_end - 1) .. '\nreturn walkable_door_parts',
  'Palace panels fixture', 't', panels_env))()
assert(not panels('C04A0700', 'fixture') and marker_reads == 0,
  'the story seal projected an automatic panel too early')
approved = true
assert(panels('C04A0700', 'fixture')[7], 'the story flag never enabled its native automatic panel')
panel_marker[0x2E] = 0x140
assert(not panels('C04A0700', 'fixture')[7], 'a disabled native marker projected through the seal')
approved = false
assert(not panels('C04A0700', 'fixture'), 'the seal stayed open after returning to an earlier story state')

-- A closed entrance light enables only the requested door from the lower floor.
local light_marker_base = 700
local light_memory = {
  [300] = light_marker_base, [304] = 1,
  [light_marker_base + 4] = 12, [light_marker_base + 0x2C] = 1,
  [light_marker_base + 0x34] = 0, [light_marker_base + 0x35] = 19,
  [light_marker_base + 0x22] = 0,
  [light_marker_base + 8] = 4 * 4096, [light_marker_base + 12] = -2 * 4096,
  [light_marker_base + 16] = -8 * 4096, [light_marker_base + 20] = 2 * 4096,
  [light_marker_base + 24] = 8 * 4096, [light_marker_base + 28] = 12 * 4096,
}
local light_room = {ready = true, name = 'X04A0000', scene = {enabled = {[19] = true}}}
local light_x, light_y, light_z = 4, -5, 0
local function read_light(address) return light_memory[address] end
local light_env = setmetatable({
  player_pos = function() return light_x, light_y, light_z end,
  GIMMICK_PTR = 300, GIMMICK_COUNT = 304, PLAYER_PTR = 308,
  inram = function(ptr, size) return ptr == light_marker_base and size == 0x74 or ptr == 900 and size == 0xC2 end,
  u32 = read_light, u16 = read_light, u8 = read_light, s32 = read_light,
}, {__index = _G})
local light_gate = assert(load('local active_nav = ...\n' .. source:sub(last, gate_end - 1)
    .. '\nreturn navigation_prerequisite', 'light stair fixture', 't', light_env))(light_room)
local first_interior = {kind = 1, id = 4404, gdoor = true}
local light_message, light_tile = light_gate(first_interior)
assert(light_message and light_tile and light_tile.light_stair and light_tile.event)
assert(light_tile.y0 == -6 and light_tile.y1 == -2 and light_tile.z0 < light_tile.z and light_tile.z < light_tile.z1,
  'the activation strip must stay inside the lower side of the native marker')
assert(not light_gate({kind = 0, id = 4412}), 'the entrance switch intercepted another door')
light_y = 0
assert(not light_gate(first_interior), 'the entrance switch intercepted an upper-floor departure')
light_y, light_z = -5, -5
assert(not light_gate(first_interior), 'the entrance switch sent a player behind it back downstairs')
light_z, light_memory[light_marker_base + 0x2C] = 0, 2
assert(not light_gate(first_interior), 'a wind marker was mistaken for a light stair')
light_memory[light_marker_base + 0x2C] = 1
light_room.scene.enabled[19] = nil
assert(not light_gate(first_interior), 'the lit layout kept directing the player to the tile')
light_room.scene.enabled[19] = true
selected = nil
request_env.navigation_prerequisite = light_gate
prepare({via_exit = first_interior})
assert(selected and selected.light_stair, 'the walk request kept aiming at the door in the dark layout')
selected = nil
directions({via_exit = first_interior})
assert(selected and selected.light_stair, 'directions kept aiming at the door in the dark layout')

light_room.name, light_room.scene.enabled = 'X04A2200', {[12] = true}
light_memory[light_marker_base + 0x35], light_memory[308] = 12, 900
local summit_door = {kind = 1, id = 4423, gdoor = true}
light_memory[900 + 0xC1] = 8
local wait, airborne_tile = light_gate(summit_door)
assert(wait and not airborne_tile, 'a route was offered during the original forced launch')
light_memory[900 + 0xC1] = 0
local summit_message, summit_tile = light_gate(summit_door)
assert(summit_message and summit_tile and summit_tile.light_stair, 'the summit did not offer the light tile after landing')
light_room.scene.enabled[11] = true
assert(not light_gate(summit_door), 'the summit light bypassed the native story prerequisite')
light_room.scene.enabled[11], light_room.scene.enabled[12] = nil, nil
assert(not light_gate(summit_door), 'an active summit stair was still treated as dark')

-- The same observed closed bridge is handled differently on either bank.
light_room.name, light_room.scene.enabled = 'X04A0400', {[10] = true, [11] = true}
local second_marker = light_marker_base + 0x74
light_memory[304] = 2
light_env.inram = function(ptr, size) return ptr == light_marker_base and size == 0xE8 end
light_memory[light_marker_base + 0x35], light_memory[light_marker_base + 0x28] = 10, 0
light_memory[light_marker_base + 8], light_memory[light_marker_base + 12] = 0, 0
light_memory[light_marker_base + 20], light_memory[light_marker_base + 24] = 16 * 4096, 4 * 4096
light_memory[light_marker_base + 28] = 2 * 4096
light_memory[second_marker + 4], light_memory[second_marker + 0x2C] = 12, 1
light_memory[second_marker + 0x34], light_memory[second_marker + 0x35] = 0, 11
light_memory[second_marker + 0x22], light_memory[second_marker + 0x28] = 0xFAC0, 0
light_memory[second_marker + 8], light_memory[second_marker + 12] = 4 * 4096, 4 * 4096
light_memory[second_marker + 16], light_memory[second_marker + 20] = -8 * 4096, 10 * 4096
light_memory[second_marker + 24], light_memory[second_marker + 28] = 6 * 4096, 2 * 4096
local next_floor = {kind = 0, id = 4408}
light_x, light_y = -9, 0.2
local inner_message, inner_tile = light_gate(next_floor)
assert(inner_message and inner_tile and inner_tile.x < 0, 'the lower landing missed the first light')
assert(not light_gate({kind = 0, id = 4407}), 'the prerequisite intercepted the lower stair')
light_y = 3.1
assert(not light_gate(next_floor), 'the upper landing was directed straight to the lower light')
light_x, light_y = 9, 0.2
local upper_message, upper_tile = light_gate(next_floor)
assert(upper_message and upper_tile.sine < 0 and upper_tile.x > 0 and upper_tile.y0 > light_y,
  'the second light must use its rotated upper floor volume after the first bridge closes')
light_memory[second_marker + 0x28] = 8
assert(not light_gate(next_floor), 'an inactive marker offered a route')
light_memory[second_marker + 0x28] = 0
light_room.scene.enabled[11] = nil
assert(not light_gate(next_floor), 'the second lit bridge should allow the original exit request')

-- The high disc walkway uses the two authored lights in the opposite order.
light_room.name, light_room.scene.enabled = 'X04A0300', {[10] = true, [11] = true}
light_memory[light_marker_base + 8], light_memory[light_marker_base + 12] = 6 * 4096, 80 * 4096
light_memory[second_marker + 8], light_memory[second_marker + 12] = -6 * 4096, 80 * 4096
light_memory[light_marker_base + 20], light_memory[second_marker + 20] = 7 * 4096, 7 * 4096
light_memory[second_marker + 0x22] = 0
local high_passage = {kind = 1, id = 4418, gdoor = true}
local doorstep = {kind = 1, id = 4418, gdoor = true, x = 20.7, z = -47, fy = 79.36}
local direct_open = true
light_env.nav_ready = function() return {nfloors = 1} end
light_env.navigation_geometry_approach = function(_, item, _, _, _, target)
  assert(item == doorstep, "The shortcut must check the selected door")
  target.approach_height, target.x, target.z = 79.36, 20.7, -45.75
end
light_env.floor_near = function() return 79.36 end
light_env.avoid_list = function() return {} end
light_env.line_ok3 = function() return direct_open end
light_x, light_y, light_z = 20.84, 79.56, -45.77
assert(not light_gate(doorstep), "A clear local approach must take precedence over the dark bridge")
direct_open = false
assert(select(2, light_gate(doorstep)), "The light is still needed when the local approach is blocked")
light_z = 0
light_x, light_y = -11, 79
local west_message, west_tile = light_gate(high_passage)
assert(west_message and west_tile.x < -6, 'the west arrival skipped its first light')
light_room.scene.enabled[11] = nil
local east_message, east_tile = light_gate(high_passage)
assert(east_message and east_tile.x > 0, 'the lit bridge missed the east tile')
light_room.scene.enabled[11] = true
light_x, light_y = 2, 79
assert(select(2, light_gate(high_passage)).x > 0, 'the bridge closing behind sent the player back')
light_y = 66
assert(not light_gate(high_passage), 'the lower exterior gave directions to the upper lights')
light_memory[light_marker_base + 8], light_memory[light_marker_base + 12] = 0, 0

-- The next exterior light is reached from its own upper landing.
light_room.name, light_room.scene.enabled = 'X04A0000', {[20] = true}
light_memory[light_marker_base + 0x35] = 20
light_memory[light_marker_base + 12] = 10 * 4096
light_memory[light_marker_base + 24] = 5 * 4096
local exterior_door = {kind = 0, id = 4409}
light_x, light_y = -4, 8
local exterior_message, exterior_tile = light_gate(exterior_door)
assert(exterior_message and exterior_tile and exterior_tile.x < 0, 'the exterior landing missed the supported light edge')
light_y = -2
assert(not light_gate(exterior_door), 'the exterior light was offered from the entrance floor')
light_y = 11
assert(not light_gate(exterior_door), 'the exterior light redirected the player after crossing')

-- The higher exterior light is rotated and belongs to its own floor.
light_room.scene.enabled = {[22] = true}
light_memory[light_marker_base + 0x35], light_memory[light_marker_base + 0x22] = 22, 6434
light_memory[light_marker_base + 8], light_memory[light_marker_base + 12] = 25 * 4096, 29 * 4096
light_memory[light_marker_base + 20], light_memory[light_marker_base + 24] = 2 * 4096, 3 * 4096
light_memory[light_marker_base + 28] = 63898
local high_exterior = {kind = 0, id = 4413}
light_x, light_y = 2, 28
local high_message, high_tile = light_gate(high_exterior)
assert(high_message and high_tile.sine > 0.99 and high_tile.x < 25, 'the rotated light used the wrong edge')
light_y = 20
assert(not light_gate(high_exterior), 'the upper exterior light intercepted the lower floor')
light_y = 30
assert(not light_gate(high_exterior), 'after crossing the high exterior light redirected the player')
light_memory[light_marker_base + 8], light_memory[light_marker_base + 0x22] = 0, 0

-- The lower ledge leads back through its own exit toward the high approach.
light_room.name, light_room.scene.enabled = 'X04A0100', {[5] = true}
light_memory[light_marker_base + 0x35], light_memory[light_marker_base + 12] = 5, 53 * 4096
light_memory[light_marker_base + 24], light_memory[light_marker_base + 28] = 20 * 4096, 12 * 4096
local low_return = {kind = 0, id = 4413, y0 = 36, y1 = 38}
local high_return = {kind = 0, id = 4413, y0 = 44, y1 = 46}
light_env.doors = function() return {high_return, low_return} end
local disc_door = {kind = 1, id = 4414, gdoor = true}
light_x, light_y = -4, 37
local return_hint, door_back = light_gate(disc_door)
assert(return_hint and door_back == low_return, 'the lower landing selected an exit on the wrong floor')
light_x, light_y = 5, 45
local disc_speech, disc_tile = light_gate(disc_door)
assert(disc_speech and disc_tile.light_stair and disc_tile.x > 0, 'the upper arrival missed the first disc light')
light_y = 61
assert(not light_gate(disc_door), 'the top door approach was redirected down the stairs')

-- The first Upover visit routes to the actual mayor-house door before the guard.
local mayor_door = {kind = 1, id = 2308, door_volume = {}, same_room_door = false}
local town_open = false
local town_ready = {ready = true, name = 'M13A0000', scene = {enabled = {[33] = true}}}
local chapter, step, heard_mayor = 14, 1, false
local town_env = setmetatable({
  story_now = function() return chapter * 100 + step end,
  door_cond = function(bit)
    if bit == 0x40001 then return town_open end
    assert(bit == 0x40000)
    return heard_mayor
  end,
  town_doors = function() return {{kind = 1, id = 2309}, mayor_door} end,
}, {__index = _G})
local town = assert(load('local active_nav = ...\n' .. source:sub(last, gate_end - 1)
    .. '\nreturn navigation_prerequisite', 'Upover story fixture', 't', town_env))(town_ready)
local cave = {kind = 0, id = 8602}
local speech, observed_door = town(cave)
assert(speech and observed_door == mayor_door, 'the cave request did not lead to the actual mayor-house door')
selected = nil
request_env.navigation_prerequisite = town
prepare({via_exit = cave})
assert(selected == mayor_door, 'first Upover autowalk skipped the mayor')
selected = nil
directions({via_exit = cave})
assert(selected == mayor_door, 'first Upover directions skipped the mayor')
heard_mayor = true
assert(not town(cave), 'the cave request kept going to the mayor after his conversation')
town_open = true
speech, observed_door = town(cave)
assert(speech and not observed_door, 'a route started while the native collider remained closed')
town_ready.scene.enabled[33] = nil
assert(not town(cave), 'the open cave was still treated as closed')
town_ready.scene.enabled[33], step = true, 2
assert(not town(cave), 'the first visit prerequisites leaked into the next chapter step')

-- Palace doors use the current encounter actor until the native story gate opens.
local palace_room = {ready = true, name = 'C04A0000', scene = {enabled = {}}}
local phase, palace_flags = 1601, {}
local entry_guard = {obj = 100, fy = -3, label = 'Entrance guard'}
local summit_guard = {obj = 200, fy = 2, label = 'Upper guard'}
local palace_env = setmetatable({
  story_now = function() return phase end,
  door_cond = function(bit) return palace_flags[bit] end,
  characters = function() return {entry_guard, summit_guard} end,
  u32 = function(address) return address + 1000 end,
  inram = function(address) return address == 1112 or address == 1212 end,
  u8 = function(address) return address == 1112 and 12 or 13 end,
}, {__index = _G})
local palace = assert(load('local active_nav = ...\n' .. source:sub(last, gate_end - 1)
    .. '\nreturn navigation_prerequisite', 'Palace story fixture', 't', palace_env))(palace_room)
local first_door = {kind = 1, id = 401, gdoor = true}
local upper_door = {kind = 1, id = 409, gdoor = true}
local _, goal = palace(first_door)
assert(goal == entry_guard, 'the Palace entrance did not find its published guard')
_, goal = palace(upper_door)
assert(goal == summit_guard, 'the Palace summit did not find its published guard')
request_env.navigation_prerequisite = palace
selected = nil
prepare({via_exit = upper_door})
assert(selected == summit_guard, 'Palace autowalk skipped the upper encounter')
selected = nil
directions({via_exit = upper_door})
assert(selected == summit_guard, 'Palace directions skipped the upper encounter')
palace_flags[0x40002], palace_flags[96] = true, true
assert(not palace(first_door) and not palace(upper_door), 'the open doors still lead to the encounters')
palace_flags = {}
phase = 1602
assert(not palace(first_door) and not palace(upper_door), 'the Palace encounter guides leaked into the next story stage')

-- The first disc's exits follow the original encounter and the live panel.
palace_room.name, phase = 'X04A1400', 1701
palace_room.scene.enabled[2] = true
palace_env.u8 = function(address) return address == 1212 and 202 or 12 end
local disc_exit = {kind = 0, id = 4416}
local alternate_exit = {kind = 0, id = 4419}
assert(select(2, palace(disc_exit)) == summit_guard and select(2, palace(alternate_exit)) == summit_guard)
assert(not palace({kind = 0, id = 4414}), 'the disc encounter intercepted the return exit')
selected = nil
prepare({via_exit = disc_exit})
assert(selected == summit_guard, 'disc autowalk skipped the published encounter')
selected = nil
directions({via_exit = alternate_exit})
assert(selected == summit_guard, 'disc directions skipped the published encounter')
palace_room.scene.enabled[2] = nil
assert(not palace(disc_exit), 'the opened disc exit still points to the encounter')
palace_room.scene.enabled[2] = true
palace_env.characters = function() return {entry_guard} end
assert(not palace(disc_exit), 'a missing encounter was invented')

-- The island stairs require the central door and the currently published encounter.
palace_room.name = 'X04A0900'
palace_room.scene.enabled = {[18] = true, [19] = true, [23] = true}
local hall_encounter = {obj = 200, fy = 0.169, label = 'Hall encounter'}
local central = {kind = 1, id = 0, x = 0, fy = 0, z = -3, same_room_door = true, door_volume = {}}
local side_door = {kind = 1, id = 0, x = -8.5, fy = 0, z = -5.4, same_room_door = true, door_volume = {}}
local hero_y, hero_z = 0.268, 12.2
palace_env.inram = function(address) return address == 200 or address == 1212 end
palace_env.u8 = function(address) return address == 1212 and 201 or 0 end
palace_env.characters = function() return {hall_encounter} end
palace_env.town_doors_raw = function() return {side_door, central} end
palace_env.player_pos = function() return 0, hero_y, hero_z end
local island_stair = {kind = 0, id = 4411}
assert(select(2, palace(island_stair)) == central and select(2, palace(hall_encounter)) == central,
       'the closed central door was skipped')
selected = nil
prepare({via_exit = island_stair})
assert(selected == central, 'Realm autowalk skipped the central door')
selected = nil
directions({via_exit = island_stair})
assert(selected == central, 'Realm directions skipped the central door')
assert(not palace({kind = 0, id = 4400}), 'the return exit was redirected')
hero_y, hero_z = 3.05, -5
assert(select(2, palace(island_stair)) == hall_encounter, 'an upper origin was routed to the lower door')
hero_y, hero_z = 0.268, 12.2
palace_room.scene.enabled[18] = nil
assert(select(2, palace(island_stair)) == central, 'the second closed leaf was skipped')
palace_room.scene.enabled[19] = nil
assert(select(2, palace(island_stair)) == hall_encounter, 'the opened doors still intercept the route')
assert(not palace(hall_encounter), 'the opened doors still intercept the direct encounter')
palace_env.characters = function() return {} end
assert(not palace(island_stair), 'an unpublished encounter was invented')
palace_env.characters = function() return {hall_encounter} end
palace_room.scene.enabled[23] = nil
assert(not palace(island_stair), 'the open stair still leads to the encounter')
phase = 1702
palace_room.scene.enabled[18] = true
assert(not palace(island_stair), 'the central door prerequisite leaked into the next story step')

-- The original canyon bridge is a separate map with a story-controlled barrier.
palace_room.name = 'S15A0000'
palace_room.scene.enabled = {[3] = true}
local tablet = {obj = 200, fy = 0.17, thing = true, label = 'Dragon symbol'}
palace_env.u8 = function(address) return address == 1212 and 1 or 0 end
palace_env.characters = function() return {tablet} end
local side_x, side_z = 6, -11.8
palace_env.player_pos = function() return side_x, 0.27, side_z end
local west_bank = {kind = 0, id = 20028, x = -7.5, z = 15}
local east_bank = {kind = 0, id = 20028, x = 9, z = -21}
local bridge_hint, bridge_actor = palace(west_bank)
assert(bridge_actor == tablet and bridge_hint:find('Wyrmlight Bow', 1, true))
selected = nil
prepare({via_exit = west_bank})
assert(selected == tablet, 'bridge autowalk skipped the original tablet')
selected = nil
directions({via_exit = west_bank})
assert(selected == tablet, 'bridge directions skipped the original tablet')
assert(not palace(east_bank), 'the closed bridge intercepted the east return')
side_x, side_z = -6, 11.9
assert(not palace(west_bank), 'the near exit was intercepted from the far bank')
side_x, side_z = 6, -11.8
palace_env.characters = function() return {} end
bridge_hint, bridge_actor = palace(west_bank)
assert(bridge_hint and not bridge_actor, 'a missing dragon symbol was fabricated')
palace_room.scene.enabled[3] = nil
assert(not palace(west_bank), 'the open bridge still points to the tablet')

-- The closed Bowhole entrance leads to Serena while the native conversation is active.
palace_room.name, palace_room.scene.enabled = 'D14A0000', {[13] = true, [15] = true}
phase = 1307
local bowhole_stairs = {kind = 0, id = 8401}
local bowhole_shortcut = {kind = 1, id = 8403}
local serena = {obj = 100, label = 'Serena'}
palace_env.inram = function(address) return address == 100 or address == 1112 end
palace_env.u8 = function(address) return address == 1112 and 26 or 0 end
palace_env.characters = function() return {serena} end
local seal_hint, seal_actor = palace(bowhole_stairs)
assert(seal_actor == serena and seal_hint:find('Serena', 1, true))
selected = nil
prepare({via_exit = bowhole_stairs})
assert(selected == serena, 'Bowhole autowalk skipped Serena')
selected = nil
directions({via_exit = bowhole_stairs})
assert(selected == serena, 'Bowhole directions skipped Serena')
assert(not palace(bowhole_shortcut), 'the Bowhole seal intercepted the separate shortcut')
palace_room.scene.enabled[13] = nil
assert(select(2, palace(bowhole_stairs)) == serena, 'the second part of the Bowhole seal was ignored')
phase = 1306
assert(select(1, palace(bowhole_stairs)) and not select(2, palace(bowhole_stairs)),
       'the Bowhole route invented an early conversation')
palace_room.scene.enabled[15] = nil
assert(not palace(bowhole_stairs), 'the open Bowhole passage still pointed to Serena')

-- The prison-stair lane needs its published guard only while the original encounter is in place.
palace_room.name = 'S07A0000'
palace_room.scene.enabled = {[1] = true}
phase = 1404
local prison_guard = {obj = 300, x = 4.36, fy = -0.84, z = 3.98, label = 'Prison stair guard'}
local enclosed_guard = {obj = 400, x = 19.78, fy = 1.18, z = -0.60}
local yard_guard = {obj = 500, x = -1, fy = 0, z = 4}
local patrol_guard = {obj = 600, x = 2, fy = 0, z = 6}
local guard_ids = {[1312] = 203, [1412] = 206, [1512] = 214, [1612] = 238}
local prison_hero_x = 0.70996
palace_env.inram = function(address) return guard_ids[address] or guard_ids[address + 1012] end
palace_env.u8 = function(address) return guard_ids[address] end
palace_env.player_pos = function() return prison_hero_x, -0.84277, 0.33008 end
palace_env.characters = function() return {prison_guard, enclosed_guard, yard_guard, patrol_guard} end
for _, guard in ipairs({yard_guard, patrol_guard}) do
  local hint, next_actor = palace(guard)
  assert(hint:find('Talk to the guard near the prison stairs', 1, true) and next_actor == prison_guard)
  selected = nil
  prepare({via_exit = guard})
  assert(selected == prison_guard, 'Gortress autowalk skipped the stair guard')
  selected = nil
  directions({via_exit = guard})
  assert(selected == prison_guard, 'Gortress directions skipped the stair guard')
end
assert(not palace(prison_guard), 'the stair guard was his own prerequisite')
local guard_hint, next_guard = palace(enclosed_guard)
assert(next_guard == prison_guard and guard_hint:find('enclosure wall', 1, true))
prison_hero_x = -6.21
assert(not palace(yard_guard) and not palace(patrol_guard), 'the main courtyard lane was redirected')
guard_hint, next_guard = palace(enclosed_guard)
assert(guard_hint:find('enclosure wall', 1, true) and not next_guard)
selected = nil
prepare({via_exit = enclosed_guard})
assert(selected == nil, 'autowalk tried the enclosed guard through the wall')
prison_hero_x = 0.70996
palace_env.characters = function() return {enclosed_guard, yard_guard, patrol_guard} end
assert(not palace(yard_guard) and not palace(patrol_guard), 'the cleared guard still blocked the scene')
enclosed_guard.x, enclosed_guard.fy, enclosed_guard.z = 2.98, -0.84, -11.45
assert(not palace(enclosed_guard), 'the relocated guard was still treated as enclosed')
-- The temporarily blocked guard requests lead to the next reachable original story action.
local bridge_guard = {obj = 700, x = 0, fy = 0.29, z = -15.67}
guard_ids[1712] = 210
local east_gallows = {event = true, event_id = 14710, x = 1.47}
local west_gallows = {event = true, event_id = 14710, x = -1.42}
local lower_tower = {kind = 1, gdoor = true, id = 5702, door_volume = {x = -2.008, z = -25.488}}
local keep_door = {kind = 1, gdoor = true, id = 5705, door_volume = {x = 0, z = -21.909}}
local variant = 1
palace_env.u32 = function(address)
  if address == 0x020F9090 then return variant end
  return address + 1000
end
palace_env.event_spots = function() return {west_gallows, east_gallows} end
palace_env.doors = function() return {keep_door, lower_tower} end
phase = 1405
for _, guard in ipairs({bridge_guard, yard_guard}) do
  local message, prerequisite = palace(guard)
  assert(message:find('gallows', 1, true) and prerequisite == east_gallows)
  selected = nil
  prepare({via_exit = guard})
  assert(selected == east_gallows, 'autowalk skipped the east gallows')
  selected = nil
  directions({via_exit = guard})
  assert(selected == east_gallows, 'directions skipped the east gallows')
end
phase = 1406
for _, standing in ipairs({{0.71, -0.84, 0.33}, {0, -0.3, 31},
    {-0.74, -0.85, -10.45}, {-1, -0.85, -10.60}, {2, -0.85, -9.20}}) do
  palace_env.player_pos = function() return table.unpack(standing) end
  for _, guard in ipairs({bridge_guard, yard_guard}) do
    local message, prerequisite = palace(guard)
    assert(message:find('shield generator', 1, true) and prerequisite == lower_tower)
    selected = nil
    prepare({via_exit = guard})
    assert(selected == lower_tower, 'autowalk skipped the watchtower')
    selected = nil
    directions({via_exit = guard})
    assert(selected == lower_tower, 'directions skipped the watchtower')
  end
end
palace_flags[305] = true
assert(not palace(bridge_guard), 'the released guard still pointed to the generator')
palace_flags[305], variant = nil, 2
assert(not palace(bridge_guard), 'the later roster inherited the early detour')
variant = 1
palace_env.player_pos = function() return -2.85, 4.56, -25.02 end
assert(not palace(bridge_guard), 'the tower landing was redirected from the far side')
palace_env.player_pos = function() return -0.74, 2, -10.45 end
assert(not palace(bridge_guard), 'a different floor inherited the gallows route')
palace_room.ready = false
palace_env.u32 = function() error('actor lookup during a native transition') end
assert(not palace(yard_guard), 'an unready scene returned a Gortress prerequisite')

-- The east door opens both leaves and can queue the South room's unusable landing.
palace_room.ready, palace_room.name = true, 'C04A0200'
phase = 1602
local palace_east_north = {
  kind = 1, id = 404, gdoor = true,
  door_volume = {x = -68874 / 4096, z = -100851 / 4096, marker = 700},
}
local palace_east_south = {
  kind = 1, id = 401, gdoor = true,
  door_volume = {x = -68874 / 4096, z = -100851 / 4096, marker = 800},
}
local palace_south_ramp = {kind = 0, id = 401, x = -17.399, z = 25.356, label = "Exit to the South wing"}
local palace_other_warp = {kind = 0, id = 401, x = -16.815, z = -24.622}
local portal_memory = {
  [700 + 0x30] = 404, [700 + 0x20] = 3216, [700 + 0x2E] = 0x81,
  [800 + 0x30] = 401, [800 + 0x20] = 3216, [800 + 0x2E] = 0xA1,
}
palace_env.inram = function(address, size) return size == 0x74 and (address == 700 or address == 800) end
palace_env.u32 = function(address) return (address == 704 or address == 804) and 2 or 0 end
palace_env.u16 = function(address) return portal_memory[address] end
palace_env.town_doors_raw = function() return {palace_east_north, palace_east_south} end
palace_env.doors = function() return {palace_other_warp, palace_south_ramp} end
palace_env.native_room_itineraries = function() return {} end
for _, door in ipairs({palace_east_north, palace_east_south}) do
  local hint, ramp = palace(door)
  assert(hint:find(palace_south_ramp.label, 1, true) and ramp == palace_south_ramp, 'the east door missed the verified ramp')
  selected = nil
  prepare({via_exit = door})
  assert(selected == palace_south_ramp, 'Palace autowalk kept the unsafe paired portal')
  selected = nil
  directions({via_exit = door})
  assert(selected == palace_south_ramp, 'Palace directions kept the unsafe paired portal')
end
assert(not palace(palace_south_ramp), 'the verified ramp intercepted itself')
portal_memory[700 + 0x2E] = 0x91
assert(select(2, palace(palace_east_south)) == palace_south_ramp, 'opening a leaf lost the safe ramp')
portal_memory[700 + 0x2E] = 0x81
palace_env.town_doors_raw = function() return {palace_east_north} end
assert(not palace(palace_east_north), 'an independent door was treated as a paired action')
palace_env.town_doors_raw = function() return {palace_east_north, palace_east_south} end
palace_env.doors = function() return {palace_other_warp} end
local hint, ramp = palace(palace_east_north)
assert(hint and not ramp, 'a missing south ramp was invented')
palace_env.doors = function() return {palace_other_warp, palace_south_ramp} end
for _, story in ipairs({1601, 1902}) do
  phase = story
  assert(select(2, palace(palace_east_north)) == palace_south_ramp, 'the live pair lost its ramp in another story step')
end
