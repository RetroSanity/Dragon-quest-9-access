local mod = assert(os.getenv("DQ9_TEST_MOD"))
local replay = dofile("tests/ui_replay.lua")(mod)

-- Run the packaged worker in a separate Lua environment. The fixture owns
-- mailbox timing, and the real field and worker scripts own the request and path.
local worker = setmetatable({
  route_checkpoint = function() end,
  io = false, os = false, package = false, loadfile = false, dofile = false,
}, {__index = _G})
assert(loadfile(mod .. "/dq9-access-nav.lua", "t", worker))()
local wire = assert(loadfile(mod .. "/dq9-access-nav-request.lua", "t", worker))()
local grotto = assert(loadfile(mod .. "/dq9-access-grotto.lua", "t", worker))()
assert(loadfile(mod .. "/dq9-access-nav-worker.lua", "t", worker))(wire, grotto)
local request, completed
local cooperative = os.getenv("DQ9_COOPERATIVE_ONLY") == "1"
if not cooperative then replay:use_route_worker({
  gate = function(ready) if ready then return 1 end end,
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
    assert(points and #points > 0 and remaining == 0, "no complete worker path to the exit")
    request, completed = nil, true
    return true, result
  end,
  cancel = function() request = nil end,
}) end

local player, warp = 0x02210000, 0x02220000
replay:u8(0x02109DA4, 1)
replay:u32(0x020F33E0, player)
replay:text(0x020FB3FC, "M03M0100")
replay:u16(0x020FB3F0, 1307)
replay:text(0x022A4266, "Coffinwell")
replay:u32(player + 0x4C, 2 * 4096)
replay:u32(0x020FB474, warp)
replay:u32(0x020FB478, 1)
-- An open rectangular exit on the nave's floor.
replay:u32(warp + 4, 6144)
replay:u32(warp + 8, 6144)
replay:u32(warp + 12, 7 * 4096)
replay:u32(warp + 16, 0xFFFFE800)
replay:u32(warp + 20, 0xFFFFF800)
replay:u32(warp + 24, 6 * 4096)
replay:u16(warp + 0x1C, 1300)

local function heard(pattern)
  for _, event in ipairs(replay.utterances) do
    if event.text and event.text:find(pattern, 1, true) then return true end
  end
  return false
end
replay:advance(40)
replay:advance(1, {V = true})
assert(heard("Exits, 1") and heard("exit to Coffinwell"),
  "switching categories must select and announce the first exit")
replay:advance(1, {P = true})
for _ = 1, 120 do
  if completed or cooperative and heard("then walk through") then break end
  replay:advance()
end
assert((completed or cooperative and heard("then walk through")) and not heard("Pick something on the list first."),
  "Directions must accept the category's initial selection")
replay:advance(1, {J = true})
local function moving(first)
  for i = first or 1, #replay.pad_writes do
    local pad = replay.pad_writes[i].pad
    if pad.Up or pad.Down or pad.Left or pad.Right then return true end
  end
end
for _ = 1, 120 do
  assert(not heard("route error") and not heard("Could not start walking."),
    "the ordinary exit threw an autowalk setup error")
  if moving() then break end
  replay:advance()
end
assert(heard("Walking to exit to Coffinwell") and (completed or cooperative) and moving(),
  "the selected exit did not reach the worker and issue native pad input")
local after_walk = #replay.pad_writes + 1
replay:advance(1, {["X1 B"] = true}, {B = true})
replay:advance(3)
assert(heard("Stopped.") and not moving(after_walk), "physical input did not release autowalk")
print("Coffinwell category selection, immediate Directions and autowalk, movement and cancellation passed.")

-- Exercise the live Disc 7 exit through the normal keys. Use the installed
-- route record to publish the same native warp and wind marker.
do
  local wind_replay = dofile("tests/ui_replay.lua")(mod)
  local physics = assert(io.open(mod .. "/dq9-access-motion-links.txt", "rb"))
  local record = assert(physics:read("a"):match("\n(4421 4422 [^\r\n]+)"))
  physics:close()
  local values = {}
  for value in record:gmatch("%S+") do values[#values + 1] = assert(tonumber(value)) end
  assert(#values == 22 and values[15] == 2)
  local marker = 0x02221000
  wind_replay:u8(0x02109DA4, 1)
  wind_replay:u32(0x020F33E0, player)
  wind_replay:text(0x020FB3FC, "X04M1400")
  wind_replay:u16(0x020FB3F0, 4421)
  wind_replay:text(0x022A4266, "Realm of the Mighty")
  wind_replay:u32(player + 0x44, 12288)
  wind_replay:u32(player + 0x48, 819)
  wind_replay:u32(player + 0x4C, 20480)
  wind_replay:u32(0x020FB474, warp)
  wind_replay:u32(0x020FB478, 1)
  for axis = 0, 2 do
    local center, width = values[3 + axis], values[6 + axis]
    wind_replay:u32(warp + 4 + axis * 4, (center + width // 2) & 0xFFFFFFFF)
    wind_replay:u32(warp + 16 + axis * 4, (center - width // 2) & 0xFFFFFFFF)
    wind_replay:u32(warp + 0x58 + axis * 4, center & 0xFFFFFFFF)
  end
  wind_replay:u16(warp + 0x1C, 4422)
  wind_replay:u16(warp + 0x52, values[9])
  wind_replay:u32(0x020FB480, marker)
  wind_replay:u32(0x020FB484, 1)
  wind_replay:u32(marker + 4, 12)
  for index = 0, 5 do wind_replay:u32(marker + 8 + index * 4, values[16 + index] & 0xFFFFFFFF) end
  wind_replay:u16(marker + 0x20, values[22])
  wind_replay:u8(marker + 0x2C, 2)
  wind_replay:advance(55)
  wind_replay:advance(1, {V = true})
  wind_replay:advance(1, {J = true})
  wind_replay:advance(90)
  local started, steered
  for _, event in ipairs(wind_replay.utterances) do
    assert(not event.text:find("Could not start walking", 1, true), "The wind lookup failed during setup")
    if event.text:find("Walking to exit outside", 1, true) then started = true end
  end
  for _, event in ipairs(wind_replay.pad_writes) do
    local pad = event.pad
    if pad.Up or pad.Down or pad.Left or pad.Right then steered = true end
  end
  assert(started and steered, "Autowalk must steer to the verified wind entrance")
end
