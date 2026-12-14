local mod = assert(os.getenv('DQ9_TEST_MOD')) .. '/'
DIR = assert(os.getenv('DQ9_BAKE_DIR')) .. '/'
local file = assert(io.open(mod .. 'dq9-access.lua', 'rb'))
local source = file:read('a'):gsub('\r', '')
file:close()
function nav_variant_pending() return false end

local function section(first, after)
  local p = assert(source:find(first, 1, true), first)
  return source:sub(p, assert(source:find(after, p + 1, true), after) - 1)
end


do
  local room, enabled = 4411, {[23] = true, [25] = true}
  local x, y, z, shortcut = 0, 0.2, -20, false
  local env = setmetatable({
    MAPID = 1,
    u16 = function() return room end,
    player_pos = function() return x, y, z end,
    story_now = function() return 1701 end,
    room_exit_matches = function(item, link)
      return item.id == link.id and item.kind == link.kind
        and math.abs(item.x - link.x) < 0.02 and math.abs(item.z - link.z) < 0.02
    end,
    room_live_warp = function(link)
      if link.from_room ~= room or link.from_room == 4400 and link.id == 4412 and link.kind == 1
        and not shortcut then return end
      return link
    end,
    nav_scene_components = function(name)
      assert(name == ("X04A%02d00"):format(room - 4400))
      return enabled
    end,
  }, {__index = _G})
  assert(load(section("function is_realm_island_west_chest(", "function is_heights_upper_chest(")
    .. section("local function realm_leg(", "function verified_ascent_reentry(")
    .. section("DQ9_REALM_VINE = {}", "local function prepare_walk("),
    "Realm island chest routes", "t", env))()
  local vine = env.DQ9_REALM_VINE
  local west = {chest = 1, x = -2.77, fy = 0.20, z = 14.32}
  local east = {chest = 2, x = 14.61, fy = 1.20, z = 22.11}
  local exterior = {kind = 0, id = 4400, x = 0, z = 54}
  local low_path, climb, supported = vine.route(west, 0.3, 0.297, -28)
  assert(#low_path == 34 and climb and supported)
  assert(#vine.route(exterior, 0.3, 0.297, -28) == 34)
  assert(#vine.route(exterior, -22.1484, 3.2, 9.1199) == 17)
  assert(#vine.route(west, -22.1484, 3.2, 9.1199) == 12)
  assert(not vine.route(east, -0.1, 0.297, 51))
  local path = assert(vine.route(west, -0.1, 0.297, 51))
  assert(#path == 7 and path[3][4] == 25 and path[7][4] == 23)
  local return_path = assert(vine.route(exterior, -3.7588, 0.296, 14.9829))
  assert(#return_path == 11 and return_path[1][4] == 23 and return_path[7][4] == 25)
  env.nav_ready = function() return {} end
  env.line_ok3 = function() return true end
  env.avoid_list = function() return {} end
  enabled[23] = true
  local outward, _, supported, baked = vine.route(west, -12.79, .30, 20.77, true)
  assert(outward[1][4] == 23 and outward[#outward][1] == -3.51 and supported and baked)
  local escape, _, return_supported, return_baked = vine.route(exterior, -5.03, .30, 14.79, true)
  assert(#escape == 11 and escape[1][4] == 23 and escape[7][4] == 25)
  assert(return_supported and return_baked)
  local through = assert(vine.route(exterior, -14.95, .30, 25.1, true))
  assert(through[1][1] == -14.95 and through[3][4] == 25)
  enabled[23] = nil
  assert(vine.direction_step(west, -0.1, 0.297, 51) == path[1])
  assert(vine.direction_step(west, 0, 1.135, 45) == path[2])
  assert(vine.direction_step(west, -1, 0.297, 37) == path[3])
  local way, hint = vine.direction_step(west, -1.38, 0.297, 36.92)
  assert(not way and hint == "The stairs light when you step onto the tile.")
  enabled[25] = nil
  assert(vine.direction_step(west, -1.38, 0.297, 36.92) == path[4])
  room = 4410
  assert(not vine.direction_step(west, -1.38, 0.297, 36.92))
  room = 4411
  assert(vine.direction_step(west, -0.1, 0.297, 51) == path[1])
  room, enabled = 4400, {[21] = true}
  local blue = {chest = 3, x = -41.31, fy = 20.20, z = -38.16}
  local western_landing = assert(vine.route(blue, -6.328, 20.297, -34.51))
  local eastern_landing = assert(vine.route(blue, -0.82, 20.297, -31.47))
  assert(#western_landing == 8 and #eastern_landing == 10)
  assert(western_landing[3][4] == 21 and eastern_landing[5] == western_landing[3])
  assert(not vine.route(blue, -6.328, 0.197, -34.51))
  assert(not vine.route(west, -6.328, 20.297, -34.51))

  local walk = {realm_steps = western_landing}
  for _ = 1, 3 do assert(vine.next_step(walk)) end
  assert(vine.waiting_for_light(walk))
  assert(vine.direction_step(blue, -6.328, 20.297, -34.51) == western_landing[1])
  assert(vine.direction_step(blue, -10, 20.297, -34.5) == western_landing[2])
  assert(vine.direction_step(blue, -14, 20.297, -38) == western_landing[3])
  local step, hint = vine.direction_step(blue, -17.63, 20.297, -38.13)
  assert(not step and hint)
  enabled[21] = nil
  assert(not vine.waiting_for_light(walk))
  assert(vine.direction_step(blue, -17.63, 20.297, -38.13) == western_landing[4])
  local west_stair = {kind = 0, id = 4410, x = -4.651, fy = 20.25, z = -36.962}
  env.nav_ready = function() return {} end
  env.line_ok3 = function() return true end
  env.avoid_list = function() return {} end
  enabled[21] = true
  local escape = assert(vine.route(west_stair, -40.04, 20.30, -36.49))
  assert(escape[2][4] == 21 and escape[#escape][1] == -10)
  assert(not vine.route(west_stair, -40.04, .30, -36.49))
  assert(not vine.route(west_stair, -10, 20.30, -34.5))
  local step = vine.direction_step(west_stair, -40.04, 20.30, -36.49)
  assert(step[1] == escape[1][1])
  assert(vine.direction_step(west_stair, -38, 20.30, -37.5)[4] == 21)
  local wait_step, wait_hint = vine.direction_step(west_stair, -32.05, 20.30, -37.43)
  assert(not wait_step and wait_hint)
  enabled[21] = nil
  assert(vine.direction_step(west_stair, -32.05, 20.30, -37.43)[1] == -30.6)
  print("The Realm blue chest uses both upper landings and waits for its original light.")

  local ground = {chest = 4, x = 17.55, fy = 0.20, z = -14.35}
  local onset, direction, _, baked = vine.route(ground, 1.96, 28, -34)
  assert(onset and onset[3][4] == 22 and direction == "down" and baked)
  assert(not vine.route(ground, 1.96, 0.2, -34))
  local down, speech = vine.direction_step(ground, 1.96, 28, -34)
  assert(down == onset[1] and not speech)
  local _, guide, door, plan = env.realm_progression_prerequisite(ground)
  assert(guide:find("Interior 5", 1, true) and not door and not plan)
  shortcut = true
  _, _, door, plan = env.realm_progression_prerequisite(ground)
  assert(door.id == 4412 and #plan.legs == 2 and plan.legs[2].landing.x == 14.12)
  x, y, z, shortcut = 11.91, 2.29, -10.77, false
  local stairs = {kind = 0, id = 4408, x = -3.3, fy = 8, z = -30.1}
  _, _, door, plan = env.realm_progression_prerequisite(stairs)
  assert(door.id == 4404 and plan.terminal.id == 4408 and plan.terminal.from_room == 4404)
  room, x, y, z = 4407, 0, .4, -3.5
  local annex = {kind = 0, id = 4404, x = 7.3, fy = .8, z = 28.2}
  _, _, door, plan = env.realm_progression_prerequisite(annex)
  assert(door.id == 4404 and door.z == -1.5 and #plan.legs == 4 and plan.terminal.z == 28.2)
  room, x, y, z = 4404, 25.38, 3.20, -23.69
  local east_return = {kind = 0, id = 4407, x = -13.4, fy = 2.5, z = -29}
  local alternatives = env.realm_hall_return_itineraries(east_return)
  assert(alternatives[1].legs[1].id == 4407 and alternatives[1].terminal.z == -29)
  local outward = alternatives[#alternatives]
  assert(outward.legs[1].id == 4400 and #outward.legs == 4 and outward.terminal.z == -29)

  room, enabled = 4400, {[19] = true}
  local starflight = {kind = 1, id = 6401, x = -1.86, z = 4.48}
  local down_path, _, _, no_search = vine.route(starflight, 0, 0.198, -20)
  assert(down_path[2][4] == 19 and no_search)
  assert(vine.route(starflight, 5.75, 0.198, -14.72))
  assert(not vine.route(starflight, 5.75, 13.198, -14.72))
  assert(vine.direction_step(starflight, 0, 0.198, -20) == down_path[1])
  assert(vine.direction_step(starflight, 0, 0.198, -16.2) == down_path[2])
  local move, warning = vine.direction_step(starflight, 0, 0.198, -14.42)
  assert(not move and warning)
  enabled[19] = nil
  assert(vine.direction_step(starflight, 0, 0.198, -14.42) == down_path[3])
  print("Realm routes preserve the selected chest or stair across separate landings.")

end

function ladder_list() return {} end
function verified_ladder_entry() end
function sign_entry() return nil end
function zone_box() return nil end
function avoid_list() return {} end
function map_items() return {} end
function field_chests() end
function u16() return 0 end
MAP_NAMES_FROM_GAME = { [1108] = "Well" }
dofile(mod .. 'dq9-access-nav.lua')
do
  local live
  local choose = assert(load('local MAPIDS, MAPID, u16, map_code = ...\n'
    .. section('function nav_asset_name()', "-- Read a map's walls") .. '\nreturn nav_asset_name'))(
      setmetatable({}, {__index = function(_, id) return {('H%02d'):format(id)} end}), 0,
      function() return frame end, function() return live end)
  for id = 1, 20 do
    frame = id
    local suffix = id == 7 and '0000' or '0100'
    local asset = ('H%02dA%s'):format(id, suffix)
    assert(nav_load_index()[asset], 'missing regional bake ' .. asset)
    live = ('H%02dM%s'):format(id, suffix)
    assert(choose() == asset, 'wrong regional bake for ' .. live)
    live = ('H%02d'):format(id)
    assert(choose() == asset, 'wrong regional bake for ' .. live)
  end
end
do
  local stage = os.getenv('NAV_LOCAL')
  if stage then
    local room
    local packaged = setmetatable({DIR = DIR, u16 = function() return room end, map_code = function() end},
      {__index = _G})
    assert(loadfile(mod .. 'dq9-access-nav.lua', 't', packaged))()
    packaged.NAV_LOCAL_FILE = stage
    assert(load(section('MAPIDS = {', '}\n') .. '}\n' .. section('function nav_asset_name()', "-- Read a map's walls"),
      'package map selection', 't', packaged))()
    for line in io.lines(mod .. 'dq9-access-motion-links.txt') do
      room = tonumber(line:match('^[ACW] (%d+) '))
      if room then
        local name = packaged.nav_asset_name()
        local entry = name and packaged.nav_load_index()[name]
        assert(entry and entry.variant, 'a measured approach needs its scene component bake for room ' .. room)
      end
    end
  end
end
assert(load(section('-- Navigation jobs are cooperatively', '-- Exits at the top or bottom')
  .. section('function route_interaction(', 'local function announce_selected(')
  .. section('function well_approach(', 'function reach_mark(')
  .. section('function observatory_tree_stairs(', 'local function prepare_walk(')
  .. section('function beacon_plan(', 'function beacon_start(')))()
do
  local function face(y1, y2, y3, flags)
    return string.pack('<hhhhhhhhhhhh', 0, y1, 0, 1024, y2, 1024, 1024, y3, 0, 4096, 0, flags)
  end
  local background = face(18, 18, 18, 0x200)
  local ground = face(296, 296, 296, 0)
  local slope = face(18, 90, 90, 0x200)
  local raw = string.pack('<I2I2', 4, 3) .. background .. ground .. slope
  local gittish = assert(nav_from_bake('F34A0000', raw, 0))
  local other = assert(nav_from_bake('T00A0000', raw, 0))
  assert(#floor_heights(gittish, 3, 1) == 2, 'the Gittish terrain must retain the flagged slope and solid floor')
  assert(not floor_near(gittish, 3, 1, 18 / 256, 0.01), 'the background plane is not a standing surface')
  assert(floor_near(other, 3, 1, 18 / 256, 0.01), 'other scenes keep their floor selection')
  local road_faces = face(296, 296, 296, 0) .. face(552, 552, 552, 0)
  local road = assert(nav_from_bake('F34A0000', string.pack('<I2I2iii', 0x8004, 2, -80 * 4096, 0, 8 * 4096) .. road_faces, 0))
  assert(#floor_heights(road, -77.5, 10) == 1 and floor_near(road, -77.5, 10, 2.15625, 0.01),
    'the west road must stay on the raised surface across the overlap')
  assert(#floor_heights(road, -79.9, 8.05) == 2, 'the road correction must retain neighboring lower terrain')
end
function field_actor_action_snapshot() return nil end
function native_actor_prerequisite() end
function observe_nav_layout() end
function room_selected_key_action() end

local function plan(n, x, y, z, target, avoid)
  local timer, count, highest = 0, 0, 0
  local co = coroutine.create(function()
    return navigation_path(n, x, y, z, target.x, target.z, target.gy, avoid or {},
      target.search_height or target.front_height, target.interaction, target.route_trigger)
  end)
  repeat
    frame = (frame or 0) + 1
    local start = os.clock()
    local ok, path, remaining = plan_resume(co)
    assert(ok, path)
    local elapsed = os.clock() - start
    timer, count, highest = timer + elapsed, count + 1, math.max(highest, elapsed)
    if coroutine.status(co) == 'dead' then return path, remaining, timer, highest, count end
  until count == 1800
  error('Planning did not finish')
end

do
  local function platform(x)
    local header = string.pack('<I2I2iii', 0x8000 | 4, 2, x * 4096, 0, 0)
    local a = string.pack('<hhhhhhhhhhhh', 0, 0, 0, 1024, 0, 1024, 1024, 0, 0, 4096, 0, 0)
    local b = string.pack('<hhhhhhhhhhhh', 0, 0, 0, 0, 0, 1024, 1024, 0, 1024, 4096, 0, 0)
    return header .. a .. b
  end
  local platforms = assert(nav_from_bake('T00A0000', platform(0) .. platform(9), 0))
  local path, left = plan(platforms, 1, 0, 1, {x = 10, gy = 0, z = 1})
  assert(left > 1.5, 'walking route crossed a gap between supported platforms')
  for _, point in ipairs(path) do
    assert(point[3] == 0 and point[1] <= 4, 'walking route left the start platform')
  end
  local local_path, local_left = plan(platforms, 1, 0, 1, {x = 2, gy = 0, z = 3})
  assert(local_left == 0 and local_path[#local_path][3] == 0, 'walkable floor became disconnected')
  local event = {x0 = 1.75, x1 = 2.25, z0 = 0, z1 = 4, y0 = -0.2, y1 = 0.4, event = true}
  local field_avoid = assert(load(section('function append_chest_obstacles(', 'function things_in_way(') .. '\nreturn avoid_list',
    'navigation exclusions', 't', setmetatable({player_pos = function() return 1, 0, 2 end,
      doors = function() return {} end, town_doors = function() return {} end,
      things_in_way = function() return {} end, event_spots = function() return {event} end}, {__index = _G})))()
  local event_path, event_left = plan(platforms, 1, 0, 2, {x = 3, z = 2, gy = 0}, field_avoid(3, 2, 1, 2))
  assert(event_left == 0 and event_path[#event_path][1] == 3, 'a story event was treated as an impassable warp')
  local chest, state, kind = 0x02305100, 8, 0
  local chest_env = setmetatable({
    field_chests = function() return chest, 1 end,
    s32 = function(address) return address == chest and 8192 or 0 end,
    u8 = function(address)
      if address == chest + 0x16 then return state end
      if address == chest + 0x17 then return kind end
      return 0
    end,
  }, {__index = _G})
  local append = assert(load(section('function append_chest_obstacles(', 'function avoid_list(')
    .. '\nreturn append_chest_obstacles', 'opened ordinary chest', 't', chest_env))()
  local opened = {}
  append(opened, 1.6, 0)
  assert(in_avoid(opened, 2, 0, 0.16, 0) and not in_avoid(opened, 1.6, 0, 0.16, 0),
    'the opened chest retains its collision and the player can step away')
  kind = 1
  local opened_blue = {}
  append(opened_blue, 0.9, 0)
  assert(in_avoid(opened_blue, 1.2, 0, 0.16, 0)
    and not in_avoid(opened_blue, 0.9, 0, 0.16, 0),
    'the opened blue chest needs room around its body and an unobstructed departure')
  local selected = {}
  append(selected, 1.6, 0, chest)
  assert(#selected == 0)
  state = 1
  local closed = {}
  append(closed, 1.6, 0)
  assert(#closed == 0, 'ordinary closed chests still use the item obstacles')

  if measured_warp_path then
    platforms.scene_revision = 'open layout'
    local exit = {x0 = 2.5, x1 = 3.5, z0 = 0.5, z1 = 1.5, y0 = -0.5, y1 = 0.5,
      verified_walks = {{layouts = {['open layout'] = true}, points = {{1, 1, 0}, {3, 1, 0}}}}}
    assert(#measured_warp_path(platforms, 1, 0, 1, exit, {}) == 2)
    local joined = assert(measured_warp_path(platforms, 2, 0, 1, exit, {}))
    assert(#joined == 2 and joined[1][1] == 2 and joined[2][1] == 3,
      'the player between measured waypoints could not join the remaining route')
    assert(not measured_warp_path(platforms, 1, 2, 1, exit, {}), 'a room at another height joined the route')
    local blocked = {{x0 = 1.45, x1 = 1.7, z0 = 0.5, z1 = 1.5, y0 = -0.5, y1 = 0.5, pad = 0.06}}
    assert(not measured_warp_path(platforms, 1, 0, 1, exit, blocked), 'a live warp interrupted the measured route')
    assert(measured_warp_path(platforms, 2.45, 0, 1, exit, blocked),
      'a live warp behind the join prevented using the clear remainder')
    local function connect(anchor)
      assert(anchor[1] == 1 and anchor[2] == 1 and anchor[3] == 0)
      return {{0.5, 1.5, 0}, anchor}
    end
    local connected = assert(measured_warp_path(platforms, 0.5, 0, 2, exit, {}, connect))
    assert(#connected == 3 and connected[2][1] == 1 and connected[3][1] == 3)
    assert(not measured_warp_path(platforms, 0.5, 0, 2, exit, {}, function() return nil end),
      'an unreachable connector was treated as a complete path')
    assert(not measured_warp_path(platforms, 0.5, 0, 2, exit, blocked, connect),
      'a connector reused a measured approach across a live exclusion')
    local points = {{1, 1, 0}, {7, 1, 0}, {11, 1, 0}, {15, 1, 0}}
    local suffix_exit = {kind = 0, x0 = 14.5, x1 = 15.5, z0 = 0.5, z1 = 1.5, y0 = -0.5, y1 = 0.5,
      join_measured_suffix = true, verified_walks = {{layouts = {['open layout'] = true}, points = points}}}
    local suffix = assert(measured_warp_path(platforms, 10, 0, 2.5, suffix_exit, {}, function(anchor)
      return {anchor}
    end))
    assert(#suffix == 2 and suffix[1] == points[3] and suffix[2] == points[4],
      'a late restart must join ahead and keep the verified final leg')
    local alternate = assert(measured_warp_path(platforms, 10, 0, 2.5, suffix_exit, {}, function(anchor)
      if anchor == points[2] then return {anchor} end
    end))
    assert(#alternate == 3 and alternate[1] == points[2] and alternate[3] == points[4],
      'a rejected connector must leave other verified joins available')
    platforms.scene_revision = 'closed layout'
    assert(not measured_warp_path(platforms, 1, 0, 1, exit, {}), 'a changed layout reused an old measured route')
    assert(not actor_action_floor(platforms, exit, 3, 409 / 4096, 1),
      'a measured arrival without a live actor snapshot used the early-interaction check')
  end
end

-- Keep these geometry-only regressions on the legacy bake. The native route
-- replay supplies the published scene when testing the selectable package.
local legacy = setmetatable({DIR = DIR}, {__index = _G})
assert(loadfile(mod .. 'dq9-access-nav.lua', 't', legacy))()
legacy.NAV_LOCAL_FILE = false
local hall = assert(legacy.nav_build('X01A0500'))
local stairs = { kind = 0, id = 4107, x = 0, z = 10, y0 = 1.5, y1 = 3.5 }
local point = { x = stairs.x, z = stairs.z, gy = stairs.y0 + 1 }
navigation_approach(hall, stairs, 0, 0.15, 6, point)
assert(point.front_height and point.front_height > 2 and point.z == 12 and point.door.nz == 1)
local path, remaining, cpu, slice, count = plan(hall, 0, 0.15, 6, point)
assert(remaining == 0 and #path > 2 and math.abs(path[#path][3] - point.front_height) < 0.55)
local previous = {0, 6, 0.15}
for _, p in ipairs(path) do
  assert(line_ok3(hall, previous[1], previous[2], previous[3], p[1], p[2], 0.3, {}, p[3]))
  previous = p
end
local top, top_remaining = plan(hall, 0, 2.15, 15, point)
assert(#top == 1 and top_remaining == 0)
local _, wrong_floor = plan(hall, 0, 0.15, 15, point)
assert(wrong_floor > 1)
local obstruction = {x0 = 4, x1 = 6, z0 = 10, z1 = 20, y0 = -0.1, y1 = 0.9}
local alternate = great_hall_path(hall, 0, .15, 6, point.x, point.z, point.gy, {obstruction})
if alternate then
  previous = {0, 6, .15}
  for _, p in ipairs(alternate) do
    assert(line_ok3(hall, previous[1], previous[2], previous[3], p[1], p[2], 0.3, {obstruction}, p[3]))
    previous = p
  end
end

-- The tree route uses the native trigger level where the bake contains
-- two lower surfaces at the same horizontal coordinates.
local first_tree = assert(nav_build('X01A0100'))
local first_stair = {kind=0, id=4103, x=-8.226, z=16.379, y0=13.5, y1=17.5}
local first_target = {}
navigation_approach(first_tree, first_stair, -6.726, 13.62, 15.379, first_target)
assert(first_target.search_height and first_target.gy > 13.5)
local first_below = assert(floor_near(first_tree, first_stair.x, first_stair.z, 11.15, 0.3))
assert(first_target.gy - first_below > 2)
local first_start = assert(floor_near(first_tree, -6.726, 15.379, 13.62, 0.4))
local _, first_remaining = plan(first_tree, -6.726, first_start, 15.379, first_target)
assert(first_remaining == 0)

local second_tree = assert(nav_build('X01A0300'))
local second_stair = {kind=0, id=4104, x=0, z=9.5, y0=10.5, y1=13.5}
local second_target = {}
navigation_approach(second_tree, second_stair, 0, 10.15, 14, second_target)
assert(second_target.stage == 'front' and second_target.gy > 10 and second_target.z > second_stair.z)
local _, second_remaining = plan(second_tree, 0, 10.15, 14, second_target)
assert(second_remaining == 0)
local inner_y = assert(floor_near(second_tree, 0, 9, 12.05, 0.4))
assert(line_ok3(second_tree, 0, second_target.z, second_target.gy, 0, 9, 0.25, {}, inner_y))

-- Walkable trigger heights and actual warp landings from the US Observatory scenes.
local first_avoid = {
  {x0=-2,x1=2,z0=28,z1=30,y0=3,y1=7,pad=.15},
  {x0=-2,x1=2,z0=33,z1=35,y0=-1,y1=3,pad=.15},
}
local second_avoid = {
  {x0=-5.85,x1=-2.85,z0=18.4,z1=21.4,y0=-.5,y1=3.5,pad=.15},
  {x0=-9.6,x1=-7.6,z0=10.59,z1=12.59,y0=3.5,y1=6.5,pad=.15},
  {x0=-5.45,x1=-3.45,z0=12.6,z1=14.6,y0=3.5,y1=6.5,pad=.15},
  {x0=3.45,x1=5.45,z0=12.6,z1=14.6,y0=3.5,y1=6.5,pad=.15},
  {x0=7.6,x1=9.6,z0=10.59,z1=12.59,y0=3.5,y1=6.5,pad=.15},
  {x0=-17.45,x1=-14.95,z0=2.25,z1=4.75,y0=3.5,y1=6.5,pad=.15},
  {x0=14.95,x1=17.45,z0=2.25,z1=4.75,y0=3.5,y1=6.5,pad=.15},
}
local function climb(n, target, x, y, z, avoid)
  y = assert(floor_near(n, x, z, y, .6))
  local path, rem, elapsed, peak, resumes = plan(n, x, y, z, target, avoid)
  assert(rem == 0 and #path > 4 and resumes < 15)
  local previous = {x, z, y}
  for _, p in ipairs(path) do
    assert(line_ok3(n, previous[1], previous[2], previous[3], p[1], p[2], 0.35, avoid, p[3]))
    previous = p
  end
  assert(previous[1] == target.x and previous[2] == target.z and previous[3] == target.gy)
  return previous, resumes
end
local landing, lower_resumes = climb(first_tree, first_target, 0, 4.2, 31.72, first_avoid)
assert(landing[1] > -10.226 and landing[1] < -6.226 and landing[2] > 14.879 and landing[2] < 17.879)
assert(landing[3] > 13.5 and landing[3] < 17.5)
local _, upper_resumes = climb(second_tree, second_target, -9.75, 4.2, 17.62, second_avoid)
local blocked = {x0=-8.5,x1=-7.5,z0=15.5,z1=16.5,y0=13.5,y1=14.5}
assert(not tree_climb_path(first_tree, 0, 4.15, 31.72, first_target.x, first_target.z, first_target.gy, {blocked}))
print(string.format('Observatory stair routes passed. Lower and upper approaches took %d and %d resumes.', lower_resumes, upper_resumes))

local side = assert(legacy.nav_build('X01A0600'))
local chest = { x = 0, z = 11, fy = 0.05, chest = 1, label = 'treasure chest', item = true, gkind = 1 }
local approach = {}
navigation_approach(side, chest, 0, 0.05, 13, approach)
assert(approach.search_height and approach.face[2] == 11)
local chest_path, chest_remaining = plan(side, 0, 0.05, 13, approach)
assert(chest_remaining == 0 and #chest_path == 1)
assert(math.abs(chest_path[1][2] - 11) < 1.1)

-- All consumers resolve the same approach against the installed geometry.
local pot = { x = 0, z = 11, fy = 0.05, container = 1, label = 'pot', item = true, gkind = 0 }
local barrel = { x = 0, z = 11, fy = 0.05, container = 2, label = 'barrel', item = true, gkind = 6 }
local well = { x = 0, z = 11, y0 = -0.95, y1 = 1.05, x0 = -1.25, x1 = 1.25,
  z0 = 9.75, z1 = 12.25, kind = 1, id = 1108, nx = 0, nz = 1, label = 'Well' }
function nav_ready() return side end
function player_pos() return 0, 0.05, 13 end
for _, item in ipairs({ chest, pot, barrel, well }) do
  local target = { x = item.x, z = item.z, door = true, stage = 'front', exit = item.id ~= nil }
  navigation_approach(side, item, 0, 0.05, 13, target)
  local compass = assert(listed_interaction_point(item))
  assert(target.interaction and compass.x == target.x and compass.z == target.z and compass.gy == target.gy)
  if item == well then assert(not target.door and not target.stage and not target.exit) end
  local ok, path, left = coroutine.resume(navigation_job(side, 0, 0.05, 13, target, item.x, item.z))
  assert(ok and left == 0)
  local beacon = { it = item, x = target.x, z = target.z, gy = target.gy,
    search_height = target.search_height, interaction = target.interaction }
  beacon_plan(beacon, side, 0, 0.05, 13)
  local good, beacon_path, remaining = coroutine.resume(beacon.co)
  assert(good and remaining == 0 and path[#path][1] == beacon_path[#beacon_path][1]
    and path[#path][2] == beacon_path[#beacon_path][2])
  assert(path[#path][1] == target.x and path[#path][2] == target.z and path[#path][3] == target.gy)
end
do
  local player_x, player_z = 0.08, 13.13
  local foot = assert(floor_near(side, player_x, player_z, 0.05, 0.23))
  local actor = {x = 0, y = foot + 0.1, z = 12.1, dx = 0, dy = 0, dz = 0, radius = -1,
    ordinary = true, areas = {}}
  local volume = {x0 = -0.7, x1 = 0.7, z0 = 12.6, z1 = 13.5, y0 = foot - 0.3, y1 = foot + 0.3,
    actor = 1, actors = {actor}, precise_clearance = true, subgrid = true}
  local target = {x = 0.2, z = 13, route_trigger = volume, actor_goal = volume, search_height = foot}
  local ok, path, remaining = coroutine.resume(navigation_job(side, player_x, foot + 409 / 4096, player_z,
    target, actor.x, actor.z))
  assert(ok and remaining == 0 and #path == 1 and path[1][1] == player_x and path[1][2] == player_z,
    'an already selected actor can be reached without stepping to a different point')
end
local ordinary_exit = { kind = 0, id = 1108 }
assert(not route_interaction(ordinary_exit))

-- Angel Falls exterior, scene M01M0000.bmbl command 114 at 0x340. This
-- entrance is centered at (31.25, 0, -6), with size (2.5, 2, 2.5) and heading zero.
local village = assert(nav_build('M01A0000'))
local native_well = { kind = 1, id = 1108, x = 31.25, z = -6, x0 = 30, x1 = 32.5,
  y0 = -1, y1 = 1, z0 = -7.25, z1 = -4.75, label = 'Well' }
local vx, vy, vz = 31.25, -0.5, -9
function avoid_list(x, z, px, pz, id)
  assert(x == native_well.x and z == native_well.z and id == native_well.id)
  return {}
end
function nav_ready() return village end
function player_pos() return vx, vy, vz end
local well_target = {}
navigation_approach(village, native_well, vx, vy, vz, well_target)
assert(well_target.well == 1108 and well_target.gy == -0.5)
assert(well_target.z > native_well.z0 + 0.25 and well_target.z < native_well.z)
assert(well_target.face[1] == native_well.x and well_target.face[2] == native_well.z)
local well_compass = assert(listed_interaction_point(native_well))
assert(well_compass.x == well_target.x and well_compass.z == well_target.z and well_compass.gy == well_target.gy)
local well_ok, well_path, well_left = coroutine.resume(navigation_job(village, vx, vy, vz, well_target, native_well.x, native_well.z))
assert(well_ok and well_left == 0 and well_path[#well_path][2] == well_target.z)
local well_beacon = { it = native_well, x = well_target.x, z = well_target.z, gy = well_target.gy,
  search_height = well_target.search_height, interaction = true, well = 1108 }
beacon_plan(well_beacon, village, vx, vy, vz)
local well_beacon_ok, well_beacon_path, well_beacon_left = coroutine.resume(well_beacon.co)
assert(well_beacon_ok and well_beacon_left == 0 and well_beacon_path[#well_beacon_path][2] == well_target.z)
-- The browse flood excludes every warp, including the selected well.
local region_without_well = {cells3 = {}, k3 = function() error('use the verified well approach') end}
assert(chest_approach(village, native_well, vx, vy, vz, region_without_well))

-- A rotated, wide walk trigger into a town is still a volume goal.
local rotated_exit = {kind = 0, id = 5300, x = 5, z = -8, nx = 0.8, nz = 0.6,
  x0 = 3.6, x1 = 6.4, y0 = -0.5, y1 = 4.5, z0 = -10.5, z1 = -5.5,
  sine = -0.48, cosine = 0.88}
local exit_goal = {x = rotated_exit.x, z = rotated_exit.z}
navigation_approach({name = 'F02A0000', nfloors = 1}, rotated_exit, 3, 0.2, -3, exit_goal)
assert(exit_goal.route_trigger == rotated_exit and not exit_goal.door)

-- Use the authored landing from Angel Falls Region, across the village.
local ax, az = -6.45, 13.55
local ay = assert(floor_near(village, ax, az, -1.95, 0.55))
local crossing, left, elapsed, largest, resumes = plan(village, ax, ay, az, well_target)
assert(left == 0 and crossing[#crossing][1] == well_target.x and crossing[#crossing][2] == well_target.z)
print(string.format('Region entrance to Angel Falls well: %d resumes, %.1f ms Lua, %.1f ms largest slice.',
  resumes, elapsed * 1000, largest * 1000))

local block_endpoint = { x0 = -2, x1 = 2, z0 = 9, z1 = 12.9, y0 = -1, y1 = 1 }
function avoid_list(x, z)
  assert(x == nil and z == nil, 'container approach must not give any warp an exemption')
  return { block_endpoint }
end
local blocked_pot = {}
navigation_approach(side, pot, 0, 0.05, 13, blocked_pot)
assert(not blocked_pot.search_height)
function avoid_list() return {} end

MAPID, GIMMICK_PTR, GIMMICK_COUNT = 0x020FB3F0, 0x020FB480, 0x020FB484
local mem, spoken = {}, {}
function u32(a) return mem[a] or 0 end
u8, u16, s32 = u32, u32, u32
function inram(a) return a and a >= 0x02000000 and a < 0x02400000 end
function fading() return false end
function place_key() return 'fixture' end
function player_pos() return 0, 0, 0 end
function clean(raw) return raw end
function say(line) spoken[#spoken + 1] = line end
queue = say
assert(load(section('function inn_lift_role(', 'function door_gimmick_near(')
  .. section('function inside_route_trigger(', 'function compact_trigger_approach(')))()
local items, mark, confirm = assert(load(section('GIMMICK_NAMES = ', '-- The live node chain')
  .. '\nreturn map_items, mark_searched, confirm_searched'))()
local row, field, objects = 0x02301000, 0x02200000, 0x02304000
mem[MAPID + 0x47C], mem[MAPID + 0x477], mem[0x021D82E4] = row, 1, field
mem[row + 0x16], mem[field + 0x36B4], mem[field + 0x36BC] = 1, 2, row
mem[row + 0x17] = 2
assert(selected_chest(row) and #items() == 1)
local selected_loot = items()[1]
local standing_offset = 409 / 4096
assert(current_loot_action(selected_loot, -0.7, standing_offset, 0) == 'Press A to open the treasure chest.')
assert(not current_loot_action(selected_loot, -0.7, standing_offset + 1, 0), 'a stacked floor is not arrival')
assert(not current_loot_action(selected_loot, -2, standing_offset, 0), 'a stale distant selection is not arrival')
mem[field + 0x36B6] = 1
assert(not current_loot_action(selected_loot, -0.7, standing_offset, 0), 'a neighboring slot is not the chosen chest')
mem[field + 0x36B6] = 0
mem[field + 0x36B4] = 4
assert(not selected_chest(row))
assert(not current_loot_action(selected_loot, -0.7, standing_offset, 0), 'nearby loot needs the native A action')
mem[row + 0x16] = 8
assert(#items() == 0)
mem[row + 0x16] = 1
assert(#items() == 1)

mem[GIMMICK_PTR], mem[GIMMICK_COUNT], code_changed_frame = objects, 3, frame
mem[objects + 0x74 + 4], mem[objects + 0x74 + 8] = 6, 8192
mem[objects + 2 * 0x74 + 4] = 1
assert(#items() == 1) -- old placements outlive the actors
local pot_actor, pot_def = 0x02306000, 0x02308000
local barrel_actor, barrel_def = pot_actor + 0x368, pot_def + 0x18
mem[MAPID + 0x478], mem[MAPID + 0x476], mem[0x02108E94] = pot_actor, 2, pot_def
mem[pot_def], mem[pot_def + 4], mem[pot_def + 0x14] = 32, 0x10, barrel_def
mem[barrel_def], mem[barrel_def + 4] = 7, 0x20
mem[pot_actor], mem[pot_actor + 0x24], mem[pot_actor + 0x28], mem[pot_actor + 0x2C] = 32, 4096, 8192, 12288
mem[barrel_actor], mem[barrel_actor + 0x24], mem[barrel_actor + 0x28], mem[barrel_actor + 0x2C] = 7, -4096, 8192, 20480
local contents = items()
assert(#contents == 3 and contents[2].label == 'pot' and contents[3].label == 'barrel')
assert(contents[2].x == 1 and contents[2].fy == 2 and contents[2].z == 3)
assert(contents[3].x == -1 and contents[3].fy == 2 and contents[3].z == 5)
assert(navigation_item_available(contents[2]) and navigation_item_available(contents[3]))
mem[field + 0x36B4], mem[field + 0x36B6], mem[field + 0x36BC] = 5, 1, barrel_actor
assert(selected_container(barrel_actor) and not selected_container(pot_actor))
mem[field + 0x36B6] = 0
assert(not selected_container(barrel_actor))
mem[field + 0x36B6] = 1
mem[barrel_actor + 2] = 0xFFFF
assert(not selected_container(barrel_actor) and not navigation_item_available(contents[3]) and #items() == 2)
mem[barrel_actor + 2] = 0
assert(#items() == 3 and navigation_item_available(contents[3]))
mem[barrel_actor + 0x2C] = 4096
assert(not navigation_item_available(contents[3]) and navigation_item_available(items()[3]))
pending = true
assert(#items() == 0)
pending = nil

-- Cover the native cupboard's exact bounds, enabled flag and room lifetime.
mem[objects + 4] = 5
mem[objects + 0x14], mem[objects + 0x18], mem[objects + 0x1C] = 4096, 4096, 4096
local cupboard = items()[4]
assert(cupboard.use_volume.precise_clearance and navigation_item_available(cupboard))
assert(inside_route_trigger(cupboard.use_volume, 0.48, 0, 0.48))
assert(not inside_route_trigger(cupboard.use_volume, 0.51, 0, 0))
mem[objects + 0x28] = 8
assert(not navigation_item_available(cupboard) and #items() == 3)
mem[objects + 0x28] = 0
assert(navigation_item_available(cupboard))
msg_serial = 100
mark()
dlg_last_raw, msg_serial = 'Someone said hello.', 101
confirm()
assert(#items() == 4)
dlg_last_raw, msg_serial = 'The hero searches the cupboard.', 102
confirm()
assert(#items() == 3)
code_changed_frame = code_changed_frame + 1
assert(#items() == 4)

local spots = assert(load(section('local function sparkles(', '-- Story event spots')
  .. '\nreturn sparkles'))()
SPARKLE_HEAD = 0x0210902C
mem[SPARKLE_HEAD], mem[0x02309004], mem[0x0230900C] = 0x02309000, 4096, 8192
assert(#spots() == 1 and spots()[1].label == 'sparkly spot')
mem[SPARKLE_HEAD] = 0
assert(#spots() == 0)

-- A neighboring door with a different destination or height cannot take
-- ownership of the stairs' approach.
assert(load(section('function inn_lift_role(', 'doors_cache = ')))()
mem[objects + 4], mem[objects + 0x30] = 2, 4106
mem[objects + 0x74 + 4], mem[objects + 0x74 + 0x30] = 2, 4107
mem[objects + 0x74 + 0x0C], mem[objects + 0x74 + 8] = 8192, 0
assert(not door_gimmick_near(0, 0, 4107, -0.15, 0.5))
assert(door_gimmick_near(0, 0, 4107, 1.5, 3))

do
  assert(load('do\n' .. section('local motion_links', '-- Your own marks')))()
  local base = 0x02340000
  WARP_PTR, WARP_COUNT = 0x02100010, 0x02100014
  local old_name, old_exit, old_map = door_name, exit_name_xy, mem[MAPID]
  function door_name() return 'B1-B' end
  function exit_name_xy() end
  EXIT_NAMES = {}
  mem[MAPID], mem[WARP_PTR], mem[WARP_COUNT] = 7104, base, 2
  for i, pose in ipairs({{-24, 1.25, 0}, {-22.418, 0.75, 1}}) do
    local addr = base + (i-1)*0x70
    local z, span, kind = table.unpack(pose)
    mem[addr], mem[addr + 0x1C] = kind, 7105
    mem[addr + 4], mem[addr + 8], mem[addr + 12] = 4096, 8192, math.floor((z + span)*4096)
    mem[addr + 16], mem[addr + 20], mem[addr + 24] = -4096, 0, math.floor((z - span)*4096)
  end
  local both = doors_raw()
  assert(#both == 1 and both[1].kind == 1 and math.abs(both[1].z + 22.418) < 0.01)
  mem[WARP_COUNT] = 1
  local only_far = doors_raw()
  assert(#only_far == 1 and only_far[1].kind == 0 and only_far[1].z == -24)
  door_name, exit_name_xy, mem[MAPID] = old_name, old_exit, old_map
end

do
  local first, second = string.rep('01', 14), string.rep('02', 14)
  local route_rows = table.concat({
    'R 50205 1 ' .. first .. ',' .. second,
    'A 50205 32 0 0 0 @1 0 409 0 4096 409 0',
    'C 50205 0 0 0 @1 0 409 0 4096 409 0',
    'D 50205 @1 @983 0 409 0 0 409 4096',
  }, '\n') .. '\n'
  local catalog = ('DQ9-MOTION-LINKS 2\n50205 %d\n\n'):format(#route_rows) .. route_rows
  local memory_catalog = {open = function()
    local cursor = 0
    return {
      read = function(_, count)
        local data = catalog:sub(cursor + 1, cursor + count)
        cursor = cursor + #data
        return data
      end,
      seek = function(_, mode, offset)
        cursor = mode == 'end' and #catalog or offset
        return cursor
      end,
      close = function() end,
    }
  end}
  local env = setmetatable({io = memory_catalog}, {__index = _G})
  assert(load('do\n' .. section('local motion_links', '-- Your own marks'), 'shared motion layouts', 't', env))()
  for _, item in ipairs({32, {x = 0, fy = 0, z = 0}, 'suite_departure'}) do
    local _, walks = env.motion_links_for(50205, item)
    assert(#walks == 1 and walks[1].layouts[string.rep('\1', 14)] and walks[1].layouts[string.rep('\2', 14)])
  end
end

-- A verified live rule wins over a remembered lock. Native event and
-- story transitions invalidate the selected route's old obstacles.
MAPIDS = MAPIDS or {}
assert(load(section('function grotto_navigation_room(', 'local function map_name()')))()
assert(load(section('STORY_BASE = ', '------------------------------------------------------------------------------ story guide')
  .. section('function invalidate_navigation_reach()', 'function append_chest_obstacles(')))()
function door_gids_at() return {1} end
function door_opens_inside() return false end
function door_locked_text() return 'The door is locked.' end
function town_doors() return {} end
function in_battle() return false end
function native_same_room_gate_open() return false end -- This message fixture has no component snapshot.
mem[0x02109DA4], mem[MAPID] = 1, 100
mem[STORY_BASE + 0x488], mem[STORY_BASE + 0x48C] = 1, 1
DOOR_LOCKS = {[100] = {[1] = {{101,101,{0},'u',0}, {101,101,{},'l',0}}}}
local door = {kind=1, gdoor=true, id=101, x=0, fy=0, z=0, locked=true}
navigation_gate_tick()
NAV_GATE.lock = {key=gdoor_key(door), expires=frame+600}
refresh_route_gate(door)
assert(door.locked)
mem[STORY_BASE + 0x8C] = 1
refresh_route_gate(door)
assert(not door.locked)
do
  local old_ptr, old_count = mem[GIMMICK_PTR], mem[GIMMICK_COUNT]
  local old_ids, old_learned, old_doors = MAPIDS, learned, doors
  MAPIDS, learned, doors = {}, {}, function() return {} end
  assert(load(section('function palace_central_door(', 'function palace_exit_label(')
    .. section('function town_doors_raw(', 'local function sparkles(')))()
  local marker, linked = 0x02305000, 0x02305074
  mem[GIMMICK_PTR], mem[GIMMICK_COUNT] = marker, 2
  mem[marker + 4], mem[linked + 4], mem[linked + 0x30] = 2, 2, 101
  for _, g in ipairs({marker, linked}) do
    mem[g + 0x14], mem[g + 0x18], mem[g + 0x1C] = 8192, 8192, 8192
  end
  mem[STORY_BASE + 0x8C] = 0
  local selectable = town_doors_raw()
  local panel = assert(selectable[1])
  assert(#selectable == 2 and navigation_item_available(panel))
  refresh_route_gate(panel)
  assert(panel.locked, 'a closed door must remain approachable as a locked action')
  mem[marker + 0x2E], mem[linked + 0x2E] = 0x10, 0x10
  selectable = town_doors_raw()
  assert(#selectable == 1 and selectable[1].id == 101, 'a linked exit must survive its opened marker')
  assert(not navigation_item_available(panel), 'a selected opened panel must retire immediately')
  refresh_route_gate(panel)
  assert(not panel.locked, 'an opened panel cannot retain a stale authored lock')
  mem[marker + 0x2E] = 0
  assert(navigation_item_available(panel) and #town_doors_raw() == 2)
  mem[marker + 8], mem[marker + 0x2E] = 4096, 0x10
  refresh_route_gate(panel)
  assert(not navigation_item_available(panel) and panel.locked, 'a reused marker cannot override the previous door')
  local old_room = mem[MAPID]
  mem[GIMMICK_COUNT], mem[linked + 0x30], mem[GIMMICK_PTR] = 1, 50401, linked
  for _, fixture in ipairs({{50108, 207, 6}, {50501, 201, 4}, {50523, 223, 4}}) do
    local room, actor, group = table.unpack(fixture)
    mem[MAPID], mem[linked + 0x2D] = room, group
    local script_actor, lift_group = inn_lift_role(room)
    assert(script_actor == actor and lift_group == group)
    assert(town_doors_raw()[1].label == 'lift to the lobby')
    mem[linked + 0x2D] = group + 1
    assert(town_doors_raw()[1].label ~= 'lift to the lobby', 'adjacent door became the lift')
  end
  mem[linked + 0x30] = 50108
  for rank, group in ipairs({6, 4, 5, 4}) do
    mem[MAPID], mem[linked + 0x2D] = 50001 + rank * 100, group
    assert(town_doors_raw()[1].label == 'lift to the Royal Suites')
  end
  assert(not inn_lift_role(50109) and not inn_lift_role(50524))
  mem[MAPID], mem[linked + 0x30], mem[linked + 0x2D] = old_room, 101, nil
  MAPIDS, learned, doors = old_ids, old_learned, old_doors
  mem[GIMMICK_PTR], mem[GIMMICK_COUNT], mem[STORY_BASE + 0x8C] = old_ptr, old_count, 1
end
REACH, REACH_SHUT, REACH_BIG = {}, {}, {n=true, co=true, R=true}
msg_serial = msg_serial + 1
navigation_gate_tick()
assert(not REACH and not REACH_SHUT and not NAV_GATE.lock and not REACH_BIG.R)

function here_code() return 'fixture' end
function in_battle() return false end
function stop_walk(line) WALK_PREPARE, walk = nil, nil if line then say(line) end end
local coroutine_steps = 0
function prepare_walk()
  coroutine_steps = coroutine_steps + 1
  coroutine.yield()
  coroutine_steps = coroutine_steps + 1
  walk = {}
end
DQ9_GROTTO = dofile(mod .. '/dq9-access-grotto.lua')
mem[0x02109DA4], sel_item = 1, chest
assert(load(section('function walk_event_started(', 'function reach_around(')))()
frame = frame + 1
start_walk()
walk_prepare_step(false)
assert(coroutine_steps == 1 and WALK_PREPARE)
frame = frame + 1
walk_prepare_step(true)
assert(not WALK_PREPARE and coroutine_steps == 1 and spoken[#spoken] == 'Stopped.')
start_walk()
frame = frame + 1200
walk_prepare_step(false)
assert(WALK_PREPARE and coroutine_steps == 2, 'elapsed frames must not expire a route')
frame = frame + 1200
walk_prepare_step(false)
assert(not WALK_PREPARE and walk and walk.selection == chest and coroutine_steps == 3)

-- Exercise the real movement decision and battle handoff through one frame.
local fighting, route_result, route_left, sent, resumed, popup = false, nil, nil, 0, nil, nil
function in_battle() return fighting end
function navigation_field_ready() return not fighting end
function rendered_dialogue() return popup end
function dir_toward() return 2 end
local wall_end = assert(nav_from_bake('T00A0000',
  string.pack('<I2I2iii', 0x8004, 2, 0, 0, -8192)
  .. string.pack('<hhhhhhhhhhhh', 0, 0, 0, 5120, 0, 1024, 5120, 0, 0, 4096, 0, 0)
  .. string.pack('<hhhhhhhhhhhh', 0, 0, 0, 0, 0, 1024, 5120, 0, 1024, 4096, 0, 0), 0))
do
  local volume = {x = 7, z = 0, x0 = 6.4, x1 = 7.6, z0 = -0.5, z1 = 0.5,
    y0 = -0.5, y1 = 0.5, nx = 0, nz = 1, cosine = 1, sine = 0}
  local panel = {id = 0, x = 7, z = 0, fy = 0, same_room_door = true, door_volume = volume}
  local target, ordinary = {door_action_only = true}, {}
  door_volume_approach(wall_end, panel, 7, 0, 1, ordinary)
  assert(ordinary.door and not ordinary.hold_door)
  door_volume_approach(wall_end, panel, 7, 0, 1, target)
  assert(target.hold_door and target.door_action_volume == volume and not target.door)
end
do
  wall_end.scene_revision = 'checked'
  local walk = {layouts = {checked = true}, points = {{2, 0, 0}, {3, 0, 0}, {5, 0, 0}}, origin_radius = 640 / 4096}
  local exit = {kind = 0, x = 5, z = 0, x0 = 4.5, x1 = 5.5, y0 = -0.5, y1 = 0.5,
    z0 = -0.5, z1 = 0.5, verified_walks = {walk}}
  assert(measured_warp_path(wall_end, 2, 0, 0, exit, {}))
  assert(not measured_warp_path(wall_end, 3, 0, 0, exit, {}), 'an unrelated start joined a restricted path')
  assert(not measured_warp_path(wall_end, 3, 0, 0, exit, {}, function()
    error('a restricted path was considered as a general connector')
  end))
  exit.join_measured_start = true
  local joined = assert(measured_warp_path(wall_end, 1, 0, 0, exit, {}, function(start)
    assert(start == walk.points[1], 'the route joined beyond the verified starting point')
    return {{1, 0, 0}, start}
  end))
  assert(#joined == 4 and joined[2] == walk.points[1] and joined[4] == walk.points[3])
  assert(not measured_warp_path(wall_end, 1, 0, 0, exit, {}, function() return nil end),
    'a qualified guest approach still needs a route to its start')
  exit.join_measured_start = nil
  walk.origin_radius = nil
  assert(measured_warp_path(wall_end, 3, 0, 0, exit, {}), 'the ordinary measured join changed')
  local shortcut = {layouts = {checked = true}, points = {{2, 0, 0}, {5, 0, 0}}}
  local scoped = {layouts = {checked = true}, points = {{4, 0, 0}, {4, 0.4, 0}, {5, 0, 0}},
    origin_radius = 640 / 4096}
  exit.verified_walks = {shortcut, scoped}
  local from_lane = assert(measured_warp_path(wall_end, 4, 0, 0, exit, {}))
  assert(#from_lane == 3 and from_lane[2][2] == 0.4,
    'a nearby destination shortcut overrode the measured departure from this lane')
  local outside_lane = assert(measured_warp_path(wall_end, 3.5, 0, 0, exit, {}))
  assert(#outside_lane == 1 and outside_lane[1][1] == 5,
    'a restricted departure overrode the shortcut from an unrelated start')
  wall_end.scene_revision = nil
end
function nav_for() return wall_end end
function navigation_job() return coroutine.create(function() return route_result, route_left end) end
navigation_resume = coroutine.resume
function walk_push_direction() sent = sent + 1 return true end
function face_near_loot() return false end
function start_walk(_, leg) resumed = {item = sel_item, leg = leg} end
function room_walk_step() end
doors_cache = {}
local tick, route_arrives = assert(load(section('function room_plan_link(', 'function room_plan_goal(')
  .. section('walk_resume = nil\nlocal function pause_walk_for_battle', '-- Through a building on the way')
  .. section('function navigation_failure(', 'local function measured_walk_tail(')
  .. section('function breakable_in_walk_path(', 'function item_interaction_near(')
  .. section('function navigation_monster_approach(', 'function navigation_approach(')
  .. section('local function interaction_still(', '------------------------------------------------------------------------------ alerts')
  .. '\nreturn walk_step, walk_plan_complete'))()

do
  local old_position, old_code, old_selection, old_frame, spoken_count = player_pos, here_code, sel_item, frame, #spoken
  local x, current = 0, "fixture"
  local failed = "At the east exit, but did not walk through."
  sel_item = {id = 101, kind = 0, label = "east exit", x = 0, x0 = -0.5, x1 = 0.5,
    y0 = -0.2, y1 = 0.5, z0 = -0.5, z1 = 0.5}
  function player_pos() return x, standing_offset, 0 end
  function here_code() return current end
  local function begin()
    walk = {selection = sel_item, item = sel_item, label = sel_item.label, code = current,
      origin_map = 100, exit_input = frame - 1}
    report_walk_failure(walk, wall_end, x, standing_offset, 0, failed)
    assert(walk and walk.exit_report)
  end
  begin()
  for _ = 1, 9 do
    frame, x = frame + 1, x + 0.08
    tick(false)
    assert(walk and #spoken == spoken_count, "a moving exit must not report failure")
  end
  current = "destination"
  tick(false)
  assert(not walk and #spoken == spoken_count)
  x, current = 0, "fixture"
  begin()
  for _ = 1, 8 do
    frame = frame + 1
    tick(false)
  end
  assert(not walk and spoken[#spoken] == failed, "the genuine stall still speaks")
  table.remove(spoken)
  x = 0
  begin()
  for _ = 1, 45 do
    frame, x = frame + 1, x + 0.08
    tick(false)
  end
  assert(not walk and #spoken == spoken_count, "continued movement expires silently")
  player_pos, here_code, sel_item, frame = old_position, old_code, old_selection, old_frame
end

do
  local original_pose, original_open, original_step = player_pos, native_same_room_gate_open, walk_door_step
  local original_pad, old_selection, old_frame = joypad, sel_item, frame
  local marker, presses, open = 0x02305000, 0, false
  local peer = marker + 0x74
  local before = {}
  local function write(address, value)
    before[#before + 1] = {address, mem[address]}
    mem[address] = value
  end
  local volume = {x = 0, z = 0, x0 = -1, x1 = 1, y0 = -0.5, y1 = 0.5, z0 = -1, z1 = 1,
    cosine = 1, sine = 0, marker = marker}
  local panel = {kind = 1, id = 0, x = 0, fy = 0, z = 0, same_room_door = true, door_volume = volume}
  sel_item = {label = "destination behind the inn door"}
  write(MAPID, 50205)
  write(GIMMICK_PTR, marker)
  write(GIMMICK_COUNT, 2)
  write(0x021D82E4, field)
  write(marker + 4, 2)
  write(marker + 8, 0)
  write(marker + 0x0C, 0)
  write(marker + 0x10, 0)
  write(marker + 0x2E, 0)
  write(peer + 4, 2)
  write(peer + 0x30, 0)
  write(peer + 0x2E, 0x21)
  write(field + 0x36B4, 4)
  write(field + 0x36B8, 1)
  write(field + 0x36BC, marker)
  write(field + 0x36C0, peer)
  local original_components, original_start = nav_scene_components, start_walk
  local part, other_part = 5, 7
  local components, stop_x = {[part] = true, [other_part] = true}, 0
  function nav_scene_components(name)
    assert(name == wall_end.name)
    return components
  end
  function player_pos() return stop_x, standing_offset, 0 end
  function start_walk(ladder, leg)
    original_start(ladder, leg)
    resumed.origin = player_pos()
  end
  function native_same_room_gate_open(_, selected, published)
    return open and selected == panel and not published[part]
  end
  function walk_door_step() return false end
  joypad = {set = function(buttons) assert(buttons.A and next(buttons, "A") == nil) presses = presses + 1 end}
  local function approach()
    walk = {selection = sel_item, item = sel_item, label = sel_item.label, code = "fixture",
      x = 0, z = 0, gy = 0, arrival_height = 0, path = {}, hold_door = true, door_action_volume = volume,
      prerequisite = panel, prerequisite_part = part, start = frame}
  end
  approach()
  assert(navigation_at_goal(walk, wall_end, 0, standing_offset, 0, 0.16))
  assert(verified_inn_door(panel) == marker, "closed door marker must be current")
  assert(selected_inn_door(marker), "native action must name the exact marker")
  tick(false)
  assert(walk and walk.opening_inn_door and presses == 1, spoken[#spoken])
  frame = frame + 1
  mem[marker + 0x2E] = 0x10
  tick(false)
  assert(walk and presses == 1, "wait for the panel to leave collision before replanning")
  components[other_part] = nil
  tick(false)
  assert(walk and not resumed, "retiring an unrelated collider cannot finish this opening")
  local published = components
  components = nil
  frame = frame + 100
  tick(false)
  assert(walk and not resumed, "the original request must survive a field publication gap")
  components, stop_x = published, -0.11
  components[part] = nil
  tick(false)
  assert(not walk and resumed.item == sel_item and resumed.origin == stop_x and presses == 1)
  open, stop_x, components[part] = false, 0, true
  mem[marker + 0x2E], mem[field + 0x36B8] = 1, 2
  approach()
  tick(false)
  assert(walk and presses == 2, "the closed pair should use one A press")
  tick(true)
  assert(not walk and presses == 2)
  mem[peer + 0x2E] = 0x100
  approach()
  tick(false)
  assert(not walk and presses == 2, "an unrelated native panel must not be used")
  panel.locked = true
  mem[field + 0x36B8], mem[marker + 0x2E] = 1, 0
  approach()
  tick(false)
  assert(not walk and presses == 2, "a locked panel must not be opened automatically")
  panel.locked, resumed = nil, nil
  sel_item = panel
  approach()
  walk.inn_door, walk.prerequisite, walk.prerequisite_part = panel, nil, nil
  tick(false)
  assert(walk and walk.opening_inn_door and presses == 3, "selecting the panel must open it directly")
  open, frame, components[part] = true, frame + 1, nil
  tick(false)
  assert(not walk and resumed == nil and spoken[#spoken] == "The door is open.")
  mem[MAPID], mem[marker + 8], mem[marker + 0xC] = 1914, 2048, 2048
  mem[marker + 0x2E], mem[field + 0x36B8] = 0x300, 1
  panel.x, panel.fy = 0.5, 0.5
  volume.x, volume.y0, volume.y1 = 0.5, -0.5, 1.5
  sel_item = {label = "well treasure chest"}
  part, stop_x, components[4], resumed = 4, 0.5, true, nil
  approach()
  walk.x, walk.prerequisite_part = stop_x, part
  tick(false)
  assert(walk and walk.opening_inn_door and presses == 4, "the well uses its exact selected panel")
  mem[marker + 0x2E] = 0x310
  stop_x, frame, components[part] = 0.45, frame + 1, nil
  tick(false)
  assert(not walk and resumed.item == sel_item and resumed.origin == stop_x and presses == 4,
    "the chest must be replanned from the actual opening pose")


  local annex_x, annex_z = -8.5, -22118 / 4096

  local original_nav = nav_for
  local annex_terrain = assert(nav_from_bake(wall_end.name,
    string.pack('<I2I2iii', 0x8004, 2, -38912, 0, -30310)
    .. string.pack('<hhhhhhhhhhhh', 0, 0, 0, 5120, 0, 1024, 5120, 0, 0, 4096, 0, 0)
    .. string.pack('<hhhhhhhhhhhh', 0, 0, 0, 0, 0, 1024, 5120, 0, 1024, 4096, 0, 0), 0))
  function nav_for() return annex_terrain end
  write(MAPID, 4409)
  write(marker + 8, -34816)
  write(marker + 0xC, 0)
  write(marker + 0x10, -22118)
  write(marker + 0x2E, 0x3)
  write(peer + 8, -34816)
  write(peer + 0xC, 0)
  write(peer + 0x10, -22118)
  write(peer + 0x2E, 0x23)
  write(field + 0x36B8, 2)
  panel.x, panel.fy, panel.z = annex_x, 0, annex_z
  volume.x, volume.z = annex_x, annex_z
  volume.x0, volume.x1 = annex_x - 0.75, annex_x + 0.75
  volume.z0, volume.z1 = annex_z - 0.5, annex_z + 0.5
  volume.y0, volume.y1 = -1.5, 1.5
  sel_item, resumed = {label = "original annex exit"}, nil
  part, stop_x, components[20], components[21] = 20, annex_x, true, true
  function player_pos() return stop_x, standing_offset, annex_z end
  function native_same_room_gate_open(_, selected, published)
    assert(selected == panel, "check the selected annex panel after both leaves change")
    return not published[20] and not published[21]
  end
  assert(verified_inn_door(panel) == marker and selected_inn_door(marker))
  mem[field + 0x36B8] = 1
  assert(not selected_inn_door(marker), "the annex requires two live leaves")
  mem[field + 0x36B8], mem[peer + 0x10] = 2, -26214
  assert(not selected_inn_door(marker), "the back marker cannot stand in for the front leaf")
  mem[peer + 0x10] = -22118
  approach()
  walk.x, walk.z = stop_x, annex_z
  tick(false)
  assert(walk and walk.opening_inn_door and not walk.opening_inn_door.part and presses == 5)
  frame, components[20] = frame + 1, nil
  tick(false)
  assert(walk and not resumed and presses == 5, "one open annex leaf cannot release the route")
  frame, stop_x, components[21] = frame + 1, annex_x + 0.08, nil
  tick(false)
  assert(not walk and resumed.item == sel_item and resumed.origin == stop_x and presses == 5,
    "the route resumes the annex exit from the current position after both leaves clear")
  nav_for = original_nav

  -- The high treasury uses separate panels with the same closed flags.
  mem[MAPID], mem[marker + 8], mem[marker + 0xC], mem[marker + 0x10] = 4413, -81920, 16384, -163840
  mem[marker + 0x2E], mem[field + 0x36B8] = 0x423, 1
  panel.x, panel.fy, panel.z = -20, 4, -40
  assert(verified_inn_door(panel) == marker and selected_inn_door(marker))
  mem[marker + 8], panel.x = -10240, -2.5
  assert(verified_inn_door(panel) == marker and selected_inn_door(marker))
  mem[marker + 8], panel.x = 2048, 0.5
  assert(not verified_inn_door(panel), "an unrelated original treasury gate must not be substituted")
  for _, entry in ipairs(before) do mem[entry[1]] = entry[2] end
  player_pos, native_same_room_gate_open, walk_door_step = original_pose, original_open, original_step
  nav_scene_components, start_walk = original_components, original_start
  print("Inn panel opens once and the retained request replans from the actual stopping pose.")
  joypad, sel_item, frame, resumed = original_pad, old_selection, old_frame, nil
end

do
  local wall_only = {nfloors = 0, wb = {}, bb = {}, bounds = {-4, -4, 4, 4}}
  local path, remaining = navigation_path(wall_only, 0, 0, 0, 3, 0, 0, {})
  assert(#path == 0 and remaining == math.huge, 'wall-only geometry planned a walking route')
  path, remaining = plan_path(wall_only, 0, 0, 0, 3, 0, 0, 0.3, true, {})
  assert(#path == 0 and remaining == math.huge, 'a raw land route accepted wall-only geometry')
  path, remaining = plan_path(wall_end, 0, nil, 0, 3, 0, 0, 0.3, true, {})
  assert(#path == 0 and remaining == math.huge, 'a raw land route accepted an unobserved elevation')

  local saved_nav, saved_position = nav_for, player_pos
  function player_pos() return 0, standing_offset, 0 end
  sel_item = {x = 3, z = 0, label = 'marker'}
  local function begin()
    walk = {selection = sel_item, item = sel_item, label = sel_item.label, code = 'fixture',
      x = 3, z = 0, gy = 0, sx = 0, sz = 0, start = frame}
  end
  local previous_inputs = sent
  for _, no_floor in ipairs({false, wall_only}) do
    function nav_for() return no_floor or nil end
    begin()
    tick(false)
    assert(not walk and sent == previous_inputs, 'movement continued without a baked floor')
  end
  nav_for = saved_nav
  begin()
  walk.path, walk.pi = {{1, 0, 0}}, 2
  tick(false)
  assert(not walk and sent == previous_inputs, 'an exhausted route continued with unchecked steering')
  player_pos = saved_position
end

do
  local old_position, old_job = player_pos, navigation_job
  local old_frame, old_selection, utterances = frame, sel_item, #spoken
  local slot, actor = 0x020F35A0, 0x02240000
  local hero, old_ptr = 0x02250000, PLAYER_PTR
  PLAYER_PTR = 0x020F33E0
  mem[PLAYER_PTR], mem[hero + 0x68], mem[actor + 0x68] = hero, 0x1800, 0x1800
  local player_x = 0
  function player_pos() return player_x, standing_offset, 0.5 end
  mem[slot], mem[actor], mem[actor + 2], mem[actor + 0x16A] = actor, 0x20, 42, 8
  mem[actor + 0x44], mem[actor + 0x48], mem[actor + 0x4C] = 4.25 * 4096, 4826, 0.5 * 4096
  sel_item = {x = 4.25, z = 0.5, label = 'test slime', obj = actor, monster = true,
    monster_slot = slot, monster_species = 42, monster_generation = 8}
  walk = {selection = sel_item, item = sel_item, label = sel_item.label, code = 'fixture',
    x = 4.25, z = 0.5, gy = 4826 / 4096, sx = 0, sz = 0.5, start = frame,
    obj = actor, posoff = 0x44, monster = true}
  local requests, input = {}, sent
  function navigation_job(_, _, _, _, target, gx, gz)
    assert(gx == target.x and gz == target.z, 'a monster must use its live pose for the avoidance request')
    assert(navigation_arrival_floor(wall_end, target, 0) == 0, 'the elevated encounter must accept its overlapping floor')
    assert(not navigation_arrival_floor(wall_end, target, 3), 'the encounter must reject a floor outside its span')
    local sample = {target.x, target.z, 0}
    requests[#requests + 1] = sample
    return coroutine.create(function()
      coroutine.yield()
      return {sample}, 0
    end), {}
  end
  tick(false)
  assert(walk and sent == input and requests[1][1] == 4.25)
  mem[actor + 0x44] = 6.5 * 4096
  frame = frame + 1
  tick(false)
  assert(walk and walk.path[1][1] == 4.25 and sent == input + 1,
    'a moved target must keep the earlier checked route available')
  local saved_grounded_step = walk_door_step
  assert(load('local walk_direction_vector = ...\n' .. section('function walk_door_step(', 'function face_near_loot(')))(
    function() return nil, 1, 0, false end)
  player_x = 4.25
  frame = frame + 1
  tick(false)
  assert(walk and walk.chase_tail and sent == input + 2,
    'keep the pad held on safe ground while the monster route is replaced')
  player_x = 4.6
  frame = frame + 1
  tick(false)
  assert(walk and walk.chase_tail and sent == input + 3, 'pursuit must continue beyond the earlier endpoint')
  walk.chase_avoid = {{x0 = 4.7, x1 = 5, z0 = 0.2, z1 = 0.8, y0 = -0.3, y1 = 0.3}}
  frame = frame + 1
  tick(false)
  assert(walk and not walk.path and not walk.chase_tail and sent == input + 3,
    'a local blocker must stop direct pursuit while the replacement route is pending')
  frame = frame + 6
  tick(false)
  assert(walk and requests[2][1] == 6.5)
  mem[actor + 0x16A], mem[actor + 0x44], mem[actor + 0x48], mem[actor + 0x4C] = 9, 0, 0, 0
  frame = frame + 1
  tick(false)
  assert(not walk and sent == input + 3 and #requests == 2)
  walk_door_step = saved_grounded_step
  assert(spoken[#spoken] == 'That destination is no longer available.')
  sel_item.monster_generation = 9
  assert(navigation_item_available(sel_item), 'a newly selected spawn is valid even at the map origin')

  -- These checked F15 segments go around a corner in the Djust Desert bake.
  -- The second waypoint is close in plan view, but a direct line crosses the terrain.
  local djust, old_nav = assert(nav_build('F15A0000')), nav_for
  local foot, player_z = 4.09375, -20.995290
  player_x = 59.028204
  function nav_for() return djust end
  function player_pos() return player_x, foot + standing_offset, player_z end
  local corner = {57.991258, -21.174578, foot}
  local bend = {57.817329, -19.614210, foot}
  local monster_x, monster_z = 59.497086, -19.236697
  assert(line_ok3(djust, player_x, player_z, foot, corner[1], corner[2], .24, {}, foot))
  assert(line_ok3(djust, corner[1], corner[2], foot, bend[1], bend[2], .24, {}, foot))
  assert(line_ok3(djust, bend[1], bend[2], foot, monster_x, monster_z, .24, {}, foot))
  assert(not line_ok3(djust, player_x, player_z, foot, bend[1], bend[2], .24, {}, foot))
  local turn_requests = 0
  function navigation_job(_, _, _, _, target)
    turn_requests = turn_requests + 1
    local route = turn_requests == 1 and {corner, bend} or {bend}
    route[#route + 1] = {target.x, target.z, foot}
    return coroutine.create(function() return route, 0 end), {}
  end
  mem[actor + 0x44], mem[actor + 0x48], mem[actor + 0x4C] =
    math.floor(monster_x * 4096), math.floor((foot + standing_offset) * 4096), math.floor(monster_z * 4096)
  walk = {selection = sel_item, item = sel_item, label = sel_item.label, code = 'fixture',
    x = monster_x, z = monster_z, gy = foot + standing_offset, sx = player_x, sz = player_z, start = frame,
    obj = actor, posoff = 0x44, monster = true}
  tick(false)
  assert(walk and walk.path[walk.pi] == corner, 'pursuit skipped the checked turn and steered into the obstacle')
  mem[actor + 0x44] = math.floor((monster_x + 0.9) * 4096)
  frame = frame + 6
  tick(false)
  assert(walk and walk.path[walk.pi] == corner and turn_requests == 1,
    'a shifted monster displaced the checked approach before the player reached the turn')
  player_x, player_z = corner[1], corner[2]
  frame = frame + 1
  tick(false)
  assert(walk and walk.path[walk.pi] == bend and turn_requests == 2,
    'the chase must update to the live monster once the turn is reached')
  walk, nav_for = nil, old_nav
  mem[actor + 0x6C] = 1
  assert(not navigation_item_available(sel_item), 'the original hidden flag retires the actor')
  for _, address in ipairs({slot,actor,actor + 2,actor + 0x16A,actor + 0x44,actor + 0x48,actor + 0x4C,actor + 0x6C}) do
    mem[address] = nil
  end
  mem[PLAYER_PTR], mem[hero + 0x68], mem[actor + 0x68] = nil, nil, nil
  PLAYER_PTR = old_ptr
  player_pos, navigation_job = old_position, old_job
  frame, sent, sel_item = old_frame, input, old_selection
  while #spoken > utterances do table.remove(spoken) end
end

do
  local volume = {x0 = 3.9, x1 = 4.8, z0 = 0.1, z1 = 1.1, y0 = -0.04, y1 = 0.6}
  local goal = {x = 4.25, z = 0.5, search_height = 0.28, approach_height = 0, route_trigger = volume}
  assert(route_arrives(goal, wall_end, {{4.25, 0.5, 0}}, 0) and goal.arrival_height == 0,
    'a supported terminal inside the native action volume replaces the preferred height')
  assert(not route_arrives(goal, wall_end, {{4.25, 0.5, 0.9}}, 0), 'a higher floor outside the action cannot finish it')
end

do
  local previous_player = player_pos
  function player_pos() return -0.7, standing_offset, 0 end
  mem[row + 0x16], mem[field + 0x36B4], mem[field + 0x36B6], mem[field + 0x36BC] = 1, 2, 0, row
  sel_item = selected_loot
  walk = {selection = sel_item, item = sel_item, label = sel_item.label, code = 'fixture',
    x = 0.85, z = 0, sx = -3, sz = 0, start = frame, search_height = 0, search_item = true}
  route_result, route_left = {}, 2
  tick(false)
  assert(not walk and sent == 0 and spoken[#spoken] == 'Press A to open the treasure chest.',
    'the native action completes a walk before a failed geometric replan can move the player again')
  mem[field + 0x36B4] = 0
  player_pos = previous_player
end


do
  local previous_player, previous_selection, old_ptr = player_pos, sel_item, PLAYER_PTR
  local old_warps, old_count = WARP_PTR, WARP_COUNT
  local old_input, utterances = sent, #spoken
  local warp, hero = 0x02309000, 0x02216000
  PLAYER_PTR, WARP_PTR, WARP_COUNT = 0x020F33E0, 0x020FB474, 0x020FB478
  mem[WARP_PTR], mem[WARP_COUNT] = warp, 2
  mem[MAPID], mem[warp], mem[warp + 0x1C] = 1900, 1, 1914
  mem[PLAYER_PTR] = hero
  local height = -0.427734375
  local x, y, z = 27.86, height + standing_offset, -10.73
  local well = {kind = 1, id = 1914, label = "Well", well_action = warp,
    x = 29.114990234375, z = -11.376953125, x0 = 27.614990234375, x1 = 30.614990234375,
    y0 = -1, y1 = 1, z0 = -12.876953125, z1 = -9.876953125}
  function player_pos() return x, y, z end
  sel_item = well
  route_result, route_left = {}, 2
  local function near_well()
    walk = {selection = well, item = well, label = well.label, code = "fixture",
      x = 27.854990234375, z = -11.136953125, gy = height, search_height = height,
      search_item = true, interaction = true, well = well.id,
      face = {well.x, well.z}, face_msg = "At the well. Press A when the game offers to climb down.",
      sx = 5, sz = 12, start = frame}
  end
  local function choose(kind, record)
    mem[field + 0x36B4], mem[field + 0x36BC] = kind, record
  end
  choose(8, warp)
  near_well()
  mem[hero + 0xB2] = 393
  tick(false)
  assert(walk and sent == old_input and #spoken == utterances,
    "the logged in-range stop should release direction and wait for the well action")
  mem[hero + 0xB2] = 0
  tick(false)
  assert(not walk and sent == old_input and spoken[#spoken] == "At the well. Press A when the game offers to climb down.",
    "the native well action must complete the route before any rejected replan")
  local instructions
  local directions = setmetatable({
    navigation_prerequisite = function() end,
    refresh_route_gate = function() end,
    nav_for = function() error("the confirmed well action should not need a route") end,
    say = function(message) instructions = message end,
  }, {__index = _G})
  assert(load(section('function route_prepare(', 'function route_request('), 'well directions', 't', directions))()
  directions.route_prepare(well, false)
  assert(instructions == "At the well. Press A when the game offers to climb down.")
  choose(8, warp + 0x70)
  near_well()
  tick(false)
  assert(not walk and spoken[#spoken] == "No usable route to Well.")
  choose(4, warp)
  near_well()
  tick(false)
  assert(not walk and spoken[#spoken] == "No usable route to Well.")
  choose(8, warp)
  y = 1.5
  near_well()
  tick(false)
  assert(not walk and spoken[#spoken] == "No usable route to Well.")
  choose(0, 0)
  for _, address in ipairs({MAPID, WARP_PTR, WARP_COUNT, warp, warp + 0x1C, PLAYER_PTR, hero + 0xB2}) do
    mem[address] = nil
  end
  player_pos, sel_item, PLAYER_PTR, WARP_PTR, WARP_COUNT = previous_player, previous_selection, old_ptr, old_warps, old_count
  while #spoken > utterances do table.remove(spoken) end
end

-- Follow the actual arrival loop after a short-range waypoint. The frame
-- fixture owns momentary input and publishes the observed action separately.
do
  local old_player, old_step, old_actor_snapshot = player_pos, walk_door_step, field_actor_action_snapshot
  local old_selection, old_frame, utterances = sel_item, frame, #spoken
  local hero = 0x02216000
  local old_ptr = PLAYER_PTR
  PLAYER_PTR = old_ptr or 0x020F33E0
  local old_hero = mem[PLAYER_PTR]
  local east = math.floor(math.pi / 2 * 4096)
  local x, inputs, clear = 4, 0, true
  mem[PLAYER_PTR] = hero
  function player_pos() return x, standing_offset, 0.5 end
  function walk_door_step(_, dir, _, _, _, volume)
    assert(dir == 2 and not volume)
    if not clear then return false end
    inputs = inputs + 1
    return true
  end
  local function next_frame()
    frame = frame + 1
    tick(false)
  end
  local function begin(target, heading)
    x, inputs, clear = 4, 0, true
    mem[hero + 0x54], mem[hero + 0xB2] = heading, 0
    sel_item = target
    walk = {selection = target, item = target, label = target.label, code = 'fixture',
      x = 4.15, z = 0.5, gy = 0, arrival_height = 0, path = {{4.15, 0.5, 0}},
      sx = 1, sz = 0.5, start = frame - 100, settled = true, face_end = frame - 65,
      face = {target.x, target.z}, face8 = true, face_msg = "In front of " .. target.label .. ". Press A."}
  end

  local bx, by, bz = mem[barrel_actor + 0x24], mem[barrel_actor + 0x28], mem[barrel_actor + 0x2C]
  mem[barrel_actor + 0x24], mem[barrel_actor + 0x28], mem[barrel_actor + 0x2C] = 19968, 0, 2048
  local barrel = {label = 'barrel', x = 4.875, z = 0.5, container = barrel_actor, container_id = 7, fy = 0}
  begin(barrel, east)
  mem[field + 0x36B4], mem[field + 0x36B6], mem[field + 0x36BC] = 5, 0, pot_actor
  next_frame()
  assert(walk and inputs == 1 and #spoken == utterances, 'the neighboring pot cannot finish the barrel approach')
  x, mem[hero + 0xB2] = 4.46, 393
  mem[field + 0x36B6], mem[field + 0x36BC] = 1, barrel_actor
  next_frame()
  assert(walk and inputs == 1 and #spoken == utterances, 'wait for the native step to settle before offering the barrel')
  mem[hero + 0xB2] = 0
  next_frame()
  assert(not walk and spoken[#spoken] == 'Press A to search the barrel.')

  begin(barrel, east)
  mem[field + 0x36B6], mem[field + 0x36BC] = 0, pot_actor
  for _ = 1, 14 do next_frame() end
  assert(not walk and inputs == 4 and spoken[#spoken] == 'Could not reach an interaction position for barrel.',
    'a neighbor that retains A must end the bounded alignment without a false success')

  local shelf = {label = 'bookshelf', x = 4.9, z = 0.5}
  local marker = 0x02218000
  begin(shelf, east)
  walk.face_volume = {x = 4.15, z = 0.5, nx = 1, nz = 0, marker = marker,
    x0 = 3.9, x1 = 4.5, y0 = -0.1, y1 = 0.5, z0 = 0.2, z1 = 0.8}
  mem[field + 0x36B4], mem[field + 0x36BC] = 6, marker + 0x74
  next_frame()
  assert(walk and inputs == 1)
  mem[field + 0x36BC] = marker
  next_frame()
  assert(not walk and spoken[#spoken] == 'In front of bookshelf. Press A.')

  local cx, cy, cz = mem[row], mem[row + 4], mem[row + 8]
  mem[row], mem[row + 4], mem[row + 8] = 19968, 0, 2048
  local chest = {label = 'red treasure chest', x = 4.875, z = 0.5, chest = row, fy = 0}
  begin(chest, east)
  mem[field + 0x36B4], mem[field + 0x36B6], mem[field + 0x36BC], mem[row + 0x16] = 2, 0, row, 1
  mem[hero + 0xB2] = 393
  next_frame()
  assert(walk and inputs == 0)
  mem[hero + 0xB2] = 0
  next_frame()
  assert(not walk and spoken[#spoken] == 'Press A to open the treasure chest.')

  local person = {label = 'clerk', x = 4.9, z = 0.5, obj = 0x02219000, fy = 0}
  begin(person, math.floor(3 * math.pi / 2 * 4096))
  walk.actor_approach = {}
  function field_actor_action_snapshot(object)
    assert(object == person.obj)
    return {{x = person.x, z = person.z, y = standing_offset,
      dx = 0, dy = 0, dz = 0, ordinary = true, radius = -1, areas = {}}}, 1
  end
  mem[field + 0x36B4] = 0
  for i = 1, 16 do
    next_frame()
    if not walk then break end
    mem[hero + 0x54] = math.floor(3 * math.pi / 2 * 4096) - i * 0x324
  end
  assert(not walk and inputs > 1 and spoken[#spoken] == 'In front of clerk. Press A.',
    'an opposite-facing actor approach must keep control until orientation is usable')

  begin(person, 0)
  clear = false
  next_frame()
  assert(not walk and inputs == 0 and spoken[#spoken] == 'Could not reach an interaction position for clerk.',
    'an unsafe correction may not announce that A can talk to the clerk')

  mem[PLAYER_PTR], mem[hero + 0x54], mem[hero + 0xB2] = old_hero, nil, nil
  mem[field + 0x36BC], mem[field + 0x36B6] = row, 0
  mem[barrel_actor + 0x24], mem[barrel_actor + 0x28], mem[barrel_actor + 0x2C] = bx, by, bz
  mem[row], mem[row + 4], mem[row + 8] = cx, cy, cz
  PLAYER_PTR, sel_item, frame = old_ptr, old_selection, old_frame
  player_pos, walk_door_step, field_actor_action_snapshot = old_player, old_step, old_actor_snapshot
  while #spoken > utterances do table.remove(spoken) end
  -- A failed standing search beside loot can still reach its real action
  -- after several input frames. It must not restart the geometry search.
  local old_face, old_job = face_near_loot, navigation_job
  local push, old_dirs, old_axes = walk_push_direction, DIRS, screen_axes
  DIRS = {[3] = {Right = true}}
  function screen_axes() return 0, -1, 1, 0 end
  assert(load(section('do\nlocal function walk_direction_vector(', 'function walk_motion_step(')))()
  walk_push_direction = push
  local pointer = old_ptr or 0x020F33E0
  PLAYER_PTR, mem[pointer], player_pos = pointer, hero, function() return x, standing_offset, 0.5 end
  mem[row], mem[row + 4], mem[row + 8] = 19968, 0, 2048
  mem[row + 0x16] = 1
  local plans = 0
  function navigation_job()
    plans = plans + 1
    return coroutine.create(function() return nil, 2 end), {}
  end
  function walk_door_step(_, dir, _, _, _, _, _, turning, short_step)
    assert(dir == 2 and turning and short_step)
    -- Model the equal-sized native angular steps while the chest blocks
    -- translation. A different chest may be offered while turning.
    inputs = inputs + 1
    mem[hero + 0x54] = mem[hero + 0x54] - 0x324
    if inputs == 11 then mem[field + 0x36BC], mem[field + 0x36B6] = row, 0 end
    return true
  end
  begin(chest, east + 0x25B0)
  walk.path, walk.face_end = nil, nil
  mem[field + 0x36B4], mem[field + 0x36B6], mem[field + 0x36BC] = 2, 1, row + 0x24
  next_frame()
  assert(walk and walk.loot_alignment and inputs == 1 and plans == 1)
  for _ = 1, 10 do
    next_frame()
    assert(walk and plans == 1 and #spoken == utterances)
  end
  next_frame()
  assert(not walk and inputs == 11 and spoken[#spoken] == 'Press A to open the treasure chest.')
  begin(chest, east + 0x25B0)
  walk.path, walk.face_end = nil, nil
  mem[field + 0x36B4] = 0
  next_frame()
  assert(walk and inputs == 1)
  frame = frame + 1
  tick(true)
  assert(not walk and inputs == 1 and spoken[#spoken] == 'Stopped.',
    'an input edge must cancel nearby loot alignment before sending another direction')
  face_near_loot, navigation_job, walk_door_step, DIRS, screen_axes = old_face, old_job, old_step, old_dirs, old_axes
  mem[row], mem[row + 4], mem[row + 8] = cx, cy, cz
  PLAYER_PTR, mem[pointer], mem[hero + 0x54], mem[hero + 0xB2] = old_ptr, old_hero, nil, nil
  mem[field + 0x36B4], mem[field + 0x36B6], mem[field + 0x36BC] = 0, 0, row
  player_pos, sel_item, frame = old_player, old_selection, old_frame
  while #spoken > utterances do table.remove(spoken) end
  print('Short-range chest, barrel, bookshelf and NPC arrivals verified.')
end

do
  local a = string.pack('<hhhhhhhhhhhh', 0, 0, 0, 1024, 0, 1024, 1024, 0, 0, 4096, 0, 0)
  local b = string.pack('<hhhhhhhhhhhh', 0, 0, 0, 0, 0, 1024, 1024, 0, 1024, 4096, 0, 0)
  local function platform(height)
    return string.pack('<I2I2iii', 0x8004, 2, 0, math.floor(height * 4096), 0) .. a .. b
  end
  local stacked = assert(nav_from_bake('T00A0000', platform(0) .. platform(0.9), 0))
  local goal = {x = 2, z = 2, gy = 0.9}
  assert(not route_arrives(goal, stacked, {{2, 2, 0}}, 0), 'the floor below an exact X/Z was accepted')
  assert(not route_arrives(goal, stacked, {{2, 2}}, 0), 'an endpoint without elevation was accepted')
  assert(route_arrives(goal, stacked, {{2, 2, 0.9}}, 0) and math.abs(goal.arrival_height - 0.9) < 0.01)
  goal.gy = 0
  assert(not route_arrives(goal, stacked, {{2, 2, 0.9}}, 0), 'the floor above an exact X/Z was accepted')
  stacked = assert(nav_from_bake('T00A0000', platform(0) .. platform(0.24), 0))
  goal.gy, goal.arrival_height = 0.24, nil
  assert(not route_arrives(goal, stacked, {{2, 2, 0}}, 0), 'the old height tolerance accepted a nearby lower floor')
  assert(route_arrives(goal, stacked, {{2, 2, 0.24}}, 0))
  assert(not navigation_at_goal(goal, stacked, 2, 409 / 4096, 2, 0.3))
  assert(navigation_at_goal(goal, stacked, 2, 0.24 + 409 / 4096, 2, 0.3))
  stacked = assert(nav_from_bake('T00A0000', platform(0) .. platform(0.5), 0))
  local path, remaining = navigation_path(stacked, 1, 0, 1, 2, 2, 0.5, {}, true, true)
  assert(remaining == 0 and math.abs(path[#path][3] - 0.5) <= 0.12,
    'the direct approach chose the floor nearest the player instead of the selected landing')
end

-- Angel Falls exterior, M01M0000.bmbl command 114 at 0x420 (F01).
-- The old target accepted by the directions reader missed the baked slope.
local region = {kind = 0, id = 20001, x = -6.5, z = 18, nx = 0, nz = 1,
  x0 = -8.5, x1 = -4.5, y0 = -2, y1 = 2, z0 = 17, z1 = 19}
local entrance_y = assert(floor_near(village, -6.5, -3, -0.9, 0.1))
local old = {x = -6.5, z = 16.2, gy = -1}
local old_path, old_remaining = plan(village, -6.5, entrance_y, -3, old)
assert(old_remaining == 0 and not route_arrives(old, village, old_path, old_remaining))

local approach = {x = region.x, z = region.z, gy = region.y0 + 1}
navigation_approach(village, region, -6.5, entrance_y, -3, approach)
assert(approach.stage == 'front' and approach.door.nz == -1)
assert(approach.approach_height == approach.gy and math.abs(approach.gy + 1.9) < 0.02)
local exit_path, exit_remaining = plan(village, -6.5, entrance_y, -3, approach)
assert(route_arrives(approach, village, exit_path, exit_remaining))
assert(not route_arrives(approach, village, {{approach.x, approach.z, -1}}, 0))

-- Native Angel Falls traces contained two successful worker searches which
-- the shared final-approach check rejected. Replay the loaded coordinates
-- with the shipped ground and wall triangles, including the F01 landing.
do
  local actor = {obj = 0x02350000, label = 'Villager', x = -5.45, z = 14.33, fy = -1.800048828125}
  local house = {kind = 1, x = 26.8, z = -13.5, nx = 0, nz = 1, facing = true,
    x0 = 26.05, x1 = 27.55, y0 = -1, y1 = 1, z0 = -14.5, z1 = -12.5, wx = 26.8, wz = -14.5}
  assert(load(section('function zone_box(', 'function sign_entry(')))()
  OBJ_COUNT, OBJ_TABLE = 0x02107680, 0x02107600
  function characters() return {actor} end
  local old_pos = player_pos
  local function check(x, y, z, item, hint)
    function player_pos() return x, y, z end
    local approach = {x = item.x, z = item.z, gy = hint, obj = item.obj}
    navigation_approach(village, item, x, y, z, approach)
    assert(approach.gy and clear_at3(village, approach.x, approach.z, approach.gy, 0.24))
    local path, remaining = plan(village, x, y, z, approach)
    assert(route_arrives(approach, village, path, remaining), item.label or 'house')
    local previous = {x, z, y}
    for _, waypoint in ipairs(path) do
      assert(line_ok3(village, previous[1], previous[2], previous[3],
        waypoint[1], waypoint[2], 0.24, {}, waypoint[3]))
      previous = waypoint
    end
    return approach
  end
  local a = check(-6.84, -0.8, -2.78, actor, actor.fy)
  assert(a.approach == 'person' and a.face[1] == actor.x and a.face[2] == actor.z)
  assert(not wall_between3(village, a.x, a.z, actor.x, actor.z, a.gy))
  assert(check(11.54, -1.0, -6.05, house, 0).gy == -0.5)
  local landing_y = assert(floor_near(village, -6.45, 13.55, -1.95, 0.2))
  check(-6.45, landing_y, 13.55, actor, actor.fy)
  check(-6.45, landing_y, 13.55, house, 0)
  player_pos = old_pos
end

-- Replay the real F01 landing and both exits reported in the overworld.
local overworld = assert(nav_build('F01A0000'))
local pass_angle = math.floor(5.497786998748779 * 4096) / 4096
local pass = {kind = 0, id = 5101, x = 88.5, z = -49, nx = math.sin(pass_angle), nz = math.cos(pass_angle),
  sine = math.sin(pass_angle), cosine = math.cos(pass_angle), test_angle = pass_angle,
  x0 = 86, x1 = 91, y0 = -1.5, y1 = 3.5, z0 = -50, z1 = -48}
local hexagon = {kind = 0, id = 7100, x = 51, z = 24.5, nx = 0, nz = 1,
  x0 = 48, x1 = 54, y0 = -2.5, y1 = 2.5, z0 = 24, z1 = 25}
local function check_logged_route(n, start_x, start_y, start_z, item)
  local goal = {x = item.x, z = item.z, gy = item.y0 + 1}
  navigation_approach(n, item, start_x, start_y, start_z, goal)
  local path, remaining, cpu = plan(n, start_x, start_y, start_z, goal)
  set_route_trigger_endpoint(goal, path, remaining)
  assert(goal.approach_height == goal.gy, item.id)
  assert(route_arrives(goal, n, path, remaining, start_x, start_y, start_z), item.id)
  local point = {start_x, start_z, start_y}
  for _, next_point in ipairs(path) do
    assert(line_ok3(n, point[1], point[2], point[3], next_point[1], next_point[2], 0.24, {}, next_point[3]))
    point = next_point
  end
  assert(point[1] == goal.x and point[2] == goal.z)
  local entry = goal.door and goal.door.entry
  if goal.trigger_point then entry = {goal.x, goal.z, goal.gy} end
  if entry then
    assert(box_depth(item, entry[1], entry[2]) > 0.1)
    assert(entry[3] >= item.y0 and entry[3] <= item.y1)
    assert(line_ok3(n, goal.x, goal.z, goal.gy, entry[1], entry[2], 0.24, {}, entry[3]))
    local output = os.getenv("DQ9_NATIVE_APPROACHES")
    if output then
      local f = assert(io.open(output, "a"))
      f:write(string.format("%s %f %f %f %f %f %f %f %f %f %f %f %f %f\n",
        n.name, goal.x, goal.gy, goal.z, entry[1], entry[3], entry[2],
        (item.x0 + item.x1) / 2, (item.y0 + item.y1) / 2, (item.z0 + item.z1) / 2,
        item.x1 - item.x0, item.y1 - item.y0, item.z1 - item.z0, item.test_angle or 0))
      f:close()
    end
  end
  print(string.format('Walk to exit %d from %.2f %.2f: %d waypoints, %.0f ms offline.', item.id, start_x, start_z, #path, cpu * 1000))
  return goal
end
assert(check_logged_route(overworld, -67.53, 0.20, -11.01, pass).door.entry)
assert(check_logged_route(overworld, -65.8, 0.20, -8.56, pass).door.entry)
check_logged_route(overworld, -65.8, 0.20, -8.56, hexagon)

local function legacy_fixture_map(name)
  -- These direct fixtures cover the fallback geometry. Published component
  -- layouts use their real scene snapshots in the native route replays.
  local catalog = nav_load_index()
  local original = assert(catalog[name])
  if original.variant then catalog[name] = assert(original.fallback) end
  local nav = assert(nav_build(name))
  catalog[name] = original
  return nav
end

-- M01M0000's later inn volume is deeper than it is wide. Its opening
-- still faces the exterior along Z, as the inn's return landing shows.
do
  local inn = {kind = 1, id = 1102, x = -19.5, z = -13, nx = 1, nz = 0,
    x0 = -20.1, x1 = -18.9, y0 = -1, y1 = 1, z0 = -14, z1 = -12}
  local goal = check_logged_route(village, -6.45, -1.9, 13.55, inn)
  assert(goal.door.entry and goal.door.nz == 1 and goal.gy == -0.25)
  inn.z, inn.z0, inn.z1, inn.nx, inn.nz = -14, -14.5, -13.5, 0, 1
  local opening = check_logged_route(village, -6.45, -1.9, 13.55, inn)
  assert(opening.door.entry and opening.door.nz == 1 and opening.gy == -0.25)
  local inside = legacy_fixture_map('M01A0200')
  local out = {kind = 0, id = 1100, x = 0.475, z = 8.001, nx = 0, nz = 1,
    x0 = -0.775, x1 = 1.725, y0 = -0.334, y1 = 1.166, z0 = 7.251, z1 = 8.751}
  local arrival = assert(floor_near(inside, 0.4, 6.1, 0.16, 0.55))
  assert(check_logged_route(inside, 0.4, arrival, 6.1, out).door.entry)
end

local function compact_exit(n, start, id, x, y, z, width, height, depth)
  local item = {kind = 0, id = id, x = x, z = z, x0 = x - width / 2, x1 = x + width / 2,
    y0 = y - height / 2, y1 = y + height / 2, z0 = z - depth / 2, z1 = z + depth / 2}
  local goal = check_logged_route(n, start[1], start[2], start[3], item)
  assert(goal.trigger_point == item and (goal.x ~= x or goal.z ~= z))
  if goal.route_trigger then
    local path, remaining = navigation_path(n, start[1], start[2], start[3],
      goal.x, goal.z, goal.gy, avoid_list(item.x, item.z, start[1], start[3], id), nil, nil, goal.route_trigger)
    assert(remaining == 0)
    set_route_trigger_endpoint(goal, path, remaining)
  end
  assert(inside_route_trigger(item, goal.x, goal.gy, goal.z))
  assert(not inside_route_trigger(item, goal.x, item.y1 + 0.05, goal.z))
end
compact_exit(legacy_fixture_map('C01A1800'), {0, 0.10, 0.72}, 114, 0, 0, 2.556, 1.5, 1.5, 1.5)
compact_exit(legacy_fixture_map('D01A0100'), {0, 1.26, 28.75}, 7100, 0.058, 1.908, 33.069, 4, 5, 4)
compact_exit(legacy_fixture_map('X04A2100'), {0, 0.10, -7.0}, 4420, 0, 0, -4.5, 1.8, 1.5, 1.5)

do
  local nave = legacy_fixture_map('D01A0100')
  local statue = {obj = 0x02350000, thing = true, rot = 0, label = 'statue',
    x = -20.96, z = -19.13, fy = 1.26}
  local old_zone, old_pos, old_sign = zone_from_table, player_pos, sign_entry
  function zone_from_table() return -22.42, -20.48, -19.52, -17.38 end
  function sign_entry() return nil end
  local y = assert(floor_near(nave, 0, 28.75, 1.26, 0.45))
  function player_pos() return 0, y, 28.75 end
  local target = {x = statue.x, z = statue.z, gy = statue.fy}
  navigation_approach(nave, statue, 0, y, 28.75, target)
  assert(target.approach == 'front' and target.search_height == target.gy)
  assert(target.sign_box and target.x > -22.32 and target.x < -19.62
    and target.z > -20.38 and target.z < -17.48)
  assert(target.face[1] == statue.x and target.face[2] == statue.z)
  local path, rem = plan(nave, 0, y, 28.75, target)
  assert(route_arrives(target, nave, path, rem, 0, y, 28.75))
  print(string.format('Hexagon statue approach %.3f %.3f %.3f with %d waypoints.', target.x, target.gy, target.z, #path))
  zone_from_table, player_pos, sign_entry = old_zone, old_pos, old_sign
end

do
  -- A story trigger remains a route destination on its real floor and only
  -- during its native progress interval. Existing seen-event keys still work.
  assert(load(section('EVENT_SPOTS = {', 'map_code_frame,')))()
  events_done_load = {['5101:337:-1:18'] = true}
  local progress_map, chapter, step = 5101, 2, 2
  local old_u16, old_u8 = u16, u8
  function u16() return progress_map end
  function u8(address) return address == STORY_PROGRESS and chapter or step end
  local events = assert(load(section('EVENT_LABELS = {', 'local function watch_events()') .. '\nreturn event_spots'))()
  local spots = events()
  assert(#spots == 3)
  local event = spots[1]
  assert(event.key == '5101:337:-1:18' and event.label:find('already seen', 1, true))
  -- The installed room overlay needs a live component board, exercised by
  -- the original-engine story replay. This fixture checks event selection.
  local pass_map = legacy_fixture_map('S01A0100')
  local point = {x = event.x, z = event.z}
  navigation_approach(pass_map, event, -13.2, 0.16, 29.17, point)
  assert(point.trigger_point == event and inside_route_trigger(event, point.x, point.gy, point.z))
  assert(not inside_route_trigger(event, point.x, point.gy + 5, point.z))
  step = 3
  assert(#events() == 0)
  u16, u8 = old_u16, old_u8
end

do
  local room = 7808
  local flags = {}
  local far_wing = {kind = 0, id = 7807}
  local env = setmetatable({MAPID = 1, u16 = function() return room end, u32 = function() return 0 end,
    u8 = function(address) return address == 0x02108844 and 19 or 2 end,
    story_now = function() return 1902 end, door_cond = function(flag) return flags[flag] end,
    events_done_load = {}, doors = function() return {far_wing} end,
    EVENT_SPOTS = {
      [7804] = {{19, 2, 19, 99, 0, 0, 2, 2, 10, 0, 2, nil, 340, true, 174}},
      [7808] = {{19, 2, 19, 99, 0, 0, 2, 2, 10, 0, 2, nil, nil, true, 340, true}},
      [7809] = {{19, 2, 19, 99, 0, 0, 2, 2, 10, 0, 2, nil, 178, true, 340}},
    }}, {__index = _G})
  local spots = assert(load(section('EVENT_LABELS = {', 'local function watch_events()')
    .. '\nreturn event_spots', 'quest regions', 't', env))()
  local available = assert(load(section('function navigation_item_available(', 'function current_loot_action(')
    .. '\nreturn navigation_item_available', 'quest availability', 't', env))()
  local gate = assert(load('local active_nav = ...\n' .. section('function navigation_prerequisite(', 'function nav_variant_pending(')
    .. '\nreturn navigation_prerequisite', 'quest prerequisite', 't', env))({ready = true, name = 'D08A0800', scene = {enabled = {}}})
  room = 5702
  env.story_now = function() return 1406 end
  env.u8 = function(address) return address == 0x02108844 and 14 or 6 end
  env.EVENT_SPOTS[5702] = {
    {14, 6, 14, 6, 0, 0, 2, 2, 28, 0, 2},
    {14, 6, 14, 6, 2, 0, 4, 2, 331, 0, 2},
  }
  assert(#spots() == 0, 'The watchtower flags are inactive before the generator is switched off')
  flags[305] = true
  local tower = spots()
  assert(#tower == 2 and available(tower[1]) and available(tower[2]))
  flags[0x40002] = true
  assert(#spots() == 0 and not available(tower[1]) and not available(tower[2]))
  flags[0x40002], flags[305] = false, false
  assert(not available(tower[1]) and not available(tower[2]))
  room = 5701
  env.story_now = function() return 1405 end
  env.u8 = function(address) return address == 0x02108844 and 14 or 5 end
  env.EVENT_SPOTS[5701] = {{14, 4, 14, 5, 0, 0, 2, 2, 314, 0, 2}}
  local prison = assert(spots()[1])
  assert(prison.prison_transfer and prison.event_id == 314 and prison.id == 5707)
  assert(prison.kind == 0 and prison.leads_off and available(prison))
  room = 7808
  env.story_now = function() return 1902 end
  env.u8 = function(address) return address == 0x02108844 and 19 or 2 end
  local entrance = assert(spots()[1])
  assert(entrance.leads_off and available(entrance))
  local hint, next_exit = gate(entrance)
  assert(hint and next_exit == far_wing)
  flags[340] = true
  assert(available(entrance) and not gate(entrance))
  room = 5500
  local cliff_step = 3
  env.story_now = function() return 700 + cliff_step end
  env.u8 = function(address) return address == 0x02108844 and 7 or cliff_step end
  assert(#spots() == 0, "The cliff introduction is hidden before the story reaches it")
  cliff_step = 4
  local cliff_intro = assert(spots()[1], "The active Cliff introduction needs a route destination")
  assert(env.EVENT_LABELS["5500:0"] == "Lleviathan introduction" and cliff_intro.event_id == 0)
  assert(cliff_intro.self_tracked and available(cliff_intro))
  flags[0x40001] = true
  assert(#spots() == 0 and not available(cliff_intro), "The native cliff flag must retire the route")
  flags[0x40001] = false
  cliff_step = 5
  assert(#spots() == 0 and not available(cliff_intro))
  room, cliff_step = 1500, 1
  env.EVENT_SPOTS[1500] = {{7, 1, 7, 1, 9.58, 17.38, 12.37, 18.58, 342, -1.75, 4.14}}
  local field_clock = 1
  env.u32 = function(address) return address == env.FIELD_CLOCK and field_clock or 0 end
  assert(#spots() == 0, "The first town departure requires Jona's conversation")
  flags[0x40000] = true
  local departure = assert(spots()[1])
  assert(departure.event_id == 342 and departure.self_tracked and available(departure))
  field_clock = 0
  assert(#spots() == 0 and not available(departure), "The town departure requires daylight")
  field_clock, cliff_step = 1, 2
  assert(#spots() == 0 and not available(departure))
  flags[0x40000] = false
  room, cliff_step = 1505, 3
  local mayor = assert(spots()[1], "The Mayor’s original meeting region is a story destination")
  assert(env.EVENT_LABELS["1505:0"] == "meeting with the Mayor" and available(mayor))
  cliff_step = 4
  assert(#spots() == 0 and not available(mayor))
  env.story_now = function() return 1902 end
  env.u8 = function(address) return address == 0x02108844 and 19 or 2 end
  room = 7809
  local scene = assert(spots()[1])
  assert(available(scene))
  flags[178] = true
  assert(#spots() == 0 and not available(scene))
  room = 7804
  flags[340], flags[174] = false, false
  assert(#spots() == 0)
  flags[174] = true
  scene = assert(spots()[1])
  assert(available(scene))
  flags[340] = true
  assert(#spots() == 0 and not available(scene))
end

do
  local erinn_actor = {action_obj = 0x02305000}
  local decoy = {action_obj = 0x02305100}
  local lobby_exit = {kind = 0, id = 50201}
  local active = {ready = true, name = "R01A0100", scene = {enabled = {[10] = true}}}
  local env = setmetatable({
    u32 = function(address) return address + 0x1000 end,
    u8 = function(address) return address == 0x0230600C and 208 or 211 end,
    inram = function(address, size) return address >= 0x02306000 and address + size <= 0x02306200 end,
    characters = function() return {decoy, erinn_actor} end,
    doors = function() return {{kind = 1, id = 50201}, lobby_exit} end,
  }, {__index = _G})
  local prerequisite = assert(load('local active_nav = ...\n' .. section('function navigation_prerequisite(',
    'function nav_variant_pending(') .. '\nreturn navigation_prerequisite', 'inn rank guidance', 't', env))(active)
  local stairs = {kind = 0, id = 50103}
  local hint, next_action = prerequisite(stairs)
  assert(hint:find("seven", 1, true) and next_action == erinn_actor)
  active.scene.enabled[10] = nil
  assert(not prerequisite(stairs), "an unlocked guest hall keeps its direct route")
  active.name, active.scene.enabled[21] = "R02A0300", true
  stairs.id = 50205
  hint, next_action = prerequisite(stairs)
  assert(hint:find("nineteen", 1, true) and next_action == lobby_exit)
  active.scene.enabled[21] = nil
  assert(not prerequisite(stairs), "an unlocked suite keeps its direct route")
end

local erinn = legacy_fixture_map('M01A1000')
local downstairs = {kind = 0, id = 1107, x = 2.349, z = 5.73, nx = 1, nz = 0,
  x0 = 1.849, x1 = 2.849, y0 = -0.758, y1 = 0.742, z0 = 4.73, z1 = 6.73}
assert(check_logged_route(erinn, -0.52, 0.16, 2.97, downstairs).door.entry)
assert(check_logged_route(erinn, -0.68, 0.16, 3.65, downstairs).door.entry)
local nearby = {x = -1.8, z = 2.53, gy = 0.057861328125}
local short_path, short_remaining = plan(erinn, -0.52, 0.16, 2.97, nearby)
assert(route_arrives(nearby, erinn, short_path, short_remaining, -0.52, 0.16, 2.97))
assert(short_path[#short_path][1] == nearby.x and short_path[#short_path][2] == nearby.z)
local closed = {kind = 1, gdoor = true, x = 0, z = 2.29, fy = 0}
local across = {x = closed.x, z = closed.z, gy = closed.fy}
navigation_approach(erinn, closed, -0.81, 0.16, 2.97, across)
assert(across.door and clear_at3(erinn, across.x, across.z, across.gy, 0.24))
local door_path, door_remaining = plan(erinn, -0.81, 0.16, 2.97, across)
assert(route_arrives(across, erinn, door_path, door_remaining, -0.81, 0.16, 2.97))
do
  local old_avoid, old_town, old_doors, old_things = avoid_list, town_doors, doors, things_in_way
  local original_pos, old_lock = player_pos, gdoor_locked
  closed.id, closed.locked, closed.label = 1110, true, 'the locked door'
  function town_doors() return {closed} end
  function doors() return {} end
  function things_in_way() return {} end
  function gdoor_locked(d) return d.locked end
  function player_pos() return -0.81, 0.16, 2.97 end
  assert(load(section('function append_chest_obstacles(', 'function things_in_way(')))()
  local to_door = {x = closed.x, z = closed.z, gy = closed.fy, doorlike = true}
  navigation_approach(erinn, closed, -0.81, 0.16, 2.97, to_door)
  local blocked = avoid_list(closed.x, closed.z, -0.81, 2.97)
  assert(to_door.hold_door and not to_door.stage and not to_door.doorlike and not to_door.door)
  assert(in_avoid(blocked, closed.x, closed.z, closed.fy, 0))
  assert(not in_avoid(blocked, to_door.x, to_door.z, to_door.gy, 0))
  local path, rem = plan(erinn, -0.81, 0.16, 2.97, to_door, blocked)
  assert(route_arrives(to_door, erinn, path, rem, -0.81, 0.16, 2.97))
  local original_nav = nav_for
  function nav_for() return erinn end
  function player_pos() return to_door.x, to_door.gy + 409 / 4096, to_door.z end
  local previous_sent = sent
  sel_item = closed
  walk = {selection = closed, item = closed, label = closed.label, code = here_code(),
    x = to_door.x, z = to_door.z, hold_door = true, approach_height = to_door.gy, path = path, pi = #path}
  tick(false)
  assert(not walk and sent == previous_sent and spoken[#spoken] == 'In front of the locked door.')
  closed.locked = false
  assert(#avoid_list(closed.x, closed.z, -0.81, 2.97) == 0)
  avoid_list, town_doors, doors, things_in_way = old_avoid, old_town, old_doors, old_things
  gdoor_locked, player_pos, nav_for = old_lock, original_pos, original_nav
end
do
  local old_avoid, old_things = avoid_list, things_in_way
  local old_town, old_doors, old_lock = town_doors, doors, gdoor_locked
  local old_player, old_items, old_people = player_pos, map_items, characters
  local x = 0.35
  local volume = {x0 = -0.2, x1 = 0.2, z0 = -0.6, z1 = 0.6, y0 = -0.7, y1 = 0.8}
  local portal = {id = 50306, x = 0, z = 0, fy = 0, label = 'VIP room', door_volume = volume}
  function town_doors() return {portal} end
  function doors() return {} end
  function gdoor_locked() return false end
  function map_items() return {} end
  function characters() return {} end
  function player_pos() return x, 0.16, 0 end
  assert(load(section('function append_chest_obstacles(', '-- Where you can walk from where you stand')))()
  local avoid = avoid_list(4, 0, x, 0)
  assert(#avoid == 1 and not avoid[1].tdoor and not in_avoid(avoid, x, 0, 0.16, 0.06),
    'a synthetic square must not trap the player beside a known door')
  assert(in_avoid(avoid, 0, 0, 0.16, 0.06), 'the real doorway must still block accidental entry')
  x = 0
  assert(#avoid_list(4, 0, x, 0) == 0, 'a route can depart an overlapping native landing')
  x = 2
  local distant = avoid_list(4, 0, x, 0)
  assert(#distant == 1 and distant[1] == volume and not in_avoid(distant, 0.9, 0, 0.16, 0.24),
    'the distant native door must preserve its walkable side lane')
  portal.door_volume = nil
  assert(avoid_list(4, 0, x, 0)[1].tdoor, 'legacy exits still use their approach bounds')
  avoid_list, things_in_way = old_avoid, old_things
  town_doors, doors, gdoor_locked = old_town, old_doors, old_lock
  player_pos, map_items, characters = old_player, old_items, old_people
end
-- The authored Mountain Pass progression zone is terrain you can walk on.
local pass_map = legacy_fixture_map('S01A0100')
local pass_start = assert(floor_near(pass_map, -13.2, 29.17, 0.16, 0.2))
local pass_goal = {x = -10, z = 9, gy = assert(floor_near(pass_map, -10, 9, 0.16, 0.2))}
local pass_path, pass_rem = plan(pass_map, -13.2, pass_start, 29.17, pass_goal)
assert(#pass_path == 1 and route_arrives(pass_goal, pass_map, pass_path, pass_rem))
-- The direct route crosses trigger 337 between z=10.27 and z=18.86.
local t = (16 - 29.17) / (9 - 29.17)
local crossing_x = -13.2 + (-10 + 13.2) * t
assert(t > 0 and t < 1 and crossing_x > -13.89 and crossing_x < -0.31)
local later = {x = 10.13, z = -42.58, gy = 0.16015625}
local later_path, later_left = plan(pass_map, 6.12, 0.26, -29.16, later)
assert(route_arrives(later, pass_map, later_path, later_left, 6.12, 0.26, -29.16))

local chosen = {x = 12, z = 0, label = 'Angel Falls exit', kind = 0}
local function choose()
  sel_item = chosen
  walk = {selection = chosen, item = chosen, label = chosen.label, code = 'fixture',
    x = chosen.x, z = chosen.z, sx = 0, sz = 0, start = frame}
end
last_dialogue_frame = -1000
do
  local previous_player = player_pos
  local x, y = 3.8, 0.1
  function player_pos() return x, y, 0.5 end
  choose()
  walk.x, walk.z, walk.gy, walk.label = 4.25, 0.5, 0, 'walkway'
  route_result, route_left = {}, 7
  tick(false)
  assert(not walk and spoken[#spoken] == 'No usable route to walkway.',
    'near a goal on an unverified route is not arrival')

  choose()
  local volume = {x = 4.25, z = 0.5, x0 = 4.2, x1 = 4.4, y0 = -0.05, y1 = 0.45, z0 = 0.3, z1 = 0.7}
  walk.x, walk.z, walk.gy, walk.label = 4.25, 0.5, 0, 'walkway'
  walk.path, walk.pi, walk.arrival_height = {{4.25, 0.5, 0}}, 1, 0
  walk.trigger_point, walk.route_trigger = volume, volume
  walk.wbest, walk.wprog = 1e9, frame
  x, y = 4.25, 0.4
  tick(false)
  assert(walk, 'matching X/Z and a tall volume do not prove arrival on the correct floor')
  x, y = 4.17, 0.1
  tick(false)
  assert(walk, 'a point outside the activation volume is not the destination')
  x = 4.25
  tick(false)
  assert(not walk and spoken[#spoken] == 'Arrived at walkway.')
  player_pos, sent = previous_player, 0
end
route_result, route_left = {{2, 0, 0}}, 10
choose()
tick(false)
assert(sent == 0 and not walk and sel_item == chosen and spoken[#spoken] == 'No usable route to Angel Falls exit.')

do
  local previous_room, previous_pos = here_code, player_pos
  local room, height, x = 'fixture', standing_offset, 4.25
  function here_code() return room end
  function player_pos() return x, height, 0.5 end
  local doorway = {kind=0,id=4202,label='Abbey basement stairs',x=4.25,z=0.5,
    x0=4.0,x1=4.5,y0=-0.05,y1=0.45,z0=0.25,z1=0.75}
  local function enter()
    frame = frame + 1
    sel_item = doorway
    walk = {selection=doorway,item=doorway,label=doorway.label,code='fixture',
      x=doorway.x,z=doorway.z,sx=3.75,sz=0.5,start=frame-5,exit=true,origin_map=4201,
      exit_input=frame-1}
    route_result, route_left = {}, 7
  end
  local before, input = #spoken, sent
  enter()
  tick(false)
  assert(walk and #spoken == before and sent == input,
    'a failed replanning frame inside the native exit must leave the pending transfer quiet')
  for _ = 1, 9 do
    frame = frame + 1
    x = x + 0.04
    tick(false)
    assert(walk and #spoken == before and sent == input, 'a transfer still moving on the old field must stay quiet')
  end
  room = 'basement'
  frame = frame + 1
  tick(false)
  assert(not walk and #spoken == before and sent == input,
    'the confirmed room change must discard the obsolete failure')

  room, x = 'fixture', 4.25
  enter()
  tick(false)
  for _ = 1, 7 do
    frame = frame + 1
    tick(false)
    assert(walk and #spoken == before, 'a still-pending exit reported too early')
  end
  frame = frame + 1
  tick(false)
  assert(not walk and #spoken == before+1 and spoken[#spoken] == 'No usable route to Abbey basement stairs.',
    'the unchanged ready field still reports a real failure')

  height = 0.75
  enter()
  tick(false)
  assert(not walk and #spoken == before+2 and sent == input,
    'a different elevation must report the failure without deferring it')
  here_code, player_pos = previous_room, previous_pos
end
local check_line = line_ok3
chosen.gy = 0
local check_floor = floor_near
function floor_near() return 0 end
function line_ok3(n, x, _, _, goal)
  assert(n == wall_end and x == 11 and goal == chosen.x)
  return false
end
route_result, route_left = {{3, 0, 0}, {11, 0, 0}}, 1
choose()
tick(false)
assert(sent == 0 and not walk and sel_item == chosen)
line_ok3 = check_line
floor_near = check_floor

route_result, route_left = {{3, 0, 0}, {12, 0, 0}}, 0
choose()
tick(false)
assert(sent == 1 and walk and sel_item == chosen)
local ev = 2
function access_route_event_stamp() return ev end
walk.event = ev
ev = ev + 1
tick(false)
assert(not walk and sent == 1, 'an event invalidates planned movement immediately')
access_route_event_stamp = nil
choose()
tick(false)
PAGE_START, PAGE_END = 0x02115348, 0x0211534C
walk.page_start, walk.page_end, walk.message = 0x02000100, 0x02000105, msg_serial
mem[PAGE_START], mem[PAGE_END] = walk.page_start, walk.page_end
assert(not walk_event_started(walk), 'unchanged text left in memory is not a new event')
mem[PAGE_END] = mem[PAGE_END] + 1
tick(false)
assert(not walk, 'new visible text stops movement even before speech')
choose()
tick(false)
fighting = true
tick(true)
assert(not walk and walk_resume and walk_resume.it == chosen and sel_item == chosen)
walk_resume_step(false)
assert(not resumed)
fighting, popup = false, 'The battle is won!'
walk_resume_step(false)
assert(not resumed and walk_resume)
popup = nil
walk_resume_step(true)
assert(not resumed and walk_resume)
walk_resume_step(false)
assert(resumed.item == chosen and not walk_resume and sel_item == chosen)

do
  local before_start, before_queue = start_walk, queue
  local leg = {label = "stairs to Interior 1-A"}
  local trip = {goal = chosen, legs = {leg}, stage = 1}
  function start_walk(_, destination)
    assert(destination == leg and ROOM_WALK == trip and sel_item == chosen)
    WALK_PREPARE = {}
  end
  walk_resume = {it = chosen, code = here_code(), grotto = DQ9_GROTTO.current, room = trip, leg = leg}
  popup = "The battle is won!"
  toggle_autowalk(false)
  assert(walk_resume and not WALK_PREPARE, "J during results must leave the trip paused")
  popup = nil
  toggle_autowalk(true)
  assert(walk_resume and not WALK_PREPARE, "native input retains control on the same frame")
  toggle_autowalk(false)
  assert(not walk_resume and WALK_PREPARE.resume_goal == chosen and ROOM_WALK == trip)

  local announced = {}
  function queue(line) announced[#announced + 1] = line end
  local announce = assert(load("return function(it, walk, room_leg)\n"
    .. section("-- The selected request owns the start announcement.", "-- Ladders on the way.")))()
  announce(leg, {}, true)
  assert(#announced == 1 and announced[1] == "Resuming autowalk to " .. chosen.label .. ".")
  WALK_PREPARE.resume_goal = nil
  announce(leg, {}, true)
  assert(#announced == 1, "continuing another leg must stay quiet")
  toggle_autowalk(false)
  assert(not WALK_PREPARE and spoken[#spoken] == "Stopped.")
  ROOM_WALK, start_walk, queue = nil, before_start, before_queue
end

assert(load(section('DIRS = {', 'local function dir_toward(')
  .. section('function exit_push(', '-- A long walk cut short by a monster')
  .. section('function enters_other_warp(', 'function item_interaction_near(')))()
local other_exit = {id = 102, x = 0.5, z = 0, x0 = 0.35, x1 = 0.65, z0 = -0.2, z1 = 0.2, y0 = -0.2, y1 = 0.2}
local function try_final_step(target, supported, measured)
  local sent = 0
  joypad = {set = function(buttons) assert(buttons.Right) sent = sent + 1 end}
  function doors() return {other_exit} end
  function dir_toward() return 2 end
  function screen_axes() return 0, 1, 1, 0 end
  local floor = floor_near
  function floor_near() return supported and 0 or nil end
  walk = {item = target, x = target.x, z = target.z, label = 'door',
    measured_portal = measured, route_trigger = {x0 = -1, x1 = 1, z0 = -1, z1 = 1, y0 = -0.3, y1 = 0.3},
    pushing = {dir = 2, start = frame}}
  exit_push(walk, 0, 0, 0, {nfloors = 1})
  floor_near = floor
  return sent
end
assert(try_final_step({id = 101, x = 2, z = 0}, true, true) == 0)
assert(not walk and spoken[#spoken] == 'Another entrance blocks this route.')
assert(try_final_step(other_exit, true, true) == 1)
assert(try_final_step(other_exit, false, true) == 0, 'the door moved the player without supporting terrain')
assert(try_final_step(other_exit, true, false) == 0, 'an ordinary exit fired the older direct movement')
do
  local floor, clear = floor_near, line_ok3
  local next_height, line_clear, sent = nil, false, 0
  joypad = {set = function(buttons) assert(buttons.Right) sent = sent + 1 end}
  function doors() return {} end
  function floor_near(_, x) if x == 0 then return 0 end return next_height end
  function line_ok3() return line_clear end
  local terrain = {nfloors = 1}
  assert(not walk_door_step(terrain, 2, 0, 0.1, 0) and sent == 0, 'a door pulled the player off a supported floor')
  next_height = 0
  assert(not walk_door_step(terrain, 2, 0, 0.1, 0) and sent == 0, 'a door accepted a blocked step')
  line_clear = true
  assert(walk_door_step(terrain, 2, 0, 0.1, 0) and sent == 1)
  local volume = {x0 = -1, x1 = 1, y0 = 3, y1 = 4, z0 = -1, z1 = 1}
  next_height, line_clear = nil, false
  assert(not walk_door_step(terrain, 2, 0, 0.1, 0, volume) and sent == 1, 'an upper door took input on the lower floor')
  volume.y0, volume.y1 = 0, 1
  assert(walk_door_step(terrain, 2, 0, 0.1, 0, volume) and sent == 2, 'the game could not take over the verified door action')
  floor_near, line_ok3 = floor, clear
  function doors() return {other_exit} end
end
local angled = {
  id = 103, x = 0, z = 0, x0 = -2, x1 = 2, z0 = -0.4, z1 = 0.4, y0 = -1, y1 = 1,
  sine = math.sin(math.pi / 4), cosine = math.cos(math.pi / 4),
}
assert(enters_other_warp(angled, 1.2, 0, -0.5, 1.2, -1.2))
assert(not enters_other_warp(angled, 1.2, 0, 0.8, 1.2, 0))
assert(not enters_other_warp(angled, 1.2, 0, -0.5, 1.2, -1.2, angled))

local stuck = {}
assert(not walk_replan_blocked(stuck, 0, 0, 0))
assert(not walk_replan_blocked(stuck, 0.35, 0, 0))
assert(walk_replan_blocked(stuck, -0.1, 0, 0))
assert(not walk_replan_blocked(stuck, 0, 2, 0))
assert(not walk_replan_blocked(stuck, 2, 2, 0))

local attempts = 0
assert(furthest_smoothing_point(1, 41, function(i)
  attempts = attempts + 1
  return i <= 12
end) == 12)
assert(attempts <= 7)

-- Close, offset ladder markers must follow the same pairs the game publishes.
do
  local memory = {}
  local array, player = 0x02300000, 0x02330000
  PLAYER_PTR = 0x020F33E0
  function u32(at) return memory[at] or 0 end
  function u16(at) return u32(at) & 0xFFFF end
  function u8(at) return u32(at) & 0xFF end
  s32 = u32
  function inram(at, size) return at >= 0x02000000 and at + size <= 0x02400000 end
  assert(load(section('GIMMICK_PTR, GIMMICK_COUNT =', '-- the height of a door')
    .. section('function inn_lift_role(', 'function door_gimmick_near(')
    .. section('DQ9_REALM_VINE = {}', 'local function prepare_walk(')
    .. section('function navigation_ladder(', '-- The way to press to face something square on')
    .. section('local function walk_plan_complete(', 'local function walk_step(')
    .. '\nverify_ladder_arrival = walk_plan_complete'))()
  local function put(index, id, peer, flags, x, y, z, destination)
    local g = array + index * 0x74
    memory[g + 4] = 9
    memory[g + 8], memory[g + 0x0C], memory[g + 0x10] = x*4096, y*4096, z*4096
    memory[g + 0x14], memory[g + 0x18], memory[g + 0x1C] = 4096, 4096, 4096
    memory[g + 0x2C], memory[g + 0x2E], memory[g + 0x31], memory[g + 0x32] = id, peer, flags, destination
    return g
  end
  memory[GIMMICK_PTR], memory[GIMMICK_COUNT], memory[PLAYER_PTR] = array, 4, player
  local bottom = put(0, 1, 2, 0, 0, 0, 0)
  local top = put(1, 2, 1, 3, 0, 3, 1.25, 7703)
  local ordinary_bottom = put(2, 3, 4, 0, 0, 0, 0.5)
  local ordinary_top = put(3, 4, 3, 1, 0, 3, 0.5)
  assert(#ladder_list() == 2)
  function player_pos() return 0, 0, -2 end
  function on_ladder() return nil end
  function nav_for() return {} end
  function here_code() return 'D07M0200' end
  function place_key() return here_code() end
  local it = {gkind = 9, gimmick = top, ladder_destination = 7703, label = 'ladder up'}
  local leg = assert(navigation_ladder(it))
  assert(leg.up and leg.entry.pointer == bottom and leg.terminal.pointer == top)
  assert(ladder_walk(it))
  assert(walk.x == 0 and walk.z == 0 and walk.trigger_point == walk.route_trigger)
  assert(not ladder_step(0, 3, 1.25)) -- neither the terminal nor the neighbouring floor
  assert(not verify_ladder_arrival(walk, {}, {{0, 1.25, 3}}, 0))
  assert(not verify_ladder_arrival(walk, {}, {{0, 0, 0}}, 1))
  assert(verify_ladder_arrival(walk, {}, {{0, 0, 0}}, 0))
  memory[player + 0x26C], memory[player + 0x2C4], memory[player + 0x2C8] = 1, bottom, top
  local held
  joypad = {set = function(buttons) held = buttons end}
  assert(ladder_step(0, 1.25, 0) and held.Up)
  local old_selection, old_code, old_frame = sel_item, here_code, frame
  local old_pending, spoken_count = pending, #spoken
  local old_ready_controls = navigation_controls_ready
  function navigation_controls_ready() return true end
  sel_item, walk.selection = it, it
  memory[player + 0x26D], held = 6, nil
  assert(ladder_step(0, 1.25, 0) and not held, 'the cross-floor handoff sent movement input')
  memory[player + 0x26C], memory[player + 0x26D] = 0, 0
  assert(ladder_step(0, 0, -2) and walk and walk.exit_report, 'the vine release reported failure before the map transition')
  pending = {}
  for _ = 1, 10 do
    frame = frame + 1
    tick(false)
    assert(walk and #spoken == spoken_count, 'a loading vine reported a climb failure')
  end
  pending = old_pending
  function here_code() return 'D07M0300' end
  tick(false)
  assert(not walk and #spoken == spoken_count, 'the floor-three arrival reported a climb failure')
  here_code = old_code

  assert(ladder_walk(it))
  walk.selection = it
  memory[player + 0x26C], memory[player + 0x2C4], memory[player + 0x2C8] = 1, bottom, top
  assert(ladder_step(0, 1.25, 0))
  memory[player + 0x26C] = 0
  assert(ladder_step(0, 0, -2) and walk and walk.exit_report)
  for _ = 1, 8 do
    frame = frame + 1
    tick(false)
  end
  assert(not walk and spoken[#spoken] == 'The climb ended before reaching the destination.', ('failed transfer did not settle (ready %s, stable %s, speech %s)'):format(walk and walk.exit_report and walk.exit_report.ready, walk and walk.exit_report and walk.exit_report.stable, spoken[#spoken]))
  sel_item, frame = old_selection, old_frame
  navigation_controls_ready = old_ready_controls

  assert(ladder_walk(it))
  memory[player + 0x26C] = 1
  memory[player + 0x2C4] = top
  assert(not native_ladder_engaged(leg))
  memory[top + 0x28] = 8
  assert(not navigation_ladder(it))
  memory[player + 0x26C] = 0
  local normal = {gkind = 9, gimmick = ordinary_bottom, fy = 0, label = 'ladder up'}
  local old_ready, old_floor, old_push = nav_ready, floor_near, walk_push_direction
  function nav_ready() return nil end
  function nav_for() return {nfloors = 1} end
  function floor_near(_, _, _, height) return height end
  local pushes = 0
  function walk_push_direction() pushes = pushes + 1 return true end
  local area = nav_for()
  assert(ladder_walk(normal))
  assert(walk.ladder.entry.pointer == ordinary_bottom and walk.ladder.terminal.pointer == ordinary_top)
  assert(not ladder_step(0, 0.1, 0.5, area) and pushes == 0, 'a nearby ladder sent input without a baked plan')
  walk.path = {{0, 0.5, 0}}
  assert(not ladder_step(0, 3.1, 0.5, area) and pushes == 0, 'the ladder used an overlapping floor')
  assert(ladder_step(0, 0.1, 0.5, area) and pushes == 1)
  memory[player + 0x26C], memory[player + 0x2C4], memory[player + 0x2C8] = 1, ordinary_bottom, ordinary_top
  held = nil
  assert(ladder_step(0, 1.5, 0.5, area) and held.Up)
  memory[player + 0x26C] = 0
  assert(ladder_step(0, 3.1, 0.5, area))
  assert(not walk and spoken[#spoken] == 'At the top of the ladder.')
  assert(ladder_walk(normal))
  memory[player + 0x26C], memory[player + 0x2C4], memory[player + 0x2C8] = 1, bottom, top
  held = nil
  assert(ladder_step(0, 0.1, 0.5, area) and not held and pushes == 1, 'an unrelated engaged ladder took the route input')
  -- The vine's animator publishes a raw dismount pose before the field
  -- adds its standing offset. Only the original landing resumes the route.
  local old_map, old_start = MAPID, start_walk
  MAPID = 0x02080000
  memory[MAPID] = 4411
  local resumed = 0
  function start_walk(chain) assert(chain); resumed = resumed + 1 end
  local onwards = {label = 'exit'}
  for _, test in ipairs({{0.7, 0}, {0.5, 1}}) do
    memory[player + 0x26C] = 0
    assert(ladder_walk(normal))
    walk.ladder.after = onwards
    memory[player + 0x26C], memory[player + 0x26D] = 1, 5
    memory[player + 0x2C4], memory[player + 0x2C8] = ordinary_bottom, ordinary_top
    memory[player + 0xC8], memory[player + 0xCC], memory[player + 0xD0] = 0, 3 * 4096, 2048
    assert(ladder_step(0, 2.9, 0.5, area))
    memory[player + 0x26C] = 0
    assert(ladder_step(0, 3, test[1], area))
    assert(not walk and resumed == test[2])
  end
  -- A measured same-room ladder remains part of the onward stair route.
  assert(load(section('function room_exit_matches(', 'function room_live_warp(')))()
  local old_pos, old_motion = player_pos, motion_links_for
  memory[MAPID] = 7803
  memory[player + 0x26C] = 0
  local position = {-2.25, 1.75, 6.36}
  local revision = 'fixture layout'
  local path = {points = {{-2.25, 6.36, 1.75}, {0, 0.5, 0}},
    origin_radius = 0.12, layouts = {['fixture layout'] = true}}
  function player_pos() return table.unpack(position) end
  function nav_ready() return {scene_revision = revision} end
  function motion_links_for(_, _, marker)
    if marker == ordinary_bottom then return nil, {path} end
  end
  local stair = {id = 7805, kind = 0, x = -3.5, z = -17.121, y0 = 0.792, y1 = 0.792, label = 'stairs'}
  assert(ladder_walk(stair) and walk.ladder.up and walk.ladder.after == stair
    and walk.ladder.entry.pointer == ordinary_bottom and walk.measured_trigger == walk.ladder.volume)
  walk = nil
  position[1] = 3
  assert(not navigation_ladder(stair), 'the measured ladder ignored the arrival lane')
  position[1], revision = -2.25, 'different layout'
  assert(not navigation_ladder(stair), 'the measured ladder ignored the active collision revision')
  position, revision = {-1.55, 1.75, -17.05}, 'fixture layout'
  path.points = {{-1.55, -17.05, 1.75}, {-2.8, -11.5, 1.78}}
  function motion_links_for(_, _, marker)
    if marker == ordinary_top then return nil, {path} end
  end
  local exit = {id = 7802, kind = 0, x = -16, z = 15.5, y0 = 1, y1 = 3, label = 'west stair'}
  assert(ladder_walk(exit) and not walk.ladder.up and walk.ladder.after == exit
    and walk.ladder.entry.pointer == ordinary_top and walk.measured_trigger == walk.ladder.volume)
  walk = nil
  position[3] = -15
  assert(not navigation_ladder(exit), 'the return ladder ignored the measured starting position')
  player_pos, motion_links_for = old_pos, old_motion
  MAPID, start_walk = old_map, old_start
  nav_ready, floor_near, walk_push_direction = old_ready, old_floor, old_push
end
do
  local file = {
    read = function()
      return 'DQ9-MOTION-LINKS 1\n8401 8402 8192 -12288 0 13108 20480 13108 0 0 320 0 4096 0\n'
        .. '8401 8403 8192 -12288 0 13108 20480 13108 0 0 320 0 4096 0 1\n'
        .. '8401 8404 8192 -12288 0 13108 20480 13108 0 0 320 0 4096 0 2\n'
        .. '8401 8405 8192 -12288 0 13108 20480 13108 0 0 320 0 4096 0 2 8192 -3277 0 12288 4096 12288 0\n'
        .. 'W 8401 -1 1 2 3 4 5 6 0 0100000000000000000000000000 @640 0 409 0 4096 409 0\n'
        .. 'C 8401 16384 0 4096 0100000000000000000000000000 8192 409 0 15872 409 4096\n'
        .. 'C 8401 16384 0 4096 0100000000000000000000000000 @192 0 409 0 15872 409 4096\n'
    end,
    close = function() end,
  }
  local record, memory = 0x02210000, {}
  memory[record + 0x58], memory[record + 0x5C] = 8192, -12288
  memory[record + 4], memory[record + 0x10] = 14746, 1638
  memory[record + 8], memory[record + 0x14] = -2048, -22528
  memory[record + 12], memory[record + 0x18] = 6554, -6554
  local function read(at) return memory[at] or 0 end
  local lookup = assert(load('local io, s32, u16 = ...\ndo\n'
    .. section('local motion_links', 'function doors_raw(') .. '\nreturn motion_links_for'))(
      {open = function() return file end}, read, read)
  local approaches = assert(lookup(8401, 8402, record))
  assert(#approaches == 1 and approaches[1].x == 0 and approaches[1].nx == 1)
  local level = assert(lookup(8401, 8403, record))
  local lift = assert(lookup(8401, 8405, record))
  assert(not approaches[1].level_walk and level[1].level_walk and lift[1].lift[1] == 8192)
  assert(not lookup(8401, 8404, record))
  memory[record + 0x60] = 1
  assert(not lookup(8401, 8402, record))
  local prop = 0x02210100
  for i = 1, 6 do memory[prop + 4 + i * 4] = i end
  local _, cupboard_paths = lookup(8401, -1, prop, true)
  assert(#cupboard_paths == 1 and cupboard_paths[1].origin_radius == 640 / 4096)
  assert(not select(2, lookup(8401, 0, prop, true)), 'a door matched the cupboard movement key')

  local chest = {chest = true, x = 4, fy = 0, z = 1}
  local _, chest_paths = lookup(8401, chest)
  assert(#chest_paths == 2 and chest_paths[2].origin_radius == 192 / 4096)
  local approach = assert(load('local motion_links_for, u16 = ...\n'
    .. section('function measured_interaction_approach(', '-- These walks are measured')
    .. '\nreturn measured_interaction_approach', 'scoped chest approach', 't', setmetatable({}, {__index = _G})))(
      lookup, function() return 8401 end)
  local scene = {scene_revision = string.char(1) .. string.rep('\0', 13)}
  assert(approach(scene, chest, 0, 0, 0.04).verified_walks[1] == chest_paths[2])
  assert(approach(scene, chest, 0.1, 0, 0).verified_walks[1] == chest_paths[1],
    'an out-of-lane start displaced the unrestricted chest approach')
  assert(approach(scene, chest, 0, 0.3, 0).verified_walks[1] == chest_paths[1],
    'a chest route from a different floor used a restricted departure')

  local display, counter, display_descriptor, counter_descriptor = 0x02210100, 0x02210200, 0x02211000, 0x02211100
  local owner_env = setmetatable({
    inram = function(address) return address ~= nil end,
    u32 = function(address) return address == counter + 0x0C and counter_descriptor or display_descriptor end,
    u8 = function(address) return address == counter_descriptor and 212 or 90 end,
    s32 = function() return 4096 end,
    u16 = function() return 50401 end,
    motion_links_for = function(room, actor)
      assert(room == 50401 and actor == 212, 'the actor portrait displaced the native counter action')
      return nil, {{layouts = {[scene.scene_revision] = true}, points = {{0, 0, 0}, {1, 1, 0}}, pose = {4, 1, 1}}}
    end,
  }, {__index = _G})
  local counter_route = assert(load(section('function measured_interaction_approach(', '-- These walks are measured')
    .. '\nreturn measured_interaction_approach', 'counter route', 't', owner_env))()
  assert(counter_route(scene, {obj = display, action_obj = counter, x = 4, fy = 0, z = 1}, 0, 0, 0))

  local records = file.read():match("^[^\n]+\n(.*)$")
  records = records .. 'R 8401 1 0100000000000000000000000000\n'
    .. 'W 8401 198 1 2 3 4 5 6 0 @1 0 409 0 4096 409 0\n'
    .. 'W 8401 199 1 2 3 4 5 6 0 @2 0 409 0 4096 409 0\n'
  local unrelated = string.rep("8300 8301 0 0 0 1 1 1 0 0 0 0 4096 0\n", 1500)
  local other = string.rep("8399 8400 0 0 0 1 1 1 0 0 0 0 4096 0\n", 500)
  local directory = ("DQ9-MOTION-LINKS 2\n8300 %d\n8399 %d\n8401 %d\n\n"):format(#unrelated, #other, #records)
  local indexed = directory .. unrelated .. other .. records
  assert(#indexed > 65536 and #unrelated < 65536 and #other < 65536)
  local reads = {}
  local function indexed_file(data)
    return {open = function()
      local at = 0
      return {
        seek = function(_, origin, offset)
          at = origin == "end" and #data or offset
          return at
        end,
        read = function(_, size)
          reads[#reads + 1] = {at, size}
          local value = data:sub(at + 1, at + size)
          at = at + #value
          return value ~= "" and value or nil
        end,
        close = function() end,
      }
    end}
  end
  local function open_index(data)
    return assert(load('local io, s32, u16 = ...\ndo\n'
      .. section('local motion_links', 'function doors_raw(') .. '\nreturn motion_links_for'))(indexed_file(data), read, read)
  end
  memory[record + 0x60] = 0
  local select_room = open_index(indexed)
  assert(not select_room(8400, 8402, record))
  assert(select_room(8401, 8402, record)[1].nx == 1)
  assert(select_room(8401, 8403, record)[1].level_walk)
  local _, result = select_room(8401, 198, prop, true)
  assert(#result == 1 and result[1].layouts[scene.scene_revision] and result[1].points[2][1] == 1)
  assert(not select(2, select_room(8401, 199, prop, true)), 'an undefined revision accepted a measured route')
  assert(#reads == 2 and reads[1][1] == 0 and reads[1][2] == 8192)
  assert(reads[2][1] == #directory + #unrelated + #other and reads[2][2] == #records)
  assert(not open_index(indexed:sub(1, -2))(8401, 8402, record))

  local marker, actor = 0x02220000, 0x02300000
  memory[marker + 4], memory[marker + 0x2C], memory[actor + 4] = 12, 2, 1
  for i, value in ipairs(lift[1].lift) do memory[marker + 4 + i * 4] = value end
  local gp, gc, pp = 0x02100004, 0x02100008, 0x0210000C
  memory[gp], memory[gc], memory[pp] = marker, 1, actor
  local find_marker, engaged = assert(load('local u32, u16, u8, s32, s16, inram, GIMMICK_PTR, GIMMICK_COUNT, PLAYER_PTR = ...\n'
    .. section('function motion_lift_marker(', 'function navigation_item_available(')
    .. '\nreturn motion_lift_marker, motion_lift_engaged'))(
      read, read, read, read, read, function(at) return at > 0x02000000 and at < 0x02400000 end, gp, gc, pp)
  assert(find_marker(lift[1].lift) == marker and not engaged(marker))
  assert(not find_marker(lift[1].lift, marker + 1))
  memory[marker + 12] = -3278
  assert(not find_marker(lift[1].lift, marker))
  memory[marker + 12] = -3277
  local presses, stopped, available = 0, nil, true
  local function push() presses = presses + 1 return true end
  local step = assert(load('local walk_push_direction, stop_walk, navigation_item_available, dir_toward, motion_lift_marker, motion_lift_engaged = ...\n'
    .. section('function walk_motion_step(', 'function walk_replan_blocked(') .. '\nreturn walk_motion_step'))(
      push, function(message) stopped = message end, function() return available end, function() return 2 end,
      find_marker, engaged)
  local item = {x = 2, z = 0, x0 = 0.4, x1 = 3.6, z0 = -1.6, z1 = 1.6}
  local drop = {motion = approaches[1], item = item}
  step(drop, 0, 0.18, 0)
  assert(presses == 1 and not stopped)
  step(drop, 2, -0.3, 0)
  assert(presses == 1 and not stopped)
  local corridor = {motion = level[1], item = item}
  step(corridor, 0, 0.18, 0)
  step(corridor, 1, 0, 0)
  assert(presses == 3 and not stopped)
  local rise = {motion = lift[1], item = item}
  step(rise, 0, 0.18, 0)
  step(rise, 1.8, -0.2, 0)
  assert(presses == 5 and not stopped)
  memory[marker + 0x30] = 2
  step(rise, 1.9, -0.4, 0)
  memory[marker + 0x30] = 0
  step(rise, 1.9, 0.2, 0)
  assert(presses == 5 and rise.lift_engaged and not stopped)
  drop.motion_progress, available = nil, false
  step(drop, 0, 0.18, 0)
  assert(presses == 5 and stopped == 'That destination is no longer available.')
end
print(string.format('Navigation fixture passed. Great Hall %.1f ms total, %.1f ms largest slice, %d resumes.',
  cpu * 1000, slice * 1000, count))
