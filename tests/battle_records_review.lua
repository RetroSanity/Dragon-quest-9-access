local replay = dofile("tests/ui_replay.lua")("mod")
local owner, focus = 0x02233000, 5
replay:records(function() return owner, focus, 1 end, function()
	return {"Alex's battle records", "12 : 05", "00 : 40", "<Y=5>Battle victories: <val_1>",
		"<Y=15>Wardrobe completion: <val_1>%", "", {123}, {42}}
end)
replay:u8(0x02109DA4, 2)
replay:u8(owner + 0xB10, 3)
replay:u8(owner + 0x74C, 8)
for i = 0, 7 do replay:u8(owner + 0x744 + i, i) end

local function heard(pattern)
	for _, utterance in ipairs(replay.utterances) do
		if utterance.text and utterance.text:find(pattern, 1, true) then return true end
	end
	return false
end
replay:advance(4)
assert(heard("Quest List, 6 of 8"))
replay.utterances = {}
replay:advance(4)
assert(not heard("Quest List"))
focus = 6
replay:advance()
assert(heard("Pals Past & Present, 7 of 8"))
focus = 7
replay:advance()
assert(heard("First Completion Records, 8 of 8"))
replay:advance(1, {I = true})
assert(heard("Alex's battle records"))
replay:advance()
replay:advance(1, {Down = true}, {Down = true})
assert(heard("Time spent playing, 12:05"))
replay:advance()
replay:advance(1, {Right = true}, {Right = true})
assert(heard("Wardrobe completion, 42 percent"))
replay:u32(owner + 0xB34, 1)
replay:advance()
replay.utterances = {}
replay:advance(1, {I = true})
assert(not heard("Alex's battle records"))
print("Battle Records focus, idle deduplication, stats review and child-page ownership passed.")
