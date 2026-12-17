local new = dofile("tests/ui_replay.lua")
local r = new("mod")
local renderer, card, bank = 0x02120000, 0x02126000, 0x02128000
local popup, selection = renderer + 0x90, 0x101
local record = bank + 260 * 24
local title, body = 0x0212A000, 0x0212A100
local function heard(text)
	for _, utterance in ipairs(r.utterances) do
		if utterance.text and utterance.text:find(text, 1, true) then return true end
	end
end
local function key(key, pad)
	r:advance(1, {[key] = true}, pad)
	r:advance()
end

r:u8(0x02109DA4, 1)
r:u32(0x0210781C, renderer + 0x400000)
r:u32(renderer + 0x1E20, renderer + 0x914)
r:u32(renderer + 0x98C, 1)
r:u32(renderer + 0x9A0, 6)
r:u8(renderer + 0x19BA, 1)
r:u32(popup + 0xBC, 2)
r:u8(popup + 0x233, 1)
r:u8(popup + 0x234, 1)
r:u8(popup + 0xB0, 1)
r:u32(popup + 0x28, 1)
r:u32(popup + 0x2C, 2)
r:advance(2)
assert(heard("Accept"))
r.utterances = {}
key("I")
assert(#r.utterances == 0, "An active offer must claim I while its card is loading")
r:u32(renderer + 0x8C, card)
r:u16(card + 0xD2, selection)
r:u32(card + 0x1C, bank)
r:u16(card + 0x20, 261)
r:u16(bank, 1)
r:u16(record, selection)
r:u32(record + 4, title)
r:u32(record + 8, body)
r:text(title, "A return visit")
r:text(body, "Bring <val_1> samples to the apprentice.")
r:advance(7)
assert(not heard("A return visit"), "An unexpanded description must wait for the native draw")
r:quest_offer(card, selection, "Bring three samples to the apprentice.")
r:advance(7)
assert(heard("001 A return visit"))
key("Down", {Down = true})
assert(heard("Bring three samples to the apprentice., 2 of 2"))
key("I")
assert(heard("Details closed."))
r:u32(popup + 0x3C, 1)
r:advance()
assert(heard("Decline"))
r:u8(popup + 0xB0, 0)
r:advance()

r = new("mod")
local menu, selector, window = 0x02148000, 0x0214A000, 0x0214A800
r:u8(0x02109DA4, 2)
r:u32(0x021D83AC, menu)
r:u16(menu + 0x1C28, 0x125C)
r:u32(menu + 0x1BB8, 37)
r:u32(menu + 0x1BC0, 1)
r:u32(menu + 4, selector)
r:u32(selector + 0xC, window)
r:u8(window + 0x3F, 1)
r:u32(0x021153A4, 2)
r:u32(0x021153C0, 1) -- Stale cursor from an unrelated question.
r:advance(4)
assert(heard("Yes") and not heard("No"))
r.utterances = {}
r:u8(selector + 0x14, 1)
r:advance(4)
assert(heard("No") and not heard("Yes"))
print("Field quest review and Quick Save native focus passed.")
