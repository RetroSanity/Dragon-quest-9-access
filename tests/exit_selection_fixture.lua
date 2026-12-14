-- Exercise the production list and forward/backward controls with distinct
-- native departures that share their name, destination and horizontal position.
local mod = assert(os.getenv("DQ9_TEST_MOD"))
local file = assert(io.open(mod .. "/dq9-access.lua", "rb"))
local source = file:read("a")
file:close()
local function section(first, after)
  local start = assert(source:find(first, 1, true), first)
  return source:sub(start, assert(source:find(after, start + 1, true), after) - 1)
end

local room, story, appeared, caught, blocked = 99, 1102, false, false, true
local base = 0x02200000
local memory, announced = {}, {}
local function warp(index, x, y)
  local ptr = base + index * 0x70
  memory[ptr + 4], memory[ptr + 8], memory[ptr + 12] = (x+1)*4096, (y+1)*4096, 4096
  memory[ptr + 16], memory[ptr + 20], memory[ptr + 24] = (x-1)*4096, y*4096, -4096
  memory[ptr + 0x1C] = 100
end
warp(0, 2, 0)
warp(1, 2, 4)
warp(2, 8, 0)
warp(3, 15, 1)

local env = setmetatable({
  MAPID = -1, WARP_PTR = -2, WARP_COUNT = -3, EXIT_NAMES = {},
  u32 = function(address)
    if address == -2 then return base elseif address == -3 then return room == 99 and 4 or 0 end
    return memory[address] or 0
  end,
  u16 = function(address) return address == -1 and room or memory[address] or 0 end,
  s32 = function(address) return memory[address] or 0 end,
  inram = function(address) return address == base end,
  door_cond = function(c)
    if c == 0x10142 then return not appeared end
    if c == 0x50001 then return not caught end
  end,
  story_now = function() return story end,
  door_gimmick_near = function() return false end,
  door_name = function() return "exit outside" end,
  exit_name_xy = function() end,
  motion_links_for = function() end,
  observe_nav_layout = function() end,
  player_pos = function() return 0, 0, 0 end,
  characters = function() return {} end,
  monsters = function() return {} end,
  map_items = function() return {} end,
  sparkles = function() return {} end,
  town_doors = function() return {} end,
  name_doors = function() end,
  place_key = function() return room end,
  here_code = function() return room end,
  event_spots = function() return {} end,
  sea_places = function() return {} end,
  vehicles = function() return {} end,
  SERVICE_SPOTS = {},
  navigation_controls_ready = function() return true end,
  fading = function() return false end,
  in_battle = function() return false end,
  category_of = function(it) return it.kind == 0 and "Exits" or "Objects" end,
  reach_mark = function(list)
    for _, it in ipairs(list) do it.unreachable = blocked and it.x == 2 and it.y0 == 0 or nil end
  end,
  directions_to = function() return "nearby" end,
  item_note = function() end,
  ladder_route_known = function() return false end,
  say = function(text) announced[#announced+1] = text end,
  DQ9_GROTTO = {}, places = {}, EVENT_LABELS = {},
}, {__index = _G})
local availability = source:find("function gleeba_lizard_pending(", 1, true)
  and section("function gleeba_lizard_pending()", "\tif it.grotto_boss then") .. "\nreturn true end\n" or ""
local scan, step, selected_item = assert(load(
  section("function palace_central_door(", "-- Your own marks")
  .. "\nlocal doors = doors_raw\n"
  .. availability
  .. section("function gortress_early_prison(", "-- what is on the far side")
  .. section("local function nearby_in_category(", "-- Walk there for you")
  .. "\ncategory = 6\nreturn build_nearby, step_nearby, function() return sel_item end",
  "exit selection", "t", env))()
local exits = scan()
assert(#exits == 4, "Four native departures share one name and destination")
assert(exits[1].warp_slot == 1 and exits[4].warp_slot == 0, "Reachable departures must come first")
for _, slot in ipairs({1, 2, 3, 0, 1}) do step(1) assert(selected_item().warp_slot == slot) end
for _, slot in ipairs({0, 3, 2, 1, 0}) do step(-1) assert(selected_item().warp_slot == slot) end
assert(#announced == 10)
for _, text in ipairs(announced) do assert(not text:find("nearest of", 1, true)) end

blocked = false
assert(scan()[1].warp_slot == 0 and scan()[2].warp_slot == 1)
for _, slot in ipairs({1, 2, 3, 0, 1}) do step(1) assert(selected_item().warp_slot == slot) end

room = 200
local targets = scan()
assert(#targets == 1 and targets[1].clap_tree and env.navigation_item_available(targets[1]))
assert(targets[1].gate_action == "perform the Clap party trick")
appeared = true
assert(#scan() == 0 and not env.navigation_item_available(targets[1]))
appeared, caught = false, true
assert(#scan() == 0 and not env.navigation_item_available(targets[1]))
caught = false
story = 1101
assert(#scan() == 0)
story, room = 1102, 201
assert(#scan() == 0)
print("All exits remain selectable, stacked exits cycle both ways, and the lizard marker follows the native story state.")

do
  local normal_word, normal_motion = env.u32, env.motion_links_for
  local motion = {}
  env.u32 = function(address) return address == -3 and 2 or normal_word(address) end
  env.motion_links_for = function(_, _, record) return record == base and motion or nil end
  local function place_exit(index, destination, x, y, z)
    warp(index, x, y)
    local pointer = base + index * 0x70
    memory[pointer + 0x1C] = destination
    memory[pointer + 12], memory[pointer + 24] = (z + 1) * 4096, (z - 1) * 4096
  end
  room = 405
  place_exit(0, 404, .803, -5, 5.188)
  place_exit(1, 404, 12.834, -.655, 6.416)
  step(1)
  assert(selected_item().motion == motion and selected_item().palace_treasure_drop)
  assert(announced[#announced]:find("Drop through the hole to the treasure room and Sage bookshelf", 1, true))
  step(1)
  assert(not selected_item().palace_treasure_drop and selected_item().label == "exit outside")
  room = 404
  place_exit(0, 405, 10.610, 2.151, 4.291)
  place_exit(1, 405, -10.613, 2.151, 4.290)
  env.motion_links_for = normal_motion
  local departures = scan()
  assert(departures[1].label == "East stairs to the Sage bookshelf")
  assert(departures[2].label == "West stairs up to the Sage bookshelf drop")
  room = 406
  place_exit(0, 407, 12.063, 1.469, -8.729)
  place_exit(1, 407, 1.598, 1.300, -18.982)
  local east, north = table.unpack(env.doors_raw())
  assert(east.label == "East stairs up to Level 2")
  assert(north.label == "North stairs up from the prison gallery")
  room = 407
  place_exit(0, 408, -.045, .5, 2)
  place_exit(1, 408, 6.5, .5, -8.382)
  local center, side = table.unpack(env.doors_raw())
  assert(center.label == "Central stairs up to Level 3")
  assert(side.label == "Stairs up to the Level 3 side room")
  room = 408
  place_exit(0, 400, 7.365, -.165, 8.198)
  place_exit(1, 400, -7.421, -.293, 8.146)
  local east_roof, west_roof = table.unpack(env.doors_raw())
  assert(east_roof.label == "East exit to the roof")
  assert(west_roof.label == "West exit to the roof")
  assert(env.palace_central_door(400, 407, 0, 8.476))
  assert(not env.palace_central_door(400, 408, 4.607, -2.399))
  env.u32 = normal_word
end

room, story = 5707, 1404
local central = {kind=1,id=5701,x=-5186/4096,z=3023/4096,fy=-2.5,
  door_volume={x=-5186/4096,z=3023/4096,y0=-3.5,y1=-1.5}}
local other_cell = {kind=1,id=5701,x=-5,z=-3,fy=-2.5}
local upstairs = {kind=0,id=5701,x=0,z=-.65,y0=-1,y1=1}
local tower = {kind=0,id=5703,x=.62,z=-27.8,y0=10,y1=12}
env.town_doors = function() return {central,other_cell,upstairs,tower} end
env.category_of = assert(load(section("local function category_of(", "-- Quest order") .. "\nreturn category_of"))()
local prison = scan()
assert(#prison==3 and central.label=="central door to the prison stairs")
assert(env.category_of(central)=="Exits" and env.category_of(other_cell)=="Doors")
for _, destination in ipairs(prison) do assert(destination~=upstairs) end
story = 1406
assert(#scan()==4 and not central.prison_stair_exit)
print("Early Gortress lists the native central door under Exits and preserves other departures.")

-- The offering must appear through the regular Objects list, with the same
-- native region payload that binds the measured path from each temple stair.
local variant, offered = 2, false
local read_word = env.u32
local condition = env.door_cond
env.u8 = function(address)
  if address == env.STORY_PROGRESS then return story // 100 end
  return story % 100
end
env.u32 = function(address)
  if address == 0x020F9090 then return variant end
  return read_word(address)
end
env.door_cond = function(flag)
  if flag == 0x40003 then return offered end
  return condition(flag)
end
env.events_done_load = {}
env.DIR = mod .. "/"
assert(load(section("EVENT_SPOTS = {", "map_code_frame,") .. "\n"
  .. section("EVENT_LABELS = {", "local function watch_events()")
  .. "do\n" .. section("local motion_links, verified_walks, motion_sections", "function verified_ladder_entry(")
  .. "\nfixture_events = event_spots", "offering state", "t", env))()
env.event_spots = env.fixture_events
env.town_doors = function() return {} end
room, story = 4304, 1502
local offering = scan()
assert(#offering == 1 and offering[1].label == "Fygg offering light", "The active offering is missing from the navigation list")
local event = offering[1]
assert(env.category_of(event) == "Objects" and event.event_id == 1 and event.story_spot)
assert(env.navigation_item_available(event))
local _, approaches = env.motion_links_for(room, event)
assert(approaches and #approaches >= 2, "The offering must bind both native approaches")
local west, east = false, false
for _, approach in ipairs(approaches) do
  local start_x = approach.points[1][1]
  local last = approach.points[#approach.points]
  local height = last[3] + 409 / 4096
  assert(last[1] >= event.x0 and last[1] <= event.x1 and last[2] >= event.z0 and last[2] <= event.z1
    and height >= event.y0 and height <= event.y1, "The measured path must enter the original offering region")
  west, east = west or start_x < -4, east or start_x > 4
end
assert(west and east, "The offering must be reachable from either stair landing")
offered = true
assert(#scan() == 0 and not env.navigation_item_available(event))
offered, variant = false, 1
assert(#scan() == 0)
variant, story = 2, 1503
assert(#scan() == 0)
print("The fygg offering appears in Objects and binds both native paths only while active.")

story = 1701
for _, scene in ipairs({
  {4507, 12, "Celestria's call"},
  {4504, 13, "Celestria at the world tree"},
}) do
  room, variant = scene[1], scene[2]
  local active = scan()
  assert(#active == 1 and active[1].label == scene[3])
  assert(env.category_of(active[1]) == "Objects" and env.navigation_item_available(active[1]))
  variant = scene[2] - 1
  assert(#scan() == 0 and not env.navigation_item_available(active[1]))
  variant = scene[2] + 1
  assert(#scan() == 0 and not env.navigation_item_available(active[1]))
end

-- The interior must not publish the outdoor model marker as a door.
env.GIMMICK_PTR, env.GIMMICK_COUNT = -4, -5
local gimmicks = 0x02250000
local read_gimmick_word = env.u32
env.u32 = function(address)
  if address == env.GIMMICK_PTR then return gimmicks end
  if address == env.GIMMICK_COUNT then return 3 end
  return read_gimmick_word(address)
end
env.inram = function(address) return address == gimmicks end
env.doors = function() return {} end
env.inn_lift_role = function() end
env.door_interaction_volume = function() return {} end
env.MAPIDS, env.learned = {}, {}
for slot = 0, 2 do
  local g = gimmicks + slot * 0x74
  memory[g + 4] = 2
  memory[g + 8] = 0
  memory[g + 0x0C] = slot == 2 and 410 or 115098
  memory[g + 0x10] = slot == 2 and 43541 or -358359
  memory[g + 0x30] = slot == 2 and 4302 or 0
end
assert(load(section("function town_doors_raw()", "local function sparkles()"),
  "Almighty interior door publications", "t", env))()
room = 4303
local lower_doors = env.town_doors_raw()
assert(#lower_doors == 1 and lower_doors[1].id == 4302,
  "The lower temple must keep its genuine outdoor exit and omit the off-map copies")
room = 4302
assert(#env.town_doors_raw() == 2, "Other rooms must keep their own door actions")
print("The lower temple keeps the real exit and discards the two misplaced outdoor markers.")

-- The original and post-attack Observatory use different room registrations.
do
  env.door_name = assert(load(section("EXIT_NAMES = {", "door_name_g = door_name") .. "\nreturn door_name",
    "Observatory departure names", "t", env))()
  assert(load(section("function stairs_mark(", "-- the planner to use"),
    "Stair naming", "t", env))()
  env.u32 = function(address)
    if address == env.WARP_PTR then return base end
    if address == env.WARP_COUNT then return 1 end
    return memory[address] or 0
  end
  env.inram = function(address) return address == base end
  env.map_code = function() return env.MAPIDS[room][1] end
  env.here_map_code = env.map_code
  env.nav_ready = function() return {nfloors = 1} end
  env.floor_heights = function() return {0, 1} end
  env.warp_coordinates = function(_, x, z) return x, z end
  env.MAPIDS = {
    [4101] = {"X01M01", "Exterior 1"}, [4103] = {"X01M03", "Exterior 3"},
    [4104] = {"X01M04", "Exterior 4"}, [4105] = {"X01M05", "Lv 1"}, [4107] = {"X01M07", "Lv 2"},
    [4501] = {"X05M01", "Exterior 1"}, [4503] = {"X05M03", "Exterior 3"},
    [4504] = {"X05M04", "Exterior 4"}, [4505] = {"X05M05", "Lv 1"}, [4507] = {"X05M07", "Lv 2"},
  }
  local function check(origin, destination, kind, expected)
    room = origin
    warp(0, 0, 0)
    memory[base], memory[base + 0x1C] = kind, destination
    local list = env.doors_raw()
    assert(#list == 1 and list[1].kind == kind and list[1].id == destination)
    env.stairs_mark(list)
    assert(list[1].label == expected, string.format("%d to %d: %s", origin, destination, list[1].label))
  end
  local warp_word, warp_inram = env.u32, env.inram
  for _, id in ipairs({4500, 4100}) do
    check(id + 1, id + 3, 0, "stairs up toward the world tree, via Level 3")
    check(id + 3, id + 4, 0, "stairs up to the world tree")
    check(id + 1, id + 7, 0, "stairs up to the Great Hall")
    check(id + 1, id + 7, 1, "door to the Great Hall")
    check(id + 5, id + 7, 0, "stairs up to the Great Hall")
    check(id + 3, id + 1, 0, "stairs to the outside")
    -- The exterior also registers Great Hall doors as independent actions.
    env.u32 = function(address)
      if address == env.GIMMICK_PTR then return gimmicks end
      if address == env.GIMMICK_COUNT then return 1 end
      return memory[address] or 0
    end
    env.inram = function(address) return address == gimmicks end
    room, memory[gimmicks + 0x30] = id + 1, id + 7
    local door = assert(env.town_doors_raw()[1])
    assert(door.label == "door to the Great Hall" and door.kind == 1 and door.id == id + 7)
    env.u32, env.inram = warp_word, warp_inram
  end
  print("Both Observatory boards retain the Great Hall and world-tree names on the original departure kinds and IDs.")
end

-- The three main-hall side rooms and the exterior's stacked doors share
-- destination names. Retain a distinct name and an unchanged warp identity.
do
  local portal_names = {
    {4400, 4408, -3.30, 8, -30.10, "stairs back to Interior 2"},
    {4400, 4409, 6, 11, -28.50, "stairs onward into Interior 3, lower entrance"},
    {4400, 4409, 10.40, 13, -33.00, "stairs back to Interior 3 from the red-chest ledge"},
    {4400, 4410, -.50, 20, -34.30, "east stairs into Interior 4, main section"},
    {4400, 4410, -4.65, 20.25, -36.96, "west stairs into Interior 4, isolated landing by the blue chest bridge"},
    {4400, 4412, 13.20, 0, -11.00, "passage to Interior 6, by the ground-level red chest"},
    {4404, 4405, -27.89, -2.5, -9.39, "lower west stairs to Interior 1-A, the basement"},
    {4404, 4405, -30.70, 3, -15.50, "upper west stairs to Interior 1-A, the basement"},
    {4404, 4407, -13.40, 2.5, -29.00, "middle passage to the side annex, Interior 1-C"},
    {4404, 4408, 0, 7.87, -58, "north stairs onward to Interior 2, beyond the light bridges"},
    {4404, 4400, .50, 0, 0, "south exit back to the lower exterior"},
    {4405, 4404, -12.25, 3.50, -43.75, "stairs up to the upper main hall, Interior 1"},
    {4405, 4406, -13.80, 0, -16.20, "stairs down to Interior 1-B, the side treasury"},
    {4406, 4404, 0, 0, 4.50, "stairs back to the lower main hall, Interior 1"},
    {4406, 4405, -15.12, .94, -15.70, "stairs up to Interior 1-A, the basement"},
    {4409, 4400, 19.60, 0, 16, "east stairs to the red-chest ledge outside"},
    {4410, 4400, -15, 0, 17, "west stairs out toward the blue chest and next light bridge"},
  }
  env.AREAS = {X04 = "Realm of the Mighty"}
  env.MAPIDS[4400] = {"X04", "Realm of the Mighty"}
  for id = 4404, 4413 do env.MAPIDS[id] = {("X04M%02d"):format(id - 4400), "Interior"} end
  env.here_map_code = function()
    return room == 4400 and "X04M0000" or env.map_code() .. "00"
  end
  for _, case in ipairs(portal_names) do
    local origin, dest, x, y, z, label = table.unpack(case)
    room = origin
    warp(0, x, y)
    memory[base + 12], memory[base + 24] = (z + 1) * 4096, (z - 1) * 4096
    memory[base], memory[base + 0x1C] = 0, dest
    local list = env.doors_raw()
    env.stairs_mark(list)
    assert(#list == 1 and list[1].label == label and list[1].kind == 0 and list[1].id == dest, label)
  end
  room = 4400
  assert(env.door_name(4404, 1) == "door to Interior 1, the main route")
  assert(env.door_name(4412, 1) == "door to Interior 6, the shortcut")
  print("Realm exits distinguish the main route, annex levels and treasure approaches.")
end
