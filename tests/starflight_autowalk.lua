local replay = dofile("tests/ui_replay.lua")("mod")
local actor, stale_hero = 0x02210000, 0x02220000
local region, alternate = 20043, 20061
local function catalog_row(id, name, z)
	return ("%d\t%s\t0\t%d\t3\t-3,%d,3,%d,3,%d,3,%d,3,%d,-3,%d,-3,%d,-3,%d\n")
		:format(id, name, z, z-3, z-3, z-3, z+3, z+3, z+3, z+3, z-3)
end
replay:use_flight_catalog("DQ9-STARFLIGHT 1\n" ..
	catalog_row(region, "Slime Hill", 0) .. catalog_row(alternate, "Another landing", 22))
replay:u16(0x020FB3F0, 10100)
replay:text(0x020FB3FC, "S14M0100")
replay:u32(0x020F33E0, stale_hero)
replay:u32(stale_hero + 0x4C, 100 * 4096)
replay:u32(0x020F3708, actor)
replay:u8(actor + 0x19C, 1)
replay:u32(actor + 0x144, 491)
replay:u32(actor + 0x148, 204)
local function position(z)
	replay:u32(actor + 0x4C, math.floor(z * 4096) & 0xFFFFFFFF)
end
local function key(name)
	replay:advance(1, {[name] = true})
	replay:advance()
end
local function heard(text)
	for _, entry in ipairs(replay.utterances) do
		if entry.text and entry.text:find(text, 1, true) then return true end
	end
	return false
end
position(-5)
replay:advance(40)
assert(heard("Starflight Express, flying"))
key("W")
assert(heard("Cannot land here"))
key("V")
assert(heard("Exits, 2") and heard("landing in Slime Hill"))
position(21)
replay.utterances = {}
key("N")
assert(heard("landing in Another landing"))
replay.utterances = {}
key("N")
assert(heard("landing in Slime Hill"), "Flight destinations reordered during travel")
position(-5)
replay.utterances = {}
key("D")
assert(heard("Fly ") and heard("Press A over the landing"))
key("J")
assert(heard("Flying to landing in Slime Hill"))
position(-1)
replay:advance()
assert(not heard("Arrived"), "Geometric reach alone should not imply a valid contact")
replay:u16(actor + 0x114, (4 << 5) | (3 << 10))
replay:u16(actor + 0x116, 0x20)
position(-0.9)
replay:advance(2)
assert(heard("Arrived. Press A to land."), "Arrival needs the matching, live native contact")
for _, input in ipairs(replay.pad_writes) do
	assert(not input.pad.A and not input.pad.B, "Autowalk attempted to land")
end
print("Starflight directions, stable ordering, live arrival and manual landing passed.")
