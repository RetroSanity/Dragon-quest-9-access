local file = assert(io.open((os.getenv("DQ9_TEST_MOD") or "mod") .. "/dq9-access.lua", "rb"))
local source = file:read("a"):gsub("\r", "")
file:close()
local first = assert(source:find("do\nlocal function walk_direction_vector(", 1, true))
local last = assert(source:find("function walk_motion_step(", first, true))

local presses, facing, clear, crossing, height, available = 0, math.pi, true, false, 0, true
local direction = {Down = true}
local env = setmetatable({
  DIRS = {direction},
  screen_axes = function() return 0, -1, 1, 0 end,
  dir_toward = function(x, z) assert(x == 0 and z > 0) return 0 end,
  PLAYER_PTR = 1,
  u32 = function() return 100 end,
  u16 = function() return facing * 4096 end,
  inram = function() return true end,
  floor_near = function() return height end,
  line_ok3 = function(_, x, z, y, nx, nz, radius, _, ny)
    assert(x == nx and z < nz and y == ny and radius > 0)
    return clear
  end,
  navigation_item_available = function() return available end,
  DQ9_GROTTO = {is_generated = function() return false end},
  doors = function() return {{}} end,
  town_doors = function() return {} end,
  enters_other_warp = function() return crossing end,
  joypad = {set = function(buttons) assert(buttons == direction) presses = presses + 1 end},
}, {__index = _G})
local retry_first = assert(source:find("local function retry_interaction_step(", last, true))
local retry_last = assert(source:find("local function walk_plan_complete(", retry_first, true))
local turn, retry = assert(load(source:sub(first, last - 1) .. source:sub(retry_first, retry_last - 1)
  .. "\nreturn face_near_loot, retry_interaction_step", "nearby loot", "t", env))()
local n = {}
local loot = {item = {chest = 1000, x = 0, z = 0.9, fy = 0.1}}
env.walk = loot
local y = 409 / 4096
env.frame = 1
local function face(x, z)
  return turn(loot, n, x, y, z, retry)
end
assert(face(0, 0) and presses == 1)
env.frame = 2
assert(face(0, 0) and presses == 2, "keep turning while the heading is still wrong")
facing = 0
env.frame = 3
assert(face(0, 0) and presses == 3, "a facing hero may need one short alignment step")
env.frame = 4
assert(face(0, 0) and presses == 3, "wait for the selector after an alignment step")

loot.interaction_step, facing, height = nil, math.pi, 0.6
assert(not face(0, 0), "a different floor")
height, clear = 0, false
assert(not face(0, 0), "the terrain blocks the facing input")
clear, crossing = true, true
assert(not face(0, 0), "another exit blocks the facing input")
crossing, available = false, false
assert(not face(0, 0), "the selected object is no longer active")
available = true
assert(not face(0, -0.5), "the selected object is outside the nearby range")
assert(presses == 3)
for i = 1, 18 do
  env.frame = env.frame + 1
  assert(face(0, 0))
end
env.frame = env.frame + 1
assert(not face(0, 0) and presses == 21, "a heading that never changes ends the bounded turn")
print("Nearby loot keeps facing across frames, with terrain, floor, exit and retry limits")
