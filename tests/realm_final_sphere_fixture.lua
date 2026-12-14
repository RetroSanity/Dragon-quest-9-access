local mod = assert(os.getenv("DQ9_TEST_MOD"))
local replay_path = "tests/ui_replay.lua"
local function scene(completed, active, room)
  local replay = dofile(replay_path)(mod)
  local hero, object, descriptor, model, drawable = 0x02210000, 0x02220000, 0x02221000, 0x02222000, 0x02223000
  replay:u8(0x02109DA4, 1)
  replay:u32(0x020F33E0, hero)
  replay:text(0x020FB3FC, "X04M0000")
  replay:u16(0x020FB3F0, room)
  replay:text(0x022A4266, "Realm of the Mighty")
  replay:u32(0x02108CCC, 17)
  replay:u32(0x02108CD0, 2)
  replay:u8(0x02108854, completed and 3 or 2)
  replay:u32(hero + 0x48, 326850)
  replay:u32(hero + 0x4C, (-202301) & 0xFFFFFFFF)
  replay:u32(0x02107600, object)
  replay:u32(0x02107680, 1)
  replay:u32(object, active and 0 or 0x8000)
  replay:u32(object + 0x08, model)
  replay:u32(object + 0x0C, descriptor)
  replay:u32(object + 0x14, drawable)
  replay:u8(descriptor, 204)
  replay:text(model + 4, "s123a")
  for _, pose in ipairs({object + 0x64, descriptor + 0x10, drawable + 4}) do
    replay:u32(pose, 3973)
    replay:u32(pose + 4, 331161)
    replay:u32(pose + 8, (-332185) & 0xFFFFFFFF)
  end
  replay:advance(54)
  return replay
end
local function heard(replay, text)
  for _, message in ipairs(replay.utterances) do
    if message.text:find(text, 1, true) then return true end
  end
end
for _, finished in ipairs({false, true}) do
  local valid = scene(finished, true, 4403)
  local label = finished and "red sphere, final battle with Corvus" or "red sphere, Barbarus"
  for _ = 1, 10 do
    valid:advance(1, {V = true})
    valid:advance(3)
  end
  assert(heard(valid, "Objects, 1") and heard(valid, label), "Missing sphere in Objects for " .. label)
  assert(not heard(valid, "People, 1."), "The floating sphere must be an object")
  valid:advance(1, {Y = true})
  assert(heard(valid, "Next in the story: " .. label), "Storyline must identify the current encounter")
end
for _, spec in ipairs({{false, 4403}, {true, 4424}}) do
  local other = scene(false, spec[1], spec[2])
  for _ = 1, 9 do other:advance(1, {V = true}) other:advance(3) end
  assert(not heard(other, "red sphere"), "An inactive or off-map actor must not appear as the sphere")
end
print("The sphere appears in Objects and Storyline only for the live arena action, with the correct encounter label.")

-- The live start can be anywhere on a reachable bank. After the native
-- light opens, cross to supported ground before resuming the same actor.
do
  local file = assert(io.open(mod .. "/dq9-access.lua", "rb"))
  local source = file:read("a")
  file:close()
  local state = {[10] = true, [11] = true}
  local terrain = {name = "X04A0300"}
  local env = setmetatable({
    MAPID = 1,
    u16 = function() return 4403 end,
    nav_ready = function() return terrain end,
    nav_scene_components = function(name) assert(name == terrain.name) return state end,
    floor_near = function(map, x, z, height)
      assert(map == terrain and height == 79.70)
      assert((x == 0 and z == -54.5) or (math.abs(x) == 8.64 and z == -49.56))
      return height
    end,
  }, {__index = _G})
  local start = assert(source:find("DQ9_REALM_VINE = {}", 1, true))
  local stop = assert(source:find("local function prepare_walk", start, true))
  assert(load(source:sub(start, stop - 1), "@Realm sphere bridge", "t", env))()
  local route = env.DQ9_REALM_VINE
  local sphere = {final_sphere = true}
  for _, position in ipairs({{20.84, 79.556, -45.77}, {-20.74, 79.60, -45.91},
      {9.5, 79.79, -48.5}, {-11.9, 79.79, -46.1}}) do
    local steps, _, supported, baked = route.route(sphere, table.unpack(position))
    local light = position[1] > 0 and 10 or 11
    assert(steps and #steps == 2 and steps[1][4] == light and supported and not baked)
    local manual = assert(route.direction_step(sphere, table.unpack(position)))
    assert(manual[4] == light and manual[1] == steps[1][1])
    local walk = {realm_steps = steps}
    assert(route.next_step(walk) and route.waiting_for_light(walk))
    state[light] = nil
    assert(not route.waiting_for_light(walk))
    manual = assert(route.direction_step(sphere, steps[1][1], steps[1][2] + 0.1, steps[1][3]))
    assert(manual[1] == 0 and manual[3] == -54.5)
    assert(route.next_step(walk) and not route.waiting_for_light(walk) and walk.x == 0 and walk.z == -54.5)
    assert(not route.next_step(walk))
    assert(not route.direction_step(sphere, 0, 79.8, -54.5))
    local lit = assert(route.route(sphere, table.unpack(position)))
    assert(#lit == 1 and not lit[1][4] and lit[1][3] == -54.5)
    state[light] = true
  end
  assert(not route.route(sphere, 0, 79.8, -76.7), "The interaction needs no light once in the arena")
  assert(not route.on_sphere_level(66.82) and not route.route(sphere, 0, 66.82, -51.0))
  assert(not route.route({kind = 1, id = 4418}, 20.84, 79.556, -45.77))
end
print("The sphere route uses the light on the selected bank, crosses to the center, and resumes the same sphere.")
