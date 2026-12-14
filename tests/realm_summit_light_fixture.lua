local mod = assert(os.getenv("DQ9_TEST_MOD"))
local path = assert(io.open(mod .. "/dq9-access.lua", "rb"))
local source = path:read("a")
path:close()

local room, state = 4422, {[12] = true}
local floor = {name = "X04A2200"}
local env = setmetatable({
  MAPID = 1,
  u16 = function() return room end,
  nav_ready = function() return floor end,
  nav_scene_components = function(name)
    assert(name == floor.name)
    return state
  end,
  floor_near = function(map, x, z, height)
    assert(map == floor and x == 0 and z == -70.69 and height == 115.95)
    return 115.94
  end,
}, {__index = _G})
local start = assert(source:find("DQ9_REALM_VINE = {}", 1, true))
local stop = assert(source:find("local function prepare_walk", start, true))
assert(load(source:sub(start, stop - 1), "@Realm light route", "t", env))()
local route = env.DQ9_REALM_VINE
local exit = {kind = 0, id = 4421, motion = {{x = 0, y = 104.3867, z = -54.35}}}

for _, start in ipairs({{0, 116.06, -73.76}, {0, 116.06, -73.20}, {-0.52, 119.48, -79.55}}) do
  local steps, climb, supported, baked = route.route(exit, table.unpack(start))
  assert(steps and supported and not climb and not baked, "The approach must be planned from the actual player position")
  local x, y, z, light = table.unpack(steps[1])
  assert(x == 0 and y == 115.94 and z == -70.69 and light == 12)
  local directions = assert(route.direction_step(exit, table.unpack(start)))
  assert(directions[1] == x and directions[2] == y and directions[3] == z and directions[4] == light)
  local walking = {realm_steps = steps}
  assert(route.next_step(walking) and route.waiting_for_light(walking))
  local _, hint = route.direction_step(exit, x, y + 0.1, z)
  assert(hint == "The stairs light when you step onto the tile.")
  state[12] = nil
  assert(not route.waiting_for_light(walking) and not route.next_step(walking))
  assert(not route.direction_step(exit, x, y + 0.1, z))
  assert(not route.route(exit, x, y + 0.1, z), "The ordinary drop must resume after the light turns on")
  state[12] = true
end
assert(not route.route(exit, 0, 104.48, -53.29), "The lower player must keep the direct drop")
assert(not route.route({kind = 1, id = 4423}, 0, 116.0, -73.2), "Leave other summit doors to ordinary navigation")
print("The Disc 7 request approaches the upper activation strip, waits for the light, and resumes the original drop.")
