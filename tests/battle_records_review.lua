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

local field, controller, task = 0x02130000, 0x02134000, 0x02134100
local popup, card, record, text = 0x02135000, 0x02135500, 0x02135800, 0x02135900
replay:u32(0x021D82E4, field)
replay:u32(field + 0x36FC, controller)
replay:u32(controller, task)
replay:u8(task, 0x29)
replay:u8(task + 2, 1)
replay:u32(task + 0x20, 3)
replay:u32(task + 0x1C, owner)
replay:u8(owner + 0xB10, 2)
replay:u32(owner + 0xB34, 0)
replay:u32(owner + 0xB08, popup)
replay:u32(owner + 0xB0C, card)
replay:u32(popup + 0x20, card)
replay:u32(popup + 0x24, 1)
replay:u8(popup + 0x432, 4)
replay:u16(popup + 0x438, 0x100)
replay:u32(popup + 4, 1)
replay:u32(popup + 8, record)
replay:u16(record, 100)
replay:u32(record + 4, text)
replay:text(text, "<ACTOR> earned <str_2>!")
replay:text(card + 0x0C, "Star Traveller")
replay:text(0x020F3888, "Alex")
replay.utterances = {}
replay:advance()
assert(heard("Alex earned Star Traveller!") and not heard("First Completion Records"))
replay.utterances = {}
replay:advance(4)
assert(not heard("Star Traveller"))
replay:u8(owner + 0xB10, 3)
replay:u32(owner + 0xB08, 0)
replay:advance()
assert(heard("First Completion Records"))
print("Battle Records award prompt owns focus until the root menu returns.")
