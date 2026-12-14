-- dq9-access.lua  -  Dragon Quest IX: Sentinels of the Starry Skies (US, ROM code YDQE)
-- A screen reader for BizHawk (melonDS core). Open this file from Tools > Lua Console.
--
-- WHAT IT READS OUT
--   * Every message box, page by page, with the speaker's name  (story, people, battle messages)
--   * Cursor menus: field menu, battle commands, spells, items, the bag, the church, and others
--     built the same way, plus the title screen
--   * Yes / No questions
--   * The place name whenever you enter a new area or room
--   * "Blocked" when you walk into a wall (can be switched off)
--   * People who come right next to you
--
-- KEYBOARD COMMANDS (play the game on your controller, or on the keyboard with Z X A S Q E, Enter
-- and the arrow keys; these other keys are the mod's)
--   R  repeat the last thing said            Ctrl (on its own)  stop speaking
--   W  where am I (area, room, position)     H  everyone's HP      M  everyone's MP
--   G  gold                                  I  repeat the last information window
--   O  read every option in the current menu
--   N  next nearby thing (people, doors you have used, your marks)
--   B  previous nearby thing                 D  directions to the selected thing again
--   J  walk to the thing you picked with N or B (any controller button stops it)
--   Shift+M  mark this spot, so you can find it again later
--   Page Down / Page Up          next / previous nearby thing in the category
--   Ctrl+Page Down / Page Up     next / previous category of nearby things
--   Ctrl+Home  the route to the thing picked      Ctrl+End  walk there (again to stop)
--   U  what everyone is wearing and holding   L  attributes one at a time (Shift+L back)
--   T  switch wall bump and "someone nearby" alerts on or off
--   C  capture a debug snapshot to dq9-access-log.txt (send me that file if something is silent)
--   K  list these keys
--
-- DIRECTIONS are given the way you walk: "up" means push up on the D-pad, "right" means push right.
-- The script turns the game's camera into those words for you, so they stay right even when the
-- camera is at an angle.
--
-- HOW IT WORKS (for whoever maintains this)
-- Everything here was found by running the US ROM and watching memory change. The game builds all
-- of its text as plain ASCII with small <TAG> codes before drawing it, so the script reads the
-- game's own finished words straight out of RAM:
--   0x0211819C  the message box text (pages separated by bytes 0D FF)
--   0x02115348  pointer to the start of the page on screen, 0x0211534C to its end
--   0x02118FFC  the menu markup buffer, e.g. "<CURSOR=1><N=0>Fight</N>\n<N=1>Examine</N>..."
--   0x020FB3FC  current map code, e.g. "M01M0100";  0x022A4266  map name shown on screen
--   0x020F33E0  pointer to the player object; position (fixed point /4096) at +0x44 +0x48 +0x4C
--   0x0210A134  camera position (x, y, z) - used to work out which way "up" is on screen
--   0x02107600  table of people/objects on the map, count at 0x02107680, position at +0x24
--   0x020F3888  first party record name; records are 0x964 bytes apart
--   0x020F6D48  gold;  0x020EF0E8  1 while a battle is running
-- Anything read from memory is checked before it is spoken; a check that fails stays silent.

------------------------------------------------------------------------------ settings ------
MOD_VERSION = "0.60"
MENU_DEBUG = false   -- true: log the menu buffer and look for the yes/no box in snapshots
WALK_DEBUG = false   -- true: log auto walk's route and position (in the speech log)
-- (what the mod last pressed for you, for that log)
if joypad and joypad.set and not JOYPAD_SET_REAL then
	JOYPAD_SET_REAL = joypad.set
	joypad.set = function(t) LAST_PAD = t return JOYPAD_SET_REAL(t) end
end
KEYS = {
	repeat_last = "R", stop = "", where = "W", party = "H", gold = "G", info = "I",
	options = "O", next_thing = "N", prev_thing = "B", directions = "D", mark = "M", mp = "M",
	alerts = "T", capture = "C", help = "K", equipment = "U", walk = "J", stats = "L", category = "V", route = "P", beacon = "F", guide = "Y",
}
SAY_POSITION_IN_MENUS = true   -- add "2 of 6" after a menu option
ALERTS_ON = true               -- wall bumps
NEARBY_ALERTS = false          -- people and monsters coming close (true: say them)
SCENE_DESC_ON = false          -- (scene description: taken out on request; the movies are still described)
DIR = ACCESS_DIR or (DQIX_PC and "access/" or "")   -- the mod's folder (the PC game says where it is)
-- the mod's sounds (Mod settings, at the end of the Misc. menu; kept in dq9-access-settings.txt)
WALK_BEEP_ON = true
WALK_BEEP_VOL = 6              -- 0 to 10
BEACON_VOL = 8                 -- 0 to 10
TURN_CHIME_ON = true
TURN_SPEECH_ON = false         -- the beacon says each turn of the way ("then 5 steps left")
BUMP_SOUND_ON = true           -- a thud from the way you pushed when you walk into something
PLACES_FILE = DIR .. "dq9-access-places.txt"
LOG_FILE = DIR .. "dq9-access-log.txt"

------------------------------------------------------------------------------ memory --------
BASE, SIZE = 0x02000000, 0x400000
local function inram(a, n) return a and a >= BASE and a + (n or 1) <= BASE + SIZE end
local function u8(a)  if not inram(a, 1) then return 0 end return mainmemory.read_u8(a - BASE) end
local function u16(a) if not inram(a, 2) then return 0 end return mainmemory.read_u16_le(a - BASE) end
local function u32(a) if not inram(a, 4) then return 0 end return mainmemory.read_u32_le(a - BASE) end
local function s32(a) if not inram(a, 4) then return 0 end return mainmemory.read_s32_le(a - BASE) end

-- read_bytes_as_array is 1-based in BizHawk; this also copes if a build hands back 0-based.
local function read_bytes(a, n)
	if not inram(a, n) then return {} end
	local t = mainmemory.read_bytes_as_array(a - BASE, n)
	if t[0] ~= nil then
		local o = {}
		for i = 0, n - 1 do o[i + 1] = t[i] end
		return o
	end
	return t
end

-- The PC version can hand over a run of memory as a string and search memory itself, which is
-- far quicker than reading byte by byte (scans that took a frame or more no longer stutter).
FAST_MEM = mainmemory.read_string ~= nil and mainmemory.find_u32 ~= nil
function mem_str(a, n)
	if not inram(a, n) then return "" end
	if FAST_MEM then return mainmemory.read_string(a - BASE, n) end
	local parts = {}
	for off = 0, n - 1, 4096 do
		local t = read_bytes(a + off, math.min(4096, n - off))
		for i = 1, #t, 1024 do parts[#parts + 1] = string.char(table.unpack(t, i, math.min(i + 1023, #t))) end
	end
	return table.concat(parts)
end
-- the 4-byte-aligned addresses in a range holding a value
function find_words(from, len, value, max)
	local out = {}
	if not inram(from, len) then return out end
	if FAST_MEM then
		for _, o in ipairs(mainmemory.find_u32(from - BASE, len, value, max or 4096)) do out[#out + 1] = o + BASE end
		return out
	end
	local b0, b1, b2, b3 = value & 0xFF, (value >> 8) & 0xFF, (value >> 16) & 0xFF, (value >> 24) & 0xFF
	for off = 0, len - 4, 4096 do
		local t = read_bytes(from + off, math.min(4096, len - off))
		for i = 1, #t - 3, 4 do
			if t[i] == b0 and t[i + 1] == b1 and t[i + 2] == b2 and t[i + 3] == b3 then
				out[#out + 1] = from + off + i - 1
				if max and #out >= max then return out end
			end
		end
	end
	return out
end
-- the aligned addresses x in a range whose word points at x + rel (a structure's pointer back
-- into itself)
function find_selfptr(from, len, rel, max)
	local out = {}
	if not inram(from, len) then return out end
	if FAST_MEM then
		for _, o in ipairs(mainmemory.find_rel(from - BASE, len, rel & 0xFFFFFFFF, max or 4096)) do out[#out + 1] = o + BASE end
		return out
	end
	for off = 0, len - 4, 4096 do
		local t = read_bytes(from + off, math.min(4096, len - off))
		for i = 1, #t - 3, 4 do
			local x = from + off + i - 1
			if t[i + 3] == 0x02 and t[i] + t[i + 1] * 256 + t[i + 2] * 65536 + 0x02000000 == x + rel then
				out[#out + 1] = x
				if max and #out >= max then return out end
			end
		end
	end
	return out
end

-- A zero-terminated string, raw bytes kept (the game's control codes use bytes like 0xFF).
local function cstring(a, maxlen)
	maxlen = maxlen or 600
	if FAST_MEM then
		if a and a >= BASE and a < BASE + SIZE then
			local s = mainmemory.read_string(a - BASE, math.min(maxlen, BASE + SIZE - a))
			local z = s:find("\0", 1, true)
			return z and s:sub(1, z - 1) or s
		end
		return ""
	end
	local parts, got = {}, 0
	while got < maxlen do
		local n = math.min(64, maxlen - got)
		local t = read_bytes(a + got, n)
		if #t == 0 then break end
		local stop
		for i = 1, #t do if t[i] == 0 then stop = i break end end
		if stop then
			if stop > 1 then parts[#parts + 1] = string.char(table.unpack(t, 1, stop - 1)) end
			break
		end
		parts[#parts + 1] = string.char(table.unpack(t, 1, #t))
		got = got + n
	end
	return table.concat(parts)
end

local function printable(s)
	return s ~= "" and not s:find("[^%w%s%p]")
end

------------------------------------------------------------------------------ speech --------
-- This project's EmuHawk build provides a global `speech` table: speech.say(text, interrupt) and
-- speech.stop(). interrupt true cuts off what is being said; false queues behind it.
local last_said, frame = "", 0
SPEECH_LOG = DIR .. "dq9-access-speech.txt"
local speech_log_on = false   -- turned on when a file called dq9-access-debug.txt is in this folder
do local f = io.open(DIR .. "dq9-access-debug.txt", "r") if f then speech_log_on = true f:close() end end
-- (kept open, not opened and closed for every line, and started afresh once it gets big: the
-- old one had grown to 7 MB, and a virus checker can look the whole file through each time it
-- is closed)
do
	if speech_log_on then
		local f = io.open(SPEECH_LOG, "r")
		local size = f and f:seek("end") or 0
		if f then f:close() end
		if size > 1500000 then
			os.remove(SPEECH_LOG .. ".old")
			os.rename(SPEECH_LOG, SPEECH_LOG .. ".old")
		end
	end
end
SPEECH_LOG_FILE = nil
local function log_line(text)
	if not speech_log_on then return end
	if not SPEECH_LOG_FILE then SPEECH_LOG_FILE = io.open(SPEECH_LOG, "a") end
	local f = SPEECH_LOG_FILE
	if f then f:write(os.date("%H:%M:%S "), text, "\n") f:flush() end
end
-- DLG_SPOKEN_FRAME: when a message was last read; USER_INPUT_FRAME: when you last pressed a
-- button or key. Something that comes up on its own after a message (the options, a yes or no,
-- a window) waits for the message to finish instead of cutting it off.
DLG_SPOKEN_FRAME, USER_INPUT_FRAME, LAST_SAY_FRAME, SKILL_UI_FRAME = -1000, -1000, -1000, -1000
local function say(text, interrupt)
	if not text or text == "" then return end
	-- (following another player: each short walk after them goes without a word)
	if FOLLOW and (text:find("^Walking to") or text:find("^Arrived at") or text:find("^In front of") or text == "Stopped.") then return end
	-- (Zoom or a chimaera wing: the ship moves with you, to the water by where you arrive)
	if SHIP_ZOOMED and (text:find("casts Zoom", 1, true) or text:lower():find("chimaera wing", 1, true)) then pcall(SHIP_ZOOMED) end
	-- (at sea the auto walk sails)
	if SAILING_NOW and SAILING_NOW() then text = text:gsub("^Walking to", "Sailing to"):gsub("^Walking onto", "Sailing onto") end
	-- (the same words twice in a moment with no button pressed in between: a question read from
	-- the message box and again from its window, as at Porth Llaffan's church)
	if text == LAST_SAY_TEXT and frame - LAST_SAY_FRAME < 90 and USER_INPUT_FRAME < LAST_SAY_FRAME then return end
	LAST_SAY_TEXT = text
	LAST_SAY_FRAME = frame
	-- (a level up's skill points screen: an auto walk must not start again over it, as its
	-- presses would move the points about)
	if text:find("skill point", 1, true) then SKILL_UI_FRAME = frame end
	if interrupt ~= false and frame - DLG_SPOKEN_FRAME < 600 and USER_INPUT_FRAME < DLG_SPOKEN_FRAME then interrupt = false end
	-- something that came up in the same moment and was waiting its turn (the sample of a
	-- speech style) is said again after this rather than cut off
	-- (both came up by themselves, with no button pressed in between: the question in the
	-- message box and the list under it. Say this one after it instead of cutting it off and
	-- saying it again. After a button press the new line cuts in as usual.)
	local requeue = nil
	if interrupt ~= false and say_queued_text and say_queued_text ~= text and frame - say_queued_frame <= 30 then
		if USER_INPUT_FRAME < say_queued_frame then interrupt = false end
	end
	-- the same line waiting its turn twice in a moment (said again after being cut off, then
	-- asked for again) is said once
	if interrupt == false and text == say_last_queued and frame - (say_last_queued_frame or -1000) < 60 then return end
	if interrupt == false then say_queued_text, say_queued_frame = text, frame else say_queued_text = nil end
	if interrupt == false then say_last_queued, say_last_queued_frame = text, frame end
	if requeue then say_last_queued, say_last_queued_frame = requeue, frame end
	last_said = text
	if text:match("%?$") and not text:find("^Yes or no") then QUESTION_FRAME, QUESTION_TEXT = frame, text end
	if mon_note_said then pcall(mon_note_said, text) end
	if guide_hear then pcall(guide_hear, text) end
	console.log(text)
	log_line((interrupt == false and "+ " or "! ") .. text)
	if speech and speech.say then
		pcall(function() speech.say(text, interrupt ~= false) end)
		if requeue then pcall(function() speech.say(requeue, false) end) log_line("+ " .. requeue) end
	end
end
local function queue(text) say(text, false) end
local function stop_speech() if speech and speech.stop then pcall(function() speech.stop() end) end end

------------------------------------------------------------------------------ text ----------
-- The game's font has named glyphs written as <tags>. These are the ones that stand for characters.
GLYPH = {
	["1"] = "'", ["11"] = '"', [","] = ",", ["-"] = "-", ["/"] = "/", ["]"] = "[", ["..."] = "...",
	["_,"] = ",", [":"] = ":", [";"] = ";", ["%"] = "%", ["?"] = "?", ["!"] = "!", ["_%_"] = "%",
	["_66"] = '"', ["_99"] = '"', ["66_"] = '"', ["99_"] = '"', ["DE66"] = '"', ["DE99"] = '"',
	["_6"] = "'", ["_9"] = "'", ["6_"] = "'", ["9_"] = "'", ["6"] = "'", ["9"] = "'",
	["!_"] = "!", ["?_"] = "?", [",_"] = ",", [":_"] = ":", [";_"] = ";", ["%_"] = "%",
	["..._"] = "...", ["_,,"] = ",", [",,_"] = ",", ["^?"] = "?", ["_^?"] = "?", ["_^!"] = "!",
	["^?_"] = "?", ["^!_"] = "!", ["ss"] = "ss", ["ae"] = "ae", ["AE"] = "AE", ["x"] = " times ",
	["G"] = " gold", ["E"] = "E", ["A"] = "A", ["heart"] = " heart ", ["star"] = " star ",
	["blackstar"] = " star ", ["music"] = " ", ["deg"] = " degrees", ["degree"] = " degrees",
	["c"] = "(c)", ["R"] = "(R)", ["+-"] = "+/-", ["r_arrow"] = " to ", ["l_arrow"] = " to ",
}

local function tag_text(tag)
	local g = GLYPH[tag]
	if g then return g end
	local letter = tag:match("^[`'%^:~,](%a)$")          -- accented letters such as <^a> in Grace
	if letter then return letter end
	return " "                                          -- layout tags (<X=74>, <PLTT=3>, <N=0> ...)
end

-- Turn game markup or a message into something a speech engine reads well.
local function clean(s)
	if not s or s == "" then return "" end
	-- control codes are a byte and 255: new line, wait, end ... (also ones above 31, such as
	-- the jingle of finding something, "K" or "<" and 255, which used to be read out)
	s = s:gsub("[\1-\254]\255", " ")
	s = s:gsub("\\n", " "):gsub("[\r\n]", " ")
	s = s:gsub("<([^<>]*)>", tag_text)
	s = s:gsub("^%s*//(.-)//%s*", "%1: ")                -- "//Aquila// text" -> "Aquila: text"
	s = s:gsub("//(.-)//", "%1: ")
	s = s:gsub("^%s*%*:%s*", "")                        -- "*:" marks an unnamed speaker
	s = s:gsub("%s*%*:%s*", " ")
	s = s:gsub("[\128-\255]", "")
	s = s:gsub("[\1-\31]", "")
	s = s:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
	s = s:gsub(" ([,%.!%?])", "%1")
	s = s:gsub(":,%s*", ": ")                             -- "Erinn:,Guardian" (a pause after the name)
	return s
end

clean_text_g = clean
------------------------------------------------------------------------------ state ---------
local pad_prev, last_button_frame = {}, -1000
local last_button_name, battle_menu_said, battle_round, round_phase = nil, {}, 0, 0
local held_dir = nil
local last_dialogue_frame = -1000
local last_menu_frame = -1000
local last_menu_spoken = -1000
-- A battle is running while the game holds a battle object in the second actor slot.
-- 1 = walking about, 3 = a battle waiting for your command, 4 = a battle turn playing out
-- (the phase byte can stay at 3 after a story battle, as after Barbarus's attack on the way to
-- Wormwood Creek; the word at 0x0210876C says the field's code is loaded, so no battle then)
local function battle_phase()
	if mainmemory.read_u32_le(0x0210876C - 0x02000000) == 0x00ECC080 then return 0 end
	return mainmemory.read_u8(0x02109DA6 - 0x02000000)
end
local function in_battle() local p = battle_phase() return p >= 2 and p <= 8 end

-- Monster letters in a battle's target lists. The game's list shows each group as a name and a
-- count ("Slime x1", "Cruelcumber x1", "Slime x1"), while its messages call them slime A, slime B.
-- The letters go to the monsters of a kind in the order of the groups, so the first list of a
-- battle gives every kind its letters; "Slime A is defeated" takes a letter away, and the
-- groups left keep the letters still standing, in order.
mon = { total = nil, dead = {} }
function mon_reset() if mon.total then mon.total, mon.dead = nil, {} end end
MON_LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
function mon_note_said(text)
	if not mon.total or not in_battle() then return end
	local low = text:lower()
	for kind, n in pairs(mon.total) do
		if n > 1 then
			for i = 1, n do
				local l = MON_LETTERS:sub(i, i)
				local who = kind .. " " .. l:lower()
				local at = low:find(who, 1, true)
				if at and low:sub(at + #who):match("^ is defeated") or (at and low:sub(at + #who):match("^ is killed")) then
					mon.dead[kind .. "|" .. l] = true
				end
			end
		end
	end
end
function mon_letters_text(name, list)
	if #list == 1 then return name .. " " .. list[1] end
	return name .. " " .. table.concat(list, ", ", 1, #list - 1) .. " and " .. list[#list]
end
-- items: the parsed menu (by index); m: its markup. Rewrites the group names in place.
function mon_label_list(items, m)
	if not in_battle() or not m:find("<x>", 1, true) then return end
	local groups = {}
	local keys = {}
	for k in pairs(items) do if type(k) == "number" and k >= 0 and k < 16 then keys[#keys + 1] = k end end
	table.sort(keys)
	for _, i in ipairs(keys) do
		local it = items[i]
		local name, n = it.text:match("^(.-)%s+times%s+(%d+)$")
		if not name then return end                                -- not a list of monsters
		groups[#groups + 1] = { it = it, name = name, kind = name:lower(), n = tonumber(n) }
	end
	if #groups == 0 then return end
	mon.total = mon.total or {}
	local now = {}
	for _, g in ipairs(groups) do now[g.kind] = (now[g.kind] or 0) + g.n end
	for kind, c in pairs(now) do
		local dead = 0
		for i = 1, mon.total[kind] or 0 do if mon.dead[kind .. "|" .. MON_LETTERS:sub(i, i)] then dead = dead + 1 end end
		if c > (mon.total[kind] or 0) - dead then mon.total[kind] = c + dead end   -- first look, or more arrived
	end
	local standing = {}
	for kind, n in pairs(mon.total) do
		local l = {}
		for i = 1, n do local c = MON_LETTERS:sub(i, i) if not mon.dead[kind .. "|" .. c] then l[#l + 1] = c end end
		standing[kind] = l
	end
	-- (each monster's place among all of them, for reading one at a time: "Chimaera B, 2 of 3")
	local all, before = 0, {}
	for gi, g in ipairs(groups) do before[gi] = all all = all + g.n end
	for gi, g in ipairs(groups) do g.it.mfirst, g.it.mtotal, g.it.mcount = before[gi], all, g.n end
	for _, g in ipairs(groups) do
		if (mon.total[g.kind] or 0) > 1 then
			local take = {}
			for _ = 1, g.n do take[#take + 1] = table.remove(standing[g.kind], 1) end
			g.it.text = mon_letters_text(g.name, take)
			g.it.letters, g.it.mname = take, g.name
		elseif g.n == 1 then
			g.it.text = g.name
		end
		g.it.mname = g.it.mname or g.name
	end
end
-- One monster of the target list, on its own: the one the arrow is on in a group, with its place
-- among all the monsters. Read instead of the whole group ("Chimaera A and B").
function mon_one_text(it)
	if not it or not it.mtotal then return nil end
	local sub = 0
	if it.letters and #it.letters > 1 then
		sub = mainmemory.read_u32_le(TARGET_SUB - 0x02000000)
		if sub >= #it.letters then sub = 0 end
	end
	local name = it.mname or it.text
	if it.letters and it.letters[sub + 1] then name = name .. " " .. it.letters[sub + 1] end
	if it.mtotal > 1 then return name .. ", " .. (it.mfirst + sub + 1) .. " of " .. it.mtotal end
	return name
end

-- Picking which one of a group to attack (left and right move the arrow between "Slime A" and
-- "Slime B" while the list shows the group): the game keeps the one picked, counted within the
-- group, here. Say each one as the arrow moves.
TARGET_SUB = 0x02395354
tgt_watch = { key = nil, sub = nil }
function watch_target_sub(items, cursor, raw)
	if not in_battle() then tgt_watch.key = nil return end
	-- (the buffer can show another window between frames: the list is gone only after a while)
	local c = raw:find("<x>", 1, true) and tonumber(raw:match("<CURSOR=(%d+)>") or "")
	if not c then
		if frame - (tgt_watch.seen or -1000) > 90 then tgt_watch.key = nil end
		if not tgt_watch.key then return end
		c, raw = tgt_watch.c, tgt_watch.raw
	end
	tgt_watch.seen, tgt_watch.c, tgt_watch.raw = frame, c, raw
	-- the group the list's cursor is on, from the list itself (the menu reader may not have
	-- taken this list in yet: just after the mod starts, say)
	local it = items and items[c]
	if not (it and it.letters) then
		local name, n
		for idx, body in raw:gmatch("<N=(%d+)>(.-)</N>") do
			if tonumber(idx) == c then name, n = body:match("^(.-)<X=%d+><x>%s*(%d+)") end
		end
		n = tonumber(n or "")
		if not name or not n or n < 2 then return end
		local letters = {}
		for i = 1, n do letters[i] = MON_LETTERS:sub(i, i) end
		it = { text = name .. " x" .. n, letters = letters, mname = name }
	end
	if #it.letters < 2 then return end
	local sub = mainmemory.read_u32_le(TARGET_SUB - 0x02000000)
	if sub > 25 then return end
	local key = it.text .. "|" .. c
	if tgt_watch.key ~= key then tgt_watch.key, tgt_watch.sub = key, sub return end
	if sub ~= tgt_watch.sub then
		tgt_watch.sub = sub
		local l = it.letters[sub + 1]
		if l then
			local pos = it.mtotal and it.mtotal > 1 and (", " .. (it.mfirst + sub + 1) .. " of " .. it.mtotal) or ""
			say(it.mname .. " " .. l .. pos, true)
		end
	end
end
-- menu state lives here because the message reader resets it
MENU = 0x02118FFC
local menu_raw_seen, menu_seen_count = "", 0
local menu_raw_done, menu_sig, menu_cursor = "", "", -1
local menu_items, menu_title = {}, nil
local last_info, last_info_frame, last_info_title = "", -1000, nil
-- A window filling in line by line ("retro +9 Exp." then "retro +9 Exp. lebon +4 Exp."): the new
-- part only, compared word by word (the spacing round the numbers can differ); nil if it is not
-- the last window grown
function info_growth(body)
	if frame - last_info_frame >= 300 then return nil end
	local function words(x) local w = {} for t in x:gmatch("[^%s]+") do w[#w + 1] = (t:gsub("[%.,]+$", "")) end return w end
	local pw, bw = words(last_info_body or ""), words(body)
	if #pw == 0 or #bw <= #pw then return nil end
	for i = 1, #pw do if pw[i] ~= bw[i] then return nil end end
	local rest = {}
	for t in body:gmatch("[^%s]+") do rest[#rest + 1] = t end
	return table.concat(rest, " ", #pw + 1)
end

local function pad_state()
	local ok, j = pcall(function() return joypad.get() end)
	if not ok or type(j) ~= "table" then return {} end
	local function b(n) return j[n] == true or j["P1 " .. n] == true end
	return { up = b("Up"), down = b("Down"), left = b("Left"), right = b("Right"),
	         a = b("A"), b = b("B"), x = b("X"), y = b("Y"), l = b("L"), r = b("R"),
	         start = b("Start"), select = b("Select") }
end

------------------------------------------------------------------------------ dialogue ------
DLG = 0x0211819C
PAGE_START, PAGE_END = 0x02115348, 0x0211534C
local dlg_last_raw, dlg_last_page, dlg_last_text = "", -1, ""

-- Pages end at a page break (13), a yes or no question (4: what follows are the answers, each
-- ending with 1) or the end of a message (1).
-- (10: the inn's and shops' yes or no box comes after the question; what follows is the answer's)
PAGE_ENDS = { [13] = true, [4] = true, [1] = true, [10] = true }
local function split_pages(raw)
	local pages, from = {}, 1
	local i = 1
	while i < #raw do
		local b, n = raw:byte(i), raw:byte(i + 1)
		if n == 255 and PAGE_ENDS[b] then
			if i > from then pages[#pages + 1] = { from, i - 1 } end
			from = i + 2
			i = i + 2
		elseif n == 255 and (b == 0x14 or b == 0x15) and i > from + 1 then
			-- the start of the answer to a yes or no (20 for yes, 21 for no): the other answer
			-- before it is not part of it (the page starts at the code, where the game points)
			pages[#pages + 1] = { from, i - 1 }
			from = i
			i = i + 2
		else
			i = i + 1
		end
	end
	if from <= #raw then pages[#pages + 1] = { from, #raw } end
	if #pages == 0 then pages[1] = { 1, #raw } end
	return pages
end

local dlg_sig = nil
local on_new_message = nil     -- set further down: learns who you talked to
local experience_fix = nil     -- set further down: puts the amount into "receives some experience"
local function read_dialogue()
	-- Cheap check first: the first bytes and the page pointers change whenever anything does
	-- (the game also blanks the buffer for a frame between messages).
	local head = mem_str(DLG, 48)
	local sig = head .. ":" .. u32(PAGE_START) .. ":" .. u32(PAGE_END)
	if sig == dlg_sig then return end
	dlg_sig = sig
	local raw = cstring(DLG, 1200)
	if raw == "" then dlg_last_raw, dlg_last_page = "", -1 return end
	local pages = split_pages(raw)
	local offset = u32(PAGE_START) - DLG             -- 0-based byte offset of the page on screen
	local idx = 1
	if offset > 0 and offset < #raw then
		for k, p in ipairs(pages) do if offset + 1 >= p[1] then idx = k end end
	end
	if raw == dlg_last_raw and idx == dlg_last_page then return end
	local new_message = raw ~= dlg_last_raw
	dlg_last_raw, dlg_last_page = raw, idx
	if new_message then menu_sig = "" msg_serial = (msg_serial or 0) + 1 end   -- the next menu after a new message is news
	-- a shopkeeper greeting you again: the Buy / Sell menu that follows is news even if it looks
	-- the same as last time (the game leaves the old menu in memory, so only these lines re-arm it)
	if new_message then
		local low = clean(raw):lower()
		if low:find("welcome", 1, true) or low:find("anything else", 1, true) or low:find("help you", 1, true)
			or low:find("what can i do", 1, true) then
			dialogue_serial = (dialogue_serial or 0) + 1
		end
	end
	local p = pages[idx]
	-- a message that ends in a list of choices (<ADD>, "\x0A\xFF"): the list is news even if
	-- it is the same as the last time it was up, so let the screen reader say it again
	if idx == #pages and raw:find("\x0A\xFF", 1, true) then UI_SAID_RESET = frame end
	local text = clean(raw:sub(p[1], p[2]))
	if text == "" then return end
	-- the same words written again with different control codes are not a new message
	if new_message and text == dlg_last_text and frame - last_dialogue_frame < 180 then last_dialogue_frame = frame return end
	dlg_last_text = text
	-- Pressing a button to get here means you want it now; a message that arrives on its own
	-- (battle messages, cut scenes) waits its turn behind whatever is being said.
	local pressed_recently = frame - last_button_frame < 45
	if new_message and experience_fix then text = experience_fix(text) end
	if new_message and heal_note then text = heal_note(text) end
	-- an information window (experience, attributes going up) that just came up is not cut off
	if new_message and (not pressed_recently or frame - last_info_frame < 90) then queue(text) else say(text, true) end
	DLG_SPOKEN_FRAME = frame
	if new_message and pressed_recently and on_new_message and not in_battle() and frame - last_dialogue_frame > 30 then
		pcall(on_new_message, text, clean(raw))
	end
	last_dialogue_frame = frame
end

------------------------------------------------------------------------------ menus ---------

MONTHS = { JAN = "January", FEB = "February", MAR = "March", APR = "April", MAY = "May", JUN = "June",
	JUL = "July", AUG = "August", SEP = "September", OCT = "October", NOV = "November", DEC = "December" }
-- a value shown in a menu, as words: "???" is something not chosen yet, months in full
function menu_value_words(v)
	if v:match("^%?+$") then return "not set" end
	v = v:gsub("%f[%a](%u%u%u)%f[%A]", function(m) return MONTHS[m] or m end)
	return v
end
local function parse_menu(m)
	local items = {}
	for s, idx, e in m:gmatch("()<N=(%d+)>()") do items[#items + 1] = { s = s, idx = tonumber(idx), e = e } end
	for k, it in ipairs(items) do
		local nxt = items[k + 1] and items[k + 1].s or #m + 1
		local seg = m:sub(it.e, nxt - 1)
		local nl = seg:find("\\n", 1, true) or seg:find("\n", 1, true)
		if nl then seg = seg:sub(1, nl - 1) end
		-- a number drawn after the item (how many there are in the bag): "Horse manure, 5"
		seg = seg:gsub("^(.-)</N>%s*<XR=%d+>([^<]*)</XR>", "%1</N>, %2")
		-- a column of values drawn beside the list (<XY=x,y>value ...) is not part of the item
		local side = seg:find("<XY=", 1, true) or seg:find("<LINE", 1, true)
		if side then seg = seg:sub(1, side - 1) end
		it.text = clean(seg)
		if it.text == "???" then it.text = "??? (keep it secret)" end
		if it.text:match("^%-%-%-+$") then it.text = "none" end            -- (no tactics set: dashes)
		-- a name written just before the item (Tactics: each party member, then their tactics)
		local label = m:sub(math.max(1, it.s - 60), it.s - 1):match("<PLTT=%d+>([^<>]+)<X=%d+><PLTT=%d+>$")
		if label and printable(clean(label)) then it.text = clean(label) .. ": " .. it.text end
		local before = m:sub(math.max(1, it.s - 10), it.s - 1)
		it.disabled = before:find("<PLTT=3>", 1, true) ~= nil
	end
	local by_index, count = {}, 0
	for _, it in ipairs(items) do
		if not by_index[it.idx] then by_index[it.idx] = it count = count + 1 end
	end
	-- the column of values beside a list (Profile Settings: Location ... Europe, Birthday ...
	-- 1 JAN 2000): one value for each item from the top, read with the item
	if #items > 0 then
		local last = items[#items].s
		local vals, starts = {}, {}
		for p in m:gmatch("()<XY=%d+,%d+>") do if p > last then starts[#starts + 1] = p end end
		for k, p in ipairs(starts) do
			local stop = starts[k + 1] or #m + 1
			local v = clean(m:sub(p, stop - 1))
			vals[#vals + 1] = v
		end
		if #vals >= 2 and #vals >= count - 1 and #vals <= count then
			local order = {}
			for i, it in pairs(by_index) do order[#order + 1] = i end
			table.sort(order)
			for k, v in ipairs(vals) do
				local it = by_index[order[k]]
				if it and v ~= "" then it.text = it.text .. ": " .. menu_value_words(v) end
			end
		end
	end
	local title = m:match("<TITLE=%d+>(.-)</TITLE>")
	return by_index, count, title and clean(title) or nil
end
parse_menu_g = parse_menu
-- Number pickers (the birthday in Profile Settings: Day, Month, Year): the menu buffer holds only
-- the one picked, as "<N=0>value</N><XY=..>Day". A number is a message variable (<val_1>), whose
-- value the game keeps at 0x02115BA0 + 4 * n.
MSG_VALS = 0x02115BA0
spin = { label = nil, value = nil, frame = -1000 }
function watch_spinner()
	if frame % 2 ~= 0 then return end
	local m = cstring(MENU, 200)
	local v, label = m:match("^[^\n]-<N=0>(.-)</N>.-<XY=%d+,%d+>([%a ]+)$")
	if not v or m:find("<CURSOR=", 1, true) or m:find("<TITLE=", 1, true) or #label > 14 then
		if spin.label and frame - spin.frame > 30 then spin.label, spin.value = nil, nil end
		return
	end
	spin.frame = frame
	local n = v:match("<val_(%d+)>")
	local value
	if n then value = tostring(u32(MSG_VALS + 4 * tonumber(n))) else value = menu_value_words(clean(v)) end
	if label ~= spin.label then
		local first = spin.label == nil
		spin.label, spin.value = label, value
		say(label .. ": " .. value .. (first and ". Up and down change it, left and right go to the next one, A when done." or ""), true)
	elseif value ~= spin.value then
		spin.value = value
		say(value, true)
	end
end

-- MP costs. The game keeps its spells and abilities in tables of 0x3C-byte records: a pointer
-- to the name (+0) and the MP cost (+8, 255 for "all your MP"). The spells you can cast outside
-- battle are always at 0x02304E38; the full list is only loaded for a battle, somewhere near
-- 0x02358000, so that one is looked for when a battle starts. Costs never change, so once read
-- they are kept by name.
SPELL_TABLE_FIELD = 0x02304E38
spell_cost = {}
-- What a spell or ability does: its number is +4 in its record (the low 10 bits), and the game
-- keeps a table of (number, pointer to its description) pairs, starting with 0 and "DUMMY",
-- in its help text, near 0x0211E394.
spell_id = {}
function spell_desc_table()
	if SPELL_DESC_T and u32(SPELL_DESC_T) == 0 and cstring(u32(SPELL_DESC_T + 4), 6) == "DUMMY" then return SPELL_DESC_T end
	SPELL_DESC_T, SPELL_DESC_MAP = nil, nil
	local from, len = 0x02100000, 0x40000
	local s = mem_str(from, len)
	local i = s:find("\0DUMMY\0", 1, true)
	while i do
		local p = from + i
		local pat = string.char(0, 0, 0, 0, p & 0xFF, (p >> 8) & 0xFF, (p >> 16) & 0xFF, (p >> 24) & 0xFF)
		local j = s:find(pat, 1, true)
		if j then SPELL_DESC_T = from + j - 1 return SPELL_DESC_T end
		i = s:find("\0DUMMY\0", i + 1, true)
	end
	return nil
end
function spell_desc_of(name)
	if not name or name == "" then return nil end
	local id = spell_id[name:lower()]
	if not id then return nil end
	local t = spell_desc_table()
	if not t then return nil end
	if not SPELL_DESC_MAP then
		SPELL_DESC_MAP = {}
		local a = t
		for _ = 1, 600 do
			local k, p = u32(a), u32(a + 4)
			if k > 0x3FF or not inram(p, 2) then break end
			SPELL_DESC_MAP[k] = p
			a = a + 8
		end
	end
	local p = SPELL_DESC_MAP[id]
	if not p then return nil end
	local d = clean(cstring(p, 200))
	if d == "" or d == "DUMMY" then return nil end
	return d
end
costscan = { co = nil, battle = false, addr = nil, first = nil }
function learn_cost_table(a)
	local function rec_ok(r)
		local p = u32(r)
		return inram(p, 2) and u8(p) >= 0x20 and u8(p) < 0x7F
	end
	-- back to the first record (records with no name have a pointer to an empty string)
	local guard = 0
	while guard < 1000 and inram(u32(a - 0x3C), 1) do a, guard = a - 0x3C, guard + 1 end
	local n, first = 0, nil
	guard = 0
	while guard < 1000 and inram(u32(a), 1) do
		if rec_ok(a) then
			local name = cstring(u32(a), 40):lower()
			local c = u8(a + 8)
			if not first then first = a end
			if name ~= "" and (spell_cost[name] == nil or (spell_cost[name] == 0 and c > 0)) then spell_cost[name] = c end
			if name ~= "" and not spell_id[name] then spell_id[name] = u16(a + 4) & 0x3FF end
			if c > 0 then n = n + 1 end
		end
		a, guard = a + 0x3C, guard + 1
	end
	return n, first
end
function cost_table_looks_right(a)
	local p1, p2, p3 = u32(a), u32(a + 0x3C), u32(a + 0x78)
	return inram(p1, 1) and p2 - p1 > 0 and p2 - p1 < 64 and p3 - p2 > 0 and p3 - p2 < 64
end
function costscan_run()
	-- still where it was in the last battle?
	if costscan.addr and cost_table_looks_right(costscan.addr) and u32(costscan.addr) == costscan.first then
		learn_cost_table(costscan.addr)
		return
	end
	local from, len = 0x02300000, 0x100000
	for off = 0, len - 4096, 4096 do
		if coroutine.isyieldable() and off % 8192 == 0 then coroutine.yield() end
		local t = read_bytes(from + off, 4096)
		for i = 1, 4096 - 0x7C, 4 do
			if t[i + 3] == 0x02 and t[i + 0x3F] == 0x02 and t[i + 0x7B] == 0x02 and t[i + 2] < 0x40 then
				local p1 = t[i] + t[i + 1] * 256 + t[i + 2] * 65536
				local p2 = t[i + 0x3C] + t[i + 0x3D] * 256 + t[i + 0x3E] * 65536
				local p3 = t[i + 0x78] + t[i + 0x79] * 256 + t[i + 0x7A] * 65536
				if p2 - p1 > 0 and p2 - p1 < 64 and p3 - p2 > 0 and p3 - p2 < 64 then
					local a = from + off + i - 1
					-- the battle list starts with "Attack"
					local b, guard = a, 0
					while guard < 1000 and inram(u32(b - 0x3C), 1) do b, guard = b - 0x3C, guard + 1 end
					if cstring(u32(b), 8) == "Attack" then
						local n, first = learn_cost_table(b)
						if n >= 20 then costscan.addr, costscan.first = first, u32(first) return end
					end
				end
			end
		end
	end
end
function spell_cost_tick()
	if not costscan.field_done then
		local p = u32(SPELL_TABLE_FIELD)
		if inram(p, 4) and cstring(p, 8) == "Heal" then learn_cost_table(SPELL_TABLE_FIELD) costscan.field_done = true end
	end
	if in_battle() then
		if not costscan.battle then
			costscan.battle = true
			costscan.co = coroutine.create(costscan_run)
		end
	else
		costscan.battle = false
	end
	if costscan.co then
		local ok = coroutine.resume(costscan.co)
		if not ok or coroutine.status(costscan.co) == "dead" then costscan.co = nil end
	end
end
-- "2 MP" for a spell or ability (and in a battle, how much the one casting it has left)
function spell_cost_of(name)
	if not name or name == "" then return nil end
	local c = spell_cost[name:lower()]
	if not c or c == 0 then return nil end
	local t = c == 255 and "uses all MP" or (c .. " MP")
	if in_battle() and BATTLE_ACTOR_IDX then
		local idx = u8(BATTLE_ACTOR_IDX)
		local b = BATTLE_FIGHTER0 + idx * 0x448
		if idx <= 3 and u32(b - 8) - u32(b - 4) == 0x18 then
			local mp = u16(b + 6)
			if mp < 1000 then t = t .. ", you have " .. mp end
		end
	end
	return t
end

-- "HP 27 of 43" for a party member picked as a target in a battle (from the fighter records,
-- which change as the battle goes on); "dead" when they are down.
function battle_member_hp(name)
	if not name or name == "" or not in_battle() or not BATTLE_FIGHTER0 then return nil end
	local want = name:lower()
	if not party_records_g then return nil end
	local members = party_records_g()
	for i, r in ipairs(members) do
		if r.name:lower() == want then
			local b = battle_fighter_of(members, i)
			if b then
				local hp = u16(b + 4)
				if hp == 0 then return "dead" end
				return "HP " .. hp .. " of " .. r.maxhp
			end
			if r.hp == 0 then return "dead" end
			return "HP " .. r.hp .. " of " .. r.maxhp
		end
	end
	return nil
end

-- (a list can number its lines with gaps: a battle's target list with a group gone, "3 of 2".
-- The place is counted among the lines there are.)
function item_rank(items, cursor)
	if not items then return cursor + 1 end
	local r = 1
	for k in pairs(items) do if type(k) == "number" and k < cursor then r = r + 1 end end
	return r
end
local function describe_item(it, cursor, count, items)
	local s = it.text ~= "" and it.text or "blank"
	local cost = spell_cost_of(it.text)
	if cost then s = s .. ", " .. cost end
	local hp = battle_member_hp(it.text)
	if hp then s = (s:gsub("^%l", string.upper)) .. ", " .. hp end
	if it.disabled then s = s .. ", unavailable" end
	if SAY_POSITION_IN_MENUS and count > 1 then s = s .. ", " .. item_rank(items, cursor) .. " of " .. count end
	return s
end

describe_item_g = describe_item
local menu_head = nil
menu_hist, menu_hist_n, menu_cursor_frame = {}, 0, -1000

-- What each picture on the character screens looks like (checked on the game's own previews).
CREATE_LOOKS = {
	[2] = { any = { "tallest and slim", "tall", "average height", "short and stocky", "shortest and small" } },
	[3] = {
		Male = { "short and messy", "wide, flicked out at the sides", "bowl cut", "short crop with a fringe",
			"long, wild and spiky", "straight, shoulder length, parted in the middle", "tall and spiky",
			"neat, with a side-swept fringe", "swept up on top, short at the sides", "bald" },
		Female = { "bob with a straight fringe", "bob with a fringe over one eye", "bunches sticking out",
			"big curly up-do", "short and swept to the side", "shoulder length, flicked out",
			"long and curly", "short and spiky", "high ponytail", "short rounded bob" },
	},
	[4] = { any = { "very dark brown", "reddish brown", "red", "pink", "blonde", "green", "blue", "purple",
		"light blue", "grey" } },
	[5] = {
		Male = { "big round friendly eyes", "determined eyes, bold eyebrows", "narrow, stern eyes",
			"fierce eyes, heavy eyebrows", "sleepy, half-closed eyes", "small round eyes, surprised look",
			"tiny dot eyes", "round eyes, gentle look", "intense, angry eyes", "eyes closed, smiling" },
		Female = { "big round sweet eyes", "determined eyes, raised eyebrows", "tall oval eyes, calm",
			"narrow eyes with long lashes", "sharp eyes, arched eyebrows", "eyes closed, smiling",
			"sleepy, half-closed eyes", "made-up, with eye shadow and lipstick", "small round eyes and freckles",
			"wide round eyes, rosy cheeks" },
	},
	[6] = { any = { "very fair", "fair", "light, rosy", "light tan", "tan", "medium brown", "dark brown",
		"deep brown" } },
	[7] = { any = { "black", "brown", "red", "gold", "green", "blue", "purple", "grey" } },
}
function create_look(field, value, m)
	local looks = CREATE_LOOKS[field]
	local n = tonumber((value or ""):match("Type (%d+)"))
	if not looks or not n then return nil end
	local gender = (m or ""):match("^<PLTT=%d+><X=%d+>(%a+)") or "Male"
	local list = looks.any or looks[gender] or looks.Male
	return list[n]
end
local creation_last = nil
local function read_creation(m)
	if not m:match("^<PLTT=1[45]><X=%d+>") then return false end
	local i, field, value = 0, nil, nil
	for pltt, v in m:gmatch("<PLTT=(%d+)>([^\\]*)") do
		i = i + 1
		if pltt == "14" then field, value = i, (v:gsub("<[XW]=%d+>", "")) end
	end
	if field then
		local names = { "Gender", "Body type", "Hairstyle", "Hair colour", "Face", "Skin colour", "Eye colour", "Name" }
		local text = (names[field] or ("Choice " .. field)) .. ": " .. clean(value)
		local look = create_look(field, clean(value), m)
		if look then text = text .. ", " .. look end
		if create then create.step = field end
		-- the name is read out by the keyboard as you type it
		-- (and the keyboard says "Name entry" when it comes up)
		if field == 8 then creation_last = text return true end
		-- your own hero's Male / Female is said from its picture list (read_create)
		if field == 1 and create and create.grid == HERO_CREATE_GRID then return true end
		if text ~= creation_last then
			creation_last = text
			-- on Patty's companion screen, say which of the pictures this is
			local g = create and create.grid
			if g and create_grid_ok(g) then
				local cols, rows, cx, cy = u32(g + 8), u32(g + 0xC), u32(g + 0x18), u32(g + 0x1C)
				if not (cols == 8 and rows == 1) and cols * rows > 1 and field ~= 8 then
					text = text .. ", " .. (cy * cols + cx + 1) .. " of " .. (cols * rows)
					create.last = "field"
				end
			end
			say(text, true)
		end
	end
	return true
end

-- Allocate Skill Points: five skills, each with the points you are adding now and its total,
-- then Confirm and the points you have left. All of it is in the menu text.
local skill_said = nil
plain_said = nil
function read_skill_points(m, cursor)
	local names = {}
	for k, name in m:gmatch("<N=(%d+)>(.-)</N>") do
		k = tonumber(k)
		if k <= 5 and not names[k] then names[k] = clean(name) end
	end
	local nums = {}
	for n in m:gmatch("<XR=%d+>(%d+)</XR>") do nums[#nums + 1] = tonumber(n) end
	local left = m:match("Points Remaining:%s*(%d+)")
	local text
	if cursor <= 4 then
		local add, total = nums[cursor * 2 + 1], nums[cursor * 2 + 2]
		text = (names[cursor] or "skill") .. (add and (", adding " .. add) or "") ..
			(total and ((add and add > 0) and (", from " .. total .. " to " .. (total + add)) or (", total " .. total)) or "")
	else
		text = names[5] or "Confirm"
	end
	local pos = ", " .. (math.min(cursor, 5) + 1) .. " of 6"
	local tail = left and (". " .. left .. (tonumber(left) == 1 and " point left" or " points left")) or ""
	local key = cursor .. "|" .. table.concat(nums, ",") .. "|" .. tostring(left)
	if key == skill_said then return end
	local first = skill_said == nil
	local same_row = skill_said and skill_said:match("^(%d+)|") == tostring(cursor)
	skill_said = key
	menu_cursor = cursor
	if first then
		say("Allocate skill points. Left and right change how many go into a skill. " .. text .. tail .. pos, true)
	elseif same_row and cursor <= 4 then
		say(text:gsub("^[^,]*, ", "") .. tail, true)       -- only the numbers changed
	else
		say(text .. pos .. tail, true)
	end
end

-- a quick look at whether the menu text changed: BizHawk can fingerprint memory itself, which
-- is much cheaper than copying it into Lua every frame
menu_hash_ok = nil
function menu_fingerprint()
	if menu_hash_ok ~= false then
		local ok, h = pcall(function() return mainmemory.hash_region(MENU - 0x02000000, 256) end)
		if ok and type(h) == "string" and #h > 0 then menu_hash_ok = true return h end
		menu_hash_ok = false
	end
	return table.concat(read_bytes(MENU, 256), ",")
end
-- The label of a button in the menus the game has set up ("Learn more about other worlds."):
-- the game passes these through the menu buffer while it builds a window; they are not news.
function is_layout_label(t)
	local p = u32(LAYOUT_PTR)
	if not layout_box_g or not inram(p, 0x40) then return false end
	local L = p - 4
	local W, count = u32(L + 4), u16(L + 8)
	if count == 0 or count > 1000 or not inram(W, count * 0x30) then return false end
	for i = 0, count - 1 do
		local bt = layout_box_g(L, W, i)
		if bt and clean(bt) == t then return true end
	end
	return false
end
-- Party tricks (Misc. > Assign Party Tricks): B with a direction on the D-pad does the tricks set
-- for it. The game keeps them at 0x020F8A69, 7 trick numbers (0 or 255 for none) in the order
-- up, left, right, down, then the 2nd to 4th tricks of down (down can do up to 4 in a row).
-- The screen lists them as up, right, left, down and down's next three.
TRICK_ADDR = 0x020F8A69
TRICK_NAMES = { "Bow", "Clap", "Air Punch", "Bye Bye", "Weep", "Despair", "Tantrum", "Surprised", "Jump",
	"Sit", "Recline", "Hello!", "Thanks!", "Goodbye!", "Eek!", "Hmm...", "Pray", "Dive", "Pirouette",
	"Belly Dance", "Royal Regards", "Swinedimples Salute", "Cap'n's Curtsy", "Sultry Dance", "Weird Dance",
	"Wallop", "Cheer", "Provoke", "Salute", "Inspiration", "Professor's Pose" }
TRICK_SET = {}
for _, n in ipairs(TRICK_NAMES) do TRICK_SET[n] = true end
TRICK_ROWS = { [0] = "B and up", "B and right", "B and left", "B and down",
	"B and down, 2nd trick", "B and down, 3rd trick", "B and down, 4th trick" }
TRICK_SLOT = { up = { 0 }, left = { 1 }, right = { 2 }, down = { 3, 4, 5, 6 } }
function trick_list(dir)
	local t = {}
	for _, i in ipairs(TRICK_SLOT[dir] or {}) do
		local v = u8(TRICK_ADDR + i)
		if v >= 1 and v <= #TRICK_NAMES then t[#t + 1] = TRICK_NAMES[v] end
	end
	return t
end
function trick_summary()
	local t = {}
	for _, d in ipairs({ "up", "right", "left", "down" }) do
		local l = trick_list(d)
		t[#t + 1] = d .. ", " .. (#l > 0 and table.concat(l, ", then ") or "nothing")
	end
	return "B with the D-pad: " .. table.concat(t, ". ") .. "."
end
-- the screen and its list of tricks: say which button each row is, and what the dashes and
-- question marks mean
function trick_labels(items, m, count)
	if m:find("Assign Party Tricks", 1, true) and m:find(">Confirm</N>", 1, true) then
		for i = 0, 6 do
			local it = items[i]
			if it then it.text = TRICK_ROWS[i] .. ": " .. (it.text == "none" and "empty" or it.text) end
		end
		TRICK_SCREEN_FRAME = frame
		return "screen"
	end
	-- the list of tricks to pick from (two columns, two pages; the last one clears the row)
	local n, known = 0, 0
	for i = 0, 40 do
		local it = items[i]
		if it then
			n = n + 1
			if TRICK_SET[it.text] or it.text == "??????" then known = known + 1 end
		end
	end
	if n >= 8 and known >= n - 1 and TRICK_SCREEN_FRAME and frame - TRICK_SCREEN_FRAME < 18000 then
		for i = 0, 40 do
			local it = items[i]
			if it and it.text == "??????" then it.text = "not learned yet"
			elseif it and it.text == "none" then it.text = "nothing, clears the row" end
		end
		return "list"
	end
end
-- out in the world: B held and a direction pressed does the tricks; say which
trick_prev = {}
function watch_tricks(pad)
	local prev = trick_prev
	trick_prev = pad
	if not pad.b or in_battle() or u8(0x02109DA4) ~= 1 or frame - last_dialogue_frame < 20 then return end
	for _, d in ipairs({ "up", "down", "left", "right" }) do
		if pad[d] and not prev[d] then
			local l = trick_list(d)
			if #l > 0 then say(table.concat(l, ", then "), true)
			else say("No party trick on B and " .. d .. ". Set them in Misc., Assign Party Tricks.", true) end
			return
		end
	end
end

local function read_menu()
	-- a window's sentence (a spell's description) waits a moment: the list item it goes with is
	-- often read in the next frames, and the description should come after it, once
	if PLAIN_PENDING and frame - PLAIN_PENDING.at >= 4 then
		local t, pm = PLAIN_PENDING.t, PLAIN_PENDING.m
		PLAIN_PENDING = nil
		-- (gone from the screen meanwhile: the last spell's, as the cursor moved on)
		local current = pm == nil or menu_raw_seen == pm or frame - (menu_hist[pm] or -1000) <= 6
		local recent = RECENT_DSC and RECENT_DSC[t] and frame - RECENT_DSC[t] < 900
		-- (the last item's description, still in its box as the cursor moves down a list)
		local stale = LAYOUT_MOVE and ((t == LAYOUT_MOVE.prev and frame - LAYOUT_MOVE.at < 40)
			or (LAYOUT_MOVE.desc and ITEM_DESC_SET and ITEM_DESC_SET[t] and t ~= LAYOUT_MOVE.desc and frame - LAYOUT_MOVE.at < 300))
		if t ~= last_said and current and not recent and not stale then queue(t) LAST_PLAIN_T, LAST_PLAIN_F = t, frame end
	end
	-- The spell list (Spells & Abilities): moving the cursor redraws the list for a single frame,
	-- then the spell's description and an "MP Required" window take the buffer over. The list
	-- is the one already read, with only the cursor moved: read it once the MP window comes (or
	-- a few frames on), with what the spell costs and how much MP the caster has.
	local force = nil
	if LAST_CURSOR_M then
		local cur = cstring(MENU, 2400)
		local mpc, mph = cur:match("MP Required:.-<XR=%d+>(%d+)</XR><XR=%d+>(%d+)</XR>")
		if mpc then MP_REQ = { cost = tonumber(mpc), have = tonumber(mph), frame = frame } end
		if LAST_CURSOR_M == menu_raw_done or frame - LAST_CURSOR_F > 8 or cur == LAST_CURSOR_M then
			LAST_CURSOR_M = nil
		elseif (mpc or frame - LAST_CURSOR_F >= 5) and LAST_CURSOR_M:gsub("<CURSOR=%-?%d+>", "") == menu_sig then
			force, LAST_CURSOR_M = LAST_CURSOR_M, nil
		end
	end
	local head = menu_fingerprint()
	if not force and head == menu_head and menu_seen_count > 1 then return end
	menu_head = head
	local m = cstring(MENU, 2400)
	do
		local mpc, mph = m:match("MP Required:.-<XR=%d+>(%d+)</XR><XR=%d+>(%d+)</XR>")
		if mpc then MP_REQ = { cost = tonumber(mpc), have = tonumber(mph), frame = frame } end
	end
	if force then m, menu_raw_seen, menu_seen_count, menu_head = force, force, 0, nil end
	local has_cursor = m:find("<CURSOR=", 1, true) ~= nil
	-- A menu is only trusted once it has stayed the same for two frames: the game sometimes
	-- writes a half-built list into this buffer for a single frame.
	-- Some screens share the buffer between two windows drawn in turn ("To who?" and the HP of
	-- the one picked): a list that keeps coming back every few frames is steady too.
	if m ~= menu_raw_seen then
		if MENU_DEBUG then log_line("MENU " .. frame .. " " .. m:gsub("[^\32-\126]", function(c) return string.format("\\x%02X", c:byte()) end):sub(1, 400)) end
		local back = has_cursor and menu_hist[m] and frame - menu_hist[m] <= 8
		menu_hist_n = menu_hist_n + 1
		if menu_hist_n > 40 then menu_hist, menu_hist_n = {}, 0 end
		menu_hist[m] = frame
		menu_raw_seen, menu_seen_count = m, 0
		last_menu_frame = frame
		if has_cursor then menu_cursor_frame = frame LAST_CURSOR_M, LAST_CURSOR_F = m, frame end
		if read_creation(m) then return end
		-- the HP (and MP) of the one picked in "To who?"
		if not has_cursor and menu_title == "To who?" then
			local nums = {}
			for v in m:gmatch("<XR=%d+>(%d+)</XR>") do nums[#nums + 1] = v end
			local label = m:match("(%u%u):")
			if label and #nums >= 2 then
				local key = menu_cursor .. "|" .. table.concat(nums, ",")
				if key ~= towho_said then
					towho_said = key
					queue(nums[1] .. " of " .. nums[2] .. " " .. label .. (nums[4] and (", " .. nums[3] .. " of " .. nums[4] .. " MP") or ""))
				end
			end
		end
		if not back then
			-- Anything other than a cursor menu passing through this buffer (the gold window when the
			-- menu opens, a message, an information window) means the next menu is a fresh arrival
			-- (but not the other half of a pair of windows drawn in turn).
			if not has_cursor and frame - menu_cursor_frame > 8 then menu_sig, menu_raw_done = "", "" end
			return
		end
	else
		menu_hist[m] = frame
		if has_cursor then menu_cursor_frame = frame end
	end
	menu_seen_count = menu_seen_count + 1
	if menu_seen_count ~= 1 or m == menu_raw_done then return end
	menu_raw_done = m
	if m == "" then return end

	local cursor = tonumber(m:match("<CURSOR=(%d+)>") or "")
	if not cursor then
		-- A window with a title and no cursor is information (experience earned, status ...).
		local title = m:match("<TITLE=%d+>(.-)</TITLE>")
		if not title then
			-- a window with a sentence in it and nothing to pick (an accolade, a notice)
			-- (the text of a conversation also passes through here; the message box reads that)
			-- (also a message the game has not filled in yet: "<IF_SING>... draws near<ELSE>... draw near")
			local script = m:find("<PAGE>", 1, true) or m:find("<END>", 1, true) or m:find("<YESNO>", 1, true) or m:find("<N_TURN>", 1, true)
				or m:find("<IF_", 1, true) or m:find("<ELSE", 1, true) or m:find("_NAME>", 1, true)
			local t = script and "" or clean(m)
			-- an item's description: the menu reader says it with the item (the box can lag a
			-- frame behind and show the last item's); on "Mod settings" the box still shows a
			-- game item's
			if not ITEM_DESC_SET then
				ITEM_DESC_SET = {}
				for _, d in pairs(ITEM_DESC) do ITEM_DESC_SET[clean_text_g(d)] = true end
			end
			local skip = (ITEM_DESC_SET[t] and frame - (last_dsc_frame or -1000) < 120) or (MS and (MS.on_item or MS.open))
				or (RECENT_DSC and RECENT_DSC[t] and frame - RECENT_DSC[t] < 900)
			-- (the question just asked in the message box, put in this window too: "So, you want to
			-- pop all the necessary ingredients into the pot...?" with the Yes / No beside it)
			local function squash(x) return (x or ""):gsub("%s+", " "):gsub("^%s", ""):gsub("%s$", "") end
			local tq = squash(t)
			local said_in_box = tq ~= "" and (squash(dlg_last_text):find(tq, 1, true) or squash(last_said):find(tq, 1, true))
			if not skip and not said_in_box and #t > 12 and t:match("%a%a%a") and t:match("[%.!%?]$") and t ~= plain_said and t ~= dlg_last_text and t ~= last_said
				and not is_layout_label(t) then
				plain_said = t
				-- the experience window filling in after its first line came with the title
				local add = info_growth(t)
				if add then queue(add) last_info_body, last_info_frame = t, frame else PLAIN_PENDING = { t = t, at = frame, m = m } end
			end
			return
		end
		if title then
			-- numbers in the window are message variables (<val_1>): put their values in
			local mv = m:gsub("<val_(%d+)>", function(n) return " " .. u32(MSG_VALS + 4 * tonumber(n)) .. " " end)
			local body = clean((mv:gsub("<TITLE=%d+>.-</TITLE>", ""))):gsub("(%d)(%a)", "%1 %2"):gsub("Lv%. ", "level ")
			local t = clean(title)
			-- a window that updates line by line (attributes going up): say its title only once
			local recent = frame - last_info_frame < 300
			local repeat_title = t == last_info_title and recent
			last_info = t .. (body ~= "" and ((t ~= "" and ". " or "") .. body) or "")
			last_info_title, last_info_frame = t, frame
			local prev = last_info_body or ""
			local add = recent and info_growth(body)
			if add then
				queue(add)
			elseif repeat_title then
				if body ~= "" and body ~= prev then queue(body) end
			else
				queue(last_info)
			end
			last_info_body = body
		end
		return
	end
	-- (the Misc. menu has "Allocate Skill Points" as one of its items: that is not the screen)
	if m:find("Allocate Skill Points", 1, true) and not m:find("<N=%d+>Allocate Skill Points</N>") then read_skill_points(m, cursor) return end
	skill_said = nil
	-- In a battle the game builds its command lists before it shows them; only trust a list
	-- while the battle is waiting for your command.
	if in_battle() and (battle_phase() ~= 3 or frame - last_button_frame > 30) then return end
	local items, count, title = parse_menu(m)
	-- the Misc. menu has one more item, the mod's own settings, after the last (misc_step)
	if joypad.getraw and m:find("^<CURSOR=%d+>Misc%.") then count = count + 1 end
	pcall(mon_label_list, items, m)
	local tok, tkind = pcall(trick_labels, items, m, count)
	if not tok then tkind = nil end
	-- The little Equip / Move / Discard / Cancel list on the equipment screen. Its text stays in
	-- this buffer afterwards, and the list of who to equip moves the old cursor through it.
	if items[0] and items[0].text == "Equip" and items[2] and items[2].text == "Discard" then
		if not equip_popup_open and frame - (equip_popup_arm or -1000) < 60 then equip_popup_open = true end
		if not equip_popup_open then
			if equip_who_items and equip_who_count == count then
				items, title = equip_who_items, "Equip"
			else
				return
			end
		end
	elseif title == "Equip" then
		equip_who_items, equip_who_count = items, count
	end
	local it = items[cursor]
	if not it then return end                        -- a list that is shown but not in use
	local sig = m:gsub("<CURSOR=%d+>", "")
	local same_menu = sig == menu_sig
	if same_menu and cursor == menu_cursor then return end   -- redrawn, nothing moved
	-- In a battle, picking a command redraws the list you picked from: that is not news.
	if in_battle() then
		-- a new battle opens on Fight / Flee; until then the list on screen is the last
		-- battle's command list, still in the buffer: not news
		if items[0] and items[0].text == "Fight" then battle_fight_seen = true end
		if not battle_fight_seen and items[0] and items[0].text == "Attack"
			and frame - (battle_start_frame or frame) < 240 then
			menu_sig = ""            -- so the real one, when it comes, is news
			return
		end
		-- a fresh set of commands each round
		if battle_phase() ~= 3 or battle_menu_said.round ~= battle_round then battle_menu_said = { round = battle_round } end
		if last_button_name == "a" and battle_menu_said[sig .. cursor] then
			menu_sig, menu_cursor = sig, cursor
			return
		end
		battle_menu_said[sig .. cursor] = true
	end
	-- The Items menu draws the picked person's items beside the list of people, in turn with
	-- it: that list is not where you are ("Angel bell, 8 of 8" after "retro, 1 of 6"). Until a
	-- button is pressed, leave it be.
	if not same_menu and not title and menu_title == "Everyday Items" and not in_battle()
		and frame - last_menu_spoken < 30 and last_button_frame <= last_menu_spoken then
		return
	end
	-- giving something to someone: how many things they already carry (8 is full)
	if not same_menu then
		transfer_mode = title == "To who?" and (last_menu_item == "Transfer" or (transfer_mode and menu_title == "To who?")) or nil
	end
	-- A Yes / No list's markup cursor stays on Yes after the box has moved (Quick Save's
	-- question): while the box is up, the yes / no reader says the moves, not this reader too.
	-- (from Lethal-Lawnmower's pull request #2)
	if same_menu and yesno_menu_box_up and count == 2 and items[0] and items[0].text == "Yes"
		and items[1] and items[1].text == "No" then
		menu_sig, menu_cursor = sig, cursor
		return
	end
	local moved_from = same_menu and menu_cursor or nil
	menu_sig, menu_cursor, menu_items, menu_title = sig, cursor, items, title
	local text = describe_item(it, cursor, count, items)
	local predicted = moved_from and pcall(menu_pred_arrived, sig, moved_from, cursor, text) and MENU_PRED_HIT
	-- a spell out in the world: what it costs, from the game's "MP Required" window
	if MP_REQ and frame - MP_REQ.frame <= 12 and not in_battle() and not title then
		local c, h = MP_REQ.cost, MP_REQ.have
		local mp = c == 0 and "no MP needed" or (c .. " MP, you have " .. h .. (h < c and ", not enough" or ""))
		text = text:gsub("^(.-), %d+ MP", "%1", 1):gsub("^([^,]+)", function(n) return n .. ", " .. mp end, 1)
		-- and what it does (the game shows no description for a spell out in the world)
		local okd, d = pcall(spell_desc_of, it.text and clean(it.text):gsub(",.*$", ""))
		if okd and d then SPELL_DESC_SAY = d end
	end
	-- party tricks: say the screen's name on arriving, and which row a trick is being picked for
	if tkind ~= TRICK_KIND then
		if tkind == "screen" and TRICK_KIND ~= "list" then text = "Assign Party Tricks. B with the D-pad does them; down can do up to 4 in a row. " .. text
		elseif tkind == "list" and TRICK_ROW and TRICK_ROWS[TRICK_ROW] then text = "Pick a trick for " .. TRICK_ROWS[TRICK_ROW] .. ". " .. text end
	end
	TRICK_KIND = tkind
	if tkind == "screen" then TRICK_ROW = cursor end
	-- picking a monster to attack: the one the arrow is on, not the whole group
	if in_battle() and it.mtotal then
		local ok, one = pcall(mon_one_text, it)
		if ok and one then text = one end
	end
	-- the bag's pages: which page of how many, when that changes (the game shows "2/3")
	do
		local ok, pg, pgs = pcall(bag_page, items)
		if ok and pg and pgs > 1 then
			if pg ~= last_bag_pg or not same_menu then text = text .. ", page " .. pg .. " of " .. pgs end
			last_bag_pg = pg
		elseif ok then last_bag_pg = nil end
	end
	if transfer_mode and title == "To who?" or (transfer_mode and same_menu) then
		for _, r in ipairs(party_records()) do
			if r.name == it.text then
				local n = 0
				for k = 0, 7 do
					local v = u16(r.addr + 0x418 + k * 2)
					if v == 0xFFFF or v == 0 then break end
					n = n + 1
				end
				text = text .. (n >= 8 and ", hands full" or (", carrying " .. n .. " of 8"))
			end
		end
	end
	-- the list of commands: say whose turn it is when that changes
	if in_battle() and items[0] and items[0].text == "Attack" then
		local who = battle_actor_name()
		if who and who ~= battle_actor_said then
			battle_actor_said, battle_actor_seen = who, who
			battle_actor_text, battle_actor_frame = text, frame
			last_menu_spoken = frame
			last_menu_item = it.text
			say(turn_text(who) .. text, true)
			return
		end
		-- just said with the turn a moment ago
		if who == battle_actor_said and text == battle_actor_text and frame - battle_actor_frame < 60 then return end
	end
	last_menu_spoken_prev = last_menu_spoken
	last_menu_spoken = frame
	local prev_item = last_menu_item
	last_menu_item = it.text
	local prev_count = last_menu_count
	last_menu_count = count
	local dsc = item_desc_of(it.text)
	if dsc then
		last_dsc_frame = frame
		-- (the description box lags behind the cursor: when it catches up, or still shows the
		-- last item's, that text is not news)
		RECENT_DSC = RECENT_DSC or {}
		RECENT_DSC[clean_text_g(dsc)] = frame
	end
	if SPELL_DESC_SAY then
		if not dsc then dsc = SPELL_DESC_SAY end
		SPELL_DESC_SAY = nil
	end
	if same_menu then
		if predicted == true then                                        -- (said already, as the button went down)
		elseif predicted then queue(predicted)                           -- (said, all but this)
		else say(text, true) end
		if dsc then queue(dsc) end
	else
		-- (the title, unless it is the item just picked, or was said a moment ago: "Spells &
		-- Abilities. retro" each time left or right went to the next person)
		if title and title ~= prev_item and not (title == LAST_TITLE_SAID and frame - (last_menu_spoken_prev or -1000) < 1800) then
			text = title .. (title:find("[%.%?!:]$") and " " or ". ") .. text
		end
		if title then LAST_TITLE_SAID, LAST_TITLE_F = title, frame end
		-- left and right turn the page of a long list (titles, countries)
		-- (not in battle: left and right there move between monsters)
		if not title and not in_battle() and frame - last_button_frame < 40 and (last_button_name == "right" or last_button_name == "left")
			and prev_count and frame - (last_menu_spoken_prev or -1000) < 600 then
			text = (last_button_name == "right" and "Next page. " or "Previous page. ") .. text
		end
		-- (windows closing one after another after an item is used flick back through menus
		-- already read: "To who? lebon", "Everyday Items. retro", "To who? lebon" again. With no
		-- button pressed, a menu read in the last few seconds is not read again.)
		MENU_RECENT = MENU_RECENT or {}
		local seen = MENU_RECENT[text]
		MENU_RECENT[text] = frame
		if seen and frame - seen < 240 and USER_INPUT_FRAME < (last_menu_spoken_prev or -1000) then return end
		-- (the spell list draws its first spell's description before the list itself: the
		-- spell first, then its description again)
		if LAST_PLAIN_F and frame - LAST_PLAIN_F < 20 and (not dsc or clean_text_g(dsc) == LAST_PLAIN_T) and not title and MP_REQ and frame - MP_REQ.frame <= 12 then
			-- (the description is already being said by itself: cut it, so the spell comes first)
			stop_speech()
			say_queued_text, say_last_queued = nil, nil
			say(text, true)
			queue(LAST_PLAIN_T)
			return
		end
		-- A menu that opens together with a question waits for the question to be read.
		if frame - last_dialogue_frame < 150 then queue(text) else say(text, true) end
		if dsc then queue(dsc) end
	end
end

local function read_all_options()
	if menu_sig == "" then say("No menu.") return end
	local list, n = {}, 0
	for i = 0, 40 do
		local it = menu_items[i]
		if it then
			n = n + 1
			list[#list + 1] = it.text .. (it.disabled and " (unavailable)" or "")
		end
	end
	if n == 0 then say("No menu.") return end
	say((menu_title and (menu_title .. ": ") or "") .. table.concat(list, ", "))
end

-- When a battle turn is over and the game asks for your command again, the command list is not
-- rewritten, so say it here. The list and its cursor live in the battle's menu (checked by count).
BATTLE_COMMANDS = { [0] = "Fight", "Examine", "Flee", "Misc." }
local last_phase, cmd_pending = 1, false
local function read_battle_phase()
	local ph = battle_phase()
	if ph == 3 and last_phase ~= 3 then
		-- a new battle waits for its "... draws near!" message; a new turn does not
		cmd_pending = { since = frame, need_message = last_phase < 2 or last_phase > 8 }
	end
	if ph ~= 3 then cmd_pending = false end
	last_phase = ph
	-- say the command list once the battle messages have gone quiet, unless you already moved
	if cmd_pending and cmd_pending.need_message and last_dialogue_frame > cmd_pending.since then
		cmd_pending.need_message = false
	end
	if cmd_pending and not cmd_pending.need_message and frame - last_dialogue_frame > 40
	   and frame - cmd_pending.since > 20 and last_menu_spoken < cmd_pending.since then
		cmd_pending = false
		local cur = 0
		if mainmemory.read_u32_le(0x0239533C - 0x02000000) == 4 then
			local c = mainmemory.read_u32_le(0x02395358 - 0x02000000)
			if c <= 3 then cur = c end
		end
		menu_sig = "<N=0>Fight</N>\\n<N=1>Examine</N>\\n<N=2>Flee</N>\\n<N=3>Misc.</N>"
		menu_cursor, menu_title = cur, nil
		menu_items = {}
		for i = 0, 3 do menu_items[i] = { text = BATTLE_COMMANDS[i] } end
		battle_actor_said, battle_fight_seen = nil, true
		queue(BATTLE_COMMANDS[cur] .. ", " .. (cur + 1) .. " of 4")
	end
end

------------------------------------------------------------------------------ yes / no ------
YESNO_VTABLE = 0x0214E628
local yesno_obj = 0x0239CA5C
local yesno_visible, yesno_choice, yesno_search_frame = false, -1, -1000
PLAYER_PTR = 0x020F33E0
-- Your hero: the party's first, unless you are a guest in a friend's world (multiplayer), where
-- the first is the host's hero and yours is further down the party. Yours is the one tied to the
-- hero's record in your own save (+0x130 points there, at 0x020F5490).
HERO_RECORD = 0x020F5490
function hero_obj()
	local p0 = u32(PLAYER_PTR)
	if not inram(p0, 0x140) or u32(p0 + 0x130) == HERO_RECORD then return p0 end
	for k = 1, 3 do
		local p = u32(PLAYER_PTR + 4 * k)
		if inram(p, 0x140) and u32(p + 0x130) == HERO_RECORD then return p end
	end
	return p0
end

function set_yesno_obj_g(a) yesno_obj = a end
local function find_yesno(force)
	-- The yes/no box lives in the field menu heap. It is normally at the same place, but if a
	-- different map moves it, look for it again (it is recognised by its class pointer).
	-- (there can be two: Quick Save's sits further up. Once one was found, the other one, the
	-- one showing, was never looked at again, and the church's questions went unsaid)
	if u32(yesno_obj) == YESNO_VTABLE and not force then return true end
	-- one look per message is enough (the search reads a lot of memory)
	-- (again half a second on: the box is put up a moment after its question)
	if yesno_search_frame == (msg_serial or 0) and frame - (yesno_search_at or -1000) < 30 then return u32(yesno_obj) == YESNO_VTABLE end
	yesno_search_frame, yesno_search_at = msg_serial or 0, frame
	-- the field heap, and further up where the field menu keeps it (Quick Save's question:
	-- seen at 023B19C8 on the PC version)
	local found = nil
	for _, r in ipairs({ { 0x02388B6C, 0x17000, true }, { 0x023A0000, 0x30000 } }) do
		local heap, len, header = r[1], r[2], r[3]
		if not header or u32(heap) == 0x46524D48 then     -- "HMRF" heap header
			for _, a in ipairs(find_words(heap, len, YESNO_VTABLE)) do
				if not found or (u8(a + 0x28) == 1 and u8(found + 0x28) ~= 1) then found = a end
			end
		end
	end
	if found then yesno_obj = found return true end
	return false
end

-- Story scenes ask their yes or no questions with a different box: a two-line cursor list
-- whose count and cursor sit at fixed places.
EVENT_CHOICE_COUNT, EVENT_CHOICE_CURSOR = 0x021153A4, 0x021153C0
local yesno_question = nil
-- (globals: the main chunk is at Lua's limit of 200 locals)
yesno_menu_box_up, yesno_menu_open_frame = false, -1000
local function read_yesno()
	-- a Yes / No list in the menu buffer is read by the menu reader (with its cursor): saying it
	-- here as well gave "Yes or no? No" next to "Yes, 1 of 2"
	local menu_yesno = menu_raw_seen:find("<CURSOR=", 1, true) and menu_raw_seen:find("<N=0>Yes</N>", 1, true) and menu_raw_seen:find("<N=1>No</N>", 1, true)
	if menu_yesno then yesno_menu_frame = frame end
	local visible = false
	-- a question up and the box we know of not showing: look for the one that is (once a message)
	if u32(yesno_obj) == YESNO_VTABLE and u8(yesno_obj + 0x28) ~= 1
		and (dlg_last_raw:find("\4\255", 1, true) or dlg_last_raw:find("\10\255", 1, true) or clean_text_g(dlg_last_raw):find("?", 1, true)) then
		find_yesno(true)
	end
	if u32(yesno_obj) == YESNO_VTABLE or (dlg_last_raw:find("\10\255", 1, true) and find_yesno()) then
		visible = u8(yesno_obj + 0x28) == 1
		-- the box stays marked as showing after a menu's question: a message that asks nothing
		-- (Heal All's "Retro casts Heal.") is not a yes or no
		if visible and not (dlg_last_raw:find("\4\255", 1, true) or clean_text_g(dlg_last_raw):find("?", 1, true)) then visible = false end
		-- the next question while the box stays up (the church's "record your works?" then
		-- "continue on your adventure?"): announce it again
		if visible then
			if yesno_question and yesno_question ~= dlg_last_raw then yesno_visible = false end
			yesno_question = dlg_last_raw
		end
	end
	local player = hero_obj()
	local choice = inram(player, 0x260) and u8(player + 0x250) or 0
	-- (the event's two choices stay counted after the question is gone: a message without a
	-- question in it, such as Heal All's "Retro casts Heal.", is not asking yes or no)
	if not visible and u32(EVENT_CHOICE_COUNT) == 2
		and (dlg_last_raw:find("\4\255", 1, true) or clean_text_g(dlg_last_raw):find("?", 1, true)) then
		visible = true
		choice = u32(EVENT_CHOICE_CURSOR) == 1 and 1 or 0
		-- a new question while the box stays up: announce it again
		if yesno_question and yesno_question ~= dlg_last_raw then yesno_visible = false end
		yesno_question = dlg_last_raw
	elseif not visible then
		yesno_question = nil
	end
	if visible and not yesno_visible then yesno_menu_open_frame = frame end
	-- (the box the menu's Yes / No used stays marked as showing for a while after it closes: that
	-- is not a new question either)
	if menu_yesno or frame - (yesno_menu_frame or -1000) < 120 then
		if visible then yesno_seen_frame = frame end
		-- The menu reader says the question's first answer, but the markup's cursor does not
		-- follow the box (Quick Save), so the moves are said here. The player's answer byte
		-- follows the box while it is up; it can still hold the last question's answer when the
		-- box opens, so only a change after a button press since then is a move.
		if menu_yesno and visible and yesno_visible and choice ~= yesno_choice
			and (USER_INPUT_FRAME or -1000) > yesno_menu_open_frame then
			say(choice == 1 and "No" or "Yes", true)
		end
		yesno_menu_box_up = menu_yesno and visible
		yesno_visible, yesno_choice = visible, choice
		return
	end
	yesno_menu_box_up = false
	if visible then
		local word = choice == 1 and "No" or "Yes"
		if not yesno_visible then
			-- the box can blink off for a moment as it is drawn: the same question is said only once
			if not (yesno_said_raw == dlg_last_raw and frame - (yesno_said_frame or -1000) < 600) then queue("Yes or no? " .. word) end
			yesno_said_raw, yesno_said_frame = dlg_last_raw, frame
		elseif choice ~= yesno_choice then say(word, true) end
	end
	if visible then yesno_seen_frame = frame
	elseif frame - (yesno_seen_frame or -1000) > 180 then yesno_said_raw = nil end   -- gone for good: next time it is new
	yesno_visible, yesno_choice = visible, choice
end


------------------------------------------------------------------------------ name entry ----
-- The name keyboard is drawn as pictures. Its cursor is a pixel position in the keyboard's
-- control (recognised by four pointers back into itself); the name typed so far is written into
-- the menu buffer as "<X=18>Retro****" with one star per free letter.
KB = 0x022A517C
KB_ROWS = { [64] = { 32, "1234567890-=" }, [80] = { 40, "qwertyuiop[]" },
	[96] = { 48, "asdfghjkl;'" }, [112] = { 56, "zxcvbnm,./" } }
KB_SPECIAL = { ["24,96"] = "Caps lock", ["24,112"] = "Shift, a capital for the next letter", ["24,136"] = "Change letters",
	["48,136"] = "Accented letters", ["72,136"] = "Symbols", ["96,136"] = "Space",
	["160,136"] = "question mark", ["184,136"] = "Delete", ["208,136"] = "OK, finish the name" }
KB_SAY = { ["-"] = "dash", ["="] = "equals", ["["] = "open bracket", ["]"] = "close bracket",
	[";"] = "semicolon", ["'"] = "apostrophe", [","] = "comma", ["."] = "full stop", ["/"] = "slash" }
local kb_last, kb_name = nil, nil
-- Capitals: the down arrow key is caps lock (on until pressed again), the up arrow key is shift
-- (a capital for the next letter only)
kb_case = { lock = false, shift = false }
function kb_case_press(st, key)
	if key == "Caps lock" then
		st.lock = not st.lock
		queue(st.lock and "Caps lock on" or "Caps lock off")
	elseif key == "Shift, a capital for the next letter" then
		st.shift = not st.shift
		queue(st.shift and "Shift on" or "Shift off")
	end
end
function kb_case_show(st, key)
	if key and #key == 1 and key:match("%a") and (st.lock ~= st.shift) then return "capital " .. key:upper() end
	return key
end
local function kb_key(x, y)
	local sp = KB_SPECIAL[x .. "," .. y]
	if sp then return sp end
	local row = KB_ROWS[y]
	if row then
		local i = math.floor((x - row[1]) / 16 + 0.5) + 1
		local ch = row[2]:sub(i, i)
		if ch ~= "" then return KB_SAY[ch] or ch end
	end
	if y >= 130 then
		if x < 36 then return KB_SPECIAL["24,136"] elseif x < 60 then return KB_SPECIAL["48,136"]
		elseif x < 84 then return KB_SPECIAL["72,136"] elseif x < 150 then return "Space"
		elseif x < 172 then return "question mark"
		elseif x < 196 then return "Delete" else return "OK, finish the name" end
	end
	return nil
end
kb_key_g = kb_key
function companion_name() return COMPANION_NAME and clean(cstring(COMPANION_NAME, 20)) or "" end
local function kb_ok(b)
	return u32(b + 0x20) == b + 0xC and u32(b + 0x24) == b + 8 and u32(b + 0x28) == b + 0x1C
		and u32(b + 0x2C) == b + 0x18
end
local function read_name_entry()
	local b = KB
	local valid = kb_ok(b)
	-- Patty's companion screen has its own keyboard (the same kind of control, elsewhere)
	local companion = false
	if create and create.grid and create.step == 8 and kb_ok(create.grid) and patty_creating() then
		b, valid, companion = create.grid, true, true
	end
	local name = menu_raw_seen:match("^<X=%d+>([^<%*]*)%**$")
	-- before the first letter is typed the buffer still holds the list of steps, with
	-- "Name" (the 8th line) highlighted: the name so far is on that line
	if not name and menu_raw_seen:match("^<PLTT=1[45]>") then
		local i = 0
		for pltt, v in menu_raw_seen:gmatch("<PLTT=(%d+)>([^\\]*)") do
			i = i + 1
			if pltt == "14" and i == 8 then name = (v:gsub("<[XW]=%d+>", "")):gsub("%*", "") end
		end
	end
	if not valid then kb_last, kb_name = nil, nil kb_case.lock, kb_case.shift = false, false return end
	if companion and not name then name = kb_name or "" end
	if not name then return end            -- the buffer is busy for a moment; keep what we had
	name = clean(name)
	local x, y = u16(b + 0x60), u16(b + 0x62)
	local key = kb_key(x, y)
	local pos = x .. "," .. y
	-- the up arrow key switches the letters to capitals, the down arrow key back to small ones
	if last_button_frame == frame and last_button_name == "a" then kb_case_press(kb_case, key) end
	key = kb_case_show(kb_case, key)
	if kb_name == nil then
		say("Name entry. " .. (name ~= "" and ("Name so far: " .. name .. ". ") or "") ..
			"Move with the D-pad, A types a letter. " .. (key or ""), true)
	else
		if name ~= kb_name then
			if #name > #kb_name then kb_case.shift = false say(name:sub(#kb_name + 1) .. ", name is now " .. name, true)
			else say("Deleted, name is now " .. (name ~= "" and name or "empty"), true) end
		end
		if pos ~= kb_last and key then
			say(key, true)
			-- moving on the keyboard again: "Begin your adventure...?" is news the next time
			if create and not menu_raw_seen:find("<N=0>Yes</N>", 1, true) then create.asked = false end
		end
	end
	kb_last, kb_name = pos, name
end

-- The greeting keyboard in Profile Settings (Misc.): the screen's object is pointed to from
-- 0x02108DC0; +0x34/+0x35 are its mode (4, 0x0E while typing the greeting) and +0x94 points to
-- the greeting typed so far. The cursor is a picture (an OAM sprite with tile 0x40, palette 3)
-- drawn 8 pixels up and left of where the name keyboard keeps its cursor; it blinks.
PROFILE_PTR = 0x02108DC0
gk = { on = false, key = nil, text = nil, lock = false, shift = false }
function greeting_key(x, y)
	if y >= 130 then
		if x < 36 then return "Change letters" elseif x < 60 then return "Accented letters"
		elseif x < 84 then return "Symbols" elseif x < 160 then return "Space"
		elseif x < 196 then return "Delete" else return "OK, finish the greeting" end
	end
	return kb_key_g(x, y)
end
function read_greeting_entry()
	local o = u32(PROFILE_PTR)
	local on = inram(o, 0x100) and u8(o + 0x34) == 4 and u8(o + 0x35) == 0x0E and ui_string(14) == "Write your greeting."
	if not on then gk.on, gk.key, gk.text, gk.lock, gk.shift = false, nil, nil, false, false return end
	local tp = u32(o + 0x94)
	local text = inram(tp, 1) and clean(cstring(tp, 80)) or ""
	-- the key the cursor is on: the screen's object +0x184 points to that key's record, which
	-- starts with the key's position (the same positions as the name keyboard: q at 40,80)
	local x, y = nil, nil
	local kr = u32(o + 0x184)
	if inram(kr, 4) then
		local kx, ky = u16(kr), u16(kr + 2)
		if kx < 256 and (ky == 64 or ky == 80 or ky == 96 or ky == 112 or ky == 136) then x, y = kx, ky end
	end
	-- or else the cursor picture (it blinks, and is not drawn on the bottom row)
	if not x then
		for a = 0x02105000, 0x021057F8, 4 do
			local a0, a1, a2 = u16(a), u16(a + 2), u16(a + 4)
			if a2 == 0x3040 and a1 & 0xC000 == 0x8000 and a0 & 0x300 == 0 then x, y = (a1 & 0x1FF) + 8, (a0 & 0xFF) + 8 break end
		end
	end
	local key = x and greeting_key(x, y) or gk.key
	if last_button_frame == frame and last_button_name == "a" then kb_case_press(gk, key) end
	local shown = kb_case_show(gk, key)
	if not gk.on then
		gk.on, gk.key, gk.text = true, key, text
		say("Greeting entry. " .. (text ~= "" and ("Greeting so far: " .. text .. ". ") or "") ..
			"Move with the D-pad, A types a letter. Delete and OK are on the bottom row. " .. (shown or ""), true)
		return
	end
	if text ~= gk.text then
		if #text > #gk.text then gk.shift = false say(text:sub(#gk.text + 1) .. ", greeting is now " .. text, true)
		else say("Deleted, greeting is now " .. (text ~= "" and text or "empty"), true) end
		gk.text = text
	end
	if key and key ~= gk.key then gk.key = key say(shown, true) end
end
------------------------------------------------------------------------------ places --------
MAPCODE, MAPNAME, MAPID = 0x020FB3FC, 0x022A4266, 0x020FB3F0
CAMERA = 0x0210A134
OBJ_TABLE, OBJ_COUNT = 0x02107600, 0x02107680

------------------------------------------------------------------------------ title ---------
-- The title menu is run by the game's script engine, not the menu system, so it has its own reader.
-- Two script variables hold the cursor: one for a cartridge with no adventure log, one with a log.
TITLE_VAR_CLASS = 0x021FE80C
TITLE_MENUS = {
	{ obj = 0x0231624C, id = 0x12D, items = { "Create a new adventure log", "Configure Nintendo Wi-Fi Connection settings" } },
	{ obj = 0x023162D4, id = 0x12E, items = { "Continue your adventure", "Delete adventure log", "Configure Nintendo Wi-Fi Connection settings" } },
}
local title_last, title_frames, title_menu = nil, 0, nil
title_movie = 0
local function read_title()
	if cstring(MAPCODE, 12) ~= "" or u32(PLAYER_PTR) ~= 0 then
		title_last, title_frames, title_deleted, title_moved, title_rebuild = nil, 0, false, nil, false
		for _, m in ipairs(TITLE_MENUS) do m.seen = nil end
		return
	end
	-- the opening movie ("Begin your adventure. START" on the lower screen): the title menus
	-- are not built yet and their memory holds the film
	local o1, o2 = u32(TITLE_MENUS[1].obj), u32(TITLE_MENUS[2].obj)
	if o1 ~= TITLE_VAR_CLASS and o2 ~= TITLE_VAR_CLASS then
		if o1 ~= 0 and cstring(MENU, 8) == "" then
			title_movie = title_movie + 1
			if title_movie == 90 then queue("Opening movie. Press Start to begin your adventure.") end
		else
			title_movie = 0
		end
	elseif title_movie >= 90 then
		title_movie = 0
	end
	if title_last == nil and cstring(MENU, 8) ~= "" then return end   -- character creation, not the title
	-- "Quick save log found ...": its own choice (Load quick save data / Cancel) is up, not the title menu
	-- (nor while the game says it is "Creating backup" on the way into the adventure)
	local pg = cstring(u32(PAGE_START), 200):lower()
	if pg:find("quick save", 1, true) or pg:find("backup", 1, true) then
		title_last, title_frames = nil, 0
		-- its choice is read by the screen reader (read_ui_screen), which only looks for a new
		-- list after a message that ends in one: this message does not, so ask it to look
		if pg ~= title_quick_page then title_quick_page, UI_SAID_RESET = pg, frame end
		return
	end
	title_quick_page = nil
	-- Which of the two menus is up: a log on the cartridge leaves its hero's name in memory, but
	-- deleting the log from this menu does not clear the name, so remember that it was deleted.
	if last_said == "Adventure log deleted." and not title_deleted then title_deleted, title_moved, title_rebuild = true, nil, true end
	-- the menu is built again once the message is closed: wait for that before saying it
	if title_rebuild then
		local m1, m2 = TITLE_MENUS[1], TITLE_MENUS[2]
		if u16(m1.obj + 0x74) ~= 0 and u16(m2.obj + 0x74) == 0 then title_rebuild, title_frames, title_last = false, 0, nil end
		return
	end
	local has_log = cstring(0x020FB258, 12) ~= "" and not title_deleted
	local menu = TITLE_MENUS[has_log and 2 or 1]
	-- and whichever menu's cursor moves is the one on screen
	for _, m in ipairs(TITLE_MENUS) do
		local c = u32(m.obj + 0x28)
		local pressed = (last_button_name == "up" or last_button_name == "down") and frame - last_button_frame < 15
		if pressed and m.seen and c ~= m.seen and u32(m.obj) == TITLE_VAR_CLASS then title_moved = m end
		m.seen = c
	end
	if title_moved then menu = title_moved end
	-- best of all: only the menu on screen has its list of choices filled in
	local filled = {}
	for _, m in ipairs(TITLE_MENUS) do
		if u32(m.obj) == TITLE_VAR_CLASS and u16(m.obj + 6) == m.id and u16(m.obj + 0x74) ~= 0 then filled[#filled + 1] = m end
	end
	if #filled == 1 then menu = filled[1] end
	if u32(menu.obj) ~= TITLE_VAR_CLASS or u16(menu.obj + 6) ~= menu.id then title_last, title_frames = nil, 0 return end
	if menu ~= title_menu then title_menu, title_frames, title_last = menu, 0, nil end
	title_frames = title_frames + 1
	if title_frames < 40 then return end            -- let the adventure log panel finish loading
	local cursor = u32(menu.obj + 0x28)
	local item = menu.items[cursor + 1]
	if not item then return end
	if title_last == nil then queue("Title screen. " .. item)
	elseif cursor ~= title_last then say(item, true) end
	title_last = cursor
end


-- map id -> { code, name }  (names from the game's own debug map list)
MAPIDS = {
	[1]={"K01"}, [3]={"K03"}, [100]={"C01","Stornway"}, [103]={"C01M03","House 3"},
	[104]={"C01M04","Weapon Shop"}, [105]={"C01M05","House 1"}, [106]={"C01M06","House 2"},
	[107]={"C01M07","Armour Shop"}, [108]={"C01M08","Item Shop"}, [109]={"C01M09","Church"},
	[110]={"C01M10"}, [112]={"C01M12","Basement"}, [114]={"C01M14","Interior"},
	[115]={"C01M15","Interior B1 - Dungeon"}, [116]={"C01M16","Interior B1 - Training Room"},
	[117]={"C01M17","Interior Lv 2 - Barracks"}, [118]={"C01M18","Interior Lv 2 - Throneroom"},
	[119]={"C01M19","Interior Lv 2 - Princess"}, [120]={"C01M20","Interior Lv 3"},
	[121]={"C01M21","Interior Lv 3 - Treasure Room"}, [123]={"C01M23","Well"},
	[124]={"C01M24","Underground Passage"}, [125]={"C01M25","Sealed Room"}, [198]={"C01M98","Exterior"},
	[200]={"C02","Gleeba"}, [201]={"C02M01"}, [202]={"C02M02","Mirage Mahal, floor 1"},
	[203]={"C02M03","Mirage Mahal, floor 1, side room"}, [204]={"C02M04","Mirage Mahal, floor 1, back hall"}, [205]={"C02M05","Mirage Mahal, floor 2"},
	[206]={"C02M06","Mirage Mahal, floor 2, side room"}, [207]={"C02M07","Mirage Mahal, floor 3, the dome"}, [208]={"C02M08"}, [209]={"C02M09"},
	[210]={"C02M10","New Well"}, [211]={"C02M11","Inn"}, [212]={"C02M12","Inn Lv 2"},
	[213]={"C02M13","Barracks"}, [214]={"C02M14","Barracks Lv 2"}, [215]={"C02M15","Dried-Up Well"},
	[216]={"C02M16"}, [217]={"C02M17","Casino Lv 1 (Old)"}, [218]={"C02M18","Casino Lv 2 (Old)"},
	[219]={"C02M19","Dance Hall"}, [400]={"C04","Gittingham Palace"}, [401]={"C04M01","South"},
	[402]={"C04M02","East"}, [403]={"C04M03","West"}, [404]={"C04M04","North"}, [405]={"C04M05","North Lv 2"},
	[406]={"C04M06"}, [407]={"C04M07","Lv 2"}, [408]={"C04M08","Lv 3"}, [409]={"C04M09","Lv 4"},
	[410]={"C04M10"}, [1100]={"M01","Angel Falls"}, [1101]={"M01M01","House A"}, [1102]={"M01M02","Inn"},
	[1103]={"M01M03"}, [1104]={"M01M04","Stable"}, [1105]={"M01M05","Mayor's House"}, [1106]={"M01M06"},
	[1107]={"M01M07","Erinn's House"}, [1108]={"M01M08"}, [1109]={"M01M09","Mayor's House Lv 2"},
	[1110]={"M01M10","Erinn's House Lv 2"}, [1111]={"M01M11"}, [1112]={"M01M12"}, [1200]={"M02","Zere"},
	[1201]={"M02M01","Petra's House"}, [1202]={"M02M02"}, [1203]={"M02M03"}, [1204]={"M02M04","House"},
	[1205]={"M02M05","Cave"}, [1206]={"M02M06","Petra's house B1"}, [1207]={"M02M07"},
	[1300]={"M03","Coffinwell"}, [1301]={"M03M01"}, [1302]={"M03M02","Inn Roof"}, [1303]={"M03M03"},
	[1304]={"M03M04","House B"}, [1305]={"M03M05","House B Lv 2"}, [1306]={"M03M06","Weapon & Armour Shop"},
	[1307]={"M03M07"}, [1308]={"M03M08","House C"}, [1309]={"M03M09"}, [1310]={"M03M10"},
	[1311]={"M03M11","Scholar's House"}, [1312]={"M03M12","Scholar's Study"}, [1313]={"M03M13"},
	[1500]={"M05","Porth Llaffan"}, [1501]={"M05M01"}, [1502]={"M05M02"}, [1503]={"M05M03"},
	[1504]={"M05M04"}, [1505]={"M05M05","Mayor's House"}, [1506]={"M05M06"}, [1700]={"M07","Zere Rocks"},
	[1701]={"M07M01","north east house"}, [1705]={"M07M05","room by the stone tree"}, [1706]={"M07M06","cellar"},
	[1800]={"M08","Dourbridge"}, [1801]={"M08M01"}, [1802]={"M08M02"}, [1803]={"M08M03","Mason's House"},
	[1804]={"M08M04","Bar on Left Under Bridge"}, [1805]={"M08M05","Item shop on Right Under Bridge"},
	[1806]={"M08M06"}, [1807]={"M08M07","Cap'n Meddlin's 'Castle'"},
	[1808]={"M08M08","Basement on Right Under Bridge"}, [1900]={"M09","Bloomingdale"},
	[1901]={"M09M01"}, [1902]={"M09M02","Workshop"}, [1903]={"M09M03"},
	[1904]={"M09M04","Marion's House"}, [1905]={"M09M05","Marion's House Lv 2"},
	[1906]={"M09M06","Marion's House garden"}, [1907]={"M09M07","Terrace House"},
	[1908]={"M09M08","Craftsman's House"}, [1909]={"M09M09"}, [1910]={"M09M10"},
	[1911]={"M09M11","Inn B1"}, [1912]={"M09M12","Haunted House"}, [1913]={"M09M13","Haunted House B1"},
	[1914]={"M09M14"}, [1915]={"M09M15","Marion Bloome (Sepia)"},
	[1916]={"M09M16","x Marion Bloome garden (Sepia)"}, [2000]={"M10","Batsureg"}, [2001]={"M10M01"},
	[2002]={"M10M02"}, [2003]={"M10M03","Yurt A"}, [2004]={"M10M04","Yurt B"}, [2005]={"M10M05"},
	[2006]={"M10M06","Yurt C (Batzorig)"}, [2007]={"M10M07","Village Head's Yurt"},
	[2100]={"M11","Swinedimples Academy"}, [2101]={"M11M01","Swinedimples Academy, school hall"}, [2102]={"M11M02","Swinedimples Academy, corridor"},
	[2103]={"M11M03","Swinedimples Academy, main building, floor 1"}, [2104]={"M11M04","Swinedimples Academy, chapel"}, [2105]={"M11M05","Swinedimples Academy, main building, floor 2"},
	[2106]={"M11M06","Swinedimples Academy, small room on the main building's roof"}, [2107]={"M11M07","Swinedimples Academy, dormitory, floor 1, the cafeteria"},
	[2108]={"M11M08","Swinedimples Academy, dormitory, floor 2"}, [2109]={"M11M09","Swinedimples Academy, dormitory, floor 3, small room"},
	[2200]={"M12","Wormwood Creek"}, [2201]={"M12M01"}, [2202]={"M12M02"}, [2203]={"M12M03"},
	[2204]={"M12M04"}, [2205]={"M12M05"}, [2206]={"M12M06"}, [2207]={"M12M07","x Exterior (Sepia)"},
	[2208]={"M12M08","x House (Sepia)"}, [2209]={"M12M09","x Church (Sepia)"}, [2210]={"M12M10"},
	[2211]={"M12M11"}, [2300]={"M13","Upover"}, [2301]={"M13M01","House 01"}, [2302]={"M13M02","House 02"},
	[2303]={"M13M03","House 03"}, [2304]={"M13M04"}, [2305]={"M13M05"}, [2306]={"M13M06"},
	[2307]={"M13M07"}, [2308]={"M13M08"}, [2309]={"M13M09"},
	[2310]={"M13M10","Underground Passage & Cave"}, [2311]={"M13M11"}, [2399]={"M13M99"},
	[4100]={"X01","Observatory"}, [4101]={"X01M01","Exterior 1"}, [4103]={"X01M03","Exterior 3"},
	[4104]={"X01M04","Exterior 4"}, [4105]={"X01M05","Lv 1-1"}, [4106]={"X01M06","Lv 1-2"},
	[4107]={"X01M07"}, [4109]={"X01M09"}, [4110]={"X01M10"}, [4200]={"X02","Alltrades Abbey"},
	[4201]={"X02M01"}, [4202]={"X02M02","Interior B1"}, [4300]={"X03","Realm of the Almighty"},
	[4301]={"X03M01","Realm of the Almighty 1"}, [4302]={"X03M02","Realm of the Almighty 2"},
	[4303]={"X03M03","Temple of the Almighty"}, [4304]={"X03M04","Temple of the Almighty Lv 2"},
	[4305]={"X03M05","Small Temple 1"}, [4306]={"X03M06","Small Temple 2"},
	[4309]={"X03M09","Temple of the Almighty Lv 1 (Sepia)"}, [4400]={"X04","Realm of the Mighty"},
	[4401]={"X04M01","Exterior 2"}, [4402]={"X04M02"}, [4403]={"X04M03","Realm of the Mighty -"},
	[4404]={"X04M04","Interior 1"}, [4405]={"X04M05","Interior 1-A"}, [4406]={"X04M06","Interior 1-B"},
	[4407]={"X04M07","Interior 1-C"}, [4408]={"X04M08","Interior 2"}, [4409]={"X04M09","Interior 3"},
	[4410]={"X04M10","Interior 4"}, [4411]={"X04M11","Interior 5"}, [4412]={"X04M12","Interior 6"},
	[4413]={"X04M13","Interior 7"}, [4414]={"X04M14","Disc 1"}, [4415]={"X04M15","Exterior - Disc"},
	[4416]={"X04M16","Disc 2"}, [4417]={"X04M17","Disc 3"}, [4418]={"X04M18","Disc 4"},
	[4419]={"X04M19","Disc 5"}, [4420]={"X04M20","Disc 6"}, [4421]={"X04M21","Disc 7"},
	[4422]={"X04M22","Exterior - Summit"}, [4423]={"X04M23","Summit -"}, [4424]={"X04M24","Summit - Lv 2"},
	[4425]={"X04M25","Corvus Appears"}, [4498]={"X04M98"}, [4499]={"X04M99"},
	[4500]={"X05","Observatory (After Attack)"}, [4501]={"X05M01"}, [4503]={"X05M03"},
	[4504]={"X05M04"}, [4505]={"X05M05"}, [4506]={"X05M06"}, [4507]={"X05M07"},
	[4509]={"X05M09"}, [4510]={"X05M10"}, [4511]={"X05M11","Exterior 4 (Destroyed)"},
	[4512]={"X05M12","For Ending (All Together)"}, [4513]={"X05M13","Lv 2 (sepia)"}, [5101]={"S01M01"},
	[5102]={"S01M02"}, [5200]={"S02","Loch Storn"}, [5300]={"S03","Eastern Checkpoint"},
	[5301]={"S03M01","Barracks"}, [5400]={"S04","Hexagon Hill"}, [5500]={"S05","Cuddiedig Cliff"},
	[5600]={"S06","Hunters' Yurts"}, [5601]={"S06M01"}, [5602]={"S06M02","Gortress"},
	[5700]={"S07","Gortress"}, [5701]={"S07M01","Cells - Stairs"}, [5702]={"S07M02","Watchtower -"},
	[5703]={"S07M03","Watchtower - Lv 2"}, [5704]={"S07M04","Gortress - Lv 2"},
	[5705]={"S07M05","Gortress - B1"}, [5706]={"S07M06","Slurry Quay"}, [5707]={"S07M07","Exterior - Cells"},
	[5800]={"S08","Slurry Quay"}, [5801]={"S08M01"}, [5900]={"S09","Ship - Deck"},
	[5901]={"S09M01","Captain's Cabin"}, [5902]={"S09M02","Passenger Cabin"}, [5903]={"S09M03","Hold"},
	[6000]={"S10","Mountain Hut"}, [6001]={"S10M01","Interior"}, [6100]={"S11","Ulbaruun Cave"},
	[6101]={"S11M01","Interior of the cave"}, [6200]={"S12","Bloomingdale Region"}, [6201]={"S12M01"},
	[6202]={"S12M02","Hope Springs"}, [6302]={"S13M02"}, [6303]={"S13M03"},
	[6304]={"S13M04","Exterior (Sepia)"}, [6305]={"S13M05","Cave (Sepia)"}, [6401]={"S14M01"},
	[6402]={"S14M02","Starflight Express - Carriage 3"}, [6403]={"S14M03","Starflight Express - ???"},
	[6404]={"S14M04","Starflight Express - Carriage 3, Small Room"}, [6405]={"S14M05"},
	[6500]={"S15","Wyrmward"}, [7100]={"D01","The Hexagon"}, [7101]={"D01M01"}, [7102]={"D01M02","B1"},
	[7103]={"D01M03","B2"}, [7104]={"D01M04","B1-A"}, [7105]={"D01M05","B1-B"}, [7301]={"D03M01"},
	[7302]={"D03M02","Interior - North-Western Tower"}, [7303]={"D03M03","Interior - B1"},
	[7304]={"D03M04","Interior - Eastern Tower"}, [7305]={"D03M05","Interior - Western Tower"},
	[7306]={"D03M06","Interior - Lv 2, Northern Tower Throneroom"},
	[7307]={"D03M07","Interior - Lv 1, Princess's Room"}, [7400]={"D04","Quarantomb"},
	[7401]={"D04M01","Inside the Shrine"}, [7402]={"D04M02","Interior -"}, [7403]={"D04M03"},
	[7601]={"D06M01","Exterior 01"}, [7602]={"D06M02","Interior - Lv 1-01"},
	[7603]={"D06M03","Interior - Lv 1-02"}, [7604]={"D06M04","Interior - Lv 2"}, [7605]={"D06M05","Exterior 02"},
	[7700]={"D07","Heights of Loneliness"}, [7701]={"D07M01","Heights of Loneliness - Lv 1"},
	[7702]={"D07M02","Heights of Loneliness - Lv 2"}, [7703]={"D07M03","Heights of Loneliness - Lv 3"},
	[7704]={"D07M04","Heights of Loneliness - Lv 4"}, [7705]={"D07M05","Heights of Loneliness - Lv 5"},
	[7706]={"D07M06","Heights of Loneliness - Lv 6"}, [7707]={"D07M07","Heights of Loneliness - Lv 7"},
	[7708]={"D07M08","Heights of Loneliness, ladder room off floor 1"}, [7709]={"D07M09","Heights of Loneliness, outside"},
	[7802]={"D08M02","The Plumbed Depths, B1, the start"}, [7803]={"D08M03","The Plumbed Depths, B1, the main floor"},
	[7804]={"D08M04","The Plumbed Depths, B1, the ghost king's room"}, [7805]={"D08M05","The Plumbed Depths, B2, the watery floor"}, [7806]={"D08M06","The Plumbed Depths, B3, where the Queen is"},
	[7807]={"D08M07","The Plumbed Depths, B1, the jail"}, [7808]={"D08M08","The Plumbed Depths, B2, the graves"},
	[7809]={"D08M09","The Plumbed Depths, B3, the boss's room"}, [7900]={"D09","The Bad Cave"}, [7901]={"D09M01","The Bad Cave - Lv 1"},
	[7902]={"D09M02","The Bad Cave, the caves under Lv 1"}, [7903]={"D09M03","The Bad Cave - Lv 1, side room"}, [7904]={"D09M04","The Bad Cave - B1"},
	[7905]={"D09M05","The Bad Cave - B2"}, [7906]={"D09M06","The Bad Cave - B2, the boss's lair"}, [8201]={"D12M01"},
	[8202]={"D12M02"}, [8203]={"D12M03"}, [8204]={"D12M04"}, [8205]={"D12M05"},
	[8206]={"D12M06","Gerzuun - Underground Passage"}, [8207]={"D12M07","Hidden Passage"},
	[8208]={"D12M08","Depths"}, [8301]={"D13M01","Swinedimples Old School, B1, the library"}, [8302]={"D13M02","Swinedimples Old School, B2, the way to the classroom"},
	[8303]={"D13M03","Swinedimples Old School, B2, the classroom"}, [8400]={"D14","The Bowhole"}, [8401]={"D14M01","Cave 2 -"},
	[8402]={"D14M02","Cave 3 - B1"}, [8403]={"D14M03","Cave 4 -"}, [8404]={"D14M04","Cave 5 - B2"},
	[8405]={"D14M05","Cave 6 - B3"}, [8406]={"D14M06","Cave 7 - B4"}, [8407]={"D14M07","Cave 8 - B4 Interior"},
	[8602]={"D16M02"}, [8603]={"D16M03","Exterior - Lv 2"}, [8604]={"D16M04","Interior - Lv 3"},
	[8605]={"D16M05","Interior - Lv 4-1"}, [8606]={"D16M06","Interior - Lv 4-2"},
	[8607]={"D16M07","Interior - Lv 4-3"}, [8608]={"D16M08","Interior - Lv 5"},
	[8609]={"D16M09","Interior - Lv 6"}, [8610]={"D16M10","Exterior - Lv 6"},
	[8611]={"D16M11","Interior - Lv 7"}, [8612]={"D16M12"}, [8613]={"D16M13","Interior - Summit Interior"},
	[8701]={"D17M01"}, [8702]={"D17M02","Oubliette - B3"}, [8703]={"D17M03","B3"}, [8704]={"D17M04","B4"},
	[8705]={"D17M05","B5"}, [8706]={"D17M06","B6"}, [8707]={"D17M07"}, [9000]={"T01","Tower of Trades"},
	-- (the game's map list gives each floor's full name before its code: these were one floor off)
	[9001]={"T01M01","Tower of Trades - Lv 1"}, [9002]={"T01M02","Tower of Trades - Lv 2"},
	[9003]={"T01M03","Tower of Trades - Lv 3"}, [9004]={"T01M04","Tower of Trades - Lv 4"},
	[9005]={"T01M05","Tower of Trades - Lv 5"}, [9006]={"T01M06","Tower of Trades - Lv 6"}, [9007]={"T01M07","Tower of Trades - Lv 7"},
	[9008]={"T01M08","Ceremonial Chamber"}, [9100]={"T02","Tower of Nod"}, [9101]={"T02M01"},
	[9102]={"T02M02","Tower of Nod - Lv 3"}, [9103]={"T02M03","Tower of Nod - Lv 4"},
	[9104]={"T02M04","Tower of Nod - Lv 5"}, [9105]={"T02M05"}, [9106]={"T02M06","Lv 5 Exterior"},
	[9107]={"T02M07"}, [9108]={"T02M08","Exterior - Top"}, [9199]={"T02M99"}, [10000]={"O00","Ocean"},
	[10100]={"O01"}, [15100]={"H01","Island Shrine"}, [15200]={"H02","Way-Out Well"},
	[15300]={"H03","Pool of Spirits"}, [15400]={"H04","Forest Clearing"}, [15500]={"H05","Nicholas's Cabin"},
	[15600]={"H06","Woody Nickitt's House"}, [15700]={"H07","Tree in Lake"}, [15800]={"H08","Sequoia's Hideout"},
	[15900]={"H09","Uhohasis"}, [16000]={"H10","Herman's House"}, [16100]={"H11","Chris Cringle's Cottage"},
	[16200]={"H12","Chris Cringle's Paddock"}, [16300]={"H13","Brian's Cave"}, [16400]={"H14","Sealed Well"},
	[16500]={"H15","Doris's House"}, [16600]={"H16","Monster Research Institute"},
	[16700]={"H17","Eastern Wormwood"}, [16800]={"H18","Mountaintop Well - South"},
	[16900]={"H19","Western Wormwood"}, [17000]={"H20","Wyrmtail"}, [19997]={"F99M02"},
	[19998]={"F99M01"}, [19999]={"F99"}, [20000]={"K02"}, [20001]={"F01"},
	[20002]={"F02","Western Stornway Region"}, [20003]={"F03"}, [20004]={"F04","Doomingale Forest"},
	[20005]={"F05","Eastern Coffinwell Region"}, [20006]={"F06","Western Coffinwell Region"},
	[20007]={"F07","Newid Isle"}, [20008]={"F08"}, [20009]={"F09","Slurry Coast"},
	[20010]={"F10","fields round Bloomingdale"}, [20011]={"F11","Dourbridge Region"}, [20012]={"F12","Lonely Plains"},
	[20013]={"F13"}, [20014]={"F14"}, [20015]={"F15","Djust Desert"}, [20016]={"F16","Hermany"},
	[20017]={"F17","Pluvi Isle"}, [20018]={"F18","Snowberia"}, [20019]={"F19","Cringle Coast"},
	[20020]={"F20","Urdus Marshland"}, [20021]={"F21","Iluugazar Plains"}, [20022]={"F22","Mt Ulzuun"},
	[20023]={"F23","Mt Ulbaruun"}, [20024]={"F24","Khaalag Coast"}, [20025]={"F25","Ondor Cliffs"},
	[20026]={"F26","Eastern Wormwood Region"}, [20027]={"F27","Western Wormwood Region"},
	[20028]={"F28","Wormwood Canyon"}, [20029]={"F29","Wyrmtail Region"}, [20030]={"F30","Wyrmwing Region"},
	[20031]={"F31"}, [20032]={"F32","Wyrmsmaw Region"}, [20033]={"F33","Wyrmneck Region"},
	[20034]={"F34","The Gittish Empire"}, [20038]={"F38","Eastern Stornway Region"},
	[20039]={"F39","Snowberian Coast"}, [20040]={"F40","Lonely Coast"}, [20041]={"F41"}, [20042]={"F42"},
	[20043]={"F43"}, [20044]={"F44"}, [20045]={"F45"}, [20046]={"F46"}, [20047]={"F47"},
	[20048]={"F48"}, [20049]={"F49"}, [20050]={"F50"}, [20051]={"F51"}, [20052]={"F52"},
	[20053]={"F53"}, [20054]={"F54"}, [20055]={"F55"}, [20056]={"F56"},
	[20057]={"F57","Hermany (Starflight)"}, [20058]={"F58"}, [20059]={"F59"}, [20060]={"F60"},
	[20061]={"F61"}, [20062]={"F62"}, [20063]={"F63","Zere Region"}, [20101]={"F01M01"},
	[20102]={"F01M02"}, [20111]={"F10M01","Bloomingdale (ending)"}, [20207]={"F07M02","Newid Isle (ending)"},
	[20341]={"F34M01","The Gittish Empire (ending)"}, [40001]={"Z00M01","Treasure Map -"},
	[40002]={"Z00M02","Treasure Map - Lv 2"}, [40003]={"Z00M03","Treasure Map - Lv 3"},
	[40004]={"Z00M04","Treasure Map - Lv 4"}, [40005]={"Z00M05","Treasure Map - Lv 5"},
	[40006]={"Z00M06","Treasure Map - Lv 6"}, [40007]={"Z00M07","Treasure Map - Lv 7"},
	[40008]={"Z00M08","Treasure Map - Lv 8"}, [40009]={"Z00M09","Treasure Map - Lv 9"},
	[40010]={"Z00M10","Treasure Map - Lv 10"}, [40011]={"Z00M11","Treasure Map - Lv 11"},
	[40012]={"Z00M12","Treasure Map - Lv 12"}, [40013]={"Z00M13","Treasure Map - Lv 13"},
	[40014]={"Z00M14","Treasure Map - Lv 14"}, [40015]={"Z00M15","Treasure Map - Lv 15"},
	[40016]={"Z00M16","Treasure Map - Lv 16"}, [40021]={"Z00M21"}, [40022]={"Z00M22"},
	[40023]={"Z00M23"}, [40024]={"Z00M24"}, [40025]={"Z00M25"}, [40026]={"Z00M26"},
	[40027]={"Z00M27"}, [40028]={"Z00M28"}, [40029]={"Z00M29"}, [40030]={"Z00M30"},
	[40031]={"Z00M31"}, [40032]={"Z00M32"}, [40033]={"Z00M33"}, [40034]={"Z00M34"},
	[40035]={"Z00M35"}, [40036]={"Z00M36"}, [40041]={"Z00M41"}, [40042]={"Z00M42"},
	[40043]={"Z00M43"}, [40044]={"Z00M44"}, [40045]={"Z00M45"}, [40046]={"Z00M46"},
	[40047]={"Z00M47"}, [40048]={"Z00M48"}, [40049]={"Z00M49"}, [40050]={"Z00M50"},
	[40051]={"Z00M51"}, [40052]={"Z00M52"}, [40053]={"Z00M53"}, [40054]={"Z00M54"},
	[40055]={"Z00M55"}, [40056]={"Z00M56"}, [40061]={"Z00M61"}, [40062]={"Z00M62"},
	[40063]={"Z00M63"}, [40064]={"Z00M64"}, [40065]={"Z00M65"}, [40066]={"Z00M66"},
	[40067]={"Z00M67"}, [40068]={"Z00M68"}, [40069]={"Z00M69"}, [40070]={"Z00M70"},
	[40071]={"Z00M71"}, [40072]={"Z00M72"}, [40073]={"Z00M73"}, [40074]={"Z00M74"},
	[40075]={"Z00M75"}, [40076]={"Z00M76"}, [40081]={"Z00M81"}, [40082]={"Z00M82"},
	[40083]={"Z00M83"}, [40084]={"Z00M84"}, [40085]={"Z00M85"}, [40086]={"Z00M86"},
	[40087]={"Z00M87"}, [40088]={"Z00M88"}, [40089]={"Z00M89"}, [40090]={"Z00M90"},
	[40091]={"Z00M91"}, [40092]={"Z00M92"}, [40093]={"Z00M93"}, [40094]={"Z00M94"},
	[40095]={"Z00M95"}, [40096]={"Z00M96"}, [40101]={"Z01M01","Natural Level 1"},
	[40102]={"Z01M02","Natural Level 2"}, [40103]={"Z01M03","Natural Level 3"},
	[40104]={"Z01M04","Natural Level 4"}, [40105]={"Z01M05","Natural Level 5"},
	[40106]={"Z01M06","Natural Level 6"}, [40107]={"Z01M07","Natural Level 7"},
	[40108]={"Z01M08","Natural Level 8"}, [40109]={"Z01M09","Natural Level 9"},
	[40110]={"Z01M10","Natural Level 10"}, [40111]={"Z01M11","Natural Level 11"},
	[40112]={"Z01M12","Natural Level 12"}, [40201]={"Z02M01","Man-Made Level 1"},
	[40202]={"Z02M02","Man-Made Level 2"}, [40203]={"Z02M03","Man-Made Level 3"},
	[40204]={"Z02M04","Man-Made Level 4"}, [40205]={"Z02M05","Man-Made Level 5"},
	[40206]={"Z02M06","Man-Made Level 6"}, [40207]={"Z02M07","Man-Made Level 7"},
	[40208]={"Z02M08","Man-Made Level 8"}, [40209]={"Z02M09","Man-Made Level 9"},
	[40210]={"Z02M10","Man-Made Level 10"}, [40211]={"Z02M11","Man-Made Level 11"},
	[40212]={"Z02M12","Man-Made Level 12"}, [40301]={"Z03M01","Icy Level 1"}, [40302]={"Z03M02","Icy Level 2"},
	[40303]={"Z03M03","Icy Level 3"}, [40304]={"Z03M04","Icy Level 4"}, [40305]={"Z03M05","Icy Level 5"},
	[40306]={"Z03M06","Icy Level 6"}, [40307]={"Z03M07","Icy Level 7"}, [40308]={"Z03M08","Icy Level 8"},
	[40309]={"Z03M09","Icy Level 9"}, [40310]={"Z03M10","Icy Level 10"}, [40311]={"Z03M11","Icy Level 11"},
	[40312]={"Z03M12","Icy Level 12"}, [40401]={"Z04M01","Watery Level 1"}, [40402]={"Z04M02","Watery Level 2"},
	[40403]={"Z04M03","Watery Level 3"}, [40404]={"Z04M04","Watery Level 4"},
	[40405]={"Z04M05","Watery Level 5"}, [40406]={"Z04M06","Watery Level 6"},
	[40407]={"Z04M07","Watery Level 7"}, [40408]={"Z04M08","Watery Level 8"},
	[40409]={"Z04M09","Watery Level 9"}, [40410]={"Z04M10","Watery Level 10"},
	[40411]={"Z04M11","Watery Level 11"}, [40412]={"Z04M12","Watery Level 12"},
	[40501]={"Z05M01","Fiery Level 1"}, [40502]={"Z05M02","Fiery Level 2"}, [40503]={"Z05M03","Fiery Level 3"},
	[40504]={"Z05M04","Fiery Level 4"}, [40505]={"Z05M05","Fiery Level 5"}, [40506]={"Z05M06","Fiery Level 6"},
	[40507]={"Z05M07","Fiery Level 7"}, [40508]={"Z05M08","Fiery Level 8"}, [40509]={"Z05M09","Fiery Level 9"},
	[40510]={"Z05M10","Fiery Level 10"}, [40511]={"Z05M11","Fiery Level 11"},
	[40512]={"Z05M12","Fiery Level 12"}, [41101]={"Z01M95","Natural Level Boss Floor"}, [41102]={"Z01M96"},
	[41103]={"Z01M97"}, [41104]={"Z01M98"}, [41105]={"Z01M99"},
	[41201]={"Z02M95","Man-Made Level Boss Floor"}, [41202]={"Z02M96"}, [41203]={"Z02M97"},
	[41204]={"Z02M98"}, [41205]={"Z02M99"}, [41301]={"Z03M95","Icy Level Boss Floor"},
	[41302]={"Z03M96"}, [41303]={"Z03M97"}, [41304]={"Z03M98"}, [41305]={"Z03M99"},
	[41401]={"Z04M95","Watery Level Boss Floor"}, [41402]={"Z04M96"}, [41403]={"Z04M97"},
	[41404]={"Z04M98"}, [41405]={"Z04M99"}, [41501]={"Z05M95","Fiery Level Boss Floor"},
	[41502]={"Z05M96"}, [41503]={"Z05M97"}, [41504]={"Z05M98"},
	[41505]={"Z05M99","R - Quester's Rest"}, [50101]={"R01M01","Lobby Interior 1"},
	[50102]={"R01M02","Lounge Interior 1"}, [50103]={"R01M03","Guest Room Interior 1"},
	[50107]={"R01M07","Guardian Fountain"}, [50108]={"R01M08","Royal Suites - Corridor"},
	[50109]={"R01M09","Royal Suites - East"}, [50110]={"R01M10","Royal Suites - West"},
	[50201]={"R02M01","Lobby Interior 2"}, [50202]={"R02M02","Lounge Interior 2"},
	[50203]={"R02M03","Guest Room Interior 2"}, [50204]={"R02M04","Cafeteria Interior 2"},
	[50205]={"R02M05","Executive Suite Interior 2"}, [50301]={"R03M01","Lobby Interior 3"},
	[50302]={"R03M02","Lounge Interior 3"}, [50303]={"R03M03","Guest Room Interior 3"},
	[50304]={"R03M04","Cafeteria Interior 3"}, [50305]={"R03M05","Executive Suite Interior 3"},
	[50306]={"R03M06","Library Interior 3"}, [50401]={"R04M01","Lobby Interior 4"},
	[50402]={"R04M02","Lounge Interior 4"}, [50403]={"R04M03","Guest Room Interior 4"},
	[50404]={"R04M04","Cafeteria Interior 4"}, [50405]={"R04M05","Executive Suite Interior 4"},
	[50406]={"R04M06","Library Interior 4"}, [50501]={"R05M01","VIP - Cannock"},
	[50502]={"R05M01","VIP - Cannock"}, [50503]={"R05M01","VIP - Cannock"}, [50504]={"R05M01","VIP - Cannock"},
	[50505]={"R05M01","VIP - Cannock"}, [50506]={"R05M01","VIP - Cannock"}, [50507]={"R05M01","VIP - Cannock"},
	[50508]={"R05M01","VIP - Cannock"}, [50509]={"R05M01","VIP - Cannock"}, [50510]={"R05M01","VIP - Cannock"},
	[50511]={"R05M01","VIP - Cannock"}, [50512]={"R05M01","VIP - Cannock"}, [50513]={"R05M01","VIP - Cannock"},
	[50514]={"R05M01","VIP - Cannock"}, [50515]={"R05M01","VIP - Cannock"}, [50516]={"R05M01","VIP - Cannock"},
	[50517]={"R05M01","VIP - Cannock"}, [50518]={"R05M01","VIP - Cannock"}, [50519]={"R05M01","VIP - Cannock"},
	[50520]={"R05M01","VIP - Cannock"}, [50521]={"R05M01","VIP - Cannock"}, [50522]={"R05M01","VIP - Cannock"},
	[50523]={"R05M01","VIP - Cannock"}, [51101]={"E01M01","Credits B"}, [51102]={"E01M02","Credits C"},
	[51103]={"E01M03","Credits D"}, [51104]={"E01M04","Credits F"}, [51105]={"E01M05","Credits H"},
	[51106]={"E01M06","Credits I"}, [51107]={"E01M07","Credits S"}, [51108]={"E01M08","Credits T"},
	[51109]={"E01M09","Credits J"}, [51110]={"E01M10","Credits K"}, [51111]={"E01M11","Credits L"},
}

-- Names the table above was missing, taken from the game's own map list (data/map/maplist9.bin):
-- each map's record gives its code and its name, such as M01M06 "Church" in Angel Falls.
MAP_NAMES_FROM_GAME = {
	[110]="Well", [201]="Exterior", [208]="House 1", [209]="House 2", [216]="Church",
	[406]="Lv 1", [410]="Metamorphosis Event", [1103]="Item Shop", [1106]="Church", [1108]="Well",
	[1111]="Opening Event", [1112]="Opening (Background)", [1202]="Church", [1203]="Inn", [1207]="Well",
	[1301]="Inn", [1303]="House A", [1307]="Church", [1309]="Mayor's House Lv 1", [1310]="Mayor's House Lv 2",
	[1313]="Well", [1501]="Inn", [1502]="House", [1503]="Item Shop", [1504]="Weapon & Armour Shop",
	[1506]="Church", [1701]="Petra's House", [1705]="Cave", [1801]="House 1", [1802]="House 2",
	[1806]="Inn", [1901]="Mayor's House", [1903]="Church", [1909]="Inn Lv 1", [1910]="Inn Lv 2",
	[1914]="Well", [2001]="Weapon & Armour Shop", [2002]="Inn", [2005]="Cave", [2201]="Inn",
	[2202]="Weapon & Armour Shop", [2203]="Item Shop", [2204]="House", [2205]="Church", [2206]="Well",
	[2210]="Serena Flashback Event", [2211]="Serena Flashback Event Cont.", [2304]="Inn", [2305]="Item Shop", [2306]="Weapon Shop",
	[2307]="Armour Shop", [2308]="Mayor's House", [2309]="Church", [2311]="Well", [2399]="All Events",
	[4107]="Lv 2", [4109]="Lv 4", [4110]="Lv 4 - For Events", [4201]="Interior Lv 1", [4402]="Exterior 3",
	[4498]="For Events", [4499]="All Events", [4501]="Exterior 3", [4503]="Exterior 3", [4504]="Exterior 4",
	[4505]="Lv 1-1", [4506]="Lv 1-2", [4507]="Lv 2", [4509]="Lv 4", [4510]="Lv 4 (For Events)",
	[5101]="Exterior", [5102]="Event", [5601]="Yurt A", [5801]="Inn", [6201]="Interior - Lv 1",
	[6302]="Exterior", [6303]="Cave", [6401]="Starflight Express - Carriage 1", [6405]="For Events", [7101]="Lv 1",
	[7301]="Exterior", [7403]="Interior - B1", [7901]="Interior - Lv 1-01", [7902]="Interior - Lv 1-02", [7904]="Interior - B1",
	[8201]="Exterior", [8202]="Church", [8203]="Interior - B1", [8204]="Yurt A", [8205]="Well",
	[8302]="Interior - B2", [8602]="Interior - Lv 2", [8612]="Exterior - Summit", [8701]="B1", [8707]="N - Scenario Events (All Together)",
	[9001]="Lv 1", [9101]="Lv 1", [9105]="Lv 5", [9107]="Lv 6", [9199]="For IN Events Only",
}
for id, name in pairs(MAP_NAMES_FROM_GAME) do
	if MAPIDS[id] and not MAPIDS[id][2] then MAPIDS[id][2] = name end
end

AREAS = {
	C01="Stornway", C02="Gleeba", C04="Gittingham Palace", D01="The Hexagon", D04="Quarantomb",
	D07="Heights of Loneliness", D09="The Bad Cave", D14="The Bowhole", F02="Western Stornway Region",
	F04="Doomingale Forest", F05="Eastern Coffinwell Region", F06="Western Coffinwell Region", F07="Newid Isle",
	F09="Slurry Coast", F10="fields round Bloomingdale", F11="Dourbridge Region", F12="Lonely Plains", F15="Djust Desert",
	F16="Hermany", F17="Pluvi Isle", F18="Snowberia", F19="Cringle Coast", F20="Urdus Marshland",
	F21="Iluugazar Plains", F22="Mt Ulzuun", F23="Mt Ulbaruun", F24="Khaalag Coast", F25="Ondor Cliffs",
	F26="Eastern Wormwood Region", F27="Western Wormwood Region", F28="Wormwood Canyon", F29="Wyrmtail Region",
	F30="Wyrmwing Region", F32="Wyrmsmaw Region", F33="Wyrmneck Region", F34="The Gittish Empire",
	F38="Eastern Stornway Region", F39="Snowberian Coast", F40="Lonely Coast", F57="Hermany (Starflight)",
	F63="Zere Region", H01="Island Shrine", H02="Way-Out Well", H03="Pool of Spirits", H04="Forest Clearing",
	H05="Nicholas's Cabin", H06="Woody Nickitt's House", H07="Tree in Lake", H08="Sequoia's Hideout",
	H09="Uhohasis", H10="Herman's House", H11="Chris Cringle's Cottage", H12="Chris Cringle's Paddock",
	H13="Brian's Cave", H14="Sealed Well", H15="Doris's House", H16="Monster Research Institute",
	H17="Eastern Wormwood", H18="Mountaintop Well - South", H19="Western Wormwood", H20="Wyrmtail",
	M01="Angel Falls", M02="Zere", M03="Coffinwell", M05="Porth Llaffan", M07="Zere Rocks", M08="Dourbridge",
	M09="Bloomingdale", M10="Batsureg", M11="Swinedimples Academy", M12="Wormwood Creek",
	M13="Upover", O00="Ocean", S02="Loch Storn", S03="Eastern Checkpoint", S04="Hexagon Hill",
	S05="Cuddiedig Cliff", S06="Hunters' Yurts", S07="Gortress", S08="Slurry Quay", S09="Ship - Deck",
	S10="Mountain Hut", S11="Ulbaruun Cave", S12="Bloomingdale Region", S15="Wyrmward", T01="Tower of Trades",
	T02="Tower of Nod", X01="Observatory", X02="Alltrades Abbey", X03="Realm of the Almighty",
	X04="Realm of the Mighty", X05="Observatory (After Attack)",
	-- from the game's own map list (the name before each area's first map)
	S01="Mountain Pass", D03="Brigadoom", D06="Tywll Cave", D12="Gerzuun", D13="Swinedimples Old School",
	D17="Oubliette", S14="Starflight Express", Z00="Grotto",
}
-- item number -> name, read from the game's own item table
ITEM_NAMES = {
	[12170]="wonder helm", [12171]="heavenly helm", [12180]="raging bull helm", [12181]="minotaur helm", [12182]="great helm", [12183]="veteran's helm",
	[12184]="skull helm", [12185]="liquid metal helm", [12186]="metal king helm", [12187]="rusty helmet", [12188]="hallowed helm", [12189]="blessed helm",
	[12191]="iron helmet", [12192]="Ragnar's helm", [12193]="Alefgard helm", [12194]="Erdrick's helmet", [12195]="Midenhall helm", [12197]="metal slime helm",
	[12198]="steel helmet", [12199]="gigasteel helmet", [12200]="feather headband", [12201]="circlet", [12202]="battler's band", [12204]="ravishing ribbon",
	[12205]="hairband", [12206]="crown of clarity", [12207]="steely sweatband", [12208]="silver tiara", [12209]="golden tiara", [12211]="gold circlet",
	[12212]="star circlet", [12290]="Aliahan headpiece", [12291]="spellward circlet", [12292]="Zenithian helm", [12295]="thinking cap", [12296]="scholar's circlet",
	[12400]="warrior's helm", [12401]="hocus hat", [12402]="hermetic hat", [12403]="musketeer hat", [12404]="cavalier hat", [12405]="Minerva's mitre",
	[12406]="canny cap", [12407]="hunter's hat", [12408]="ear cosy", [12409]="top hat", [12410]="bandana", [12411]="hardwood headwear",
	[12412]="sun crown", [12413]="Apollo's crown", [12414]="trailblazing bandana", [12415]="Mercury's bandana", [12416]="feathered cap", [12417]="magical hat",
	[12418]="mega-magical hat", [12419]="witch's hat", [12420]="unhappy hat", [12421]="happy hat", [12422]="spring breeze hat", [12423]="summer cloud hat",
	[12424]="autumn shower hat", [12425]="winter sky hat", [12426]="Kiryl's kamilavka", [12428]="Santa's hat", [12429]="holy hat", [12430]="Torneko's cap",
	[12431]="Yangus's titfer", [12432]="Erinn's headkerchief", [12433]="tip-top topper", [12434]="proper topper", [12436]="swashbuckler's bonnet", [12480]="mitre",
	[12491]="Trodain bandana", [12492]="Gothan turban", [12493]="Estard hood", [12494]="Alena's hat", [12495]="turban", [12496]="pointy hat",
	[12497]="slime crown", [12498]="leather hat", [12499]="wizard's hat", [12500]="thug's mug", [12501]="Trodeface", [12502]="pumpkin head",
	[12503]="skull cap", [12600]="tricky turban", [12700]="thief's turban", [12701]="disturbin' turban", [12702]="mail coif", [12780]="Moonbrooke hood",
	[12781]="Maribel's hood", [12785]="dragon warrior helm", [12790]="iron mask", [12791]="filigree mask", [12792]="platinum headgear", [12793]="mythril coif",
	[12794]="Hades' helm", [12795]="mythril helm", [12796]="fur hood", [12797]="slood", [12800]="bunny ears", [12801]="cat ears",
	[12802]="phantom mask", [12803]="stellar starflower", [12804]="Fleurette's floret", [12805]="halo", [12806]="Debora's damasks", [12807]="malleable mask",
	[12808]="papillon mask", [12809]="maid's mop", [12810]="silken veil", [12811]="supernatural specs", [12812]="sharp shades", [12813]="monarchic moustache",
	[12814]="x-ray specs", [12815]="silver specs", [12900]="Somnia hair", [12901]="Cannock helm", [12902]="Borya's bouffant", [12903]="Maya's mane",
	[12904]="Meena's mane", [12907]="Bianca's braid", [12908]="Nera's hair", [12909]="Carver's hair", [12910]="Milly's hair", [12911]="Ashlynn's hair",
	[12912]="Kiefer's hair", [12913]="Jess's tresses", [12914]="Templar's tresses", [12915]="Morrie's mullet", [12916]="brown afro", [12917]="red afro",
	[13000]="warrior's armour", [13001]="tussler's top", [13002]="flamenco shirt", [13003]="fur vest", [13004]="star's suit", [13005]="plain clothes",
	[13006]="training top", [13007]="celestial suit", [13009]="Swinedimples blazer", [13010]="tracksuit top", [13011]="garish garb", [13012]="cloak of evasion",
	[13013]="cloak of concealment", [13014]="gooey gear", [13015]="smart suit", [13016]="superstar's suit", [13017]="dragon top", [13018]="combat top",
	[13020]="twinkling tuxedo", [13021]="tropotoga", [13022]="stratotoga", [13023]="mesotoga", [13024]="exotoga", [13025]="Carver's vest",
	[13026]="Kiefer's clothes", [13027]="Yangus's billy", [13028]="GUSTO garb", [13031]="muscle belt", [13032]="best vest", [13033]="glombolero",
	[13034]="Aquila's armour", [13035]="white tuxedo", [13036]="Santa suit", [13037]="skeleton suit", [13038]="captain's coat", [13039]="white t-shirt",
	[13040]="jolly roger jumper", [13041]="shipmate's shirt", [13080]="Midenhall garb", [13095]="wayfarer's clothes", [13096]="Trodain togs", [13097]="Somnia clothes",
	[13098]="Estard clothes", [13099]="Zenithian clothes", [13100]="tactical vest", [13101]="leather armour", [13102]="scale armour", [13103]="chain mail",
	[13160]="mythical armour", [13161]="legendary armour", [13162]="dragon warrior armour", [13170]="sacrosanct armour", [13171]="veteran's armour", [13172]="mirror armour",
	[13173]="catoptric armour", [13174]="gigant armour", [13175]="liquid metal armour", [13176]="metal king armour", [13177]="rusty armour", [13178]="victorious armour",
	[13179]="glorious armour", [13180]="silver mail", [13181]="gold mail", [13182]="platinum mail", [13183]="heavy armour", [13184]="magic armour",
	[13185]="enchanted armour", [13186]="ethereal armour", [13187]="dragon mail", [13188]="spiked armour", [13189]="sacred armour", [13190]="metal slime armour",
	[13192]="iron armour", [13193]="Ragnar's armour", [13194]="Alefgard armour", [13195]="Erdrick's armour", [13196]="large-scale armour", [13197]="bronze armour",
	[13198]="full plate armour", [13199]="gigasteel armour", [13200]="holy mail", [13201]="fencing frock", [13202]="nomadic deel", [13203]="leather cape",
	[13204]="fur poncho", [13205]="velvet cape", [13206]="majestic mantle", [13207]="dark robe", [13208]="macabre mantle", [13209]="Pallium Regale",
	[13210]="cape of good karma", [13211]="Templar's togs", [13290]="Aliahan clothes", [13291]="Gothan robe", [13292]="divine dress", [13300]="ascetic robe",
	[13301]="rogue's robes", [13302]="roguess's robes", [13303]="fencing jacket", [13304]="sage's robe", [13305]="silk robe", [13306]="robe of serenity",
	[13307]="nightmare gown", [13308]="Celestria's gown", [13309]="Celestria's raiment", [13310]="dragon robe", [13311]="Xenlon robe", [13312]="angel's robe",
	[13313]="archangel's robe", [13314]="aeon's robe", [13315]="seraph's robe", [13316]="Kiryl's clothes", [13317]="Borya's robe", [13318]="Torneko's clothes",
	[13320]="Trode's robes", [13324]="robe of sweet dreams", [13325]="magical robes", [13326]="enchanted robes", [13327]="ethereal robes", [13328]="saintly robe",
	[13329]="flowing dress", [13390]="wizard's robe", [13391]="witch's robe", [13490]="surplice", [13491]="Cannock cloak", [13500]="strongsam",
	[13501]="priestess's pinafore", [13502]="dancer's dress", [13503]="maiden's mantle", [13504]="spangled dress", [13505]="dragon dress", [13506]="shimmering dress",
	[13507]="queen's robe", [13508]="empress's robe", [13509]="prince's pea coat", [13510]="king's coat", [13511]="emperor's attire", [13513]="Moonbrooke dress",
	[13514]="Meena's robe", [13515]="Nera's dress", [13516]="Milly's clothes", [13517]="Maribel's clothes", [13518]="Jessica's frock", [13519]="leather dress",
	[13520]="plain dress", [13521]="summer dress", [13522]="jaguarment", [13590]="princess's robe", [13600]="Fizzle-retardant blouse", [13601]="Femiscyran mail",
	[13602]="brawling byrnie", [13603]="holy femail", [13604]="tint-tastic tutu", [13605]="dancer's costume", [13606]="bunny suit", [13607]="technicolour tutu",
	[13608]="dangerous bikini top", [13609]="hot bikini top", [13610]="sizzling bikini top", [13612]="dangerous bustier", [13613]="silk bustier", [13614]="divine bustier",
	[13615]="Maya's outfit", [13616]="Bianca's clothes", [13617]="Ashlynn's clothes", [13618]="stellar suit", [13619]="Fleurette's frock", [13620]="maid outfit",
	[13621]="Debora's dress", [13622]="Erinn's outfit", [13623]="Patty's dirndl", [13624]="Sellma's frock", [13625]="wedding dress", [13626]="Santa's little helper suit",
	[13627]="combat costume", [13695]="Zenithian leotard", [13696]="Alena's dress", [13700]="Fizzle-retardant suit", [13701]="Fizzle-proof suit", [13790]="iron cuirass",
	[13791]="tortoise shell", [13793]="silver cuirass", [13794]="tortoiseshell armour", [15000]="warrior's gloves", [15001]="gorgeous gloves", [15002]="mental mittens",
	[15003]="cotton gloves", [15004]="linen gloves", [15005]="leather gloves", [15007]="riotous wristbands", [15008]="blessed bindings", [15009]="rubber gloves",
	[15010]="wayfarer's gloves", [15013]="mayoress's mittens", [15014]="marquess's mittens", [15015]="monarch's mittens", [15016]="veteran's gloves", [15017]="enchantress's gloves",
	[15018]="minister's mittens", [15019]="glommer's gloves", [15020]="guru's gloves", [15021]="gloomy gloves", [15022]="murky mittens", [15023]="matador's gloves",
	[15024]="apprentice's gloves", [15025]="master's gloves", [15026]="grandmaster's gloves", [15027]="godly gloves", [15028]="Zenithian gauntlet", [15029]="Gothan wristbands",
	[15030]="Maya's bracelets", [15031]="Meena's bracelets", [15032]="heavy handwear", [15033]="silver bracelets", [15034]="Bianca's bracelets", [15035]="Nera's bracelets",
	[15036]="Carver's bracers", [15037]="Milly's bracers", [15038]="Ashlynn's gloves", [15039]="ultramarine mittens", [15040]="blindin' bracers", [15041]="Angelo's gloves",
	[15042]="grandissimo gloves", [15043]="battler's bracers", [15045]="einhander", [15047]="crimson gauntlets", [15048]="lockpicker's mitts", [15091]="Kiefer's gloves",
	[15092]="Alefgard gloves", [15093]="Midenhall gloves", [15094]="Cannock gloves", [15095]="Aliahan gloves", [15096]="McRyan's mittens", [15097]="Alena's gloves",
	[15100]="fingerless gauntlets", [15101]="bruiser's bracers", [15102]="Femiscyran fingerwear", [15103]="metallic mitts", [15105]="light gauntlets", [15106]="archer's armguard",
	[15107]="sturdy gauntlets", [15108]="heavy gauntlets", [15109]="fingerless gloves", [15190]="Somnia gloves", [15200]="leather gauntlets", [15280]="ethereal gloves",
	[15281]="rusty gauntlets", [15282]="Vesta gauntlets", [15283]="Diana gauntlets", [15284]="Tempestes gauntlets", [15285]="Sol Invictus gauntlets", [15286]="dragon warrior gloves",
	[15291]="iron gauntlets", [15292]="Erdrick's gauntlets", [15293]="steel gauntlets", [15294]="gigasteel gauntlets", [15295]="metal slime gauntlets", [15296]="liquid metal slime gloves",
	[15297]="metal king slime gloves", [15298]="magic mittens", [15299]="enchanted gloves", [16093]="Somnia shorts", [16094]="boxer shorts", [16095]="leather kilt",
	[16100]="Femiscyran bottoms", [16103]="chainmail socks", [16104]="pop socks", [16191]="Zenithian leggings", [16200]="warrior's trousers", [16202]="nicker's knickers",
	[16203]="tussler's trousers", [16204]="wizard's trousers", [16205]="loud trousers", [16206]="battle britches", [16207]="swordsman's slacks", [16208]="red tights",
	[16209]="green tights", [16210]="steppe steppers", [16211]="blessed bottoms", [16212]="white tights", [16213]="cotton trousers", [16214]="training trousers",
	[16215]="celestial stockings", [16216]="boomer briefs", [16217]="wonder pants", [16218]="iron kneecaps", [16219]="steel kneecaps", [16220]="gigasteel kneecaps",
	[16221]="fancy pants", [16222]="transparent tights", [16223]="dragon trousers", [16224]="combat trousers", [16228]="tantric trousers", [16229]="sturdy slacks",
	[16230]="impregnable leggings", [16231]="invincible trousers", [16232]="immortal trousers", [16233]="eternity trousers", [16234]="infinity trousers", [16235]="Cannock trousers",
	[16236]="Kiryl's trousers", [16237]="Torneko's trousers", [16240]="Carver's shorts", [16241]="Milly's pants", [16243]="Kiefer's trousers", [16244]="cor blimey trousers",
	[16245]="PASSION tights", [16246]="stellar stockings", [16248]="Fleurette's chaussettes", [16251]="toughie trousers", [16252]="Templar's trousers", [16255]="tracky bottoms",
	[16256]="dragon warrior trousers", [16257]="Aquila's trousers", [16258]="Swinedimples slacks", [16259]="white tuxedo trousers", [16260]="Santa's slacks", [16261]="skeletal slacks",
	[16262]="pirate pantaloons", [16263]="blue jeans", [16283]="trinity tights", [16286]="Midenhall trousers", [16287]="Alefgard trousers", [16288]="Aliahan trousers",
	[16289]="Zenithian trousers", [16290]="Estard trousers", [16291]="Trodain trousers", [16300]="sorcerer's slacks", [16301]="slick slacks", [16302]="fishnet stockings",
	[16303]="dangerous midriff wrap", [16304]="hot bikini bottoms", [16305]="sizzling bikini bottoms", [16306]="Swinedimples skirt", [16307]="red skirt", [16308]="blue skirt",
	[16309]="kiltlet", [16310]="Maya's bottoms", [16311]="denim skirt", [16312]="blue knickers", [16313]="black knickers", [16316]="springtime skirt",
	[16317]="snazzy skirt", [16318]="magical skirt", [16319]="seabreeze skirt", [16390]="Alena's tights", [17091]="Gothan gumboots", [17092]="Somnia boots",
	[17093]="Estard shoes", [17094]="Zenithian boots", [17095]="Aliahan boots", [17096]="Trodainers", [17100]="warrior's boots", [17101]="frugal footwear",
	[17102]="bandit boots", [17103]="sneakers", [17104]="kung fu shoes", [17105]="wizard wellies", [17106]="acroboots", [17107]="wu shoes",
	[17108]="Femiscyran footwear", [17109]="cowboy boots", [17110]="hip boots", [17111]="safety shoes", [17112]="clever clogs", [17113]="shaman shoes",
	[17114]="agiliboots", [17115]="hiking boots", [17116]="bardic boots", [17117]="crimson boots", [17118]="leather boots", [17119]="wellington boots",
	[17120]="celestial shoes", [17140]="Erinn's boots", [17141]="Patty's pumps", [17142]="Aquila's boots", [17143]="white wing-tips", [17150]="Blahnolo Maniks",
	[17152]="chic chaussures", [17155]="thug boots", [17158]="Borya's boots", [17159]="spellspadrilles", [17160]="Ashlynn's shoes", [17163]="Kiefer's shoes",
	[17164]="Maribel's shoes", [17165]="Trode's treads", [17166]="bovver boots", [17167]="posh pumps", [17168]="Templar boots", [17169]="Casanova clogs",
	[17170]="pixie boots", [17171]="tricksie boots", [17172]="Moonbrooke shoes", [17173]="Kiryl's boots", [17176]="Bianca's boots", [17177]="Nera's boots",
	[17178]="Carver's shoes", [17179]="Milly's shoes", [17181]="brahman boots", [17182]="hero's boots", [17183]="basilic boots", [17184]="emperor's boots",
	[17185]="boots of beatitude", [17186]="safer shoes", [17187]="safest shoes", [17188]="depressing shoes", [17189]="elevating shoes", [17191]="valenki",
	[17192]="Alefgard boots", [17193]="Midenhall boots", [17194]="Cannock boots", [17195]="hobnail boots", [17196]="veteran's boots", [17197]="combat boots",
	[17198]="she-mage shoes", [17199]="blessed boots", [17300]="payback pumps", [17302]="saintly sollerets", [17303]="dragon warrior boots", [17391]="iron sabatons",
	[17392]="highland boots", [17394]="metal slime sollerets", [17395]="steel sabatons", [17396]="gigasteel sabatons", [17397]="liquid metal slime boots", [17398]="metal king slime boots",
	[17400]="siren sandals", [17401]="she-fu shoes", [17402]="sheepskin shoes", [17403]="starlet sandals", [17404]="leather shoes", [17405]="clogs",
	[17406]="sandals", [17407]="classy clogs", [17408]="high heels", [17409]="stiletto heels", [17410]="highness heels", [17411]="galvanised geta",
	[17412]="sorceress sandals", [17413]="high-class heels", [17414]="sensible sandals", [17415]="sagacious sandals", [17416]="sapient sandals", [17417]="sentient sandals",
	[17419]="Torneko's sandals", [17420]="Sattriya sandals", [17421]="Samhita sandals", [18000]="strength ring", [18001]="tough guy tattoo", [18002]="raging ruby",
	[18003]="mighty armlet", [18004]="gold bracer", [18005]="slime earrings", [18006]="dragon scale", [18007]="gold ring", [18008]="ruby of protection",
	[18009]="bunny tail", [18010]="pink pearl", [18011]="bow tie", [18012]="utility belt", [18013]="agility ring", [18014]="meteorite bracer",
	[18015]="sorcerer's ring", [18016]="gold rosary", [18017]="rosary", [18018]="sorcerer's stone", [18019]="brainy bracer", [18020]="life bracer",
	[18021]="spirit bracer", [18022]="monarchic mark", [18023]="prayer ring", [18024]="holy talisman", [18025]="sober ring", [18026]="contra band",
	[18027]="full moon ring", [18028]="rousing ring", [18029]="ring of clarity", [18030]="catholicon ring", [18031]="terrible tattoo", [18032]="skull ring",
	[18033]="elfin charm", [18034]="life ring", [18035]="Goddess ring", [18038]="reckless necklace", [18039]="lucky pendant", [18040]="Venus' tear",
	[18043]="soldier's medal", [18044]="lifesaving medal", [18045]="mager achievement", [18046]="Mercury prize", [18047]="honour among thieves", [18048]="wear-with-all award",
	[18049]="critical acclaim", [18050]="order of chivalry", [18051]="combat action medal", [18052]="medal of freedom", [18053]="legion of merit", [18054]="Noscar",
	[18055]="wedding ring", [19050]="paring knife", [19051]="bronze knife", [19052]="divine dagger", [19053]="poison moth knife", [19054]="batterfly knife",
	[19055]="dread dagger", [19057]="poison needle", [19058]="assassin's dagger", [19059]="icicle dirk", [19060]="Fenrir fang", [19061]="deadly nightblade",
	[19062]="sword breaker", [19063]="soul breaker", [19064]="falcon knife earring", [19065]="gladius", [19066]="flame tang", [19067]="pruning knife",
	[19068]="deft dagger", [19069]="darting dagger", [19070]="dashing dagger", [19071]="dynamo dagger", [19150]="oaken club", [19151]="ace of clubs",
	[19152]="sledgehammer", [19153]="war hammer", [19154]="Uber war hammer", [19155]="giant wrench", [19156]="terra tamper", [19157]="terra firmer",
	[19158]="terra hammer", [19159]="marauder's maul", [19160]="Hela's hammer", [19161]="giant's hammer", [19162]="titan's hammer", [19163]="megaton hammer",
	[19164]="warlord's hammer", [19165]="groundbreaker", [19166]="earthsplitter", [19167]="moonmasher", [19168]="starsmasher", [20000]="warrior's sword",
	[20001]="bandit blade", [20002]="Valkyrie sword", [20003]="rapier", [20004]="copper sword", [20005]="soldier's sword", [20006]="iron broadsword",
	[20007]="steel broadsword", [20008]="gigasteel broadsword", [20009]="Fizzle foil", [20010]="cautery sword", [20011]="aurora blade", [20012]="platinum sword",
	[20013]="dragonsbane", [20014]="dragon slayer", [20015]="falcon blade", [20016]="Uber falcon blade", [20017]="miracle sword", [20018]="Uber miracle sword",
	[20019]="fire blade", [20020]="inferno blade", [20021]="metal slime sword", [20022]="liquid metal sword", [20023]="metal king sword", [20024]="rusty sword",
	[20025]="Erdrick's sword", [20026]="stardust sword", [20027]="nebula sword", [20028]="supernova sword", [20029]="hypernova sword", [20100]="feather fan",
	[20101]="iron fan", [20102]="steel fan", [20103]="gigasteel fan", [20104]="war fan", [20105]="foehn fan", [20106]="gale force fan",
	[20107]="tortoiseshell fan", [20108]="Black Tortoise fan", [20109]="feline fan", [20110]="White Tiger fan", [20111]="fowl fan", [20112]="Vermillion Bird fan",
	[20113]="cobra fan", [20114]="Azure Dragon fan", [20115]="stellar fan", [20116]="lunar fan", [20117]="solar fan", [20118]="friendly fan",
	[20119]="attribeauty", [20120]="critical fan", [20121]="overcritical fan", [20122]="hypercritical fan", [20123]="dire critical fan", [20124]="white bouquet",
	[20200]="battle-axe", [20201]="pro's axe", [20202]="steel axe", [20203]="gigasteel axe", [20204]="golden axe", [20205]="moon axe",
	[20206]="full moon axe", [20207]="kaiser axe", [20208]="headsman's axe", [20209]="executioner's axe", [20210]="ice axe", [20211]="avalanche axe",
	[20212]="heavy hatchet", [20213]="bad axe", [20214]="maxi axe", [20215]="climaxe", [20216]="galaxy axe", [20291]="king axe",
	[20293]="iron axe", [20300]="leather whip", [20301]="thorn whip", [20302]="battle whip", [20303]="snakeskin whip", [20304]="serpentine whip",
	[20305]="sidewinder", [20306]="chain whip", [20307]="iron whip", [20308]="spiked steel whip", [20309]="gigaspike whip", [20310]="dragontail whip",
	[20311]="demon whip", [20312]="archdemon whip", [20313]="scourge whip", [20314]="queen's whip", [20315]="empress's whip", [20316]="Goddess whip",
	[20317]="wizardly whip", [20318]="Gringham whip", [20319]="mega Gringham whip", [20320]="giga Gringham whip", [20321]="Uber Gringham whip", [20400]="hieroglyph staff",
	[20401]="sage's staff", [20402]="brouhaha boomstick", [20403]="oak staff", [20404]="staff of sentencing", [20405]="staff of divine wrath", [20406]="Stolos' staff",
	[20407]="lightning conductor", [20408]="watermaul wand", [20409]="tsunami staff", [20410]="rune staff", [20411]="mega-magical mace", [20412]="Sceptre of Gitt",
	[20413]="savant's staff", [20414]="wyrmwand", [20415]="bright staff", [20416]="shining staff", [20417]="brilliant staff", [20418]="aurora staff",
	[20419]="faerie staff", [20493]="magical mace", [20494]="wizard's staff", [20495]="lightning staff", [20496]="magma staff", [20500]="bamboo lance",
	[20501]="celestial spear", [20502]="partisan", [20503]="iron lance", [20504]="steel lance", [20505]="gigasteel lance", [20506]="long spear",
	[20507]="holy lance", [20508]="battle fork", [20509]="trident", [20510]="Gracos's trident", [20511]="sandstorm spear", [20512]="halberd",
	[20513]="lightning lance", [20514]="storm spear", [20515]="demon spear", [20516]="hero spear", [20517]="metal slime spear", [20518]="liquid metal spear",
	[20519]="metal king spear", [20520]="poker", [20521]="stud poker", [20522]="split-pot poker", [20523]="red-hot poker", [20600]="laundry pole",
	[20601]="carrying pole", [20602]="oaken pole", [20603]="iron bar", [20604]="steel bar", [20605]="gigasteel bar", [20606]="pillar of strength",
	[20607]="sleepy stick", [20608]="slumber stick", [20609]="driller pillar", [20610]="killer pillar", [20611]="mistick", [20612]="optimistick",
	[20613]="ballistick", [20614]="sadistick", [20615]="dragon rod", [20616]="Xenlon rod", [20617]="orichalcudgel", [20618]="knockout rod",
	[20619]="senseless stick", [20620]="catatonic cosh", [20621]="coma cudgel", [20700]="boomerang", [20701]="reinforced boomerang", [20702]="edged boomerang",
	[20703]="cutting-edge boomerang", [20704]="crucerang", [20705]="razor-wing boomerang", [20706]="razer-wing boomerang", [20707]="erazor-wing boomerang", [20708]="swallowtail",
	[20709]="eaglewing", [20710]="gusterang", [20711]="blusterang", [20712]="flametang boomerang", [20713]="banefire boomerang", [20714]="pentarang",
	[20715]="hexarang", [20716]="meteorang", [20717]="asterang", [20718]="stellarang", [20719]="galaxarang", [20800]="stone claws",
	[20801]="iron claws", [20802]="steel claws", [20803]="gigasteel claws", [20804]="sacred claws", [20805]="razor claws", [20806]="crow's claws",
	[20807]="kestrel claws", [20808]="kite claws", [20809]="handrills", [20810]="hammer handrills", [20811]="dragon claws", [20812]="fire claws",
	[20813]="combusticlaws", [20814]="cobra claws", [20815]="king cobra claws", [20816]="beast claws", [20817]="beastmaster claws", [20818]="orichalcum claws",
	[20819]="Dragonlord claws", [20820]="Dragovian claws", [20821]="Dragovian lord claws", [20822]="Xenlon claws", [20900]="potshot bow", [20901]="short bow",
	[20902]="longbow", [20903]="hunter's bow", [20904]="Fuddle bow", [20905]="Cheiron's bow", [20906]="hotshot bow", [20907]="blowy bow",
	[20908]="billowing bow", [20909]="blustery bow", [20910]="great bow", [20911]="purblind bow", [20912]="blinding bow", [20913]="oh-no bow",
	[20914]="Odin's bow", [20915]="angel's bow", [20916]="archangel's bow", [20917]="aeon's bow", [20918]="seraph's bow", [21000]="warrior's shield",
	[21001]="shell shield", [21002]="kitty shield", [21003]="catty shield", [21004]="light shield", [21005]="platinum shield", [21006]="tempest shield",
	[21007]="saintess shield", [21008]="Goddess shield", [21009]="rusty shield", [21010]="brain drainer", [21011]="psyche swiper", [21012]="devilry drinker",
	[21013]="soul sucker", [21014]="slime shield", [21091]="bronze shield", [21092]="iron shield", [21093]="steel shield", [21095]="gigasteel shield",
	[21190]="metal slime shield", [21191]="Erdrick's shield", [21192]="scale shield", [21193]="liquid metal shield", [21194]="metal king shield", [21200]="white knight's shield",
	[21280]="enchanted shield", [21281]="ethereal shield", [21282]="empowered shield", [21290]="magic shield", [21291]="leather shield", [21292]="power shield",
	[21294]="silver shield", [21295]="white shield", [21296]="pot lid", [21297]="silver platter", [21298]="gold platter", [21299]="platinum platter",
	[21390]="flame shield", [21391]="dragon shield", [21392]="boss shield", [21393]="ruinous shield", [21394]="ogre shield", [21395]="ice shield",
	[21396]="dark shield", [21397]="big boss shield", [22000]="medicinal herb", [22001]="strong medicine", [22002]="special medicine", [22003]="superior medicine",
	[22004]="antidotal herb", [22005]="strong antidote", [22006]="special antidote", [22007]="moonwort bulb", [22008]="softwort", [22009]="lunaria",
	[22010]="angel bell", [22011]="panacea", [22012]="perfect panacea", [22013]="Yggdrasil leaf", [22014]="Yggdrasil dew", [22015]="magic water",
	[22016]="sage's elixir", [22017]="elfin elixir", [22018]="holy water", [22019]="chimaera wing", [22020]="mystifying mixture", [22021]="coagulant",
	[22022]="tangleweb", [22023]="sleeping hibiscus", [22024]="wakerobin", [22025]="party popper", [22026]="festive feast", [22027]="block o' choc",
	[22028]="choice chocolate", [22029]="basic biscuits", [22030]="posh biscuits", [22031]="Christmas cake", [22032]="birthday cake", [22033]="rockbomb shard",
	[22034]="watcher's wings", [22035]="sage's stone", [22036]="Gleeban groat", [22037]="Gleeban guinea", [22038]="Gleeban gold piece", [22039]="mini medal",
	[22041]="pretty betsy", [22045]="seed of life", [22046]="seed of magic", [22047]="seed of strength", [22048]="seed of deftness", [22049]="seed of agility",
	[22050]="seed of defence", [22051]="seed of sorcery", [22052]="seed of therapeusis", [22053]="seed of skill", [22070]="iron nails", [22071]="iron ore",
	[22072]="platinum ore", [22073]="mythril ore", [22074]="densinium", [22075]="gold bar", [22076]="orichalcum", [22077]="Hephaestus' flame",
	[22078]="cowpat", [22079]="horse manure", [22080]="saint's ashes", [22081]="enchanted stone", [22082]="ethereal stone", [22083]="wing of bat",
	[22084]="astral plume", [22085]="magic beast hide", [22086]="magic beast horn", [22087]="slimedrop", [22088]="butterfly wing", [22089]="kitty litter",
	[22090]="glass frit", [22091]="belle cap", [22092]="fisticup", [22093]="lava lump", [22094]="fresh water", [22095]="flurry feather",
	[22096]="royal soil", [22097]="ice crystal", [22098]="thunderball", [22099]="evencloth", [22100]="brighten rock", [22101]="tortoiseshell",
	[22102]="toad oil", [22103]="lambswool", [22104]="snakeskin", [22105]="manky mud", [22106]="corundum", [22107]="reset stone",
	[22108]="celestial skein", [22109]="sainted soma", [22110]="lucida shard", [22111]="agate of evolution", [22112]="resurrock", [22113]="mirrorstone",
	[22114]="sunstone", [22115]="flintstone", [22116]="malicite", [22117]="slipweed", [22118]="thinkincense", [22119]="narspicious",
	[22120]="seashell", [22121]="crimson coral", [22122]="emerald moss", [22123]="finessence", [22124]="aggressence", [22125]="MIMIC STONE",
	[22126]="BLARNEY STONE", [22141]="nectar", [22142]="birdsong nectar", [22143]="grubby bandage", [22144]="technicolour dreamcloth", [22256]="Sterling's whistle",
	[22257]="Evac-u-bell", [22258]="chronocrystal", [22259]="red orb", [22260]="blue orb", [22261]="yellow orb", [22262]="green orb",
	[22263]="purple orb", [22264]="silver orb", [22265]="\"Swordcraft in Summary\"", [22266]="\"Clear Spear Theory\"", [22267]="\"Knifing Know-How\"", [22268]="\"Wands and Beyond\"",
	[22269]="\"Working with Whips\"", [22270]="\"Staff Studies\"", [22271]="\"The Core of the Claw\"", [22272]="\"Further Fanmanship\"", [22273]="\"Advanced Axecraft\"", [22274]="\"Hardcore Hammering\"",
	[22275]="\"The Boomerang Bible\"", [22276]="\"Archery for the Adept\"", [22277]="\"Fearsome Fisticuffing\"", [22278]="\"Secrets of the Shield\"", [22279]="\"Warrior's Workbook\"", [22280]="\"Priest's Primer\"",
	[22281]="\"Mage's Manual\"", [22282]="\"Martial Artist's Manual\"", [22283]="\"Thief's Theory\"", [22284]="\"Minstrel's Manual\"", [22285]="\"Gladiator's Guide\"", [22286]="\"Paladin's Primer\"",
	[22287]="\"Armamentalist's Album\"", [22288]="\"Ranger's Revelations\"", [22289]="\"Sage's Scripture\"", [22290]="\"Luminary's Lore\"",
}
-- What each item is, from the game's own descriptions (data/prm/itemexpl.gp2), by item id.
ITEM_DESC = {
	[12170]="A holy helm that holds off confusion<,> illusion and poison.", [12171]="A godly guard against confusion<,> illusion<,> poison and death.", [12180]="Horned headgear for the wild at heart.", [12181]="Hardcore horned headgear for the real wild card.",
	[12182]="A hat made of a magical metal that<1>s stouter than steel.", [12183]="A skull-saver sported by bygone battlers.", [12184]="A blood-curdling cap for the cranium that curses the curious.", [12185]="Priceless protection packed with the power of liquid metal slimes.",
	[12186]="High-class headgear in which sits the soul of a metal king slime.", [12187]="A poorly preserved headpiece that precious little is known about.", [12188]="A helm offering holy protection against confusion and illusion.", [12189]="A holy helm hardy against confusion<,> illusion and poison.",
	[12191]="A humble hat made of iron.", [12192]="Plucky poll protection made use of by McRyan.", [12193]="A helmet habitually worn by a hero of Alefgard.", [12194]="A historic helm that harbours the might of a legendary hero.",
	[12195]="A helmet undeniably hailing from His Majesty of Midenhall.", [12197]="A handy helmet that harbours the hardiness of metal slimes.", [12198]="A hardy hat made of steel.", [12199]="A handsome hat made of hard gigasteel.",
	[12200]="A plumed piece of kit most often worn by minstrels.", [12201]="An accessory made to make foreheads more fancy.", [12202]="Guarding garb that bedecks the brow of many a gladiator.", [12204]="Pretty paraphernalia that<1>s part of every luminary<1>s allure.",
	[12205]="An appealing accessory worn on the head.", [12206]="A headpiece once worn by a whilom sage.", [12207]="A headband for martial artists strengthened with strands of steel.", [12208]="A lavishly crafted adornment for ladies<1> locks.",
	[12209]="Gorgeous golden headgear worn by women.", [12211]="An elegant accessory made from an expensive metal.", [12212]="A confusion-confounding accoutrement that sparkles with starlight.", [12290]="A gleaming garland given a great popularity boost by a legendary hero.",
	[12291]="A holy headpiece that hinders the effects of harmful spells.", [12292]="A hip helmet that a Zenithian hero would happily have on.", [12295]="A hat that heightens its wearer<1>s magical might.", [12296]="High-brow headgear that heavily heightens its wearer<1>s magical might.",
	[12400]="A sturdy protective skin for the skull mostly worn by warriors.", [12401]="An enigmatic extra of which enchanters are often enamoured.", [12402]="Holy headwear that all but halts the effects of death magic.", [12403]="A posh piece of plumed headgear put on by armamentalists.",
	[12404]="A high-class hat aimed squarely at extravagant armamentalists.", [12405]="A certain symbol of the supreme savvy of a sage.", [12406]="A nice piece of nogginwear that shows how savvy a sage is.", [12407]="Red-blooded rigging worn by rangers on the hunt.",
	[12408]="A fluffy trademark of the really committed ranger.", [12409]="The telltale trappings of a luminary.", [12410]="A bog-standard band to wrap around the bonce.", [12411]="A humdrum headpiece made from a hollowed out stump.",
	[12412]="A classy coronet that beats bouts of sleep and confusion.", [12413]="A cosmic coronet that banishes sleep and confusion.", [12414]="An understated skull wrap that subtly shines.", [12415]="Enchanted attire for the head that enhances its wearer<1>s agility.",
	[12416]="A feathery hat that<1>s the height of fashion.", [12417]="A hat that heightens its wearer<1>s magical might.", [12418]="A mysterious hat that meets the requirements of magic users.", [12419]="A hat sported by a sorceress of centuries past.",
	[12420]="A perplexingly pitiful piece of headgear.", [12421]="A curious cap that accumulates MP as its wearer wanders about.", [12422]="An odd ornament for the head that obstructs Dazzle magic.", [12423]="An odd ornament for the head that obstructs death magic.",
	[12424]="An odd ornament for the head that obstructs confusion.", [12425]="An odd ornament for the head that obstructs sleep-inducing magic.", [12426]="A tall bonce embellishment that belonged to Bishop Kiryl.", [12428]="The bright red hat that Santa Claus adores.",
	[12429]="Holy headwear that hinders the effects of death magic.", [12430]="A small-scale skullcap signed inside by Torneko Taloon.", [12431]="A spiky skullcap scented with the sweet smell of Yangus<1>s sweat.", [12432]="The basic bandana Erinn wears to keep her hair under control.",
	[12433]="A bright white hat that fulfils the requirements of formal dress.", [12434]="A classy black hat that fulfils the requirements of formal dress.", [12436]="The piratical hat worn by well-known seafarers the world over.", [12480]="A holy hat that perched on the head of a priest from the past.",
	[12491]="A cloth head-covering worn by a warrior of Trodain.", [12492]="A no-frills fabric headpiece loved by the long-lost king of Gotha.", [12493]="A favourite of fishermen that<1>s particularly popular in Estard.", [12494]="A triangular topper modelled on that of a tough tsarevna.",
	[12495]="A lengthy cloth wrap that keeps the conk cosy and safe.", [12496]="A tiny topper with a tapered tip.", [12497]="A crown worn by a king slime.", [12498]="A highly ordinary headpiece of hardened hide.",
	[12499]="A hat once worn by a whilom wizard.", [12500]="A horny head covering that thugs thrive in.", [12501]="A fancy-dress facemask featuring King Trode<1>s famous phiz.", [12502]="Want to look just like a jack o<1> lantern? Well<,> look no further!",
	[12503]="A super-realistic skull mask that will scare everyone silly!", [12600]="A remarkable wrap that<1>s made for mages.", [12700]="A length of fabric that thieves like to loop around their heads.", [12701]="A shadow-shrouded turban thought highly of by thieves.",
	[12702]="A heavy hood made from interlaced iron loops.", [12780]="A classy cowl popularised by a princess of Moonbrooke.", [12781]="A cute cowl carrying Maribel<1>s bona fide signature.", [12785]="A gift given by Greygnarl as a token of friendship.",
	[12790]="A complete metal covering for the cranium.", [12791]="Protection for the whole head prettified with precious metal.", [12792]="A pretty piece of protection for the head made from platinum.", [12793]="A hardy hood made from interlaced loops of the mighty metal mythril.",
	[12794]="A horned hat with a fiendish face that begets misfortune.", [12795]="An eye-catching cap made from the mighty metal mythril.", [12796]="A snug skin hood that softens the shock of shivery climes.", [12797]="A cute cover for the head with a slimy slant.",
	[12800]="A rabbity requirement for the bona fide bunny girl.", [12801]="An eared headband that makes a full-on feline fashion statement.", [12802]="A magical mask that musters aplomb and agility in its master.", [12803]="A flowery frill for furnishing the hair in Stella<1>s style.",
	[12804]="A black bloom to embellish the hair in Fleurette<1>s fancy style.", [12805]="A replica of a radiant ring that reveals a real Celestrian.", [12806]="Debora Briscoletti<1>s beloved hair embellishment.", [12807]="A flamboyant facemask that protects against paralysis attacks.",
	[12808]="A fantastic facemask that fends off paralysis attacks.", [12809]="A hairband that no maid could manage without.", [12810]="The piece that takes pride of place atop the bridal mop.", [12811]="Enchanted eyewear that enhances magical might a bit.",
	[12812]="Radical wrap-arounds worn by self-proclaimed kings of cool.", [12813]="Stick this on and you<1>ll seem like some kind of revered royal...probably.", [12814]="Enchanted eyewear that enhances magical mending a bit.", [12815]="Geeky glasses that give off an air of intelligent appeal.",
	[12900]="A handsome hairdo that harks back to that of the Prince of Somnia.", [12901]="Avant-garde goggled nogginwear perfect for the Prince of Cannock.", [12902]="A silvery shock resembling that of the sorcerer Borya.", [12903]="A hairdo that harks back to that of the dazzling dancer Maya.",
	[12904]="Long<,> lavish hairdo modelled on that of Meena the mystic.", [12907]="An unpretentious plait like that of the boyish yet beautiful Bianca.", [12908]="Beautiful<,> long blue hair like that of Nera Briscoletti.", [12909]="A manly Mohican mop in Carver<1>s style.",
	[12910]="Long blond locks like those worn by Milly.", [12911]="Ashlynn<1>s tufts tied up at the top.", [12912]="Prince Kiefer<1>s raucous<,> roguish hairdo.", [12913]="A twin ponytail that Jessica touts as being terrific for travelling.",
	[12914]="Angelo<1>s painstakingly preened handsome haircut.", [12915]="A barber-baffling head of hair modelled in a Morrie-esque style.", [12916]="The biggest style a brunette can bestow upon their bonce.", [12917]="The raddest style a redhead can bestow upon their bonce.",
	[13000]="A snazzy suit of armour that would suit a snooty soldier.", [13001]="An outfit for male martial artists to wear in real-life combat.", [13002]="Rose-coloured regalia that<1>s right on for male performers.", [13003]="Body-hugging boyswear that fends off fire- and ice-based attacks.",
	[13004]="A suit for celebrities who have a need to be noticed.", [13005]="A bog-standard bit of kit made of common cloth.", [13006]="A loose garment made for ease of movement when working out.", [13007]="Astral attire made from incredible ingredients.",
	[13009]="The uniform of an acclaimed academy.", [13010]="A loose garment made for tougher training sessions.", [13011]="Ta-daa! Glitzy<,> some might say gaudy<,> garb for stars of the stage.", [13012]="Uncommon clothing that makes evading enemy attacks easier.",
	[13013]="Enchanted attire that makes evading enemy attacks easier.", [13014]="Wobbly wear oozing with fancy-dress flair for an amazing translimation.", [13015]="A super-smart and stylish suit for the most fastidious of fops.", [13016]="A sparkling suit for an illustrious luminary.",
	[13017]="Martial artist<1>s attire that impedes attacks of fire and ice.", [13018]="A piece of clothing worn by pre-modern male martial artists.", [13020]="A supernatural suit that sporadically reflects spells.", [13021]="A reassuring wrap that repels fire<,> ice<,> poison<,> sleep and paralysis.",
	[13022]="A resistant wrap that repels fire<,> ice<,> poison<,> sleep and paralysis.", [13023]="A radical wrap that repels fire<,> ice<,> poison<,> sleep and paralysis.", [13024]="The perfect protection against fire<,> ice<,> poison<,> sleep and paralysis.", [13025]="A vest of Carver<1>s that could easily be mistaken for a ratty rag.",
	[13026]="A scarlet suit once worn by Prince Kiefer.", [13027]="A furry waistcoat that once failed to fully contain Yangus<1>s chest.", [13028]="One of Morrie<1>s special suits of carefully clashing colours.", [13031]="A belt for the bare skin that bolsters the beauty of brawn.",
	[13032]="A fetching and fashionable vest.", [13033]="Curious clothing that absorbs the power of magic cast on it.", [13034]="Would wearing this make you feel like some kind of superior Celestrian?", [13035]="What the groom wears at a slightly snazzy white wedding.",
	[13036]="Jolly old Father Christmas<1>s inimitable outfit. Ho ho ho!", [13037]="The spooky<,> skeletal top half of a bone-themed ensemble.", [13038]="A coat cut for a cutlass-wielding captain of considerable renown.", [13039]="A plain<,> white t-shirt.",
	[13040]="A scary top sporting a skull-and-crossbones design.", [13041]="A stripy shirt for seafaring souls.", [13080]="An outfit ostensibly worn by the Prince of Midenhall.", [13095]="Hardy hempen togs treasured by travellers.",
	[13096]="The type of suit a certain Trodain trooper might be tricked out in.", [13097]="A simple suit sported by the Prince of Somnia.", [13098]="Commonplace clothing that can be purchased in Estard.", [13099]="An unadorned outfit worn by a hero of Zenithia.",
	[13100]="Combat clobber for high-grade male gladiators.", [13101]="Fully frill-free armour of firm<,> tanned leather.", [13102]="A suit of armour with a scaly skin.", [13103]="A supple suit made from little loops of wire.",
	[13160]="Impermeable armour that mends HP and MP merely by moving about.", [13161]="Unparalleled protection that mends HP and MP merely by moving about.", [13162]="Armour given by Greygnarl as a token of friendship.", [13170]="A splendid suit that helps heal its wearer<1>s wounds in battle.",
	[13171]="Ancient armour said to harbour the soul of a bygone battler.", [13172]="Enchanted armour that sometimes sends spells back to their source.", [13173]="A resplendent suit that sometimes sends spells back to their source.", [13174]="Heavy armour<,> strong against fire-<,> ice- and lightning-based attacks.",
	[13175]="Armour with a liquid metal slime emblem that staves off spells.", [13176]="Armour with a metal king slime emblem that staves off spells.", [13177]="A spoilt<,> sorrowful suit of armour of obscure origin.", [13178]="Mystical mail that mends HP and MP merely by moving about.",
	[13179]="Acclaimed armour that mends HP and MP merely by moving about.", [13180]="An argent suit of armour that deflects a dash of magic damage.", [13181]="Protective golden garb that deflects a dash of magic damage.", [13182]="Precious protection that can deflect a dash of magic damage.",
	[13183]="A sturdy suit that staves off some fire- and ice- based strife.", [13184]="A strange suit of armour that staves off spells.", [13185]="A saintly suit of armour that staves off spells.", [13186]="A stupendous suit of armour that staves off spells.",
	[13187]="A scaly suit that deflects fire- and ice-based damage.", [13188]="Artful armour that reflects damage right back at its source.", [13189]="Enchanted armour that helps heal its wearer<1>s wounds in battle.", [13190]="Armour with a metal slime emblem that staves off spells.",
	[13192]="Metal armour that covers the upper quarters.", [13193]="A replica of Ragnar McRyan<1>s royal guard<1>s armour.", [13194]="Mail made to mimic that worn by a hero of Alefgard.", [13195]="Archetypal armour once worn by a heralded hero.",
	[13196]="Armour constructed with a covering of carefully selected scales.", [13197]="Armour made of alloyed metal plates.", [13198]="Steel armour that covers the upper quarters.", [13199]="A very hard version of full plate armour.",
	[13200]="Protection for male paladins that guards against ungodly powers.", [13201]="Female armamentalist<1>s attire that impedes the impact of magic attacks.", [13202]="A kilt revered by rangers for possessing the power of the earth.", [13203]="A toasty<,> tanned-leather type of attire.",
	[13204]="A sturdy skin that staves off fire and ice attacks.", [13205]="A classy cloak that improves one<1>s appearance.", [13206]="A regal wrap that enhances the elegance of any outfit eightfold.", [13207]="A gloomy-looking gown that sends enemy attacks astray.",
	[13208]="Dingy drapery that makes dodging enemy attacks a doddle.", [13209]="A gown that grants only real royalty the right to wear it.", [13210]="A male sage<1>s surplice that fights Fizzle and MP draining.", [13211]="Audacious red attire readily donned by the Templar Angelo.",
	[13290]="A supple suit supposedly sported by a legendary hero.", [13291]="A frugal gown that once graced the shoulders of the King of Gotha.", [13292]="A lady sage<1>s surplice that fights Fizzle and MP draining.", [13300]="A virtuous vestment for male priests that stops MP being stolen.",
	[13301]="Apparel apparently worn by principled male pilferers.", [13302]="Apparel apparently worn by principled female pilferers.", [13303]="Male armamentalist<1>s attire that impedes the impact of magic attacks.", [13304]="A gorgeous gown that guards against magic damage.",
	[13305]="A quality cape spun from silk yarn.", [13306]="Stops some attacks that would otherwise send the wearer to sleep.", [13307]="A deadly dressing-gown that dulls defence against many disorders.", [13308]="A radiant robe that wards off sleep and death and heals wounds.",
	[13309]="A downy gown that wards off sleep and death and heals wounds.", [13310]="A garment possessed by a powerful dragon that muffles magical attacks.", [13311]="A garment possessed by a dragon deity that muffles magical attacks.", [13312]="Curious clothing that fends off fatal spells.",
	[13313]="An unreal robe that fends off fatal spells.", [13314]="A righteous robe that fends off fatal spells.", [13315]="An unrivalled robe that fends off fatal spells.", [13316]="Clobber that once clad Bishop Kiryl.",
	[13317]="A cloak that once covered the shoulders of the sorcerer Borya.", [13318]="A stripy suit made for the merchant Taloon.", [13320]="An unadorned outfit ostensibly owned by King Trode of Trodain.", [13324]="A gown that guards against attacks that send victims to sleep.",
	[13325]="A magical vestment that spoils the effects of spells.", [13326]="A sound vestment that staunchly stands up to spells.", [13327]="A protected vestment that<1>s particularly powerful against magic.", [13328]="A godly gown that defends against the draining of magic.",
	[13329]="A consecrated costume that curbs fire- and ice-based damage.", [13390]="A Fizzle-fizzling frock that harbours the soul of an ancient sorceror.", [13391]="A Fizzle-fizzling frock that harbours the soul of an ancient sorceress.", [13490]="A past priest<1>s vital vestment used to evade magic draining.",
	[13491]="A comfortable cape worn by the Prince of Cannock.", [13500]="An unrestrictive outfit that<1>s much-loved by female martial artists.", [13501]="A virtuous vestment for female priests that stops MP being stolen.", [13502]="A gorgeous garment that<1>s great for girls on the stage.",
	[13503]="A mighty magical cloak favoured by erudite females", [13504]="A graceful gown for the more mature lady.", [13505]="Female martial artist<1>s attire that fends off fire and ice attacks.", [13506]="A nebulous number that<1>s not unknown to reflect spells.",
	[13507]="Magic-resistant regalia that would complement a queen.", [13508]="Magic-resistant regalia that exudes an empress<1>s elegance.", [13509]="Magic-resistant regalia that would be perfect for a prince.", [13510]="Magic-resistant regalia that would complement a king.",
	[13511]="Magic-resistant regalia that exudes an emperor<1>s exaltedness.", [13513]="A plain piece of clothing worn by the Princess of Moonbrooke.", [13514]="An uncomplicated cloak worn by Meena the mystic.", [13515]="A pricey piece of clothing once worn by Nera Briscoletti.",
	[13516]="Ribbon-ridden raiment made famous by the mighty Milly.", [13517]="A one-piece that was worn by Maribel.", [13518]="A delightful d<'e>collet<'e> dress donned by Jessica.", [13519]="A surprisingly stylish dress made of hard-wearing animal hide.",
	[13520]="A nice little number that brings to mind the green of young grass.", [13521]="A fancy frock that<1>s white<,> light and quite cool.", [13522]="A jazzy dress made from a jaguar<1>s hide.", [13590]="Magic-resistant regalia that would be perfect for a princess.",
	[13600]="A gob-smacking garment for female mages that fends off Fizzle.", [13601]="A flexible defensive garment for female fighters.", [13602]="Combat clobber for high-grade female gladiators.", [13603]="Protection for female paladins that guards against ungodly powers.",
	[13604]="A frilly<,> floating frock for the furtherance of fans<1> fantasies.", [13605]="Attractive attire donned by dancers.", [13606]="The sort of glamorous get-up bunny girls gad about in.", [13607]="A gasp-worthy gown for golden girls.",
	[13608]="Swimwear that<1>s somewhat unsafe to set eyes on.", [13609]="Waterwear that works well against fire and lightning attacks.", [13610]="Bold bathing gear that bravely beats back fire and lightning attacks.", [13612]="A barely believable bodice that you<1>d be brave to look at.",
	[13613]="A superior and oh-so-soft bodice made of silk.", [13614]="A beautiful bodice that makes sidestepping enemy strikes a cinch.", [13615]="A racy raiment donned by the dancer Maya.", [13616]="Get-up-and-go garb worn by Bianca Whitaker.",
	[13617]="A dress donned by Ashlynn<,> apparently.", [13618]="A fashionable fit for faerlie flamboyant females.", [13619]="A dazzling dress of Fleurette<1>s from a famous label.", [13620]="Aproned attire made for maids.",
	[13621]="A gaudy garment dearly beloved by Debora Briscoletti.", [13622]="Erinn<1>s much-beloved inn-tending outfit.", [13623]="A dress built with buxom lady bartenders in mind.", [13624]="A voluminous dress<,> perfect for hiding espionage equipment.",
	[13625]="What the bride wears at a traditional white wedding.", [13626]="Pop this on and just try not to feel the spirit of the season of goodwill!", [13627]="A piece of clothing worn by pre-modern female martial artists.", [13695]="A body-hugging one-piece worn by a heroine of Zenithia.",
	[13696]="A tantalising one-piece worn by Tsarevna Alena.", [13700]="A gob-smacking garment for male mages that fends off Fizzle.", [13701]="An enchanted ensemble for male mages that fends off Fizzle.", [13790]="Good defensive garb made of iron that covers the chest.",
	[13791]="An uninspiring piece of armour that nonetheless shelldom lets you down.", [13793]="A precious piece of protection for the chest.", [13794]="An eccentric enhancement of the tortoise shell.", [15000]="Very thick gloves that adorn the hands of all kinds of warrior.",
	[15001]="Modish mittens mainly adored by armamentalists.", [15002]="Mittens for m<^e>l<'e>e mash-ups mainly adored by armamentalists.", [15003]="Run-of-the-mill mitts made of unfancy fabric.", [15004]="Well made workwear that won<1>t wear easily.",
	[15005]="Handwear made from tanned hide.", [15007]="Wristwear once worn by a whilom martial artist.", [15008]="Cloth wrist coverings once worn by a sage of a bygone age.", [15009]="Flexible fingerwear that confounds incoming flashes of lightning.",
	[15010]="Gloves gladly worn by globetrotters.", [15013]="High-class handwear that hinders Dazzle magic and confusion.", [15014]="Graceful gloves that guard against Dazzle magic and confusion.", [15015]="A posh pair that protects against Dazzle magic and confusion.",
	[15016]="The well-worn handwear of a whilom warrior.", [15017]="Mitts made use of by female mages of a bygone age.", [15018]="Holy handwear that protected the palms of a priest of the past.", [15019]="High-class handwear worn by heroes of the thieving hierarchy.",
	[15020]="Mystical mitts made use of by a sage of distant memory.", [15021]="Mysterious mittens that impart mighty resilience to dark magic.", [15022]="Magical mittens that drive dark magic away.", [15023]="The beloved badge of a bona fide bullfighter.",
	[15024]="Fingerwear that fosters fine movement.", [15025]="Magical mitts that make those who don them deliciously dexterous.", [15026]="Mystical mitts that nurture nonpareil nimbleness.", [15027]="Divine digitwear that defies the undoable.",
	[15028]="Wondrous handwear worn by the hero of Zenithia.", [15029]="Guards for the wrists that are relics of Gothan royalty.", [15030]="Memorabilia from Maya<1>s magical performing moments.", [15031]="Alluring armlets that once rendered Meena<1>s wrists resplendent.",
	[15032]="Thick<,> weighty gloves that give a good defensive boost.", [15033]="Basic silver bangles.", [15034]="Bangles bent into shape by Bianca herself.", [15035]="Ritzy wristwear worn by the blue-haired Briscoletti bambina.",
	[15036]="Rip-roaring wristwear worn by the hard-working Carver.", [15037]="Small<,> simple bracelets that suit Milly to a tee.", [15038]="Magical mitts adored by Ashlynn.", [15039]="Super-cool gloves in a totally on-trend turquoise.",
	[15040]="Brawny bracelets brimmin<1> wiv Yangus<1>s bottle.", [15041]="Affected armwear advocated by Angelo.", [15042]="Massively masculine mittens styled by the inimitable Morrie himself.", [15043]="On-trend armwear for advanced adventurers.",
	[15045]="A one-handed glove that makes the wearer look well-hard.", [15047]="Faithful fistwear of a rich red hue.", [15048]="Gossamer-thin gloves for the purloining professional.", [15091]="Handwear made of hide that<1>s just perfect for Prince Kiefer.",
	[15092]="Fingerwear fashionable in Alefgard.", [15093]="Homespun handwear preferred by the Prince of Midenhall.", [15094]="Fashionable fingerwear autographed by the Prince of Cannock.", [15095]="Hand coverings that quietly contributed to a hero<1>s quest.",
	[15096]="Warrior<1>s gloves once worn by Ragnar McRyan.", [15097]="Winsome handwear one might find in a tsarevna<1>s wardrobe.", [15100]="Handwear whose lack of digital coverage allows for deft movement.", [15101]="Wrist guards revered by the ranks of the martial arts.",
	[15102]="Gloves instilled with the strength of legendary woman warriors.", [15103]="Good<,> strong<,> reinforced gloves worn by gladiators.", [15105]="Lightweight wonders worn by world-class wanderers.", [15106]="Handwear for handling bows<,> habitually worn by rangers.",
	[15107]="Handwear sported by some celebrated chevaliers.", [15108]="Handwear once worn habitually by honest-to-goodness heroes.", [15109]="Fingerwear favoured by female martial artists of a former age.", [15190]="Gloves that were the preferred pair of the Prince of Somnia.",
	[15200]="Wholesome handwear made of hardy hide.", [15280]="Handwear that staves off spell damage with spiritual protection.", [15281]="Tarnished and tattered handwear of obscure origins.", [15282]="Fiery fist protectors with unparalleled defensive potential.",
	[15283]="Moonlight-infused mittens with unparalleled defensive potential.", [15284]="Stormy gauntlets with unparalleled defensive potential.", [15285]="Solar smashers with unparalleled defensive potential.", [15286]="Gloves given by Greygnarl as a token of friendship.",
	[15291]="Elementary metal mitts.", [15292]="High-grade gloves once graced by the hands of a legendary hero.", [15293]="Hefty handwear made of hard steel.", [15294]="Gorgeous gloves made of gigasteel.",
	[15295]="Handwear that harbours the mystical sheen of a metal slime.", [15296]="Heavenly handwear that harbours the lustre of a liquid metal slime.", [15297]="High-class handwear harbouring the brilliance of a metal king slime.", [15298]="Magical mitts that diminish damage from magic attacks.",
	[15299]="Gloves whose saintly guardianship gives relief against magic attacks.", [16093]="Simple shorn-off slacks sold in Somnia.", [16094]="Underwear by men<,> for men.", [16095]="A loincloth made from bits of bashed-together beast hide.",
	[16100]="Loose-fitting legwear worn by woman warriors.", [16103]="Chunky chainmail legwear.", [16104]="Foot coverings for females that fit the leg up to the knee.", [16191]="Warming legwear once worn by a heroine of Zenithia.",
	[16200]="Red-tinged trousers worn by warriors.", [16202]="Long briefs for keen thiefs that allow super-swift movement.", [16203]="Made for martial artists to test their mettle in mortal combat.", [16204]="Strange slacks that seem to strengthen magical might.",
	[16205]="Super-snazzy slacks for showmen that stave off sleep.", [16206]="Trousers tailored for tussling that gladiators go mad for.", [16207]="Armamentalist<1>s attire that wears well against Fizzle magic.", [16208]="Scarlet stockings that stave off fire- and ice-based strikes.",
	[16209]="Leaf-green legwear that deflects death magic<,> poison and paralysis.", [16210]="Paralysis-preventing legwear beloved by roaming rangers.", [16211]="Enchanted chinos that make more of the wearer<1>s magical might.", [16212]="Silvery stockings that slightly stave off ice and wind attacks.",
	[16213]="Simple slacks made of standard stuff.", [16214]="A loose garment made for martial artists to work out in.", [16215]="Strange stockings that somehow seem angelic.", [16216]="Pants that put the <6>t<9> in <6>testosterone<9>.",
	[16217]="Pants that really put the <6>t<9> in <6>testosterone<9>.", [16218]="Iron contrivances that prevent knocks to the knees.", [16219]="Steel supplementary wear that prevents knocks to the knees.", [16220]="Gigasteel supplementary wear that prevents knocks to the knees.",
	[16221]="Loud legwear that helps hold off sleep and enchantment attacks.", [16222]="Strange see-through stockings.", [16223]="Martial artist<1>s attire that impedes attacks of fire and ice.", [16224]="A piece of clothing worn by pre-modern martial artists.",
	[16228]="Magic-boosting slacks worn by the sages of bygone ages.", [16229]="Protective legwear that disrupts attempts to lower defence.", [16230]="Magical legwear that disrupts attempts to lower defence.", [16231]="Steady slacks that staunchly withstand death spells.",
	[16232]="Steady slacks that stand up to sleep magic and death spells.", [16233]="Steady slacks that withstand paralysis<,> sleep and death spells.", [16234]="Super-steady slacks that stand up to all sorts of strangeness.", [16235]="Ashen attire that the Prince of Cannock put over his pins.",
	[16236]="White legwear once worn by Bishop Kiryl.", [16237]="Loose-fitting legwear once worn by the wily Torneko Taloon.", [16240]="A pair of Carver<1>s captivatingly cut shorts.", [16241]="Chalk-white trousers of Milly<1>s with a fairly free fit.",
	[16243]="Prince Kiefer<1>s close-fitting pitch-black pants.", [16244]="A puffed up pair belonging to Pickham<1>s premier pilferer.", [16245]="Multo masculine hosiery of Morrie<1>s that hugs his handsome haunches.", [16246]="Knee-high legwear for the faerlie fashion-conscious female.",
	[16248]="Stripy<,> knee-high socks that are a favourite of Fleurette<1>s.", [16251]="Legwear for lovable louts that looks a little tight.", [16252]="Spick and span scarlet legwear attributed to the Templar Angelo.", [16255]="A loose garment made for more advanced martial arts training.",
	[16256]="Given by Greygnarl as a token of friendship.", [16257]="Plain pantaloons imbued with Aquila<1>s aura.", [16258]="The uniform of an acclaimed academy.", [16259]="The bottom half of a beautifully tailored tuxedo.",
	[16260]="Santa<1>s trademark crimson trousers.", [16261]="Bloodcurdling bottoms decorated with beautifully drawn bones.", [16262]="Seafaring slacks sported by a celebrated swashbuckler.", [16263]="Casual trousers usually worn by the young <--> or the young at heart.",
	[16283]="A pair of priest<1>s tights from past times that improve magical mending.", [16286]="Spartan slacks sported by the Prince of Midenhall.", [16287]="Simple slacks sported by a hero of Alefgard.", [16288]="Bog-standard slacks supposedly sported by a legendary hero.",
	[16289]="A pair of unpretentious trousers worn by a hero of Zenithia.", [16290]="Bog-standard slacks sold in Estard.", [16291]="Cheapo chinos traded in the territory of Trodain.", [16300]="Legwear that makes much more of the wearer<1>s magical might.",
	[16301]="Sprightly slacks for a super-fast fighting frenzy.", [16302]="Tights that make a flattering fit for any lady<1>s legs.", [16303]="Swimwear that<1>s somewhat unsafe to set eyes on.", [16304]="Waterwear that works well against fire and lightning attacks.",
	[16305]="Bold bathing gear that bravely beats back fire and lightning attacks.", [16306]="The uniform of an acclaimed academy.", [16307]="A fierce<,> fiery<,> flashy and fun bright red skirt.", [16308]="A cool<,> calm<,> comfortable and classic bright blue skirt.",
	[16309]="A tweedy<,> tartan number with a certain cuteness to its cut.", [16310]="Lascivious legwear donned by the dancer Maya.", [16311]="A daringly cut denim miniskirt for the more adventurous maiden.", [16312]="These provide perfect protection when worn under a dress.",
	[16313]="These provide protection when worn under a dress.", [16316]="A classy<,> if slightly cutesy pink skirt.", [16317]="A super-trendy skirt with an air of upper-crustness to it.", [16318]="A sorcerous skirt that can fight back magical attacks.",
	[16319]="A bracing bit of womenswear that smells slightly of the sea.", [16390]="Heavy black hosiery once worn by Tsarevna Alena.", [17091]="Tough trekker<1>s wear that<1>s a trademark of Gotha.", [17092]="Comfortable footwear favoured by the Prince of Somnia.",
	[17093]="A pair of pumps popular with the people of Estard.", [17094]="Boots once worn by the brave hero of Zenithia.", [17095]="Fondly worn footwear of a fabled hero.", [17096]="A cut-price pair of pumps that are popular in Trodain.",
	[17100]="Steadfast footwear worn by warriors.", [17101]="Resolutely unshowy shoes popular with priests.", [17102]="Fast<,> flexible footwear favoured by those of the filching fraternity.", [17103]="Fine footwear that allows thieves to move quickly and quietly.",
	[17104]="Footwear made for martial artists to master their moves in.", [17105]="Bewitching pointed boots that are much-loved by mages.", [17106]="Fleet footwear that<1>s made to measure for minstrels.", [17107]="Footwear fit for only the most skilled of martial artists.",
	[17108]="Lightweight boots that allow lady warriors ease of movement.", [17109]="Funky footwear appropriate for armamentalists.", [17110]="Shoes that show off armamentalists<1> shapely shanks.", [17111]="Firm footwear that<1>s fitted with metal reinforcements.",
	[17112]="Fine footwear for sages that<1>s tailor-made for travelling.", [17113]="First-class footwear that sages find fantastic.", [17114]="Lightning-fast footwear that<1>s loved by lots of rangers.", [17115]="Rugged boots beloved by rangers for their fleet<,> firm stride.",
	[17116]="Fine footwear that makes luminaries look lovely.", [17117]="Rich red runners that suit luminaries splendidly.", [17118]="Unrefined footwear made of hide.", [17119]="Robust rubber boots that insulate against electrical attacks.",
	[17120]="Unsophisticated footwear well-suited to apprenticing Celestrians.", [17140]="Boots beloved by Erinn for their flexibility and comfort.", [17141]="Boots well-suited to Patty the pub landlady.", [17142]="Footwear fabricated for senior Celestrians.",
	[17143]="Shiny shoes with a formal feel.", [17150]="Stellar shoes that Stella swears are the way to almost anyone<1>s heart.", [17152]="Feisty footwear of Fleurette<1>s that feels delightfully devilish.", [17155]="Unrefined footwear that thugs thump around in.",
	[17158]="Sharp leather shoes with tapered toe-tips that belong to Borya.", [17159]="Shoes supposedly sported by mages of a bygone age.", [17160]="Fast<,> flexible footwear fresh from Ashlynn<1>s wardrobe.", [17163]="Kit of Kiefer<1>s that<1>s been created from high-quality hide.",
	[17164]="A pretty pretty pair of Maribel<1>s pumps.", [17165]="Shoes supposedly sported by King Trode on a clandestine quest.", [17166]="<1>Ard-wearin<1> ones an<1> twos that Yangus <1>as <1>ad fer donkey<1>s years.", [17167]="Shoes belonging to Jessica that young ladies yearn for.",
	[17168]="Boots worn by knights of the church like the amorous Angelo.", [17169]="Shoes with a style of their own that only Morrie can carry off.", [17170]="Strange shoes that aren<1>t shy of perilous places.", [17171]="Sacred shoes that aren<1>t at all shy of perilous places.",
	[17172]="A pretty pair of pumps particularly loved by the princess of Moonbrooke.", [17173]="Bishop Kiryl<1>s loose-fitting<,> functional long boots.", [17176]="Bianca<1>s favourite fleecy footwear.", [17177]="Unshowy shoes that become Nera Briscoletti brilliantly.",
	[17178]="Bulky boots that carry Carver<1>s uncompromising confidence.", [17179]="Almost unfeasibly fine footwear worn by Mistress Milly.", [17181]="Boots beloved by bygone sages.", [17182]="Fancy footwear that heals health points as its wearer wanders.",
	[17183]="Fabled footwear that heals health points as its wearer wanders.", [17184]="Formidable footwear that heals health points as its wearer wanders.", [17185]="Fantastic footwear that heals health points as its wearer wanders.", [17186]="A significantly stouter sort of safety shoe.",
	[17187]="A supremely stout set of safety shoes that define defensiveness.", [17188]="Forlorn footwear that<1>s full of misfortune.", [17189]="Footwear that fosters floods of experience.", [17191]="Long boots belonging to Tsarevna Alena that go great with her gloves.",
	[17192]="The first choice of footwear for the folks of Alefgard.", [17193]="Sturdy shoes that once protected the Prince of Midenhall<1>s pins.", [17194]="Heel-huggers for hikers that are commonplace in Cannock.", [17195]="Sturdy yet snug leather footwear.",
	[17196]="A pair of pumps perhaps pulled on by a bygone battler.", [17197]="Footwear favoured by long-forgotten martial artists.", [17198]="Footwear found on female mages of a former age.", [17199]="Sacred soles that protected the pins of past priests.",
	[17300]="A gift for gladiators that bounces a beating back at its perpetrator.", [17302]="Godly greaves that give protection to paladins<1> legs and feet.", [17303]="Given by Greygnarl as a token of friendship.", [17391]="Basic boots made of metal.",
	[17392]="Shoes with shin pads that Ragnar McRyan raves about.", [17394]="Oozy shoes imbued with the agility of a metal slime.", [17395]="Brawny boots made of a mighty metal.", [17396]="Beautiful boots made of a miraculous metal.",
	[17397]="Oozy shoes imbued with the agility of a liquid metal slime.", [17398]="Oozy shoes imbued with the agility of a metal king slime.", [17400]="Footwear that<1>s just made for mages.", [17401]="Shoes equally suited for dealing damage and dancing the night away.",
	[17402]="White winter warmers popular with priests.", [17403]="Mules fashionable among female minstrels.", [17404]="Folksy<,> yet in a fashion fashionable<,> animal-skin shoes.", [17405]="A chunky pair of pumps chiseled from a tree.",
	[17406]="Simple slip-ons that slip on simply.", [17407]="A slightly slicker style of clogs that are good for going out in.", [17408]="Fancy but not-so-functional female footwear.", [17409]="Even higher heels that lengthen the lines of ladies<1> legs.",
	[17410]="Sky-high heels fit for the feet of queens.", [17411]="Ferrous footwear that<,> though heavy<,> complements defence.", [17412]="Fabulous flip-flops that foster magical might.", [17413]="Shiny white shoes that beautify the feet of brides everywhere.",
	[17414]="Strange strappy shoes that magnify max. MP and restore it too.", [17415]="Sacred strappy shoes that magnify max. MP and restore it too.", [17416]="Special strappy shoes that magnify max. MP and restore it too.", [17417]="Superlative strappy shoes that magnify max. MP and restore it too.",
	[17419]="Torneko Taloon<1>s treasured treaders.", [17420]="Maya<1>s charming chappals with attached anklets.", [17421]="Choice chappals befitting Meena<1>s demeanour.", [18000]="A band that bolsters brawn when worn.",
	[18001]="A mark that magnifies muscle and musters fighting might.", [18002]="A jewel that jacks up attack power when worn.", [18003]="An accessory that accentuates attack power when worn.", [18004]="A pure gold piece of armwear that artfully enhances defence.",
	[18005]="Jaunty jewellery with a slimy slant.", [18006]="A warrior<1>s ward made of a wyrm<1>s scale.", [18007]="A beautiful<,> pure gold band that artfully enhances defence.", [18008]="A sparkling stone that strengthens defence when worn.",
	[18009]="A fun and fluffy fashion item.", [18010]="A jolly gem with a rose colour.", [18011]="A toff<1>s tie that<1>s sure to advance its wearer<1>s vanity.", [18012]="A craftsman<1>s companion that does wonders for its wearer<1>s deftness.",
	[18013]="A magical accoutrement that accentuates agility.", [18014]="Awesome armwear that makes its wearer insanely agile.", [18015]="A beautiful band that boosts max. MP and magical might.", [18016]="A holy helping hand that slightly heightens magical mending.",
	[18017]="A string of beads that boosts max. MP and magical mending.", [18018]="A jewel that jacks up its wearer<1>s magical might a little.", [18019]="An unusual accessory that enhances its wearer<1>s magical might.", [18020]="An enchanted extra that heals its wearer<1>s wounds in battle.",
	[18021]="An enchanted armband that boosts max. MP by thirty.", [18022]="A kingly coat-of-arms that increases magical might and mending.", [18023]="A righteous ring that restores a modicum of MP when used.", [18024]="A ring that resists the ravages of death magic when worn.",
	[18025]="A ring that resists Dazzle-like magic when donned.", [18026]="A ring that raises resilience to poison attacks when worn.", [18027]="A ring that provides protection against paralysis when worn.", [18028]="A ring that resists sleep attacks when worn.",
	[18029]="A ring that confounds confusion attacks when worn.", [18030]="A brilliant band that resists a whole range of undesirable effects.", [18031]="A satanic stick-on design with an ominous odour about it.", [18032]="An unpleasant piece of jewellery with an ominous odour about it.",
	[18033]="A talisman that turns aside tons of undesirable effects.", [18034]="A rejuvenating ring that heals health points with every step.", [18035]="A blessed band that brings back MP with every step.", [18038]="Unnatural neckwear with an ominous odour about it.",
	[18039]="A necklace that negates all sorts of spells that lower abilities.", [18040]="A jewel that fascinates those who feast their eyes on it.", [18043]="A warrior<1>s award that ups its wearer<1>s attack power.", [18044]="A priest<1>s prize that pumps up magical mending.",
	[18045]="A mage<1>s medal that maximises magical might.", [18046]="A martial artist<1>s medal that improves its wearer<1>s agility.", [18047]="A thief<1>s award that enhances the chances of successfully stealing.", [18048]="A minstrel<1>s medal that allows you to equip the opposite sex<1>s stuff.",
	[18049]="A gladiator<1>s medal that cranks up the chance of a critical hit.", [18050]="A paladin<1>s decoration that drums up defence.", [18051]="An armamentalist<1>s medal that maxes the chance of a coup de gr<^a>ce.", [18052]="A reward for rangers that upgrades deftness when donned.",
	[18053]="A sage<1>s medal that magnifies max. MP.", [18054]="An accolade for luminaries that seriously supplements style.", [18055]="Symbol of the sacred bond between two beings.", [19050]="A gnat of a knife that might be used for chopping up veggies.",
	[19051]="A nifty knife made of a softish alloy.", [19052]="A bitsy blade bathed in holy light that zealously zaps zombies.", [19053]="A knife that<1>s known to paralyse its prey part of the time.", [19054]="A keen knife that paralyses its prey part of the time.",
	[19055]="An unnerving knife that paralyses its prey part of the time.", [19057]="A prickly pin that can fell a foe with a single stab if correctly aimed.", [19058]="A killer cutter that in the right hands can fell a foe in a single strike.", [19059]="A nippy knife that emits icicles if used as an item in battle.",
	[19060]="A snowy stabber that emits icicles if used as an item in battle.", [19061]="A nefarious knife for nimble-fingered ne<1>er-do-wells.", [19062]="A stout<,> serrated blade that weakens enemies<1> weapons.", [19063]="A sinister serrated blade that weakens enemies<1> weapons.",
	[19064]="A divine earring that delivers a double attack.", [19065]="A famed dagger for a heralded hero.", [19066]="A fiery dagger for a triumphant trouper.", [19067]="A magical blade that can cause critical damage if it hits the spot.",
	[19068]="A mysterious knife that imparts unbeatable briskness.", [19069]="A legendary knife that imparts unbeatable briskness.", [19070]="A mighty knife that imparts unbeatable briskness.", [19071]="A matchless knife that imparts unbeatable briskness.",
	[19150]="A brutally basic bludgeon built of sturdy oak.", [19151]="A colossal cudgel<,> reportedly once wielded by giants.", [19152]="A heavyweight hammer with a head of iron.", [19153]="A steel-headed hammer manufactured for m<^e>l<'e>es!",
	[19154]="An even more formidable form of the war hammer.", [19155]="A sizeable spanner that can sock it to monsters of the machine family.", [19156]="A powerful pounder that harbours the essence of the earth<1>s energy.", [19157]="An even more ruinous revision of the terra tamper.",
	[19158]="An awesome overhaul of the terra firmer.", [19159]="A favourite of foul demons<,> it has dazzling destructive clout.", [19160]="A tricky tool to tame<,> but one that can finish foes in one fell swoop.", [19161]="A big basher that mashes monsters of material make-up.",
	[19162]="A huge hammer that easily erases monsters of material make-up.", [19163]="A huge hammer that weighs heavy on the heads of those it hits.", [19164]="A mammoth mallet that weighs heavy on the heads of those it hits.", [19165]="A pounder of imposing power that may rend the very ground asunder.",
	[19166]="A pounder of prodigious power that could crack continents in two.", [19167]="A pounder of stupendous power that could crush the moon.", [19168]="A pounder of peerless power<,> whose cosmic clout could crack a star.", [20000]="A biting blade favoured by battle-scarred brigands.",
	[20001]="A sizeable sabre supremely suited to swindling sorts.", [20002]="A fine-edged blade wielded by famous female fighters.", [20003]="A delightfully designed<,> slim-bladed sword.", [20004]="A commonplace cutter made of copper.",
	[20005]="A simple sword supplied to low-ranking castle custodians.", [20006]="A regular<,> wrought iron sword.", [20007]="A fully fledged fighting blade forged from steel.", [20008]="A refined steel blade of rip-roaring quality.",
	[20009]="A slender sword that would suit a seriously skilled soldier.", [20010]="A sacred sword that flings flames if used as an item in battle.", [20011]="A wondrous weapon that flings flames if used as an item in battle.", [20012]="A heralded hacker made from hard platinum.",
	[20013]="A mighty masher that<1>s merciless even against the scales of dragons.", [20014]="An even deadlier descendant of the dragonsbane.", [20015]="A sword so fast<,> it can slice an enemy twice in a single strike.", [20016]="A fiercer form of the falcon blade.",
	[20017]="A wonderful weapon that heals the holder<1>s HP with every blow.", [20018]="A more mighty model of the miracle sword.", [20019]="A hot blade that spits forth flames if used as an item in battle.", [20020]="A fiery blade that spits forth flames if used as an item in battle.",
	[20021]="A hard blade that carries incredible clout.", [20022]="An extremely hard blade that carries incredible clout.", [20023]="An incredibly hard blade that carries incredible clout.", [20024]="A shabby and unshiny sword whose origins are obscure.",
	[20025]="A well-known weapon once wielded by a legendary lionheart.", [20026]="A legendary blade that dulls the defence of the foes it fights.", [20027]="An unbelievable blade that dulls the defence of the foes it fights.", [20028]="An unbeatable blade that dulls the defence of the foes it fights.",
	[20029]="An almighty blade that dulls the defence of the foes it fights.", [20100]="A flamboyant fan made from peacock feathers.", [20101]="An inflexible fan<,> heavy due to having slats made of metal.", [20102]="A strong fan with slats made of steel.",
	[20103]="A ferocious fan with slats made of strengthened steel.", [20104]="A fighter<1>s fan<,> created for combat.", [20105]="A fan that fires air at foes if used as an item in battle.", [20106]="A fan that whips a wild whirlwind at foes if used as an item in battle.",
	[20107]="A fan that fosters the force of the earth.", [20108]="An earthy fan furnished with the mark of a mythical beast.", [20109]="A fan that fosters the force of ice.", [20110]="A watery fan furnished with the mark of a mythical beast.",
	[20111]="A fan that fosters the force of fire.", [20112]="A fiery fan furnished with the mark of a mythical beast.", [20113]="A fan that fosters the force of lightning.", [20114]="A thundery fan furnished with the mark of a mythical beast.",
	[20115]="An exquisite fan resplendent with a sweeping starscape.", [20116]="A magnificent fan made more so by a mystical moonscape.", [20117]="A sainted<,> painted fan inscribed with a sumptuous sunny scene.", [20118]="A fan that can fix a friend<1>s wounds if used as an item in battle.",
	[20119]="A fabled fan with tons of untold powers.", [20120]="A fabled fan that ups the occurrence of coups de gr<^a>ce.", [20121]="A mighty fan that ups the occurrence of coups de gr<^a>ce.", [20122]="An unbeatable battle fan that ups the occurrence of coups de gr<^a>ce.",
	[20123]="An unfailing battle fan that ups the occurrence of coups de gr<^a>ce.", [20124]="The beautiful bunch of flowers borne proudly by every bride.", [20200]="A huge hacker created exclusively for combat.", [20201]="A large axe loved by lumberjacks that can fell any plantlike foe.",
	[20202]="A sizeable<,> strong and somewhat weighty steel axe.", [20203]="A horrendously heavy hacker made by souping up a steel axe.", [20204]="A battle-axe with a blunt edge made from a malleable metal.", [20205]="A mysterious axe that may make those it minces a mite confused.",
	[20206]="A sharpened reshaping of the moon axe.", [20207]="A cracking cleaver<,> even more imperial than the king axe.", [20208]="An enormous axe of frankly fearsome force.", [20209]="A revolutionary rustproof refinement of the headsman<1>s axe.",
	[20210]="An ice-based axe with an interesting shape.", [20211]="An impressive ice-based axe with an interesting shape.", [20212]="A heinous hatchet that can hew through any material monster.", [20213]="A tip-top tomahawk that takes tension from its targets.",
	[20214]="A mighty massacrer that takes tension from its targets.", [20215]="An unchallenged chopper that takes tension from its targets.", [20216]="An almighty cosmic cleaver that takes tension from its targets.", [20291]="A splendid splitter sporting runes that harbour great magic.",
	[20293]="A meaty metal axe.", [20300]="A whip made of hide that can hit a whole heap of enemies at once.", [20301]="A thorny thong that can hit a whole heap of enemies at once.", [20302]="A combat whip that can hit a whole heap of enemies at once.",
	[20303]="A scaly whip that can hit a whole heap of enemies at once.", [20304]="A sturdy whip made from the skin of a large snake.", [20305]="A stronger and more severe version of the serpentine whip.", [20306]="A whip of linked loops that can lash a whole line of enemies at once.",
	[20307]="A strong whip woven from ferrous fibres.", [20308]="A wicked whip woven from steel wires with spiny protrusions.", [20309]="A fortified form of the spiked steel whip.", [20310]="A terribly tough whip designed to duplicate a dragon<1>s tail.",
	[20311]="A warped whip that whiffs worryingly of wickedness.", [20312]="A woeful whip that whiffs worryingly of wickedness.", [20313]="A ferocious whip that lashes foes like a menacing monsoon.", [20314]="A ladylike lash fondly flaunted by a famous queen.",
	[20315]="A ladylike lash fondly flaunted by an empress of antiquity.", [20316]="A ladylike lash fondly flaunted by a heavenly hand.", [20317]="A well-known whip derived from a dim and distant city of doom.", [20318]="A fantastic flail that can attack all foes at once.",
	[20319]="An even more vicious version of the Gringham whip.", [20320]="A reformed and remodelled revision of the Gringham whip.", [20321]="A greatly improved Gringham whip that packs a serious punch.", [20400]="A stick that seriously steps up magical might.",
	[20401]="Protects an ally from breath attacks if used as an item in battle.", [20402]="A weird wand with a somewhat flute-like form.", [20403]="A staff whittled from the wood of an old oak tree.", [20404]="A wand that whisks up whirling winds when used as an item in battle.",
	[20405]="A stick that whips foes with wild winds if used as an item in battle.", [20406]="A staff that stops your party<1>s paralysis if used as an item in battle.", [20407]="A staff that throws thunderbolts if used as an item in battle.", [20408]="A staff swirling with the strength of the sea. Feared by fishy foes.",
	[20409]="A rod of the ocean gods that smacks seaborne foes with fierce force.", [20410]="A stick that steps up magical might.", [20411]="A miraculous staff that sucks masses of MP from the enemy.", [20412]="Hereditary heirloom of the heinous heads of the Gittish Empire.",
	[20413]="A souped-up sort of sage<1>s staff<,> with mightier magic.", [20414]="A wand that fries foes with dragonfire if used as an item in battle.", [20415]="A radiant staff that stamps out magic effects when used as an item in battle.", [20416]="A holy staff that stamps out magic effects when used as an item in battle.",
	[20417]="A divine staff that stamps out magic effects when used as an item in battle.", [20418]="An unsurpassed staff that stamps out magic effects when used as an item in battle.", [20419]="A strange staff that once sealed away some faerie sisters.", [20493]="A magical staff that sucks masses of MP from the enemy.",
	[20494]="A staff that throws fire at foes if used as an item in battle.", [20495]="A staff that summons savage lightning if used as an item in battle.", [20496]="A staff that lobs lava if used as an item in battle.", [20500]="A simple spear fashioned from fresh bamboo.",
	[20501]="A super-sized spear suffused with a sacred light that zaps zombies.", [20502]="A sizeable spear with blades stemming from the sides of the spike.", [20503]="A spear made of iron for everyday action.", [20504]="A basic spear with a steel spike.",
	[20505]="A souped-up steel lance with superior penetrative potential.", [20506]="A long and leaden javelin.", [20507]="A holy lance blessed by the Almighty that zealously zaps zombies.", [20508]="A fair-sized fork that makes short work of aquatic enemies.",
	[20509]="A three-pronged fork that facilitates the filleting of fishy foes.", [20510]="A spear said to once have been used by an emperor of the ocean.", [20511]="A spear that sends sand to blind baddies if used as an item in battle.", [20512]="A whopper of a weapon with elements of both a spear and a battle-axe.",
	[20513]="A magical spear within which lingers the power of lightning.", [20514]="A spear said to have served a god of thunder in bygone days.", [20515]="A spear that can floor a foe with a single well-sighted strike.", [20516]="A spear that serves to restore its bearer<1>s HP with every strike.",
	[20517]="A supreme spear packed with the power of metal slimes.", [20518]="A supreme spear packed with the power of liquid metal slimes.", [20519]="A supreme spear packed with the power of metal king slimes.", [20520]="A lavish lance that can shoot through any shield.",
	[20521]="An alarming lance that can shoot through any shield.", [20522]="A lethal lance that can shoot through any shield.", [20523]="An unrivalled lance that can shoot through any shield.", [20600]="A long bamboo pole <6>borrowed<9> from a boring old clothes horse.",
	[20601]="A sturdy stick for lugging heavy luggage.", [20602]="A lengthy stick carved from the bough of a sturdy old oak.", [20603]="A metal rod that can really make those on its receiving end reel.", [20604]="A rock-solid rod made from strengthened steel.",
	[20605]="An even harder hitter than the steel bar.", [20606]="A quarterstaff of quite worrying width.", [20607]="A curious cudgel that sometimes sends the enemy to sleep.", [20608]="A supernatural stick that sometimes sends the enemy to sleep.",
	[20609]="A well-balanced weapon that packs one heck of a whack!", [20610]="A cudgel commonly employed by competent combatants.", [20611]="A strong staff that rains down blows like a sudden storm.", [20612]="A stormy stick that hails down blows like it<1>s monsoon season.",
	[20613]="A stupendous staff that twirls like a tornado and hits like a hurricane.", [20614]="A beastly bludgeon with a spiky end.", [20615]="A scary stick said to harbour the might of dragons.", [20616]="A spine-chilling stick said to harbour the might of a dragon deity.",
	[20617]="A stonking stick made of a super-rare substance.", [20618]="A supernatural stick that solidifies itself to smack foes silly.", [20619]="A celebrated stick that solidifies itself to smack foes silly.", [20620]="An unsurpassed stick that solidifies itself to smack foes silly.",
	[20621]="A supreme stick that solidifies itself to smack foes silly.", [20700]="A thrown weapon that can strike all enemies with a single sling.", [20701]="A slightly superior version of the basic boomerang.", [20702]="A metal boomerang with a bladed bite.",
	[20703]="A metal boomerang of shocking sharpness.", [20704]="A dream <1>rang that<1>s a doddle to dispatch and deals decent damage.", [20705]="A steel-bladed boomerang with an acute edge.", [20706]="A razor-sharp <1>rang renowned for razing the rabble to the ground.",
	[20707]="An uncommonly keen kylie that carves the way to conquest.", [20708]="A boomerang based on a picture of a pair of soaring swallows.", [20709]="A kylie whose construction is modelled on the king of hawks.", [20710]="A throwing stick suffused with the strength of the wind.",
	[20711]="A throwing stick so staggeringly strong<,> it can whip up a whirlwind.", [20712]="A boomerang bearing a fiery force.", [20713]="A boomerang blessed with the power of billowing flames.", [20714]="A bizarre star-shaped boomerang brimming with magic.",
	[20715]="A curious kylie that<1>s a pinch more powerful than the pentarang.", [20716]="A rip-roaring <1>rang that flattens foes like a meteorite.", [20717]="A rip-roaring <1>rang that flattens foes like an avalanche of asteroids.", [20718]="A rip-roaring <1>rang that ploughs through its prey like a supernova.",
	[20719]="A rip-roaring <1>rang glorified for its galaxy-gashing get-up-and-go.", [20800]="Super-simple scratchers made from sharpened stones.", [20801]="Metal menaces worn by many warriors.", [20802]="Tough talons made from strengthened steel.",
	[20803]="Super sharp metal scratchers forged from shrewdly selected steel.", [20804]="Consecrated claws capable of cutting even formless foes.", [20805]="Hooked claws full of exotic foreign fascination.", [20806]="Talons that tear through their target swift as a swooping bird.",
	[20807]="Talons that tear through their target like a hungry hawk.", [20808]="Talons that tear through their target like a crazed kite.", [20809]="Drill-like devices that can sink holes into steel.", [20810]="Heavy-duty drill-like devices that can cut holes through steel.",
	[20811]="Rock-hard<,> razor-sharp rippers like the talons of a dragon.", [20812]="Claws that fling forth fire if used as an item in battle.", [20813]="Terrifying toughened talons made from fire claws.", [20814]="Large toxic talons<,> hooked like those of a hellish demon.",
	[20815]="Enormous toxic talons<,> hooked like those of a hellish demon lord.", [20816]="Razor-sharp rippers resembling those of a mythical magical beast.", [20817]="Sharp shredders said to resemble those of the king of beasts.", [20818]="Godly talons crafted from orichalcum.",
	[20819]="Claws that can carve up dragon scales as easily as cutting cake.", [20820]="Claws that whip through dragon scales as if they were water.", [20821]="Claws that cut dragon scales as quickly as waving goodbye.", [20822]="The claws to end all claws. Destroy dragons with the flick of a wrist!",
	[20900]="A hunter<1>s handbow used for downing downy prey.", [20901]="A beginner<1>s bow that<1>s easy on the purse and the pectorals.", [20902]="A big bow that<1>s a bit more of a chore to draw.", [20903]="A strong bow that deals a strong blow and is well-loved by warriors.",
	[20904]="A discombobulating bow that befuddles the foes its arrows find.", [20905]="A blessed bow that heals all allies if used as an item in battle.", [20906]="A hunter<1>s handbow that finds even faraway flying prey.", [20907]="A bow imbued with the power of the wind.",
	[20908]="A bow imbued with the power of a whirlwind.", [20909]="A bow imbued with the power of a tempest.", [20910]="A big bow built to fire brawny bolts.", [20911]="A bewitched bow of brutal power.",
	[20912]="An enhanced edition of the purblind bow.", [20913]="A baleful bow that<,> though pretty powerful<,> is cripplingly cursed.", [20914]="A bow among bows that boasts fantastic firepower.", [20915]="A bow brimming with the holy power of heavenly messengers.",
	[20916]="A breathtaking bow made by bolstering the angel<1>s bow.", [20917]="A blistering bow made by bolstering the archangel<1>s bow.", [20918]="An unbeatable bow at the very peak of perfection.", [21000]="A shield for soldiers offering some immunity to magic attacks.",
	[21001]="A shield made from the shell of a tortoise.", [21002]="A charming piece of armour with a feline design.", [21003]="A pretty but practical piece of protection with a purrculiar design.", [21004]="A lightweight shield<,> easily used and ideal for learners.",
	[21005]="Protection made of platinum that fares well against fire attacks.", [21006]="A shield that baffles breath attacks if used as an item in battle.", [21007]="A sanctified shield that<1>s stout in the face of magical attacks.", [21008]="A sanctified shield that<1>s certain to stave off magic attacks.",
	[21009]="A corroded and conked-out shield of obscure origins.", [21010]="A supernatural shield that brings a magical barrier into being.", [21011]="A splendid shield that brings a magical barrier into being.", [21012]="A supreme shield that brings a magical barrier into being.",
	[21013]="A superlative shield that brings a magical barrier into being.", [21014]="A slime-shaped shield that just oozes class.", [21091]="A sizeable shield bashed out of bronze.", [21092]="A steadfast shield made of iron.",
	[21093]="A shield of steel that can stave off some fire- and ice-based strife.", [21095]="A strengthened steel shield that can dampen fire and ice damage.", [21190]="A shield made with metal slimes that guards against magical attacks.", [21191]="A shield purportedly sported by the original legendary hero himself.",
	[21192]="A shield made by sticking sturdy scales together.", [21193]="A shield made with liquid metal slimes that guards against magical attacks.", [21194]="A shield made with metal king slimes that guards against magical attacks.", [21200]="A sacred shield employed to protect against unholy assaults.",
	[21280]="A mystical shield that stands strong against offensive spells.", [21281]="A mystical shield that holds fast against even fierce offensive spells.", [21282]="A big shield that bolsters its bearer<1>s HP if used in battle.", [21290]="A mystical shield that provides protection against offensive spells.",
	[21291]="An unsophisticated shield of leather over lumber.", [21292]="A shield that bolsters its bearer<1>s HP if used as an item in battle.", [21294]="A shiny shield that shuns MP absorption<,> fire and thunder.", [21295]="A sacred shield that shines with a white light.",
	[21296]="A super-simple shield shaped by sticking a strap on a saucepan lid.", [21297]="A salver made of silver that makes a stopgap shield.", [21298]="A gorgeous gold dish that makes a good stopgap shield.", [21299]="A prize platinum plate that makes a perfect stopgap shield.",
	[21390]="A shield that builds a fireproof barrier if used as an item in battle.", [21391]="A shield of dragon<1>s scales that stifles fire- and ice-based strikes.", [21392]="A shield that casts a Sap spell if used as an item in battle.", [21393]="A sinister shield that emanates an eerie aura.",
	[21394]="A super-sized shield that can stave off fire- and ice-based strikes.", [21395]="A shield that builds an iceproof barrier if used as an item in battle.", [21396]="A jet-black shield that guards against fire- and ice-based attacks.", [21397]="A shield that casts a Sap spell if used as an item in battle.",
	[22000]="A helpful herb that restores around 30 HP to a single ally.", [22001]="A helpful herb that restores around 40 HP to a single ally.", [22002]="A helpful herb that restores around 90 HP to a single ally.", [22003]="A helpful herb that restores around 60 HP to a single ally.",
	[22004]="A helpful herb that purges the scourge of poison from a single ally.", [22005]="A herb that heals poison and restores around 40 HP to a single ally.", [22006]="A herb that heals poison and restores around 90 HP to a single ally.", [22007]="An antidote to paralysis that unfreezes an ally.",
	[22008]="An antidote to paralysis for a single ally that also adds around 60 HP.", [22009]="An antidote to paralysis for a single ally that also adds around 90 HP.", [22010]="A cure for confusion that concentrates on a single ally.", [22011]="A remedy that removes poison and paralysis and restores around 90 HP.",
	[22012]="A remedy that removes all manner of ills and restores around 90 HP.", [22013]="Rare foliage that can resurrect a single written-off ally.", [22014]="Divine drops that bring the whole party back to full health.", [22015]="An enchanted elixir that restores around 30 MP to a single ally.",
	[22016]="An enchanted elixir that restores around 90 MP to a single ally.", [22017]="An enchanted elixir that totally tops up a single ally<1>s MP.", [22018]="A righteous repellent that keeps weaker monsters away.", [22019]="A tool that can teleport people to places they<1>ve been before.",
	[22020]="A potion that sends a single enemy into a state of confusion.", [22021]="Poisonous powder that puts a single enemy into a state of paralysis.", [22022]="A cloying cobweb that slows the enemy to a snail<1>s pace.", [22023]="A serious sedative that sends a single group of enemies to sleep.",
	[22024]="A powerful pick-me-up that can stir a single ally from sleep.", [22025]="A cracker that frightens foes with a fearsome bang.", [22026]="An assortment of appetising eats full of festive feeling.", [22027]="A succulent and sweet show of affection from a sweetheart.",
	[22028]="An especially sugary show of affection from a sweetheart.", [22029]="A tasty tit-for-tat treat from an avid admirer.", [22030]="A truly tempting bit of tucker from an avid admirer.", [22031]="A succulent sweet prepared for the festive season.",
	[22032]="A gateau that anyone would be glad to get on their birthday.", [22033]="An explosive bit of boulder that deals damage to all foes.", [22034]="Peculiar plumage with the power to send people back home.", [22035]="A rock that restores everyone<1>s HP when used in battle.",
	[22036]="A coin with no practical use<,> which will fetch a pretty penny if sold.", [22037]="A coin with no practical use<,> which will fetch a pretty penny if sold.", [22038]="A coin with no practical use<,> which will fetch a pretty penny if sold.", [22039]="A mysterious medal that someone somewhere supposedly collects.",
	[22041]="A bewitching bloom that boosts a single ally<1>s charm a bit.", [22042]="A key capable of opening ordinary treasure chests.", [22043]="A key capable of opening locks protected by magic seals.", [22044]="A key capable of opening any lock you<1>d care to mention.",
	[22045]="A seed that slightly supplements a single ally<1>s maximum health.", [22046]="A seed that slightly supplements a single ally<1>s maximum MP.", [22047]="A seed that steps up a single ally<1>s strength slightly.", [22048]="A seed that steps up a single ally<1>s deftness a dash.",
	[22049]="A seed that slightly supplements a single ally<1>s agility.", [22050]="A seed that steps up a single ally<1>s defensive skills slightly.", [22051]="A seed that steps up a single ally<1>s magical might slightly.", [22052]="A seed that steps up a single ally<1>s magical mending slightly.",
	[22053]="A seed that slightly supplements a single ally<1>s skill points.", [22070]="Nothing more than normal nails. Alchemise <1>em!", [22071]="Rock containing an enormous amount of iron. Alchemise it!", [22072]="Rock containing a high proportion of platinum. Alchemise it!",
	[22073]="Rock containing a massive amount of mythril. Alchemise it!", [22074]="A lump of mysterious metal that<1>s drastically dense. Alchemise it!", [22075]="A piece of pure gold that<1>s heart-warmingly heavy. Alchemise it!", [22076]="A highly prized mineral of magnificent hardness. Alchemise it!",
	[22077]="A fire so fantastically fierce it can melt metal. Alchemise it!", [22078]="Fragrant fallout from a farmyard favourite. Alchemise it!", [22079]="An equine extra that exudes a pungent perfume. Alchemise it!", [22080]="Abrasive ash that cleans off curses. Alchemise it!",
	[22081]="A pebble possessed by a departed soul. Alchemise it!", [22082]="A protective pebble possessed by a phantom spirit. Alchemise it!", [22083]="The big black wing of a big black bat. Alchemise it!", [22084]="A feather from the white wings of a heavenly being. Alchemise it!",
	[22085]="Heavy hide taken from a brutal beast. Alchemise it!", [22086]="A hard horn taken from a brutal beast. Alchemise it!", [22087]="A gooey gumdrop shaped like a lovely little slime. Alchemise it!", [22088]="The charming wing of a fluttering thing. Alchemise it!",
	[22089]="A peculiar powder that purring pets apparently prefer. Alchemise it!", [22090]="Gentle grit that<1>s perfect for polishing. Alchemise it!", [22091]="A mysteriously marvellous-looking mushroom. Alchemise it!", [22092]="A funny fungus in the form of a fist. Alchemise it!",
	[22093]="A pyroclastic rock possessing the power of fire. Alchemise it!", [22094]="Wondrous water of perfect purity. Alchemise it!", [22095]="A plume plucked from a great big bird. Alchemise it!", [22096]="A mass of mud with magical characteristics. Alchemise it!",
	[22097]="A captivating crystal with cryogenic powers. Alchemise it!", [22098]="A chunk of rock charged with electrical energy. Alchemise it!", [22099]="Coal-black cloth cloaked in impenetrable darkness. Alchemise it!", [22100]="A sacred stone alive with the might of light. Alchemise it!",
	[22101]="A substance stripped from the shell of a tortoise. Alchemise it!", [22102]="The greasy excretion of an enormous amphibian. Alchemise it!", [22103]="A fluffy fleece of ovine origins. Alchemise it!", [22104]="The sloughed-off skin of a slithering serpent. Alchemise it!",
	[22105]="Dangerous dirt that<1>s totally toxic. Alchemise it!", [22106]="An unpolished precious stone with a rusty lustre. Alchemise it!", [22107]="A retroactive rock that might undo the effects of alchemy. Alchemise it!", [22108]="Mysterious string within which water flows. Alchemise it!",
	[22109]="Incredible liquid infused with an angelic essence. Alchemise it!", [22110]="A fragment formed from some heavenly fallout. Alchemise it!", [22111]="A special stone that encourages evolution. Alchemise it!", [22112]="A stone said to hold the secret of restoring life. Alchemise it!",
	[22113]="A resplendent rock that reflects light like a mirror. Alchemise it!", [22114]="A radiant rock that sizzles with solar heat. Alchemise it!", [22115]="A rock that<1>s just right for setting off sparks. Alchemise it!", [22116]="A jinxed gem that calls cured curses back on its bearer. Alchemise it!",
	[22117]="A plant that<1>s so slippery it<1>s problematic to pick up. Alchemise it!", [22118]="A peculiar plant with a soothing scent when burned. Alchemise it!", [22119]="A peculiar plant with an untrustworthy air. Alchemise it!", [22120]="A cute<,> colourless keepsake from the coast. Alchemise it!",
	[22121]="A stunning souvenir from the sea. Alchemise it!", [22122]="A vividly verdant piece of vegetation. Alchemise it!", [22123]="An extract composed of concentrated combat capabilities. Alchemise it!", [22124]="An extract composed of the vigorous verve for victory. Alchemise it!",
	[22129]="A legendary tool allegedly able to crack any rock.", [22131]="An old key found at the bottom of a grotto.", [22132]="Wondrous water from Angel Falls.", [22141]="The sweet<,> fragrant essence of a flower in bloom. Alchemise it!",
	[22142]="Queer concoction that confers a sweet singing voice. Alchemise it!", [22143]="A soiled dressing much-loved by mummies. Alchemise it!", [22144]="Colourful cloth that glows like a rainbow. Alchemise it!", [22158]="A precious piece of jewellery lost by an old lady.",
	[22159]="A crystallised mass of mortal gratitude.", [22160]="An award given to inncredible inntertainers.", [22162]="A queer key that opens the Quarantomb.", [22164]="A magical plant from Gerzuun that drives out demons.",
	[22165]="The necklace Serena was so desperately searching for.", [22166]="An irradiant item that allegedly opens the way through the Wyrmward.", [22167]="A bracing brew that Greygnarl likes to guzzle.", [22168]="An emblem once proudly possessed by a lieutenant of the Empire.",
	[22169]="A golden fruit of the Great World Tree<,> Yggdrasil.", [22170]="A memento of the firm friendship between Patty and Phoebe.", [22171]="A possibly deadly potion that banishes bad dreams.", [22172]="A list of particulars about persons staying at Erinn<1>s inn.",
	[22173]="A meticulous treatise on the terrible Gittish Empire.", [22174]="A golden mark which only a monarch may make use of.", [22175]="A magical herb said to help those who are unhappy.", [22176]="A card for collecting stamps from ex-inmates of the Gortress.",
	[22177]="A certificate to show competence in handling the Starflight Express.", [22178]="Fresh foliage from the sacred tree on Pluvi Isle.", [22179]="A Stella special that<1>s supposed to stop any illness.", [22180]="Cracking cookies that shine brilliantly<,> both in looks and taste.",
	[22181]="A giant gem that gleams gloriously.", [22182]="A peerless precious stone of profound blue.", [22183]="A teardrop shed by noble Nodoph.", [22184]="A dreamlike gem that helps the hopes of heavenly defenders.",
	[22185]="Sizeable stash stolen by a monster.", [22186]="A strange stone that stores the light of the moon.", [22187]="Decorative down of the hocus chimaera that<1>s loved by the ladies.", [22188]="A desert delicacy that works wonders with the skin.",
	[22189]="A compact cutter used by Madame Couteau for creating fine cuisine.", [22190]="A stick with a bit of a bend that<1>s excellent for easing itchy backs.", [22191]="A fearsome fang prised from a power hammer.", [22192]="A meticulously made miniature hand-mirror.",
	[22193]="An axe that was carried off by the treevil it got stuck in.", [22194]="The ridged rear plumage of a robo-robin.", [22195]="A polar plume that chucks out one heck of a chill.", [22196]="A gooey gunk that<1>s tricky to take hold of.",
	[22197]="A mark o<1> Marco having travelled to Bloomingdale.", [22198]="A mark o<1> Marco having travelled to Gleeba.", [22199]="A mark o<1> Marco having travelled to Angel Falls.", [22200]="A mark o<1> Marco having travelled to Coffinwell.",
	[22201]="A mark o<1> Marco having travelled to Snowberia.", [22202]="A simmering lump of freshly foraged lava.", [22203]="A secret scripture about the art of staffcraft.", [22204]="A consignment from Catwright<,> the tip-top whipsmith.",
	[22205]="A high-level scroll about boomeranging.", [22206]="An intermediate scroll about boomeranging.", [22207]="A basic scroll about boomeranging.", [22208]="A knitted muffler that<1>s made to measure for a teeny sanguini.",
	[22209]="A knitted muffler that<1>s made to measure for a pink sanguini.", [22210]="A knitted muffler that<1>s made to measure for a genie sanguini.", [22211]="A meal made with love and many<,> many mushrooms.", [22212]="A wrinkled and rather grubby piece of paper.",
	[22213]="A fashionable flower that<1>s highly sought-after by slimes.", [22214]="A message meant for the boy Bryson from Porth Llaffan.", [22216]="A large lizard with a beard more than a metre long.", [22217]="An examination paper that reads<,> <6>...0%...<9>",
	[22218]="An examination paper that reads<,> <6>...Lion...<9>", [22219]="An examination paper that reads<,> <6>...el 10...<9>", [22220]="A blade that belonged to a battler who was beaten by a beast.", [22221]="A care package from Walter<1>s dear old Ma.",
	[22222]="A little girl<1>s doll beloved by Batkhaan.", [22223]="A piece of paper with a print of a magmalice<1>s paw.", [22224]="A piece of paper with a print of a mega moai<1>s massive frame.", [22225]="A keepsake left behind by Anabella.",
	[22226]="A mythical medicine that mends the maladies of giants.", [22227]="A letter left behind by a pirate captain.", [22228]="A mysterious mass that possesses the power of magic.", [22229]="An enormous gnasher dropped by a drakulord.",
	[22230]="A sure shoe for a horse<1>s hoof.", [22231]="A strange stone that makes miracles happen with heartfelt thanks.", [22232]="The pit of a plum swallowed by a big sea beast.", [22233]="Fluffy stuff left behind by a cloudy foe.",
	[22234]="An itsy-bitsy bottle for collecting witch<1>s wrath.", [22235]="Phew! A pair of pants that exude a powerful pong.", [22246]="A bijou box borne by birds of terrordise.", [22247]="A pretty piece of plumage from a bird of terrordise.",
	[22249]="A rusty and moss-ridden ring.", [22250]="A nugget of knowledge from Barney<1>s ancestors.", [22251]="A bag from Jared for putting top-quality earth in.", [22253]="A bone that makes a melodic yet maudlin sound.",
	[22255]="A golden lubricant left behind by expired exploads.", [22256]="A puff on this will bring the Starflight Express steaming to your aid.", [22257]="Allows the ringer to instantly escape from a tower<,> cave or dungeon.", [22258]="A crystal formed over countless millennia. Alchemise it!",
	[22259]="A ridiculously rare orb of richest red. Alchemise it!", [22260]="A ridiculously rare orb of cornflower blue. Alchemise it!", [22261]="A ridiculously rare orb of buttercup yellow. Alchemise it!", [22262]="A ridiculously rare orb of verdant green. Alchemise it!",
	[22263]="A ridiculously rare orb of deep purple. Alchemise it!", [22264]="A ridiculously rare orb of sparkling silver. Alchemise it!", [22265]="Pop this in your pocket to gain use of the Gigagash ability.", [22266]="Pop this in your pocket to gain use of the Lightning Storm ability.",
	[22267]="Pop this in your pocket to gain use of the Persecutter ability.", [22268]="Pop this in your pocket to gain use of the Zing Stick ability.", [22269]="Pop this in your pocket to gain use of the Serpent<1>s Bite ability.", [22270]="Pop this in your pocket to gain use of the Counter Wait ability.",
	[22271]="Pop this in your pocket to gain use of the Hand of God ability.", [22272]="Pop this in your pocket to gain use of the Hustle Dance ability.", [22273]="Pop this in your pocket to gain use of the Whopper Chop ability.", [22274]="Pop this in your pocket to gain use of the Big Banga ability.",
	[22275]="Pop this in your pocket to gain use of the Gigathrow ability.", [22276]="Pop this in your pocket to gain use of the Shining Shot ability.", [22277]="Pop this in your pocket to gain use of the Miracle Moon ability.", [22278]="Pop this in your pocket to completely avoid critical hits.",
	[22279]="Pop this in your pocket to perform off-the-cuff counterattacks.", [22280]="Pop this in your pocket to gain use of the Wave of Relief ability.", [22281]="Pop this in your pocket to gain use of the Weakening Wave ability.", [22282]="Pop this in your pocket to take tension from battle to battle.",
	[22283]="Pop this in your pocket to steal stuff without lifting a finger.", [22284]="Pop this in your pocket to gain use of the Gritty Ditty ability.", [22285]="Pop this in your pocket to perform two hits per turn sometimes.", [22286]="Pop this in your pocket to gain use of the Solar Flair ability.",
	[22287]="Pop this in your pocket to focus the Fource for you and all your allies.", [22288]="Pop this in your pocket to perform critical hits in times of crisis.", [22289]="Pop this in your pocket to gain use of the Twocus Pocus ability.", [22290]="Pop this in your pocket to gain use of the Gold Rush ability.",
}
-- the description of an item named at the start of a line ("Moonwort bulb, 1 of 2")
ITEM_ID_BY_NAME = nil
function item_desc_of(text)
	if not text or text == "" then return nil end
	if not ITEM_ID_BY_NAME then
		ITEM_ID_BY_NAME = {}
		for id, n in pairs(ITEM_NAMES) do if not ITEM_ID_BY_NAME[n:lower()] then ITEM_ID_BY_NAME[n:lower()] = id end end
	end
	local name = (text:match("^([^,]+)") or text):lower():gsub("%s+$", "")
	local id = ITEM_ID_BY_NAME[name]
	local d = id and ITEM_DESC[id]
	return d and clean_text_g(d) or nil
end
-- What kind of gear an item is, from its number: the game numbers its gear in blocks of a
-- hundred, one block per kind ("copper sword" 20004 is a sword, "oak staff" 20403 a wand)
ITEM_KINDS = {
	[190] = "knife", [191] = "hammer", [200] = "sword", [201] = "fan", [202] = "axe", [203] = "whip",
	[204] = "wand", [205] = "spear", [206] = "staff", [207] = "boomerang", [208] = "claws", [209] = "bow",
	[210] = "shield", [211] = "shield", [212] = "shield", [213] = "shield",
	[121] = "head gear", [122] = "head gear", [124] = "head gear", [125] = "head gear", [126] = "head gear",
	[127] = "head gear", [128] = "head gear", [129] = "head gear",
	[130] = "body armour", [131] = "body armour", [132] = "body armour", [133] = "body armour",
	[134] = "body armour", [135] = "body armour", [136] = "body armour", [137] = "body armour",
	[150] = "arm gear", [151] = "arm gear", [152] = "arm gear",
	[160] = "leg gear", [161] = "leg gear", [162] = "leg gear", [163] = "leg gear",
	[170] = "foot gear", [171] = "foot gear", [173] = "foot gear", [174] = "foot gear",
	[180] = "accessory",
}
-- the kind of the item named at the start of a line, or nil (not gear, or the name says it:
-- "copper sword" is not told "sword" again)
function item_kind_of(text)
	if not text or text == "" then return nil end
	item_desc_of("x")      -- builds ITEM_ID_BY_NAME
	local name = (text:match("^([^,]+)") or text):lower():gsub("%s+$", "")
	local id = ITEM_ID_BY_NAME[name]
	if not id then return nil end
	if name == "falcon knife earring" or name == "falcon knife earrings" then return "accessory" end
	local k = ITEM_KINDS[id // 100]
	if not k then return nil end
	local w = k:match("^(%a+)")
	if name:find(w, 1, true) or (w == "claws" and name:find("claw", 1, true))
		or (w == "head" and name:find("helm", 1, true)) or (w == "body" and name:find("armour", 1, true)) then return nil end
	return k
end
-- Alchemy. The recipe book lives in memory as entries of 0x20 bytes, each pointing at itself
-- plus 4: +4 its number, +6 the item it makes, +8 / +10 / +12 up to three ingredients, +14 how
-- many of each (a nibble each, the first in the lowest).
RECIPE_CACHE = { at = -100000, by = {} }
function recipe_of(id)
	if frame - RECIPE_CACHE.at > 600 or not next(RECIPE_CACHE.by) then
		RECIPE_CACHE.at, RECIPE_CACHE.by = frame, {}
		for _, a in ipairs(find_selfptr(0x02380000, 0x40000, 4, 4000)) do
			local res = u16(a + 6)
			if res >= 1000 and res < 40000 and u16(a + 0x1C) == ((u16(a + 4) + 1) & 0xFFFF) then
				local ings, cnt = {}, u16(a + 14)
				for k = 0, 2 do
					local ing = u16(a + 8 + k * 2)
					local n = (cnt >> (k * 4)) & 0xF
					if ing ~= 0 and ing ~= 0xFFFF and n > 0 then ings[#ings + 1] = { id = ing, n = n } end
				end
				if #ings > 0 then RECIPE_CACHE.by[res] = ings end
			end
		end
	end
	return RECIPE_CACHE.by[id]
end
-- the bag: a header in the save data with the item numbers (2 bytes each) and how many of each
-- (a byte each): +0 points at the numbers (+0x0C), +4 at the counts, +8 is the room (152)
BAG_HEAD = 0x020F5DDC
function bag_head()
	local h = BAG_HEAD
	if u32(h) == h + 0x0C and u32(h + 4) == h + 0x0C + 2 * u32(h + 8) and u32(h + 8) > 0 and u32(h + 8) < 400 then return h end
	for _, a in ipairs(find_selfptr(0x020E0000, 0x40000, 0x0C, 64)) do
		local n = u32(a + 8)
		if n > 0 and n < 400 and u32(a + 4) == a + 0x0C + 2 * n then BAG_HEAD = a return a end
	end
	return nil
end
-- Which page of the bag a list on screen is: its first line is the bag's 1st, 9th, 17th... thing
function bag_page(items)
	if not items or not items[0] or not items[0].text then return nil end
	local h = bag_head()
	if not h then return nil end
	local ids, n = u32(h), u32(h + 8)
	-- (a bag list has how many of each beside it: "Manky mud, 2")
	local name0 = items[0].text:match("^(.-), %d+$")
	if not name0 then return nil end
	local first, total = name0:lower(), 0
	local at = nil
	for k = 0, n - 1 do
		local v = u16(ids + k * 2)
		if v == 0xFFFF then break end
		total = total + 1
		if not at and k % 8 == 0 and ITEM_NAMES[v] and ITEM_NAMES[v]:lower() == first then at = k end
	end
	if not at then return nil end
	return at // 8 + 1, (total + 7) // 8
end
function bag_count(id)
	local h = bag_head()
	if not h then return nil end
	local ids, cnts, n = u32(h), u32(h + 4), u32(h + 8)
	for k = 0, n - 1 do
		local v = u16(ids + k * 2)
		if v == 0xFFFF then break end
		if v == id then return u8(cnts + k) end
	end
	return 0
end
-- what the party carry: each of the four party records has 8 item slots (2 bytes each) at +0x418
function party_count(id)
	local n = 0
	for r = 0, 3 do
		local base = REC0 + r * 0x964 + 0x418
		for k = 0, 7 do
			local v = u16(base + k * 2)
			if v == 0xFFFF then break end
			if v == id then n = n + 1 end
		end
	end
	return n
end
-- "Needs 2 strong medicine, you have 0": what a recipe takes, and how many of each you have,
-- carried by the party and in the bag, as the recipe book shows
function recipe_text(name)
	if not ITEM_ID_BY_NAME then item_desc_of("x") end
	local id = ITEM_ID_BY_NAME and ITEM_ID_BY_NAME[(name or ""):lower()]
	local ings = id and recipe_of(id)
	if not ings then return nil end
	local parts, ready = {}, true
	for _, g in ipairs(ings) do
		local nm = ITEM_NAMES[g.id] or ("item " .. g.id)
		local bag = bag_count(g.id)
		local have = (bag or 0) + party_count(g.id)
		if have < g.n then ready = false end
		parts[#parts + 1] = g.n .. " " .. nm .. ", you have " .. have
	end
	return "Needs " .. table.concat(parts, "; ") .. (ready and ". You can make it." or ".")
end
-- story event spots: map number -> { first chapter, step, last chapter, step, box x1, z1, x2, z2, event }
EVENT_SPOTS = {
	-- the Temple of the Almighty's top floor, story step 1502: the light on the raised platform,
	-- where the fyggs are offered (put in by hand: not in the game's list of event spots)
	[4304] = { {15,2,15,2,-1.5,-2.0,1.5,-6.0,900,0.6,1.6} },
	[200] = { {11,2,11,2,-7.19,-35.95,-23.97,-45.34,302} },
	[406] = { {1,1,19,99,5.06,-10.43,4.06,-11.43,314} },
	[1100] = { {1,3,1,4,3.57,0.44,0.78,-4.05,17} },
	[1300] = { {1,1,4,4,6.69,31.86,-0.90,29.06,22}, {4,5,4,6,6.69,31.86,-0.90,29.06,22} },
	[1500] = { {7,1,7,1,12.37,18.58,9.58,17.38,342} },
	[1900] = { {19,1,19,99,10.77,12.84,7.78,9.54,45} },
	[5101] = { {2,2,2,2,-0.31,18.86,-13.89,10.27,337}, {2,2,2,2,-7.16,2.40,-13.75,-1.50,325}, {2,2,2,2,-10.43,33.07,-17.23,29.07,342}, {2,7,2,7,-3.14,11.08,-20.22,6.69,239}, {4,7,4,99,-3.56,14.12,-9.35,9.53,331} },
	[5700] = { {14,4,14,4,-12.87,-8.00,-20.76,-9.30,314}, {14,4,14,4,-14.37,9.80,-20.67,8.30,45}, {14,4,14,4,12.16,-11.41,11.06,-16.11,45}, {14,4,14,4,-11.15,-11.57,-12.25,-15.97,314}, {14,4,14,4,13.49,-12.23,11.90,-17.42,45}, {14,4,14,4,-10.01,-13.89,-15.31,-15.49,45}, {14,6,14,6,12.99,-13.24,10.19,-14.24,314}, {14,6,14,6,-11.35,-11.62,-12.35,-16.22,314}, {14,6,14,6,13.85,-13.80,10.56,-14.80,314}, {14,6,14,6,-10.69,-14.03,-14.08,-15.03,222} },
	[5701] = { {14,4,14,5,-15.17,10.97,-16.37,9.37,314} },
	[5702] = { {14,6,14,6,-3.28,2.72,-4.28,1.42,28}, {14,6,14,6,3.47,1.74,2.17,0.74,331} },
	-- (with the heights it covers: the Bad Cave's is on the kidnappers' ledge, over the floor
	-- by their door, where walking about does nothing)
	[7901] = { {9,3,9,3,25.25,-1.21,19.66,-3.71,359,2.77,5.37} },
	[8303] = { {12,5,12,5,3.42,7.35,0.13,6.35,80} },
	[9108] = { {19,2,19,99,6.04,3.89,-1.45,2.29,51} },
}

map_code_frame, map_code_val = -1, ""
local function map_code()
	if map_code_frame ~= frame then map_code_frame, map_code_val = frame, cstring(MAPCODE, 12) end
	local c = map_code_val
	if c:match("^%u%d%dM%d%d") then return c end
	return nil
end
local function map_name()
	local n = cstring(MAPNAME, 40)
	-- ("Tower of Trades -???": the room the game has no name for yet)
	-- ("None": a scene with no place, the dream after the Alltrades Abbey inn, said as
	-- "None, inside")
	if printable(n) and clean(n) ~= "None" then return (clean(n):gsub("%s*%-%s*%?+$", "")) end
	return nil
end

-- Playing together (the PC version's sessions), every press reaches the game a few frames late
-- (up to a third of a second) on every PC. WALK_LAG is that wait, in frames, as auto walk measures
-- it (from its first press to the hero starting to move); while auto walk steers, the hero's
-- place is where he will be by the time its presses arrive (WALK_PRED), so it turns and stops in
-- time instead of overshooting, and its waits wait that much longer.
WALK_LAG = WALK_LAG or 0
WALK_PRED = nil
function player_pos_real()
	local p = hero_obj()
	if not inram(p, 0x60) then return nil end
	return s32(p + 0x44) / 4096, s32(p + 0x48) / 4096, s32(p + 0x4C) / 4096
end
local function player_pos()
	if WALK_PRED then return WALK_PRED[1], WALK_PRED[2], WALK_PRED[3] end
	return player_pos_real()
end

-- Unit vectors for "up" and "right" on screen, in world x/z.
local function screen_axes()
	local px, _, pz = player_pos()
	if not px then return 0, -1, 1, 0 end
	local cx, cz = s32(CAMERA) / 4096, s32(CAMERA + 8) / 4096
	local ux, uz = px - cx, pz - cz
	-- (the point the camera looks at, kept just before it: the way the camera faces. The camera
	-- trails behind you and is held back at the edges of a place, so the line from it to you
	-- can be well off the way it looks, and the D-pad goes by the way it looks)
	local tx, tz = s32(CAMERA - 0x48) / 4096, s32(CAMERA - 0x40) / 4096
	if (tx - px) ^ 2 + (tz - pz) ^ 2 < 25 and (tx - cx) ^ 2 + (tz - cz) ^ 2 > 1 then ux, uz = tx - cx, tz - cz end
	-- (and the D-pad goes by the way the place is laid out, not by the camera swinging after
	-- you: in Dourbridge, held up and right walks 45 degrees across the map whichever way the
	-- camera has swung. So the nearest quarter turn: up is north on every map seen so far)
	do
		local a = (math.atan2 or math.atan)(ux, -uz)
		local q = math.floor(a / (math.pi / 2) + 0.5) * (math.pi / 2)
		ux, uz = math.sin(q), -math.cos(q)
		return ux, uz, -uz, ux
	end
	local len = math.sqrt(ux * ux + uz * uz)
	if len < 0.01 then return 0, -1, 1, 0 end
	ux, uz = ux / len, uz / len
	return ux, uz, -uz, ux
end
function screen_axes_g() return screen_axes() end

local function steps(n, word)
	n = math.floor(math.abs(n) + 0.5)
	if n == 0 then return nil end
	return n .. (n == 1 and " step " or " steps ") .. word
end

local function directions_to(tx, tz)
	local px, _, pz = player_pos()
	if not px then return "unknown" end
	local ux, uz, rx, rz = screen_axes()
	local dx, dz = tx - px, tz - pz
	local fwd, right = dx * ux + dz * uz, dx * rx + dz * rz
	if math.sqrt(dx * dx + dz * dz) < 1.2 then return "right next to you" end
	local a = steps(fwd, fwd >= 0 and "up" or "down")
	local b = steps(right, right >= 0 and "right" or "left")
	if a and b then
		if math.abs(fwd) >= math.abs(right) then return a .. ", " .. b else return b .. ", " .. a end
	end
	return a or b or "right next to you"
end

-- Doors and exits: the game keeps a list of the current map's warp boxes. Each is 0x70 bytes:
-- +0 kind (0 = exit to the surrounding area, 1 = door into a building), +4 max x/y/z,
-- +0x10 min x/y/z, +0x1C id of the map it leads to. Pointer at 0x020FB474, count at 0x020FB478.
WARP_PTR, WARP_COUNT = 0x020FB474, 0x020FB478
local learned = {}          -- names of places reached through exits, learned as you travel
local people = {}           -- who people are, learned when you talk to them
local searched_load = {}
local events_done_load = {}
local function learn_name(id, name)
	if learned[id] == name then return end
	learned[id] = name
	local f = io.open(PLACES_FILE, "a")
	if f then f:write(string.format("%d|name|0|0|%s\n", id, name)) f:close() end
end
-- places the game gives no useful name to
EXIT_NAMES = { [4107] = "stairs up to the Great Hall",       -- Observatory level 2, where Apus Major is
               [4109] = "archway into the Observatory" }       -- the round hall inside level 3
-- names for one exit in one place: "where you are (first 6 letters of the map code)|where it goes"
EXIT_NAMES_AT = {
	["X01M01|4103"] = "Stairs to tree 1",      -- Observatory level 1-2 outside: the stairs up to level 3 (Exterior 3)
	["X01M02|4104"] = "Stairs to tree 2",      -- Observatory level 3 outside (map X01M02): the stairs up to Exterior 4
	-- the Realm of the Almighty: the steps each side of the temple door go into the same hall as
	-- the door (the door is the easy way in)
	["X03M02|4303"] = "side steps into the Temple of the Almighty, the same hall as its door",
	["X03M03|4304"] = "stairs up to the temple's top floor, the way on",
	["X03M03|4302"] = "way back out to the square in front of the temple",
	-- Gittingham Palace, the rooms off the grounds: the stairs up, and the way down to the
	-- Oubliette, sealed by a shining barrier until King Godwyn is beaten
	["C04M06|407"] = "stairs up to level 2",
	-- the Realm of the Mighty's outside: each way in named for the part it leads into, and where
	["X04M00|4408"] = "way into L2, Interior 2, up on the ledge above the doors",
	["X04M12|4400"] = "way back out to the walled garden",
	["X04M11|4400"] = "way out, south, to the outside high up, by the top of the long vine",
	["X04M11|4409"] = "way down to L3, into Goreham-Hogg's big room",
	["X04M04|4400"] = "way back outside, to the Starflight Express",
	["X04M04|4407"] = "door into Interior 1-C, L1's other part",
	["X04M04|4405"] = "way down to B1, Interior 1-A",
	["X04M04|4406"] = "way down to B2, Interior 1-B",
	["X04M04|4408"] = "stairs up to L2, Interior 2, from L1's upper part",
	["X04M00|4409"] = "way into L3, Interior 3, high up",
	["X04M00|4410"] = "way into L4, Interior 4, higher still",
	["X04M00|4411"] = "way into L5, Interior 5, near the top",
	["X04M00|4412"] = "way into the room off the walled garden, at the bottom of the long vine",
	["X04M00|4413"] = "way into L6, Interior 7, at the top, by the long vine",
	["C04M01|400"] = "front door, out to the palace entrance",
	["C04M04|403"] = "door back to the West part",
	["C04M04|402"] = "door back to the East part",
	["C04M06|8701"] = "way down to the Oubliette, sealed by a shining barrier until King Godwyn is beaten",
	["M08M05|1808"] = "stairs down to the secret shop, in the item shop's shut-off back room (the shop's upper door outside, with the Ultimate Key)",
}
-- names for one door in one place, as for exits above
DOOR_LABELS_AT = { ["T01|9001"] = "tower door, it opens with the Bow party trick",
	-- Dourbridge's item shop: its back room, with the door up to the bridge and the stairs down to
	-- the secret shop, is shut off from the shop; it is reached by the upper door outside, which
	-- the Ultimate Key opens
	-- the Starflight Express' front carriage: its back door says Mountain Pass (where the train
	-- once lay) but leads to carriage 3
	["S14M01|5101"] = "door to the back carriage",
	-- Gittingham Palace: the throne room door, which Goresby-Purrvis guards
	["C04|409"] = "door to the throne room, guarded by Goresby-Purrvis",
	["C04|407"] = "door into level 2's walled in middle walkway, with stairs up to level 3",
	["X04|4404"] = "left door, into L1, Interior 1: the way in",
	["X04M02|4419"] = "door back into Disc 5, at the top of the roof",
	["X04M22|4423"] = "middle door, into the palace at the summit: the way on",
	["X04M22|4424"] = "door high up, to the palace's top floor, where Corvus is (you get there from inside)",
	["X04M12|4400"] = "door out to the front, the right door of the two: the shortcut back towards the Starflight, it opens from this side",
	-- (open once you have been out through it from the room behind it)
	["X04|4412"] = function()
		local ok, l = pcall(door_lock, u16(MAPID), door_gids_at(6.2, -20.0, 0.6))
		if ok and l then return "right door, locked: you open it from inside later, as a shortcut" end
		return "right door, the shortcut, open now: into the room off the walled garden, and through it to the garden"
	end,
	["X04|6401"] = "door back into the Starflight Express",
	["S14M01|4504"] = "door out of the train, onto the Observatory's top floor",
	["M08M05|1800"] = "door up to the bridge, in the shop's shut-off back room; that is reached by the shop's upper door outside, which opens with the Ultimate Key" }
-- names for exits told apart by where they are, for maps with several exits that the game's
-- names cannot tell apart ("exit outside" three times on Tywll Cave's 2nd floor):
-- map code (first 6 letters) -> { x, z, name }, the nearest within 3 steps
EXIT_NAMES_XY = {
	X04M01 = { { -2.9, -44.1, "way back into L6, at the foot of the ladder: the way on, back in at the bottom" },
	           { 6.1, -44.9, "way back into L6, upstairs, north east" } },
	X04M22 = { { -7.8, -75.4, "way into the palace, up on the west side, on the ledge by the top door" },
	           { 7.0, -75.4, "way into the palace, up on the east side, on the ledge by the top door" },
	           { 0.0, -50.0, "exit back down to Disc 7" } },
	X04M13 = { { 9.5, -31.5, "exit outside, north east, upstairs: the way on, to the blue stairs and Hootingham-Gore" },
	           { -0.3, 4.2, "exit outside, south, to the red vine and its blue chest" },
	           { 19.1, -14.5, "exit back out to the top of the long vine, east" } },
	X04M10 = { { 11.2, 8.9, "way down to L3, the nearer one, by the south entrance" },
	           { 14.0, -15.1, "way down to L3, north east corner" },
	           { 13.0, 17.5, "way out, south east, to the ledge outside" },
	           { -15.0, 17.0, "way out, south west, to the ledge outside" } },
	X04M04 = { { -13.4, -29.0, "door into Interior 1-C, on top of the raised block west of the fork" },
	           { -25.9, -28.4, "door into Interior 1-C, far west" },
	           { -20.1, -38.4, "door into Interior 1-C, north west" },
	           { -15.2, -45.0, "door into Interior 1-C, north, high up" },
	           { -27.9, -9.4, "way down to B1, Interior 1-A, the lower one" },
	           { -30.7, -15.5, "way into B1, Interior 1-A, the upper one" } },
	X04M00 = { { 6.0, -28.5, "way into L3, Interior 3, the lower of its two, high up" },
	           { 10.4, -33.0, "way into L3, Interior 3, the upper of its two" },
	           { -0.5, -34.3, "way into L4, Interior 4, the east one of its two, higher still" },
	           { -4.7, -37.0, "way into L4, Interior 4, the west one of its two, higher still" } },
	C04M09 = { { 0.2, 10.5, "way back down to the top of the palace grounds, where Goresby-Purrvis stood" } },
	C04M08 = { { 0.0, 1.7, "stairs down to level 2's middle walkway, the way round to the ramparts and level 2's middle door" },
	           { 6.3, -3.4, "stairs down to level 2's north side, in the walled off part of level 3 with the bookshelves; the main part of level 3 does not reach them" },
	           { -7.4, 8.1, "way out onto the raised middle of the palace grounds, west side, up towards the throne room" },
	           { 7.4, 8.2, "way out onto the raised middle of the palace grounds, east side, up towards the throne room" } },
	C04M06 = { { -10.6, 11.9, "way out to the palace grounds' west yard" },
	           { 10.7, 12.0, "way out to the palace grounds' east yard" },
	           { 1.6, -19.0, "stairs up to level 2, to the room behind its middle door" },
	           { 12.1, -8.7, "stairs up to level 2, by the healing light" } },
	C04M07 = { { 6.5, -8.4, "stairs up to level 3's walled off bookshelf room (recipes), which leads nowhere else" },
	           { 0.0, 2.0, "stairs up to level 3, in the middle" },
	           { 8.6, -3.6, "stairs down to level 1, by the healing light" },
	           { -0.1, -13.3, "stairs down to level 1's middle, by the priest and the way down to the Oubliette" },
	           { 0.0, 14.5, "door out south, onto the palace grounds' walkway, the way round to the ramparts" },
	           { -13.5, -3.0, "way out west, onto the west rampart" },
	           { 13.5, -3.0, "way out east, onto the east rampart, towards the seed of skill chest" } },
	C04M04 = { { -10.6, 4.3, "stairs up to North level 2's west side, which does not reach the bookshelf" },
	           { 10.6, 4.3, "stairs up to North level 2's east side, where the bookshelf is" } },
	C04M05 = { { 0.8, 5.2, "hole in the floor in the middle: drop through it, down into the walled middle of the North part, among its six chests" },
	           { -13.0, 6.3, "stairs down to the North part's west half" },
	           { 12.8, 6.4, "stairs down to the North part's east half" },
	           { -21.0, 16.2, "door out onto the outer west rampart, which leads only to the roof chest" } },
	C04 = { { -10.4, 7.1, "passage on the ground, into the west room off the palace grounds" },
	        { 10.6, 7.1, "passage on the ground, into the east room off the palace grounds" },
	        { -11.4, -4.5, "passage up on the west rampart, into level 2" },
	        { 11.4, -4.5, "passage up on the east rampart, into level 2" } },
	M07 = { { 14.2, -16.65, "door to the north east house, where the slime is" },
	        { 16.8, -16.7, "stairs down to the cellar, beside the north east house" },
	        { 0.5, -1.56, "doorway by the big stone tree" },
	        { -2.0, 22.5, "way back down to the Heights of Loneliness" } },
	M07M01 = { { 0.92, 7.73, "door out to Zere Rocks" } },
	M07M05 = { { 6.85, 8.17, "way out to Zere Rocks" } },
	M07M06 = { { 2.0, 4.6, "stairs up to Zere Rocks" } },
	D07 = { { 0.0, -23.7, "cave entrance, north, into floor 1" }, { 0.0, 5.0, "way back south, to the Mountain Hut" } },
	D07M01 = { { 0.0, 15.0, "way out, south, back outside" }, { 0.5, -19.0, "way on, north, up to floor 2" } },
	D07M02 = { { 3.5, 33.0, "way back down to floor 1, south" }, { -14.5, 7.0, "vine up to floor 3" } },
	D07M03 = { { 0.8, -9.1, "first hole, into a cave, to the kitty litter chest" },
	           { -18.3, -7.8, "hole by the kitty litter chest, back into the cave" },
	           { -5.1, -19.25, "door at the end of the long vine, on to floor 6" },
	           { 4.15, 2.33, "vine down to floor 2" } },
	D07M04 = { { 6.0, 22.0, "way back out to floor 3" }, { -17.0, -6.0, "way on, west, through the cave" } },
	D07M05 = { { -1.0, 9.0, "way out to the ledge with the kitty litter chest" }, { 8.0, -7.0, "way back east, through the cave" } },
	D07M06 = { { 4.0, 9.0, "way back to floor 3" }, { -16.3, -6.8, "way on, west up the stairs, to floor 7" } },
	D07M07 = { { 15.5, -17.0, "way back to floor 6" }, { -8.0, 21.0, "way on, south, outside" } },
	D07M08 = { { 5.5, 0.0, "way back to floor 1" } },
	D07M09 = { { -6.5, -3.4, "way back in, to floor 7" }, { 4.15, -11.7, "stairs up to Zere Rocks" } },
	-- The Bad Cave (D09): two entrances; the left one is the way in for the story
	D09 = { { -1.59, -13.53, "cave entrance, left, the way in, to the kidnappers' table" },
		{ 7.57, -13.92, "cave entrance, right, to the kidnappers' door" } },
	D09M01 = { { 13.78, 19.81, "way out, back outside, left entrance" }, { 25.71, 21.37, "way out, back outside, right entrance" },
		{ 27.99, -2.83, "through the kidnappers' door, down into the caves" }, { 16.07, -8.46, "hole, east, down into the caves" },
		{ 2.39, -31.87, "way back down into the caves" }, { -3.30, -31.97, "way back down into the caves" },
		{ -10.05, -31.72, "way on, west, through a side room, to floor 1's far side" },
		{ -16.32, -32.16, "way back east, through the side room" }, { -29.43, -18.53, "way on, west, down to B1" } },
	D09M02 = { { -32.18, -3.22, "way out, west end, up to floor 1, toward B1" }, { -25.38, -3.29, "way out, west, up to a chest nook on floor 1" },
		{ 10.23, 17.78, "way back up the hole to floor 1" }, { 21.71, 28.52, "way back through the kidnappers' door to floor 1" } },
	D09M03 = { { 10.02, 12.22, "way back east, to floor 1" }, { 0.61, 17.01, "way on, west, to floor 1's far side" } },
	D09M04 = { { 41.59, 12.25, "way back up to floor 1" }, { -24.29, -12.5, "way on, down to B2" } },
	D09M05 = { { -26.66, 42.15, "way back up to B1" }, { -2.9, -38.52, "way on, north, to the boss" } },
	D09M06 = { { 0.0, 21.66, "way back to B2" } },
	D06M01 = { { -4.0, -6.7, "cave mouth under the ledge, into the 1st floor" },
	           { -21.0, -11.8, "stairs down to the cave mouth, into the 1st floor" },
	           { -22.6, -15.7, "west cave mouth on the ledge, to the 2nd floor and on to Lleviathan" },
	           { -3.3, -15.6, "east cave mouth on the ledge, to a side part of the 2nd floor" } },
	D06M02 = { { 14.6, 27.3, "exit outside, under the ledge" },
	           { -2.5, 31.4, "exit outside, to the steps up from the shore" },
	           { -1.8, -17.4, "opening into a side cave, north" },
	           { -10.1, -24.0, "opening up the stairs into a side cave, north west" } },
	D06M03 = { { 3.2, 17.9, "exit back to the 1st floor" }, { -6.7, 16.4, "exit back to the 1st floor" } },
	D06M04 = { { 19.2, 24.0, "exit outside, to the east end of the ledge" },
	           { -7.2, 29.0, "exit outside, to the west end of the ledge" },
	           { 22.1, -11.4, "stairs down to the far side of the cave, the way on" } },
	D06M05 = { { 11.7, 32.7, "exit back into the 2nd floor" },
	           { 5.5, -24.3, "stairs up to Cuddiedig Cliff, where Lleviathan is" } },
	-- the Tower of Trades: seven floors, then the Ceremonial Chamber
	T01M01 = { { -12.5, -15.7, "stairs up to the 2nd floor, north west" },
	           { 12.5, -15.7, "stairs up to the 2nd floor, north east" },
	           { 0.0, 19.5, "exit outside, to the tower door" } },
	T01M02 = { { 4.0, -4.5, "stairs up to the 3rd floor, in the middle" },
	           { -13.2, -11.6, "stairs down to the 1st floor, north west" },
	           { 13.2, -11.6, "stairs down to the 1st floor, north east" } },
	T01M03 = { { 3.2, 0.2, "stairs down to the 2nd floor" },
	           { -11.3, -13.6, "stairs up to the 4th floor, north west" } },
	T01M04 = { { -13.6, -11.0, "stairs down to the 3rd floor, north west" },
	           { 13.45, 11.0, "stairs up to the 5th floor, south east" } },
	T01M05 = { { 11.0, 13.4, "stairs down to the 4th floor, south east" },
	           { 1.0, -9.5, "stairs up to the 6th floor, north" } },
	T01M06 = { { 0.0, -7.3, "stairs down to the 5th floor" },
	           { 0.0, -2.2, "stairs up to the 7th floor, in the middle" } },
	T01M07 = { { 0.0, 0.4, "stairs down to the 6th floor" },
	           { 0.0, -21.0, "shining gate to the Ceremonial Chamber, where the boss is, north" } },
	T01M08 = { { 0.0, 9.0, "exit back to the 7th floor" } },
	-- Gleeba's Mirage Mahal: floor 1 (the ground floor), floor 2, and floor 3, the dome on the
	-- roof; the outside part has the front terrace (by floor 2's south door) and the roof
	C02 = { { 0.0, -17.1, "Mirage Mahal's main door, into floor 1" },
	        { -10.6, -28.7, "Mirage Mahal's upper door, west, into floor 2" }, { 10.6, -28.7, "Mirage Mahal's upper door, east, into floor 2" } },
	C02M02 = { { 10.9, 0.0, "stairs up to floor 2, east" }, { -10.8, 0.0, "stairs up to floor 2, west" } },
	C02M04 = { { -4.8, -29.0, "way down into the dried-up well" } },
	C02M05 = { { 10.0, 3.1, "stairs down to floor 1, east" }, { -9.8, 2.6, "stairs down to floor 1, west" },
	           { 0.0, 6.3, "stairs up to floor 3, the dome" },
	           { 14.0, 13.3, "way out to the front terrace, east" }, { -14.0, 13.4, "way out to the front terrace, west" },
	           { 14.2, 3.0, "stairs up to the roof, east" }, { -14.2, 3.0, "stairs up to the roof, west" } },
	C02M01 = { { 0.0, -27.0, "south door into the dome, floor 3" },
	           { 0.0, -34.9, "north door into the dome, to the room with the red chest" },
	           { 10.5, -29.0, "way back in from the terrace to floor 2, east" }, { -10.5, -29.0, "way back in from the terrace to floor 2, west" },
	           { 10.6, -33.0, "stairs down from the roof to floor 2, east" }, { -10.6, -33.0, "stairs down from the roof to floor 2, west" } },
	C02M07 = { { 0.0, 6.8, "south door out to the roof" }, { 0.0, -6.2, "north door out to the roof" },
	           { 0.0, 3.0, "stairs down to floor 2" } },
	C02M15 = { { 0.0, -5.2, "jump into the well, down to the Plumbed Depths" } },
	-- the Plumbed Depths (D08), under Gleeba: B1's upper part, through the ghost king's room
	-- (in by its roof, out by its south door) to B1's lower part, up the ladder to the stairs
	-- down to B2, down the ladder in B2's hole to B3, where the Queen and the boss are
	D08M02 = { { 1.4, 12.2, "way back up to the dried-up well" }, { 1.4, -15.2, "way on, north, into B1" } },
	D08M03 = { { -16.0, 15.5, "way back south, to the start" },
	           { 0.6, -0.9, "stairs up onto the roof of the ghost king's room, and down into it, the way on" },
	           { -3.5, -17.1, "stairs down to B2, the way on, at the top of the ladder" } },
	D08M04 = { { 1.7, -5.7, "stairs back up to the roof" } },
	D08M07 = { { -13.2, 4.8, "stairs down, west, to the graves and a chest" } },
	D08M08 = { { 14.0, -1.0, "stairs back up to the jail" } },
	D08M05 = { { 1.9, 17.9, "stairs back up to B1" } },
	-- Swinedimples Academy (M11): the grounds, the school hall and corridor to the west, the
	-- main building (floors 1 and 2, the chapel behind it, a small room on its roof), and the
	-- dormitory to the east (the cafeteria, floors 2 and 3)
	M11 = { { 0.0, 39.5, "way out of the Academy, to the fields" } },
	M11M01 = { { -38.2, 36.0, "way out to the Academy grounds" } },
	M11M02 = { { -25.5, -7.0, "way east, to the main building" }, { -38.0, 13.5, "way west, to the school hall" } },
	M11M03 = { { 0.0, 20.4, "front door, out to the Academy grounds" },
	           { -5.0, -14.0, "stairs up to floor 2, west" }, { 5.0, -14.0, "stairs up to floor 2, east" } },
	M11M04 = { { 0.0, -15.0, "way out of the chapel, to the main building" } },
	M11M05 = { { -7.0, -14.2, "stairs down to floor 1, west" }, { 7.0, -14.2, "stairs down to floor 1, east" },
	           { 1.2, -14.5, "stairs up to the small room on the roof" } },
	M11M06 = { { 0.0, -0.5, "stairs down to the main building, floor 2" } },
	M11M07 = { { 3.5, -8.0, "stairs up to the dormitory, floor 2" }, { 3.0, 12.5, "way out to the Academy grounds" } },
	M11M08 = { { 1.5, -7.8, "stairs down to the cafeteria" }, { 4.5, -5.4, "stairs up to floor 3" } },
	D13M01 = { { 12.2, -17.4, "stairs down to B2, the way on" }, { 18.0, 21.0, "stairs back up to the Academy, by the grave" } },
	D13M02 = { { 19.1, -16.7, "stairs back up to B1" }, { 4.2, 9.6, "open door in the wall past the beds, to the classroom, where the boss is" } },
	D13M03 = { { 4.1, 12.8, "way back out to B2" } },
	M11M09 = { { 0.5, 0.6, "stairs down to the dormitory, floor 2" }, { 0.0, 5.2, "way out, onto the grounds' upper level by the dormitory" } },
}
-- ladders that lead to another floor though the game counts them as part of this one (the
-- Plumbed Depths' ladder down the hole on B2 takes you to B3): map code -> { x, z, height of
-- the end you start at, name }. They are listed with the exits; the other end is left out.
LADDER_EXITS = {
	D08M05 = { { 0.0, -7.2, 0.5, "ladder down the hole to B3, the way on" } },
	D08M06 = { { 0.0, 14.0, 0.1, "ladder back up to B2" } },
}
-- names for doors told apart by where they are, as for exits above
DOOR_NAMES_XY = {
	C04M07 = { { 0.0, -6.3, "middle door, behind a shining barrier until King Godwyn is beaten: the way down to the Oubliette" } },
	C02M02 = { { 0.0, 26.3, "main door, out to Gleeba" }, { 0.0, -6.0, "door north, to the back hall with the way down to the dried-up well" },
	           { -14.2, -13.1, "side room door, west" }, { 14.2, -13.0, "side room door, east" } },
	C02M03 = { { -14.1, -13.5, "door back to floor 1's hall" }, { 14.1, -13.5, "door back to floor 1's hall" } },
	C02M04 = { { 0.0, -7.0, "door back to floor 1's hall" } },
	C02M05 = { { 0.0, 16.7, "door south, out to the front terrace" },
	           { -10.1, -12.5, "west room door" }, { 10.1, -12.5, "east room door" } },
	C02M06 = { { -10.2, -13.6, "door back to floor 2's hall" }, { 10.1, -13.7, "door back to floor 2's hall" } },
	C02M01 = { { 0.0, -23.0, "door from the front terrace into floor 2" } },
	D08M03 = { { -2.3, 5.0, "ghost king's room, south door" }, { -8.6, -11.1, "purple door to the jail" } },
	D08M04 = { { -2.5, 5.0, "south door, out to B1's lower part, the way on" } },
	D08M07 = { { 3.5, 8.6, "door back out to B1" } },
	M11 = { { 21.0, 21.0, "dormitory door, to the cafeteria" }, { 21.2, 11.0, "dormitory's upper door, to floor 3" },
	        { 0.0, -1.6, "main building's front door" }, { -18.5, 15.6, "school hall door" },
	        { 0.0, 32.6, "Academy gate" }, { -2.3, -7.3, "door into the small room on the main building's roof" } },
	M11M01 = { { -38.2, 14.0, "door to the corridor and the main building" } },
	M11M03 = { { -25.4, -7.0, "door west, to the corridor and the school hall" }, { 0.0, -12.0, "chapel door, north" } },
	M11M06 = { { -3.2, 4.6, "door out onto the main building's roof" } },
}
-- places whose exit names are written for each floor's own code, never borrowed from the file
-- the floors share
OWN_FLOOR_NAMES = { C04 = true }
function door_name_xy(x, z)
	local saved = EXIT_NAMES_XY
	EXIT_NAMES_XY = DOOR_NAMES_XY
	local ok, nm = pcall(exit_name_xy, x, z)
	EXIT_NAMES_XY = saved
	return ok and nm or nil
end
function exit_name_xy(x, z)
	-- (by the floor's own code first: the file's can be shared by several floors)
	local here = here_map_code()
	local list = here and EXIT_NAMES_XY[here:sub(1, 6)]
	if not list then
		local own = here
		here = map_code()
		list = here and EXIT_NAMES_XY[here:sub(1, 6)]
		-- (not another floor of a place whose names go by each floor's own code)
		if list and own and OWN_FLOOR_NAMES[own:sub(1, 3)] and here:sub(1, 6) ~= own:sub(1, 6) then list = nil end
	end
	-- (the outside of a place, "M07M0000" in memory: listed under its bare code, "M07")
	if not list then
		local m = MAPIDS[u16(MAPID)]
		list = m and EXIT_NAMES_XY[m[1]]
	end
	if not list then return nil end
	local best, bd = nil, 9
	for _, e in ipairs(list) do
		local d = (e[1] - x) ^ 2 + (e[2] - z) ^ 2
		if d < bd then best, bd = e[3], d end
	end
	return best
end
function exit_name_here(id)
	local own = here_map_code()
	if own and EXIT_NAMES_AT[own:sub(1, 6) .. "|" .. id] then return EXIT_NAMES_AT[own:sub(1, 6) .. "|" .. id] end
	local here = map_code()
	-- (not another floor of a place listed in OWN_FLOOR_NAMES: Gittingham Palace's floors all
	-- share the file C04M01, and the throne room's way down was called the entrance hall's
	-- front door)
	if here and own and OWN_FLOOR_NAMES[own:sub(1, 3)] and here:sub(1, 6) ~= own:sub(1, 6) then return nil end
	return here and EXIT_NAMES_AT[here:sub(1, 6) .. "|" .. id]
end
-- the door into a named room of a building: "Princess" is the Princess's room
ROOM_DOOR_NAMES = { Princess = "Princess's room door", Throneroom = "throne room door" }
function room_door_label(room)
	if ROOM_DOOR_NAMES[room] then return ROOM_DOOR_NAMES[room] end
	-- "Lv 2, Northern Tower Throneroom": the room's own name after the floor
	room = room:gsub("^Lv %d+, *", ""):gsub("^B%d+, *", "")
	if ROOM_DOOR_NAMES[room] then return ROOM_DOOR_NAMES[room] end
	room = room:gsub("Throneroom", "throne room"):lower()
	if room:match("^b%d+$") then return "basement door" end
	if room:match("^lv %d+$") then return "upstairs door" end
	if room:match("^b%d") or room:match("^lv") then return "door" end
	return room .. " door"
end
-- a building's floors as the map list names them, "Inn Lv 1", "Inn Lv 2", "Inn B1": the way in
-- is just the inn, the others are its floors ("Inn, floor 2", "Inn, basement"). (Not a
-- dungeon's "Tower of Trades - Lv 1", which is a floor of its own.)
function tidy_floor(name, door)
	if not name or name:find(" %- Lv") or name:match("^Lv ") or name:match("^Interior") then return name end
	if door and name:match(".+ Lv 1$") then return (name:gsub(" Lv 1$", "")) end
	return (name:gsub("(.+) Lv (%d+)$", "%1, floor %2"):gsub("(.+) B1$", "%1, basement"))
end
-- the Realm of the Mighty's parts all share its name ("exit to Realm of the Mighty"): say which
-- floor, as the game's own place names do ("L4, Interior 4"), so the walkthrough can name them
X04_FLOORS = { [4400] = "outside", [4404] = "L1, Interior 1", [4405] = "B1, Interior 1-A", [4406] = "B2, Interior 1-B",
	[4407] = "L1's other part, Interior 1-C", [4408] = "L2", [4409] = "L3", [4410] = "L4", [4411] = "L5",
	[4412] = "the room off the walled garden", [4413] = "L6",
	[4403] = "the stairs of light", [4414] = "Disc 1", [4416] = "Disc 2", [4417] = "Disc 3", [4418] = "Disc 4", [4419] = "Disc 5", [4420] = "Disc 6", [4421] = "Disc 7",
	[4422] = "the outside of the palace at the summit", [4423] = "the palace at the summit", [4424] = "the palace's top floor, where Corvus is" }
local function door_name(id, kind)
	if kind == 0 and exit_name_here(id) then return exit_name_here(id) end
	local cur = MAPIDS[u16(MAPID)]
	local curc = ((cur and cur[1]) or map_code() or "")
	if X04_FLOORS[id] and curc:sub(1, 3) == "X04" and (kind == 0 or not DOOR_LABELS_AT[curc:sub(1, 6) .. "|" .. id]) then
		local f = X04_FLOORS[id]
		if f == "outside" then return kind == 1 and "door outside" or "exit outside" end
		return (kind == 1 and "door to " or "exit to ") .. f
	end
	local m = MAPIDS[id]
	local name = (m and m[2]) or learned[id]
	if name and (not m or #m[1] > 3) then name = tidy_floor(name, kind == 1) end
	-- Dourbridge's rooms under its bridge: "Item shop on Right Under Bridge" is the item shop,
	-- under the bridge on the right
	local under = nil
	if name then
		local base, side = name:match("^(.-) on (%a+) Under Bridge$")
		if base then name, under = base, "under the bridge on the " .. side:lower() end
	end
	if under then
		local r = door_name_plain(id, kind, name)
		return r and (r .. ", " .. under) or nil
	end
	-- the open field between towns shares its name with the town (Angel Falls): say what it is
	if kind == 0 and id >= 20000 and id < 30000 and not (m and m[2]) then
		-- (a field with a name of its own, "Zere Region", is called that)
		local an = m and AREAS[m[1]:sub(1, 3)]
		name = "the open field"
		if an then
			local town = false
			for c, v in pairs(AREAS) do if v == an and c:match("^[MC]") then town = true end end
			if not town then name = an end
		end
	end
	if not name and m and kind == 0 then name = AREAS[m[1]:sub(1, 3)] end
	if not name and kind == 0 and id >= 20000 and id < 30000 then name = "the open field" end
	if kind == 0 and EXIT_NAMES[id] then return EXIT_NAMES[id] end
	if kind == 0 then
		local here = map_code()
		if name and m and here and m[1]:sub(1, 3) == here:sub(1, 3) and name:match("^Lv %d") then return "passage" end
		-- the game's part names ("Exterior", "Interior - Lv 1") mean nothing on their own:
		-- in another area say the area ("exit to Mountain Pass"), in this one say "outside"
		local room = name and name:match("^Interior.- %- (.+)$")
		-- (a floor in parts, Tywll Cave's "Lv 1-01" and "Lv 1-02": which floor, which part)
		local fl, part = nil, nil
		if room then fl, part = room:match("^Lv (%d+)%-0?(%d+)$") end
		if fl then
			local ord = ({ "1st", "2nd", "3rd" })[tonumber(fl)] or (fl .. "th")
			return "exit to the " .. ord .. " floor" .. (tonumber(part) > 1 and (", part " .. part) or "")
		end
		if room then
			local l = room_door_label(room):gsub(" door$", "")
			if l ~= "door" then return "exit to " .. (l:gsub("^upstairs$", "upstairs")) end
		end
		-- a castle's own floors ("Interior", "Interior Lv 3"): which floor
		if name and m and here and m[1]:match("^C") and m[1]:sub(1, 3) == here:sub(1, 3) then
			if name == "Interior" then return "exit to the ground floor" end
			local lv = name:match("^Interior Lv (%d+)$")
			if lv then return "exit to the " .. (({ "1st", "2nd", "3rd" })[tonumber(lv)] or (lv .. "th")) .. " floor" end
		end
		if name and m and (name:match("^Exterior") or name:match("^Interior") or name:match("^Lv %d")) then
			if here and m[1]:sub(1, 3) == here:sub(1, 3) then
				if name:match("^Exterior") then return "exit outside" end
				-- (the Quarantomb's shrine to "Interior -": the way in)
				if name:match("^Interior") then return "exit inside, to " .. (AREAS[m[1]:sub(1, 3)] or "the next room") end
			elseif AREAS[m[1]:sub(1, 3)] then
				name = AREAS[m[1]:sub(1, 3)]
			end
		end
		return name and ("exit to " .. name) or "exit"
	end
	if m and m[1]:match("^R0") then name = "Quester's Rest" end        -- the inn's own maps
	do
		local mm = MAPIDS[u16(MAPID)]
		local dn = DOOR_LABELS_AT[((mm and mm[1]) or map_code() or ""):sub(1, 6) .. "|" .. id]
		if type(dn) == "function" then local okd, v = pcall(dn) dn = okd and v or nil end
		if dn then return dn end
	end
	-- a part of a building with a name of its own after the dash ("Interior Lv 2 - Princess",
	-- "Interior Lv 2 - Barracks"): that room's name
	local room = name and name:match("^Interior.- %- (.+)$")
	if room then return room_door_label(room) end
	if name and m[1]:match("^C") then
		-- a castle's floors: "Interior" is the ground floor, "Interior Lv 3" the third
		local lv = name:match("^Interior Lv (%d+)$")
		if lv then
			local ord = ({ "1st", "2nd", "3rd" })[tonumber(lv)] or (lv .. "th")
			return "castle door to the " .. ord .. " floor"
		end
		if name == "Interior" then return "castle door to the ground floor" end
	end
	-- another part of the building you are in: the game's own part names ("Lv 1-2") mean nothing
	local here = map_code()
	if name and m and here and m[1]:sub(1, 3) == here:sub(1, 3) then
		if name:match("^Lv %d") or name:match("^Interior %- Lv") then name = nil
		elseif name:match("^Exterior") then return "door outside" end
	end
	-- a door out to another area's part ("Exterior 4" from the Starflight Express): the area
	if name and m and (name:match("^Exterior") or name:match("^Interior")) and AREAS[m[1]:sub(1, 3)] then
		return "door to " .. AREAS[m[1]:sub(1, 3)]
	end
	-- a way down with no door of its own: just its name ("Well", "Cave")
	if name == "Well" or name == "Cave" then return name end
	return name and (name .. " door") or "door"
end
door_name_g = door_name
-- (a door or exit to a room with its name already tidied)
function door_name_plain(id, kind, name)
	if kind == 0 then
		if name == "Basement" then return "stairs down to the basement" end
		return "exit to " .. name:gsub("^%u", string.lower)
	end
	return name .. " door"
end
function door_gimmick_near(x, z, id, y0, y1)
	local base, n = u32(0x020FB480), u32(0x020FB484)
	if n == 0 or n > 200 or not inram(base, n * 0x74) then return id == nil end
	for k = 0, n - 1 do
		local g = base + k * 0x74
		-- (asked with the exit's heights: only a door at that height; the Gortress' tower has
		-- the cells' door at the bottom right under the way in at the top)
		local gy = s32(g + 0x0C) / 4096
		if u32(g + 4) == 2 and math.abs(s32(g + 8) / 4096 - x) < 2 and math.abs(s32(g + 0x10) / 4096 - z) < 2
			and (not y0 or (gy > y0 - 1 and gy < y1 + 0.5)) then
			-- (asked with a map: only a door that leads there)
			-- (also says where the door itself stands)
			if id == nil or u16(g + 0x30) == id then return true, s32(g + 8) / 4096, s32(g + 0x10) / 4096 end
		end
	end
	return false
end
doors_cache = { frame = -1000, id = -1, list = nil, town = nil, town_frame = -1000 }
local function doors()
	-- the doors of a map do not move: look them up again only now and then
	local id = u16(MAPID)
	if doors_cache.list and doors_cache.id == id and frame - doors_cache.frame < 60 then return doors_cache.list end
	local list = doors_raw()
	-- (just after a battle the map's exits are not back yet: "No exits nearby" for a moment)
	if #list == 0 and doors_cache.list and #doors_cache.list > 0 and doors_cache.id == id
		and (in_battle() or frame - (battle_seen_frame or -1000) < 300) then return doors_cache.list end
	if stairs_mark then pcall(stairs_mark, list) end
	doors_cache.list, doors_cache.id, doors_cache.frame = list, id, frame
	return list
end
function doors_raw()
	local list = {}
	local base, n = u32(WARP_PTR), u32(WARP_COUNT)
	if n > 64 or not inram(base, n * 0x70) then return list end
	for k = 0, n - 1 do
		local S = base + k * 0x70
		local kind = u32(S)
		local x1, z1 = s32(S + 4) / 4096, s32(S + 12) / 4096
		local x0, z0 = s32(S + 16) / 4096, s32(S + 24) / 4096
		if kind <= 1 and x1 >= x0 and z1 >= z0 then
			-- an exit with a real door in front of it that leads to the same place is a door
			-- (otherwise it would be listed twice, once in each list)
			local ey0, ey1 = s32(S + 0x14) / 4096, s32(S + 8) / 4096
			if kind == 0 and door_gimmick_near((x0 + x1) / 2, (z0 + z1) / 2, u16(S + 0x1C), ey0, ey1) then kind = 1 end
			-- the thin side of the box is the way through it
			local nx, nz = 0, 1
			if (x1 - x0) < (z1 - z0) then nx, nz = 1, 0 end
			local label = door_name(u16(S + 0x1C), kind)
			local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
			if kind == 0 then label = exit_name_xy(cx, cz) or label
			else label = door_name_xy(cx, cz) or label end
			local has, gx, gz = door_gimmick_near(cx, cz, nil, ey0, ey1)
			if label == "door" and not has then
				label = "entrance"      -- a way in with no door, such as a well or a trapdoor
			end
			local e = { label = label, x = cx, z = cz, kind = kind, id = u16(S + 0x1C), nx = nx, nz = nz,
			            x0 = x0, x1 = x1, z0 = z0, z1 = z1, y0 = s32(S + 0x14) / 4096, y1 = s32(S + 8) / 4096 }
			-- an exit that is about as wide as it is deep (the top of a stairway) has no front:
			-- walk straight into it
			if kind == 0 then
				local w, dd = x1 - x0, z1 - z0
				if math.max(w, dd) < 1.5 * math.min(w, dd) then e.nx, e.nz = nil, nil end
			end
			-- a door standing in front of the exit box: the door is where you walk to, and the way
			-- in is from the door's side, through it, into the box
			if kind == 1 and gx then
				local ddx, ddz = gx - cx, gz - cz
				local dl = math.sqrt(ddx * ddx + ddz * ddz)
				if dl > 0.3 and dl < 2.5 then
					e.x, e.z, e.nx, e.nz, e.facing = gx, gz, ddx / dl, ddz / dl, true
					e.wx, e.wz = cx, cz
				end
			end
			list[#list + 1] = e
		end
	end
	-- ways in that a story scene opens and the game keeps out of its list of exits
	local ok, now = pcall(story_now)
	for _, se in ipairs(STORY_EXITS[u16(MAPID)] or {}) do
		if ok and now and now >= se.from and (not se["until"] or now < se["until"]) then
			list[#list + 1] = { label = se.label, x = se.x, z = se.z, kind = 0, id = se.id,
			                    x0 = se.x - 0.8, x1 = se.x + 0.8, z0 = se.z - 0.8, z1 = se.z + 0.8, y0 = se.y, y1 = se.y + 2, story_exit = true }
		end
	end
	return list
end
OBS_HALL = { [4105] = true, [4505] = true }
OBS_ROOMS = { [4106] = true, [4506] = true }
function observatory_doors(list)
	local id = u16(MAPID)
	if OBS_ROOMS[id] then
		for _, e in ipairs(list) do
			if e.kind == 1 then
				if e.label:find("second door out", 1, true) then e.label = "door to the next room"
				else e.label = "door back to the main hall" end
				-- (the other rooms' doors: no way to them from in here)
				e.hide_away = true
			elseif e.kind == 0 then e.hide_away = true end
		end
		return
	end
	if not OBS_HALL[id] then return end
	-- the ways in on the hall's upper floor, up its stairs: the one straight ahead is the big
	-- room behind the hall (Apus Major's, with the stairs down and two chests)
	for _, e in ipairs(list) do
		if e.kind == 0 and (e.id == 4107 or e.id == 4507) then
			e.label = "way into the big room behind the hall, up the hall's stairs, where Apus Major is"
		elseif e.kind == 0 and OBS_ROOMS[e.id] then
			e.label = "way into a room on the " .. (e.x < 0 and "left" or "right") .. ", up the hall's stairs"
		end
	end
	local sides = { left = {}, right = {}, ahead = {} }
	for _, e in ipairs(list) do
		if e.kind == 1 and e.z < 20 then
			local side = e.x < -1.5 and "left" or e.x > 1.5 and "right" or "ahead"
			table.insert(sides[side], e)
		end
	end
	local ords = { "1st", "2nd", "3rd", "4th", "5th", "6th" }
	for side, t in pairs(sides) do
		-- nearest the way in (the south, high z) first
		table.sort(t, function(a, b) return a.z > b.z end)
		for k, e in ipairs(t) do
			local what = (e.label or ""):gsub("^door to ", "")
			if what == "door" or what == "" then what = nil end
			local name
			if side == "ahead" then name = (#t > 1 and (ords[k] .. " door straight ahead") or "door straight ahead")
			else name = (ords[k] or (k .. "th")) .. " door on the " .. side end
			e.label = name .. (what and (", " .. what) or "")
			e.obs_named = true
		end
	end
end
-- map id -> { from story step (chapter * 100 + step), x, z, height, map it leads to, name }
STORY_EXITS = {
	-- Swinedimples Academy: after Fred runs off at midnight, stairs open at Sir Sternivus
	-- Swinedimple's grave, east of the main building, down into the Old School (you come back
	-- up at 20.86, -9.43, just south of them)
	[2100] = { { from = 1205, x = 20.86, z = -11.4, y = 0.5, id = 8301, label = "stairs down into the Old School, at the founder's grave" } },
}

-- Your own marks, saved per map in dq9-access-places.txt, one per line:  mapcode|mark|x|z|label
local places = {}
local function load_places()
	local f = io.open(PLACES_FILE, "r")
	if not f then return end
	for line in f:lines() do
		local code, kind, x, z, label = line:match("^([^|]+)|([^|]+)|([^|]+)|([^|]+)|(.*)$")
		if code and kind == "name" and tonumber(code) then learned[tonumber(code)] = label end
		if code and kind == "npc" then
			-- (learned before the mod named these: the Quarantomb's statues)
			local bx, by = label:match('^something that says "There appears to be an? ([%a%s]-) on the ([%a%s]-)"$')
			if bx then label = (by == "wand" and "statue's wand" or by) .. " with a " .. bx end
			people[code] = label
		end
		if code and kind == "searched" then searched_load[code] = true end
		if code and kind == "eventdone" then events_done_load[code] = true end
		if code and kind == "mark" and tonumber(x) and tonumber(z) then
			places[#places + 1] = { code = code, kind = kind, x = tonumber(x), z = tonumber(z), label = label }
		end
	end
	f:close()
end
local function add_place(code, kind, x, z, label)
	places[#places + 1] = { code = code, kind = kind, x = x, z = z, label = label }
	local f = io.open(PLACES_FILE, "a")
	if f then
		f:write(string.format("%s|%s|%.2f|%.2f|%s\n", code, kind, x, z, label))
		f:close()
	end
end

local function map_key(code) return code and code:sub(1, 6) or "" end
local function place_key() return map_key(map_code()) .. "#" .. u16(MAPID) end
-- which map you are on, for things picked or walked to: the code in memory is the map file's,
-- which some places share between floors (every floor of the Tower of Trades says T01M01), so
-- with the map's own number
function here_code() local c = map_code() return c and (c .. "#" .. u16(MAPID)) or nil end
-- the map's own code where the map list knows it (the floor, not the shared file)
function here_map_code() local m = MAPIDS[u16(MAPID)] return (m and #m[1] >= 6 and m[1]) or map_code() end

-- The screen fades through the DS master brightness register; while it is fading the player is
-- walking through a door, not into a wall. If this BizHawk build cannot read hardware registers
-- the check simply says "not fading".
local brightness_ok = true
local function fading()
	if not brightness_ok then return false end
	local ok, v = pcall(function() return memory.read_u16_le(0x0400006C, "ARM9 System Bus") end)
	if not ok or type(v) ~= "number" then brightness_ok = false return false end
	return v ~= 0
end

local cur_code, code_changed_frame = nil, -1000
local settled = nil       -- the map we last announced: { code, label }
local pending = nil       -- a map change that is still loading
local near_door = nil     -- the door the player was last standing close to

-- "Angel Falls, Inn": the town name, then the building from the game's own map list
local function room_name()
	local m = MAPIDS[u16(MAPID)]
	if m and m[1]:match("^R0") and m[2] then
		-- the Quester's Rest: "Lobby Interior 1" is the lobby
		return "Quester's Rest " .. (m[2]:gsub(" Interior %d+$", ""):gsub(" Interior$", ""))
	end
	if m and #m[1] > 3 and m[2] and not m[2]:match("^M%d") then
		local base, side = m[2]:match("^(.-) on (%a+) Under Bridge$")
		if base then return base .. ", under the bridge on the " .. side:lower() end
		return tidy_floor(m[2], true)
	end
	return nil
end
local function track_map()
	local code = map_code()
	if not code then return end
	code = code .. "#" .. u16(MAPID)
	local x, _, z = player_pos()
	if not x then return end
	if code ~= cur_code then
		cur_code, code_changed_frame = code, frame
		if not settled or map_key(code) .. (code:match("#%d+$") or "") ~= map_key(settled.code) .. (settled.code:match("#%d+$") or "") then
			pending = { sx = x, sz = z, door = near_door }
		end
	end
	if pending then
		-- The player is moved to the new map a little after the map code changes; wait for the jump.
		local jumped = math.abs(x - pending.sx) > 1 or math.abs(z - pending.sz) > 1
		local waited = frame - code_changed_frame
		if ((jumped or not settled) and not fading() and waited > 30 and map_name()) or waited > 150 then
			local label = map_name() or "somewhere new"
			-- going in through a door: say which building, if the game's map list names it
			local d = pending.door
			local room = room_name()
			-- (the same name twice, as the game writes it and as its map list does: "Tower of
			-- Trades - L1" and "Tower of Trades - Lv 1": once, "Tower of Trades, floor 1")
			local function norm(x) return (x:lower():gsub("lv%s*", "l"):gsub("[%s%-]", "")) end
			if room and map_name() and norm(room) == norm(map_name()) then
				label = map_name():gsub(" %- Lv? ?(%d+)$", ", floor %1")
			elseif room and map_name() and room:sub(1, #(map_name():gsub(" %- .*$", ""))) == map_name():gsub(" %- .*$", "") then
				-- (the map list's name already says the place: "Heights of Loneliness, outside",
				-- not "Heights of Loneliness - L7, Heights of Loneliness, outside")
				label = room
			elseif room and map_name() then
				label = room == map_name() and room or (map_name() .. ", " .. room)
			elseif d and d.kind == 1 then
				-- (out through a door to a place the map list names apart from the game's area name:
				-- out of the Tower of Trades onto Newid Isle is "Tower of Trades, outside")
				local mm = MAPIDS[u16(MAPID)]
				if mm and #mm[1] == 3 and mm[2] and map_name() and mm[2] ~= map_name() then
					label = mm[2] .. ", outside"
				else
					local dn = d.label ~= "door" and d.label:gsub(",.*$", ""):gsub(" door$", "") or "inside"
					-- (a door out to the place itself, "Bloomingdale door" out of the workshop:
					-- "Bloomingdale", not "Bloomingdale, Bloomingdale")
					if dn ~= label then label = label .. ", " .. dn end
				end
			elseif d and d.kind == 0 and map_name() and (d.label == "exit" or d.label == "exit to the open field") then
				learn_name(d.id, map_name())       -- the exit had no name: now we know where it goes
			end
			if (not settled or label ~= settled.label) and not (label:find("^somewhere new") and not map_name()) then queue(label) end
			settled = { code = code, label = label }
			pending, near_door = nil, nil
		end
	elseif frame % 5 == 0 then
		near_door = nil
		for _, d in ipairs(doors()) do
			if math.abs(d.x - x) < 3 and math.abs(d.z - z) < 3 then near_door = d end
		end
		if not near_door and town_doors then
			for _, d in ipairs(town_doors()) do
				if math.abs(d.x - x) < 3 and math.abs(d.z - z) < 3 then near_door = d end
			end
		end
	end
end

------------------------------------------------------------------------------ nearby --------
local selected = 0
local nearby = {}

-- A person is known by the map and the spot the game placed them at, so the name you learn by
-- talking to them sticks even when they wander about.
local function npc_key(o)
	local r = u32(o + 0x0C)
	if not inram(r, 0x20) then return nil end
	if not map_code() then return nil end
	return place_key() .. ":" .. math.floor(s32(r + 0x10) / 4096 + 0.5) .. ":" .. math.floor(s32(r + 0x18) / 4096 + 0.5)
end

-- What the townspeople look like, from the game's own character pictures (data/ani/n001a.spr ...).
-- The letter after the number is a colour variant; "g" is the ghostly version.
NPC_LOOKS = {
	n001 = "man in a straw hat", n002 = "young woman in a dress", n003 = "stout man with a beard",
	n004 = "old woman in a headscarf and apron", n005 = "old man with a walking stick",
	n006 = "old woman with glasses", n007 = "big man in a horned helmet", n008 = "stout man in a cap",
	n009 = "man in a red coat", n010 = "minstrel with a lute", n011 = "man in a bandana",
	n012 = "old man with a white beard and a red cap", n013 = "woman in an apron", n014 = "boy",
	n015 = "little girl with a bow", n016 = "priest", n017 = "nun", n018 = "bearded man in a wide straw hat",
	n019 = "sailor in a striped shirt", n020 = "blonde woman in green", n021 = "dancer",
	n022 = "lady in a pink gown", n023 = "old man in black with a red bow tie", n024 = "cook",
	n025 = "king", n026 = "nobleman in a green robe", n027 = "lady in a blue gown", n028 = "soldier",
	n029 = "royal guard", n030 = "maid", n031 = "woman warrior with a spear",
	n032 = "woman in red with a shield", n033 = "martial artist in green", n034 = "hooded man",
	n035 = "woman in a purple cloak", n036 = "bald man with a beard", n037 = "stout man in a green coat",
	n039 = "angel, young man", n040 = "angel, woman with teal hair", n041 = "angel, bearded man",
	n042 = "angel, elder in a robe", n043 = "angel with a ponytail", n044 = "angel in purple",
	n045 = "angel in purple", n046 = "angel, blonde woman", n047 = "angel, child",
	n048 = "angel, woman with blue hair", n049 = "skeleton in a coat", n050 = "knight in dark armour",
	n051 = "warrior in red armour", n052 = "man in an orange robe", n053 = "woman in an orange dress",
	n054 = "stout man in green", n055 = "bald man in a yellow robe", n056 = "man in a blue robe",
	n057 = "woman with a red headband", n058 = "old man in a grey hat", n059 = "old woman in green",
	n060 = "boy in a teal cap", n061 = "girl in yellow", n062 = "man in a striped robe",
	n063 = "man with a red headband", n064 = "woman in white with a red headband",
	n065 = "old warrior with a grey beard", n066 = "old man in a red waistcoat",
	n067 = "woman in a long orange dress", n068 = "sailor in a blue waistcoat",
	n069 = "woman in a yellow dress", n070 = "old man with a long white beard",
	n071 = "blonde woman in white", n072 = "girl in a tribal outfit", n073 = "woman with pink pigtails",
	n074 = "boy with white hair", n075 = "girl in an orange dress", n076 = "old man in a purple robe",
	n077 = "man in a purple coat", n078 = "woman in a purple dress", n079 = "stout man in a red coat",
	n080 = "student in a red jacket", n081 = "student with spiky hair",
	n082 = "student, girl with blonde pigtails", n083 = "student, girl with a headband",
	n084 = "student with glasses", n085 = "student, girl with teal hair",
	n088 = "stout man in a brown coat", n089 = "man in a brown robe",
	n092 = "bald old man with a white beard", n095 = "shirtless man", n096 = "cat", n097 = "dog",
	n098 = "cow", n099 = "horse", n100 = "little floating spirit", n101 = "girl in a swimsuit",
	n102 = "skeleton", n103 = "skeleton", n104 = "sheep", n106 = "stone statue",
	n107 = "stone statue of a woman", n108 = "stone statue of a stout man",
	n109 = "stone statue of an old man", n110 = "stone statue of a man",
	n111 = "stone statue of a woman", n112 = "stone statue of a child",
	n113 = "stone statue of a man in a hat", n114 = "stone statue of a cat",
	n300 = "woman in a blue dress and apron", n301 = "woman in a yellow dress and apron",
	n302 = "woman with blue hair in a red dress", n303 = "winged woman with white hair",
	n304 = "fish", n305 = "alchemy pot", n306 = "woman in a green robe",
	n900 = "stout man in purple and gold", n901 = "bishop", n902 = "soldier in green",
	n903 = "young man in green", n904 = "young woman in a pink dress",
	n905 = "nobleman in a green robe", n906 = "king", n907 = "old woman in a headscarf and apron",
	n908 = "big man in a horned helmet", n909 = "nun", n910 = "boy",
	n911 = "bearded man in a wide straw hat", n912 = "stout man in blue",
	n913 = "old man with a walking stick", n916 = "blonde woman in green", n919 = "cat",
	n925 = "woman with blue hair in a red dress",
}
function npc_look(model)
	local desc = NPC_LOOKS[model:sub(1, 4)]
	if not desc then return nil end
	if model:sub(5, 5) == "g" then desc = "ghostly " .. desc end
	return desc
end

-- names for particular people and things: their place and position (as in dq9-access-places.txt)
OBJECT_NAMES = {
	["X01M04#4104:0:-3"] = "Tree",             -- Observatory level 4 outside: where you offer benevolessence to Yggdrasil
	["X01M05#4105:2:3"] = "Portal keeper",     -- Observatory level 1-1: the Celestrian by the portal down to the Protectorate
}
-- the name for a person or thing: its own position, or one step either way (positions are rounded)
function object_name(key)
	if OBJECT_NAMES[key] then return OBJECT_NAMES[key] end
	local place, x, z = key:match("^(.*):(%-?%d+):(%-?%d+)$")
	if not place then return nil end
	x, z = tonumber(x), tonumber(z)
	for k, name in pairs(OBJECT_NAMES) do
		local p2, x2, z2 = k:match("^(.*):(%-?%d+):(%-?%d+)$")
		if p2 == place and math.abs(tonumber(x2) - x) <= 1 and math.abs(tonumber(z2) - z) <= 1 then return name end
	end
	return nil
end
-- Named people, from the game's own talk files (data/scenario/<area><chapter>.gp2: one message
-- file per person, numbered like the person's placement; the name the game shows when they speak).
-- By area (the first three letters of the map code) and the person's number.
NPC_NAMES = {
	C01 = { [10] = "Ricki", [38] = "Maisie", [39] = "Queen Schott", [45] = "King Schott", [46] = "Princess Simona", [70] = "Angus", [72] = "Earnan", [112] = "Colonel MacDuff", [114] = "Yore", [115] = "Maeve", [116] = "Calhoun", [119] = "Branton", [120] = "Claude", [122] = "Alison", [128] = "Rufus", [129] = "Cosette", [131] = "King Schott", [133] = "Princess Simona", [209] = "Hamish", [211] = "Julia", [212] = "Bill", [215] = "Gulliver", [216] = "Malinda", [217] = "Kalvin" },
	C02 = { [104] = "Misslei", [200] = "Drak", [210] = "Brunhild", [211] = "Fry", [212] = "Peregrine", [214] = "Duff", [215] = "Ruki", [216] = "Walter", [217] = "Mehdik", [219] = "Applaudia", [220] = "Nivia", [221] = "Afan", [223] = "Pluvius" },
	C04 = { [10] = "Aquila", [11] = "King Godwyn", [12] = "Lieutenant Hootingham-Gore", [13] = "Lieutenant Goresby-Purrvis", [14] = "Lieutenant Goresby-Purrvis", [200] = "Supreme Sage" },
	D03 = { [0] = "Wight Knight", [7] = "Princess Simona", [116] = "Maeve", [117] = "Calhoun", [120] = "Princess Simona" },
	D04 = { [29] = "Dr Phlegming" },
	D06 = { [0] = "Elios" },
	D07 = { [11] = "Christopher Collapsus", [12] = "Ardaz Nayuls", [202] = "Odval", [203] = "Muunokhoi" },
	D08 = { [202] = "Drak", [207] = "Al Capinne", [209] = "Sellma" },
	D09 = { [35] = "Marion", [61] = "Tyrantula" },
	D13 = { [18] = "Fred", [21] = "Sir Sternivus Swinedimple", [47] = "Sir Sternivus Swinedimple", [48] = "Vena" },
	D14 = { [26] = "Serena", [101] = "Dr Earlybird" },
	D16 = { [101] = "Greygnarl", [200] = "Unscrupulus Maximus" },
	F24 = { [44] = "Patty" },
	F57 = { [200] = "Unscrupulus Maximus" },
	H02 = { [1] = "Gus" },
	H03 = { [1] = "Timmy", [2] = "Enid" },
	H04 = { [1] = "Eric", [2] = "Derek" },
	H05 = { [1] = "Nicholas" },
	H06 = { [1] = "Woody" },
	H08 = { [1] = "Baabara", [2] = "Selwyn" },
	H09 = { [1] = "Barney" },
	H10 = { [1] = "Herman" },
	H11 = { [1] = "Chris Cringle" },
	H12 = { [1] = "Prancer", [2] = "Dancer", [3] = "Graham the Bird" },
	H14 = { [1] = "C. Nile" },
	H17 = { [1] = "Shanice" },
	H18 = { [1] = "Myrrhia", [2] = "King Considerate" },
	H19 = { [1] = "Cephalgernon", [2] = "Fickser" },
	H20 = { [1] = "Skully", [2] = "Billy Bones", [3] = "Jolly Roger" },
	M01 = { [7] = "Ivor", [8] = "Hugo", [16] = "Mayor Litlun", [21] = "Patty", [22] = "Godfrey", [97] = "Winnston", [98] = "Erinn", [99] = "Aquila", [100] = "Dr Slimon", [102] = "Chanterelle", [104] = "Veginia", [105] = "Sootheslime", [106] = "Questelle", [204] = "Edwinn" },
	M02 = { [10] = "Alanna", [15] = "Petra", [18] = "George", [23] = "Jared", [26] = "Wellard", [27] = "Harmony" },
	M03 = { [25] = "Mayor Laria", [26] = "Catarrhina", [29] = "Dr Phlegming", [32] = "Catarrhina", [35] = "Dodger", [36] = "Dr Phlegming", [37] = "Dr Phlegming", [98] = "Dr Phlegming", [200] = "Earnest", [201] = "Jade", [202] = "Lionel", [203] = "Doug", [204] = "Mrs Tofferton", [206] = "Dominique" },
	M05 = { [1] = "Jona", [2] = "Bryson", [3] = "Mayor Bryce", [51] = "Glitzy" },
	M07 = { [21] = "Rocky" },
	M08 = { [18] = "Colden", [24] = "Buster" },
	M09 = { [17] = "Pete", [23] = "Mayor Daff", [31] = "Mayoress Daff", [35] = "Marion", [39] = "Randolph", [40] = "ghost", [51] = "Meowser", [53] = "Sister Cindy", [60] = "Dusty", [76] = "Wallace", [77] = "Christina", [78] = "Rayne", [79] = "Bert" },
	M10 = { [22] = "Batzorig", [27] = "Batkhaan", [28] = "Sarantsatsral", [100] = "Larstastnaras", [101] = "Chuluun", [102] = "Enkh", [103] = "Phoebe", [208] = "Conner" },
	M11 = { [1] = "Headmaster", [18] = "Fred", [50] = "Itchy", [51] = "Archie", [52] = "Boomer", [53] = "Kylie", [54] = "Max", [55] = "Marco", [56] = "Alchemilla", [57] = "Buckler", [58] = "Mrs Mallet", [59] = "Klaus", [60] = "Paulo", [61] = "Bumbles", [62] = "Toadie", [63] = "Fanny", [64] = "Mr Whippy", [65] = "Cecil", [66] = "Lance", [67] = "Madame Couteau" },
	M12 = { [5] = "Charlene", [15] = "Mayor Doffish", [16] = "Wallace", [31] = "Forger", [100] = "Kevo", [101] = "Stasha", [102] = "Scarface", [104] = "Hordy", [107] = "Clare Voyant", [108] = "Mayor Doffish" },
	M13 = { [23] = "Kelly", [100] = "Skye" },
	R01 = { [90] = "Ginny", [98] = "Erinn", [99] = "Pavo", [100] = "Krak Pot", [202] = "Sellma", [203] = "Patty", [205] = "Erinn", [206] = "Patty", [208] = "Erinn", [209] = "Ginny", [210] = "Patty", [211] = "Sellma" },
	R02 = { [90] = "Ginny", [98] = "Erinn", [99] = "Pavo", [100] = "Krak Pot", [202] = "Sellma", [203] = "Patty", [208] = "Erinn", [210] = "Patty", [211] = "Sellma" },
	R03 = { [90] = "Ginny", [98] = "Erinn", [99] = "Pavo", [100] = "Krak Pot", [202] = "Sellma", [203] = "Patty", [208] = "Erinn", [210] = "Patty", [211] = "Sellma" },
	R04 = { [90] = "Ginny", [98] = "Erinn", [99] = "Pavo", [100] = "Krak Pot", [202] = "Sellma", [203] = "Patty", [208] = "Erinn", [210] = "Patty", [211] = "Sellma" },
	R05 = { [101] = "Prince Princeton", [102] = "Princess Princessa", [103] = "Alena", [104] = "Kiryl", [105] = "Borya", [106] = "Meena", [107] = "Maya", [108] = "Torneko", [109] = "Ragnar", [110] = "Bianca", [111] = "Nera", [112] = "Debora", [113] = "Milly", [114] = "Carver", [115] = "Ashlynn", [116] = "Kiefer", [117] = "Maribel", [118] = "Jessica", [119] = "Angelo", [120] = "Yangus", [121] = "King Trode", [122] = "Morrie", [123] = "Fleurette" },
	S01 = { [7] = "Ivor", [101] = "Ivor", [200] = "Pauline" },
	S02 = { [3] = "Flame Tang" },
	S03 = { [4] = "Romeo" },
	S04 = { [1] = "Dirk" },
	S05 = { [1] = "Jona", [3] = "Mayor Bryce" },
	S06 = { [16] = "Nergui", [22] = "Batzorig", [29] = "Khoonbish", [201] = "Tuya" },
	S07 = { [201] = "Lieutenant Goreham-Hogg", [203] = "Sterling", [211] = "Digby" },
	S10 = { [12] = "Victor" },
	S11 = { [1] = "Batzorig", [2] = "Khoonbish", [3] = "Bayarmaa" },
	S12 = { [3] = "Catwright" },
	S13 = { [2] = "Wallace", [3] = "Serena", [5] = "Charlene" },
	S14 = { [2] = "Stella", [203] = "Sterling" },
	T02 = { [2] = "Nodoph" },
	X01 = { [99] = "Aquila", [133] = "Columba", [139] = "Apus Major" },
	X02 = { [17] = "Jack of Alltrades", [24] = "Cribber", [100] = "Brusque Lee", [101] = "Grandmaster Wun Tun Punch", [104] = "Tom Foolery", [105] = "Windy" },
	X03 = { [6] = "Celestria", [139] = "Apus Major", [140] = "Stella", [203] = "Sterling" },
	X04 = { [201] = "Lieutenant Goreham-Hogg", [202] = "Lieutenant Hootingham-Gore", [203] = "Lieutenant Goresby-Purrvis", [204] = "Corvus", [205] = "Corvus" },
	X05 = { [133] = "Columba", [139] = "Apus Major", [203] = "Sterling", [204] = "Stella", [205] = "Apus Major" },
}
-- the person's name from the table above: the map's area and the number in their placement record
-- someone who is something else for part of the story (Marion, after the Bad Cave: only her
-- doll, by the grave in her garden)
-- (and someone only named here: the prisoner in Coffinwell's well, behind the door the Ultimate
-- Key opens, who gives quest 11, The Not-So-Great Escape)
NPC_STORY_NAMES = { M09 = { [35] = { map = 1906, from = 904, to = 904, name = "Marion's doll, by the grave" } },
	M03 = { [205] = { map = 1313, from = 0, to = 99999, name = "prisoner locked in the cell, who has a side quest; the door opens with the Ultimate Key" } } }
function npc_game_name(o)
	local r = u32(o + 0x0C)
	if not inram(r, 0x20) then return nil end
	local c = map_code()
	local sn = c and NPC_STORY_NAMES[c:sub(1, 3)]
	sn = sn and sn[u8(r)]
	if sn and u16(MAPID) == sn.map then
		local now = story_now()
		if now >= sn.from and now <= sn.to then return sn.name end
	end
	local t = c and NPC_NAMES[c:sub(1, 3)]
	return t and t[u8(r)]
end
-- story models that are things, not characters
STORY_THINGS = { s097 = "shiny object" }
-- What each thing is, from the game's talk files (dq9-access-objects.lua): by area and the number
-- in its placement record, sometimes by story chapter (the talk files are lettered A, B ... by
-- chapter). "-" is a spot that only says a door is locked.
pcall(dofile, DIR .. "dq9-access-objects.lua")
function obj_label(o)
	if not OBJ_LABELS then return nil end
	local r = u32(o + 0x0C)
	if not inram(r, 0x20) then return nil end
	local c = map_code()
	if not c then return nil end
	local t = OBJ_LABELS[c:sub(1, 3)] or (c:sub(1, 1) == "F" and OBJ_LABELS.F)
	local e = t and t[u8(r)]
	if type(e) ~= "table" then return e end
	local now = string.char(64 + math.max(1, math.min(26, story_now() // 100)))
	local best, bl, first, fl = nil, nil, nil, nil
	for L, v in pairs(e) do
		if L <= now and (not bl or L > bl) then best, bl = v, L end
		if not fl or L < fl then first, fl = v, L end
	end
	return best or first
end
-- the boss of where you are, from the story guide
function boss_name()
	local c = map_code()
	if not c or not GUIDE then return nil end
	local area = c:sub(1, 3)
	for _, g in ipairs(GUIDE) do
		if g.boss and g.areas then
			for _, a in ipairs(g.areas) do if a == area then return g.boss end end
		end
	end
	return nil
end
SPECIAL_MODELS = { ["M07:z000a"] = "slime" }
-- story models that are scenery, not people: left out of the lists (s132, the fire bowls each
-- side of the Gortress' throne)
STORY_SCENERY = { ["S07:s132"] = true }
local function characters()
	local list = {}
	local n = u32(OBJ_COUNT)
	if n > 64 then return list end
	local px, _, pz = player_pos()
	for i = 0, n - 1 do
		local o = u32(OBJ_TABLE + 4 * i)
		if inram(o, 0x70) then
			local m = u32(o + 0x08)
			local model = inram(m, 12) and cstring(m + 4, 8) or ""
			-- story characters (models s001, s025 ...) are built differently: their position
			-- is further into the object
			local story = model:match("^s%d%d%d") ~= nil
			-- a boss waiting to be talked to (b006a, the Ragin' Contagion) is built like a story
			-- character
			local boss = model:match("^b%d%d%d") ~= nil
			if boss then story = true end
			-- someone the place's script puts on a model of its own, placed like a story
			-- character (Zere Rocks' slime, in the north east house)
			local special = SPECIAL_MODELS[(map_code() or ""):sub(1, 3) .. ":" .. model]
			if special then story = true end
			local x, z
			if story then x, z = s32(o + 0x64) / 4096, s32(o + 0x6C) / 4096
			else x, z = s32(o + 0x24) / 4096, s32(o + 0x2C) / 4096 end
			local far = math.abs(x) > 1000 or math.abs(z) > 1000       -- parked off the map
			-- (or parked at exactly -100, -100: the Krak Pot at the Quester's Rest before Erinn
			-- hands it over)
			if math.abs(x + 100) < 0.01 and math.abs(z + 100) < 0.01 then far = true end
			if not far and not (px and math.abs(x - px) < 0.05 and math.abs(z - pz) < 0.05) then
				-- people are drawn from a character sprite (n001a ...); signs, statues and the
				-- like have none
				local person = model:match("^%l%d%d%d") ~= nil and not boss
				local key = npc_key(o)
				local label = key and people[key]
				-- a person the game has a name for: that name, even before you talk to them
				local gname = (person or story) and npc_game_name(o)
				-- (a story character always: a name learned from what was said there before is
				-- someone else's, "Stella" said on the train for Sterling standing there now)
				if gname and (not label or label:find("^someone who says") or story) then label = gname end
				local look = person and not story and npc_look(model)
				if not person and label then
					if label:find("reads the sign", 1, true) then label = "sign"
					else label = label:gsub("^someone who says", "something that says") end
				end
				-- a thing: what the game's own words say it is (unless you have read it already)
				local skip = false
				if not person and not story then
					local tl = obj_label(o)
					if tl == "-" then skip = true
					elseif tl and (not label or label:find("^something")) then label = tl end
				end
				-- (a game name learned by mistake for someone standing next to its owner)
				if label and not gname and person and key and people[key] == label then
					local c = map_code()
					local t = c and NPC_NAMES[c:sub(1, 3)]
					local bare = label:gsub("%s+$", "")
					if t then for _, v in pairs(t) do if v == bare then label = nil break end end end
				end
				-- only names are kept for people; what they said is not part of the label
				if person and label and label:find("^someone who says") then label = nil end
				if special then
					label = special
				elseif boss then
					label = (gname or boss_name() or "the boss") .. ", the boss"
				elseif story and label and label ~= gname then label = label .. ", story character" end
				label = label or look
				if key and object_name(key) then label = object_name(key) end
				-- some story models are things to pick up, not people (the lost ring in the grass)
				local sthing = story and STORY_THINGS[model:sub(1, 4)]
				if skip or STORY_SCENERY[(map_code() or ""):sub(1, 3) .. ":" .. model:sub(1, 4)] then
					-- (left out)
				elseif sthing then
					list[#list + 1] = { label = sthing, x = x, z = z, obj = o, key = key, thing = true, item = true, posoff = 0x64 }
				else
				-- signs and statues face one way (+0x34, 0x10000 to a turn; 0 faces +z): the side
				-- they can be read from
				list[#list + 1] = { label = label or (story and "story character" or person and "someone" or "something"),
				                    x = x, z = z, obj = o, key = key, thing = not person and not boss, boss = boss or nil, story = story, posoff = story and 0x64 or nil,
				                    fy = s32(o + (story and 0x68 or 0x28)) / 4096,
				                    rot = (not person and not story) and u16(o + 0x34) or nil }
				end
			end
		end
	end
	-- an unnamed spot right where a person stands (the talk spot behind a counter): the person
	-- is already on the list
	local out = {}
	for _, c in ipairs(list) do
		local dup = false
		if c.thing and c.label == "something" then
			for _, d in ipairs(list) do
				if not d.thing and math.abs(d.x - c.x) < 0.5 and math.abs(d.z - c.z) < 0.5 then dup = true break end
			end
		end
		if not dup then out[#out + 1] = c end
	end
	return out
end

-- Things you can search (cupboards, pots, barrels, chests ...): the map's list of "gimmicks".
-- Each is a small box with a kind number; doors are kind 2 and are already in the door list.
GIMMICK_PTR, GIMMICK_COUNT = 0x020FB480, 0x020FB484
local searched = searched_load  -- things you have already opened or looked in, kept in the places file
-- A chest the map lists but the game has not put out (Gerzuun's, against the slanting rock on
-- the first floor): you can walk right through its spot, so once you have stood on it, it is
-- left out of the list for the rest of the session.
NOT_THERE = {}
GIMMICK_NAMES = { [0] = "pot or barrel", [1] = "treasure chest", [5] = "cupboard", [6] = "barrel", [8] = "bookshelf", [9] = "ladder" }
-- Ladders (kind 9): one marker at each end, the same spot at two heights (Dourbridge's from the
-- walkway by the river up to the street). On one, up on the D-pad climbs and down goes down.
function ladder_list()
	local ends, out = {}, {}
	local base, n = u32(GIMMICK_PTR), u32(GIMMICK_COUNT)
	if n == 0 or n > 200 or not inram(base, n * 0x74) then return out end
	for k = 0, n - 1 do
		local g = base + k * 0x74
		if u32(g + 4) == 9 then ends[#ends + 1] = { x = s32(g + 8) / 4096, y = s32(g + 0x0C) / 4096, z = s32(g + 0x10) / 4096 } end
	end
	for i, a in ipairs(ends) do
		for j = i + 1, #ends do
			local b = ends[j]
			-- (the two ends of one ladder; a ladder down into a hole leans, and its ends are a step
			-- apart: the Plumbed Depths' on B2. The ladder is between them; each end is kept too)
			if math.abs(a.x - b.x) < 1.6 and math.abs(a.z - b.z) < 1.6 and math.abs(a.y - b.y) > 1.0 then
				local t, o = a, b
				if b.y > a.y then t, o = b, a end
				out[#out + 1] = { x = (a.x + b.x) / 2, z = (a.z + b.z) / 2, bot = o.y, top = t.y, tx = t.x, tz = t.z, bx = o.x, bz = o.z }
			end
		end
	end
	return out
end
-- the height of a door's marker at a spot (doors carry none of their own)
function gimmick_y_at(x, z)
	local base, n = u32(GIMMICK_PTR), u32(GIMMICK_COUNT)
	if n == 0 or n > 200 or not inram(base, n * 0x74) then return nil end
	for k = 0, n - 1 do
		local g = base + k * 0x74
		if math.abs(s32(g + 8) / 4096 - x) < 0.3 and math.abs(s32(g + 0x10) / 4096 - z) < 0.3 then return s32(g + 0x0C) / 4096 end
	end
	return nil
end
-- the ladder you are on, partway up (not standing at either end)
function on_ladder(px, py, pz)
	for _, L in ipairs(ladder_list()) do
		if math.abs(px - L.x) < 1.0 and math.abs(pz - L.z) < 1.2 and py > L.bot + 0.35 and py < L.top - 0.35 then return L end
	end
	return nil
end
-- The game's chain of things you can check with A (pots, chests ...), from 0x02108E94: nodes of
-- 0x18 bytes, { id, kind, x, y, z, next }, how many at 0x02108E98. Kind 8 is a treasure chest.
-- A chest a story scene puts there (the Mirage Mahal's red chest with the Magic Key) is only
-- in this chain, not in the map's list of things.
CHECK_HEAD, CHECK_COUNT = 0x02108E94, 0x02108E98
function check_chests()
	local out = {}
	local p, n = u32(CHECK_HEAD), u16(CHECK_COUNT)
	if n > 100 then return out end
	for _ = 1, n do
		if not inram(p, 0x18) then break end
		-- (bit 8: a chest not yet opened; 0x10 and 0x20 mark other things, beds and the Mahal's
		-- floor tiles. With 0x40 the record is the spot to stand on to open the chest, and its
		-- top half the way to face, with the chest a step that way: the chests up on Gerzuun's
		-- walkways, and the check spot in front of a chest in the map's list.)
		-- Opened chests stay in the chain with bit 8 cleared, and a chest in the map's list has
		-- its record here too, often not on the chest but where you stand to open it, up to two
		-- steps off (the Wormwood Creek armour shop's chest by the wall).
		local w = u32(p + 4)
		local f = w & 0xFF
		if (f & 0x30) == 0 then
			local x, y, z = s32(p + 8) / 4096, s32(p + 0x0C) / 4096, s32(p + 0x10) / 4096
			local open = (f & 0x08) == 0
			if (f & 0x40) ~= 0 then
				local a = (w >> 16) / 65536 * 2 * math.pi
				out[#out + 1] = { x = x + 1.3 * math.sin(a), y = y, z = z + 1.3 * math.cos(a), stand = { x, z }, sx = x, sz = z, open = open }
			else
				out[#out + 1] = { x = x, y = y, z = z, sx = x, sz = z, open = open }
			end
		end
		p = u32(p + 0x14)
	end
	return out
end
local function map_items()
	local list = {}
	local cok, checks = pcall(check_chests)
	checks = cok and checks or {}
	local base, n = u32(GIMMICK_PTR), u32(GIMMICK_COUNT)
	if n > 200 or not inram(base, n * 0x74) then n = 0 end
	-- each chest's record in the chain of things to check, the nearest pairs first, each record
	-- for one chest only (Gittingham Palace's six chests stand two steps apart, and a record can
	-- sit a step off its chest: one chest took its opened neighbour's record)
	local rec_of = {}
	do
		local pairs_ = {}
		for k = 0, n - 1 do
			local g = base + k * 0x74
			if u32(g + 4) == 1 then
				local x, z = s32(g + 8) / 4096, s32(g + 0x10) / 4096
				for ci, c in ipairs(checks) do
					local d = math.min((c.x - x) ^ 2 + (c.z - z) ^ 2, (c.sx - x) ^ 2 + (c.sz - z) ^ 2)
					if d < 4.0 then pairs_[#pairs_ + 1] = { k = k, ci = ci, d = d } end
				end
			end
		end
		table.sort(pairs_, function(a, b) return a.d < b.d end)
		local taken = {}
		for _, pr in ipairs(pairs_) do
			if not rec_of[pr.k] and not taken[pr.ci] then rec_of[pr.k], taken[pr.ci] = checks[pr.ci], true end
		end
	end
	for k = 0, n - 1 do
		local g = base + k * 0x74
		local kind = u32(g + 4)
		local sx, sz = s32(g + 0x14) / 4096, s32(g + 0x1C) / 4096
		if kind ~= 2 and kind < 64 and math.abs(sx) <= 3 and math.abs(sz) <= 3 then
			local x, z = s32(g + 8) / 4096, s32(g + 0x10) / 4096
			local key = place_key() .. ":" .. math.floor(x + 0.5) .. ":" .. math.floor(z + 0.5)
			local label = GIMMICK_NAMES[kind] or "something to search"
			local opened = searched[key]
			if kind == 1 then
				-- its record in the chain of things to check says whether it has been opened (and
				-- the game's word goes before the mod's own note of where you pressed A: by two
				-- chests a step apart that note can be on the wrong one)
				local best = rec_of[k]
				if best then best.used = true opened = best.open or nil end
			end
			if opened and kind ~= 9 then label = label .. (kind == 1 and ", opened" or ", searched") end
			local leads_off = nil
			if kind == 9 then
				-- which end: the other marker of the pair is above or below this one
				local y = s32(g + 0x0C) / 4096
				for _, L in ipairs(ladder_list()) do
					if math.abs(L.x - x) < 1.0 and math.abs(L.z - z) < 1.0 then
						label = (math.abs(y - L.top) < 0.3) and "ladder, top end, it goes down" or "ladder, bottom end, it goes up"
						-- no floor at this end on this map: the ladder leads on to the next floor
						local nv = nav_ready()
						if nv and (nv.nfloors or 0) > 0 then
							local found = false
							for _, o in ipairs({ { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 2, 0 }, { -2, 0 }, { 0, 2 }, { 0, -2 } }) do
								for _, h in ipairs(floor_heights(nv, x + o[1], z + o[2])) do
									if math.abs(h - y) < 0.8 then found = true end
								end
							end
							if not found then
								label = (math.abs(y - L.top) < 0.3) and "ladder up to the next floor" or "ladder down to the floor below"
								leads_off = true
								-- (named where known: "vine up to floor 3")
								local nm = exit_name_xy(x, z)
								if nm then label = nm end
							end
						end
					end
				end
			end
			local skip = false
			if kind == 9 then
				-- (a ladder known to lead to another floor: in the exits list, by its name, from
				-- the end you start at; its other end is left out)
				local code = ((here_map_code and here_map_code()) or map_code() or ""):sub(1, 6)
				for _, e in ipairs(LADDER_EXITS[code] or {}) do
					if math.abs(e[1] - x) < 1.2 and math.abs(e[2] - z) < 1.2 then
						local y = s32(g + 0x0C) / 4096
						if math.abs(y - e[3]) < 0.5 then label, leads_off = e[4], true else skip = true end
					end
				end
			end
			if kind == 1 and NOT_THERE[key] then skip = true end
			if not skip then
			list[#list + 1] = { label = label, x = x, z = z, item = true, gkind = kind, key = key, fy = s32(g + 0x0C) / 4096, leads_off = leads_off, gimmick = true }
			end
		end
	end
	-- chests only in the game's chain of things to check (put there by a story scene)
	for _, c in ipairs(checks) do
		local dup = c.used or c.open
		for _, it in ipairs(list) do
			if dup then break end
			if it.gkind == 1 and ((it.x - c.x) ^ 2 + (it.z - c.z) ^ 2 < 4.0
				or (it.x - c.sx) ^ 2 + (it.z - c.sz) ^ 2 < 4.0) then dup = true end
		end
		if not dup then
			local key = place_key() .. ":" .. math.floor(c.x + 0.5) .. ":" .. math.floor(c.z + 0.5)
			local label = "treasure chest"
			if searched[key] then label = label .. ", opened" end
			list[#list + 1] = { label = label, x = c.x, z = c.z, item = true, gkind = 1, key = key, fy = c.y, stand = c.stand }
		end
	end
	return list
end

-- Pressing A right next to a pot, barrel, chest ... (and nearer to it than to anyone) searches it:
-- remember that, so the list can say "searched" or "opened".
local function mark_searched()
	local px, _, pz = player_pos()
	if not px then return end
	local nearest_person = 99
	for _, c in ipairs(characters()) do
		local d = math.sqrt((c.x - px) ^ 2 + (c.z - pz) ^ 2)
		if d < nearest_person then nearest_person = d end
	end
	local best, bd = nil, 1.4
	for _, it in ipairs(map_items()) do
		local d = math.sqrt((it.x - px) ^ 2 + (it.z - pz) ^ 2)
		if d < bd and it.gkind ~= 9 then best, bd = it, d end
	end
	-- (only once the game says something: pressing A in the wrong spot, or by a chest that is
	-- not there, opened nothing)
	if best and bd < nearest_person and not searched[best.key] then
		SEARCH_PENDING = { it = best, serial = msg_serial or 0, frame = frame }
	end
end
-- Standing on a chest's spot (level with it, not up on its lid): it is not really there.
function chest_not_there(px, py, pz)
	local base, n = u32(GIMMICK_PTR), u32(GIMMICK_COUNT)
	if n > 200 or not inram(base, n * 0x74) then return end
	for k = 0, n - 1 do
		local g = base + k * 0x74
		if u32(g + 4) == 1 then
			local x, y, z = s32(g + 8) / 4096, s32(g + 0x0C) / 4096, s32(g + 0x10) / 4096
			-- (well inside it: by a real chest turned at a slant you can get half a step from its
			-- middle; and a chest with a record in the chain of things to check is out)
			local real = false
			if (x - px) ^ 2 + (z - pz) ^ 2 < 0.25 * 0.25 and math.abs(py - y) < 0.35 then
				local ok, cs = pcall(check_chests)
				for _, c in ipairs(ok and cs or {}) do
					if (c.sx - x) ^ 2 + (c.sz - z) ^ 2 < 4.0 then real = true break end
				end
			end
			if not real and (x - px) ^ 2 + (z - pz) ^ 2 < 0.25 * 0.25 and math.abs(py - y) < 0.35 then
				local key = place_key() .. ":" .. math.floor(x + 0.5) .. ":" .. math.floor(z + 0.5)
				if not NOT_THERE[key] then
					NOT_THERE[key] = true
					-- (a chest the game knows of a couple of steps off: the real one, the Magmaroo's
					-- seed of defence chest listed by the map two steps from where it stands)
					local near = false
					local ok, cs = pcall(check_chests)
					for _, c in ipairs(ok and cs or {}) do
						if (c.sx - x) ^ 2 + (c.sz - z) ^ 2 < 9.0 then near = true break end
					end
					return { key = key, near = near }
				end
			end
		end
	end
end
function watch_not_there()
	if in_battle() then return end
	local px, py, pz = player_pos()
	if not px or not py then return end
	local it = chest_not_there(px, py, pz)
	if not it then return end
	local m = it.near and "The treasure chest is not on this spot but a step or two off: the other treasure chest in the items list is it. This one is taken off the list."
		or "There is no treasure chest here after all: you are standing on the spot the game lists it at. It is taken off the items list."
	if WALK_ITEM_KEY and WALK_ITEM_KEY() == it.key then STOP_WALK(m) else say(m, true) end
end
local function confirm_searched()
	local sp = SEARCH_PENDING
	if not sp then return end
	if frame - sp.frame > 240 then SEARCH_PENDING = nil return end
	if (msg_serial or 0) == sp.serial then return end
	SEARCH_PENDING = nil
	local best = sp.it
	if not searched[best.key] then
		searched[best.key] = true
		-- pots, barrels and shelves fill up again after a while; only opened chests are kept
		if best.gkind ~= 1 then return end
		local f = io.open(PLACES_FILE, "a")
		if f then f:write(best.key .. "|searched|0|0|" .. (GIMMICK_NAMES[best.gkind] or "") .. "\n") f:close() end
	end
end

-- Sparkly spots in the open fields: the game keeps a chain of the spots that are showing right
-- now. The field's list of spots says which item each one gives.
SPARKLE_GROUPS, SPARKLE_GROUP_COUNT, SPARKLE_HEAD = 0x02108FE8, 0x02108FEC, 0x0210902C
local function sparkle_item(x, z)
	local g0, n = u32(SPARKLE_GROUPS), u16(SPARKLE_GROUP_COUNT)
	if n == 0 or n > 40 or not inram(g0, n * 0x70) then return nil end
	for k = 0, n - 1 do
		local g = g0 + k * 0x70
		for j = 0, 7 do
			local a = g + 0x0C + j * 12
			if math.abs(s32(a) / 4096 - x) < 0.3 and math.abs(s32(a + 8) / 4096 - z) < 0.3 then
				local nm = ITEM_NAMES[u16(g)]
				return nm
			end
		end
	end
	return nil
end
-- Doors inside a town that open onto the same map (Stornway's houses, for example) are not warps,
-- only "gimmicks" of kind 2. List the ones that are not already a warp door.
function town_doors()
	local id = u16(MAPID)
	if doors_cache.town and doors_cache.town_id == id and frame - doors_cache.town_frame < 60 then return doors_cache.town end
	local list = town_doors_raw()
	doors_cache.town, doors_cache.town_id, doors_cache.town_frame = list, id, frame
	return list
end
function town_doors_raw()
	local list = {}
	local base, n = u32(GIMMICK_PTR), u32(GIMMICK_COUNT)
	if n == 0 or n > 200 or not inram(base, n * 0x74) then return list end
	local ws = doors()
	for k = 0, n - 1 do
		local g = base + k * 0x74
		if u32(g + 4) == 2 then
			local x, z = s32(g + 8) / 4096, s32(g + 0x10) / 4096
			local dup = false
			for _, d in ipairs(ws) do if d.kind == 1 and math.abs(d.x - x) < 2 and math.abs(d.z - z) < 2 then dup = true end end
			for _, d in ipairs(list) do if math.abs(d.x - x) < 1 and math.abs(d.z - z) < 1 then dup = true end end
			-- the map the door leads to (a shop, a house ...) is kept at +0x30
			local id = u16(g + 0x30)
			local label = (MAPIDS[id] or learned[id]) and door_name(id, 1) or "door"
			label = door_name_xy(x, z) or label
			if not dup then list[#list + 1] = { label = label, x = x, z = z, kind = 1, gdoor = true, id = id, fy = s32(g + 0x0C) / 4096,
				sx = s32(g + 0x14) / 4096, sz = s32(g + 0x1C) / 4096 } end
		end
	end
	return list
end

local function sparkles()
	local list = {}
	local node, guard = u32(SPARKLE_HEAD), 0
	while inram(node, 0x18) and guard < 40 do
		local x, z = s32(node + 4) / 4096, s32(node + 0x0C) / 4096
		if math.abs(x) < 1000 and math.abs(z) < 1000 then
			local what = sparkle_item(x, z)
			list[#list + 1] = { label = "sparkly spot" .. (what and (", " .. what) or ""), x = x, z = z, sparkle = true }
		end
		node, guard = u32(node + 0x14), guard + 1
	end
	return list
end

-- Story event spots: boxes on the map that start a story scene when you walk in, taken from the
-- the story spots worth walking to (map:event): listed in the objects list until you have been
EVENT_LABELS = {
	-- the Bad Cave: the end of the kidnappers' ledge, where you overhear them; until then the
	-- chair at their table will not let you sit
	["7901:359"] = "end of the ledge, above the kidnappers' door: walk here to overhear the kidnappers",
	-- Gleeba: the shady spot by the north western tree, behind the Mirage Mahal, where Drak, the
	-- Queen's lost lizard, hides; a clap there scares him out (walking in does nothing)
	["200:302"] = "shady spot by the north western tree, where Drak the lizard hides: stand here and use the Clap party trick",
	-- put in by hand: the Temple of the Almighty's top floor
	["4304:900"] = "the light, up on the raised platform: walk into it, then examine it and offer the fyggs",
	-- Gittingham Palace, the rooms off the grounds: the healing light on its low platform, between
	-- the door from the west room and the stairs up (the one spot here live all story long)
	["406:314"] = "blue healing light, on a low platform: walk into it to get your HP and MP back",
}
-- spots that walking into does not use up (something has to be done there, or it can be used
-- again and again)
EVENT_NO_WALK = { ["200:302"] = true, ["406:314"] = true }
-- spots the game itself records: seen once this holds (a door_cond code), not when walked into
-- (the overhearing sets slot flag 2); and spots that do nothing until something else is done
-- (slot flag 1: the ghost and the gravestone in Bloomingdale)
EVENT_SEEN_IF = { ["7901:359"] = 0x40002 }
EVENT_NEEDS = { ["7901:359"] = { 0x40001, "not yet, finish Bloomingdale first: the ghost in Marion's mansion, then the gravestone in its garden" } }
-- game's trigger files. Each is only live for part of the story (chapter and step), which the
-- game keeps in two bytes. Once you have walked into one it is marked as done.
STORY_PROGRESS = 0x02108844
local events_done = events_done_load
local function event_spots()
	local list = {}
	local spots = EVENT_SPOTS[u16(MAPID)]
	if not spots then return list end
	local now = story_now()      -- (the two bytes at the start can lag behind)
	for _, e in ipairs(spots) do
		if now >= e[1] * 100 + e[2] and now <= e[3] * 100 + e[4] then
			local key = u16(MAPID) .. ":" .. e[9] .. ":" .. math.floor(e[5]) .. ":" .. math.floor(e[6]) .. (e[10] and (":y" .. math.floor(e[10])) or "")
			local base = u16(MAPID) .. ":" .. e[9]
			local seen = events_done[key]
			if EVENT_SEEN_IF[base] then seen = door_cond(EVENT_SEEN_IF[base]) end
			local x0, x1 = math.min(e[5], e[7]), math.max(e[5], e[7])
			local z0, z1 = math.min(e[6], e[8]), math.max(e[6], e[8])
			local need = EVENT_NEEDS[base]
			list[#list + 1] = { label = (EVENT_LABELS[base] or "story event") .. (seen and ", already seen" or ""),
			                    x = (x0 + x1) / 2, z = (z0 + z1) / 2, event = true, key = key,
			                    self_tracked = EVENT_SEEN_IF[base] and true or nil,
			                    not_yet = (not seen and need and not door_cond(need[1])) and need[2] or nil,
			                    x0 = x0, x1 = x1, z0 = z0, z1 = z1, y0 = e[10], y1 = e[11],
			                    fy = e[10] and (e[10] + 1.2) or nil }
		end
	end
	return list
end
local function watch_events()
	local px, py, pz = player_pos()
	if not px then return end
	for _, e in ipairs(event_spots()) do
		if not events_done[e.key] and not e.self_tracked and not EVENT_NO_WALK[e.key:match("^(%d+:%d+)")] and px >= e.x0 - 0.5 and px <= e.x1 + 0.5 and pz >= e.z0 - 0.5 and pz <= e.z1 + 0.5
			and (not e.y0 or (py >= e.y0 - 0.3 and py <= e.y1 + 0.3)) then
			events_done[e.key] = true
			local f = io.open(PLACES_FILE, "a")
			if f then f:write(e.key .. "|eventdone|0|0|story event\n") f:close() end
		end
	end
end

-- Monsters walking about in the open: the game keeps twelve slots for them. Each points at an
-- entry of this area's monster list, which starts with the monster's name.
MONSTER_SLOTS = 0x020F35A0
local function monsters()
	local list = {}
	local px, _, pz = player_pos()
	for k = 0, 11 do
		local o = u32(MONSTER_SLOTS + 4 * k)
		if inram(o, 0x198) and u16(o + 2) ~= 0xFFFF and u16(o + 6) ~= 0xFFFF then
			local x, z = s32(o + 0x44) / 4096, s32(o + 0x4C) / 4096
			local e = u32(o + 0x180)
			local name = inram(e, 4) and clean(cstring(u32(e), 40)) or ""
			if name == "" or not printable(name) then name = "monster" end
			if math.abs(x) < 1000 and math.abs(z) < 1000 and not (px and math.abs(x - px) < 0.05 and math.abs(z - pz) < 0.05) then
				list[#list + 1] = { label = name, x = x, z = z, my = s32(o + 0x48) / 4096, obj = o, posoff = 0x44, monster = true }
			end
		end
	end
	return list
end

-- Who did you just talk to? The nearest person. Their name if the message gives one, otherwise
-- the start of what they said, for example: someone who says "Welcome to the inn".
on_new_message = function(text, full)
	full = full or text
	local px, _, pz = player_pos()
	if not px then return end
	local best, bd = nil, 2.6
	for _, c in ipairs(characters()) do
		local d = math.sqrt((c.x - px) ^ 2 + (c.z - pz) ^ 2)
		if c.key and d < bd then best, bd = c, d end
	end
	local known = best and people[best.key]
	-- a sign read from the wrong side is learned again once it has been read properly
	if not best or (known and not (best.thing and (known == "sign" or known == "inscription" or known:find("something that says", 1, true) or known:find("reads the sign", 1, true)))) then return end
	local name = text:match("^([%u][%w%.' %-]-): ")
	-- someone the game itself names (Apus Major, Aquila ...) is speaking: the name is theirs,
	-- not that of whoever happens to stand nearest you
	if name and not best.thing then
		local mine = best.obj and npc_game_name(best.obj)
		if mine and mine ~= name then return end
		local c = map_code()
		local t = c and NPC_NAMES[c:sub(1, 3)]
		if t then for _, v in pairs(t) do if v == name and mine ~= name then return end end end
	end
	local label
	if best.thing then
		if full:find("reads the sign", 1, true) then
			-- a sign: remember what it says (the words are on the next page)
			local said = full:match("reads the sign%.?%s*(.*)$") or ""
			said = said:gsub("^[%(%s'\"]+", ""):gsub("[%)%s'\"]+$", "")
			label = (said ~= "" and not said:find("wrong side", 1, true)) and ("sign: " .. said) or "sign"
		elseif full:lower():find("inscription", 1, true) then
			local said = full:match("inscription[^%.]*%.%s*(.*)$") or ""
			said = said:gsub("^[%(%s'\"]+", ""):gsub("[%)%s'\"]+$", "")
			label = said ~= "" and ("inscription: " .. said) or "inscription"
		elseif full:match("examines the ([%a%s%-]+)") then
			label = full:match("examines the ([%a%s%-]+)"):gsub("%s+$", "")
		end
		name = nil
	end
	-- "There appears to be a button on the wand." (the Quarantomb's sage statues): "statue's
	-- wand with a button"
	local bx, by = text:match("^There appears to be an? ([%a%s]-) on the ([%a%s]-)%.")
	if not label and bx and by and #bx < 20 and #by < 20 then
		label = (by == "wand" and "statue's wand" or by) .. " with a " .. bx
	end
	if label then
		-- already worked out above
	elseif name and #name <= 24 then
		label = name
	else
		local words, out = 0, {}
		for w in text:gmatch("%S+") do
			words = words + 1
			out[#out + 1] = w
			if words >= 8 or w:match("[%.!%?]$") or (words >= 4 and w:match(",$")) then break end
		end
		local snippet = table.concat(out, " "):gsub("[%.,!%?]+$", "")
		if snippet == "" then return end
		label = (best.thing and 'something that says "' or 'someone who says "') .. snippet .. '"'
	end
	people[best.key] = label
	local f = io.open(PLACES_FILE, "a")
	if f then f:write(best.key .. "|npc|0|0|" .. label .. "\n") f:close() end
end

-- Many doors with no name of their own (the rooms around the Observatory's hall): call each
-- one after the side of the place it is on, "left door, upper", "top door, middle" and so on.
function name_doors_by_side(ds)
	local plain = {}
	for _, d in ipairs(ds) do
		d.base_label = d.base_label or d.label
		if d.kind == 1 and d.base_label == "door" then plain[#plain + 1] = d else d.label = d.base_label end
	end
	if #plain < 3 then for _, d in ipairs(plain) do d.label = d.base_label end return end
	local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
	for _, d in ipairs(plain) do
		x0, x1 = math.min(x0, d.x), math.max(x1, d.x)
		z0, z1 = math.min(z0, d.z), math.max(z1, d.z)
	end
	local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
	local sides = { top = {}, bottom = {}, left = {}, right = {} }
	for _, d in ipairs(plain) do
		local dx, dz = d.x - cx, d.z - cz
		local side
		if math.abs(dx) > math.abs(dz) then side = dx < 0 and "left" or "right" else side = dz < 0 and "top" or "bottom" end
		table.insert(sides[side], d)
	end
	for side, list in pairs(sides) do
		local across = (side == "top" or side == "bottom")
		table.sort(list, function(a, b) if across then return a.x < b.x else return a.z < b.z end end)
		local words = across and { "left", "middle", "right" } or { "upper", "middle", "lower" }
		for i, d in ipairs(list) do
			local where = ""
			if #list == 2 then where = ", " .. (i == 1 and words[1] or words[3])
			elseif #list == 3 then where = ", " .. words[i]
			elseif #list > 3 then where = ", " .. i .. " of " .. #list .. (across and " from the left" or " from the top") end
			d.label = side .. " door" .. where
		end
	end
end

-- (the doors of this place with their names, for tests)
function doors_named_g()
	local ds = {}
	for _, d in ipairs(doors()) do ds[#ds + 1] = d end
	for _, d in ipairs(town_doors()) do ds[#ds + 1] = d end
	name_doors(ds)
	return ds
end
-- Doors named after where they go, by place ("map code#map id") and where the door stands.
-- (Observatory level 1: the main hall, map 4105, and the rooms round it, map 4106)
DOOR_NAMES_AT = {
	-- (Bloomingdale: the gate at the top of the steps, into Marion's front yard; the game has it
	-- as a door to nowhere of its own)
	["M09M00#1900"] = {
		{ 2.99, -13.41, "gate to Marion's yard" },
	},
	["X01M05#4105"] = {
		{ -3.25, -11.9, "prayer room door, left" },        -- the save point: the angel with a ponytail
		{ 3.25, -11.9, "prayer room door, right" },
		{ -12.5, 15.1, "study door" },                    -- bookshelves, a desk, stairs up
		{ 12.25, 15.1, "storeroom door" },                -- pots, a barrel, stairs up
		{ -17.0, 10.65, "door behind a wall, lower left" },
	},
}
-- every plain door of a place leads to the same one
DOOR_NAMES_ALL = { ["X01M05#4106"] = "door back to the main hall" }

-- What is behind each door and whether it is locked, from the game's own data: the names come
-- from dq9-access-doors.lua (made from the map files: the room on the other side, its stairs,
-- chests and shelves), and the locks from the game's trigger rules for each door, checked
-- against the story so far and the game's event flags, so a door that has been opened since
-- is not called locked.
pcall(dofile, DIR .. "dq9-access-doors.lua")
STORY_BASE = 0x02108844
KEY_NAMES = { "the Thief's Key", "the Magic Key", "the Ultimate Key" }
function story_now()
	local ch, st = u32(STORY_BASE + 0x488), u32(STORY_BASE + 0x48C)
	if ch < 1 or ch > 30 or st > 99 then ch, st = u8(STORY_BASE), u8(STORY_BASE + 1) end
	return ch * 100 + st
end
function flag_bit(addr, n)
	if n < 0 then return false end
	return (u8(addr + (n >> 3)) & (1 << (n & 7))) ~= 0
end
-- one condition of a door rule (code * 65536 + number)
function door_cond(c)
	local op, n = c // 65536, c % 65536
	local slot = u8(STORY_BASE + 0x332)
	if op == 0 then return flag_bit(STORY_BASE + 0x8C, n)
	elseif op == 1 then return not flag_bit(STORY_BASE + 0x8C, n)
	elseif op == 2 then return flag_bit(STORY_BASE + slot * 0x1C + 3, n)
	elseif op == 3 then return not flag_bit(STORY_BASE + slot * 0x1C + 3, n)
	elseif op == 4 then return flag_bit(STORY_BASE + slot * 0x1C + 0x10, n)
	elseif op == 5 then return not flag_bit(STORY_BASE + slot * 0x1C + 0x10, n)
	elseif op == 0x17 then return n == 0 or n == 2       -- playing on your own (not a guest)
	end
	return false        -- carrying a key, and the rest: not counted
end
-- The Bad Cave (story 9.3): the kidnappers can only be overheard once, back in Bloomingdale,
-- you have talked to the ghost in Marion's mansion (slot flag 0) and then examined the
-- gravestone in its garden (slot flag 1); the game's trigger rules, M09 and D09.
function bad_cave_ready() return door_cond(0x40001) end
function bad_cave_not_yet()
	local first = door_cond(0x40000) and "You have talked to the ghost; now go out into the mansion's garden and examine the gravestone there, in the objects list."
		or "Go into Marion's mansion, the big house in the north of Bloomingdale, and talk to the ghost on the ground floor, in the people list: it only says \"......\". Then go out into the mansion's garden and examine the gravestone there, in the objects list."
	return {
		"Not yet: there is a step left in Bloomingdale. Until it is done, the kidnappers here cannot be overheard, and their chair only says it is a rickety old chair.",
		first,
		"Then come back here: walk to the end of the ledge to overhear the kidnappers, read the sign by their table, then sit in the chair.",
	}
end
-- after Tyrantula (story 9.4): the doll is back in Bloomingdale (trigger M09: Marion's garden,
-- the doll, event 9500, gives the fygg and the ship; then the harbour man)
BAD_CAVE_AFTER = {
	"Tyrantula is beaten. Leave the Bad Cave, with Evac or a chimaera wing or by walking back out, and go to Bloomingdale.",
	"In Bloomingdale, go into Marion's mansion, the big house in the north, and out into its garden, the graveyard. Marion's doll sits by the grave: it is in the people list, Marion's doll, by the grave. Examine it: that gives you the fygg, and Marion's ship is yours.",
	"Then talk to the old man at the harbour, in the people list, about the ship.",
}
-- is this door (its part numbers) locked right now? -> nil, or true and the key that opens it
function door_lock(mapid, gids)
	local db = DOOR_LOCKS and DOOR_LOCKS[mapid]
	if not db or not gids then return nil end
	local now = story_now()
	local locked, key = false, nil
	for _, gid in ipairs(gids) do
		local rules = db[gid]
		if rules then
			local first = nil
			for _, r in ipairs(rules) do
				if now >= r[1] and now <= r[2] then
					if not first then
						local ok = true
						for _, c in ipairs(r[3]) do if not door_cond(c) then ok = false break end end
						if ok then first = r[4] end
					end
					if r[4] == "u" and r[5] > 0 then key = math.min(key or 9, r[5]) end
				end
			end
			if first == "l" then locked = true end
		end
	end
	if not locked then return nil end
	return true, key
end
------------------------------------------------------------------------------ story guide ---
-- LT + RT (or Y on the keyboard): where to go next in the story, and how to open the locked
-- doors where you are. The step comes from the game's own story counter (chapter * 100 + step,
-- as used for the door locks) and, inside a chapter, from the places you have been and the
-- bosses you have beaten (kept in dq9-access-guide.txt). The words are a short walkthrough.
--   ch: the game's story chapters the step can be in; st: exact story numbers, when known;
--   areas: where the step happens (arriving there means you have got that far);
--   boss: beating it (the story moving on in that battle) means the step is done
GUIDE = {
	{ ch = { 1, 1 }, st = { 101, 101 }, areas = { "X01" }, text = "In the Observatory, talk to Apus Major on the upper floor, then to Aquila in the room to his left. If a room seems to have no way out, turn the camera." },
	{ ch = { 1, 1 }, areas = { "X01" }, text = "Go out of the south door on the Observatory's second floor and up the stairs to the great tree, Yggdrasil. Examine the tree, talk to Aquila, then go back to Apus Major. The woman by the portal on the ground floor sends you down to Angel Falls." },
	{ ch = { 1, 1 }, areas = { "M01" }, text = "In Angel Falls, gather benevolessence by helping people: clean out the stables, take the lost ring back to the old woman in the church, and talk to the lost spirit in the north east of the village. Then offer it to the tree." },
	{ ch = { 2, 2 }, areas = { "M01" }, text = "You have lost your wings. In Angel Falls, talk to the Mayor in the westernmost house, then eat and sleep at Erinn's inn on the east side, and leave the village." },
	{ ch = { 2, 2 }, areas = { "S01" }, text = "In the Mountain Pass, see the crashed Starflight Express, talk to Ivor by the landslide, then go back to the Mayor in Angel Falls." },
	{ ch = { 2, 2 }, areas = { "S04", "D01" }, boss = "Hammibal", text = "Go to the Hexagon. Level up to about 5 first. Examine the writing in the north, follow the ghost west to a switch, and go down to the lowest floor to find Patty and the boss. Then go back to Angel Falls: there is a scene at the inn, and a little statue hidden behind the inn to show to the ghost, then to Erinn." },
	{ ch = { 2, 2 }, st = { 206, 206 }, areas = { "S01" }, text = "Go to the Mountain Pass and examine the door of the Starflight Express. After the scene with Stella, carry on along the pass to Stornway." },
	{ ch = { 2, 3 }, st = { 207, 301 }, areas = { "C01" }, text = "In Stornway, talk to everyone at the inn, and get three companions from Patty at the inn's counter. Then read the sign in the middle of town about the King's request, and go up to the castle north of town to see King Schott in the throne room." },
	{ ch = { 3, 3 }, st = { 302, 302 }, areas = { "F02", "S02" }, boss = "Wight Knight", text = "Go to Loch Storn to deal with the Wight Knight. Leave Stornway over the small bridge north of town and keep heading north; the loch is in the clearing by the river." },
	{ ch = { 3, 3 }, st = { 303, 303 }, areas = {}, text = "Go back to Stornway and tell King Schott about the Wight Knight. He is in the throne room, up the middle stairs of the castle." },
	{ ch = { 3, 3 }, st = { 304, 304 }, areas = {}, text = "Princess Simona wants to talk to you in private. Her room is through the door from the throne room, then east along the outside walkway, the Princess's room door." },
	{ ch = { 3, 3 }, st = { 305, 305 }, areas = { "F63", "M02" }, text = "Go to Zere, a small village just west of Loch Storn, to find the princess's old maid, Alanna. Leave Stornway over the bridge north of town, head north towards Loch Storn, then west to Zere. In Zere, Alanna lives in the house in the far north east of the village; see her in the daytime." },
	{ ch = { 3, 3 }, st = { 306, 306 }, areas = { "F04", "D03" }, boss = "Morag", text = "Go to Brigadoom, north of Zere: go one area north into Doomingale Forest and find the big dark patch near the top of the map. Inside, the boss, Morag, is up the stairs in the northernmost part; her attack can paralyse, so keep your healer safe. Afterwards talk to the Wight Knight, then to Princess Simona." },
	{ ch = { 3, 4 }, st = { 307, 399 }, areas = {}, text = "Go back to King Schott in Stornway castle for your reward: use a chimaera wing to fly to Stornway, or walk, out of Brigadoom to the south, through Doomingale Forest to the south east into the open field, past Zere and on south east to Stornway. The King opens the treasure room and says the checkpoint to the north east is open. At Stornway's inn, talk to Erinn to get the Krak Pot for alchemy. Then go through the Eastern Checkpoint, north east of Stornway, and on north to Coffinwell." },
	{ ch = { 4, 4 }, areas = { "S03", "F05", "M03" }, text = "In Coffinwell, talk to the Mayor on the second floor of the big building in the north, then to Doctor Phlegming's wife in the house in the north west. Follow her to the door east of her house to find the doctor, then go back to the Mayor for the key to the Quarantomb." },
	{ ch = { 4, 4 }, areas = { "F06", "D04" }, boss = "Ragin' Contagion", text = "Go to the Quarantomb, west of Coffinwell. On the first floor, touch the red statue and the blue statue in the north east and north west; that opens the door near the entrance. Go on to the middle room, where a broken jar starts a scene, and talk to the big pink monster to fight the boss, the Ragin' Contagion, who attacks twice a turn." },
	{ ch = { 4, 4 }, st = { 404, 499 }, areas = { "M03", "F05", "S03" }, text = "The Ragin' Contagion is beaten, and Dr Phlegming stays behind in the Quarantomb. Go back to Coffinwell, east of the Quarantomb. Talk to the Mayor on the second floor of the big building in the north, then to Catarrhina, Dr Phlegming's wife, in their house. After the funeral at the graveyard, wait for night (or rest at the inn): get your reward from the Mayor, then visit the graveyard again. Then go to Dr Phlegming's laboratory, visit the sick people he asks about (the house east of his, the bunny girl at the inn, and the house in the east of town), and go back to him. After that, leave Coffinwell and head back to the Mountain Pass, past Angel Falls, where the Starflight Express is." },
	{ ch = { 4, 5 }, areas = {}, text = "Back in Coffinwell, talk to the Mayor, Catarrhina, the Mayor again, rest at the inn, and the Mayor once more; then the ghost in the graveyard, Doctor Phlegming's laboratory door, the houses, and the inn. Then go to the Starflight Express in the Mountain Pass." },
	{ ch = { 5, 6 }, areas = { "S14", "X05" }, text = "At the Observatory, pray at the great tree to learn Zoom, the spell to fly back to places you have been. Then talk to Stella on the Starflight Express; it takes you to Newid Isle." },
	{ ch = { 5, 6 }, areas = { "F07", "X02" }, text = "On Newid Isle, go into Alltrades Abbey, north east of where you land. Talk to the priest on the north side of the first floor, then to the people at the bar downstairs, then back to the priest to learn the Bow party trick." },
	{ ch = { 5, 6 }, areas = { "T01" }, boss = "Master of Nu'un", text = "Go to the Tower of Trades, east of Alltrades Abbey. Do the Bow party trick in front of its door to get in. Climb to the seventh floor; the shining gate in the north leads to the boss, the Master of Nu'un, who attacks twice a turn. Then go back to the abbey and talk to the Jack of Alltrades in the north of the building, so you can change vocations." },
	{ ch = { 6, 7 }, areas = { "M05" }, text = "Go to Porth Llaffan, straight south of Alltrades Abbey. In the daytime, talk to the pink haired girl, Jona, on the shore, then try to leave town. After that: sleep at the inn, visit Jona at her house, talk to the ghost on the shore, then the Mayor, then the Mayor's son by the west gate, and leave by the west gate." },
	{ ch = { 7, 7 }, areas = { "D06", "S05" }, boss = "Lleviathan", text = "Follow the road west from Porth Llaffan to Tywll Cave on the shore. At the far end, on Cuddiedig Cliff, the boss is Lleviathan. Afterwards, in Porth Llaffan, talk to Jona on the shore, get on the boat and talk to the captain to set sail." },
	{ ch = { 7, 8 }, areas = { "S08", "F09", "F11", "M08" }, text = "The boat lands at Slurry Quay. Head south east to Dourbridge. In the daytime, cross the upper bridge for a scene, talk to the man in the northernmost building, then to Cap'n Max Meddlin in the tent in the north east; he gives you the Thief's Key for mini medals." },
	{ ch = { 8, 9 }, areas = { "F12", "M09", "F10", "S12" }, text = "Leave Dourbridge going east, then south, across the Lonely Plains to Bloomingdale, to the south west. Then go to the Heights of Loneliness, north east of Bloomingdale." },
	{ ch = { 8, 9 }, areas = { "D07", "M07" }, boss = "Garth Goyle", text = "Climb the Heights of Loneliness to Zere Rocks at the top. Talk to the slime in the building in the north east, then leave to meet the boss, Garth Goyle. Afterwards a ghost goes into the basement next to the slime's hut; talk to it, then go back to Bloomingdale." },
	{ ch = { 9, 9 }, areas = {}, text = "In Bloomingdale: talk to the old man at the harbour; in the daytime visit Marion at the mansion in the north; talk to the old woman in the small house in the west; talk to Randolph at the armour shop in the middle of town; then go into Marion's mansion and talk to the ghost on the ground floor, in the people list (it only says \"......\"); then go out into the mansion's garden and examine the gravestone there. Until you have done both, the kidnappers in the Bad Cave cannot be overheard and their chair does nothing." },
	{ ch = { 9, 10 }, areas = { "D09" }, boss = "Tyrantula", text = "Go to the Bad Cave, north of Bloomingdale. On the first floor, walk to the end of the ledge to overhear the kidnappers, read the sign by their table, then sit in the lone chair at the table; a kidnapper comes out and puts down a ladder. The boss at the end is Tyrantula. Then go back to Bloomingdale for the fygg." },
	{ ch = { 9, 10 }, st = { 904, 904 }, areas = { "D09", "M09" }, text = "Tyrantula is beaten. Go back to Bloomingdale, into Marion's mansion and out into its garden, the graveyard. Marion's doll sits by the grave, in the people list: examine it for the fygg, and Marion's ship is yours. Then talk to the old man at the harbour, in the people list, about the ship." },
	{ ch = { 9, 11 }, areas = { "C02", "F15" }, text = "Sail to Gleeba, the desert town on the island to the north. Agree to help the Chancellor on the second floor of the palace. Use the Clap party trick by the north western tree in the shade outside the palace to scare out a lizard, and give it to the Chancellor. Talk to the soldier at the bath on the first floor and the woman south of the bath door. On the roof, go round the big oval building and in from the north to get the Magic Key. Then talk to the man on the fountain and jump into the fountain." },
	{ ch = { 9, 11 }, areas = { "D08" }, boss = "Grand Lizzier", text = "Follow the overgrown lizard into the well, down into the Plumbed Depths. The Queen is on the third floor down, and the boss is the Grand Lizzier. Afterwards, the waterfall in the west of Gleeba hides an item." },
	{ ch = { 10, 11 }, areas = { "M10", "S06", "F21" }, text = "Sail to Batsureg, on the island north of Gleeba. Talk to Chief Batkhaan in the north western yurt, go to the Hunters' Yurts north of town and examine the northern one, then talk to Batzorig in the southern yurt. Then go north to Mount Ulbaruun, where Batzorig is in a cave to the west." },
	{ ch = { 10, 11 }, areas = { "F23", "S11", "F22", "D12" }, text = "Talk to the ghost in the cave on Mount Ulbaruun, then go east to Mount Ulzuun. In its north, go into the cave, Gerzuun; the ghost opens the door. Find the Bodura grass at the underground spring. Then go back to Batsureg, rest at the inn, and talk to Batzorig at the southern Hunters' Yurt." },
	{ ch = { 10, 11 }, areas = {}, boss = "Larstastnaras", text = "Heal up, then step onto the raised ground in the middle of Batsureg to fight the boss, Larstastnaras. Afterwards rest, and go back to the grave where you met Batzorig and his ape." },
	{ ch = { 11, 12 }, areas = { "F20", "F16", "M11" }, text = "Go to Swinedimples Academy: from the Urdus Marshland head east to Hermany, then north twice. Talk to the man at the gate. In the east dormitory, listen to the students on the second floor, then go into their room. Talk to Fred behind the western house, then rest in your dormitory room. At night, examine the statue on the third floor balcony of the main building." },
	{ ch = { 12, 12 }, areas = { "D13" }, boss = "Dreadmaster", text = "Go down to the Old School, under the academy: the stairs opened at the founder's grave, east of the main building (stairs down into the Old School, in the exits list). On the second floor down, talk to the ghost teacher, the Dreadmaster, to fight him. Then fly to Alltrades Abbey and go to the glimmering tree in the west to ride the Starflight Express to the Observatory." },
	{ ch = { 12, 13 }, areas = { "M12", "F26", "H17" }, text = "In Wormwood Creek, buy new gear, rest at the inn until night, then talk to the Mayor at the church. Then go to the cave north of town, squeeze through the small hole in the wall for the Lucida Shard, and talk to Wallace. On the way out the ghost Serena asks for something from town: examine the guardian statue by the weapon shop, then the stone in the church's north east corner, and take her the Serene Necklace." },
	{ ch = { 13, 13 }, areas = { "F27", "H19", "D14" }, boss = "Gadrongo", text = "From Wormwood Creek go north, then west, to Western Wormwood and the Bowhole. The boss at the bottom is Gadrongo, whose attack can paralyse. Take the Wyrmlight Bow from the pedestal." },
	{ ch = { 13, 14 }, areas = { "F28", "F29", "F30", "F32", "F33", "M13" }, text = "Go west from Wormwood Creek to Wormwood Canyon, stand on the dragon's face and fire the Wyrmlight Bow to make a bridge of light. Go round the mountains to Upover, in the middle of the Wyrmsmaw region. Talk to the Mayor in the north east, then the guard outside the cave to the right of the Mayor's house." },
	{ ch = { 13, 14 }, areas = { "D16" }, boss = "Greygnarl", text = "Go through the Magmaroo, six floors and the summit, to the boss, Greygnarl. Afterwards, leave the area for a scene and go back to Upover. Talk to the man in purple armour at the town's entrance." },
	{ ch = { 14, 14 }, areas = {}, text = "Leave your companions at Stornway's inn: the next part is on your own. In Upover, talk to the old woman at the Magmaroo entrance; she wants Drunken Dragon from the brewery down the stairs west of her. Take it to her, then fly to Magmaroo Peak, beat the beast on the southern path, and talk to Greygnarl. Wear the dragon warrior armour he gives you and ride him." },
	{ ch = { 14, 14 }, areas = { "S07" }, text = "In Gortress, examine the door of your cell, go upstairs and talk to Sterling. Visit the graveyard, examine the barrier, and talk to the soldiers in the east corner and the south corner, then Sterling by the middle bridge. The next day, go to the gallows in the north. Then fly to Stornway to get your companions back." },
	{ ch = { 14, 14 }, areas = {}, boss = "Goreham-Hogg", text = "Back in Gortress, go up the watch tower, beat the armour guarding the shield generator and turn it off. Sterling opens the way to the boss, Goreham-Hogg, on the first floor; heal at the blue light first. His chest holds the Ultimate Key: use it on the prison doors downstairs, then talk to Sterling." },
	-- (story steps 1501-1502: to the Realm of the Almighty; 1503 on: back, and on to Gittingham Palace)
	{ ch = { 15, 15 }, st = { 1501, 1502 }, areas = { "X01", "X03", "X05", "S14" }, text = "All the fyggs are back. Board the Starflight Express: it waits on the 4th floor of the Observatory, at the top. In the front carriage, talk to Sterling and ask for the Realm of the Almighty. There, go north up the glowing stairs to the Temple of the Almighty, talk to Apus Major, Stella and Sterling, then on up to the top of the temple, step into the light and offer the fyggs. Press the guide key in the Realm for the way." },
	{ ch = { 15, 15 }, st = { 1503, 1599 }, areas = { "X01", "X03", "X05", "S14" }, text = "Back at the Observatory after the Realm of the Almighty. Talk to Stella and Sterling, and board the Starflight Express: it waits on the 4th floor, at the top. In the front carriage, talk to Sterling, then talk to him again and choose Gittingham Palace. You land by a blue tree: walk north until an evil barrier stops you; Celestria takes it away. Go on north into Gittingham Palace." },
	{ ch = { 14, 15 }, st = { 1400, 1500 }, areas = { "X01", "X03" }, text = "At the Observatory, talk to Apus Major on the second floor: he is in the big room behind the main hall of the 1st floor. In the hall, take the exit called way into the big room behind the hall, where Apus Major is: auto walk goes up the stairs just inside the door outside and along the upper walkway to it. Then go up to the fourth floor, talk to him again by the Starflight Express and board it. In the Realm of the Almighty, go to the top of the second floor, step into the light and offer the fyggs. Then talk to Stella and Sterling, and take the train to Alltrades Abbey." },
	{ ch = { 15, 16 }, st = { 1500, 1601 }, areas = { "F34", "C04" }, boss = "Godwyn", text = "Travel east from Gortress through the Gittish Empire to Gittingham Palace. Bosses: Hootingham-Gore with two Bad Karmours at the entrance (beat the Karmours first, and use attacks, not spells, on him), Goresby-Purrvis at the top of the outdoor part, then King Godwyn upstairs, who attacks twice a turn and removes your buffs: bring Multiheal or two healers." },
	{ ch = { 16, 17 }, areas = { "D17", "C04" }, text = "King Godwyn is beaten. On level 2 of Gittingham Palace, the middle door's shining barrier is gone (the floor in front of it hurts: Safe Passage stops that). Go through it and down the stairs, past the priest, into the Oubliette, and down to its sixth floor, where Corvus is chained in the middle room. Free him; the battle you cannot win and a long scene follow. At the Observatory, take the fygg from the great tree, board the Starflight Express, talk to Sterling, eat the fygg, and talk to him again; the Realm of the Mighty is the last dungeon." },
	{ ch = { 17, 18 }, areas = { "X04" }, boss = "Corvus", text = "The Realm of the Mighty: level 43 or more is a good idea. Goreham-Hogg is on the third floor, Hootingham-Gore on the eighth; at the fork after him the main way is west. Jump into the purple pit at the end of the red carpet. Then Goresby-Purrvis, and Corvus on the throne. Go back out of the double red doors; at the second one a scene drops you in the middle, where touching the big glowing red ball starts Barbarus. Heal first: after him comes Corvus, the last boss. Keep Multiheal and Magic Barrier going." },
	{ ch = { 19, 99 }, areas = {}, text = "The story is finished. Next: in Porth Llaffan, find Jona in the shack in the far south east, stay at the inn until night, talk to the ghost on the shore and say no. Then wear a flowing dress from Wormwood Creek, a watermaul wand from Gleeba and a silver shield from Stornway, see Jona, and follow her to Tywll Cave to fight Lleviathan again. You get Sterling's Whistle, to call the Starflight Express anywhere and fly to new places. Treasure map grottos are the main thing to do after the story." },
}
-- the keys and where you get them
KEY_FROM = {
	{ ch = 8, text = "Cap'n Max Meddlin gives it to you in his tent in the north east of Dourbridge, for mini medals" },
	{ ch = 10, text = "it is on the roof of Gleeba's palace, inside the big oval building, which you go into from the north" },
	{ ch = 14, text = "it is in the chest you get after beating Goreham-Hogg in Gortress" },
}
-- doors the story keeps shut, by where they are: when they open
STORY_DOORS = {
	{ code = "C01", label = "treasure room", text = "King Schott opens it as your reward, once you have dealt with the Wight Knight's business at Brigadoom" },
	{ code = "C04", label = "throne room", text = "talk to him and beat him, and it opens" },
	{ code = "C04", label = "middle door", text = "the shining barrier goes once King Godwyn is beaten" },
}
guide = { prog = {}, loaded = false, boss = nil, boss_story = 0, boss_step = nil }
GUIDE_FILE = DIR .. "dq9-access-guide.txt"
function guide_load()
	guide.loaded = true
	local f = io.open(GUIDE_FILE, "r")
	if not f then return end
	for line in f:lines() do
		local ch, idx, st = line:match("^(%d+)=(%d+)@(%d+)")
		if ch then guide.prog[tonumber(ch)] = { idx = tonumber(idx), st = tonumber(st) } end
	end
	f:close()
end
function guide_save()
	local f = io.open(GUIDE_FILE, "w")
	if not f then return end
	local ks = {}
	for ch in pairs(guide.prog) do ks[#ks + 1] = ch end
	table.sort(ks)
	for _, ch in ipairs(ks) do f:write(ch, "=", guide.prog[ch].idx, "@", guide.prog[ch].st, "\n") end
	f:close()
end
-- you have got as far as step idx (kept per chapter, with the story number at the time, so going
-- back to an older save does not count it)
function guide_reach(idx)
	if not guide.loaded then guide_load() end
	local now = story_now()
	local ch = now // 100
	local p = guide.prog[ch]
	if p and p.st <= now and p.idx >= idx then return end
	guide.prog[ch] = { idx = idx, st = now }
	guide_save()
end
local function guide_has(t, v) for _, x in ipairs(t or {}) do if x == v then return true end end return false end
-- the step you are on now
function guide_step()
	if not guide.loaded then guide_load() end
	local now = story_now()
	local ch = now // 100
	local cands = {}
	for i, s in ipairs(GUIDE) do
		if ch >= s.ch[1] and ch <= s.ch[2] then cands[#cands + 1] = i end
	end
	if #cands == 0 then
		-- a chapter not in the guide: the nearest step before it
		for i, s in ipairs(GUIDE) do if s.ch[1] <= ch then cands = { i } end end
		if #cands == 0 then cands = { 1 } end
	end
	-- exactly known from the story number
	for _, i in ipairs(cands) do
		local s = GUIDE[i]
		if s.st and now >= s.st[1] and now <= s.st[2] then return i end
	end
	-- how far you have got in this chapter (and the chapters before, for steps that run on)
	local best = cands[1]
	for c = ch - 1, ch do
		local p = guide.prog[c]
		if p and p.st <= now and p.idx >= best and guide_has(cands, p.idx) then best = p.idx end
	end
	-- (a step pinned to story numbers you are past is done)
	while GUIDE[best].st and now > GUIDE[best].st[2] and guide_has(cands, best + 1) do best = best + 1 end
	-- where you are now: a later step of this chapter that happens here
	local code = (map_code() or ""):sub(1, 3)
	for _, i in ipairs(cands) do
		if i > best and guide_has(GUIDE[i].areas, code) and not (GUIDE[i].st and now > GUIDE[i].st[2]) then best = i break end
	end
	return best
end
-- every so often: arriving somewhere moves the guide on
guide_last_code = nil
function guide_tick()
	if frame % 60 ~= 0 then return end
	local code = (map_code() or ""):sub(1, 3)
	if code ~= "" and code ~= guide_last_code and not in_battle() then
		guide_last_code = code
		local i = guide_step()
		if i and guide_has(GUIDE[i].areas, code) then guide_reach(i) end
	end
	-- a boss beaten: the story moved on during that battle
	if guide.boss and not in_battle() and frame - battle_seen_frame > 120 then
		if story_now() > guide.boss_story then guide_reach(guide.boss_step + 1) end
		guide.boss = nil
	end
end
-- a battle starting ("Morag draws near!"): is it a boss of the guide?
function guide_hear(text)
	if guide.boss or not text then return end
	local who = text:match("^(.-) draws? near!") or text:match("^(.-) appears?!")
	if not who then return end
	who = who:gsub("^[Tt]he ", "")
	for i, s in ipairs(GUIDE) do
		if s.boss and who:find(s.boss, 1, true) then
			guide.boss, guide.boss_story, guide.boss_step = s.boss, story_now(), i
			return
		end
	end
end
-- what the locked doors here need
function guide_doors(skip)
	local out = {}
	local ok, list = pcall(build_nearby_g)
	if not ok or type(list) ~= "table" then return out end
	local ch = story_now() // 100
	local seen = {}
	for _, d in ipairs(list) do
		local skipped = false
		for _, gid in ipairs(d.gids or {}) do if (skip and skip[gid]) or seen["g" .. gid] then skipped = true end end
		if d.kind == 1 and d.locked and not seen[d.label] and not skipped then
			seen[d.label] = true
			for _, gid in ipairs(d.gids or {}) do seen["g" .. gid] = true end
			local name = d.label:gsub(", opens with .*$", ""):gsub(", locked from this side$", ""):gsub(", locked$", ""):gsub("^locked ", "")
			if d.lock_key and KEY_FROM[d.lock_key] then
				local k = KEY_FROM[d.lock_key]
				local key = KEY_NAMES[d.lock_key]
				if ch >= k.ch + 1 then
					out[#out + 1] = name .. " opens with " .. key .. ", which you should have by now: " .. k.text .. ". Walk into the door with it to open it."
				elseif ch == k.ch then
					out[#out + 1] = name .. " opens with " .. key .. ": " .. k.text .. "."
				else
					out[#out + 1] = name .. " opens with " .. key .. ", which you get later in the story: " .. k.text .. "."
				end
			elseif door_opens_inside(u16(MAPID), d.gids) then
				out[#out + 1] = name:gsub(", left$", ""):gsub(", right$", "") .. " is locked from this side: you unlock it from its other side, so find the way round to there."
			else
				local why = nil
				local code = map_code() or ""
				for _, s in ipairs(STORY_DOORS) do
					if code:sub(1, #s.code) == s.code and name:find(s.label, 1, true) then why = s.text end
				end
				out[#out + 1] = name .. " is kept shut by the story for now" .. (why and (": " .. why) or "; it opens later") .. "."
			end
		end
	end
	return out
end
-- Step by step through a dungeon, by the part of it you are in (the map), until its boss is
-- beaten (the story number moves past "before"). Door notes: what opens a locked door (by map
-- number and door part number). The words are from walkthroughs of each dungeon.
DUNGEON_GUIDE = {
	-- The Gortress (S07), chapter 14: the same steps in all its parts, by how far the story has
	-- gone (1404 the first days in the prison, 1405 after Sterling's plan, 1406 the break out).
	S07 = { name = "The Gortress", before = 1499 },
	-- The Realm of the Mighty (X04), chapter 17: Corvus's realm, from the Starflight to the summit
	-- (from walkthroughs, fitted to the maps: the outside is 4400, Interior 1 is L1 behind the left
	-- door, Interior 2 to 7 are L2 to L6, the discs and the summit above)
	X04 = { name = "the Realm of the Mighty", before = 1799,
		M00 = function()
			local _, py = player_pos()
			local t = {
				"Outside, at the bottom, where the Starflight lands. Step on the blue panel on the ground (blue panels are not in the lists): stairs appear up to the terrace. On the terrace, in Doors, take left door, into L1, Interior 1: the way in. Right door is the shortcut into the room off the walled garden, locked until you open it from inside, after L5. Two chests on the terrace to the west, one a mini medal.",
				"The walled garden, at the bottom of the long vine, after L5: treasure chest 4 holds a seed of life. In Exits, way into the room off the walled garden; in there, in Doors, door out to the front, the right door of the two: walk into it to open the shortcut. After that, from the garden, auto walk to anything at the front goes through the room by itself. To go on: in Exits, way into L6, Interior 7, at the top, by the long vine (auto walk climbs the vine first).",
				"Higher up, outside: blue panels make bridges and stairs appear, and red vines are the ladders in Items. From L1's other part's exit outside: step on the blue panel, cross the bridge east, climb the ladder to a seed of skill, come back down, north up the ramp and west, step on the next blue panel and climb its stairs, then in Exits, way into L2, Interior 2, up on the ledge above the doors. From L2's exit outside, east up the blue stairs to way into L3, Interior 3, the lower of its two, high up.",
			}
			if x04_in_garden(player_pos()) then t[1], t[2] = t[2], t[1] end
			if py and py > 20 then
				t[1] = "Outside, at the top, after L5. In Items, treasure chest 4: auto walk climbs down the long vine to the walled garden (a seed of life). Then the room off the garden and its door, the shortcut (step 2). Then in Exits, way into L6, Interior 7, at the top, by the long vine."
			end
			return t
		end,
		M04 = function()
			local px, py, pz = player_pos()
			local t = {
				"L1, Interior 1. In Exits, door into Interior 1-C, far west: the way on, into L1's other part. The other doors into Interior 1-C cannot be reached from the ground. Treasure chest 3, east behind the railing, comes later (step 2).",
				"L1's upper part, the north east, which you come down to from L2. Down the ramp to the east, then in Items, ladder, bottom end; up it onto the walkway, and south along it to treasure chest 3. Back up to L2: in Exits, stairs up to L2, Interior 2, from L1's upper part.",
			}
			if pz and pz < -38 or (px and px > 20 and pz and pz < -27 and py and py < 2.6) then
				t[1], t[2] = t[2], t[1]
			end
			return t
		end,
		M05 = { "B1, Interior 1-A. Follow the path north and up the stairs: in Exits, the one to L1." },
		M06 = { "B2, Interior 1-B. North to a chest with a seed of magic, then the stairs on the room's west side: in Exits, the one to B1, Interior 1-A." },
		M07 = {
			"L1's other part, Interior 1-C, the first time, from L1: east and up the stairs, west to a chest with mirror armour; back, south through the stone arch, as far south as you can: in Exits, the one to B2, Interior 1-B.",
			"Back up from B1: north, east along the path, and down the stairs: in Exits, exit outside. Outside: step on the blue panel, cross the bridge east, climb the ladder to a seed of skill, come back down, north up the ramp and west, step on the next blue panel and climb its stairs, then in Exits, way into L2, Interior 2, up on the ledge above the doors.",
		},
		M08 = { "L2. Go east, then all the way south to a blue chest in the south east corner (pots to the west). Then the south west corner: in Exits, exit outside. Outside, east up the blue stairs to way into L3, Interior 3, the lower of its two, high up. Side trip: the stairs down to L1 lead to L1's upper part, and treasure chest 3 behind the railing." },
		M09 = {
			"L3. Go north east and follow the path south: in Exits, exit outside, to a chest with Yggdrasil dew. Come back in. Lieutenant Goreham-Hogg, a boss, is in the list of people. Heal first. Light hurts him most, ice too; fire and darkness barely touch him.",
			"After him: the south west corner has a chest with a mini medal. The way on: in Doors, door to a big room with stairs up, another door and a treasure chest; then in Exits, the stairs up to L5. The exits to L4 lead to a side trip.",
		},
		M10 = {
			"L4 is a side trip. The way on is L5: in Exits, way down to L3, the nearer one, by the south entrance; in L3, in Doors, door to a big room with stairs up, another door and a treasure chest; then in Exits, the stairs up to L5.",
			"L4's side trip, for two blue chests: in Exits, way down to L3, north east corner; then south, unlock the door, north east to a blue chest. Back up on L4, south to a way out to the ledge outside, and west over the blue bridge to another blue chest.",
		},
		M11 = { "L5. The way on: in Exits, way out, south, to the outside high up, by the top of the long vine. First, the chests: east over the blue bridge, south to a chest with a ruby of protection. Then north to the north east island, west to the north west island, over the bridge at its south east end going east, along the path to a red vine; climb it and follow the path. At the fork, north to treasure chest 1, a blue chest at the tip of the walled path; then south, east over a blue bridge, and south to the way out." },
		M12 = { "The room off the walled garden. North to a blue chest, treasure chest in Items. Then in Doors, door out to the front, the right door of the two: walk into it to open the shortcut back to where the Starflight lands, if you want to leave and heal. To go on: in Exits, way back out to the walled garden, then way into L6, Interior 7, at the top, by the long vine (auto walk climbs the long vine)." },
		M13 = {
			"L6, Interior 7. In Exits, exit outside, south, to the red vine and its blue chest. Outside, climb the red vine, the ladder in Items, to a blue chest, come back down, and back in at the bottom. Then north, west, north up the stairs, and west to the cells, the rooms behind the doors in a row upstairs. A blue chest in one cell, and east of it a red chest with a seed of therapeusis.",
			"Out of the cells: in Exits, exit outside, north east, upstairs: the way on, to the blue stairs and Hootingham-Gore. Outside, west up the blue stairs, through the door, and talk to Hootingham-Gore, a boss, in the list of people. Heal first. He often casts Bounce, so hit him rather than cast spells at him; light hurts him most.",
		},
	},
	-- The Oubliette (D17), under Gittingham Palace, after King Godwyn: six floors down to the
	-- prisoner in the last cell (from walkthroughs; the floors are B1 to B6, maps 8701 to 8706)
	D17 = { name = "the Oubliette", before = 1699,
		M01 = {
			"The first floor of the Oubliette. One path only: from the stairs go east, then south, then west past a couple of cells, then north, and follow the path to the stairs down at its end.",
		},
		M02 = {
			"Go east to a hole in the wall: a hidden tunnel leads to two chests, battler's bracers and a mini medal. Come back through the tunnel.",
			"The stairs down are in the south west corner.",
		},
		M03 = {
			"The prison floor. North first: the bookshelves have recipes. Then on north to the cells: open every cell door and talk to every Celestrian inside; they are the captives you came for.",
			"When they are all free, the stairs down are in the north east corner.",
		},
		M04 = {
			"Follow the straight path to the middle area, then go east and follow the path to its end, to the stairs down.",
		},
		M05 = {
			"A winding path. At the fork keep going north, to an island with a hole in its middle; go west round it, then on to the stairs down in the north east corner.",
		},
		M06 = {
			"The last floor. Follow the straight path to a broken bridge, then go to the east wall and cross the boxes, going south. The path leads to a room in the south: go in and head east, opening the blue chest on the way.",
			"At the end is a cell. Heal first, then open it and talk to the one chained in the middle, Corvus, Aquila's teacher. Answer however you like: the battle that follows cannot be won, none of your attacks touch him, so just get through it. A long scene follows, and you end up back at the Observatory.",
		},
		M07 = {
			"Talk to the one chained in the middle, Corvus. Answer however you like: the battle that follows cannot be won, so just get through it. A long scene follows, and you end up back at the Observatory.",
		},
	},
	-- Gittingham Palace (C04), chapter 16, until King Godwyn is beaten (the story stays at 1601
	-- the whole way through). Parts: the palace grounds outside (C04), South, East, West and North
	-- on level 1, North Lv 2, the rooms off the courtyard (M06), Lv 2, Lv 3 and Lv 4, the throne
	-- room. The way is from walkthroughs, fitted to the doors and exits the game has here.
	C04 = { name = "Gittingham Palace", before = 1602,
		M00 = function()
			local _, py, pz = player_pos()
			if py and pz and py < -2.5 and pz > 25 then
				return {
					"You are at the front of Gittingham Palace. The way in is straight ahead: South door, in the doors list. Everything else here is behind it.",
					"Inside, the South part of level 1, the hall splits in two. The right hand corridor leads to the East part, then through its North door into the North part, where six chests are, and on out into the palace grounds: the way on. The left hand corridor leads to the West part and the west half of the North part, which does not reach the chests; its stairs go up to North level 2, with a bookshelf and a way out onto the roof above this door, to a chest with a mini medal.",
					"The route after that: back through the East part and out into the palace grounds, the rooms off the grounds, up through levels 2 and 3, then up to Goresby-Purrvis at the top. Press the guide key in each part for its steps.",
				}
			end
			return {
				"The palace grounds, outside. The ground is two long yards, east and west, joined at the south end; ramparts run above them, and the middle is the highest part, with the throne room door at its top.",
				"Coming out of the East part by the East door: the two passages on the ground at the inner edge of the yards lead into rooms. The east one has a chest with a seed of deftness; the west one has a chest with a dark shield. From there go north through a door to a blue healing light, then take the stairs up to level 2.",
				"From level 2, leave by its east exit onto the ramparts. Go north round the wall to a chest with a seed of skill, in the items list.",
				"Then, up in the middle, one of the two doors called door inside, to a room with stairs, two treasure chests and a second door out: that is level 3, with a red chest and a blue one, one of them a mini medal. Go out by its other door and up the central stairs to the top.",
				"At the top, Lieutenant Goresby-Purrvis stands in front of the door to the throne room. Heal first. Talk to him to fight: his multislash hits everyone, and his upward slice can hit very hard. When he is beaten, the door opens: go through, cross the bridge north and climb the stairs to King Godwyn.",
				"King Godwyn has two forms. The second attacks twice a turn, uses fire spells and a wave that cancels your buffs: keep healing rather than buffing, and have sage's elixirs ready.",
			}
		end,
		M01 = {
			"The South part of level 1, the entrance hall. It splits into two corridors. The right hand one, north east, leads to the East door, into the East part: the way on, and the way to the North part's six chests.",
			"The left hand one, north west, leads to the West door, into the West part, and from there into the west half of the North part, which is walled off from the chests. Its stairs lead up to North level 2: a bookshelf with Secrets of the Supreme Sage, and a way out onto the roof above the front door to a chest with a mini medal. Optional.",
		},
		M02 = {
			"The East part of level 1. Two chests here, in the items list: a mini medal and a reckless necklace.",
			"The North door, in the north west corner, leads into the east half of the North part, where six chests stand in a walled square open on its east side: a mini medal, a celestial spear and 5000 gold among them. From there, stairs lead up to North level 2, with the book Secrets of the Supreme Sage on a shelf (optional: it starts the quest that opens up the Sage vocation).",
			"When you are done, the way on is the other door, the one out into the palace grounds. Outside, the two passages on the ground lead into rooms with a seed of deftness and a dark shield, then on to a healing light and the stairs up to level 2.",
		},
		M03 = {
			"The West part of level 1, off the left hand corridor of the entrance hall. Its North door leads into the west half of the North part, which is walled off from the six chests; stairs there lead up to North level 2, with a bookshelf and a way out onto the roof to a chest with a mini medal.",
			"For the chests and the way on: back out by the exit to the South part, through the entrance hall to its East door, the East part, and that part's North door.",
		},
		M04 = function()
			local px = player_pos()
			local chests = "Six chests stand in a walled square in the middle, three red and three blue, among them a mini medal, a celestial spear and 5000 gold; the square is open only on its east side."
			if px and px < -4 then
				return {
					"The west half of the North part, where you come in from the West part. " .. chests .. " This half does not lead to them.",
					"The quick way to them: the stairs up here, to North level 2's west side, and drop through the hole in the floor up there: you land among the chests. Then walk out of their square on its east side and take the east stairs up to North level 2 again, for the bookshelf with Secrets of the Supreme Sage (it starts the quest for the Sage vocation).",
					"The long way: back out by exit to West, through the entrance hall to the East part, and through its North door: you come in on the east side. Up on North level 2's west side, a door also leads out onto the west rampart, to a chest with a mini medal above the front door.",
				}
			end
			return {
				"The east half of the North part, where you come in from the East part. " .. chests .. " Open them all from the items list.",
				"Then go back out by exit to East, and in the East part take its other door, out into the palace grounds: the way on.",
				"Optional: the stairs up to North level 2's east side, on this side, lead to a bookshelf, Secrets of the Supreme Sage, that starts the quest for the Sage vocation.",
			}
		end,
		M05 = function()
			local px = player_pos()
			if px and px < 0 then
				return {
					"North level 2, the west side. A big hole in the middle of the floor looks down on the North part's six chests; the bookshelf, with Secrets of the Supreme Sage, is across it on the east side, and no way leads round.",
					"To get to both: drop through the hole (hole in the floor, in the exits list). You land among the six chests below: open them. Walk out of their square on its east side, then take the stairs up to North level 2's east side; the bookshelf is beside the top. Examine it to start the quest for the Sage vocation.",
					"The door out onto the palace grounds' west rampart, here on the west side, leads round the wall to a chest with a mini medal, above the front door. Optional.",
				}
			end
			return {
				"North level 2, the east side. Examine the bookshelf: Secrets of the Supreme Sage, the start of the quest for the Sage vocation (it is in the objects list).",
				"Nothing here leads on. Take the stairs back down, then exit to East, and in the East part its other door out into the palace grounds.",
			}
		end,
		M06 = {
			"The rooms off the palace grounds, on the ground floor. One side has a chest with a seed of deftness, the other a chest with a dark shield (the items list).",
			"Go north through the door to the blue healing light: walk into it to get your HP and MP back. Then the stairs up, to level 2. (After King Godwyn, a priest is here to save with.)",
		},
		M07 = {
			"Level 2. A bookshelf on the west side has recipes; stairs on the east side lead up to more bookshelves with recipes, level 3's north room. Both are optional.",
			"The way on is the exit on the east side, out onto the ramparts: north round the wall to a chest with a seed of skill, then into the middle by one of the doors to a room with stairs and two treasure chests, up towards Goresby-Purrvis.",
			"A door here with a shining barrier is kept shut until King Godwyn is beaten; it then leads down to the Oubliette.",
		},
		M08 = {
			"Level 3, in the middle of the palace. A red chest and a blue chest here, one of them a mini medal: go round the room to them.",
			"Then go out by the other door and up the central stairs to the top, where Goresby-Purrvis guards the throne room door. Heal before you talk to him.",
		},
		M09 = {
			"The way to the throne room. Cross the bridge north and climb the stairs; King Godwyn is at the top. Heal and get ready before you talk to him: two forms, the second attacks twice a turn and cancels your buffs.",
		},
	},
	-- The Realm of the Almighty (X03), chapter 15, before the fyggs are offered
	X03 = { name = "The Realm of the Almighty", before = 1502,
		M01 = {
			"The Realm of the Almighty, the lower part, where the Starflight Express sets you down. The way on is north, up the long glowing stairs: stairs to Realm of the Almighty 2, in the exits list. The doors at the top open as you come.",
		},
		M02 = {
			"The upper part of the Realm: the long stairs up from where you come in, then a square at the top. Straight ahead, north, is the Temple of the Almighty. Go in by its door: Temple of the Almighty door, in the doors list. (The side steps on either side of the door lead into the same hall, but the door is the easy way.)",
			"Side trips, optional: on the right, east, exit to Small Temple 2, a small temple with three inscriptions on the walls telling the Almighty's story. A guide also tells of a small temple off the west side with a red chest, a white knight's shield.",
			"The way on is inside the temple: Apus Major, Stella and Sterling wait just inside the door, and the way up is further in, at the north end of the hall.",
		},
		M03 = {
			"The Temple of the Almighty. Apus Major, Stella and Sterling wait just inside the door; talk to them. The way on is up: stairs up to the temple's top floor, the way on, in the exits list. There are two, on the raised sides of the hall, left and right; from whichever side you are on, pick the one you can get to. Up there, walk to the light.",
		},
		M04 = {
			"The temple's top floor, the grassy room. The light is up on the raised platform in the middle, north of the stairs you came up: it is in the objects list. Walk to it. Apus Major gives you the fyggs: examine the light and offer them. A long scene follows, and you are taken back to the Observatory.",
		},
		M05 = {
			"A small temple, off the west side of the Realm's upper part. Its red chest holds a white knight's shield. Then back out the way you came.",
		},
		M06 = {
			"A small temple, off the east side of the Realm's upper part, with three inscriptions on the walls, in the objects list, telling the Almighty's story. Nothing else is here: exit to Realm of the Almighty 2 takes you back out. The way on is the stairs up beside the Temple of the Almighty's door.",
		},
	},
	-- Tywll Cave (D06): the shore and the high ledge outside, the 1st floor with two side caves,
	-- the 2nd floor in two parts that do not join, the far side, then Cuddiedig Cliff (S05),
	-- where Lleviathan is. The exits are named in EXIT_NAMES_XY.
	D06 = { name = "Tywll Cave", before = 704,
		M01 = function()
			local _, py = player_pos()
			if py and py > 5 then
				return {
					"You are on the high ledge above the cave mouths. The way on is the west cave mouth on the ledge, to the 2nd floor and on to Lleviathan, in the exits list.",
					"Optional first: the east cave mouth on the ledge leads to a side part of the 2nd floor with a couple of chests, one of them a seed of agility. It does not lead on, so come back out the same way.",
					"The cave mouth under the ledge is right below you and cannot be reached from up here. To get back down: the slope at the west end of the ledge goes down to the raised rocks, where the stairs down to the cave mouth, into the 1st floor, are.",
				}
			end
			return {
				"You are outside Tywll Cave, down by the shore. Optional: a red chest at the south east of the beach, and a blue chest to the west, past the cave mouths, in the items list.",
				"The way in is the cave mouth at the west end, down some steps from the raised rocks: stairs down to the cave mouth, into the 1st floor, in the exits list.",
				"You come back out of the 1st floor by the cave mouth under the ledge. From there, climb up onto the high ledge above it: west and up onto the raised rocks, then up the slope at the west end of the ledge. Up there, the west cave mouth on the ledge is the way on.",
				"Auto walk does not always manage the steps between the shore, the raised rocks and the ledge. If it says As close as you can get, walk the last bit yourself, or try the beacon.",
			}
		end,
		M02 = {
			"The 1st floor: rocks to walk on in the water. From where you came in, go right, the east, then north over the rocks. On the next island, go west, then south, to a chest with iron kneecaps.",
			"Then go north until there is an opening on your left: opening into a side cave, north, in the exits list. Inside, go north to a chest with ultramarine mittens, then come back out.",
			"Go west and climb the stairs to the other opening: opening up the stairs into a side cave, north west. Inside is a chest with a mini medal. Come back out.",
			"The way on: go back until you can go south over the rocks. On that island go east over the rocks, then south, to exit outside, under the ledge. Outside, climb up onto the high ledge and go in at the west cave mouth on the ledge.",
		},
		M03 = {
			"A side cave off the 1st floor, with one chest: ultramarine mittens through the north opening, a mini medal through the north west one up the stairs. Open it, then go back out: exit back to the 1st floor in the exits list.",
			"Back on the 1st floor, the way on is south over the rocks, then east and south to exit outside, under the ledge.",
		},
		-- (two parts that do not join: which one you are in is whether the way on can be reached)
		M04 = function()
			local n = nav_ready()
			local px, py, pz = player_pos()
			local on = nil
			if n and px then
				local ok, R = pcall(reach_region3, n, px, py, pz, {}, 60000)
				if ok and R and R.cells then on = reach_near(R, 22.1, -11.4) < 2 end
			end
			if on == false then
				return {
					"You are in a side part of the 2nd floor; it does not lead on. Its chests, one of them a seed of agility, are in the items list.",
					"When you are done, take exit outside, to the east end of the ledge, walk west along the ledge, and go in at the west cave mouth on the ledge.",
				}
			end
			return {
				"You are in the part of the 2nd floor that leads on. Follow the west edge of the room to a chest with a mini medal.",
				"Go back, and where there are rocks to the north you can walk on, go north to the top, then east, to a chest with 1500 gold coins.",
				"Then go back down the first rocks and head east: stairs down to the far side of the cave, the way on, in the exits list.",
			}
		end,
		M05 = {
			"The far side of the cave, outside. Optional: go north along the rocks, then west and south, to a chest with blue jeans. On the east side there is a pot to break.",
			"Heal before going on. The way on is north: stairs up to Cuddiedig Cliff, where Lleviathan is, in the exits list.",
		},
	},
	S05 = { name = "Cuddiedig Cliff", before = 704,
		M01 = {
			"Cuddiedig Cliff. Go to the north edge of the cliff and watch the scene; then check Lleviathan, the boss, to fight him.",
			"Lleviathan attacks once a turn: a hit on one of you, or a swipe at the whole party. He has no weakness to any spell, so use your strongest. Keep everyone above about 40 HP and heal after each swipe.",
			"Afterwards you get a Fygg. Back in Porth Llaffan, talk to Jona south of the church, then the man in blue on the boat by the item shop, and choose to sail. Next stop: Slurry Quay.",
		},
	},
	-- the Tower of Trades (T01): outside its door (opened with the Bow party trick), seven
	-- floors (T01M01 to T01M07) and the Ceremonial Chamber (T01M08), where the boss is
	T01 = { name = "Tower of Trades", before = 699,
		M00 = function()
			local bow = nil
			for _, d in ipairs({ "up", "right", "left", "down" }) do
				local l = trick_list(d)
				for k, n in ipairs(l) do
					if n == "Bow" and not bow then bow = { d = d, list = l, k = k } end
				end
			end
			local how
			if bow then
				how = "Bow is on B and " .. bow.d .. (#bow.list > 1 and (", with " .. table.concat(bow.list, ", then ")) or "") ..
					". Walk up to the door so you face it, then hold B and press " .. bow.d .. ". You bow and the door opens; then walk north through it, into the 1st floor."
			else
				how = "Bow is not on any button yet. Press X for the menu, go to Misc., then Assign Party Tricks, pick a row, for example B and right, and press A. " ..
					"The list of tricks has two pages: press right until it says next page, find Bow and press A. Then press B to leave; that keeps your choice. " ..
					"Back at the door, face it, hold B and press that direction. (Bow is taught by the priest on the first floor of Alltrades Abbey.)"
			end
			return {
				"You are outside the Tower of Trades. The tower door is north of you, up the steps; it is the door in the doors list. It only opens when you do the Bow party trick in front of it. If it is open already, just walk in.",
				how,
				"Inside are seven floors and the boss, the Master of Nu'un, at the top. Heal and stock up on medicinal herbs first; Zoom takes you back to Alltrades Abbey to rest.",
			}
		end,
		M01 = {
			"The 1st floor. Optional: the barrels in the south west and south east corners hold items; check them.",
			"The way on: stairs up to the 2nd floor, north east, in the exits list. The north west stairs go to the same floor, but the north east ones are closer to its chests.",
		},
		M02 = {
			"The 2nd floor. Three chests stand in a row in the middle of the south side, past the door in the south east corner: go south along the east side, through that door, then west along the south wall. They are in the items list.",
			"The way on: stairs up to the 3rd floor, in the middle of the floor. Keep going round from the chests until you can head into the middle; auto walk can take you there.",
		},
		M03 = {
			"The 3rd floor. Optional: a chest with a mini medal in the south east corner. Read the inscription to the north if you like.",
			"The way on: stairs up to the 4th floor, in the north west corner.",
		},
		M04 = {
			"The 4th floor; you come in at the north west. Two chests: one in the north, a short way east of where you come in, with 1200 gold coins, and one on the east side. The floor is a maze of walls: to reach the east chest, the way goes west and south round the middle, then east along the south and up, so auto walk may seem to head the wrong way at first.",
			"The way on: stairs up to the 5th floor, in the south east corner.",
		},
		M05 = {
			"The 5th floor; you come in at the south east. A chest with iron gauntlets, good armour for the arms, is north of the middle, towards the east.",
			"The rooms in the corners: barrels in the north east one, pots to break in the north west one. Nothing else.",
			"The way on: stairs up to the 6th floor, in the north, up the middle of the floor.",
		},
		M06 = {
			"The 6th floor has nothing to find. Go past the columns to the stairs up to the 7th floor, in the middle of the room; they are right by where you come in.",
		},
		M07 = {
			"The 7th floor, the last. Just north of the stairs is an inscription to read. Chests: a mini medal in the south west corner, and magic water, which restores MP, in the north east corner.",
			"Heal everyone and save your MP. The way on is the shining gate to the Ceremonial Chamber, in the north: past it waits the boss.",
		},
		M08 = {
			"The Ceremonial Chamber. Talk to the man in the middle of the room and watch the scene; then the boss, the Master of Nu'un, attacks.",
			"He acts twice a turn and has about 800 HP. He casts Woosh on the whole party for 35 to 40 each, a lightning spell on one of you, and drains a caster's MP. Keep everyone above about 50 HP, and heal with Heal or Midheal as soon as Woosh hits.",
			"When he casts Buff his defence goes up and hits do little: then attack with spells like Frizz or Crack instead. Wind spells, Woosh and Zam, do little to him.",
			"Afterwards you get a fygg. Go back to Alltrades Abbey, with Zoom, and talk to the Jack of Alltrades in the north of the building, twice, to be able to change vocations. Then head south to Porth Llaffan.",
		},
	},
	-- Heights of Loneliness (D07): outside, floors 1 to 3 (vines up between ledges), two caves
	-- off floor 3 (floors 4 and 5), floors 6 and 7, then outside again and up to Zere Rocks (M07),
	-- where the boss is. Ladders and vines are in the items list; auto walk climbs a run of them.
	D07 = { name = "Heights of Loneliness", before = 803,
		M00 = {
			"Outside the Heights of Loneliness. The Mountain Hut is behind you, to the south; rest there first if you need to. The way in is the cave entrance to the north, in the exits list.",
			"Inside, the way goes up through seven floors to Zere Rocks at the top, where the boss waits. Vines and ladders join the ledges: they are in the items list, and auto walk climbs them for you, one after another when it takes more than one.",
		},
		M01 = {
			"Floor 1. Optional: a chest with a mini medal, up the ladder on the west side; pick the ladder up in the items list and auto walk takes you up it.",
			"The way on: the exit north, up to floor 2, in the exits list. The path goes east round the edge of the room to it.",
		},
		M02 = {
			"Floor 2. You come in at the south. Three vines go up from the ground, and the ledges above have more.",
			"Optional chests, in the items list: a blue chest up the vine to the north west, and a chest with a seed of deftness up the eastern vine, to the north. Pick a chest and auto walk climbs the right vine for it; come back down the same vine afterwards.",
			"The way on, up to floor 3: the vine to the north, west of the seed vine, then a short vine up from that ledge, then a long path round, east and back west along a narrow ledge, to a last vine up. That last one is the vine up to floor 3, in the exits list: pick it and auto walk climbs each vine on the way. The stairs in the north east corner lead nowhere.",
		},
		M03 = {
			"Floor 3. The way on is a long climb: follow the path up to a bridge, cross it to the east, climb the vine at the far east end, then go along the long vine to the door, on to floor 6, in the exits list.",
			"Optional: the first hole you reach on the way up, in the exits list, is a cave. Go through it to the far end and out onto a ledge with a chest of kitty litter. Then go back in by the hole beside the chest and back through the cave to here.",
			"Optional: before you cross the bridge, a vine to the west leads up to a chest with a mini medal. Pick the chest in the items list and auto walk climbs to it.",
			"Auto walk may not manage the long vine at the end. If it stops on the vine, keep pressing the way the door is until you reach it.",
		},
		M04 = {
			"A cave off floor 3. Go through it, west, to its far exit, which comes out on the ledge with the kitty litter chest. The way you came in goes back to floor 3.",
		},
		M05 = {
			"A cave off floor 3. One exit comes out on the ledge with the kitty litter chest; the other goes back east through the cave to the rest of floor 3.",
			"The ledge with the chest goes nowhere else: after the chest, come back in here and go back through the cave.",
		},
		M06 = {
			"Floor 6. Go north, then west up the stairs: the way on, to floor 7, in the exits list.",
		},
		M07 = {
			"Floor 7. Follow the path round to the exit to the south: the way on, outside, in the exits list.",
		},
		M08 = {
			"The ladder room off floor 1, on the way to the mini medal chest. The way back is in the exits list.",
		},
		M09 = {
			"Outside, near the top. Follow the path round, then south. A man called Christopher Collapsus lies on the stairs: talk to him. If you have a special medicine, made in the alchemy pot, giving it to him finishes his request, and he gives you a treasure map.",
			"North of him, west of the stairs, is a blue chest, in the items list. Then go up the stairs to Zere Rocks: the way on, in the exits list. The boss is up there; heal first.",
		},
	},
	-- The Bad Cave (D09), north of Bloomingdale: sit in the kidnappers' chair on floor 1's ledge,
	-- down their ladder, east into the caves below, west along them and back up to floor 1's far
	-- side, then down through B1 and B2 to Tyrantula. Floor 1 is in pieces that only join through
	-- the caves, so its steps go by the piece you are standing in.
	D09 = { name = "The Bad Cave", before = 904, done_at = 904, done_text = BAD_CAVE_AFTER,
		M00 = function()
			if story_now() == 903 and not bad_cave_ready() then return bad_cave_not_yet() end
			return {
			"Outside the Bad Cave, north of Bloomingdale. Two cave entrances face you, to the north, in the exits list. The left one, up on the higher ground, is the way in: it takes you onto a ledge inside, where the kidnappers have a table. The right one, by the sign saying no admittance, only leads to the kidnappers' door, which stays locked for now.",
			"Heal before you go in. Inside: walk to the end of the ledge to overhear the kidnappers, read the sign by their table, sit in the chair at the table, climb down the ladder they put out, then go through the caves and down two floors to the boss, Tyrantula.",
			}
		end,
		M01 = function()
			local n = nav_ready()
			local px, py, pz = player_pos()
			local R = n and px and reach_region3(n, px, py, pz, {}, 8000, 0.25)
			local function has(x, z, y) return R and reach_near3(R, n, x, z, y) end
			if py and py > 3.0 and has(13.4, 13.0, 3.9) then
				if story_now() == 903 and not bad_cave_ready() then return bad_cave_not_yet() end
				local heard, read = door_cond(0x40002), flag_bit(STORY_BASE + 0x8C, 0xD9)
				local t = {}
				if not heard then
					t[#t + 1] = "Floor 1, on the kidnappers' ledge. First walk east along the ledge to its end, above the kidnappers' door: you overhear them talking. It is in the objects list: end of the ledge, above the kidnappers' door. Until you have heard them, the chair only says it is a rickety old chair."
				end
				if not read then
					t[#t + 1] = (heard and "Floor 1, on the kidnappers' ledge. You have overheard the kidnappers. Now " or "Then ") .. "go to the table in the middle of the room and read the sign beside it, in the objects list: walk to it and press A. The chair does nothing until you have read it."
				end
				t[#t + 1] = ((heard and read) and "Floor 1, on the kidnappers' ledge. You have overheard them and read their sign. Now " or "Then ") .. "sit in the lone chair at the table, the rickety old chair in the objects list: walk to it, press A, and say yes."
				t[#t + 1] = "A kidnapper comes out to talk to you, then puts down a ladder beside the ledge. Climb down it: pick it in the items list, and auto walk takes you down. Then pick the hole to the east, hole, east, down into the caves, in the exits list: the mod's map shows walls round the foot of the ladder that are not really there, so auto walk heads straight for the hole."
				return t
			end
			if has(25.0, 18.4, 1.6) then
				return { "Floor 1, inside the right-hand entrance. The kidnappers' door, to the north, is locked until you have sat in the chair at their table: go back out and in by the left entrance. Once the door is open, it is another way down into the caves." }
			end
			if has(2.5, -30.4, 1.6) and not has(-3.3, -30.0, 1.6) then
				return { "A nook on floor 1. The chest here, in the items list, has a Hephaestus' flame. It goes nowhere else: go back down into the caves, then take the exit at their west end, way out, west end." }
			end
			if has(-3.3, -30.0, 1.6) then
				return { "Floor 1, the north side. The way on is way on, west, through a side room, in the exits list: it comes out on floor 1's far side, where the way down to B1 is." }
			end
			if has(-29.4, -16.8, 1.6) then
				return {
					"Floor 1, the far side. The way on is way on, west, down to B1, in the exits list.",
					"Optional first: a blue chest, in the items list, up on a ledge in the middle of the room.",
				}
			end
			return { "Floor 1, below the kidnappers' ledge. The way on is the hole to the east: hole, east, down into the caves, in the exits list. Auto walk heads straight there, though the mod's map shows walls round you that are not really there. The ladder back up to the ledge is in the items list." }
		end,
		M02 = {
			"The caves under floor 1. Optional: the kidnappers' room in the north east, with cupboards and barrels and two chests, all in the items list. The cell door in the middle needs a key you do not have yet.",
			"Then follow the narrow path west. At the west end two exits lead up to floor 1. Take the right one first, way out, west, up to a chest nook: its chest has a Hephaestus' flame. Come back down, then take the westernmost one, way out, west end: it leads on, through a side room, to the way down to B1.",
		},
		M03 = {
			"A side room off floor 1. Walk through it: the way on is the exit to floor 1's far side, in the exits list.",
		},
		M04 = {
			"B1. The way on is the exit down to B2, in the exits list, at the far west. Optional chests on the way, in the items list: one has a mini medal, another 1,700 gold coins.",
			"Metal medleys live down here: they are worth a great deal of experience but run away, so hit them hard and fast.",
		},
		M05 = {
			"B2. The way on is to the north, to the boss, in the exits list.",
			"Careful: the blue chest near that exit is a cannibox, a monster in disguise and a hard fight. Leave it alone unless you are strong.",
		},
		M06 = function()
			if story_now() >= 904 then return BAD_CAVE_AFTER end
			return {
			"The boss's lair. Heal everyone first. Go north: Marion is there. Talk to her; after the scene, examine the monster to fight the boss, Tyrantula.",
			"Tyrantula acts twice a turn. Wind Sickles hits everyone, Venomissile hits everyone and can poison, and a sticky web can stop someone for a turn or two. Keep everyone's HP up and cure poison.",
			"After the fight a scene plays by itself. Then go back to Bloomingdale for the fygg: the next step of the walkthrough says how.",
			}
		end,
	},
	-- The Plumbed Depths (D08), under Gleeba, through the well in the Queen's bathing chamber.
	-- B1 is in three parts: the upper part where you come in; the lower part, reached only
	-- through the ghost king's room (in by its roof, out by its south door); and a ledge at the
	-- top of a ladder with the stairs down to B2. Then B2, its ladder down a hole to B3, and the
	-- boss, the Grand Lizzier (Drak). The names are in EXIT_NAMES_XY and DOOR_NAMES_XY.
	D08 = { name = "The Plumbed Depths", before = 1104,
		M02 = {
			"The Plumbed Depths, B1: the start, under the dried-up well in the Queen's bathing chamber. The way on is north: way on, north, into B1, in the exits list.",
		},
		M03 = function()
			local n = nav_ready()
			local px, py, pz = player_pos()
			local R = n and px and reach_region3(n, px, py, pz, {}, 12000, 0.25)
			local function has(x, z, y) return R and reach_near3(R, n, x, z, y) end
			if has(-3.5, -17.1, 0.8) and not has(-16.3, -5.8, 0.5) then
				return { "B1, at the top of the ladder. The way on is the stairs down to B2, in the exits list. Optional: a pot here, in the items list." }
			end
			if has(-16.3, -5.8, 0.5) then
				return {
					"B1's lower part, out of the ghost king's room. Optional: the red chest to the south west, in the items list, has an enchanted stone.",
					"North of here, under the stone bridge, is the purple door to the jail, in the doors list. The Magic Key opens it, the key from the red chest in the Mirage Mahal's dome. Inside, the cells are locked; the stairs down, west, to the graves lead to a chest with mythril ore. Optional too.",
					"The way on is the ladder in the north east, on the wall of a passage reached through the low archway under the stone bridge, east of the king's room: pick ladder, bottom end, in the items list, and auto walk takes you there and climbs it. Or pick the stairs down to B2 in the exits list, and it goes by the ladder. At the top, take the stairs down to B2.",
				}
			end
			return {
				"B1, the upper part, where you came in. Optional: a barrel and pots along the way, in the items list. Monsters wander here.",
				"The way on goes through the small room in the middle, where the ghost of the old king is: take the stairs up onto the roof of the ghost king's room, and down into it, the way on, in the exits list. The two pots on its roof are optional.",
				"The chest, the purple door, the ladder and the stairs to B2 are all in B1's lower part, which the lists say you cannot reach from here: it is only reached through the ghost king's room, out of its south door.",
			}
		end,
		M04 = {
			"The ghost king's room. Talk to the ghost, in the people list: it is Aqeus, the old king of Gleeba and the Queen's father, who asks you to save her. The bookshelf beside him has alchemy recipes.",
			"Then go out by the south door, out to B1's lower part, the way on, in the doors list.",
		},
		M07 = {
			"The jail, behind the purple door. The cells are locked and stay shut. Take the stairs down, west, to the graves and a chest, in the exits list: the chest in the north of that room has mythril ore.",
			"Then come back and go out by the door back out to B1. The way on is the ladder in the north east of B1's lower part, through the low archway under the stone bridge.",
		},
		M08 = {
			"The graves under the jail. The chest in the north of the room, in the items list, has mythril ore. Then take the stairs back up to the jail, and out to B1: the way on is the ladder in the north of B1's lower part.",
		},
		M05 = {
			"B2, the watery floor. The way on is the ladder down the hole to B3, the way on, in the exits list, north of the middle: pick it, and auto walk takes you there and climbs down it.",
			"Optional chests first, all in the items list: two blue chests in a side room to the south east, a red chest with a mini medal through an archway to the north west, and a red chest with a magic shield through the arch north of the ladder. Barrels to the south east.",
			"Heal before you climb down: the boss is on B3.",
		},
		M06 = {
			"B3. The Queen is calling for help. The way to the left is blocked: go round the other way, to the north west corner, where the Queen and Drak are.",
			"Heal everyone first. Drak has grown huge: he is the boss, the Grand Lizzier. He acts once a turn, with Fire Breath on everyone, Intimidating Scream, which can stop someone acting for a turn, and plain attacks. Keep everyone's HP up; Dragon Slash, a sword skill, does extra damage to him.",
			"After the fight, watch the scene: you get the fifth fygg. Press this again for where the story goes next.",
		},
		M09 = {
			"The boss's room. The boss is the Grand Lizzier, Drak grown huge. He acts once a turn, with Fire Breath on everyone, Intimidating Scream, which can stop someone acting for a turn, and plain attacks. Keep everyone's HP up; Dragon Slash, a sword skill, does extra damage to him.",
			"After the fight, watch the scene: you get the fifth fygg.",
		},
	},
	-- The Old School (D13), under Swinedimples Academy, down the stairs at the founder's grave
	D13 = { name = "The Old School", before = 1206,
		M01 = {
			"The Old School, B1: a library of tall bookshelves. The way on is the stairs down to B2, the way on, in the exits list, at the far end. The way climbs over the shelves, by stairs made of books and two ladders: pick the stairs and auto walk finds the way, by the ladders where it needs them.",
			"Optional chests, in the items list: a blue chest; a red chest with a brainy bracer, down a ladder and through a door; and a red chest with a seed of therapeusis, past a wooden plank across the shelves.",
		},
		M02 = {
			"The Old School, B2. Optional: the bookshelves through the door to the west have recipes, and a red chest to the south has an Einhänder.",
			"The way on is the open door in the wall past the beds, to the classroom, in the exits list. It is the long way round, through the west: a pot blocks the narrow passage there, and auto walk smashes it on the way. Heal before you go in: the boss is inside.",
		},
		M03 = {
			"The classroom. The missing pupils are being lectured by the ghost of Sir Sternivus Swinedimple, the founder. Talk to the ghost, in the people list, and he becomes the boss, the Dreadmaster.",
			"He casts Zammle on everyone, Crackle, Double Trouble, which lets him act twice, and Psych Up, which makes his next attack far stronger: heal after it, or defend. Keep everyone's HP up. After the fight you get the last fygg.",
		},
	},
	-- The Bowhole (D14): the hollow outside (D14), the first cave with its three holes (M01),
	-- four floors down (M02, M04, M05, M06), a short cut room (M03), and the boss's hall (M07).
	D14 = { name = "The Bowhole", before = 1399,
		M00 = {
			"The Bowhole, outside. The way in is the cave mouth at the north end, exit to Cave 2 - in the exits list; Serena's prayer has cleared the barrier there.",
			"Optional first: three chests to the east, in the items list. The locked door in the north east, Cave 4 - door, opens from inside the cave later, as a short cut back here.",
		},
		M01 = {
			"Cave 2, the first cave. Optional: the ghost at the north end, Dr Earlybird, in the people list, teaches you the party trick Weird Dance.",
			"The way down is one of three holes in the floor, each in the exits list as exit to Cave 3 -, basement. All three drop to the same floor, so walk into whichever is nearest.",
		},
		M02 = {
			"Cave 3, the first basement. Chests, all in the items list: a few in the north west, a red one with a mini medal; one in the south west; a prayer ring to the south; and gold in the far east.",
			"Optional short cuts: in the far south east, stairs up to Cave 4 -, a little room with a door out to the hollow by the entrance; open it and it stays open, a quick way back in after a rest. Two doors in the middle of the floor open only from one side, from the north.",
			"The way on: the stairs down in the north east, exit to Cave 5 - B2 in the exits list.",
		},
		M03 = {
			"Cave 4, the short cut room. One exit goes back down into Cave 3; the other is the door out to the hollow outside, by the entrance. Go through it once and it stays open.",
		},
		M04 = {
			"Cave 5, the second basement. Chests, in the items list: one far to the north, with a holy talisman; one in the north west; and two together in the south east, one with light gauntlets.",
			"The way on: the stairs down in the south west, exit to Cave 6 - B3 in the exits list.",
		},
		M05 = {
			"Cave 6, the third basement. Chests, in the items list: a blue chest to the north, and a red chest with a gold bar down a side passage in the east.",
			"Liquid metal slimes turn up on this floor: a lot of experience, but they run, so hit hard and fast. The guides suggest being around level 33 for the boss.",
			"The way on: the stairs down on the west side, exit to Cave 7 - B4 in the exits list.",
		},
		M06 = {
			"Cave 7, the fourth basement. Go straight north to the building at the far end, exit to Cave 8 - B4 Interior. Heal first: the boss is inside.",
		},
		M07 = {
			"The boss's hall. Examine the stone statue to start the fight with Gadrongo, a beast.",
			"He acts once a turn. His Ground Pound hits the whole party hard, or one member very hard; Heart Breaker can paralyse; he sometimes uses Burning Breath. Keep one person on healing, and use skills strong against beasts. Sleep, paralysis and the like do not work on him.",
			"After the fight, examine the pedestal for the Wyrmlight Bow. Then Evac out, go back to Wormwood Creek, and cross the bridge opposite the way in to Wormwood Canyon: stand on the panel there and use the bow.",
		},
	},
	-- The Magmaroo (D16): the game's floors L1 to L6 are its maps Lv 1 to Lv 7 (L1 is M02 and M03,
	-- L2 is M04, L3 is M05 to M07, L4 M08, L5 M09 and M10, L6 M11), then the summit (M12) and
	-- Greygnarl's lair (M13).
	D16 = { name = "The Magmaroo", before = 1499,
		M02 = {
			"The Magmaroo, L1. Optional: north east, then east, then south to a way outside, with a blue chest out there.",
			"The way up: the stairs in the north west, in the exits list.",
		},
		M03 = {
			"Outside on L1: a blue chest, in the items list. Then go back in and take the stairs up in the north west.",
		},
		M04 = {
			"L2. Chests, in the items list: one with 1,500 gold to the north west, across the lava (each step on lava hurts a little); and a seed of defence in the south east corner.",
			"A red chest with a mini medal stands up on a ledge in the north, where the list says no way there. You get to it from L3: its stairs in the north come down onto that ledge.",
			"The way on: the stairs to the 4th floor that you can reach, in the exits list. The other one, out of reach, is the way down to the ledge from above.",
		},
		M05 = {
			"L3. Optional: the stairs down in the north go to L2's ledge, with the red chest and its mini medal.",
			"The way on: south to the way outside. Out there, go west, then south where you can, for a red chest with saint's ashes; then on west to the stairs up to L4.",
		},
		M06 = {
			"L3, past the way outside. Go west; where you can turn south, a red chest with saint's ashes, in the items list. Then on west to the stairs up to L4, in the exits list.",
		},
		M07 = {
			"L3, on the way to L4. The way on is the stairs up to L4, in the exits list. The red chest with saint's ashes is south of the way west, if you have not opened it.",
		},
		M08 = {
			"L4, a tangle of stairs. Left from where you come in, stairs go up onto a high platform; a walkway under it only has pots.",
			"On the platform, go west and take the stairs down. South, then east down a slope onto the dirt path at the level of the lava, and follow it east to a red chest with a Hades' helm. It is cursed: do not wear it.",
			"The way on: follow the dirt path back west, past where you came down, then round to the north west and up the next stairs. North across an empty area, past stairs, then down stairs on the right onto another dirt path. Follow it north to stairs up, then east along the top to the stairs up to L5. The walls keep you off the lava; auto walk knows the way.",
		},
		M09 = {
			"L5. Optional: south, past the stairs up, to a room outside at the far south, with a chest of safety boots.",
			"The way on: the stairs up.",
		},
		M10 = {
			"The room outside on L5: the chest with safety boots, in the items list. Then go back in and take the stairs up.",
		},
		M11 = {
			"L6: go south and out to the summit.",
		},
		M12 = {
			"The summit. Follow the path round, with a blue chest on the way, into the middle to Greygnarl's lair. Heal first.",
		},
		M13 = {
			"Greygnarl's lair. He is a dragon: Fire Breath hits everyone, Blinding Light makes your attacks miss more, and he hits hard. Dragon Slash, a sword skill, does extra damage to him.",
			"After the fight he will not help. Leave, Zoom back to Upover, and talk to the man in purple armour by the entrance; the story guide has the rest.",
		},
	},
	-- Gerzuun (D12): the ruined village inside Mount Ulzuun (M01), its huts and cellar (M02 to
	-- M06), and the way to the Bodura grass: the Hidden Passage (M07) and the Depths (M08). No
	-- boss; the steps stay for the optional chests.
	D12 = { name = "Gerzuun", before = 99999,
		M01 = {
			"Gerzuun, the ruined village inside Mount Ulzuun. You come in at the south east, through the gate Bayarmaa opened. The way to the Bodura grass is the door in the north cave wall: exit to Hidden Passage, in the exits list. Everything else here is optional.",
			"Optional, on the east side: exit to basement, north of the gate, goes down to the old jail, with two chests: a sober ring and Hephaestus' flame. Exit to Church, further north, has only pots.",
			"Optional, in the west: exit to Yurt A, in the south west, has two cupboards to search. The Well, at the far west, goes down to a chest, a cupboard and pots. Exit to Gerzuun - Underground Passage, in the far north west, is not a passage, just a small hut, with a red chest with a mini medal, and a cupboard.",
			"The chests outside are in the items list: some on the ground between the huts, and some a level higher, up on the walkways at the ends of the bridges; a slime crown and a resurrock are among those. Auto walk finds the way up. A chest the list may show by the slanting rock, north of the middle, is not really there: stand on its spot and it is taken off the list.",
			"When you are ready, go through exit to Hidden Passage, in the north cave wall.",
		},
		M02 = {
			"The Church: a small hut with two pots and nothing else. Go back out by the way out in the exits list.",
		},
		M03 = {
			"The old jail under the village. The cells are locked and stay shut. At the north end of the room, a little to the west of where you came in, are two chests, in the items list: a sober ring and Hephaestus' flame. Then go back up by the way out in the exits list.",
		},
		M04 = {
			"Yurt A: two cupboards to search for something random, and nothing else. Go back out by the way out in the exits list.",
		},
		M05 = {
			"The bottom of the well: a chest, a cupboard and two pots close by, in the items list. Then climb back out by the way out in the exits list.",
		},
		M06 = {
			"A small hut in the north west of the village: a red chest with a mini medal, and a cupboard, both in the items list. Then go back out by the way out in the exits list.",
		},
		M07 = {
			"The Hidden Passage: a long way north. The ghosts of the villagers are here, in the people list; talking to them is optional.",
			"At the far north end are the stairs down to the Depths, in the exits list. Take them.",
		},
		M08 = {
			"The Depths, the underground spring. No monsters come here. From the stairs, go south to the strange grass by the water, in the items list, and press A at it to pick the Bodura grass.",
			"Then leave: Evac takes you straight out of Gerzuun, or go back up the stairs, south through the Hidden Passage, and out of the village by the gate in the south east. Take the grass to Batzorig, in the southern Hunters' Yurt.",
		},
	},
	-- Zere Rocks (M07): the slime in the north east house starts the boss, Garth Goyle
	M07 = { name = "Zere Rocks", before = 803,
		M00 = {
			"Zere Rocks, the top of the Heights of Loneliness. Heal everyone first. Go through the door to the north east house, where the slime is, in the exits list. Inside, the slime is just in front of you as you come in, in the people list: talk to it. The bookshelf in that house has alchemy recipes.",
			"Then go back outside: the boss comes for you.",
			"The boss is Garth Goyle. He acts twice a turn, hits one of you for 20 to 30, and about 45 after he psyches himself up. He casts Kabuff, which raises his defence a lot, and Magic Barrier against spells.",
			"Build up tension, for example with Psyche Up, and attack hard when his Kabuff wears off. Keep everyone above about 50 HP.",
			"Afterwards, take the stairs down to the cellar, beside the north east house, in the exits list, and talk to the ghost there for the third fygg. Then use Evac to leave, and head for Bloomingdale.",
		},
	},
	D03 = { name = "Brigadoom", before = 306,
		M01 = {
			"You are in Brigadoom's ruins; you came in at the south. Optional: a chest with a trailblazing bandana, good for a healer, on top of the eastern tower. From down here it is the treasure chest in the items list that says higher up. To get to it, go in through the eastern tower door, then take the exit outside at the top of the stairs inside; that brings you out on top of the tower, next to the chest.",
			"The way on is underground. In the exits list there are two exits to the basement: take the one up and to the left of the entrance, on the north west side of the ruins, just north of the way into the western tower.",
			"The double door on the west side, the bottom door, is up a few steps and locked from this side; the exit to western tower in the exits list is behind it. You unlock it from its other side: through the basement into the western tower, then out of the tower's stairs to the outside. After that it is a short cut in and out, to go back to Zere to rest.",
		},
		-- (the double door unlocked: the way on is through it and up onto the walls)
		M01_open = {
			"The double door on the west side is open. The way on is through it: go up the steps to the double door, through it, and follow the walkway north. It climbs up onto the roof of the northern part of the ruins.",
			"At the north end of the roof is the way into the northern tower: pick exit to northern tower throne room in the exits list; auto walk can take you all the way there from the ruins. Optional: pots on the east side of the roof.",
			"Inside, you come to the second floor of the northern tower, where Morag is. Press this again there for the steps.",
		},
		M02 = {
			"The north western tower: a side room with a treasure chest. It is not on the way to Morag. Go back out, through the double door on the west side and along the walkway north, up onto the roof, to the exit to northern tower throne room.",
		},
		M03 = {
			"The basement. Optional: go north, then east, and follow the eastern path to two chests, with clogs and a mini medal.",
			"Then come back until you can go south. The stairs up on the left lead into the western tower, the way on: pick exit to western tower in the exits list.",
			"Going on south instead leads to a chest with a belle cap, and then a locked door that needs the Ultimate Key, which you only get much later in the story.",
		},
		M05 = {
			"The western tower. Optional: the drawers in the north and a pot in the south hold items. The way on is the stairs to the outside, next to where you came in: pick it in the exits list.",
			"They bring you out on the walkway behind the double door. The double door is just south of you: walk into it from this side to unlock it, so it is a short cut back to the ruins and Zere.",
			"Then follow the walkway north. It climbs up onto the roof of the northern part of the ruins; at its north end, pick exit to northern tower throne room in the exits list, the way into the northern tower, where Morag is.",
		},
		M06 = {
			"The second floor of the northern tower. Optional: go east to the stairs down to the princess's room, with a chest holding a gold bracer, and a portrait, a letter and a diary to read.",
			"Then go round the room clockwise until you find a door to the north: the throne room, where Morag is. Heal and get ready before you go in.",
			"Talk to Morag to fight her. She mostly attacks with her knife, and sometimes casts a spell like Crack or dances; keep your healer's HP up. A mage can cast Sap on her for the first couple of turns. After the fight, talk to the Wight Knight, then to Princess Simona.",
		},
		M07 = {
			"The princess's room. Open the chest for a gold bracer, and examine the portrait, the letter on the bookshelf and the diary.",
			"Then go back up the stairs and round the floor clockwise to the door in the north: the throne room, where Morag is.",
		},
		M04 = {
			"The eastern tower. The chest is not in here: it is outside on top of the tower. Pick exit outside in the exits list, at the top of the stairs a few steps up, and walk into it. You come out on the tower top; the treasure chest is then in the items list, right by you. Open it for the trailblazing bandana.",
			"Then come back in through the same way, go out of the door outside at the bottom, and head for the stairs down to the basement on the north west side of the ruins.",
		},
		doors = { [7301] = { [8] = "it opens from the inside: you unlock it from the western tower. Go down to the basement, up into the western tower, then south to this door; after that it is a short cut." } },
	},
}
-- The Realm of the Mighty above L6: the discs and the summit, one route for all of them
do
	local disc = {
		"After Hootingham-Gore: east, down the stairs at the end and east again to a chest with a rusty sword; then west to a ladder and up. Up the short ladder to a chest with a spellward circlet, south out of the room, east through a door, up the stairs and the ladder; then west and up the stairs.",
		"On the next floor go south and walk off the edge of the red carpet: you drop into an air vent. East to a chest with an elfin elixir, then west to Goresby-Purrvis, a boss: wind, blast and darkness hurt him; fire, ice and light barely do.",
		"After him go north into the palace, east or west up the stairs, and through the middle door. Heal, then talk to Corvus. He attacks twice a turn and builds up tension: light hurts him most. After the scene, go north and examine the sphere: Barbarus, then Corvus again, the last battles of this part.",
	}
	for k = 14, 25 do DUNGEON_GUIDE.X04[string.format("M%02d", k)] = disc end
	-- the summit: the outside of the palace, and the palace
	DUNGEON_GUIDE.X04.M22 = {
		"The outside of the palace at the summit, after Goresby-Purrvis. In Doors, middle door, into the palace at the summit: the way on. The two ways in up on the east and west sides are on the ledge by the top door, which you come out on from the palace's top floor.",
		disc[3],
	}
	-- after Corvus at the top of the palace: out of the palace's middle door, a scene, and you are
	-- by the stairs of light up to the dark sphere (map 4403)
	DUNGEON_GUIDE.X04.M03 = function()
		local _, py = player_pos()
		if story_now() >= 1702 and py and py < 72 then
			return { "The room under the stairs of light, up the ladder from Disc 5: a dead end, the stairs of light are far above. In Exits, exit to Disc 5, back down the ladder. Then in Disc 5, the one to Disc 1; in Disc 1, the one to Disc 2; in Disc 2, the one to Disc 3; and in Disc 3, the one to the stairs of light, down its ladder. That brings you out by the stairs of light, below the dark sphere." }
		end
		if story_now() >= 1702 then
			return { "The stairs of light, north, up to the dark sphere. In People, Corvus, the boss: auto walk takes you straight up the stairs to it. Heal, then press A at the sphere: Barbarus, then Corvus again, the last battles of this part." }
		end
		return disc
	end
	DUNGEON_GUIDE.X04.M23 = {
		"Inside the palace at the summit. Go up the stairs on the east or the west side, then through the middle door at the top, to the palace's top floor. Heal first: Corvus is there. Talk to him; he attacks twice a turn and builds up tension, and light hurts him most.",
		"After the scene, go north and examine the sphere: Barbarus, then Corvus again, the last battles of this part.",
	}
	DUNGEON_GUIDE.X04.M24 = function()
		if story_now() >= 1702 then
			return { "Corvus is beaten, for now, and waits for you below. Leave the palace at the bottom: in Doors, door to the outside of the palace at the summit, out onto the ledge by the top door; then in Exits, way into the palace, up on the west side (or east), back in on the ground floor; then in Doors, door to the outside of the palace at the summit, the middle door. Outside a short scene takes you to the stairs of light; in People, Corvus, the boss, is the dark sphere at the top. Heal before you press A at it: Barbarus, then Corvus again." }
		end
		return { DUNGEON_GUIDE.X04.M23[1], DUNGEON_GUIDE.X04.M23[2] }
	end
	-- back to the dark sphere after Corvus at the top of the palace (beaten, or after a wipe): Disc 1,
	-- 2, 3, then Disc 3's ladder down to the stairs of light
	local SPHERE_WAY = {
		M14 = "Back to the dark sphere: in Exits, exit to Disc 2.",
		M16 = "Back to the dark sphere: in Exits, the one to Disc 3.",
		M17 = "Back to the dark sphere: in Exits, the one to the stairs of light, down its ladder.",
		M19 = "Back to the dark sphere: in Exits, the one to Disc 1; then in Disc 1, the one to Disc 2; in Disc 2, the one to Disc 3; in Disc 3, the one to the stairs of light. The ladder up from here only leads to a dead end under them.",
	}
	-- Disc 1, where Hootingham-Gore was: its three exits, as the lists name them
	DUNGEON_GUIDE.X04.M14 = {
		"L8, Disc 1, after Hootingham-Gore. A side trip first: in Exits, exit to Disc 5, east; down the stairs at the end and east again to a chest with a rusty sword, then come back. The way on is west: in Exits, exit to Disc 2.",
		disc[1]:gsub("^After Hootingham%-Gore: east, down the stairs at the end and east again to a chest with a rusty sword; then west", "From Disc 1's exit to Disc 2: west"),
		disc[2], disc[3],
	}
	for k, line in pairs(SPHERE_WAY) do
		local base = DUNGEON_GUIDE.X04[k]
		DUNGEON_GUIDE.X04[k] = function()
			local b = type(base) == "function" and base() or base
			if story_now() >= 1702 then
				local t = { line }
				for _, x in ipairs(b) do t[#t + 1] = x end
				return t
			end
			return b
		end
	end
end
-- Gittingham Palace after King Godwyn (story 1602): the way down to the Oubliette, from each part
do
	local after_way = "Level 2's middle door is reached from level 2's north side, and the way onto that side is up from the ramparts, which the raised middle of the palace grounds does not reach. From the top, go down the central stairs and into level 3 by one of the two doors (door inside, to a room with stairs, two treasure chests and a second door out). In level 3 take the stairs down to level 2's middle walkway, then the door out south, onto the palace grounds' walkway. From there take the passage up on the east or west rampart, into level 2: on its north side, go to the middle door; its shining barrier is gone now. The floor in front of it hurts; the Safe Passage spell stops that, or just walk across quickly. Behind it, stairs lead down to a room with a priest (save there), and from there the way down to the Oubliette. From the ground instead (out of the East part by its East door, into the palace grounds' east yard): walk round to the passage on the ground, into the west room off the palace grounds, then take the stairs up to level 2, by the healing light; that also brings you onto level 2's north side. The outer west rampart, where North level 2's west door comes out, leads to neither."
	local after = {
		M09 = { "King Godwyn is beaten. Stella says the Celestrians are held somewhere else in the palace: down in the Oubliette, under it. Take the exit here, back down to the top of the palace grounds.", after_way },
		M00 = { "King Godwyn is beaten, and the captive Celestrians are down in the Oubliette, under the palace.", after_way },
		M08 = { "Level 3. Take the stairs down to level 2's middle walkway, then its door out south, onto the palace grounds' walkway; from there take the passage up on the east or west rampart, into level 2, and you come in on its north side. (The other stairs here are in a walled off part with the bookshelves, and the ways out onto the raised middle of the grounds do not reach the ramparts.) On level 2's north side go to the middle door, whose shining barrier is gone now that King Godwyn is beaten. The floor in front of it hurts: Safe Passage stops that, or walk across quickly." },
		M07 = { "Level 2. The door in the middle is open now that King Godwyn is beaten: go through it, and in the room behind it take the stairs down to level 1's middle, by the priest and the way down to the Oubliette. It is reached from level 2's north side; if you are on the walled in walkway in the middle, go out by its door out south, onto the palace grounds' walkway, and take the passage up on the east or west rampart, into level 2. The floor in front of it hurts; the Safe Passage spell stops that, or just walk across quickly. Behind it, stairs lead down to a room with a priest, where you can save, and then the way down to the Oubliette." },
		M06 = { "This floor has the priest, to save with, and the way down to the Oubliette, now that King Godwyn is beaten: both are a few steps from the stairs up to level 2, to the room behind its middle door. Heal at the blue healing light first if you can reach it from here, then go down: the captive Celestrians are on the Oubliette's third floor, and the one Aquila asked you to free is at the very bottom." },
	}
	local rest = "King Godwyn is beaten, and the captive Celestrians are in the Oubliette, under the palace. Go to level 2's middle door, whose shining barrier is gone now: from the palace grounds, up through level 3 (the doors in the middle of the grounds) and down its stairs to level 2, or up the stairs from the rooms off the grounds."
	local G = DUNGEON_GUIDE.C04
	for _, k in ipairs({ "M00", "M01", "M02", "M03", "M04", "M05", "M06", "M07", "M08", "M09" }) do
		local before_part = G[k]
		local a = after[k] or { rest }
		G[k] = function()
			if story_now() >= 1602 then return a end
			if type(before_part) == "function" then return before_part() end
			return before_part
		end
	end
end
function dungeon_guide()
	-- (the map's own number says which part it is: the code in memory is the file's, and the
	-- eastern tower's file is "D03M02")
	local m = MAPIDS[u16(MAPID)]
	local code = m and m[1] or map_code() or ""
	local g = DUNGEON_GUIDE[code:sub(1, 3)]
	if not g or story_now() > g.before then return nil end
	local sub = code:sub(4, 6)
	if sub == "" then sub = g.M00 and "M00" or "M01" end
	local part = g[sub]
	if g[sub .. "_open"] and code_unlocked_shortcut(g) then part, code = g[sub .. "_open"], code .. "open" end
	-- (the boss beaten: what is left to do is elsewhere)
	if g.done_at and g.done_text and story_now() >= g.done_at then part, code = g.done_text, code .. "done" end
	-- (a part can depend on where in it you are: a function that says which steps)
	if type(part) == "function" then
		local ok, p2 = pcall(part)
		part = ok and p2 or nil
		if part then code = code .. "#" .. part[1]:sub(1, 20) end
	end
	if not part then return nil end
	return part, g, code
end
-- notes for this dungeon's locked doors, once per door
function dungeon_door_notes(g)
	local out = {}
	local mapid = u16(MAPID)
	local notes = g.doors and g.doors[mapid]
	if not notes then return out end
	local ok, list = pcall(build_nearby_g)
	if not ok or type(list) ~= "table" then return out end
	local done = {}
	for _, d in ipairs(list) do
		if d.kind == 1 and d.locked and d.gids then
			for _, gid in ipairs(d.gids) do
				if notes[gid] and not done[gid] then
					done[gid] = true
					local name = d.label:gsub(", opens with .*$", ""):gsub(", locked from this side$", ""):gsub(", locked$", ""):gsub("^locked ", ""):gsub(", left$", ""):gsub(", right$", "")
					out[#out + 1] = name .. ": " .. notes[gid]
				end
			end
		end
	end
	return out, done
end
-- each press: the next step of the part of the dungeon you are in; after the last one, the
-- story's next step; then round again. A new part starts from its first step.
guide_press = { code = nil, n = 0 }
-- The walkthrough names exits and doors as the lists read them: after each one it names, where
-- it is in that list from where you stand ("Exits, 7 of 8"). The lists go nearest first, so the
-- numbers are worked out each time a step is read.
function guide_numbers(text)
	if not NEARBY_IN_CATEGORY then return nil end
	local found = {}
	for ci, cname in ipairs(CATEGORIES) do
		if cname == "Exits" or cname == "Doors" or cname == "Items" then
			local l = NEARBY_IN_CATEGORY(ci)
			-- (the part before the first comma, when nothing else in the list starts the same:
			-- "way into the room off the walled garden", "treasure chest 4" when it is opened)
			local heads = {}
			local nns = {}
			for _, it in ipairs(l) do
				local h = (it.label or ""):match("^([^,]+)") if h then heads[h] = (heads[h] or 0) + 1 end
				local n2 = (it.label or ""):match("^(.-) %d+$") or (it.label or ""):match("^(.-) %d+,")
				if n2 then nns[n2] = (nns[n2] or 0) + 1 end
			end
			for k, it in ipairs(l) do
				local keys = {}
				local lab = it.label or ""
				keys[#keys + 1] = lab
				local short = lab:gsub(", it goes %a+$", "")
				if short ~= lab then keys[#keys + 1] = short end
				-- (several alike, numbered "exit to Disc 2 1", "exit to Disc 2 2": the text names them
				-- without the number, and each gets its place)
				local nn = lab:match("^(.-) %d+$") or lab:match("^(.-) %d+,")
				if nn and #nn >= 8 and (nns[nn] or 0) >= 2 then
					local a, b = text:find(nn, 1, true)
					-- (not when the text goes on with a number of its own: "treasure chest 4",
					-- "exit to Disc 2")
					if a and not text:sub(b + 1, b + 1):match("[%w]") and not text:sub(b + 1, b + 3):match("^ %d") then keys[#keys + 1] = nn end
				end
				local hd = lab:match("^([^,]+)")
				if hd and hd ~= lab and heads[hd] == 1 and #hd >= 14 then
					-- (only where the text does not go on with more of a longer name)
					local a, b = text:find(hd, 1, true)
					if a and not text:sub(b + 1, b + 1):match("[%w]") then keys[#keys + 1] = hd end
				end
				-- (named by where it leads: "the one to L5", "the stairs up to L5")
				local f = X04_FLOORS and it.kind == 0 and X04_FLOORS[it.id]
				if f then
					for _, pre in ipairs({ "the one to ", "the ones to ", "the stairs up to ", "the stairs down to ", "the exits to " }) do keys[#keys + 1] = pre .. f end
				end
				for _, key in ipairs(keys) do
					if #key >= 8 then
						local a, b = text:find(key, 1, true)
						if a then
							found[b] = found[b] or { cat = cname, n = #l, idx = {} }
							local fb = found[b]
							if fb.cat == cname then
								local dup = false
								for _, x in ipairs(fb.idx) do if x == k then dup = true end end
								if not dup then fb.idx[#fb.idx + 1] = k end
							end
							break
						end
					end
				end
			end
		end
	end
	local ends = {}
	for b in pairs(found) do ends[#ends + 1] = b end
	if #ends == 0 then return nil end
	table.sort(ends, function(x, y) return x > y end)
	for _, b in ipairs(ends) do
		local fb = found[b]
		table.sort(fb.idx)
		local nums = {}
		for _, x in ipairs(fb.idx) do nums[#nums + 1] = tostring(x) end
		local ns = #nums > 1 and (table.concat(nums, ", ", 1, #nums - 1) .. " and " .. nums[#nums]) or nums[1]
		text = text:sub(1, b) .. " (" .. fb.cat .. ", " .. ns .. " of " .. fb.n .. ")" .. text:sub(b + 1)
	end
	return text
end
function say_guide()
	local part, g, code = dungeon_guide()
	if part then
		if guide_press.code ~= code then guide_press.code, guide_press.n = code, 0 end
		guide_press.n = guide_press.n + 1
		if guide_press.n <= #part then
			local i = guide_press.n
			local text = part[i]
			-- (the short cut already unlocked: no need to unlock it)
			if code_unlocked_shortcut(g) and text:find("walk into it from this side to unlock it", 1, true) then
				text = "They bring you out on the walkway behind the double door, which is unlocked now: your short cut back to the ruins and Zere."
			end
			do local okn, t2 = pcall(guide_numbers, text) if okn and t2 then text = t2 end end
			local head = (i == 1 and (g.name .. " walkthrough, ") or "") .. "step " .. i .. " of " .. #part .. ". "
			local tail = ""
			if i == #part then
				-- (doors this dungeon's steps already explain are left out)
				local _, done = dungeon_door_notes(g)
				local notes = guide_doors(done or {})
				if #notes > 0 then tail = " Other locked doors here: " .. table.concat(notes, " ") end
				tail = tail .. " Press again for the story's next step."
			else
				tail = " Press again for the next step."
			end
			say(head .. text .. tail, true)
			return
		end
		guide_press.n = 0
	end
	local i = guide_step()
	local s = GUIDE[i]
	local parts = { "Next in the story: " .. s.text }
	local doors = guide_doors()
	if #doors > 0 then parts[#parts + 1] = "Locked doors here: " .. table.concat(doors, " ") end
	say(table.concat(parts, " "), true)
end
-- the Gortress' steps, all its parts alike
function gortress_steps()
	local now = story_now()
	if now <= 1404 then
		return {
			"The Gortress, the Empire's prison. Your companions have been taken, so you are on your own for now. In your cell, examine the cell door, then talk to the prisoner next door. After a night's sleep, leave the cell, go in at the door of the small tower in the middle, and up the stairs.",
			"Up top, Sterling waits at the end of the bridge and joins you. On the left of the bridge, a priest saves your game, and a shifty-looking man sells items.",
			"Sterling shows you round. Go to each of these for a short scene: the guards in the south corner; the gallows, north of the pit of cells; the slaves at work in the east corner, with their guard; the graveyard in the west corner; and up the stairs in the north, the glowing wall. Sterling has you walk through it: the Empire's mark on you lets you pass.",
			"When you have seen them all, talk to Sterling by the bridge and tell him you are ready to work. Back in the cells he tells you his plan to escape: agree to help him.",
		}
	elseif now == 1405 then
		return {
			"Sterling has told you his plan. Next morning, go up to the main area: a prisoner is being led to the gallows in the north. Sterling goes for the guard, then tells you how to beat the glowing walls: turn off the machine that makes them, at the top of the watchtower.",
			"First get your companions back. Leave by the exit in the south; the Gortress is now on your Zoom list. Zoom to Stornway, talk to Patty in the Quester's Rest and call your friends back into the party, then Zoom back to the Gortress.",
		}
	end
	return {
		"The break out. With your companions back, go to the watchtower in the north corner. Leave its lower door for now: go up the stairs, through the door, and up the next stairs.",
		"At the top, a soldier guards the machine that makes the glowing walls. Beat him, a Lethal Armour, then examine the machine to turn it off. There is nothing else up there: go back down and outside.",
		"Sterling goes in at the tower's lower door to free the prisoners: follow him. A blue light in a corner heals you all, and the priest outside saves your game. Downstairs, the bookshelves on the left teach you alchemy recipes.",
		"Boss: Goreham-Hogg, in the throne room in the middle of that floor. He is a huge pig who hits hard and can psyche himself up; heal at the blue light before you go in. He drops a tough guy tattoo.",
		"In the throne room are two red chests. Sterling takes a whistle from one; the other holds the Ultimate Key, which opens every lock in the Gortress, and later many other locked doors in the world.",
		"Go left out of the throne room and down the stairs, and walk up to Sterling. Unlock each of the four cells there and examine the cocoon inside each to free who is in it. When all four are free, talk to Sterling.",
		"Optional, with the Ultimate Key: back in your old block of cells, every cell opens now. In one of them, examining a skull finds a mini medal.",
	}
end
for _, k in ipairs({ "M00", "M01", "M02", "M03", "M04", "M05", "M06", "M07" }) do DUNGEON_GUIDE.S07[k] = gortress_steps end
-- Brigadoom's short cut: the door's lock rule says flag 126 opens it
function code_unlocked_shortcut(g)
	if g.name ~= "Brigadoom" then return false end
	return flag_bit(STORY_BASE + 0x8C, 126)
end
guide_step_g, guide_doors_g = guide_step, guide_doors
-- a locked door you unlock from its other side (a rule that unlocks it with no key)
function door_opens_inside(mapid, gids)
	local db = DOOR_LOCKS and DOOR_LOCKS[mapid]
	if not db or not gids then return false end
	local now = story_now()
	for _, gid in ipairs(gids) do
		for _, r in ipairs(db[gid] or {}) do
			if now >= r[1] and now <= r[2] and r[4] == "u" and r[5] == 0 then return true end
		end
	end
	return false
end
-- the door part numbers of the door nearest a spot (a double door has two parts); id: the place
-- it leads to, when known
function door_gids_at(x, z, r, id)
	local out = {}
	local base, n = u32(GIMMICK_PTR), u32(GIMMICK_COUNT)
	if n == 0 or n > 200 or not inram(base, n * 0x74) then return out end
	local bx, bz, bd = nil, nil, r
	for k = 0, n - 1 do
		local g = base + k * 0x74
		if u32(g + 4) == 2 and (not id or u16(g + 0x30) == id) then
			local gx, gz = s32(g + 8) / 4096, s32(g + 0x10) / 4096
			local dd = math.max(math.abs(gx - x), math.abs(gz - z))
			if dd < bd then bx, bz, bd = gx, gz, dd end
		end
	end
	if not bx then return out end
	for k = 0, n - 1 do
		local g = base + k * 0x74
		if u32(g + 4) == 2 and math.abs(s32(g + 8) / 4096 - bx) < 0.6 and math.abs(s32(g + 0x10) / 4096 - bz) < 0.6 then
			out[#out + 1] = u8(g + 0x2D)
		end
	end
	return out
end
-- side words for doors that would otherwise have the same name: along a line for two or three,
-- by side of the place for more ("top, left")
function tell_apart(list)
	if #list < 2 then return end
	local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
	for _, d in ipairs(list) do
		x0, x1 = math.min(x0, d.x), math.max(x1, d.x)
		z0, z1 = math.min(z0, d.z), math.max(z1, d.z)
	end
	if #list <= 3 then
		local across = (x1 - x0) >= (z1 - z0)
		table.sort(list, function(a, b) if across then return a.x < b.x else return a.z < b.z end end)
		local words = across and { "left", "middle", "right" } or { "upper", "middle", "lower" }
		for i, d in ipairs(list) do
			d.label = d.label .. ", " .. ((#list == 2 and i == 2) and words[3] or words[i])
		end
		return
	end
	local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
	local sides = { top = {}, bottom = {}, left = {}, right = {} }
	for _, d in ipairs(list) do
		local dx, dz = d.x - cx, d.z - cz
		local side
		if math.abs(dx) > math.abs(dz) then side = dx < 0 and "left" or "right" else side = dz < 0 and "top" or "bottom" end
		table.insert(sides[side], d)
	end
	for side, sl in pairs(sides) do
		local across = (side == "top" or side == "bottom")
		table.sort(sl, function(a, b) if across then return a.x < b.x else return a.z < b.z end end)
		local words = across and { "left", "middle", "right" } or { "upper", "middle", "lower" }
		for i, d in ipairs(sl) do
			local where = ""
			if #sl == 2 then where = ", " .. (i == 1 and words[1] or words[3])
			elseif #sl == 3 then where = ", " .. words[i]
			elseif #sl > 3 then where = ", " .. i .. " of " .. #sl end
			d.label = d.label .. ", " .. side .. where
		end
	end
end
-- all of the naming: by side, after where they lead, hand-made names, told apart, and locked
function name_doors(ds)
	name_doors_by_side(ds)
	local mapid = u16(MAPID)
	local dest = DOOR_DEST and DOOR_DEST[mapid]
	for _, d in ipairs(ds) do
		d.dest_label = nil
		-- (a name the game shows, or one you have learned by going in, is kept; the game's
		-- builders' names such as "House A" are not)
		if d.kind == 1 and dest and (d.base_label == "door" or d.base_label:match("^House [%w]+ door$")) then
			local best, bd = nil, 1.3
			for _, e in ipairs(dest) do
				local dd = math.max(math.abs(d.x - e[1]), math.abs(d.z - e[2]))
				if d.wx then dd = math.min(dd, math.max(math.abs(d.wx - e[1]), math.abs(d.wz - e[2]))) end
				if dd < bd then best, bd = e[3], dd end
			end
			d.dest_label = best
		end
	end
	-- a door inside this map: the room on the far side from you
	local sides = DOOR_SIDES and DOOR_SIDES[mapid]
	local px, _, pz = player_pos()
	if sides and px then
		-- the part of the map you can walk to: a side in it is the side you are on
		local R = nil
		local nv = nav_ready()
		if nv and not nv.reach_big then
			local ok, r = pcall(reach_region, nv, px, select(2, player_pos()), pz, true)
			if ok and r and not r.truncated then R = r end
		end
		for _, d in ipairs(ds) do
			if d.kind == 1 and not d.dest_label and d.base_label == "door" then
				for _, e in ipairs(sides) do
					if math.abs(d.x - e[1]) < 1.0 and math.abs(d.z - e[2]) < 1.0 then
						local ina = R and reach_near(R, e[3], e[4]) < 0.8
						local inb = R and reach_near(R, e[6], e[7]) < 0.8
						if ina and not inb then d.dest_label = e[8]
						elseif inb and not ina then d.dest_label = e[5]
						elseif R then
							-- a door somewhere else: name the room behind it, the smaller of the two
							d.dest_label = (#e[5] > 0 and e[5]:match("big room")) and e[8] or e[5]
						else
							local da = (px - e[3]) ^ 2 + (pz - e[4]) ^ 2
							local db = (px - e[6]) ^ 2 + (pz - e[7]) ^ 2
							d.dest_label = da > db and e[5] or e[8]
						end
						break
					end
				end
			end
		end
	end
	-- doors named after where they lead: the plain side names are only for the rest
	local named = {}
	for _, d in ipairs(ds) do if d.dest_label then d.label = d.dest_label named[#named + 1] = d end end
	rename_doors(ds)
	-- the Observatory's 1st floor: a hall with ten doors round it, and ten rooms that the game
	-- keeps on one map. In the hall, say which door each is, counted from the way in at the
	-- south ("2nd door on the left, a room with bookshelves"); in the rooms, the door of the
	-- one you are in is the door back to the hall, and the other rooms' doors are left out.
	pcall(observatory_doors, ds)
	-- the same name twice or more: say where each one is (among the ones you can walk to, and
	-- apart from that among the ones in other rooms)
	if reach_mark then pcall(reach_mark, ds) end
	local groups = {}
	for _, d in ipairs(ds) do
		if d.kind == 1 then
			local k = d.label .. (d.unreachable and "#far" or "")
			groups[k] = groups[k] or {} table.insert(groups[k], d)
		end
	end
	for _, list in pairs(groups) do tell_apart(list) end
	-- locked now?
	for _, d in ipairs(ds) do
		if d.kind == 1 then
			local gids = d.gids
			if not gids then
				if d.gdoor then gids = door_gids_at(d.x, d.z, 0.6)
				else gids = door_gids_at(d.wx or d.x, d.wz or d.z, 2.6, d.id) end
				d.gids = gids
			end
			local locked, key = door_lock(mapid, gids)
			d.locked, d.lock_key = locked, key
			if locked then
				if d.label:match("^door") then d.label = "locked " .. d.label else d.label = d.label .. ", locked" end
				if key then d.label = d.label .. ", opens with " .. KEY_NAMES[key]
				elseif door_opens_inside(mapid, gids) then
					-- (a door you unlock from its other side: say so)
					d.inside_lock = true
					d.label = d.label:gsub(", locked$", ", locked from this side"):gsub("^locked ", "") .. (d.label:match("^locked ") and ", locked from this side" or "")
				end
			end
		end
	end
end
function rename_doors(ds)
	local key = (map_code() or ""):sub(1, 6) .. "#" .. u16(MAPID)
	local list, all = DOOR_NAMES_AT[key], DOOR_NAMES_ALL[key]
	if not list and not all then return end
	for _, d in ipairs(ds) do
		if d.kind == 1 then
			local named = false
			for _, e in ipairs(list or {}) do
				if math.abs(d.x - e[1]) < 1.0 and math.abs(d.z - e[2]) < 1.0 then d.label, named = e[3], true break end
			end
			if not named and all and d.label ~= "door outside" and not d.label:match("^stairs") then
				d.label = all
			end
		end
	end
end
-- Playing together: the other players' heroes in the party (the party's people with a player's
-- marker at +0x37c; the companions have none). Here: where they are; on another map: which.
function other_players()
	local out, mine = {}, hero_obj()
	for k = 0, 3 do
		local p = u32(PLAYER_PTR + 4 * k)
		if inram(p, 0x380) and p ~= mine and u32(p + 0x37c) ~= 0 then
			local rec = u32(p + 0x130)
			local name = inram(rec, 0x40) and cstring(rec + 0x24, 12) or ""
			if not printable(name) or name == "" then name = "player " .. (k + 1) end
			local x, z = s32(p + 0x44) / 4096, s32(p + 0x4C) / 4096
			local map = u16(p + 6)
			if map == u16(MAPID) then
				out[#out + 1] = { label = name, x = x, z = z, obj = p, posoff = 0x44, player = true }
			else
				local m = MAPIDS[map]
				local where = m and m[2] or "another place"
				local px, _, pz = player_pos()
				out[#out + 1] = { label = name .. ", not here: in " .. where, x = px or 0, z = pz or 0, player = true, elsewhere = true }
			end
			PLAYER_OBJS = PLAYER_OBJS or {}
			PLAYER_OBJS[p] = frame
		end
	end
	return out
end

local function build_nearby()
	local px, _, pz = player_pos()
	if not px then return {} end
	local list = characters()
	do   -- (the other players: in their own list, not among the people)
		local pl = other_players()
		if #pl > 0 then
			local keep = {}
			for _, it in ipairs(list) do if not (it.obj and PLAYER_OBJS and PLAYER_OBJS[it.obj] == frame) then keep[#keep + 1] = it end end
			list = keep
			for _, it in ipairs(pl) do list[#list + 1] = it end
		end
	end
	for _, m in ipairs(monsters()) do list[#list + 1] = m end
	for _, m in ipairs(map_items()) do list[#list + 1] = m end
	for _, m in ipairs(sparkles()) do list[#list + 1] = m end
	local ds = {}
	for _, d in ipairs(doors()) do ds[#ds + 1] = d end
	for _, d in ipairs(town_doors()) do ds[#ds + 1] = d end
	name_doors(ds)
	-- many exits into the same place (the archways all round a tower): list only the nearest
	-- (only exits that would be read out the same: ones the mod names, "way out, west end", each
	-- go somewhere different and are all listed, though they lead to the same map)
	local same = {}
	local function gk(d) return tostring(d.id) .. "|" .. (d.exit_label or d.label or "") end
	for _, d in ipairs(ds) do
		if d.kind == 0 then same[gk(d)] = (same[gk(d)] or 0) + 1 end
	end
	local nearest = {}
	for _, d in ipairs(ds) do
		if d.kind == 0 and same[gk(d)] >= 3 then
			local dd = (d.x - px) ^ 2 + (d.z - pz) ^ 2
			if not nearest[gk(d)] or dd < nearest[gk(d)][2] then nearest[gk(d)] = { d, dd } end
		end
	end
	for _, d in ipairs(ds) do
		local k = gk(d)
		d.exit_label = d.exit_label or d.label
		if d.kind == 0 and same[k] >= 3 then
			if nearest[k][1] == d then
				d.label = d.exit_label .. ", nearest of " .. same[k]
				list[#list + 1] = d
			end
		else
			list[#list + 1] = d
		end
	end
	local key = place_key()
	for _, p in ipairs(places) do
		if p.code == key and p.kind == "mark" then list[#list + 1] = { label = p.label, x = p.x, z = p.z, mark = true } end
	end
	-- story spots you have to walk to before the story goes on (in the objects list, until you
	-- have been there)
	for _, e in ipairs(event_spots()) do
		local lb = EVENT_LABELS[u16(MAPID) .. ":" .. (e.key:match("^%d+:(%d+):") or "")]
		if lb and not e.label:find("already seen", 1, true) then
			list[#list + 1] = { label = lb .. (e.not_yet and (", " .. e.not_yet) or ""), x = e.x, z = e.z, fy = e.fy, story_spot = true }
		end
	end
	for _, sp in ipairs(sea_places()) do list[#list + 1] = sp end
	for _, v in ipairs(vehicles()) do list[#list + 1] = v end
	-- People with the same name get a number each ("old man 1", "old man 2"), always the same one
	-- for the same person while you are here (counted in the game's own order of people)
	do
		local groups = {}
		for _, it in ipairs(list) do
			if it.obj and not it.thing and not it.item and not it.monster and it.label then
				-- (the name can be learned later: start again from it when it is not the numbered one)
				if not it.base_label or it.label ~= it.numbered_label then it.base_label = it.label end
				local g = groups[it.base_label] or {}
				groups[it.base_label] = g
				g[#g + 1] = it
			end
		end
		for base, g in pairs(groups) do
			if #g > 1 then
				table.sort(g, function(a, b)
					local ka, kb = tostring(a.key or ""), tostring(b.key or "")
					if ka ~= kb then return ka < kb end
					if a.x ~= b.x then return a.x < b.x end
					return a.z < b.z
				end)
				-- (a name with more after a comma: the number goes after the name itself,
				-- "royal guard 2, across the counter")
				for k, it in ipairs(g) do
					local head, tail = base:match("^(.-)(, .*)$")
					it.label = head and (head .. " " .. k .. tail) or (base .. " " .. k)
					it.numbered_label = it.label
				end
			end
		end
	end
	-- someone standing where a shopkeeper, innkeeper or priest stands says so: "weapon and armour
	-- shop, big man in a horned helmet"
	do
		local spots = SERVICE_SPOTS[u16(MAPID)]
		if spots then
			for _, it in ipairs(list) do
				if it.obj and not it.thing and not it.item and not it.monster and it.label then
					for _, sp in ipairs(spots) do
						if (it.x - sp[1]) ^ 2 + (it.z - sp[2]) ^ 2 < 1.3 ^ 2 and not it.label:find(sp[3], 1, true) then
							it.label = sp[3] .. ", " .. it.label
							it.numbered_label = it.label
							break
						end
					end
				end
			end
		end
	end
	-- Everything else with the same name gets a number each too ("treasure chest 1", "treasure
	-- chest 2, opened", "exit to Gittingham Palace 1"), the same number for the same thing while
	-- you are here: monsters by their place in the game's list, the rest by where they are.
	-- (", opened" does not make a name different: the number stays when a chest is opened.)
	do
		local groups = {}
		for _, it in ipairs(list) do
			local person = it.obj and not it.thing and not it.item and not it.monster
			if it.label and not person and not it.mark then
				-- (a thing kept from one list to the next: start again from its own name)
				if not it.nb_base or it.label ~= it.nb_label then it.nb_base = it.label end
				local key = it.nb_base:gsub(", opened$", "")
				local g = groups[key] or {}
				groups[key] = g
				g[#g + 1] = it
			end
		end
		for _, g in pairs(groups) do
			if #g > 1 then
				table.sort(g, function(a, b)
					if a.obj and b.obj and a.obj ~= b.obj then return a.obj < b.obj end
					if math.abs(a.x - b.x) > 0.05 then return a.x < b.x end
					return a.z < b.z
				end)
				for k, it in ipairs(g) do
					local base = it.nb_base
					local head, tail = base:match("^(.-)(, .*)$")
					it.label = head and (head .. " " .. k .. tail) or (base .. " " .. k)
					it.nb_label = it.label
				end
			end
		end
	end
	for _, it in ipairs(list) do it.d = math.sqrt((it.x - px) ^ 2 + (it.z - pz) ^ 2) end
	if reach_mark then reach_mark(list) end
	-- things you can walk to first, nearest first; then the ones in other rooms
	table.sort(list, function(a, b)
		if (a.unreachable or false) ~= (b.unreachable or false) then return not a.unreachable end
		return a.d < b.d
	end)
	return list
end
function build_nearby_g() return build_nearby() end

local sel_item = nil
local function announce_selected()
	local it = nearby[selected]
	if not it then say("Nothing nearby.") return end
	sel_item = it
	it.code = here_code()
	-- (a chest up a vine: auto walk climbs there, so not "no way there")
	local how = ", no way there from here"
	if x04_garden_via(it) then how = ", through the room off the walled garden"
	elseif it.unreachable and item_note(it) then
		how = ", " .. ((it.item or it.kind == 0) and ladder_route_known(it) and "by ladders, " or "") .. item_note(it)
	elseif it.unreachable and (it.item or it.kind == 0) and ladder_route_known(it) then how = ", by ladders" end
	if it.elsewhere then say(it.label .. ". " .. selected .. " of " .. #nearby) return end
	say(it.label .. ", " .. directions_to(it.x, it.z) .. (it.unreachable and ((it.level and ", " .. it.level or "") .. how) or "") .. ". " .. selected .. " of " .. #nearby)
end

-- Categories for the nearby list: N and B (or the controller) only go through the chosen one.
CATEGORIES = { "Players", "People", "Monsters", "Items", "Sparkly spots", "Doors", "Exits", "Vehicles", "Objects", "Marks" }   -- (Events taken out: not useful)
-- these are always offered, even when there are none here, so you know they exist
ALWAYS_SHOWN = { ["Monsters"] = true, ["Sparkly spots"] = true }
local category = 2      -- (People; Players, the first, is there only when playing together)
-- what is on the far side of a door you have just gone through, in the same map (the Quarantomb's
-- gate: "Through door. In here: jar, stairs to basement.")
function through_summary(door, px, pz, sx, sz)
	if not door or not door.x then return nil end
	-- the way through: the door's own facing, or else the way you came
	local nx, nz = door.nx, door.nz
	if not nx then
		if not sx then return nil end
		nx, nz = door.x - sx, door.z - sz
		local l = math.sqrt(nx * nx + nz * nz)
		if l < 0.5 then return nil end
		nx, nz = nx / l, nz / l
	end
	local side = (px - door.x) * nx + (pz - door.z) * nz
	if not door.nx then side = 1 end
	if math.abs(side) < 0.05 then return nil end
	local got = {}
	for _, it in ipairs(build_nearby()) do
		if it ~= door and it.x and it.z and not it.monster and it.label then
			local s2 = (it.x - door.x) * nx + (it.z - door.z) * nz
			local d2 = (it.x - px) ^ 2 + (it.z - pz) ^ 2
			-- (ahead of the door, not off to one side in another room)
			local lat = math.abs((it.x - door.x) * nz - (it.z - door.z) * nx)
			if s2 * side > 0 and math.abs(s2) > 0.5 and math.abs(s2) < 25 and lat < 12 and not it.unreachable then
				local name = it.label:gsub(":.*$", ""):gsub(", story character$", "")
				got[#got + 1] = { name = name, d = d2 }
			end
		end
	end
	if #got == 0 then return nil end
	table.sort(got, function(a, b) return a.d < b.d end)
	local names, seen = {}, {}
	for _, g in ipairs(got) do
		if not seen[g.name] then seen[g.name] = true names[#names + 1] = g.name end
		if #names >= 4 then break end
	end
	return "In here: " .. table.concat(names, ", ") .. "."
end
-- Towns (2) and other places (1) as the world map shows them, where they are on the ocean you sail
-- (the game's data/map/w_offset.bin): { map, kind, x, z, name }
WORLD_PLACES = {
	{ 100, 2, -60.06, -24.23, "Stornway" },
	{ 200, 2, 51.31, 0.83, "Gleeba" },
	{ 400, 1, 5.91, -59.71, "Gittingham Palace", no_sail = "the ship cannot take you there: the Gittish Empire has no coast to land on. The story takes you there later, and after that the Starflight Express flies there" },
	{ 1100, 2, -100.19, -26.04, "Angel Falls" },
	{ 1200, 2, -75.21, -51.71, "Zere" },
	{ 1300, 2, -39.54, -51.72, "Coffinwell" },
	{ 1500, 2, -0.52, 15.94, "Porth Llaffan" },
	{ 1700, 2, 49.49, 32.65, "Zere Rocks" },
	{ 1800, 2, 29.95, 29.95, "Dourbridge" },
	{ 1900, 2, 28.12, 56.21, "Bloomingdale" },
	{ 2000, 2, 47.95, -35.28, "Batsureg" },
	{ 2100, 2, 96.22, -25.50, "Swinedimples Academy" },
	{ 2200, 2, -42.20, 14.21, "Wormwood Creek" },
	{ 2300, 2, -70.28, 31.86, "Upover" },
	{ 4200, 2, -2.88, -4.42, "Alltrades Abbey" },
	{ 7100, 1, -79.23, -18.77, "The Hexagon" },
	{ 7301, 1, -95.97, -71.85, "Brigadoom" },
	{ 7400, 1, -59.39, -67.09, "Quarantomb" },
	{ 7601, 1, -13.59, 13.48, "Tywll Cave" },
	{ 7700, 1, 48.92, 38.86, "Heights of Loneliness" },
	{ 7900, 1, 32.74, 47.47, "The Bad Cave" },
	{ 8201, 1, 63.62, -52.60, "Gerzuun" },
	{ 8400, 1, -95.49, -6.37, "The Bowhole" },
	{ 9000, 1, 13.23, -2.40, "Tower of Trades" },
	{ 9100, 1, -42.58, -65.11, "Tower of Nod", no_sail = "the ship cannot take you there. Only the Starflight Express goes there, once the main story is finished" },
	{ 5101, 2, -72.04, -30.83, "Mountain Pass" },
	{ 5200, 2, -58.08, -39.87, "Loch Storn" },
	{ 5300, 2, -46.87, -30.46, "Eastern Checkpoint" },
	{ 5400, 2, -66.11, -15.48, "Hexagon Hill" },
	{ 5600, 2, 45.50, -47.27, "Hunters' Yurts" },
	{ 5700, 2, -7.76, -59.80, "Gortress", no_sail = "the ship cannot take you there: the Gittish Empire has no coast to land on. The story takes you there later, and after that the Starflight Express flies there" },
	{ 5800, 2, 19.19, 24.26, "Slurry Quay" },
	{ 6000, 2, 50.90, 40.82, "Mountain Hut" },
	{ 6100, 2, 29.67, -41.06, "Ulbaruun Cave" },
	{ 6200, 2, 16.48, 60.96, "Hope Springs" },
	{ 6500, 2, -57.02, 18.31, "Wyrmward" },
}
-- at sea (the ocean map, 10000): the towns and other places, in the exits list, with the way to
-- them. Coasts you can land on are walls of the ocean map with a landing number (byte 24 of the
-- wall; 54 is a coast with nowhere to land).
function sea_places()
	local out = {}
	if u16(MAPID) ~= 10000 then return out end
	for _, p in ipairs(WORLD_PLACES) do
		out[#out + 1] = { label = p.no_sail and (p[5] .. ", not by ship") or p[5], name = p[5], x = p[3], z = p[4], sea = true, sea_kind = p[2], no_sail = p.no_sail }
	end
	return out
end
-- the nearest bit of coast you can land on, by a place: where to sail to
function sea_landing(x, z)
	local n = nav_ready()
	if not n then return nil end
	for _, r in ipairs({ 14, 30 }) do
		local best, bd = nil, r * r
		for _, w in ipairs(n.walls or {}) do
			if w.land and w.land ~= 54 then
				local mx, mz = (w[1] + w[3]) / 2, (w[2] + w[4]) / 2
				local dd = (mx - x) ^ 2 + (mz - z) ^ 2
				if dd < bd then best, bd = { mx, mz, w.land, w }, dd end
			end
		end
		if best then return best end
	end
	return nil
end
function SAILING_NOW() return u16(MAPID) == 10000 end
-- how many times a straight line crosses the coasts of the ocean map (each wall once, though the
-- map has two triangles for each bit of wall)
function sea_crossings(ax, az, bx, bz)
	local n = nav_ready()
	if not n then return 0 end
	local function side(px, pz, qx, qz, rx, rz) return (qx - px) * (rz - pz) - (qz - pz) * (rx - px) end
	local seen, c = {}, 0
	for _, w in ipairs(n.walls or {}) do
		if side(ax, az, bx, bz, w[1], w[2]) * side(ax, az, bx, bz, w[3], w[4]) < 0
			and side(w[1], w[2], w[3], w[4], ax, az) * side(w[1], w[2], w[3], w[4], bx, bz) < 0 then
			local x1, z1, x2, z2 = w[1], w[2], w[3], w[4]
			if x1 > x2 or (x1 == x2 and z1 > z2) then x1, z1, x2, z2 = x2, z2, x1, z1 end
			local k = string.format("%.1f %.1f %.1f %.1f", x1, z1, x2, z2)
			if not seen[k] then seen[k] = true c = c + 1 end
		end
	end
	return c
end
-- sailing somewhere: the other coasts you can land on are kept clear of (touching one asks
-- "Disembark?" and stops the sailing), all but the one by the place you are going to
SEA_LAND_TARGET = nil
function sea_avoid(px, pz)
	local out = {}
	local n = nav_ready()
	if not n or u16(MAPID) ~= 10000 then return out end
	-- (each bit of coast in short pieces, a box round each: one box round a long slanting bit of
	-- coast covered a wide stretch of sea besides, and closed the channel west of Swinedimples
	-- on the way to Batsureg)
	local seen = {}
	for _, w in ipairs(n.walls or {}) do
		if w.land and w.land ~= 54 and w.land ~= SEA_LAND_TARGET then
			local x1, z1, x2, z2 = w[1], w[2], w[3], w[4]
			if x1 > x2 or (x1 == x2 and z1 > z2) then x1, z1, x2, z2 = x2, z2, x1, z1 end
			local key = string.format("%.1f %.1f %.1f %.1f", x1, z1, x2, z2)
			if not seen[key] then
				seen[key] = true
				local len = math.sqrt((x2 - x1) ^ 2 + (z2 - z1) ^ 2)
				local k = math.max(1, math.ceil(len / 1.5))
				-- (most of a step and a bit clear: with more, a route through a narrow channel was
				-- searched for in vain for half a minute before the ship moved)
				local pd = SEA_AVOID_PAD or 0.9
				for j = 0, k - 1 do
					local ax, az = x1 + (x2 - x1) * j / k, z1 + (z2 - z1) * j / k
					local bx, bz = x1 + (x2 - x1) * (j + 1) / k, z1 + (z2 - z1) * (j + 1) / k
					local b = { x0 = math.min(ax, bx) - pd, x1 = math.max(ax, bx) + pd,
					            z0 = math.min(az, bz) - pd, z1 = math.max(az, bz) + pd, pad = 0 }
					-- (not one you are in already: just setting off from it)
					if not (px > b.x0 and px < b.x1 and pz > b.z0 and pz < b.z1) then out[#out + 1] = b end
				end
			end
		end
	end
	return out
end
-- Where the ship is: the game puts it at the dock (a kind 10 marker of the map) by where you
-- went ashore. Kept in dq9-access-ship.txt: the map, and where you stepped off.
SHIP_FILE = DIR .. "dq9-access-ship.txt"
SHIP = nil
do
	local f = io.open(SHIP_FILE, "r")
	if f then
		local m, x, z, nm = (f:read("l") or ""):match("^(%d+) ([%-%d%.]+) ([%-%d%.]+) ?(.*)$")
		if m then
			local zoomed = nm:match("^zoomed ?") ~= nil
			nm = nm:gsub("^zoomed ?", "")
			SHIP = { map = tonumber(m), x = tonumber(x), z = tonumber(z), name = (nm ~= "" and nm or nil), zoomed = zoomed }
		end
		f:close()
	end
end
function ship_save()
	if not SHIP then return end
	local f = io.open(SHIP_FILE, "w")
	if f then f:write(string.format("%d %.2f %.2f %s%s\n", SHIP.map, SHIP.x, SHIP.z, SHIP.zoomed and "zoomed " or "", SHIP.name or "")) f:close() end
end
function SHIP_ZOOMED()
	if SHIP and not SHIP.zoomed then SHIP.zoomed = true ship_save() end
end
SHIP_WATCH = { last = nil, pending = false }
function ship_tick()
	local id = u16(MAPID)
	local W = SHIP_WATCH
	if W.last and W.last ~= id then
		-- (off the sea onto land, not into the ship's own rooms)
		local code = map_code() or ""
		if W.last == 10000 and not code:match("^S09") then W.pending = true end
		if id == 10000 then W.pending = false end
	end
	W.last = id
	if W.pending and not fading() and not in_battle() then
		local x, _, z = player_pos()
		if x then
			W.pending = false
			SHIP = { map = id, x = x, z = z, name = map_name() or (MAPIDS[id] and MAPIDS[id][2]) }
			ship_save()
		end
	end
end
-- The ship itself, when it is on this map: the game keeps it as an object (type 0xc8, with 0xc9
-- and 0x000a0106 at +0x74 and +0x78) with its place at +8. Docked by a field it is drawn at
-- scale 0x180 and marked live (4 at +0x30); the one out at sea is smaller, and a stale copy
-- left from an earlier map is not marked 4. Zoom and chimaera wings move it to the dock nearest
-- where you arrive, so this is how to know where it really is.
SHIP_OBJ = nil
function ship_live()
	local id = u16(MAPID)
	if id < 20000 or id >= 30000 then return nil end
	local function check(o)
		if u32(o) ~= 0xc8 or u32(o + 0x74) ~= 0xc9 or u32(o + 0x78) ~= 0x000a0106 then return false end
		if u16(o + 0x20) ~= 0x180 or u8(o + 0x30) ~= 4 then return false end
		return true
	end
	if SHIP_OBJ and SHIP_OBJ.map == id and check(SHIP_OBJ.a) then
		return s32(SHIP_OBJ.a + 8) / 4096, s32(SHIP_OBJ.a + 0x10) / 4096
	end
	-- (looked for at most every 2 seconds)
	if SHIP_OBJ and SHIP_OBJ.map == id and SHIP_OBJ.none and frame - SHIP_OBJ.at < 120 then return nil end
	SHIP_OBJ = { map = id, none = true, at = frame }
	for _, a in ipairs(find_words(0x02200000, 0x200000, 0x000a0106, 64)) do
		local o = a - 0x78
		if check(o) then
			SHIP_OBJ = { map = id, a = o }
			return s32(o + 8) / 4096, s32(o + 0x10) / 4096
		end
	end
	return nil
end
-- where to stand to board it: the nearest floor by it at about your own height
function ship_shore(sx, sz)
	local n = nav_ready()
	local px, py, pz = player_pos()
	if not n or not px then return sx, sz end
	local R = (REACH_BIG.n == n) and REACH_BIG.R or nil
	local best, bx, bz = 1e9, sx, sz
	for r = 1, 12 do
		local rr = r * 0.5
		for k = 0, 23 do
			local a = k * math.pi / 12
			local x, z = sx + math.cos(a) * rr, sz + math.sin(a) * rr
			local h = floor_near(n, x, z, py, 1.5)
			if h and h > -0.5 and (not R or reach_near(R, x, z) < 0.6) then
				-- (the nearer the ship the better; then the nearer you)
				local d = rr * 10 + math.sqrt((x - px) ^ 2 + (z - pz) ^ 2) * 0.01
				if d < best then best, bx, bz = d, x, z end
			end
		end
		if best < 1e9 then break end
	end
	return bx, bz
end
-- the ship, when it is docked on this map: at the dock nearest where you stepped off
function ship_where()
	return SHIP and (SHIP.name and ("in " .. SHIP.name) or "where you last went ashore from it") or nil
end
function vehicles()
	local out = {}
	local id = u16(MAPID)
	local code = map_code() or ""
	if id == 10000 or code:match("^S09") then return out end
	-- the ship seen on this map: where it really is (after a Zoom it has moved to the dock nearest
	-- where you arrived)
	local sx, sz = ship_live()
	if sx then
		if not SHIP or SHIP.map ~= id or SHIP.zoomed or math.abs(SHIP.x - sx) > 0.5 or math.abs(SHIP.z - sz) > 0.5 then
			SHIP = { map = id, x = sx, z = sz, name = map_name() or (MAPIDS[id] and MAPIDS[id][2]) }
			ship_save()
		end
		local wx, wz = ship_shore(sx, sz)
		out[1] = { label = "ship", x = sx, z = sz, vehicle = true, wx = wx, wz = wz }
		return out
	end
	if not SHIP then return out end
	local px, _, pz = player_pos()
	-- after a Zoom or a chimaera wing the ship follows you, to the dock nearest where you arrive
	if SHIP.zoomed then
		out[1] = { label = "ship, not on this map: it moved when you used Zoom or a chimaera wing, to the dock nearest where you arrived, in the fields outside the town", x = px or 0, z = pz or 0, vehicle = true, elsewhere = true }
		return out
	end
	if SHIP.map ~= id then
		-- (somewhere else: say where, so you know where to go back to)
		out[1] = { label = "ship, not here: it is docked " .. ship_where() .. ", by the coast where you went ashore", x = px or 0, z = pz or 0, vehicle = true, elsewhere = true }
		return out
	end
	local dx, dz, bd = nil, nil, 10
	local base, n = u32(GIMMICK_PTR), u32(GIMMICK_COUNT)
	if n > 0 and n <= 200 and inram(base, n * 0x74) then
		for k = 0, n - 1 do
			local g = base + k * 0x74
			if u32(g + 4) == 10 then
				local x, z = s32(g + 8) / 4096, s32(g + 0x10) / 4096
				local dd = math.sqrt((x - SHIP.x) ^ 2 + (z - SHIP.z) ^ 2)
				if dd < bd then dx, dz, bd = x, z, dd end
			end
		end
	end
	local wx, wz = ship_shore(SHIP.x, SHIP.z)
	out[1] = { label = "ship", x = dx or SHIP.x, z = dz or SHIP.z, vehicle = true, wx = wx, wz = wz }
	return out
end
local function category_of(it)
	if it.player then return "Players" end
	if it.vehicle then return "Vehicles" end
	if it.sea then return "Exits" end
	if it.monster then return "Monsters" end
	if it.sparkle then return "Sparkly spots" end
	-- (a ladder or vine to another floor is a way out of here)
	if it.item and it.leads_off then return "Exits" end
	if it.item then return "Items" end
	-- things you work (the Quarantomb's sage statues, with a button on the wand; levers and
	-- switches) go with the items, where you look for things to do
	if it.thing and it.label and (it.label:find("button", 1, true) or it.label:find("lever", 1, true)
		or it.label:find("switch", 1, true) or it.label:find("control panel", 1, true)) then return "Items" end
	if it.story_spot then return "Objects" end
	if it.event then return "Events" end
	if it.obj then return it.thing and "Objects" or "People" end
	if it.kind == 1 then return "Doors" end
	if it.kind == 0 then return "Exits" end
	return "Marks"
end
local function nearby_in_category(cat)
	local all = build_nearby()
	local out = {}
	for _, it in ipairs(all) do
		if category_of(it) == CATEGORIES[cat] and not (it.hide_away and it.unreachable) then out[#out + 1] = it end
	end
	return out
end

NEARBY_IN_CATEGORY = nearby_in_category
local function step_nearby(delta)
	nearby = nearby_in_category(category)
	if #nearby == 0 then
		selected = 0 sel_item = nil
		say("No " .. CATEGORIES[category]:lower() .. " nearby.")
		return
	end
	-- keep your place in the list even though it is re-sorted by distance every time
	local at = 0
	if sel_item then
		-- the same thing again: same name, and the closest to where it was (people move a little)
		local bestd = 2.5
		for i, it in ipairs(nearby) do
			local d = math.abs(it.x - sel_item.x) + math.abs(it.z - sel_item.z)
			if it.label == sel_item.label and d < bestd then at, bestd = i, d end
		end
	end
	selected = at + delta
	if selected < 1 then selected = #nearby elseif selected > #nearby then selected = 1 end
	announce_selected()
end

-- Next or previous category, skipping the ones with nothing in them right now.
local function step_category(delta)
	for _ = 1, #CATEGORIES do
		category = (category - 1 + delta) % #CATEGORIES + 1
		local items = nearby_in_category(category)
		local n = #items
		if n > 0 or ALWAYS_SHOWN[CATEGORIES[category]] then
			selected, sel_item = 0, nil
			local away = 0
			for _, it in ipairs(items) do if it.unreachable and not it.leads_off then away = away + 1 end end
			local note = ""
			-- (out in the open there are no rooms: across water or up a cliff)
			local code = map_code() or ""
			-- (nor for exits, which are often on a ledge above or below: Tywll Cave's outside)
			local open = code:match("^F") or code:match("^S") or CATEGORIES[category] == "Exits"
			-- (with ladders or vines here: up or down them, which auto walk climbs, Heights of Loneliness)
			local climb = (not open or CATEGORIES[category] == "Exits") and CATEGORIES[category] ~= "Doors" and #ladder_list() > 0
			if climb and away == n and n > 0 then note = ", all on other levels, up or down ladders or another way"
			elseif climb and away > 0 then note = ", " .. away .. " of them on other levels, up or down ladders or another way"
			elseif away == n and n > 0 then note = open and ", all out of reach from here" or ", all in other rooms, no way there from here"
			elseif away > 0 then note = ", " .. away .. (open and " of them out of reach from here" or " of them in other rooms") end
			say(CATEGORIES[category] .. ", " .. (n > 0 and n or "none here right now") .. note, true)
			return
		end
	end
end

-- Walk there for you: the script holds the D-pad toward the thing you picked. A door is walked
-- into from the front: the script first goes to a spot just outside it, then straight in. When
-- something is in the way it steps to one side and tries again. Any controller button takes over.
------------------------------------------------------------------------------ path finding --
-- The game's own collision walls for every map come from dq9-access-maps.bin (taken from the
-- ROM). With them the script plans a real route around cliffs, fences and houses.
NAV_FILE = DIR .. "dq9-access-maps.bin"
-- Wormwood Creek: the lane north from the top of the slope in the middle of the village, to
-- the item shop and the inn, has walls but no floor in the map file; you walk it level with the
-- top of the slope.
-- The Magmaroo's L4: the lava lake below the walkways is floor in the map file, and the
-- route went down into it, where the game stops you at the edge.
FLOOR_SKIP_BELOW = {}
FLOOR_FILL = {
	M12A0000 = { { -3.0, 7.5, -20.6, -4.4, 1.7 } },
}
local nav_index = nil          -- name -> { off, n }
local nav = nil                -- walls and floors of the current map
local nav_cache = nil
NB = 2.0                 -- bucket size in world units
NCELL = 0.5              -- path grid size

local function nav_load_index()
	if nav_index then return nav_index end
	nav_index = {}
	local f = io.open(NAV_FILE, "rb")
	if not f then return nav_index end
	local head = f:read(8)
	if head and head:sub(1, 4) == "DQ9N" then
		local count = string.unpack("<I4", head, 5)
		local idx = f:read(count * 16) or ""
		for i = 0, count - 1 do
			local name = idx:sub(i * 16 + 1, i * 16 + 8)
			local off, n, v = string.unpack("<I4I2I2", idx, i * 16 + 9)
			nav_index[name] = { off = off, n = n, scale = 2 ^ (12 - v) }
		end
	end
	f:close()
	return nav_index
end

-- Walls the map file has but the game lets you walk through (the Bad Cave's floor 1: walls all
-- round the foot of the kidnappers' ladder, though you walk straight east from there to the
-- hole). Learned when you walk through one yourself, kept in dq9-access-walls.txt: map file,
-- then the wall's two ends.
WALLS_FILE = DIR .. "dq9-access-walls.txt"
WALLS_PASS = {}
do
	local f = io.open(WALLS_FILE, "r")
	if f then
		for line in f:lines() do
			local nm, a, b, c, d = line:match("^(%w+)|([%-%d%.]+)|([%-%d%.]+)|([%-%d%.]+)|([%-%d%.]+)")
			if nm then
				WALLS_PASS[nm] = WALLS_PASS[nm] or {}
				local t = WALLS_PASS[nm]
				t[#t + 1] = { tonumber(a), tonumber(b), tonumber(c), tonumber(d) }
			end
		end
		f:close()
	end
end
function wall_passable(name, w)
	for _, q in ipairs(WALLS_PASS[name] or {}) do
		if math.abs(q[1] - w[1]) < 0.02 and math.abs(q[2] - w[2]) < 0.02 and math.abs(q[3] - w[3]) < 0.02 and math.abs(q[4] - w[4]) < 0.02 then return true end
	end
	return false
end
local function bucket_add(t, x0, z0, x1, z1, v)
	for i = math.floor(x0 / NB), math.floor(x1 / NB) do
		for j = math.floor(z0 / NB), math.floor(z1 / NB) do
			local k = i * 100000 + j
			local b = t[k]
			if not b then b = {} t[k] = b end
			b[#b + 1] = v
		end
	end
end

-- The collision file of the map you are on, from the map number (the map name string is the
-- same for every house in a town, the number is not).
local function nav_name()
	local m = MAPIDS[u16(MAPID)]
	local code = m and m[1]
	if not code then
		code = map_code()
		return code and (code:sub(1, 3) .. "A" .. code:sub(5, 8))
	end
	if #code == 3 then return code .. "A0000" end
	return code:sub(1, 3) .. "A" .. code:sub(5, 6) .. "00"
end
-- Read a map's walls and floors from the file. When run as a background job (a coroutine) it
-- does a slice each frame, so arriving in a big area does not make the game hitch.
function nav_build(name)
	local e = nav_load_index()[name]
	if not e then return nil end
	local f = io.open(NAV_FILE, "rb")
	if not f then return nil end
	f:seek("set", e.off)
	local raw = f:read(e.n * 24) or ""
	f:close()
	local n = { name = name, walls = {}, wb = {}, fb = {}, bb = {}, nfloors = 0 }
	for t = 0, e.n - 1 do
		if t % 150 == 149 and coroutine.isyieldable() then coroutine.yield() end
		local v = { string.unpack("<hhhhhhhhhh", raw, t * 24 + 1) }
		local ny = v[10] / 4096
		local sc = e.scale
		local x1, z1, x2, z2, x3, z3 = v[1] / sc, v[3] / sc, v[4] / sc, v[6] / sc, v[7] / sc, v[9] / sc
		local low = FLOOR_SKIP_BELOW[name] and (v[2] + v[5] + v[8]) / 3 / sc < FLOOR_SKIP_BELOW[name]
		if ny >= 0.5 and low then
			-- (a lava lake you cannot step down into)
		elseif ny >= 0.5 then
			local tri = { x1, z1, x2, z2, x3, z3, v[2] / sc, v[5] / sc, v[8] / sc }
			n.nfloors = n.nfloors + 1
			bucket_add(n.fb, math.min(x1, x2, x3), math.min(z1, z2, z3), math.max(x1, x2, x3), math.max(z1, z2, z3), tri)
		elseif ny > -0.5 then
			-- a wall: its footprint on the ground is its longest edge
			local p = { { x1, z1 }, { x2, z2 }, { x3, z3 } }
			local ba, bb, bl = 1, 2, -1
			for a = 1, 2 do for b = a + 1, 3 do
				local l = (p[a][1] - p[b][1]) ^ 2 + (p[a][2] - p[b][2]) ^ 2
				if l > bl then ba, bb, bl = a, b, l end
			end end
			if bl > 0.0001 then
				-- with its height, so walls of a floor below a bridge can be left out
				local y1, y2, y3 = v[2] / sc, v[5] / sc, v[8] / sc
				local w = { p[ba][1], p[ba][2], p[bb][1], p[bb][2], math.min(y1, y2, y3), math.max(y1, y2, y3) }
				-- the kind of wall, from the low bits of its flags: 3 is furniture (counters, tables,
				-- shelves) that the game lets you talk across; 0 and 6 are the building's walls
				w.k = (raw:byte(t * 24 + 21) or 0) % 16
				w.land = raw:byte(t * 24 + 24)
				-- where each corner sits along the footprint (0..1) and its height, so the wall's
				-- height at any point along it can be worked out (a slanted wall beside a ramp)
				local ax, az = w[3] - w[1], w[4] - w[2]
				local l = ax * ax + az * az
				local ys = { y1, y2, y3 }
				for c = 1, 3 do
					w[5 + 2 * c] = ((p[c][1] - w[1]) * ax + (p[c][2] - w[2]) * az) / l
					w[6 + 2 * c] = ys[c]
				end
				if not wall_passable(name, w) then
				n.walls[#n.walls + 1] = w
				bucket_add(n.wb, math.min(w[1], w[3]) - 0.8, math.min(w[2], w[4]) - 0.8,
				           math.max(w[1], w[3]) + 0.8, math.max(w[2], w[4]) + 0.8, w)
				end
			end
		end
	end
	-- ground the map file has no floor for, where the game keeps you at the height you came in
	-- at: a flat box, x0 x1 z0 z1 and the height
	for _, fb in ipairs(FLOOR_FILL[name] or {}) do
		local x0, x1, z0, z1, y = fb[1], fb[2], fb[3], fb[4], fb[5]
		for _, tri in ipairs({ { x0, z0, x1, z0, x1, z1, y, y, y }, { x0, z0, x1, z1, x0, z1, y, y, y } }) do
			n.nfloors = n.nfloors + 1
			bucket_add(n.fb, x0, z0, x1, z1, tri)
		end
	end
	return n
end
local function nav_for()
	local name = nav_name()
	if not name then return nil end
	if nav and nav.name == name then return nav end
	nav_cache = nav_cache or {}
	if nav_cache[name] then nav = nav_cache[name] return nav end
	local n = nav_build(name)
	if not n then return nil end
	nav = n
	nav_cache[name] = n
	return n
end
-- the walls of a map you have just arrived in, read in the background
nav_job = nil
function nav_prefetch()
	if nav_job then
		local ok, n = coroutine.resume(nav_job.co)
		if not ok then nav_job = nil return end
		if coroutine.status(nav_job.co) == "dead" then
			nav_cache = nav_cache or {}
			if n then nav_cache[nav_job.name] = n end
			nav_job = nil
			doors_cache.list = nil          -- name the stairs now that the floors are known
		end
		return
	end
	local name = nav_name()
	if name and not (nav_cache and nav_cache[name]) and name ~= nav_failed then
		nav_failed = name
		nav_job = { name = name, co = coroutine.create(function() return nav_build(name) end) }
	end
end
-- you walked from one spot to the next, at your own height: any wall of the map in between,
-- at that height, is not really there; forget it, and remember that for next time
WALL_LEARN = nil
function learn_walls_tick()
	local x, y, z = player_pos()
	local prev = WALL_LEARN
	WALL_LEARN = nil
	if not x then return end
	local n = nav_ready()
	if not n or in_battle() or fading() or frame - last_dialogue_frame < 30 then return end
	local key = n.name .. "|" .. u16(MAPID)
	WALL_LEARN = { x = x, y = y, z = z, key = key }
	if not prev or prev.key ~= key then return end
	local mx, mz = x - prev.x, z - prev.z
	local m2 = mx * mx + mz * mz
	if m2 < 0.0004 or m2 > 0.36 or math.abs(y - prev.y) > 0.25 then return end
	-- (not on or right by a ladder: climbing goes up the face of the wall it hangs on)
	if on_ladder(x, y, z) then return end
	for _, L in ipairs(ladder_list()) do
		if (L.x - x) ^ 2 + (L.z - z) ^ 2 < 2.5 then return end
	end
	local function side(ax, az, bx, bz, cx, cz) return (bx - ax) * (cz - az) - (bz - az) * (cx - ax) end
	local gone = {}
	for _, k in ipairs({ math.floor(x / NB) * 100000 + math.floor(z / NB), math.floor(prev.x / NB) * 100000 + math.floor(prev.z / NB) }) do
		for _, w in ipairs(n.wb[k] or {}) do
			if not gone[w] and wall_in_band(w, math.min(y, prev.y), x, z)
				and side(prev.x, prev.z, x, z, w[1], w[2]) * side(prev.x, prev.z, x, z, w[3], w[4]) < 0
				and side(w[1], w[2], w[3], w[4], prev.x, prev.z) * side(w[1], w[2], w[3], w[4], x, z) < 0 then
				gone[w] = true
			end
		end
	end
	if not next(gone) then return end
	local f = io.open(WALLS_FILE, "a")
	for w in pairs(gone) do
		for k, b in pairs(n.wb) do
			for i = #b, 1, -1 do if b[i] == w then table.remove(b, i) end end
		end
		WALLS_PASS[n.name] = WALLS_PASS[n.name] or {}
		local t = WALLS_PASS[n.name]
		t[#t + 1] = { w[1], w[2], w[3], w[4] }
		if f then f:write(string.format("%s|%.3f|%.3f|%.3f|%.3f\n", n.name, w[1], w[2], w[3], w[4])) end
		log_line(string.format("walked through a wall of %s: %.2f %.2f to %.2f %.2f", n.name, w[1], w[2], w[3], w[4]))
	end
	if f then f:close() end
	-- (what can be walked to has changed)
	REACH, REACH_SHUT = nil, nil
	LADDER_OK_CACHE = {}
	if REACH_BIG then REACH_BIG.n, REACH_BIG.R, REACH_BIG.co = nil, nil, nil end
end
function nav_ready()
	local name = nav_name()
	return name and nav_cache and nav_cache[name] and nav_for() or nil
end

local function seg_dist2(px, pz, ax, az, bx, bz)
	local abx, abz = bx - ax, bz - az
	local l = abx * abx + abz * abz
	local t = l > 0 and ((px - ax) * abx + (pz - az) * abz) / l or 0
	if t < 0 then t = 0 elseif t > 1 then t = 1 end
	local dx, dz = px - (ax + t * abx), pz - (az + t * abz)
	return dx * dx + dz * dz
end
local function cross(ox, oz, px, pz, qx, qz) return (px - ox) * (qz - oz) - (pz - oz) * (qx - ox) end
local function seg_cross(ax, az, bx, bz, cx, cz, dx, dz)
	local d1, d2 = cross(cx, cz, dx, dz, ax, az), cross(cx, cz, dx, dz, bx, bz)
	local d3, d4 = cross(ax, az, bx, bz, cx, cz), cross(ax, az, bx, bz, dx, dz)
	return ((d1 > 0) ~= (d2 > 0)) and ((d3 > 0) ~= (d4 > 0))
end
local function has_floor(n, x, z)
	if n.nfloors == 0 then return true end
	local b = n.fb[math.floor(x / NB) * 100000 + math.floor(z / NB)]
	if not b then return false end
	for _, t in ipairs(b) do
		local x1, z1, x2, z2, x3, z3 = t[1], t[2], t[3], t[4], t[5], t[6]
		local d = (z2 - z3) * (x1 - x3) + (x3 - x2) * (z1 - z3)
		if d ~= 0 then
			local l1 = ((z2 - z3) * (x - x3) + (x3 - x2) * (z - z3)) / d
			local l2 = ((z3 - z1) * (x - x3) + (x1 - x3) * (z - z3)) / d
			if l1 >= -0.001 and l2 >= -0.001 and l1 + l2 <= 1.001 then return true end
		end
	end
	return false
end
-- can you stand here with this much room around you?
local function clear_at(n, x, z, clear, floors)
	if floors and not has_floor(n, x, z) then return false end
	local k = math.floor(x / NB) * 100000 + math.floor(z / NB)
	local bl = n.bb[k]
	if bl then
		for _, o in ipairs(bl) do
			if (x - o[1]) ^ 2 + (z - o[2]) ^ 2 < (o[3] + clear) ^ 2 then return false end
		end
	end
	local b = n.wb[k]
	if not b then return true end
	local c2 = clear * clear
	local py = n.py
	for _, w in ipairs(b) do
		if not (py and (w[6] < py - 0.4 or w[5] > py + 2.2)) then
			if seg_dist2(x, z, w[1], w[2], w[3], w[4]) < c2 then return false end
		end
	end
	return true
end
-- things the walls do not show (trees, barrels, people) are learned when you bump into them
local function nav_block(n, x, z, r)
	bucket_add(n.bb, x - r - 1, z - r - 1, x + r + 1, z + r + 1, { x, z, r })
end
-- (walls wholly below your feet, or high above your head, are on another level)
local function wall_between(n, x0, z0, x1, z1)
	local py = n.py
	local b = n.wb[math.floor(x1 / NB) * 100000 + math.floor(z1 / NB)]
	if b then for _, w in ipairs(b) do
		if not (py and (w[6] < py - 0.4 or w[5] > py + 2.2)) and seg_cross(x0, z0, x1, z1, w[1], w[2], w[3], w[4]) then return true end
	end end
	b = n.wb[math.floor(x0 / NB) * 100000 + math.floor(z0 / NB)]
	if b then for _, w in ipairs(b) do
		if not (py and (w[6] < py - 0.4 or w[5] > py + 2.2)) and seg_cross(x0, z0, x1, z1, w[1], w[2], w[3], w[4]) then return true end
	end end
	return false
end
-- a straight line you can walk along
local function line_ok(n, x0, z0, x1, z1, clear, avoid)
	local d = math.sqrt((x1 - x0) ^ 2 + (z1 - z0) ^ 2)
	local steps = math.max(1, math.ceil(d / 0.3))
	local lx, lz = x0, z0
	for i = 1, steps do
		local x, z = x0 + (x1 - x0) * i / steps, z0 + (z1 - z0) * i / steps
		if not clear_at(n, x, z, clear, false) or wall_between(n, lx, lz, x, z) then return false end
		if avoid then
			for _, b in ipairs(avoid) do
				if x > b.x0 - 0.5 and x < b.x1 + 0.5 and z > b.z0 - 0.5 and z < b.z1 + 0.5 then return false end
			end
		end
		lx, lz = x, z
	end
	return true
end

-- A* over a half-step grid. Runs a little each frame (it is a coroutine) so the game never stalls:
-- at most about 5 milliseconds of planning per frame.
PLAN_SLICE = 0.004
plan_clock = nil
function plan_resume(co)
	plan_clock = os.clock and os.clock() or nil
	return coroutine.resume(co)
end
NEIGH = { { 1, 0, 1 }, { -1, 0, 1 }, { 0, 1, 1 }, { 0, -1, 1 }, { 1, 1, 1.4142 }, { 1, -1, 1.4142 }, { -1, 1, 1.4142 }, { -1, -1, 1.4142 } }
local function find_path(n, sx, sz, gx, gz, clear, floors, budget, avoid)
	local C = NCELL
	local si, sj = math.floor(sx / C + 0.5), math.floor(sz / C + 0.5)
	local gi, gj = math.floor(gx / C + 0.5), math.floor(gz / C + 0.5)
	local function key(i, j) return (i + 20000) * 40000 + (j + 20000) end
	local function h(i, j) local a, b = math.abs(i - gi), math.abs(j - gj) return math.max(a, b) + 0.4142 * math.min(a, b) end
	local ok = {}
	local function passable(i, j)
		local k = key(i, j)
		local v = ok[k]
		if v == nil then
			local x, z = i * C, j * C
			v = clear_at(n, x, z, clear, floors)
			if v and avoid then
				-- keep out of doorways and exits you are not going to
				for _, b in ipairs(avoid) do
					local pd = b.pad or 0.6
					if x > b.x0 - pd and x < b.x1 + pd and z > b.z0 - pd and z < b.z1 + pd then v = false break end
				end
			end
			ok[k] = v
		end
		return v
	end
	-- binary heap
	local heap, hn = {}, 0
	local function push(f, k, i, j)
		hn = hn + 1
		local e = { f, k, i, j }
		local c = hn
		heap[c] = e
		while c > 1 do
			local p = c // 2
			if heap[p][1] <= f then break end
			heap[c], heap[p] = heap[p], heap[c]
			c = p
		end
	end
	local function pop()
		local top = heap[1]
		heap[1] = heap[hn] heap[hn] = nil hn = hn - 1
		local c = 1
		while true do
			local l, r, m = c * 2, c * 2 + 1, c
			if l <= hn and heap[l][1] < heap[m][1] then m = l end
			if r <= hn and heap[r][1] < heap[m][1] then m = r end
			if m == c then break end
			heap[c], heap[m] = heap[m], heap[c]
			c = m
		end
		return top
	end
	local g, came = {}, {}
	local sk = key(si, sj)
	g[sk] = 0
	push(h(si, sj), sk, si, sj)
	local best, bestk, bi, bj = h(si, sj), sk, si, sj
	local count = 0
	while hn > 0 do
		local e = pop()
		local k, i, j = e[2], e[3], e[4]
		local gc = g[k]
		if e[1] - h(i, j) <= gc + 0.0001 then
			local hd = h(i, j)
			if hd < best then best, bestk, bi, bj = hd, k, i, j end
			-- (a goal right against a wall or the edge can never be stood on exactly: once the
			-- search has gone on a while, a step or so short of it will do)
			if hd < 1 or (hd < 3 and count > 1500) then break end
			count = count + 1
			if count > 60000 then break end
			if count % budget == 0 or (count % 24 == 0 and plan_clock and os.clock() - plan_clock > PLAN_SLICE) then
				coroutine.yield()
				plan_clock = os.clock and os.clock()
			end
			for _, d in ipairs(NEIGH) do
				local ni, nj = i + d[1], j + d[2]
				if passable(ni, nj) and not wall_between(n, i * C, j * C, ni * C, nj * C) then
					local nk = key(ni, nj)
					local ng = gc + d[3]
					if ng < (g[nk] or 1e18) then
						g[nk] = ng came[nk] = { k, i, j }
						push(ng + h(ni, nj), nk, ni, nj)
					end
				end
			end
		end
	end
	-- walk back from the closest point reached
	local pts = {}
	local k, i, j = bestk, bi, bj
	while k do
		table.insert(pts, 1, { i * C, j * C })
		local c = came[k]
		if not c then break end
		k, i, j = c[1], c[2], c[3]
	end
	-- straighten it: from each point jump to the farthest point you can walk to in a line
	local out = {}
	local a = 1
	while a < #pts do
		local b = math.min(#pts, a + 40)
		while b > a + 1 and not line_ok(n, pts[a][1], pts[a][2], pts[b][1], pts[b][2], clear * 0.8, avoid) do b = b - 1 end
		out[#out + 1] = pts[b]
		a = b
	end
	return out, best * C
end

-- The same, but knowing about levels: a bridge over a hall, a balcony, stairs between them.
-- Every half step it keeps the height of the floor you would be standing on; you can only step
-- onto floor near that height, and only walls at the height of your body are in the way.
function floor_heights(n, x, z)
	local b = n.fb[math.floor(x / NB) * 100000 + math.floor(z / NB)]
	local out = {}
	if not b then return out end
	for _, t in ipairs(b) do
		local x1, z1, x2, z2, x3, z3 = t[1], t[2], t[3], t[4], t[5], t[6]
		local d = (z2 - z3) * (x1 - x3) + (x3 - x2) * (z1 - z3)
		if d ~= 0 and t[7] then
			local l1 = ((z2 - z3) * (x - x3) + (x3 - x2) * (z - z3)) / d
			local l2 = ((z3 - z1) * (x - x3) + (x1 - x3) * (z - z3)) / d
			if l1 >= -0.001 and l2 >= -0.001 and l1 + l2 <= 1.001 then
				out[#out + 1] = l1 * t[7] + l2 * t[8] + (1 - l1 - l2) * t[9]
			end
		end
	end
	-- a floor with another one just above it has no room to stand: the lava lake under the
	-- Magmaroo's walkways is floor in the map file a step below them
	if #out > 1 then
		local keep = {}
		for _, y in ipairs(out) do
			local room = true
			for _, y2 in ipairs(out) do if y2 - y > 0.45 and y2 - y < 1.2 then room = false end end
			if room then keep[#keep + 1] = y end
		end
		out = keep
	end
	return out
end
function floor_near(n, x, z, h, reach)
	local best, bd = nil, reach
	for _, y in ipairs(floor_heights(n, x, z)) do
		local d = math.abs(y - h)
		if d <= bd then best, bd = y, d end
	end
	return best
end
-- how high a wall reaches at the point along it nearest to (x, z)
function wall_span_at(w, x, z)
	if not w[7] then return w[5], w[6] end
	local ax, az = w[3] - w[1], w[4] - w[2]
	local l = ax * ax + az * az
	local t = l > 0 and ((x - w[1]) * ax + (z - w[2]) * az) / l or 0
	if t < 0 then t = 0 elseif t > 1 then t = 1 end
	local lo, hi = nil, nil
	for a = 1, 3 do
		local b = a % 3 + 1
		local ta, ya, tb, yb = w[5 + 2 * a], w[6 + 2 * a], w[5 + 2 * b], w[6 + 2 * b]
		if (ta - t) * (tb - t) <= 0 then
			local y
			if math.abs(tb - ta) < 1e-6 then y = math.max(ya, yb)
				lo, hi = math.min(lo or ya, ya, yb), math.max(hi or ya, ya, yb)
			else
				y = ya + (yb - ya) * (t - ta) / (tb - ta)
				lo, hi = math.min(lo or y, y), math.max(hi or y, y)
			end
		end
	end
	if not lo then return w[5], w[6] end
	return lo, hi
end
-- (a wall that starts a little above your head is not in the way: the Bad Cave's walls along the
-- ledge above you start just under where the band used to end, and the archway under the stone
-- bridge in the Plumbed Depths has its top 1.14 above the floor, which you walk under)
WALL_BAND_TOP = 1.1
function wall_in_band(w, h, x, z)
	if w[5] >= h + WALL_BAND_TOP or w[6] <= h + 0.3 then return false end
	if not x then return true end
	local lo, hi = wall_span_at(w, x, z)
	return lo < h + WALL_BAND_TOP and hi > h + 0.3
end
function clear_at3(n, x, z, h, clear)
	local k = math.floor(x / NB) * 100000 + math.floor(z / NB)
	local bl = n.bb[k]
	if bl then
		for _, o in ipairs(bl) do
			if (x - o[1]) ^ 2 + (z - o[2]) ^ 2 < (o[3] + clear) ^ 2 then return false end
		end
	end
	local b = n.wb[k]
	if not b then return true end
	local c2 = clear * clear
	for _, w in ipairs(b) do
		if seg_dist2(x, z, w[1], w[2], w[3], w[4]) < c2 and wall_in_band(w, h, x, z) then return false end
	end
	return true
end
-- Which way you go in at a door, as the way out toward you: the game's walls round a door are
-- the sides of a short passage in through it (Marion's door: two walls two steps long, straight
-- back from it), so the long walls starting within a step of the door, averaged as lines.
function door_wall_normal(n, x, z, h, px, pz)
	if not n or not h then return nil end
	local c, s, seen = 0, 0, {}
	for i = -1, 1 do for j = -1, 1 do
		local b = n.wb[(math.floor(x / NB) + i) * 100000 + math.floor(z / NB) + j]
		for _, w in ipairs(b or {}) do
			if not seen[w] then
				seen[w] = true
				local ax, az = w[3] - w[1], w[4] - w[2]
				local l = math.sqrt(ax * ax + az * az)
				local near = math.min((w[1] - x) ^ 2 + (w[2] - z) ^ 2, (w[3] - x) ^ 2 + (w[4] - z) ^ 2)
				if l > 1.2 and l < 4 and near < 1.0 and wall_in_band(w, h, x, z) then
					local a = (math.atan2 or math.atan)(az, ax)
					c, s = c + l * math.cos(2 * a), s + l * math.sin(2 * a)
				end
			end
		end
	end end
	if c * c + s * s < 1 then return nil end
	local a = (math.atan2 or math.atan)(s, c) / 2
	local nx, nz = math.cos(a), math.sin(a)
	if (px - x) * nx + (pz - z) * nz < 0 then nx, nz = -nx, -nz end
	return nx, nz
end
function wall_between3(n, x0, z0, x1, z1, h)
	for _, k in ipairs({ math.floor(x1 / NB) * 100000 + math.floor(z1 / NB), math.floor(x0 / NB) * 100000 + math.floor(z0 / NB) }) do
		local b = n.wb[k]
		if b then for _, w in ipairs(b) do
			if seg_cross(x0, z0, x1, z1, w[1], w[2], w[3], w[4]) and wall_in_band(w, h, (x0 + x1) / 2, (z0 + z1) / 2) then return true end
		end end
	end
	return false
end
function in_avoid(avoid, x, z, h, pad)
	if not avoid then return false end
	for _, b in ipairs(avoid) do
		local pad = b.pad or pad
		if x > b.x0 - pad and x < b.x1 + pad and z > b.z0 - pad and z < b.z1 + pad
			and (not b.y0 or (h > b.y0 - 0.5 and h < b.y1 + 0.5)) then return true end
	end
	return false
end
STEP_RISE = 0.6
-- Whether a step between floors at heights h and nh goes under a floor: the lower of the two
-- spots (its floors in lof) has another floor over it, above the lower but no higher than a step
-- above the upper: a ramp's surface over the ground beneath it. You can't step off a ramp onto
-- the floor under it (the way into the Realm of the Mighty's L1: the ramp up to the east
-- terrace, said to lead down under itself to the ground beyond), nor off a terrace onto a lower
-- floor that runs on under its edge.
function step_under(lof, h, nh)
	local lo, hi = math.min(h, nh), math.max(h, nh)
	if hi - lo < 0.35 then return false end
	for _, f in ipairs(lof) do
		if f > lo + 0.7 and f <= hi + STEP_RISE then return true end
	end
	return false
end
-- Whether the floor goes on from height h to nh between two spots: within a step, or a steep
-- slope that runs on smoothly between them (the floor halfway is halfway up), not a ledge. The
-- Realm of the Mighty's Exterior 3: a sloping roof down to a chest, steeper than a step per
-- half pace, that you walk straight down.
function rise_ok(n, x0, z0, h, x1, z1, nh, d3)
	local dh = math.abs(nh - h)
	if dh <= STEP_RISE * d3 then return true end
	if dh > 0.95 * d3 then return false end
	local mid = (h + nh) / 2
	for _, f in ipairs(floor_heights(n, (x0 + x1) / 2, (z0 + z1) / 2)) do
		if math.abs(f - mid) < 0.12 then return true end
	end
	return false
end
function line_ok3(n, x0, z0, h0, x1, z1, clear, avoid, h1)
	local d = math.sqrt((x1 - x0) ^ 2 + (z1 - z0) ^ 2)
	local steps = math.max(1, math.ceil(d / 0.3))
	local lx, lz, h = x0, z0, h0
	for i = 1, steps do
		local x, z = x0 + (x1 - x0) * i / steps, z0 + (z1 - z0) * i / steps
		-- keep to the floor the route is on (not a floor above or below it)
		local want = h1 and (h0 + (h1 - h0) * i / steps) or h
		local nh = floor_near(n, x, z, want, h1 and 0.45 or STEP_RISE * 0.6)
		if nh and math.abs(nh - h) > STEP_RISE then nh = nil end
		if not nh or not clear_at3(n, x, z, nh, clear) or wall_between3(n, lx, lz, x, z, math.max(h, nh))
			or in_avoid(avoid, x, z, nh, 0.5) then return false end
		lx, lz, h = x, z, nh
	end
	return true
end
function find_path3(n, sx, sy, sz, gx, gz, gy, clear, budget, avoid)
	local C = NCELL
	local si, sj = math.floor(sx / C + 0.5), math.floor(sz / C + 0.5)
	local gi, gj = math.floor(gx / C + 0.5), math.floor(gz / C + 0.5)
	local sh = floor_near(n, sx, sz, sy, 1.5) or sy
	local function key(i, j, h) return ((i + 20000) * 40000 + (j + 20000)) * 64 + (math.floor(h * 2 + 0.5) % 64) end
	local function hd(i, j, h)
		local a, b = math.abs(i - gi), math.abs(j - gj)
		local v = math.max(a, b) + 0.4142 * math.min(a, b)
		if gy then v = v + math.max(0, math.abs(h - gy) - 1.2) * 2 end
		return v
	end
	local heap, hn = {}, 0
	local function push(f, e)
		hn = hn + 1
		local c = hn
		heap[c] = { f, e }
		while c > 1 do
			local p = c // 2
			if heap[p][1] <= f then break end
			heap[c], heap[p] = heap[p], heap[c]
			c = p
		end
	end
	local function pop()
		local top = heap[1]
		heap[1] = heap[hn] heap[hn] = nil hn = hn - 1
		local c = 1
		while true do
			local l, r, m = c * 2, c * 2 + 1, c
			if l <= hn and heap[l][1] < heap[m][1] then m = l end
			if r <= hn and heap[r][1] < heap[m][1] then m = r end
			if m == c then break end
			heap[c], heap[m] = heap[m], heap[c]
			c = m
		end
		return top[2]
	end
	local g, came = {}, {}
	local fh_memo, clear_memo = {}, {}
	local s0 = { si, sj, sh, key(si, sj, sh) }
	g[s0[4]] = 0
	push(hd(si, sj, sh), s0)
	-- (just stepped off a ladder onto the lip of a ledge, the cell you are in can be hemmed in by
	-- the edge: start from the spots round you too, a step away)
	local no_floor = not floor_near(n, sx, sz, sy, 1.5)
	if not no_floor and sy then
		for _, L in ipairs(ladder_list()) do
			if (L.x - sx) ^ 2 + (L.z - sz) ^ 2 < 2.25 and (math.abs(L.top - sy) < 0.6 or math.abs(L.bot - sy) < 0.6) then no_floor = true end
		end
	end
	for di = -2, 2 do for dj = -2, 2 do
		if di ~= 0 or dj ~= 0 then
			local x, z = (si + di) * C, (sj + dj) * C
			for _, h in ipairs(floor_heights(n, x, z)) do
				-- (at the very top of a ladder, or with no floor under you at all: the ledge's own
				-- edge counts as a wall between you and it, so do not look for walls)
				-- (and only spots you can get to in a straight line: not one past a person beside you)
				if math.abs(h - sh) < 0.7 and clear_at3(n, x, z, h, clear) and (no_floor or not wall_between3(n, sx, sz, x, z, math.max(h, sh)))
					and not in_avoid(avoid, x, z, h, 0.6) and (no_floor or line_ok3(n, sx, sz, sh, x, z, 0.2, avoid, h)) then
					local k = key(si + di, sj + dj, h)
					local gc = math.sqrt(di * di + dj * dj)
					if gc < (g[k] or 1e18) then
						g[k] = gc
						push(gc + hd(si + di, sj + dj, h), { si + di, sj + dj, h, k })
					end
				end
			end
		end
	end end
	local best, bestn = hd(si, sj, sh), s0
	local count = 0
	while hn > 0 do
		local e = pop()
		local i, j, h, k = e[1], e[2], e[3], e[4]
		local gc = g[k]
		if not e.done then
			e.done = true
			local dd = hd(i, j, h)
			if dd < best then best, bestn = dd, e end
			if dd < 1 or (dd < 3 and count > 1500) then break end
			count = count + 1
			if count > 60000 then break end
			if count % budget == 0 or (count % 24 == 0 and plan_clock and os.clock() - plan_clock > PLAN_SLICE) then
				coroutine.yield()
				plan_clock = os.clock and os.clock()
			end
			local sck = (i + 20000) * 40000 + (j + 20000)
			local src_fhs = fh_memo[sck]
			if not src_fhs then src_fhs = floor_heights(n, i * C, j * C) fh_memo[sck] = src_fhs end
			for _, d in ipairs(NEIGH) do
				local ni, nj = i + d[1], j + d[2]
				local x, z = ni * C, nj * C
				-- every floor within a step's reach is a way on (a ramp over a floor: both)
				local ck = (ni + 20000) * 40000 + (nj + 20000)
				local fhs = fh_memo[ck]
				if not fhs then fhs = floor_heights(n, x, z) fh_memo[ck] = fhs end
				for _, nh in ipairs(fhs) do
					local ok_here = clear_memo[ck * 64 + (math.floor(nh * 2 + 0.5) % 64)]
					if ok_here == nil then
						ok_here = clear_at3(n, x, z, nh, clear)
						clear_memo[ck * 64 + (math.floor(nh * 2 + 0.5) % 64)] = ok_here
					end
					if ok_here and rise_ok(n, i * C, j * C, h, x, z, nh, d[3])
						and not step_under(nh < h and fhs or src_fhs, h, nh)
						and not wall_between3(n, i * C, j * C, x, z, math.max(h, nh))
						and not in_avoid(avoid, x, z, nh, 0.6) then
						local nk = key(ni, nj, nh)
						local ng = gc + d[3]
						if ng < (g[nk] or 1e18) then
							g[nk] = ng
							local ne = { ni, nj, nh, nk }
							came[nk] = e
							push(ng + hd(ni, nj, nh), ne)
						end
					end
				end
			end
		end
	end
	local pts = {}
	local e = bestn
	while e do
		table.insert(pts, 1, { e[1] * C, e[2] * C, e[3] })
		e = came[e[4]]
	end
	local out = {}
	local a = 1
	while a < #pts do
		local b = math.min(#pts, a + 40)
		while b > a + 1 and not line_ok3(n, pts[a][1], pts[a][2], pts[a][3], pts[b][1], pts[b][2], clear * 0.8, avoid, pts[b][3]) do b = b - 1 end
		out[#out + 1] = pts[b]
		a = b
	end
	-- The route starts from the middle of a square near you, not where you stand: when the
	-- straight line from you to its first turn is blocked (you are tucked in beside the end of
	-- a ramp's wall, Bloomingdale's steps up to Marion's gate), go to that square first.
	if out[1] and #pts >= 2 and sh then
		local fx, fz = out[1][1], out[1][2]
		if not line_ok3(n, sx, sz, sh, fx, fz, math.min(clear, 0.3) * 0.8, avoid, out[1][3]) then
			local first = pts[1]
			if (first[1] - sx) ^ 2 + (first[2] - sz) ^ 2 < 0.04 and pts[2] ~= out[1] then first = pts[2] end
			if first ~= out[1] then table.insert(out, 1, first) end
		end
	end
	return out, best * C
end
-- Exits at the top or bottom of a flight of stairs: the floor inside the exit's box climbs.
-- Call them "stairs up to ..." or "stairs down to ..." (from the height you are at now).
function stairs_mark(list)
	local nv = nav_ready()
	if not nv or nv.nfloors == 0 then return end
	local _, py = player_pos()
	for _, d in ipairs(list) do
		if d.kind == 0 and d.y0 and not EXIT_NAMES[d.id] and not exit_name_here(d.id) and not exit_name_xy(d.x, d.z) and not (d.id >= 20000 and d.id < 30000) then
			local lo, hi, sum, n = math.huge, -math.huge, 0, 0
			for i = 0, 4 do for j = 0, 4 do
				local x, z = d.x0 + (d.x1 - d.x0) * i / 4, d.z0 + (d.z1 - d.z0) * j / 4
				for _, h in ipairs(floor_heights(nv, x, z)) do
					if h >= d.y0 - 0.5 and h <= d.y1 + 0.5 then
						lo, hi, sum, n = math.min(lo, h), math.max(hi, h), sum + h, n + 1
					end
				end
			end end
			if n > 0 and hi - lo > 0.7 then
				local name = (d.label:gsub("^exit to ", ""))
				if name == "exit" or name == "passage" then name = nil end
				if name == "exit outside" then name = "the outside" end      -- not "stairs up to exit outside"
				-- (not "stairs to exit inside, to the next room")
				local inside = name and name:match("^exit inside, to (.+)$")
				if inside then name = inside end
				local mid = sum / n
				local way = ""
				if py and mid > py + 1 then way = " up" elseif py and mid < py - 1 then way = " down" end
				d.label = "stairs" .. way .. (name and (" to " .. name) or "")
			end
		end
	end
end
-- the planner to use: with levels when the map has floors with heights
function plan_path(n, sx, sy, sz, gx, gz, gy, clear, floors, budget, avoid)
	if floors and sy and n.nfloors > 0 then
		local p, rem = find_path3(n, sx, sy, sz, gx, gz, gy, clear, budget, avoid)
		return p, rem
	end
	return find_path(n, sx, sz, gx, gz, clear, floors, budget, avoid)
end

DIRS = { { Up = true }, { Up = true, Right = true }, { Right = true }, { Down = true, Right = true },
               { Down = true }, { Down = true, Left = true }, { Left = true }, { Up = true, Left = true } }
local function dir_toward(dx, dz)
	local ux, uz, rx, rz = screen_axes()
	local f, r = dx * ux + dz * uz, dx * rx + dz * rz
	local a = (math.atan2 or math.atan)(r, f)
	return math.floor(a / (math.pi / 4) + 0.5) % 8
end
-- Doorways and exits a route keeps out of: all but the one you are going to and the one you are
-- standing in (the planner knows their heights, so one on another level is no obstacle)
-- a door inside the map that is locked now: by the game's rules for it, or because the game said
-- so when you walked into it (LOCKED_SEEN, for this session)
LOCKED_SEEN = {}
function gdoor_key(d) return u16(MAPID) .. ":" .. math.floor(d.x * 4 + 0.5) .. ":" .. math.floor(d.z * 4 + 0.5) end
function gdoor_locked(d)
	if LOCKED_SEEN[gdoor_key(d)] then return true end
	local ok, l = pcall(door_lock, u16(MAPID), door_gids_at(d.x, d.z, 0.6))
	return ok and l or false
end
-- the game just said a door is locked: the one inside the map you are next to
LOCK_SEEN_FRAME = -1000
function learn_locked_tick()
	if frame - LOCK_SEEN_FRAME < 90 or not door_locked_text() then return end
	LOCK_SEEN_FRAME = frame
	local px, _, pz = player_pos()
	if not px then return end
	local best, bd = nil, 1.6
	for _, d in ipairs(town_doors()) do
		local dd = math.sqrt((d.x - px) ^ 2 + (d.z - pz) ^ 2)
		if dd < bd then best, bd = d, dd end
	end
	if best and not LOCKED_SEEN[gdoor_key(best)] then
		LOCKED_SEEN[gdoor_key(best)] = true
		REACH, REACH_SHUT = nil, nil
		if REACH_BIG then REACH_BIG.n, REACH_BIG.R, REACH_BIG.co = nil, nil, nil end
	end
end
function avoid_list(tx, tz, px, pz)
	local py = select(2, player_pos())
	local avoid = {}
	for _, d in ipairs(doors()) do
		local mine = tx and math.abs(d.x - tx) < 0.1 and math.abs(d.z - tz) < 0.1
		local here = px > d.x0 and px < d.x1 and pz > d.z0 and pz < d.z1
		-- right next to one (just arrived up a stairway): keep out of the box itself only, so
		-- there is a way to step away from it
		local near = px > d.x0 - 0.8 and px < d.x1 + 0.8 and pz > d.z0 - 0.8 and pz < d.z1 + 0.8
		if not mine and not here then
			if near then
				local y1 = d.y1
				if d.kind == 1 and d.facing and d.y0 then y1 = math.min(d.y1, d.y0 + 2.0) end
				avoid[#avoid + 1] = { x0 = d.x0, x1 = d.x1, z0 = d.z0, z1 = d.z1, y0 = d.y0, y1 = y1, pad = 0.05 }
			elseif d.kind == 1 and d.facing then
				-- the box behind a real door: you only go in by opening the door, so walking past
				-- it is fine (Brigadoom's walkway runs right past the northern tower's door)
				-- (and only at the door's own floor: a roof walk just over the door is not in it)
				avoid[#avoid + 1] = { x0 = d.x0, x1 = d.x1, z0 = d.z0, z1 = d.z1, y0 = d.y0, y1 = d.y0 and math.min(d.y1, d.y0 + 2.0), pad = 0.15 }
			else
				avoid[#avoid + 1] = d
			end
		end
	end
	-- a locked door or gate inside the map (the ship's hold: the barred gate to the room with two
	-- chests): the map's walls have a gap there, so keep out of the doorway itself, unless it is
	-- where you are going
	for _, d in ipairs(town_doors()) do
		local mine = tx and math.abs(d.x - tx) < 0.3 and math.abs(d.z - tz) < 0.3
		if not mine and gdoor_locked(d) then
			local dd = math.sqrt((d.x - px) ^ 2 + (d.z - pz) ^ 2)
			local r = math.min(0.55, math.max(0.15, dd - 0.1))
			avoid[#avoid + 1] = { x0 = d.x - r, x1 = d.x + r, z0 = d.z - r, z1 = d.z + r,
			                      y0 = d.fy and d.fy - 0.5, y1 = d.fy and d.fy + 2.0, pad = 0.05 }
		end
	end
	-- a door that takes you to another map, standing in an open doorway with no box of its own
	-- (the Realm of the Mighty's left door into L1, with a chest just behind it in the map):
	-- walking through it takes you away, so keep out of the doorway unless it is where you are
	-- going
	-- (only there: elsewhere a door at the end of a narrow way, Exterior 3's door back into Disc
	-- 5 at the end of the roof, came out unreachable, its own box filling the way to it)
	local here_id = u16(MAPID)
	for _, d in ipairs(here_id == 4400 and town_doors() or {}) do
		local mine = tx and math.abs(d.x - tx) < 0.3 and math.abs(d.z - tz) < 0.3
		if not mine and d.id and d.id ~= here_id and MAPIDS[d.id] then
			local dd = math.sqrt((d.x - px) ^ 2 + (d.z - pz) ^ 2)
			local rx, rz = math.max(0.9, math.min(2.5, d.sx or 0)), math.max(0.9, math.min(2.5, d.sz or 0))
			if dd > math.max(rx, rz) + 0.4 then
				avoid[#avoid + 1] = { x0 = d.x - rx, x1 = d.x + rx, z0 = d.z - rz, z1 = d.z + rz,
				                      y0 = d.fy and d.fy - 0.5, y1 = d.fy and d.fy + 2.0, pad = 0.05 }
			end
		end
	end
	for _, b in ipairs(sea_avoid(px, pz)) do avoid[#avoid + 1] = b end
	-- on the way to something: the other chests, pots and barrels are in the way too (the map's
	-- walls do not have them). A chest next to the one you want, in a row, was walked into.
	if tx then
		for _, b in ipairs(things_in_way(tx, tz, px, pz)) do avoid[#avoid + 1] = b end
	end
	return avoid
end
-- pots and barrels auto walk smashed on the way (this visit to this map): no longer in the way
SMASHED, SMASHED_MAP = {}, nil
function smashed_key(x, z) return math.floor(x * 4 + 0.5) .. ":" .. math.floor(z * 4 + 0.5) end
function things_in_way(tx, tz, px, pz)
	local out = {}
	if SMASHED_MAP ~= u16(MAPID) then SMASHED, SMASHED_MAP = {}, u16(MAPID) end
	local py = select(2, player_pos())
	for _, it in ipairs(map_items()) do
		-- (one on another level is no obstacle; the straight line check does not look at heights)
		-- (nor a ladder: it is walked onto)
		local level = (not (it.fy and py) or math.abs(it.fy - py) < 1.5) and it.gkind ~= 9
		local mine = not level or tx and math.abs(it.x - tx) < 0.3 and math.abs(it.z - tz) < 0.3
		local here = math.abs(it.x - px) < 0.6 and math.abs(it.z - pz) < 0.6
		if not mine and not here and not SMASHED[smashed_key(it.x, it.z)] then
			out[#out + 1] = { x0 = it.x - 0.4, x1 = it.x + 0.4, z0 = it.z - 0.4, z1 = it.z + 0.4,
				y0 = it.fy, y1 = it.fy and (it.fy + 1.0), pad = 0.15, thing = true, cx = it.x, cz = it.z, label = it.label }
		end
	end
	-- and people standing close by: the walls do not show them, and two of them either side of you
	-- with a ramp's wall in front (Bloomingdale's crowd at the foot of the steps up to Marion's
	-- gate) leave no way on but back round them (not the one you are going to, nor one you are
	-- right up against: there has to be a way to step away)
	local okc, cl = pcall(characters)
	for _, c in ipairs(okc and cl or {}) do
		if not c.thing and not c.item and c.x then
			local dp = (c.x - px) ^ 2 + (c.z - pz) ^ 2
			local mine = tx and math.abs(c.x - tx) < 0.6 and math.abs(c.z - tz) < 0.6
			local level = not (c.fy and py) or math.abs(c.fy - py) < 1.5
			if level and not mine and dp < 225 and dp > 0.16 then
				-- (a person and you are both about a step wide: keep three quarters of a step
				-- between your middles, or you brush them and stop)
				-- (right beside you: a smaller box that leaves you outside it, so you can step away)
				local hw, pd = 0.45, 0.25
				if math.abs(c.x - px) < 0.8 and math.abs(c.z - pz) < 0.8 then hw, pd = 0.15, 0.15 end
				out[#out + 1] = { x0 = c.x - hw, x1 = c.x + hw, z0 = c.z - hw, z1 = c.z + hw,
					y0 = c.fy, y1 = c.fy and (c.fy + 1.0), pad = pd, person = true }
			end
		end
	end
	-- and a town's house doors: walking past one too close goes in (on the way to the sailor
	-- by Dourbridge's bar, into the bar)
	local okd, tdl = pcall(town_doors)
	for _, d in ipairs(okd and tdl or {}) do
		local mine = tx and math.abs(d.x - tx) < 0.3 and math.abs(d.z - tz) < 0.3
		local level = not (d.fy and py) or math.abs(d.fy - py) < 1.5
		-- (only doors out to somewhere else: a door between two rooms of the same place, leading
		-- nowhere of its own (Alltrades Abbey's), is the way through and must stay open)
		local leads_out = d.id and d.id ~= 0 and d.id ~= u16(MAPID)
		if not mine and level and leads_out then
			-- (a door's box is 1.2 by 2 steps, turned whichever way the door faces; standing in
			-- that, just out of the door, only the door itself, so you can step away from it but
			-- the route does not go back in)
			local r = (math.abs(d.x - px) < 1.3 and math.abs(d.z - pz) < 1.3) and 0.4 or 1.2
			out[#out + 1] = { x0 = d.x - r, x1 = d.x + r, z0 = d.z - r, z1 = d.z + r,
				y0 = d.fy and (d.fy - 0.6), y1 = d.fy and (d.fy + 2.0), pad = 0.1, tdoor = true, door_id = d.id, door_label = d.label }
		end
	end
	return out
end
-- Where you can walk from where you stand, without going through a door. One map can hold
-- several rooms that are only joined through another map (the side rooms off a hall), so a thing
-- can be close by and still out of reach. Worked out once per room and kept.
REACH = nil
REACH_CELL = 0.5
REACH_MAX = 20000
function reach_key(i, j) return (i + 20000) * 40000 + (j + 20000) end
function reach_region(n, px, py, pz, shut)
	local C = REACH_CELL
	local si, sj = math.floor(px / C + 0.5), math.floor(pz / C + 0.5)
	local R = REACH
	if shut then R = REACH_SHUT end
	-- (kept for a while only: one worked out as you arrived at the Magmaroo's summit, mid-scene,
	-- had the rest of the summit cut off, and kept saying "no way there" after it)
	-- (nor one worked out in the first three seconds in a place: you are still standing in the
	-- way in, and the Gortress' people all came out "no way there" until it was worked out again)
	reach_map_tick()
	if R and R.n == n and math.abs((R.py or 0) - (py or 0)) < 1.5 then
		local inside = R.truncated and (px - R.x) ^ 2 + (pz - R.z) ^ 2 < 64
		for di = -1, 1 do for dj = -1, 1 do
			if R.cells[reach_key(si + di, sj + dj)] then inside = true end
		end end
		if inside then
			local arriving = frame - (REACH_MAP_FRAME or 0) <= 180
			local early = (R.at or 0) - (REACH_MAP_FRAME or 0) <= 180
			-- (while you are still arriving, one worked out a moment ago is kept)
			if arriving and frame - (R.at or 0) < 30 then return R end
			-- (an old one is kept while a fresh one is worked out a little each frame, so the
			-- lists don't stall the game)
			if not arriving and not early then
				if frame - (R.at or 0) >= 900 then reach_refresh(n, px, py, pz, shut) end
				return R
			end
		end
	end
	return reach_compute(n, px, py, pz, shut)
end
-- the map you are on, and when you came to it
function reach_map_tick()
	-- (not in a battle or a fade: the battle's own map in between is not arriving somewhere new,
	-- and the way you can walk would be worked out again after every fight)
	if in_battle() or fading() then return end
	local mid = u16(MAPID)
	if mid ~= REACH_MAPID then
		REACH_MAPID, REACH_MAP_FRAME = mid, frame
		REACH_JOB = nil
	end
end
-- working out where you can walk again, a little each frame
REACH_JOB = nil
function reach_refresh(n, px, py, pz, shut)
	if REACH_JOB then return end
	REACH_JOB = { n = n, map = REACH_MAPID, co = coroutine.create(function() return reach_compute(n, px, py, pz, shut) end) }
end
REACH_PRE_AT = -1000
function reach_job_step()
	local J = REACH_JOB
	if not J then
		-- worked out ahead, a few seconds after you arrive (or when you have walked out of the
		-- part worked out), so the lists don't have to stop and work it out
		if frame % 10 ~= 0 or frame - REACH_PRE_AT < 300 then return end
		if frame - (REACH_MAP_FRAME or 0) <= 190 or frame - code_changed_frame < 150 or fading() or in_battle() or (walk_g and walk_g()) then return end
		local n = nav_ready()
		if not n or n.reach_big then return end
		local px, py, pz = player_pos()
		if not px then return end
		local R = REACH
		if R and R.n == n and (R.at or 0) - (REACH_MAP_FRAME or 0) > 180 and math.abs((R.py or 0) - py) < 1.5 then
			if R.truncated then return end
			local C = REACH_CELL
			local si, sj = math.floor(px / C + 0.5), math.floor(pz / C + 0.5)
			for di = -1, 1 do for dj = -1, 1 do
				if R.cells[reach_key(si + di, sj + dj)] then return end
			end end
		end
		REACH_PRE_AT = frame
		reach_refresh(n, px, py, pz, false)
		REACH_JOB.pre = true
		return
	end
	if J.map ~= REACH_MAPID or nav_ready() ~= J.n then REACH_JOB = nil return end
	plan_clock = os.clock and os.clock() or nil
	REACH_IN_JOB = true
	local ok = coroutine.resume(J.co)
	REACH_IN_JOB = false
	if not ok or coroutine.status(J.co) == "dead" then
		REACH_JOB = nil
		-- (too big to work out in one go: a field, worked out the other way)
		if ok and J.pre and REACH and REACH.truncated and REACH.n == J.n then
			J.n.reach_big = true
			local px, py, pz = player_pos()
			if px then pcall(reach_big_get, J.n, px, py, pz) end
		end
	end
end
function reach_compute(n, px, py, pz, shut)
	local C = REACH_CELL
	n.py = py
	local avoid = avoid_list(nil, nil, px, pz)
	if shut then
		-- every door of the map closed: which room you are in
		local base, gn = u32(GIMMICK_PTR), u32(GIMMICK_COUNT)
		if gn > 0 and gn <= 200 and inram(base, gn * 0x74) then
			for k = 0, gn - 1 do
				local g = base + k * 0x74
				if u32(g + 4) == 2 then
					local gx, gz = s32(g + 8) / 4096, s32(g + 0x10) / 4096
					if (px - gx) ^ 2 + (pz - gz) ^ 2 > 3 then
						avoid[#avoid + 1] = { x0 = gx - 1.6, x1 = gx + 1.6, z0 = gz - 1.6, z1 = gz + 1.6, pad = 0.05 }
					end
				end
			end
		end
	end
	if n.nfloors > 0 and py then
		local keep = REACH
		local r = reach_region3(n, px, py, pz, avoid)
		if shut then REACH_SHUT, REACH = r, keep end
		return r
	end
	local cells, q, qh = {}, {}, 1
	local function ok(i, j)
		local x, z = i * C, j * C
		if not clear_at(n, x, z, 0.25, true) then return false end
		for _, b in ipairs(avoid) do
			local pd = b.pad or 0.6
			if x > b.x0 - pd and x < b.x1 + pd and z > b.z0 - pd and z < b.z1 + pd then return false end
		end
		return true
	end
	-- start from the nearest open spot (you may be standing against a wall)
	local start = nil
	for r = 0, 2 do
		for di = -r, r do for dj = -r, r do
			if not start and ok(si + di, sj + dj) then start = { si + di, sj + dj } end
		end end
	end
	if not start then if shut then REACH_SHUT = nil else REACH = nil end return nil end
	cells[reach_key(start[1], start[2])] = true
	q[1] = start
	local count, truncated = 1, false
	while qh <= #q do
		local c = q[qh] qh = qh + 1
		local i, j = c[1], c[2]
		for _, d in ipairs(NEIGH) do
			local ni, nj = i + d[1], j + d[2]
			local k = reach_key(ni, nj)
			if cells[k] == nil then
				if ok(ni, nj) and not wall_between(n, i * C, j * C, ni * C, nj * C) then
					cells[k] = true
					count = count + 1
					q[#q + 1] = { ni, nj }
				end
			end
		end
		if count > REACH_MAX then truncated = true break end
		if REACH_IN_JOB and count % 32 == 0 and plan_clock and os.clock() - plan_clock > PLAN_SLICE and coroutine.isyieldable() then
			coroutine.yield()
		end
	end
	local res = { n = n, cells = cells, py = py, x = px, z = pz, truncated = truncated, count = count, at = frame }
	if shut then REACH_SHUT = res else REACH = res end
	return res
end
-- the same over floors at different heights (stairs, ramps, balconies)
-- an exit's box, as a key (the avoid list keeps some boxes as copies)
function box_key(b) return string.format("%.1f,%.1f,%.1f,%.1f", b.x0, b.x1, b.z0, b.z1) end
function reach_region3(n, px, py, pz, avoid, maxc, room)
	local C = REACH_CELL
	room = room or 0.25
	local MAXC = maxc or REACH_MAX
	local si, sj = math.floor(px / C + 0.5), math.floor(pz / C + 0.5)
	local sh = floor_near(n, px, pz, py, 1.5) or py
	local function k3(i, j, h) return reach_key(i, j) * 64 + (math.floor(h * 2 + 0.5) % 64) end
	local cells, seen, q, qh = {}, {}, {}, 1
	local touched = {}
	local fh_memo = {}
	local function fhs_at(i, j)
		local ck = reach_key(i, j)
		local f = fh_memo[ck]
		if not f then f = floor_heights(n, i * C, j * C) fh_memo[ck] = f end
		return f
	end
	local start = nil
	-- (first a spot on your side of any wall: at the foot of the Old School library's ladder,
	-- right against the wall it hangs on, the nearest spot of the grid is the far side of it)
	for pass = 1, 2 do
		for r = 0, 2 do
			for di = -r, r do for dj = -r, r do
				if not start then
					for _, h in ipairs(fhs_at(si + di, sj + dj)) do
						if not start and math.abs(h - sh) < 1.0 and clear_at3(n, (si + di) * C, (sj + dj) * C, h, room)
							and (pass == 2 or not wall_between3(n, px, pz, (si + di) * C, (sj + dj) * C, math.max(h, sh))) then start = { si + di, sj + dj, h } end
					end
				end
			end end
		end
	end
	if not start then REACH = nil return nil end
	seen[k3(start[1], start[2], start[3])] = true
	cells[reach_key(start[1], start[2])] = true
	q[1] = start
	local count, truncated = 1, false
	while qh <= #q do
		local c = q[qh] qh = qh + 1
		local i, j, h = c[1], c[2], c[3]
		for _, d in ipairs(NEIGH) do
			local ni, nj = i + d[1], j + d[2]
			local x, z = ni * C, nj * C
			for _, nh in ipairs(fhs_at(ni, nj)) do
				local k = k3(ni, nj, nh)
				if not seen[k] and rise_ok(n, i * C, j * C, h, x, z, nh, d[3])
					and not step_under(nh < h and fhs_at(ni, nj) or fhs_at(i, j), h, nh) then
					if clear_at3(n, x, z, nh, room) and not wall_between3(n, i * C, j * C, x, z, math.max(h, nh)) then
						if not in_avoid(avoid, x, z, nh, 0.6) then
							seen[k] = true
							cells[reach_key(ni, nj)] = true
							count = count + 1
							q[#q + 1] = { ni, nj, nh }
						else
							-- walked right up to an exit's box: that exit can be reached
							for _, b in ipairs(avoid) do
								local pad = b.pad or 0.6
								if x > b.x0 - pad and x < b.x1 + pad and z > b.z0 - pad and z < b.z1 + pad
									and (not b.y0 or (nh > b.y0 - 0.5 and nh < b.y1 + 0.5)) then touched[box_key(b)] = true end
							end
						end
					end
				end
			end
		end
		if count > MAXC then truncated = true break end
		-- (the whole of a big field, worked out a little each frame)
		if (maxc or REACH_IN_JOB) and count % 32 == 0 and plan_clock and os.clock() - plan_clock > PLAN_SLICE and coroutine.isyieldable() then
			coroutine.yield()
		end
	end
	local res = { n = n, cells = cells, cells3 = seen, k3 = k3, py = py, x = px, z = pz, truncated = truncated, count = count, touched = touched, at = frame }
	if not maxc then REACH = res end
	return res
end
-- A big open map (a field) is too big to work out in one go: work out once, over a few frames,
-- where you can walk from where you are, and keep it while you stay in that part of the field
-- (a river or a cliff splits some fields in two: an exit on the far side is out of reach).
REACH_BIG = { n = nil, co = nil, R = nil }
function reach_big_get(n, px, py, pz)
	local B = REACH_BIG
	if (n.nfloors or 0) == 0 then return nil end
	if B.n == n and B.R and reach_near(B.R, px, pz) < 1.5 then return B.R end
	if B.co and B.n == n then return nil end          -- still working it out
	B.n, B.R = n, nil
	local av = avoid_list(nil, nil, px, pz)
	B.co = coroutine.create(function() return reach_region3(n, px, py, pz, av, 200000) end)
	return nil
end
function reach_big_step()
	local B = REACH_BIG
	if not B.co then return end
	if nav_ready() ~= B.n then B.co, B.n = nil, nil return end
	plan_clock = os.clock and os.clock() or nil
	local ok, R = coroutine.resume(B.co)
	if coroutine.status(B.co) == "dead" then
		B.co = nil
		if ok and R and not R.truncated then B.R = R end
	end
end
-- with floors at different heights: can you get near this spot at the height it is at (a chest
-- on top of a tower stands over ground you can walk on)? nil when it cannot be told
-- (strict, for a chest or pot you open from right beside it: a spot you can reach more than a
-- step and a half away only counts with no wall between it and the thing. The chest in the
-- Old School library's sunken bay, under the bridges, is a wall away from the floor behind it)
function reach_near3(R, n, x, z, y, strict, tol)
	if not R.cells3 or not y then return nil end
	local fh, fd = nil, tol or 1.5
	for _, h in ipairs(floor_heights(n, x, z)) do
		if math.abs(h - y) < fd then fh, fd = h, math.abs(h - y) end
	end
	if not fh then return nil end
	local C = REACH_CELL
	local ci, cj = math.floor(x / C + 0.5), math.floor(z / C + 0.5)
	for di = -5, 5 do for dj = -5, 5 do
		for dh = -1, 1 do
			if R.cells3[R.k3(ci + di, cj + dj, fh + dh * 0.5)] then
				if not strict or di * di + dj * dj <= 9 then return true end
				if not wall_between3(n, (ci + di) * C, (cj + dj) * C, x, z, fh) then return true end
			end
		end
	end end
	return false
end
-- can you get within talking distance of this spot (across a counter is fine)?
-- Things out of reach that the map of walls says can be walked to, found by trying (map code,
-- then the thing's place, as the item notes)
FORCE_UNREACH = { ["X04M00|0.0|-24.1"] = true }
FORCE_REACH = { ["X04M22|0.0|-50.0"] = true }
-- the Realm of the Mighty's walled garden at the foot of the long vine: out of reach unless you
-- are in it (down the vine, or out of the room off it)
-- from the garden, something down at the front: the way is through the room off the garden and
-- out by its door, the shortcut
function x04_garden_via(it)
	if not it.unreachable or (here_map_code() or ""):sub(1, 6) ~= "X04M00" or not x04_in_garden(player_pos()) then return false end
	if it.kind == 0 and it.id == 4412 then return false end
	-- (not the chest behind the building with the two doors: no way to it from the front either)
	if FORCE_UNREACH[(here_map_code() or ""):sub(1, 6) .. "|" .. string.format("%.1f", it.x) .. "|" .. string.format("%.1f", it.z)] then return false end
	local ty = it.y0 or it.fy or 0
	local tin = it.x > 12 and it.x < 32 and it.z > -22.5 and it.z < -8 and ty < 1.5
	return not tin and ty < 4
end
function x04_in_garden(px, py, pz)
	return px and px > 12 and px < 32 and pz > -22.5 and pz < -8 and py < 1.5 and py > -1
		and not (px < 14.5 and pz < -17)
end
for _, k in ipairs({ "X04M00|13.2|-11.0", "X04M00|17.5|-14.3", "X04M00|31.1|-20.9" }) do
	-- (or up at the top, where the long vine starts down: after L5)
	FORCE_UNREACH[k] = function(px, py, pz) return not x04_in_garden(px, py, pz) and not (py and py > 20) end
end
-- Whether some spot you can walk to, within maxd of (x, z), has no wall between it and there
-- (true), all of them have one (false), or none is that near (nil)
function reach_clear_near(R, n, x, z, h, maxd)
	local C = REACH_CELL
	local ci, cj = math.floor(x / C + 0.5), math.floor(z / C + 0.5)
	local w = math.ceil(maxd / C) + 1
	local cand = {}
	for di = -w, w do for dj = -w, w do
		if R.cells[reach_key(ci + di, cj + dj)] then
			local cx, cz = (ci + di) * C, (cj + dj) * C
			local dd = (cx - x) ^ 2 + (cz - z) ^ 2
			if dd <= maxd * maxd then cand[#cand + 1] = { cx, cz, dd } end
		end
	end end
	if #cand == 0 then return nil end
	table.sort(cand, function(a, b) return a[3] < b[3] end)
	for k = 1, math.min(#cand, 16) do
		local c = cand[k]
		-- (to just short of the thing itself, which can be solid; a chest is about a step wide, and
		-- one can sit right up against a wall, its middle on the wall's line: the Realm of the
		-- Mighty's L5, the blue chest at the tip of the walled path)
		local dx, dz = x - c[1], z - c[2]
		local L = math.sqrt(c[3])
		local ex, ez = x, z
		if L > 0.8 then ex, ez = x - dx / L * 0.7, z - dz / L * 0.7 end
		if L <= 0.8 or not wall_between3(n, c[1], c[2], ex, ez, h + 0.5) then return true end
	end
	return false
end
function reach_near(R, x, z, cells)
	-- (asked again and again for the same spots as the lists are read: remembered)
	local memo = nil
	if not cells then
		R.near_memo = R.near_memo or {}
		memo = R.near_memo[x]
		if memo and memo[z] then return memo[z] end
	end
	local C = REACH_CELL
	local ci, cj = math.floor(x / C + 0.5), math.floor(z / C + 0.5)
	local best = 1e9
	local w = cells or 6
	local rc = R.cells
	-- (ring by ring outwards: once one is found, a ring further out cannot be nearer)
	for r = 0, w do
		for di = -r, r do
			local edge = di == -r or di == r
			local step = edge and 1 or 2 * r
			for dj = -r, r, (step > 0 and step or 1) do
				if rc[reach_key(ci + di, cj + dj)] then
					local dd = ((ci + di) * C - x) ^ 2 + ((cj + dj) * C - z) ^ 2
					if dd < best then best = dd end
				end
			end
		end
		if best <= ((r + 0.5) * C) ^ 2 then break end
	end
	local d = math.sqrt(best)
	if not cells then
		if not memo then memo = {} R.near_memo[x] = memo end
		memo[z] = d
	end
	return d
end
REACH_TALK = 2.2
REACH_DOOR = 2.2
-- mark the things in the list you cannot walk to from here, and put them after the rest
function reach_mark(list)
	local n = nav_ready()
	local px, py, pz = player_pos()
	if not n or not px then return list end
	-- just arrived: you are put in the new map a moment after it changes, so where you stand is
	-- not known yet ("Doors, 6, all in other rooms" on coming into Zere)
	if frame - code_changed_frame < 150 or fading() then return list end
	local ok, R
	if n.reach_big then
		-- a big open map (a field): worked out bit by bit (until then, nothing is marked)
		ok, R = pcall(reach_big_get, n, px, py, pz)
		if not ok or not R then return list end
	else
		ok, R = pcall(reach_region, n, px, py, pz)
		if ok and R and R.truncated then n.reach_big = true pcall(reach_big_get, n, px, py, pz) end
		if not ok or not R or R.truncated then return list end
		-- a scrap of floor (lying in bed, standing on a table in a scene): no telling yet
		if (R.count or 0) < 16 then return list end
	end
	for _, it in ipairs(list) do
		-- (an exit is a box at the map's edge you walk out through: it only has to be close to
		-- where you can walk; one across a river is out of reach)
		if not it.mark then
			local d = reach_near(R, it.x, it.z)
			-- (the ship lies in the water: what matters is the shore by it)
			if it.vehicle and it.wx then d = reach_near(R, it.wx, it.wz) end
			-- (a big exit box, 15 steps wide out in a field: what matters is walking up to it, which
			-- the flood notes when it is stopped at the box's edge; its middle can be far inside)
			if d > 0.5 and it.kind == 0 and it.x0 and R.touched and R.touched[box_key(it)] then d = 0 end
			-- (or close to the box's near side: out of Batsureg's cave the floor the map gives stops
			-- short of the way out, with nothing at all in between)
			if d > 4.0 and it.kind == 0 and it.x0 and it.x1 and it.z0 and it.z1 then
				local bx, bz = math.max(it.x0, math.min(px, it.x1)), math.max(it.z0, math.min(pz, it.z1))
				local d2 = reach_near(R, bx, bz, 8)
				if d2 < 3.6 and #floor_heights(n, bx, bz) == 0 then d = d2 end
			end
			-- (someone behind a counter deeper than talking reach, the nun at Alltrades Abbey's inn
			-- with a wall for a counter: what matters is the spot to talk from in front of it)
			if d > REACH_TALK and d < 5 and it.obj and not it.monster and not it.boss and not it.kind then
				local okc, ap = pcall(counter_approach, n, it.x, it.z, it.y0 or py, it.obj)
				if okc and ap and reach_near(R, ap.x, ap.z) < 0.8 then d = math.min(d, REACH_TALK) end
			end
			it.away = d
			it.unreachable = d > (it.kind == 0 and 4.0 or it.kind and REACH_DOOR or REACH_TALK) or nil
			-- (things found out of reach by trying, put in by hand)
			do
				local fu = FORCE_UNREACH[(here_map_code() or ""):sub(1, 6) .. "|" .. string.format("%.1f", it.x) .. "|" .. string.format("%.1f", it.z)]
				if not it.unreachable and fu and (fu == true or fu(px, py, pz)) then it.unreachable = true end
			end
			-- (a chest just across a wall from where you can walk, near enough as the crow flies: the
			-- one in the walled garden under the Realm of the Mighty's ladder. Some spot you can walk
			-- to near it, with no wall in between.)
			if not it.unreachable and it.item and not it.kind and d > 0.05 then
				local okc, clear = pcall(reach_clear_near, R, n, it.x, it.z, it.fy or py, REACH_TALK)
				if okc and clear == false then it.unreachable = true end
			end
			local iy = it.y0 and it.y1 and (it.y0 + it.y1) / 2 or it.fy
			-- (not for exits: a stairway's exit box sits up at the top of its steps, above the floor
			-- you walk up from)
			if not it.unreachable and iy and it.kind ~= 0 and reach_near3(R, n, it.x, it.z, iy, it.item and it.gkind ~= 9) == false then it.unreachable = true end
			-- (but an exit far below or above where you stand, more than a flight of steps, as the cave
			-- mouth under the ledge outside Tywll Cave's upper floor, is on another level)
			-- (not one the mod knows a stairway leads to, "stairs down to ...": the flood does not
			-- follow every flight of steps down)
			-- (nor one the flood walked right up to: Gleeba's way out to the Djust Desert is down a long
			-- slope, its box far below the square you start from)
			-- (nor a hole in the floor, a box whose top comes up to where you stand: the three holes
			-- you drop through in the Bowhole)
			if not it.unreachable and it.kind == 0 and it.y0 and math.abs(it.y0 - py) > 4
				and not (it.x0 and R.touched and R.touched[box_key(it)])
				and not (it.y1 and it.y0 < py and it.y1 > py - 1.2)
				and not (it.label or ""):find("^stairs") and not (it.label or ""):find("cave mouth on the ledge")
				-- (its box can sit nearly two steps below the floor it stands on: the Realm of the
				-- Mighty's lower way into Interior 3)
				and reach_near3(R, n, it.x, it.z, it.y0, nil, 2.5) == false then
				it.unreachable = true
			end
			-- (an exit whose box lies wholly below your feet, on the level beneath, with no floor you
			-- can walk to at its height: Gittingham Palace's rampart passages seen from the raised
			-- middle above them, said to be a step away)
			if not it.unreachable and it.kind == 0 and it.y0 and it.y1 and py > it.y1 + 0.6
				and not (it.x0 and R.touched and R.touched[box_key(it)])
				and not (it.label or ""):find("^stairs")
				and reach_near3(R, n, it.x, it.z, it.y0 + 0.5) == false then
				it.unreachable = true
			end
			-- (found walkable by trying, put in by hand: the summit's stairwell down to Disc 7, its
			-- floor sunk below the steps in front of it, that you walk straight down into)
			if it.unreachable and FORCE_REACH[(here_map_code() or ""):sub(1, 6) .. "|" .. string.format("%.1f", it.x) .. "|" .. string.format("%.1f", it.z)] then
				it.unreachable = nil
				it.straight_in = true
			end
			-- (a hole you drop through, its sides walls on the map: Gittingham Palace's North level 2)
			it.hole = nil
			if it.unreachable and it.kind == 0 and hole_exit(it, px, py, pz) then it.unreachable, it.hole = nil, true end
			it.level = it.unreachable and level_word(n, py, it.x, it.z, (it.kind ~= 0 or (it.y0 and math.abs(it.y0 - py) > 4)) and iy or nil) or nil
		end
	end
	return list
end
-- holes in the floor that you drop through, whose sides the map has as walls: you walk straight
-- off the edge into them (map code, then the exit's middle)
HOLE_EXITS = { ["C04M05|0.8|5.2"] = true }
function hole_exit(it, px, py, pz)
	local c = here_map_code() or map_code() or ""
	if not HOLE_EXITS[c:sub(1, 6) .. "|" .. string.format("%.1f", it.x) .. "|" .. string.format("%.1f", it.z)] then return false end
	if not py or (it.y1 and py < it.y1 - 0.3) then return false end
	return (it.x - px) ^ 2 + (it.z - pz) ^ 2 < 400
end
-- out of reach on a different level (from a castle's wall walk, the courtyard below): "lower down"
-- or "higher up", when nothing at that spot is at about your height
function level_word(n, py, x, z, y)
	if not py or (n.nfloors or 0) == 0 then return nil end
	local fs = floor_heights(n, x, z)
	if #fs == 0 then return nil end
	local best, bd = nil, 1e9
	for _, h in ipairs(fs) do
		local d = math.abs(h - py)
		if d < bd then best, bd = h, d end
	end
	if bd < 1.0 and not y then return nil end
	-- a door's box says how high it is (a terrace door has the courtyard under it too)
	if y then
		local yb, yd = nil, 1.5
		for _, h in ipairs(fs) do if math.abs(h - y) < yd then yb, yd = h, math.abs(h - y) end end
		if not yb then return nil end
		if math.abs(yb - py) < 1.0 then return nil end
		best = yb
	end
	return best < py and "lower down" or "higher up"
end
-- said when a thing on the list cannot be walked to from here
-- How to get to something you cannot walk to, where that is known: the Heights of Loneliness'
-- kitty litter chest is on a ledge reached only through the caves
-- Gittingham Palace's North part: the six chests are walled in, in the middle, open only on
-- the east side
CHESTS_404 = "walled in, in the middle of the North part, and open only on its east side: the way in is from the East part, through its North door, or drop down to them through the hole in the floor of North level 2, up the stairs here"
RAMPART_PASSAGE = "on the inner rampart, by the palace's raised middle, reached from the palace grounds' walkway in the middle; the outer rampart along the palace wall, where North level 2's door comes out, does not reach it, and nor do the ground or the raised middle. Another way into level 2's north side: from the ground, the passage into the west room off the palace grounds, then the stairs up to level 2 by the healing light"
CHESTS_405 = "down in the hole in the middle, in the North part below: drop through the hole in the floor, in the exits list, to land among them"
BOOK_405 = "across the hole from this west side, on the east side, and no way leads round: drop through the hole in the floor (exits list), land among the six chests below, walk out of their square on its east side, and take the stairs up to North level 2's east side; the book is beside the top"
ITEM_NOTES = {
	["D07M03|-16.5|-5.5"] = "reached through the first hole, into a cave, in the exits list",
	["C04M05|5.3|0.1"] = BOOK_405,
	["X04M04|27.8|-25.7"] = "on the walkway behind the railing, east: you reach it from L1's upper part, coming down the stairs from L2: down the ramp to the east, south to the ladder, up it, and south along the walkway",
	["X04M00|0.0|-24.1"] = "behind the building with the two doors, on the far side of its back wall: the doorway behind the left door is only a small alcove that takes you into L1, and no way round reached it from this side when tried; it may be reached later, from behind",
	["X04M00|13.2|-11.0"] = "in the walled garden at the foot of the long vine: climb down the long vine from the top, after L5",
	["X04M00|31.1|-20.9"] = "the bottom of the long vine, in the walled garden: climb down it from the top, after L5",
	["X04M00|17.5|-14.3"] = "in the walled garden at the bottom of the long vine (the ladder in the list): climb down it from the top, after L5; it holds a seed of life",
	["C04M00|-11.4|-4.5"] = RAMPART_PASSAGE, ["C04M00|11.4|-4.5"] = RAMPART_PASSAGE,
	["C04M07|0.0|-6.3"] = "on level 2's north side, which this middle walkway does not reach: out by the door out south onto the palace grounds' walkway, and from there along to the passage up on the east or west rampart, into level 2; that brings you onto the north side",
	-- (North level 2's west door: the outer west rampart, which reaches only the roof chest)
	["C04M05|-1.9|3.5"] = CHESTS_405, ["C04M05|-1.9|7.0"] = CHESTS_405, ["C04M05|0.0|5.7"] = CHESTS_405, ["C04M05|1.8|4.8"] = CHESTS_405,
	["C04M04|-2.0|3.0"] = CHESTS_404,
	["C04M04|-2.0|5.5"] = CHESTS_404,
	["C04M04|0.0|3.0"] = CHESTS_404,
	["C04M04|0.0|5.5"] = CHESTS_404,
	["C04M04|2.0|3.0"] = CHESTS_404,
	["C04M04|2.0|5.5"] = CHESTS_404,
}
function item_note(it)
	local c = here_map_code() or map_code() or ""
	return ITEM_NOTES[c:sub(1, 6) .. "|" .. string.format("%.1f", it.x) .. "|" .. string.format("%.1f", it.z)]
end
-- can a run of ladders take you there from where you are (worked out once per spot)
LADDER_OK_CACHE = {}
function ladder_route_known(it)
	local ladders = ladder_list()
	if #ladders == 0 then return false end
	local px, py, pz = player_pos()
	if not px then return false end
	local ty = it.y0 or it.fy
	if not ty then return false end
	-- (an exit's box starts below the floor at its door: Exterior 2's ways back into L6, their
	-- floor a step and a half up from the bottom of the box)
	if it.kind == 0 and it.y0 and it.y1 then ty = exit_floor_y(it) end
	local k = string.format("%s|%.1f|%.1f|%d|%d|%d", here_code() or "", it.x, it.z, math.floor(px), math.floor(py), math.floor(pz))
	if LADDER_OK_CACHE[k] == nil then
		local ok, l = pcall(ladder_chain, ladders, it, ty, px, py, pz, on_ladder(px, py, pz))
		LADDER_OK_CACHE[k] = (ok and l) and true or false
	end
	return LADDER_OK_CACHE[k]
end
-- a locked door inside the map close to something you cannot get to: it is most likely behind it
function locked_door_by(it)
	for _, d in ipairs(town_doors()) do
		if (d.x - it.x) ^ 2 + (d.z - it.z) ^ 2 < 4.5 ^ 2 and gdoor_locked(d) then return d end
	end
	return nil
end
function unreachable_msg(it)
	if not it.unreachable then return nil end
	local ld = it.kind ~= 1 and locked_door_by(it)
	if ld then
		local _, _, key = pcall(door_lock, u16(MAPID), door_gids_at(ld.x, ld.z, 0.6))
		return "There is no way to " .. it.label .. " from here. It is behind a locked door, " .. directions_to(ld.x, ld.z)
			.. (type(key) == "number" and KEY_NAMES[key] and (". The door opens with " .. KEY_NAMES[key]) or "") .. "."
	end
	local note = item_note(it)
	if note then return "There is no way to " .. it.label .. " from here. It is " .. note .. "." end
	local code = map_code() or ""
	local what = (it.kind == 1) and "That door is" or "It is"
	if it.level then
		return "There is no way to " .. it.label .. " from here. " .. what .. " " .. it.level .. ", on another level from where you are. Go through a door or find stairs to get there."
	end
	if code:match("^F") or code:match("^S") or it.kind == 0 then
		-- out in the open: water, cliffs or a fence in between
		return "There is no way to " .. it.label .. " from here. It is across water, a cliff or a fence; the way there is round through another part of this area, or another area."
	end
	return "There is no way to " .. it.label .. " from here. " .. what .. " in another room or behind a wall. Go through a door to get there."
end
function reach_test_g()
	local list = build_nearby_g()
	local px, py, pz = player_pos()
	return list, REACH, px, py, pz
end

local walk = nil
function walk_g() return walk end
local function stop_walk(msg)
	-- (stuck just as a battle starts: the screen freezes for the battle and the walk thinks it is
	-- stuck. If a battle does come in the next moment, carry on after it.)
	if msg and msg:find("^As close") and walk and walk.item and not walk.monster and (frame - walk.start) > 60 then
		walk_resume = { it = walk.item, code = walk.code, frame = frame }
	end
	walk = nil
	if msg and (msg:find("^Arrived") or msg:find("^In front of")) and sound and not FOLLOW then pcall(sound.play, "chime", 0, 0, -0.5, 0.8) end
	if msg then say(msg, true) end
end
dq9_debug = function() return walk end
STOP_WALK = stop_walk
WALK_ITEM_KEY = function() return walk and walk.item and walk.item.key end
-- Shopkeepers and innkeepers stand behind a counter: a raised top between two walls. Walking
-- up behind them is the wrong side ("check in over the counter"), so for a person with a counter
-- right next to them, go to the other side of it and face them across it. Of the two sides the
-- customers' side is the roomier one.
-- Where the game lets you talk to someone from: shopkeepers, bank clerks and the like have a
-- box set out in front of their counter (stored just before their placement record: a word
-- 0x50, then the box's far x, far z, near x, near z). Its middle, or the nearest clear spot in it.
function zone_box(o)
	local r = u32(o + 0x0C)
	if not inram(r - 0x20, 0x40) or u32(r - 0x18) ~= 0x50 then return nil end
	local x1, z1, x0, z0 = s32(r - 0x14) / 4096, s32(r - 0x10) / 4096, s32(r - 0x0C) / 4096, s32(r - 0x08) / 4096
	if not (x1 > x0 and z1 > z0 and x1 - x0 < 8 and z1 - z0 < 8) then return nil end
	local ox, oz = s32(o + 0x24) / 4096, s32(o + 0x2C) / 4096
	if (ox - (x0 + x1) / 2) ^ 2 + (oz - (z0 + z1) / 2) ^ 2 > 36 then return nil end
	-- the box is where you talk to them from: right by them (the old woman at Zere's inn points
	-- at a box by the old man asleep across the room)
	local nx, nz = math.max(x0, math.min(ox, x1)), math.max(z0, math.min(oz, z1))
	if (ox - nx) ^ 2 + (oz - nz) ^ 2 > 3.0 ^ 2 then return nil end
	return x0, z0, x1, z1
end
-- The same boxes, taken from the game's files for every map (map id -> {near x, near z, far x,
-- far z}): some people, such as Coffinwell's innkeeper, have no pointer to theirs in memory.
-- Talked to from anywhere else, she only talks about the disease.
TALK_ZONES = {[100]={{-1.72,4.36,-0.82,5.46}}, [104]={{-3.94,-0.2,-2.84,1},{-3.52,-0.83,-1.52,1.17},{-3.19,-1.01,-1.89,0.19},{-1.01,-11.59,0.19,-9.99}}, [105]={{-2.65,-1.41,-0.05,0.68}}, [106]={{-2.55,-3.67,-1.35,-2.47}}, [107]={{-1.96,3.96,0.59,4.69},{-1.91,3.59,0.59,4.69},{0.21,5.25,1.51,6.85}}, [108]={{-1.08,0.18,0.92,2.18}}, [109]={{-0.76,-1.82,1.34,-0.82}}, [114]={{6.04,1.94,9.94,5.04},{12.72,6.12,14.51,8.52}}, [116]={{4.38,-33.95,5.87,-32.65}}, [198]={{-6.08,14.78,-4.08,16.88},{4.02,14.47,6.52,16.47}}, [200]={{-1.87,-10.86,1.83,-6.96}}, [201]={{-2.64,-40.32,2.45,-36.62}}, [204]={{-11.63,-17.35,-10.63,-16.35}}, [210]={{-4.58,0.05,-2.98,1.55}}, [211]={{-3.62,-0.02,-2.62,0.98}}, [216]={{-0.53,-0.88,0.47,0.12}}, [219]={{-0.53,-0.88,0.47,0.12},{1.77,7.72,3.86,9.32},{6.86,8.69,8.55,10.29}}, [401]={{-2.72,-9.23,2.57,-5.63}}, [1100]={{14.11,-18.15,15.91,-16.26}}, [1102]={{-2.1,-0.21,-1.1,0.79}}, [1103]={{-1.7,-0.2,0,1.59},{-1.04,0.32,-0.04,1.32}}, [1105]={{-2.1,-0.21,-1.1,0.79}}, [1106]={{-0.86,-3.18,0.94,-1.78}}, [1107]={{-2.1,-0.21,-1.1,0.79}}, [1110]={{-2.1,-0.21,-1.1,0.79}}, [1200]={{-13.26,-8.75,-11.26,-6.75},{-2.5,7.5,-0.5,9.5},{17.16,-16.26,18.26,-14.66}}, [1201]={{-4.77,-0.43,-1.47,1.17},{-4.37,-4.49,-1.27,-2.19},{-3.56,1.37,-2.36,3.17},{-1.09,-0.81,0.11,2.95}}, [1202]={{-1.09,-0.81,1.11,0.79},{3.86,-2.95,5.06,-1.66}}, [1203]={{-6.26,-1.13,-4.26,0.87},{-0.08,2.34,2.32,4.74}}, [1204]={{-4.77,-0.43,-1.47,1.17},{2.53,-2.87,5.93,0.03}}, [1206]={{-3.56,1.37,-2.36,3.17}}, [1300]={{-7.92,9.39,-5.82,11.59},{-5.06,16.87,-2.07,18.97},{2.18,16.61,5.18,18.81},{14.09,-8.87,15.09,-6.98}}, [1301]={{3.25,3.25,4.25,5.05}}, [1501]={{-3.7,-3.55,-0.01,-0.35},{-1.21,3.68,0.09,6.58}}, [1502]={{-2.36,-4.09,0.94,-1.09}}, [1503]={{-1.76,-1.63,0.14,-0.13}}, [1504]={{-1.05,-1.65,0.65,0.05}}, [1505]={{-7.64,-3.43,-5.54,0.66},{-4.55,-3.57,-2.15,0.83}}, [1506]={{-0.98,-1.13,0.92,0.17}}, [1700]={{-13.26,-8.75,-11.26,-6.75},{-12.84,3.67,-11.54,5.27},{-9.53,-19.34,-8.03,-17.84},{-5.65,-7.17,1.84,-1.88},{-2.5,7.5,-0.5,9.5},{6.31,8.4,8.11,10},{9.46,-1,11.16,0.6},{11.29,-16.74,12.89,-15.44},{11.83,3.33,13.53,5.13},{12.91,-7.91,14.91,-5.52},{16,-12.28,18,-9.88}}, [1706]={{-0.77,-11.01,0.73,-8.01}}, [1800]={{-12.26,-8.22,-9.86,-6.72},{-7.7,26.27,-5.2,29.06},{4,18.47,5.2,21.27}}, [1802]={{1.98,-1.5,2.98,-0.5}}, [1806]={{-0.48,2.84,0.62,5.04}}, [1807]={{5.23,-5.35,7.72,-2.65}}, [1808]={{-4.55,-5.27,-2.96,-3.37},{-1.18,-0.44,1.12,0.96}}, [1900]={{-19.2,17.7,-17.7,19.1},{-18.2,13.8,-15.8,16.4},{-10.89,4.49,-8.29,6.19},{-8.15,2.53,-4.85,4.22},{1.89,-0.14,4.29,1.06},{24.47,13.75,26.47,14.85}}, [1903]={{-0.89,-4.45,0.91,-3.05}}, [1904]={{6.74,-10.74,8.44,-9.74},{9.49,-0.47,10.49,0.53}}, [1911]={{-1.85,-1.64,1.95,-0.04},{-0.27,-1.62,2.52,-0.22}}, [2001]={{-10.28,1.13,-7.59,2.53}}, [2002]={{1.82,1.38,4.12,3.78}}, [2003]={{-6.28,-0.08,-2.78,3.32}}, [2004]={{2.48,-4.8,4.27,-3}}, [2005]={{-1,-3.06,1.19,-1.46}}, [2006]={{3.26,2.05,5.66,4.05}}, [2100]={{2.14,18.54,3.74,19.84}}, [2104]={{-1.37,-26.39,1.23,-24.79}}, [2107]={{-4.35,-2.07,-1.66,-0.67}}, [2200]={{-20.94,13.95,-19.24,15.45},{5.72,14.98,7.12,16.28}}, [2202]={{-4,-4.57,-3,-3.57},{-3.1,3.26,-2.1,4.26}}, [2203]={{0.15,-1.65,1.15,-0.65}}, [4104]={{-3.36,-2.52,3.24,1.27}}, [4105]={{-17.53,18.97,-15.84,21.17},{10.54,-2.83,13.44,0.47},{10.64,-2.81,16.14,0.68}}, [4106]={{-0.45,-18,0.55,-17}}, [4107]={{-13.51,11,-12.51,12},{-9.99,6.7,-8.29,8.7}}, [4201]={{-13.05,-2,-10.15,1.29},{-1.45,-10.94,1.55,-6.15}}, [4202]={{-9.57,8.57,-7.07,11.47},{-5.63,-10.74,-2.43,-6.05},{-3.43,-2.3,-0.53,-0.01},{-1.45,-10.94,1.55,-6.15},{2.73,-10.37,5.13,-5.98}}, [4301]={{-12.46,-6.89,-9.86,-4.8},{8.37,-7.75,11.36,-4.75}}, [4302]={{-29.6,-76.28,-26.31,-72.49}}, [4306]={{-2.52,-1.22,-0.92,-0.22},{-0.82,1.08,0.78,2.08},{0.88,-1.22,2.48,-0.22}}, [4504]={{-3.36,-2.52,3.24,1.27},{-3.05,-5.34,3.94,-0.35}}, [4506]={{-3.01,-18.85,2.88,-16.85}}, [4507]={{-13.88,10.59,-10.88,13.09}}, [5101]={{-3.68,-24.81,-2.08,-23.11},{0.01,-38.75,9.7,-28.86}}, [5301]={{-1.4,-0.44,1.2,0.56}}, [5500]={{3.85,5.14,5.15,6.54}}, [5800]={{-8.09,4.14,-6.29,5.94},{9.36,-0.93,10.86,0.07}}, [5801]={{-6.04,-1.97,-1.85,1.63},{1.08,0.73,2.88,2.83}}, [6000]={{-7.19,-7.36,-4.99,-4.96},{-3.66,-9.36,-1.46,-6.96},{0.44,-0.29,2.64,2.1},{3.66,-3.52,6.25,-0.73}}, [6001]={{-3.36,-0.15,-0.86,2.25}}, [6101]={{-1.31,-10.79,1.29,-8.79}}, [6401]={{2.27,-4.19,4.97,-2.89}}, [6404]={{2,-7.08,4,-4.99}}, [6500]={{-1.68,-5.57,-0.28,-4.17}}, [7101]={{-22.42,-20.48,-19.52,-17.38},{-1.07,-13.27,1.02,-11.27},{2.23,-13.57,4.82,-11.37}}, [7105]={{5.39,-33.54,11.48,-25.65}}, [7301]={{15.23,-10.26,17.42,-7.96}}, [7303]={{-2.75,-32.76,-0.05,-31.76},{0.5,11.5,2.5,14}}, [7307]={{-3.87,-2.27,-2.37,-0.47},{-0.5,-6.09,0.5,-5.09}}, [7402]={{-49.49,-73.48,-46.6,-70.48},{-49.44,-49.39,-46.65,-46.49},{-49.3,-1.08,-46.4,1.52},{-1.87,-73.54,2.03,-70.14},{-1.68,-97.23,1.71,-94.33},{-1.53,-49.34,1.56,-46.25},{-1.26,-26.39,1.33,-22.89},{-0.63,0.13,0.57,1.53},{22.38,-97.41,25.58,-94.11},{22.63,-1.25,25.43,1.35},{46.4,-73.26,49.6,-70.06}}, [7403]={{-1.13,-1.91,0.97,-0.01}}, [7701]={{-1.01,3.87,0.79,5.97}}, [7703]={{-15.32,3.25,-13.42,5.44},{-12.53,0.75,-10.63,2.95},{-9.85,-1.28,-7.95,0.92}}, [7706]={{-6.22,-8.51,-3.62,-6.51},{-2.12,-17.75,0.08,-14.75},{2.99,0.64,4.99,3.73}}, [7709]={{10.75,-7.77,13.34,-5.17}}, [7808]={{-10.03,-19.79,-6.13,-17.29}}, [7900]={{-4.24,5.4,-2.65,6.7}}, [7901]={{-11.61,-14.54,-10.11,-13.24}}, [7902]={{9.24,-16.35,10.93,-15.05},{13.42,8.63,15.12,9.93},{17.83,-16.22,19.53,-14.92}}, [8201]={{-12.03,11.66,-10.64,13.26},{-11.46,0.26,-10.46,1.26},{4.36,7.2,5.36,8.2}}, [8208]={{3.17,3.43,5.27,6.72}}, [8400]={{-0.69,8.22,0.61,9.32}}, [8703]={{2.6,8.39,3.8,9.49}}, [9003]={{-2.08,-12.37,1.92,-8.48}}, [9007]={{-1.06,-8.04,0.93,-5.74}}, [16000]={{-2.5,-3.51,-1,-1.72}}, [16100]={{-2.4,-4.04,-1.2,-2.64}}, [20001]={{7.09,-8.82,8.89,-6.82}}, [20002]={{-96.96,-39.88,-95.26,-38.38},{-75.35,-71.88,-73.65,-69.98}}, [20003]={{2.92,-44.43,4.42,-42.93}}, [20004]={{34.18,23.09,35.88,24.59}}, [20010]={{20.58,-19.35,22.58,-17.55}}, [20011]={{-2.41,-3.62,-0.61,-1.82}}, [20012]={{-3.83,31.58,-2.03,33.38}}, [20015]={{-26.12,9.96,-24.62,11.36},{-26.07,8.12,-24.57,9.52}}, [20016]={{32.84,-35.26,34.44,-33.86}}, [20023]={{54.61,-35.93,56.31,-34.24}}, [20024]={{14.39,-4.24,16.29,-2.45}}, [20027]={{-94.39,-8.24,-92.59,-6.44}}, [20039]={{28.18,4.18,29.98,6.28}}, [20061]={{11.93,-34.63,13.83,-32.73}}, [20063]={{-25.69,6.55,-23.99,7.95},{41.14,60.09,42.94,61.89}}, [50101]={{-2.33,-1.9,-1.33,-0.9},{-0.4,-1.88,0.6,-0.98},{2.07,-2.05,3.67,-0.55},{3.12,4.99,4.12,5.99},{3.34,-3.94,5.74,-2.04}}, [50201]={{-2.33,-1.9,-1.33,-0.9},{-0.4,-1.88,0.6,-0.98},{2.07,-2.05,3.67,-0.55},{3.12,4.99,4.12,5.99},{3.34,-3.94,5.74,-2.04}}, [50301]={{-2.33,-1.9,-1.33,-0.9},{-0.4,-1.88,0.6,-0.98},{2.07,-2.05,3.67,-0.55},{3.12,4.99,4.12,5.99},{3.34,-3.94,5.74,-2.04}}, [50401]={{-2.33,-1.9,-1.33,-0.9},{-0.4,-1.88,0.6,-0.98},{2.07,-2.05,3.67,-0.55},{3.12,4.99,4.12,5.99},{3.34,-3.94,5.74,-2.04}}}
-- Who sells what: people whose words open a shop, an inn, a church or the bank (from the game's
-- scripts, <SHOP=..>, <INN>, <CHURCH>, <BANK>), at the spots they stand on (map id -> {x, z, what}).
SERVICE_SPOTS = {[100]={{-11.13,4.95,"armour shop"}}, [104]={{-3.63,-1.35,"weapon shop"}}, [105]={{-1.62,-0.87,"armour shop"},{-1.86,0.38,"armour shop"}}, [107]={{0.99,3.03,"armour shop"},{1.02,3.61,"armour shop"},{1.67,4.49,"armour shop"}}, [108]={{1.02,-0.16,"item shop"}}, [109]={{0.17,-3.54,"church services"}}, [200]={{11.7,20.72,"armour shop"},{7.98,16.99,"weapon shop"},{1.9,10.4,"item shop"}}, [211]={{-3.08,-1.19,"inn"}}, [216]={{0,-2.15,"church services"}}, [219]={{4.35,3.68,"church services"}}, [406]={{1.73,-17.36,"church services"}}, [1102]={{-1.66,-1.81,"inn"}}, [1103]={{1.46,0.78,"weapon shop"}}, [1105]={{-1.04,-1.63,"inn"}}, [1106]={{0,-4.6,"church services"},{0,-3.47,"church services"}}, [1200]={{-10.39,-7.38,"shop"}}, [1202]={{0,-1.36,"church services"}}, [1203]={{2.06,4.19,"shop"},{-3.7,-0.02,"inn"}}, [1300]={{16.38,-7.96,"item shop"}}, [1301]={{5.95,4.34,"inn"}}, [1306]={{1.91,2.04,"armour shop"},{-1.89,2.04,"weapon shop"}}, [1307]={{0,-3.3,"church services"}}, [1500]={{11.35,16.33,"item shop"}}, [1501]={{1.54,5.47,"inn"},{-1.95,-3.57,"inn"},{-1.79,-0.94,"inn"},{-1.5,1.45,"inn"},{1.65,0.71,"inn"},{-0.4,1.84,"inn"}}, [1503]={{-1.14,-2.72,"item shop"}}, [1504]={{-0.26,-2.56,"weapon and armour shop"}}, [1506]={{0.04,-2.32,"church services"}}, [1800]={{-11.08,-9.93,"weapon and armour shop"},{-4.79,-13.48,"church services"},{11.5,21.31,"item shop"},{10.4,21.31,"item shop"}}, [1806]={{1.88,4.12,"inn"}}, [1808]={{-0.02,-1.4,"shop"}}, [1900]={{26.95,17.3,"item shop"},{-8.03,1.9,"weapon shop"},{-15.8,16.19,"armour shop"}}, [1902]={{3.09,-2.98,"armour shop"}}, [1903]={{0,-5.35,"church services"}}, [2001]={{7.82,0.43,"weapon shop"},{-8.85,-0.08,"armour shop"}}, [2002]={{4.17,3.66,"inn"}}, [2005]={{-0.09,-4.34,"church services"},{-3.65,0.3,"item shop"}}, [2100]={{3.93,26.9,"shop"}}, [2104]={{0.01,-27.78,"church services"}}, [2202]={{-0.62,3.53,"armour shop"},{-1.44,-4.28,"weapon shop"}}, [2203]={{0.69,-2.73,"item shop"}}, [2205]={{0,-4,"church services"}}, [2305]={{-0.05,-3.7,"item shop"}}, [2306]={{-2.67,-2.16,"weapon shop"}}, [2307]={{-1.76,-1.76,"armour shop"}}, [2309]={{0.03,-1.22,"church services"}}, [4106]={{0.07,-19.33,"church services"}}, [4201]={{-12.33,-0.57,"church services"}}, [4202]={{-2.98,-1.09,"inn"},{-0.56,17.85,"shop"},{1.91,7.41,"shop"}}, [4506]={{0,-19.5,"church services"}}, [5700]={{-6.21,7.06,"church services"},{-9.93,2.15,"item shop"}}, [5800]={{6.91,-2.16,"shop"}}, [5801]={{-3.87,-0.56,"shop"},{3.03,-1.72,"church services"},{0.19,1.66,"inn"}}, [15800]={{5.81,-4.7,"item shop"}}, [50101]={{5.63,5.4,"bank"}}, [50201]={{5.63,5.4,"bank"}}, [50301]={{5.63,5.4,"bank"}}, [50401]={{5.63,5.4,"bank"}}}
function zone_from_table(o)
	local list = TALK_ZONES[u16(MAPID)]
	if not list then return nil end
	local ox, oz = s32(o + 0x24) / 4096, s32(o + 0x2C) / 4096
	-- (the talk box by a shop or inn counter is the shopkeeper's or innkeeper's, not that of
	-- someone else near it: Glitzy, sitting in a booth in Porth Llaffan's inn, was given the
	-- innkeeper's box over the way and walked to the wrong side of the room)
	local spots = SERVICE_SPOTS[u16(MAPID)] or {}
	local serves = false
	for _, sp in ipairs(spots) do
		if (sp[1] - ox) ^ 2 + (sp[2] - oz) ^ 2 < 1.0 then serves = true end
	end
	local function owned(b)
		for _, sp in ipairs(spots) do
			local nx, nz = math.max(b[1], math.min(sp[1], b[3])), math.max(b[2], math.min(sp[2], b[4]))
			if (sp[1] - nx) ^ 2 + (sp[2] - nz) ^ 2 < 1.5 ^ 2 then return true end
		end
		return false
	end
	local best, bd = nil, 3.0 ^ 2
	for _, b in ipairs(list) do
		local nx, nz = math.max(b[1], math.min(ox, b[3])), math.max(b[2], math.min(oz, b[4]))
		local d = (ox - nx) ^ 2 + (oz - nz) ^ 2
		if d <= bd and (serves or d < 0.01 or not owned(b)) then best, bd = b, d end
	end
	if best then return best[1], best[2], best[3], best[4] end
	return nil
end
function counter_zone(n, o, y)
	if not o or not inram(o, 0x30) then return nil end
	local x0, z0, x1, z1 = zone_box(o)
	if not x0 then
		-- each person is two objects in the same spot; the box can be on the other one
		local ox, oz = s32(o + 0x24), s32(o + 0x2C)
		local cnt = u32(OBJ_COUNT)
		for i = 0, (cnt <= 64 and cnt or 0) - 1 do
			local q = u32(OBJ_TABLE + 4 * i)
			if q ~= o and inram(q, 0x30) and math.abs(s32(q + 0x24) - ox) < 64 and math.abs(s32(q + 0x2C) - oz) < 64 then
				x0, z0, x1, z1 = zone_box(q)
				if x0 then break end
			end
		end
	end
	if not x0 then x0, z0, x1, z1 = zone_from_table(o) end
	if not x0 then return nil end
	-- (a box round the person themselves is where they can be talked to from anywhere, such as
	-- the royal guard in Alltrades Abbey, not the far side of a counter: walk to them as usual)
	do
		local ox, oz = s32(o + 0x24) / 4096, s32(o + 0x2C) / 4096
		-- (well inside it only: Bloomingdale's armour stall keeper stands on the very edge of
		-- her box, which reaches out from her side of the stall; she sells from there)
		if ox >= math.min(x0, x1) + 0.3 and ox <= math.max(x0, x1) - 0.3 and oz >= math.min(z0, z1) + 0.3 and oz <= math.max(z0, z1) - 0.3 then return nil end
	end
	local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
	if not n then return { x = cx, z = cz } end
	local best, bd = nil, 1e9
	for i = 0, 6 do for j = 0, 6 do
		local x, z = x0 + (x1 - x0) * (0.15 + 0.7 * i / 6), z0 + (z1 - z0) * (0.15 + 0.7 * j / 6)
		local d = (x - cx) ^ 2 + (z - cz) ^ 2
		if d < bd and clear_at3(n, x, z, y, 0.3) then best, bd = { x = x, z = z }, d end
	end end
	return best or { x = cx, z = cz }
end
function counter_approach(n, x, z, y, o)
	if not n then return nil end
	local zb = counter_zone(n, o, y)
	-- (a talk zone behind someone, the way they do not face, is the wrong side: Pavo, at the
	-- end of the Quester's Rest counter, only says "......" from behind it; talk to him from
	-- the front, the way he faces)
	if zb then
		local ffx, ffz = person_facing(o, x, z)
		if ffx and ((zb.x - x) * ffx + (zb.z - z) * ffz) < -0.3 then
			zb = nil
			for t = 0.9, 1.5, 0.1 do
				local fx, fz = x + ffx * t, z + ffz * t
				if clear_at3(n, fx, fz, y, 0.3) then return { x = fx, z = fz } end
			end
		end
	end
	local function level(px, pz, h)
		for _, f in ipairs(floor_heights(n, px, pz)) do if math.abs(f - h) < 0.25 then return true end end
		return false
	end
	local function raised(px, pz, h)
		for _, f in ipairs(floor_heights(n, px, pz)) do if f > h + 0.3 and f < h + 1.3 then return true end end
		return false
	end
	local function depth(px, pz, dx, dz, h)
		local d = 0
		while d < 8 do
			local nx, nz = px + dx * (d + 0.5), pz + dz * (d + 0.5)
			if wall_between3(n, px + dx * d, pz + dz * d, nx, nz, h) or not level(nx, nz, h) then break end
			d = d + 0.5
		end
		return d
	end
	local best = nil
	for _, dv in ipairs({ { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 } }) do
		local dx, dz = dv[1], dv[2]
		local t0, t1 = nil, nil
		local t = 0.2
		while t <= 4.2 do
			local px, pz = x + dx * t, z + dz * t
			local r = raised(px, pz, y)
			if not t0 then
				if r then t0 = t elseif t > 2.2 then break end
			elseif not r then t1 = t break end
			t = t + 0.1
		end
		if t0 and t1 and t1 - t0 < 2.0 then
			local ax, az = x + dx * (t1 + 0.5), z + dz * (t1 + 0.5)
			if level(ax, az, y) and clear_at3(n, ax, az, y, 0.3)
				and depth(ax, az, dx, dz, y) > depth(x, z, -dx, -dz, y) then
				if not best or t1 < best.t then best = { x = ax, z = az, t = t1 } end
			end
		end
	end
	-- (a talk zone with no counter between it and the person is in their room behind the
	-- counter: the Upover innkeeper's zone lay among the beds behind him, and you stood at his
	-- back. Then the counter found straight out from them is the right side.)
	if zb then
		local across = false
		local dx, dz = zb.x - x, zb.z - z
		local L = math.sqrt(dx * dx + dz * dz)
		for k = 1, 12 do
			local t = k / 13
			if raised(x + dx * t, z + dz * t, y) or wall_between3(n, x, z, x + dx * t, z + dz * t, y + 0.3) then across = true break end
		end
		if across or not best or L < 0.8 then return zb end
	end
	if best then return best end
	-- (no counter found: the spot straight out the way they face, on their own floor; the
	-- Upover innkeeper, below the raised floor with the beds, was talked to from up there,
	-- at his back)
	local ffx, ffz = person_facing(o, x, z)
	if ffx then
		-- (a counter that is a wall, not a raised floor: go out past it to the first clear spot
		-- beyond; the person's own place is given a step above their floor)
		local first, blocked = nil, false
		for t = 0.5, 3.2, 0.1 do
			local fx, fz = x + ffx * t, z + ffz * t
			local okl = false
			for _, f in ipairs(floor_heights(n, fx, fz)) do if f <= y + 0.3 and f >= y - 1.6 then okl = true end end
			local c = okl and clear_at3(n, fx, fz, y, 0.3)
			if not c then
				-- (a counter is right in front of them; something further off, with clear floor
				-- between, is not one: Sterling in the Starflight Express' cab, with a pillar
				-- two steps off, was walked to from behind the pillar)
				-- (but a counter further off still is one when the floor between is theirs, not
				-- yours: Upover's weapon shop keeper stands two steps back from his counter)
				if t > 0.6 and t <= 1.7 then blocked = true
				elseif not blocked then
					if t <= 0.6 or (first and spot_reachable(n, first.x, first.z)) then break end
					blocked = true
				end
			elseif blocked then
				local gx, gz = x + ffx * (t + 0.3), z + ffz * (t + 0.3)
				if clear_at3(n, gx, gz, y, 0.3) then return { x = gx, z = gz } end
				return { x = fx, z = fz }
			elseif not first and t >= 0.9 then
				first = { x = fx, z = fz }
			end
		end
		if first and not blocked then return first end
	end
	return talk_across(n, x, z, y, o)
end
-- can you walk to that spot from where you are?
function spot_reachable(n, ax, az)
	local px, py, pz = player_pos()
	if not px or not reach_region then return false end
	local ok, R = pcall(reach_region, n, px, py, pz)
	if not ok or not R or not R.cells then return false end
	local C = REACH_CELL
	local si, sj = math.floor(ax / C + 0.5), math.floor(az / C + 0.5)
	for di = -1, 1 do for dj = -1, 1 do
		if R.cells[reach_key(si + di, sj + dj)] then return true end
	end end
	return false
end
-- Which way a person faces: their turn is 4.12 fixed point radians, 0x10 bytes after their place
-- (0 faces down the map, +z; a quarter turn faces +x). Shopkeepers face the side you talk to
-- them from. Snapped to the nearest of the map's four directions.
function person_facing(o, x, z)
	if not o or not inram(o, 0x80) then return nil end
	for _, po in ipairs({ 0x24, 0x64 }) do
		if math.abs(s32(o + po) / 4096 - x) < 0.05 and math.abs(s32(o + po + 8) / 4096 - z) < 0.05 then
			local a = u16(o + po + 0x10) / 4096
			local fx, fz = math.sin(a), math.cos(a)
			if math.abs(fx) >= math.abs(fz) then return (fx >= 0 and 1 or -1), 0 end
			return 0, (fz >= 0 and 1 or -1)
		end
	end
	return nil
end
-- Someone with other people right round them, so you cannot get up to them (Marion at her
-- table between her guests): the nearest free spot straight up, down, left or right of them, a
-- step or so away, that you can walk to; nil when there is room right next to them.
function hemmed_spot(n, x, z, y, o)
	local okc, chars = pcall(characters)
	if not okc or not chars then return nil end
	local function taken(ax, az)
		for _, c in ipairs(chars) do
			if c.obj ~= o and (c.x - ax) ^ 2 + (c.z - az) ^ 2 < 0.36 then return true end
		end
		return false
	end
	local function free(ax, az, room) return clear_at3(n, ax, az, y, room or 0.3) and not taken(ax, az) end
	-- room right beside them: walk up as usual
	for k = 0, 7 do
		local a = k * math.pi / 4
		if free(x + math.cos(a), z + math.sin(a)) then return nil end
	end
	local px, py, pz = player_pos()
	local ok, R = pcall(reach_region, n, px, py, pz)
	if not ok or not R or not R.cells then return nil end
	-- (a spot you can really stand on: inside a ring of table counts as close by, but is not)
	local C = REACH_CELL
	local function walkable(ax, az)
		return R.cells[reach_key(math.floor(ax / C + 0.5), math.floor(az / C + 0.5))] ~= nil
	end
	-- the way they face first, across whatever is in front of them: Marion faces across her
	-- table, and is talked to from its far side (from beside her you face a guest)
	local ffx, ffz = person_facing(o, x, z)
	if ffx then
		for t = 1.0, 3.0, 0.1 do
			local ax, az = x + ffx * t, z + ffz * t
			if free(ax, az, 0.22) and walkable(ax, az) then return { x = ax, z = az } end
		end
	end
	local best, bd = nil, 1e9
	for _, dv in ipairs({ { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 } }) do
		for t = 1.0, 2.0, 0.25 do
			local ax, az = x + dv[1] * t, z + dv[2] * t
			if free(ax, az) and walkable(ax, az) then
				local dd = (ax - px) ^ 2 + (az - pz) ^ 2 + t * 4
				if dd < bd then best, bd = { x = ax, z = az }, dd end
				break
			end
		end
	end
	return best
end
-- Someone you cannot walk up to, behind furniture the game lets you talk across (a counter with
-- no raised top in the map, as at the Angel Falls inn): the nearest spot you can walk to, straight
-- up, down, left or right of them, with only furniture between (not a wall).
function talk_across(n, x, z, y, o)
	local px, py, pz = player_pos()
	if not px or not reach_region then return nil end
	local ok, R = pcall(reach_region, n, px, py, pz)
	if not ok or not R or not R.cells then return nil end
	local C = REACH_CELL
	local function reachable(ax, az, r)
		local si, sj = math.floor(ax / C + 0.5), math.floor(az / C + 0.5)
		for di = -r, r do for dj = -r, r do
			if R.cells[reach_key(si + di, sj + dj)] then return true end
		end end
		return false
	end
	if reachable(x, z, 1) then return nil end          -- you can walk right up to them
	-- each wall is two triangles over the same line on the ground; furniture has at least one
	-- of them marked (kind 3), a building's wall has neither
	local function crossing(ax, az)
		local seen, groups = {}, {}
		for _, k in ipairs({ math.floor(x / NB) * 100000 + math.floor(z / NB), math.floor(ax / NB) * 100000 + math.floor(az / NB),
		                     math.floor((x + ax) / 2 / NB) * 100000 + math.floor((z + az) / 2 / NB) }) do
			for _, w in ipairs(n.wb[k] or {}) do
				if not seen[w] and seg_cross(x, z, ax, az, w[1], w[2], w[3], w[4]) and wall_in_band(w, y) then
					seen[w] = true
					local a1, a2 = string.format("%.1f,%.1f", w[1], w[2]), string.format("%.1f,%.1f", w[3], w[4])
					local key = a1 < a2 and (a1 .. "|" .. a2) or (a2 .. "|" .. a1)
					groups[key] = groups[key] or (w.k == 3)
				end
			end
		end
		local any = false
		for _, soft in pairs(groups) do
			if not soft then return false end
			any = true
		end
		return any
	end
	-- every spot you can walk to near them (any way round: some counters run on a slant) with only
	-- furniture between, or that lies the way they face (a shopkeeper faces the side you talk to
	-- them from, whatever the counter is marked as); the nearest wins, the way they face helping
	local ffx, ffz = person_facing(o, x, z)
	local best
	for k = 0, 23 do
		local ang = k * math.pi / 12
		local cx, cz = math.cos(ang), math.sin(ang)
		local facing_dot = ffx and (cx * ffx + cz * ffz) or 0
		local t = 0.8
		-- (out to 3: Upover's weapon shop keeper stands well back from his counter)
		while t <= 3.0 do
			local ax, az = x + cx * t, z + cz * t
			if clear_at3(n, ax, az, y, 0.3) and reachable(ax, az, 0) then
				if facing_dot > 0.5 or crossing(ax, az) then
					local score = t - 0.4 * facing_dot
					if not best or score < best.score then best = { x = ax, z = az, t = t, score = score } end
				end
				break
			end
			t = t + 0.1
		end
	end
	return best
end
-- The spot in front of a sign (or statue) that it can be read from, and the way to face.
-- Signs and other things to read: the boxes the game reads them from (good) and the boxes where
-- it says you are on the wrong side (bad), per map: { object number, x, z, {good boxes}, {bad boxes} }.
-- Made from the game's scenario files (each box picks one version of the words).
SIGN_ZONES = {
	[100] = { {4,-1.29,3.9,{{-0.82,5.46,-1.72,4.36}},{{-0.58,3.92,-2.18,2.72}}}, {137,-1.29,3.9,{},{{-0.58,3.92,-2.18,2.72}}}, {223,21.93,13.58,{{21.83,14.02,20.63,13.02}},{}} },
	[210] = { {19,-3.79,0,{{-2.98,1.55,-4.58,0.05}},{}} },
	[1100] = { {96,14.28,-18.4,{{15.91,-16.26,14.11,-18.15}},{}} },
	[1200] = { {17,17.61,-15.46,{{18.26,-14.66,17.16,-16.26}},{}} },
	[1300] = { {31,-6.87,10.68,{{-5.82,11.59,-7.92,9.39}},{}} },
	[1900] = { {3,25.55,15.8,{{26.47,14.85,24.47,13.75}},{}}, {8,-10.53,4.33,{{-8.29,6.19,-10.89,4.49}},{}}, {14,-18.9,17.44,{{-19.24,17.53,-20.44,15.83},{-17.7,19.1,-19.2,17.7}},{}} },
	[1906] = { {41,-2,-4.96,{{-1,-3.57,-2.9,-4.57}},{}}, {42,1.89,-4.96,{{2.95,-3.64,1.05,-4.64}},{}}, {43,-0.04,2.22,{{0.64,3.53,-0.66,0.53}},{}} },
	[2100] = { {100,20.85,-12.26,{{22.11,-8.36,19.81,-10.06},{22.85,-10.15,19.05,-11.74},{22.85,-11.74,19.05,-13.34}},{}}, {100,20.9,-10.57,{{22.11,-8.36,19.81,-10.06},{22.85,-10.15,19.05,-11.74},{22.85,-11.74,19.05,-13.34}},{}}, {108,3.05,19.93,{{4.04,22.37,2.05,20.28}},{{3.74,19.84,2.14,18.54}}} },
	[2200] = { {7,5.98,16.2,{{5.72,17.23,4.32,15.93}},{{7.12,16.28,5.72,14.98}}}, {8,-10.47,-4.2,{{-9.79,-1.87,-11.79,-3.87}},{}}, {32,-19.82,15.35,{{-18.35,17.01,-20.05,15.51}},{{-19.24,15.45,-20.94,13.95}}} },
	[2205] = { {28,6.2,-6.6,{{6.49,-5.28,4.79,-6.68}},{}} },
	[2309] = { {21,-5.16,-0.53,{{-4.61,0.36,-5.61,-0.64}},{}}, {22,5.16,-0.53,{{5.59,0.36,4.59,-0.64}},{}} },
	[4301] = { {200,-11.16,-6.24,{{-9.86,-4.8,-12.46,-6.89}},{}}, {201,9.86,-6.25,{{11.36,-4.75,8.37,-7.75}},{}} },
	[4302] = { {202,-27.96,-74.18,{{-26.31,-72.49,-29.6,-76.28}},{}} },
	[4306] = { {1,0,0.9,{{0.78,2.08,-0.82,1.08}},{}}, {2,1.6,-1.1,{{2.48,-0.22,0.88,-1.22}},{}}, {3,-1.6,-1.1,{{-0.92,-0.22,-2.52,-1.22}},{}} },
	[4505] = { {147,-19.16,11.32,{{-17.61,12.98,-19.51,10.98}},{}} },
	[5101] = { {102,-2.72,-23.05,{{-1.73,-21.33,-3.53,-22.93}},{{-2.08,-23.11,-3.68,-24.81}}} },
	[5500] = { {52,4.67,7.03,{{5.15,8.54,3.85,7.14}},{{5.15,6.54,3.85,5.14}}} },
	[5800] = { {205,10.11,0.67,{{10.66,1.47,9.16,0.47}},{{10.86,0.07,9.36,-0.93}}} },
	[6500] = { {1,-0.4,-4.25,{{0.74,-2.83,-0.66,-4.23}},{{-0.28,-4.17,-1.68,-5.57}}} },
	[7101] = { {202,0,-13.64,{{1.02,-11.27,-1.07,-13.27},{4.82,-11.37,2.23,-13.57}},{}}, {202,3.47,-13.67,{{1.02,-11.27,-1.07,-13.27},{4.82,-11.37,2.23,-13.57}},{}} },
	[7301] = { {103,16.35,-9.03,{{17.42,-7.96,15.23,-10.26}},{}} },
	[7402] = { {103,0,0,{{0.57,1.53,-0.63,0.13}},{}} },
	[7403] = { {106,0,-1.3,{{0.97,-0.01,-1.13,-1.91}},{}} },
	[7900] = { {44,-3.26,7.13,{{-1.95,8.99,-3.75,7.09}},{{-2.65,6.7,-4.24,5.4}}}, {45,6.09,-12.69,{{6.83,-11.18,5.33,-12.57}},{}}, {46,-0.18,-12.71,{{0.67,-10.81,-1.03,-12.61}},{}} },
	[7901] = { {47,12.29,6.45,{{13.12,8.2,11.32,6.7}},{}}, {48,29.82,-1.52,{{30.67,0.28,28.97,-1.32}},{}}, {50,-10.52,-13.19,{{-9.63,-11.32,-11.43,-12.82}},{{-10.11,-13.24,-11.61,-14.54}}} },
	[7902] = { {53,14.46,10.06,{{15.32,12.05,13.32,10.25}},{{15.12,9.93,13.42,8.63}}}, {54,18.71,1.25,{{19.86,3.42,17.86,1.62}},{}}, {55,24.46,-12.75,{{25.43,-10.49,23.43,-12.29}},{}}, {56,18.55,-14.99,{{18.54,-12.64,16.55,-14.44}},{{19.53,-14.92,17.83,-16.22}}}, {57,12.9,-22.2,{{14.23,-19.55,12.23,-21.35}},{}}, {58,10.34,-14.97,{{11.41,-12.62,9.41,-14.42}},{{10.93,-15.05,9.24,-16.35}}} },
	[8201] = { {100,4.61,7.31,{{5.36,8.2,4.36,7.2}},{}}, {101,-11.24,11.78,{{-10.64,13.26,-12.03,11.66}},{}}, {104,-10.96,-0.04,{{-10.46,1.26,-11.46,0.26}},{}} },
	[8400] = { {1,0.03,9.36,{{0.68,10.72,-0.62,9.62}},{{0.61,9.32,-0.69,8.22}}} },
	[8407] = { {25,-0.01,-4.38,{{0.94,-2.61,-0.96,-4.11}},{}} },
	[9003] = { {101,0,-10.58,{{1.92,-8.48,-2.08,-12.37}},{}} },
	[9007] = { {106,0.1,-6.92,{{0.93,-5.74,-1.06,-8.04}},{}} },
	[20001] = { {201,8.02,-6.49,{{8.86,-4.22,7.06,-6.22}},{{8.89,-6.82,7.09,-8.82}}} },
	[20002] = { {1,-74.47,-69.82,{{-73.55,-67.58,-75.25,-69.48}},{{-73.65,-69.98,-75.35,-71.88}}}, {2,-95.89,-38.33,{{-95.04,-36.33,-96.74,-37.93}},{{-95.26,-38.38,-96.96,-39.88}}} },
	[20003] = { {5,3.67,-42.78,{{4.42,-40.93,2.92,-42.43},{4.42,-42.93,2.92,-44.43}},{}} },
	[20004] = { {18,35.06,24.75,{{35.91,26.91,34.11,25.01}},{{35.88,24.59,34.18,23.09}}} },
	[20010] = { {6,21.58,-17.31,{{22.37,-15.44,20.67,-17.14}},{{22.58,-17.55,20.58,-19.35}}} },
	[20011] = { {7,-1.51,-1.52,{{-0.61,0.67,-2.41,-1.12}},{{-0.61,-1.82,-2.41,-3.62}}} },
	[20012] = { {8,-2.93,33.58,{{-2.03,35.77,-3.83,33.98}},{{-2.03,33.38,-3.83,31.58}}} },
	[20015] = { {9,-25.28,9.58,{{-24.57,9.52,-26.07,8.12}},{}}, {102,-25.28,9.58,{{-24.62,11.36,-26.12,9.96}},{}} },
	[20016] = { {10,33.58,-33.56,{{34.46,-31.61,32.56,-33.31}},{{34.44,-33.86,32.84,-35.26}}} },
	[20020] = { {11,49.3,2.08,{{50.34,3.75,48.14,1.75}},{}} },
	[20023] = { {12,55.5,-33.99,{{56.35,-31.94,54.65,-33.64}},{{56.31,-34.24,54.61,-35.93}}} },
	[20024] = { {13,15.32,-2.25,{{16.26,-0.35,14.37,-2.15}},{{16.29,-2.45,14.39,-4.24}}} },
	[20027] = { {14,-93.52,-6.24,{{-92.72,-4.05,-94.52,-5.85}},{{-92.59,-6.44,-94.39,-8.24}}} },
	[20039] = { {16,29.08,6.63,{{29.98,9.07,28.18,6.98}},{{29.98,6.28,28.18,4.18}}} },
	[20061] = { {15,12.88,-32.58,{{13.83,-30.23,11.93,-32.13},{13.83,-32.73,11.93,-34.63}},{}} },
	[20063] = { {3,42.05,61.99,{{42.95,64.18,41.15,62.38}},{{42.94,61.89,41.14,60.09}}}, {4,-24.79,8.01,{{-23.89,9.91,-25.69,8.11}},{{-23.99,7.95,-25.69,6.55}}} },
}
-- this sign's entry in SIGN_ZONES: by its object number (its spot can move with the story),
-- else whatever stands right there (two objects can share a spot, one of them never readable)
function sign_entry(it)
	local list = SIGN_ZONES and SIGN_ZONES[u16(MAPID)]
	if not list or not it.obj or not inram(it.obj, 0x30) then return nil end
	local r = u32(it.obj + 0x0C)
	local id = inram(r, 1) and u8(r) or -1
	local best, bd = nil, 2.5 ^ 2
	for _, e in ipairs(list) do
		local d = (e[2] - it.x) ^ 2 + (e[3] - it.z) ^ 2
		if e[1] == id and d < bd then best, bd = e, d end
	end
	if not best or #best[4] == 0 then
		for _, e in ipairs(list) do
			local d = (e[2] - it.x) ^ 2 + (e[3] - it.z) ^ 2
			if d < 0.3 ^ 2 and #e[4] > 0 then return e end
		end
	end
	return best
end
function sign_in_box(b, x, z, m)
	m = m or 0
	return x >= math.min(b[1], b[3]) - m and x <= math.max(b[1], b[3]) + m and z >= math.min(b[2], b[4]) - m and z <= math.max(b[2], b[4]) + m
end
function in_sign_box(list, x, z, m)
	for _, b in ipairs(list or {}) do if sign_in_box(b, x, z, m) then return true end end
	return false
end
-- The game reads a sign only from the box it marks for that (anywhere else it says you are
-- standing on the wrong side of it): pick a clear spot well inside that box, about a step from
-- the sign. Without the game's box, signs are set up to be read facing the camera: stand on the
-- camera's side of it (below it on screen) and face up, unless that is where the game says the
-- wrong side is.
function sign_front(n, it)
	if not it.thing or it.item then return nil end
	local e = sign_entry(it)
	local ppx, ppy, ppz = player_pos()
	local h0 = it.fy or ppy or 0
	if e and #e[4] > 0 then
		for pass = 1, 2 do
			local best = nil
			for _, b in ipairs(e[4]) do
				local x0, x1 = math.min(b[1], b[3]), math.max(b[1], b[3])
				local z0, z1 = math.min(b[2], b[4]), math.max(b[2], b[4])
				local ax0, ax1, az0, az1 = x0 + 0.15, x1 - 0.15, z0 + 0.15, z1 - 0.15
				if ax0 > ax1 then ax0, ax1 = (x0 + x1) / 2, (x0 + x1) / 2 end
				if az0 > az1 then az0, az1 = (z0 + z1) / 2, (z0 + z1) / 2 end
				local nx, nz = math.floor((ax1 - ax0) / 0.2 + 0.5), math.floor((az1 - az0) / 0.2 + 0.5)
				-- (straight out from the sign toward the middle of the box is best)
				local cx, cz = (x0 + x1) / 2 - it.x, (z0 + z1) / 2 - it.z
				local cl = math.sqrt(cx * cx + cz * cz)
				if cl > 0.01 then cx, cz = cx / cl, cz / cl else cx, cz = 0, 0 end
				for i = 0, nx do
					for j = 0, nz do
						local x = nx > 0 and (ax0 + (ax1 - ax0) * i / nx) or ax0
						local z = nz > 0 and (az0 + (az1 - az0) * j / nz) or az0
						local dd = math.sqrt((x - it.x) ^ 2 + (z - it.z) ^ 2)
						if dd >= 0.45 then
							local h = n and floor_near(n, x, z, h0, 1.5)
							local ok = not n or (h and clear_at3(n, x, z, h, 0.25) and (pass == 2 or not wall_between3(n, x, z, it.x, it.z, h)))
							if ok then
								local edge = math.min(x - x0, x1 - x, z - z0, z1 - z)
								local lat = math.abs((x - it.x) * cz - (z - it.z) * cx)
								local score = math.abs(dd - 0.9) - math.min(edge, 0.3) * 0.5 + 0.6 * lat
								if ppx then score = score + 0.03 * math.sqrt((x - ppx) ^ 2 + (z - ppz) ^ 2) end
								if not best or score < best.score then best = { x = x, z = z, score = score, box = b, zoned = true } end
							end
						end
					end
				end
			end
			if best then return best end
		end
		local b = e[4][1]
		return { x = (b[1] + b[3]) / 2, z = (b[2] + b[4]) / 2, box = b, zoned = true }
	end
	if not it.rot then return nil end
	local bad = e and e[5]
	local ux, uz = screen_axes_g()
	for _, sg in ipairs({ 1, -1 }) do
		local fx, fz = -ux * sg, -uz * sg
		for _, d in ipairs({ 1.1, 1.4, 0.8, 1.8 }) do
			local x, z = it.x + fx * d, it.z + fz * d
			if (not n or clear_at3(n, x, z, ppy or 0, 0.3)) and not in_sign_box(bad, x, z, 0.2) then return { x = x, z = z } end
		end
		if not bad or #bad == 0 then break end
	end
	return nil
end
local function start_walk()
	local it = sel_item
	if not it then say("Pick something on the list first.") return end
	if it.player and it.elsewhere then say(it.label .. ". Go there first; then they are in this list to walk to.", true) return end
	if it.vehicle and it.elsewhere then
		if SHIP and SHIP.zoomed then
			say("The ship is not on this map. When you use Zoom or a chimaera wing it follows you, to the dock nearest where you arrive: go out into the fields by the town you came to, and it is in this list.", true)
		else
			say("The ship is not here. It is docked " .. ship_where() .. ", by the coast where you went ashore. Go back there and it is in this list.", true)
		end
		return
	end
	if it.via_exit then it = it.via_exit end
	if it.sea and it.no_sail then say((it.name or it.label) .. ": " .. it.no_sail .. ".", true) return end
	local px, _, pz = player_pos()
	if not px then say("Cannot walk right now.") return end
	if reach_mark and it.code == here_code() then reach_mark({ it }) end
	-- a ladder, or something at another height that only a ladder leads to: walk onto the ladder,
	-- climb it, then go on
	-- (not one the mod has a note about how to reach, out of reach from here: the Realm of the
	-- Mighty's walled garden chest sent you off towards its long vine, which you cannot reach either)
	-- (unless a run of ladders does lead there from where you are: that chest, from the top of
	-- the long vine)
	if not (it.unreachable and item_note(it)) or ladder_route_known(it) then
		local okl, lw = pcall(ladder_walk, it)
		if okl and lw then if BEACON then BEACON = nil end return end
		if not okl then log_line("ladder_walk: " .. tostring(lw)) end
	end
	-- the Realm of the Mighty's walled garden: the doors and things down at the front are through
	-- the room off the garden and out by its door, the shortcut (it opens from inside)
	if not LADDER_CHAIN and x04_garden_via(it) then
		do
			local okn, l = pcall(build_nearby)
			local way = nil
			if okn and l then
				for _, d in ipairs(l) do if d.kind == 0 and d.id == 4412 then way = d end end
			end
			if way then
				local target = it
				sel_item = way
				LADDER_CHAIN = true
				start_walk()
				LADDER_CHAIN = nil
				sel_item = target
				if walk then
					walk.through = { id = 4412, label = "room off the walled garden", x = way.x, z = way.z }
					walk.through_item = target
					say("The way to " .. target.label .. " is through the room off the walled garden: in, out by its door at the far end, and on.", false)
				end
				return
			end
		end
	end
	-- out of reach by the map of walls, but at your own height and not far: the map can be wrong
	-- (the Bad Cave's floor 1: walls round the foot of the kidnappers' ladder that you walk
	-- straight through on the way to the hole), so head straight for it, feeling the way
	local straight = nil
	if it.sea or it.vehicle then it.unreachable = nil end
	if it.unreachable then
		local _, py0 = player_pos()
		local ty = it.y0 or it.fy or gimmick_y_at(it.x, it.z)
		local far = math.sqrt((it.x - px) ^ 2 + (it.z - pz) ^ 2)
		-- (within a step up or down, as the lists count "lower down" and "higher up")
		-- (the stairs of light up to the dark sphere, after Corvus at the top of the palace: not in
		-- the map, a straight walk north up them)
		local light = ((here_map_code() or ""):sub(1, 6) == "X04M03" and (it.boss or (it.label or ""):find("Corvus", 1, true))) or it.straight_in
		-- (from the door to Disc 3 or Disc 4 at the side: first to the foot of the stairs, in the
		-- middle; heading straight for the sphere from there walked back into the door to Disc 3)
		if light and not it.straight_in and (math.abs(px) > 1.5 or pz > -48.5) and not LADDER_CHAIN then
			local foot = { label = "the foot of the stairs of light", x = 0.0, z = -50.0, fy = 79.8, item = true }
			sel_item = foot
			LADDER_CHAIN = true
			start_walk()
			LADDER_CHAIN = nil
			sel_item = it
			if walk then walk.then_item = it say("Walking to the foot of the stairs of light, then up them to " .. it.label .. ".", false) end
			return
		end
		if light then straight = true
		elseif py0 and ty and math.abs(ty - py0) < 1.0 and far < 40 and not it.locked and not locked_door_by(it) and not item_note(it) and not (it.label or ""):find("does not reach", 1, true) then straight = true
		else say(unreachable_msg(it), true) return end
	end
	if BEACON then BEACON = nil end      -- an auto walk takes over from the beacon
	-- a door the story keeps locked for now: no use walking into it (one with a keyhole: you
	-- may have the key, so go)
	if it.locked and not it.lock_key and it.inside_lock then say(it.label:gsub("^%l", string.upper) .. ". It opens from its other side: find the way round to there.", true) return end
	if it.locked and not it.lock_key then say(it.label:gsub("^%l", string.upper) .. ". It will not open yet.", true) return end
	-- things bumped into on earlier walks (often a person who has since moved) are forgotten
	local nv0 = nav_for()
	if nv0 then nv0.bb = {} end
	walk = { x = it.x, z = it.z, tx0 = it.x, tz0 = it.z, gy = it.y0 and (it.y0 + 1) or it.fy or nil, label = it.label, obj = it.obj, posoff = it.posoff or 0x24, start = frame, code = here_code(), sx = px, sz = pz,
	         best = 1e9, progress = frame, side = 1, side_until = 0, tries = 0, push = 0, exit = (it.kind == 0) or nil, place = place_key(),
	         person = (it.obj and not it.thing and not it.item and not it.monster) or nil,
	         monster = it.monster or nil, boss = it.boss or nil, origin_map = u16(MAPID),
	         doorlike = (it.kind == 1 and not it.nx) or nil, item = it }
	walk_resume = nil
	if it.sea then
		-- (sailing: to the coast you can land on by the place, round the land and clear of the
		-- other coasts you can land on)
		local lp = sea_landing(it.x, it.z)
		if lp then
			-- (sail to just off that bit of coast, on the water side, then straight into it until
			-- the game asks "Disembark?")
			local w = lp[4]
			local ex, ez = w[3] - w[1], w[4] - w[2]
			local el = math.sqrt(ex * ex + ez * ez)
			local nx, nz = 0, 0
			if el > 0.01 then nx, nz = -ez / el, ex / el end
			local c1x, c1z, c2x, c2z = lp[1] + nx * 1.5, lp[2] + nz * 1.5, lp[1] - nx * 1.5, lp[2] - nz * 1.5
			-- (the water side: a line from the ship to it crosses the coast an even number of times)
			local function water(x, z) return sea_crossings(px, pz, x, z) % 2 == 0 end
			local d1, d2 = (c1x - px) ^ 2 + (c1z - pz) ^ 2, (c2x - px) ^ 2 + (c2z - pz) ^ 2
			if (water(c1x, c1z) and not water(c2x, c2z)) or (water(c1x, c1z) == water(c2x, c2z) and d1 <= d2) then
				walk.x, walk.z = c1x, c1z
			else
				walk.x, walk.z = c2x, c2z
			end
			walk.sea_shore = { lp[1], lp[2] }
		end
		SEA_LAND_TARGET = lp and lp[3] or nil
		walk.sea = true
		walk.things = sea_avoid(px, pz)
	end
	if it.vehicle then
		-- (the ship is out in the water: walk to where you stepped off it, and face it)
		walk.x, walk.z = it.wx, it.wz
		walk.face = { it.x, it.z }
		-- (then on up against its side, where the game offers to board with A)
		walk.face_push = 45
		walk.face_msg = function()
			local sx, sz = it.x, it.z
			return "At the ship, " .. directions_to(sx, sz) .. ". Press A to go aboard."
		end
	end
	if it.hole then
		walk.nopath, walk.max_flips = true, 1
		walk.try_note = "Dropping through the hole. "
	end
	if straight then
		walk.nopath, walk.max_flips = true, 1
		walk.try_note = "The map shows no way there from here, so heading straight for it. "
	end
	if it.nx then
		-- a door: its thin side faces the way in. Start from the side you are on.
		-- (a door in front of its exit box is always entered from the door's own side)
		local sgn = ((px - it.x) * it.nx + (pz - it.z) * it.nz) >= 0 and 1 or -1
		if it.facing then sgn = 1 end
		-- stairs and the like can only be walked into from one end: if a wall or railing closes
		-- off your side of it and not the other, go round to the other
		local nvw = nav_ready()
		if nvw and not it.facing and it.kind == 0 then
			local _, py0 = player_pos()
			-- (at the exit's own height, not yours: from the rise over Batsureg's cave mouth the
			-- low walls either side of the way in were below you and did not count)
			local hy = it.y0 and (it.y0 + 0.5) or py0 or 0
			local function shut_at(fx, fz, ex, ez)
				local h = floor_near and floor_near(nvw, fx, fz, hy, 1.5) or hy
				return wall_between3(nvw, fx, fz, ex, ez, h)
			end
			local function shut(sg)
				return shut_at(it.x + it.nx * sg * 1.8, it.z + it.nz * sg * 1.8, it.x + it.nx * sg * 0.3, it.z + it.nz * sg * 0.3)
			end
			-- (only to a side with floor to stand on: past an exit at the edge of a field there
			-- is nothing, and no walls either)
			local function floor_there(sg)
				return #floor_heights(nvw, it.x + it.nx * sg * 1.8, it.z + it.nz * sg * 1.8) > 0
			end
			if shut(sgn) and not shut(-sgn) and floor_there(-sgn) then sgn = -sgn
			elseif shut(sgn) and shut(-sgn) and it.x0 and it.x1 and it.z0 and it.z1 then
				-- shut on both long sides: a way in along it, from one end (Batsureg's cave mouth,
				-- a sunken way between low walls, open to the east)
				local tx, tz = -it.nz, it.nx
				local hl = math.abs(tx) > math.abs(tz) and (it.x1 - it.x0) / 2 or (it.z1 - it.z0) / 2
				local best
				for _, sg in ipairs({ 1, -1 }) do
					local bx, bz = it.x + tx * sg * hl, it.z + tz * sg * hl
					local fx, fz = bx + tx * sg * 1.8, bz + tz * sg * 1.8
					local ix, iz = bx - tx * sg * 0.5, bz - tz * sg * 0.5
					if #floor_heights(nvw, fx, fz) > 0 and not shut_at(fx, fz, ix, iz) then
						local d = (fx - px) ^ 2 + (fz - pz) ^ 2
						-- (and on in along it to the far end: standing just inside its end, in
						-- the cave mouth's sunken way, did not take you through)
						if not best or d < best.d then best = { d = d, bx = bx, bz = bz, nx = tx * sg, nz = tz * sg, wx = it.x - tx * sg * (hl - 0.5), wz = it.z - tz * sg * (hl - 0.5) } end
					end
				end
				if best then END_DOOR = best end
			end
		end
		walk.door = { x = it.x, z = it.z, nx = it.nx * sgn, nz = it.nz * sgn, flipped = it.facing or false, wx = it.wx, wz = it.wz }
		if END_DOOR then
			walk.door.x, walk.door.z, walk.door.nx, walk.door.nz, walk.door.flipped = END_DOOR.bx, END_DOOR.bz, END_DOOR.nx, END_DOOR.nz, true
			walk.door.wx, walk.door.wz = END_DOOR.wx, END_DOOR.wz
			END_DOOR = nil
		end
		local out = it.facing and 1.4 or 1.8
		walk.x, walk.z = walk.door.x + walk.door.nx * out, walk.door.z + walk.door.nz * out
		walk.stage = "front"
	end
	-- a well: there is no walking into it, A at its rim climbs down. Stand beside it, facing it.
	if it.kind == 1 and it.label and it.label:lower():match("^well") then
		local n = nav_ready()
		local _, py = player_pos()
		local best, bd = nil, 1e9
		for k = 0, 7 do
			local a = k * math.pi / 4
			local x, z = it.x + math.cos(a) * 1.25, it.z + math.sin(a) * 1.25
			local h = n and floor_near(n, x, z, it.fy or py or 0, 1.0)
			if h and clear_at3(n, x, z, h, 0.25) then
				local dd = math.sqrt((x - px) ^ 2 + (z - pz) ^ 2)
				if wall_between3(n, px, pz, x, z, h) then dd = dd + 3 end
				if dd < bd then best, bd = { x = x, z = z }, dd end
			end
		end
		if best then
			walk.door, walk.stage, walk.doorlike, walk.exit = nil, nil, nil, nil
			walk.x, walk.z, walk.face, walk.square = best.x, best.z, { it.x, it.z }, true
			walk.face_msg = "At the well. Press A to climb down."
			say((walk.try_note or "") .. "Walking to the well. Press any button to stop.", true)
			return
		end
	end
	-- something worked from a spot the game marks (the Starflight Express's control panel: A
	-- does nothing from a step further back): stand in that spot, nearest the thing, and face it
	-- (not a sign: its marked spot is only where the game notices you, and from the back of it
	-- you are "standing on the wrong side": the Bad Cave's sign by the bridge, marked on its cave
	-- side. Signs are read from the camera's side, below.)
	local se = it.thing and not it.item and sign_entry(it)
	local is_sign = (se and #se[4] > 0) or (it.label and it.label:find("^sign") and it.rot and sign_front(nav_ready(), it))
	if it.obj and it.thing and not it.monster and not is_sign then
		local ok, x0, z0, x1, z1 = pcall(zone_from_table, it.obj)
		if ok and x0 then
			local lo_x, hi_x = math.min(x0, x1) + 0.25, math.max(x0, x1) - 0.25
			local lo_z, hi_z = math.min(z0, z1) + 0.25, math.max(z0, z1) - 0.25
			if lo_x > hi_x then lo_x, hi_x = (x0 + x1) / 2, (x0 + x1) / 2 end
			if lo_z > hi_z then lo_z, hi_z = (z0 + z1) / 2, (z0 + z1) / 2 end
			local sx, sz = math.max(lo_x, math.min(it.x, hi_x)), math.max(lo_z, math.min(it.z, hi_z))
			-- (the spot nearest the thing can be under the thing itself: stop where the floor
			-- lets you, if that is still in the marked spot)
			local nz0 = nav_ready()
			if nz0 then
				local px1, py1, pz1 = player_pos()
				local okp, path = pcall(plan_path, nz0, px1, py1, pz1, sx, sz, nil, 0.45, true, 4000, {})
				local last = okp and path and path[#path]
				if last and last[1] >= math.min(x0, x1) and last[1] <= math.max(x0, x1) and last[2] >= math.min(z0, z1) and last[2] <= math.max(z0, z1) then
					sx, sz = last[1], last[2]
				end
			end
			walk.x, walk.z, walk.obj, walk.face = sx, sz, nil, { it.x, it.z }
			local lb = it.label:gsub("%.+$", "")
			walk.face_msg = "In front of " .. lb .. ". Press A."
			say((walk.try_note or "") .. "Walking to the front of " .. lb .. ". Press any button to stop.", true)
			return
		end
	end
	-- a sign: go to the side it can be read from and face it
	if it.thing and not it.item and (it.rot or is_sign) then
		local fr = sign_front(nav_ready(), it)
		if fr then
			walk.x, walk.z, walk.obj, walk.face = fr.x, fr.z, nil, { it.x, it.z }
			walk.front_side = { it.x, it.z, fr.x - it.x, fr.z - it.z }
			-- (the game's own box to read it from: arrive inside it, and face the sign straight on,
			-- slanted if it stands at a slant)
			walk.sign_box, walk.face8 = fr.box, fr.zoned
			-- (settle and turn square to it, as at a chest: arriving on the move, the turn to face it
			-- was lost and you stood with your back to it)
			walk.square = true
			local lb = it.label:gsub("%.+$", "")
			walk.face_msg = "In front of " .. lb .. ". Press A to read it."
			say((walk.try_note or "") .. "Walking to the front of " .. lb .. ". Press any button to stop.", true)
			return
		end
	end
	-- a chest, pot or barrel: stand square in front of it, a step away, and face it, so A opens
	-- it (walking at it ended on a slant beside it, or, where the game lets you, on top of it)
	if it.stand then
		-- (the game's own spot to open it from, facing it)
		walk.x, walk.z, walk.face = it.stand[1], it.stand[2], { it.x, it.z }
		walk.face_msg = "In front of " .. it.label:gsub("%.+$", "") .. ". Press A."
	elseif it.item and it.gkind ~= 9 and not it.leads_off then
		local n = nav_ready()
		local _, py = player_pos()
		local best, bd = nil, 1e9
		for _, o in ipairs({ { 0.95, 0 }, { -0.95, 0 }, { 0, 0.95 }, { 0, -0.95 } }) do
			local x, z = it.x + o[1], it.z + o[2]
			local h = n and floor_near(n, x, z, it.fy or py or 0, 1.0)
			if h and clear_at3(n, x, z, h, 0.2) and not wall_between3(n, x, z, it.x, it.z, h) then
				-- (nearest your side; one round the back of it costs the walk round)
				local dd = math.sqrt((x - px) ^ 2 + (z - pz) ^ 2)
				if wall_between3(n, px, pz, x, z, h) then dd = dd + 3 end
				if dd < bd then best, bd = { x = x, z = z }, dd end
			end
		end
		if best then
			walk.x, walk.z, walk.face, walk.square = best.x, best.z, { it.x, it.z }, true
			walk.face_msg = "In front of " .. it.label:gsub("%.+$", "") .. ". Press A."
			-- (a chest: lean on it a moment longer; one that is not really there is walked
			-- into, and is found out at once)
			if it.gkind == 1 and it.gimmick then walk.face_push = 10 end
		end
	end
	-- someone behind a counter: go round to the front of it (never a monster: a metal slime
	-- beside a table was walked to "across the counter" and never touched)
	if it.obj and not it.nx and not it.monster and not it.boss then
		local n = nav_ready()
		local _, py = player_pos()
		local ap = n and counter_approach(n, it.x, it.z, it.y0 or py or 0, it.obj)
		if ap then
			walk.x, walk.z, walk.obj, walk.face = ap.x, ap.z, nil, { it.x, it.z }
			say((walk.try_note or "") .. "Walking to " .. it.label .. ", across the counter. Press any button to stop.", true)
			return
		end
		-- hemmed in by other people (Marion at her table, between her two guests): from a free
		-- spot round them, across a chair if need be
		local sp = n and hemmed_spot(n, it.x, it.z, it.fy or py or 0, it.obj)
		if sp then
			walk.x, walk.z, walk.obj, walk.face, walk.square = sp.x, sp.z, nil, { it.x, it.z }, true
			walk.face_msg = "In front of " .. it.label .. ". Press A to talk."
			say((walk.try_note or "") .. "Walking to " .. it.label .. ". Press any button to stop.", true)
			return
		end
	end
	say((walk.try_note or "") .. "Walking to " .. it.label .. ". Press any button to stop.", true)
end
START_WALK = start_walk
-- Ladders on the way. Picking a ladder end walks onto it and climbs to the other end. Picking
-- something at another height (a door down on Dourbridge's riverside walkway) that the map of
-- walls cannot reach from here goes by the ladder whose ends are at your height and its.
-- a run of ladders to something: which ladder to climb first, and which way. From where you
-- stand, the ladder ends you can walk to; from the far end of each, what can be walked to there:
-- the thing itself, or more ladder ends.
-- Where you can walk from a spot (a ladder's end, or where you stepped off one), keeping as
-- little room as a walk will squeeze through (Heights of Loneliness has a ledge path barely
-- wider than you). Right at a ladder's end the region can come out as a scrap of the ledge's
-- lip: try a few spots round it and keep the biggest.
-- (the floods round a spot, remembered for the map you are on: reading down a list, each thing
-- out of reach asks whether a run of ladders leads there, and each asking flooded the same
-- floors again from where you stand and from each ladder's ends, a frame's pause per line)
REACH_AROUND_CACHE, REACH_AROUND_NV, REACH_AROUND_N = {}, nil, 0
function reach_around(nv, x, y, z)
	if REACH_AROUND_NV ~= nv then REACH_AROUND_CACHE, REACH_AROUND_NV, REACH_AROUND_N = {}, nv, 0 end
	local key = string.format("%d|%d|%d", math.floor(x * 2 + 0.5), math.floor(y * 2 + 0.5), math.floor(z * 2 + 0.5))
	local c = REACH_AROUND_CACHE[key]
	if c ~= nil then return c or nil end
	local R = reach_around_compute(nv, x, y, z)
	if REACH_AROUND_N > 200 then REACH_AROUND_CACHE, REACH_AROUND_N = {}, 0 end
	REACH_AROUND_CACHE[key] = R or false
	REACH_AROUND_N = REACH_AROUND_N + 1
	return R
end
function reach_around_compute(nv, x, y, z)
	local best = nil
	for _, o in ipairs({ { 0, 0 }, { 0.8, 0 }, { -0.8, 0 }, { 0, 0.8 }, { 0, -0.8 }, { 1.2, 0 }, { -1.2, 0 }, { 0, 1.2 }, { 0, -1.2 } }) do
		for _, h in ipairs(floor_heights(nv, x + o[1], z + o[2])) do
			if math.abs(h - y) < 0.7 then
				local R = reach_region3(nv, x + o[1], h, z + o[2], {}, 40000, 0.2)
				if R and (not best or R.count > best.count) then best = R end
				break
			end
		end
		if best and best.count >= 60 then break end
	end
	return best
end
function ladder_chain(ladders, it, ty, px, py, pz, mid)
	local nv = nav_ready()
	if not nv then return nil end
	local function ok_at(R, x, y, z)
		if not R then return false end
		return reach_near3(R, nv, x, z, y) == true
	end
	local function same(a, b) return a and b and math.abs(a.x - b.x) < 0.5 and math.abs(a.z - b.z) < 0.5 end
	-- (a ladder's end hangs over the edge, with no floor of its own height right under it: look
	-- a step round it too)
	local function ok_end(R, l, y)
		if not R then return false end
		-- (a chest: from right beside it, not from past a wall; a ladder end hangs over an edge)
		if l.item and l.gkind ~= 9 then return reach_near3(R, nv, l.x, l.z, y, true) == true end
		for _, o in ipairs({ { 0, 0 }, { 0.8, 0 }, { -0.8, 0 }, { 0, 0.8 }, { 0, -0.8 }, { 1.2, 0 }, { -1.2, 0 }, { 0, 1.2 }, { 0, -1.2 } }) do
			if reach_near3(R, nv, l.x + o[1], l.z + o[2], y) == true then return true end
		end
		return false
	end
	-- (where to stand at a ladder's end: on the floor beside it, the ladder itself hangs off an edge)
	-- (from right at the end the region can come out as a scrap of the ledge's lip: try a few
	-- spots round it and keep the biggest)
	local function reach_from(l, y) return reach_around(nv, l.x, y, l.z) end
	local Rp = (not mid) and reach_around(nv, px, py, pz) or nil
	-- (you can walk there from here as things are: no ladders)
	if Rp and ok_end(Rp, it, ty) then return nil end
	local q, seen = {}, {}
	for i, l in ipairs(ladders) do
		if not same(l, it.last_ladder) then
			for _, e in ipairs({ "bot", "top" }) do
				local here = mid and same(mid, l) and ((e == "bot") == ((ty or py) > py)) or (not mid and ok_end(Rp, l, l[e]))
				if here then q[#q + 1] = { i = i, up = (e == "bot"), first = i, firstup = (e == "bot") } end
			end
		end
	end
	local head = 1
	while head <= #q and head <= 40 do
		local e = q[head]
		head = head + 1
		local key = e.i .. (e.up and "u" or "d")
		if not seen[key] then
			seen[key] = true
			local l = ladders[e.i]
			-- (the end you are after is this ladder's own far end: one that leads off the map,
			-- up to the next floor, has no floor here to stand on)
			if same(l, it) and ty and math.abs((e.up and l.top or l.bot) - ty) < 0.5 then return ladders[e.first], e.firstup end
			local Rf = reach_from(l, e.up and l.top or l.bot)
			if ok_end(Rf, it, ty) then return ladders[e.first], e.firstup end
			for j, l2 in ipairs(ladders) do
				if j ~= e.i then
					for _, e2 in ipairs({ "bot", "top" }) do
						if ok_end(Rf, l2, l2[e2]) then q[#q + 1] = { i = j, up = (e2 == "bot"), first = e.first, firstup = e.firstup } end
					end
				end
			end
		end
	end
	return nil
end
function ladder_walk(it)
	local ladders = ladder_list()
	if not LADDER_CHAIN then it.ladder_hops, it.last_ladder = 0, nil end
	if #ladders == 0 then return nil end
	local px, py, pz = player_pos()
	if not px then return nil end
	local L, after = nil, nil
	local mid = on_ladder(px, py, pz)
	if it.gkind == 9 then
		for _, l in ipairs(ladders) do
			if math.abs(l.x - it.x) < 1.0 and math.abs(l.z - it.z) < 1.0 then L = l end
		end
		if not L then return nil end
		-- (standing at the picked end already: climb to the other one)
		-- the end to step on out of reach (a vine up from a ledge you are not on): first the
		-- ladders that lead to that ledge, then this one
		local other_y = (math.abs((it.fy or 0) - L.top) < 0.3) and L.bot or L.top
		local nv = nav_ready()
		local Rp = (not mid and nv) and reach_around(nv, px, py, pz) or nil
		-- (you can walk to the end you picked: just climb this ladder, from there to its other end)
		local picked_ok = false
		if Rp then
			for _, o in ipairs({ { 0, 0 }, { 0.8, 0 }, { -0.8, 0 }, { 0, 0.8 }, { 0, -0.8 }, { 1.2, 0 }, { -1.2, 0 }, { 0, 1.2 }, { 0, -1.2 } }) do
				if reach_near3(Rp, nv, L.x + o[1], L.z + o[2], it.fy or py) == true then picked_ok = true break end
			end
		end
		if Rp and not picked_ok and reach_near3(Rp, nv, L.x, L.z, other_y) ~= true then
			-- (a run of ladders up to the end you picked; the last one can be this ladder itself)
			local okc, l1, u1 = pcall(ladder_chain, ladders, { x = L.x, z = L.z, last_ladder = it.last_ladder }, it.fy or other_y, px, py, pz, nil)
			if not okc then log_line("ladder_chain: " .. tostring(l1)) end
			if okc and l1 then
				after = it
				FIRST_UP = u1
				L = l1
			else
				-- (no run of ladders leads there: not by this ladder from here either)
				return nil
			end
		end
	elseif (it.ladder_hops or 0) < 5 then
		local ty = it.y0 or it.fy or gimmick_y_at(it.x, it.z)
		if it.kind == 0 and it.y0 and it.y1 then ty = exit_floor_y(it) end
		if not ty or (not mid and not it.unreachable and math.abs(ty - py) < 2.0) then return nil end
		-- (on a ladder now, and what you picked is level with one of its ends: finish the climb to
		-- that end first. Halfway up the Realm of the Mighty's long vine, the walk to the way into
		-- L6 at its top walked instead of climbing, and swung up and down the vine)
		if mid and (math.abs(ty - mid.top) < 2.5 or math.abs(ty - mid.bot) < 2.5) then
			L, after = mid, it
			goto ladder_build
		end
		-- marked out of reach, but just off a ladder onto the ledge it is on: walk straight there
		-- (the reach worked out from the very edge of a ledge can be only a scrap of it)
		if it.unreachable and not mid then
			local nv0 = nav_ready()
			local R0 = nv0 and reach_around(nv0, px, py, pz)
			if R0 and reach_near3(R0, nv0, it.x, it.z, ty, it.item and it.gkind ~= 9) == true then it.unreachable = nil return nil end
		end
		-- reachable as it is? then only by the ladder when that is far shorter (Dourbridge's
		-- walkway is a long way round by the steps, or straight down the ladder)
		local nv = nav_ready()
		local function path_len(x0, y0, z0, x1, z1, y1)
			if not nv then return nil end
			local okp, path, rem = pcall(plan_path, nv, x0, y0, z0, x1, z1, y1, 0.45, true, 40000, {})
			if not okp or not path or (rem or 99) > 1.6 then return nil end
			local len, lx, lz = 0, x0, z0
			for _, q in ipairs(path) do len = len + math.sqrt((q[1] - lx) ^ 2 + (q[2] - lz) ^ 2) lx, lz = q[1], q[2] end
			return len
		end
		local walk_len, no_path = nil, nil
		if not mid and not it.unreachable then
			walk_len = path_len(px, py, pz, it.x, it.z, ty)
			-- (no way there on foot, though it was not marked out of reach (just arrived, or a big
			-- field still being worked out): try the ladders)
			if not walk_len then no_path = true end
		end
		local best = 1e9
		for _, l in ipairs(ladders) do
			local here_end = (math.abs(py - l.bot) < 1.5 or math.abs(py - l.top) < 1.5 or (mid and math.abs(mid.x - l.x) < 0.5 and math.abs(mid.z - l.z) < 0.5))
			local there_end = math.abs(ty - l.bot) < 1.5 or math.abs(ty - l.top) < 1.5
			if here_end and there_end then
				-- (to the ladder, then on from its other end by the way the floor goes)
				local far_y = math.abs(ty - l.bot) < math.abs(ty - l.top) and l.bot or l.top
				local on = walk_len and path_len(l.x, far_y, l.z, it.x, it.z, ty) or math.sqrt((l.x - it.x) ^ 2 + (l.z - it.z) ^ 2)
				local c = on and (math.sqrt((l.x - px) ^ 2 + (l.z - pz) ^ 2) + on) or 1e9
				if c < best then best, L = c, l end
			end
		end
		local best_one = L
		local chain_up = nil
		-- (out of reach as things are: go by what can really be walked to from each ladder's far
		-- end; the heights alone can pick a ladder up to the wrong ledge)
		if it.unreachable or mid or no_path then
			L = nil
			-- no one ladder joins the two: look for a run of them (Heights of Loneliness: a vine up
			-- to a ledge, along it, then the next vine), and take the first
			local okc, l1, u1 = pcall(ladder_chain, ladders, it, ty, px, py, pz, mid)
			if okc and l1 then L, chain_up = l1, u1 end
			if not okc then log_line("ladder_chain: " .. tostring(l1)) end
			-- (only when the search failed outright: a search that found no way means none)
			if not L and not okc then L = best_one end
		end
		if not L then return nil end
		if walk_len and best > walk_len * 0.5 then return nil end
		after = it
		if chain_up ~= nil then FIRST_UP = chain_up end
	else
		return nil
	end
	::ladder_build::
	local up = math.abs(py - L.bot) < math.abs(py - L.top)
	if FIRST_UP ~= nil then up, FIRST_UP = FIRST_UP, nil end
	if mid then
		up = (after and ((after.y0 or after.fy or gimmick_y_at(after.x, after.z) or 0) > py)) or (not after and it.gkind == 9 and math.abs((it.fy or 0) - L.top) < 0.3)
	end
	-- (to the ladder's end at your own height: the other end is right above or below it)
	local ex, ez = L.x, L.z
	if up and L.bx then ex, ez = L.bx, L.bz elseif not up and L.tx then ex, ez = L.tx, L.tz end
	-- (walk to the spot square in front of it, out from the wall or frame it hangs on, the way
	-- round if need be: Exterior 2's ladder up to the Realm of the Mighty's L6 chest stands in a
	-- frame open on one side only, and pushing at it from the side you came up on did nothing)
	local stand = nil
	if not mid then local oks, st = pcall(ladder_stand, L, up, px, py, pz, true) if oks and st then stand = st end end
	if stand then ex, ez = stand.x, stand.z end
	walk = { x = ex, z = ez, tx0 = ex, tz0 = ez, gy = (up and L.bot or L.top) + 1, label = "the ladder", start = frame, code = here_code(), sx = px, sz = pz,
	         best = 1e9, progress = frame, side = 1, side_until = 0, tries = 0, push = 0, place = place_key(),
	         ladder = { L = L, up = up, after = after, since = nil, stand0 = stand }, item = it }
	walk_resume = nil
	if after then
		say("Walking to " .. after.label .. ", by the ladder: " .. (up and "up" or "down") .. " it first. Press any button to stop.", true)
	else
		say("Walking to the ladder, to climb " .. (up and "up" or "down") .. ". Press any button to stop.", true)
	end
	return true
end
-- the ladder leg of a walk: near the ladder, walk onto it, then hold up or down to the other end
function ladder_step(px, py, pz)
	local lw = walk.ladder
	local L = lw.L
	local d = math.sqrt((L.x - px) ^ 2 + (L.z - pz) ^ 2)
	local goal = lw.up and L.top or L.bot
	local onit = py > L.bot + 0.25 and py < L.top - 0.25 and d < 1.3
	-- (at the other end's height: keep pressing a moment so you step off the ladder)
	if lw.since and math.abs(py - goal) < 0.3 then lw.at_goal = lw.at_goal or frame else lw.at_goal = nil end
	if lw.at_goal and (d > 0.6 or frame - lw.at_goal > 20 + WALK_LAG) then
		-- at the other end
		local after = lw.after
		stop_walk()
		if after then
			after.ladder_hops = (after.ladder_hops or 0) + 1
			after.last_ladder = { x = L.x, z = L.z }
			sel_item = after
			LADDER_CHAIN = true
			start_walk()
			LADDER_CHAIN = nil
		else
			say("At the " .. (lw.up and "top" or "bottom") .. " of the ladder.", true)
		end
		return true
	end
	if onit or lw.at_goal or (lw.since and d < 1.6) then
		lw.since = lw.since or frame
		-- (given up only when the climb stops getting anywhere, not after a set time: the Realm of
		-- the Mighty's long vine takes most of ten seconds to climb)
		if not lw.prog_y or math.abs(py - lw.prog_y) > 0.2 then lw.prog_y, lw.prog_at = py, frame end
		local stuck = frame - lw.prog_at
		-- (stopped short of the end: a monster at the foot or the top of it is in the way, the long
		-- vine's cumulus vex. Say so, and keep pressing till it moves off or comes for you)
		if stuck > 90 and not lw.at_goal and math.abs(py - goal) > 0.5 then
			local mon = nil
			local okm, ms = pcall(monsters)
			if okm and ms then
				for _, m in ipairs(ms) do
					-- (at that end's height: the genies fly past the long vine at all heights)
					if m.x and (m.x - L.x) ^ 2 + (m.z - L.z) ^ 2 < 3.0 ^ 2 and (not m.my or math.abs(m.my - goal) < 3.0) then mon = m break end
				end
			end
			if mon and not lw.mon_said then
				lw.mon_said = true
				say("Stopped on the ladder: " .. (mon.label or "a monster") .. " is in the way at its " .. (lw.up and "top" or "foot") .. ". Waiting for it to move. Press any button to stop.", true)
			end
			if (mon and stuck > 60 * 30) or (not mon and stuck > 60 * 5) then
				stop_walk(mon and ("Still blocked on the ladder by " .. (mon.label or "a monster") .. ". Hold " .. (lw.up and "up" or "down") .. " when it moves off.")
					or ("Could not climb the ladder. Walk into it, then hold " .. (lw.up and "up" or "down") .. "."))
				return true
			end
		elseif frame - lw.since > 60 * 40 then
			stop_walk("Could not climb the ladder. Walk into it, then hold " .. (lw.up and "up" or "down") .. ".") return true
		end
		pcall(function() joypad.set(lw.up and { Up = true } or { Down = true }) end)
		return true
	end
	-- on the way to the spot in front of it: walk on there (the walk's route goes round), then
	-- straight in from it
	if lw.stand0 and not lw.stand0_done then
		local s0 = lw.stand0
		local ds = math.sqrt((s0.x - px) ^ 2 + (s0.z - pz) ^ 2)
		-- (the walk's own route, until close: then straight onto the spot, before the walk takes
		-- itself to have arrived there; Disc 3's short ladder to a chest said "Arrived at the
		-- ladder" from a step and a half away)
		if ds > 1.4 and not lw.stand0_at then
			if frame - walk.start > 60 * 25 then lw.stand0_done = true end
			return false
		end
		if ds > 0.3 and not lw.stand0_at then
			lw.stand0_near = lw.stand0_near or frame
			if frame - lw.stand0_near < 90 then
				pcall(function() joypad.set(DIRS[dir_toward(s0.x - px, s0.z - pz) + 1]) end)
				return true
			end
		end
		lw.stand0_at = lw.stand0_at or frame
		if frame - lw.stand0_at > 60 * 4 then lw.stand0_done = true
		else
			pcall(function() joypad.set(DIRS[dir_toward(s0.lx - s0.x, s0.lz - s0.z) + 1]) end)
			return true
		end
	end
	-- next to the ladder's end at your height: walk straight onto it
	if d < 1.6 then
		lw.near = lw.near or frame
		-- (right at its end, or still not on after a second: into the wall it hangs on)
		if d < 0.6 or frame - lw.near > 60 + WALK_LAG then
			if lw.face == nil then
				local ex, ez = L.x, L.z
				if lw.up and L.bx then ex, ez = L.bx, L.bz elseif not lw.up and L.tx then ex, ez = L.tx, L.tz end
				local fx, fz = ladder_face(L, ex, ez, lw.up and L.bot or L.top)
				lw.face = fx and { fx, fz } or false
			end
			if lw.face and (frame - lw.near) % 180 < 110 then
				if frame - lw.near > 60 * 8 then stop_walk("At the ladder, but could not get onto it. Walk into it yourself, then hold " .. (lw.up and "up" or "down") .. ".") return true end
				pcall(function() joypad.set(DIRS[dir_toward(lw.face[1], lw.face[2]) + 1]) end)
				return true
			end
		end
		if frame - lw.near > 60 * 8 then stop_walk("At the ladder, but could not get onto it. Walk into it yourself, then hold " .. (lw.up and "up" or "down") .. ".") return true end
		-- (not on it after two seconds: from the spot square in front of it, straight in. The Old
		-- School library's ladder down from the bridge, pushed at on a slant, only slid along
		-- the bridge's edge)
		if frame - lw.near > 120 then
			if lw.stand == nil then lw.stand = ladder_stand(L, lw.up, px, py, pz) or false end
			local s = lw.stand
			if s then
				local sd = math.sqrt((s.x - px) ^ 2 + (s.z - pz) ^ 2)
				if not lw.squared and sd > 0.2 and frame - lw.near < 300 then
					pcall(function() joypad.set(DIRS[dir_toward(s.x - px, s.z - pz) + 1]) end)
					return true
				end
				lw.squared = true
				pcall(function() joypad.set(DIRS[dir_toward(s.lx - s.x, s.lz - s.z) + 1]) end)
				return true
			end
		end
		pcall(function() joypad.set(DIRS[dir_toward(L.x - px, L.z - pz) + 1]) end)
		return true
	end
	return false
end
-- which way the wall a ladder hangs on lies from its end, at that end's height: you get on by
-- walking into it. The Realm of the Mighty's long vine hangs on a slanting wall, so pressing up,
-- or toward the ladder from right on top of its end, only slid you along it.
-- The floor at an exit's door: its box can start a step and a half below that floor (Exterior
-- 2's ways back into L6) or half a step above it (the way into L6 at the top of the long vine).
function exit_floor_y(it)
	local nv = nav_ready()
	local guess = it.y0 + math.min(1.5, (it.y1 - it.y0) / 2)
	if not nv then return guess end
	-- (a floor at or just under the bottom of the box first, the highest such: at the way into L6
	-- a ledge over the door, inside the box, is not where you stand)
	local fhs = floor_heights(nv, it.x, it.z)
	local under = nil
	for _, f in ipairs(fhs) do
		if f >= it.y0 - 2.0 and f <= it.y0 + 0.8 and (not under or f > under) then under = f end
	end
	if under then return under end
	local best, bd = nil, 1e9
	for _, f in ipairs(fhs) do
		if f >= it.y0 - 2.0 and f <= it.y1 then
			local d = math.abs(f - guess)
			if d < bd then best, bd = f, d end
		end
	end
	return best or guess
end
function ladder_face(L, x, z, h)
	local nv = nav_ready()
	if not nv then return nil end
	for _, r in ipairs({ 0.4, 0.7, 1.0, 1.3 }) do
		local best = nil
		for k = 0, 15 do
			local a = k * math.pi / 8
			local dx, dz = math.sin(a), -math.cos(a)
			if wall_between3(nv, x, z, x + dx * r, z + dz * r, h + 0.5) then
				best = best or { 0, 0 }
				best[1], best[2] = best[1] + dx, best[2] + dz
			end
		end
		if best and (best[1] ~= 0 or best[2] ~= 0) then return best[1], best[2] end
	end
	return nil
end
-- where to stand to step onto a ladder square on: a spot a step out from its end, straight along
-- the map's lines, with floor at your height, on your side of any wall
function ladder_stand(L, up, px, py, pz, anywhere)
	local nv = nav_ready()
	if not nv then return nil end
	local h = up and L.bot or L.top
	local lx, lz = L.x, L.z
	if up and L.bx then lx, lz = L.bx, L.bz elseif not up and L.tx then lx, lz = L.tx, L.tz end
	local best, bd = nil, 1e9
	-- (out from the wall the ladder hangs on, not along it: from beside the long vine's foot,
	-- pushing at it sideways only slid you along the wall)
	local fx, fz = ladder_face(L, lx, lz, h)
	for _, o in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
		for _, r in ipairs({ 0.7, 0.9, 0.55 }) do
			local x, z = lx + o[1] * r, lz + o[2] * r
			local facing = fx and (o[1] * fx + o[2] * fz) / math.sqrt(fx * fx + fz * fz) or -1
			if facing < -0.5 and floor_near(nv, x, z, h, 0.35) and clear_at3(nv, x, z, h, 0.15) and (anywhere or not wall_between3(nv, px, pz, x, z, h)) then
				-- (the side most squarely out from the wall first, then the nearest)
				local dd = (x - px) ^ 2 + (z - pz) ^ 2 + facing * 100
				if dd < bd then best, bd = { x = x, z = z, lx = lx, lz = lz }, dd end
				break
			end
		end
	end
	return best
end
-- The way to press to face something square on (up, down, left or right on the screen), not on
-- a slant: on a slant, A can go to whoever stands beside it instead
function cardinal_dir(fx, fz)
	local ux, uz, rx, rz = screen_axes()
	local f, r = fx * ux + fz * uz, fx * rx + fz * rz
	local vx, vz
	if math.abs(f) >= math.abs(r) then vx, vz = (f >= 0 and ux or -ux), (f >= 0 and uz or -uz)
	else vx, vz = (r >= 0 and rx or -rx), (r >= 0 and rz or -rz) end
	return dir_toward(vx, vz)
end
-- Exits such as stairs: the map of walls cannot always reach the exit box itself (a stairway
-- goes down out of the floor). Near it, walk straight into it: toward it, then along each of
-- the two screen directions it lies in, until the place changes.
function start_exit_push(w, px, pz)
	if w.door then w.x, w.z, w.obj = w.door.x, w.door.z, nil end      -- the exit box itself
	local dx, dz = w.x - px, w.z - pz
	local main = dir_toward(dx, dz)
	local tries = { main }
	if main % 2 == 1 then tries[#tries + 1] = (main - 1) % 8 tries[#tries + 1] = (main + 1) % 8
	else tries[#tries + 1] = (main - 1) % 8 tries[#tries + 1] = (main + 1) % 8 end
	-- then past it (the exit box of a stairway can sit just beyond the top step)
	w.pushing = { tries = tries, i = 1, since = frame, best = 1e9, bx = px, bz = pz, prog = frame, start = frame }
end
function exit_push(w, px, pz, dx, dz, d)
	local p = w.pushing
	local moved = math.abs(px - p.bx) + math.abs(pz - p.bz)
	if moved > 0.15 then p.bx, p.bz, p.prog = px, pz, frame end
	-- stuck against something for a moment, or walking away from it: try the next way
	if frame - p.prog > 20 + WALK_LAG or (frame - p.since > 30 + WALK_LAG and d > p.best + 1.0) then
		p.i, p.since, p.best, p.prog = p.i + 1, frame, 1e9, frame
		if not p.tries[p.i] then
			local label, tx, tz = w.label, w.x, w.z
			stop_walk()
			say("As close as you can get. " .. label:gsub("^%l", string.upper) .. " is " .. directions_to(tx, tz) .. ". Try walking into it yourself.", true)
			return
		end
	end
	if d < p.best then p.best = d end
	if frame - p.start > 60 * 8 then stop_walk("At " .. w.label .. ", but it did not take you through. Try walking into it yourself.") return end
	local dir = p.tries[p.i]
	-- the first way keeps aiming at the exit as you move
	if p.i == 1 and d > 0.3 then dir = dir_toward(dx, dz) end
	pcall(function() joypad.set(DIRS[dir + 1]) end)
end
-- A long walk cut short by a monster: once the battle is over and you can move again, walk on
-- to the same place (any button stops it, as always).
walk_resume = nil
function walk_resume_step()
	local r = walk_resume
	if not r or walk then return end
	if not r.battle then
		if in_battle() then r.battle = true
		elseif frame - r.frame > 120 then walk_resume = nil end      -- no battle came: you stopped it
		return
	end
	-- (wait for the battle's last messages to go, and for you to stop pressing buttons to clear
	-- them: a press would stop the walk again straight away)
	-- (and for the experience and gold messages after it, which are read as they come up)
	if in_battle() or frame - battle_seen_frame < 150 or frame - last_dialogue_frame < 90 or fading()
		or frame - USER_INPUT_FRAME < 60 or frame - LAST_SAY_FRAME < 100 then return end
	-- (the gold and experience box can still be up, waiting for A: not until you can walk)
	if u8(0x02109DA4) ~= 1 then return end
	if here_code() ~= r.code or frame - r.frame > 60 * 120 or SKILL_UI_FRAME > r.frame then walk_resume = nil return end
	walk_resume = nil
	sel_item = r.it
	start_walk()
end
-- Through a building on the way (Bloomingdale's workshop, from its yard): once in, walk out by
-- its other door back to where you were going from; once out, on to what you picked.
THROUGH_LEG = nil
function through_step()
	local t = THROUGH_LEG
	if not t or walk then return end
	-- (a battle on the way, the Realm of the Mighty's room off the walled garden: carry on after it)
	if in_battle() then t.frame = frame return end
	if frame - t.frame > 60 * 90 then THROUGH_LEG = nil return end
	if fading() or u8(0x02109DA4) ~= 1 or frame - USER_INPUT_FRAME < 20 or frame - LAST_SAY_FRAME < 40 then return end
	local id = u16(MAPID)
	local ok, l = pcall(build_nearby)
	if not ok or not l then return end
	local px, _, pz = player_pos()
	if t.stage == "inside" and id == t.inside then
		-- the door out to where you came from that is furthest from you: its other door
		local best, bd = nil, -1
		for _, d in ipairs(l) do
			if (d.kind == 0 or d.kind == 1) and d.id == t.origin then
				local dd = (d.x - px) ^ 2 + (d.z - pz) ^ 2
				if dd > bd then best, bd = d, dd end
			end
		end
		if not best or bd < 4 then THROUGH_LEG = nil return end
		t.stage, t.frame = "leaving", frame
		-- (the way out is there to be walked to: the room off the Realm of the Mighty's walled
		-- garden listed its door as out of reach, and the walk then headed straight at it, into the
		-- wall in the middle, instead of round)
		best.unreachable = nil
		sel_item = best
		start_walk()
		if walk then walk.through_leg = true end
	elseif t.stage == "leaving" and id == t.origin then
		THROUGH_LEG = nil
		local best, bd = nil, 1e9
		for _, d in ipairs(l) do
			if d.label == t.it.label or d.base_label == t.it.base_label then
				local dd = (d.x - t.it.x) ^ 2 + (d.z - t.it.z) ^ 2
				if dd < bd then best, bd = d, dd end
			end
		end
		if best then sel_item = best start_walk() end
	elseif id ~= t.inside and id ~= t.origin then
		THROUGH_LEG = nil
	end
end
function walk_step_inner(host_pressed)
	if not walk then return end
	-- (not after walking into a monster: that battle was the point)
	local function keep_resume() if walk and walk.item and not walk.monster and (frame - walk.start) > 60 then walk_resume = { it = walk.item, code = walk.code, frame = frame } end end
	if host_pressed then keep_resume() stop_walk("Stopped.") return end
	if here_code() ~= walk.code or (walk.place and place_key() ~= walk.place) then   -- went through a door
		-- (through a building on the way: on out of its other door, then on to it)
		if walk.through and u16(MAPID) == walk.through.id then
			THROUGH_LEG = { stage = "inside", origin = walk.origin_map, it = walk.through_item or walk.item, frame = frame, inside = u16(MAPID) }
		end
		stop_walk() return
	end
	-- (at the door of the building the way goes through: walk on into it, the door takes a
	-- moment to swing open, which is not being stuck)
	if walk.through and not in_battle() then
		local tpx, _, tpz = player_pos()
		local tx, tz = walk.through.x - tpx, walk.through.z - tpz
		if tx * tx + tz * tz < 2.6 then
			walk.through.pushing = walk.through.pushing or frame
			if frame - walk.through.pushing < 240 then
				pcall(function() joypad.set(DIRS[dir_toward(tx, tz) + 1]) end)
				return
			end
		end
	end
	if in_battle() or frame - last_dialogue_frame < 10 then
		if in_battle() then keep_resume() if walk_resume then walk_resume.battle = true end end
		stop_walk() return
	end
	local px, py_l, pz = player_pos()
	if not px then stop_walk() return end
	if walk.ladder then
		local okl, done = pcall(ladder_step, px, py_l, pz)
		if not okl then log_line("ladder: " .. tostring(done)) stop_walk() return end
		if done then return end
	end
	-- a pot or barrel standing in the only way on (the Old School's B2, in the narrow passage in
	-- the west): face it and press A to lift and smash it, then walk on once its messages are gone
	if walk.smash then
		for _, sp in ipairs(walk.smash) do
			if not sp.done then
				local sx, sz = sp.x - px, sp.z - pz
				if sx * sx + sz * sz < 1.4 * 1.4 then
					sp.t = sp.t or frame
					local t = frame - sp.t
					if t < 12 then pcall(function() joypad.set(DIRS[dir_toward(sx, sz) + 1]) end) return end
					if t < 18 then pcall(function() joypad.set({ A = true }) end) return end
					if t < 24 + WALK_LAG then return end
					sp.done = true
					SMASHED[smashed_key(sp.x, sp.z)] = true
					local it, code = walk.item, walk.code
					log_line(string.format("smash at %.1f,%.1f from %.1f,%.1f", sp.x, sp.z, px, pz))
					stop_walk()
					say("Smashing the pot in the way. Auto walk goes on after.", false)
					walk_resume = { it = it, code = code, frame = frame, battle = true }
					return
				end
			end
		end
	end
	if walk.obj then                                                     -- people move: follow them
		local x, z = s32(walk.obj + walk.posoff) / 4096, s32(walk.obj + walk.posoff + 8) / 4096
		if math.abs(x) < 2000 and math.abs(z) < 2000 then
			walk.x, walk.z = x, z
			-- a monster that runs (metal slimes, metal medleys): head for where it is going, not
			-- where it is, from how it has moved over the last few frames, so you cut it off
			-- instead of trailing behind it
			if walk.monster then
				local h = walk.mhist or {}
				walk.mhist = h
				h[#h + 1] = { frame, x, z }
				while #h > 10 do table.remove(h, 1) end
				local a, b = h[1], h[#h]
				local dt = b[1] - a[1]
				if dt >= 5 then
					local vx, vz = (b[2] - a[2]) / dt, (b[3] - a[3]) / dt
					local sp = math.sqrt(vx * vx + vz * vz)
					local md = math.sqrt((x - px) ^ 2 + (z - pz) ^ 2)
					if sp > 0.01 and md > 0.8 then
						-- (you cover about a tenth of a step a frame)
						local t = math.min(md / 0.1, 40)
						local ax, az = x + vx * t, z + vz * t
						local nvm = nav_for()
						if not nvm or line_ok(nvm, x, z, ax, az, 0.3) then walk.x, walk.z = ax, az
						else
							-- (it is running at a wall: aim half as far ahead)
							ax, az = x + vx * t / 2, z + vz * t / 2
							if line_ok(nvm, x, z, ax, az, 0.3) then walk.x, walk.z = ax, az end
						end
					end
				end
			end
		end
	end
	if frame - walk.start > 60 * 240 then stop_walk("Could not get there.") return end
	local dx, dz = walk.x - px, walk.z - pz
	local d = math.sqrt(dx * dx + dz * dz)
	if walk.close and d > 4 then walk.close = nil end
	if walk.face or walk.boss then
		if not walk.fbest or d < walk.fbest - 0.1 then walk.fbest, walk.fprog = d, frame end
	end
	if WALK_DEBUG and frame % 6 == 0 then
		local pts = {}
		for k, q in ipairs(walk.path or {}) do if k >= (walk.pi or 1) then pts[#pts + 1] = string.format("(%.1f,%.1f)", q[1], q[2]) end end
		local _, ydbg = player_pos()
		local gotpad = ""
		pcall(function() local g = joypad.get() for k, v in pairs(g or {}) do if v == true and #k < 6 then gotpad = gotpad .. k .. "+" end end end)
		log_line(string.format("y %.2f got %s ", ydbg or -99, gotpad) .. string.format("walk pos %.2f %.2f stage %s tgt %.2f %.2f rem %s push %s dir %s ax %s path %s", px, pz, tostring(walk.stage), walk.x, walk.z, tostring(walk.rem), tostring(walk.pushing and walk.pushing.i), tostring(walk.lastdir), (function() local a, b = screen_axes() return string.format("%.2f,%.2f", a, b) end)() .. " pad " .. (function() local t = {} for k, v in pairs(LAST_PAD or {}) do if v then t[#t + 1] = k end end return table.concat(t, "+") end)(), table.concat(pts, " ")))
		walk.lastdir = nil
	end
	if walk.pushing then exit_push(walk, px, pz, dx, dz, d) return end
	-- in front of the door (or as near to the spot in front as the route goes: the spot in front
	-- of a stairway can be too close to a wall to stand on)
	local route_done = walk.path and not walk.path[walk.pi] and (walk.rem or 0) <= 1.0
	if walk.stage == "front" and (d < 0.5 or (route_done and d < 1.3)) then
		walk.stage, walk.x, walk.z = "in", walk.door.x - walk.door.nx * 0.6, walk.door.z - walk.door.nz * 0.6
		-- through the door and on into the exit box behind it
		if walk.door.wx then walk.x, walk.z = walk.door.wx - walk.door.nx * 0.5, walk.door.wz - walk.door.nz * 0.5 end
		walk.best, walk.progress, walk.tries, walk.follow, walk.stall, walk.path, walk.co = 1e9, frame, 0, nil, 0, nil, nil
		return
	end
	-- a door with no exit behind it (one inside a building, or a town's shop door the map does
	-- not give a way through for): walk on through it, the way you came at it
	if walk.doorlike and not walk.door and d < 1.0 and d > 0.05 then
		local nx, nz = (px - walk.x) / d, (pz - walk.z) / d
		-- (better, square on to the wall the door is in: come at a door in a slanting row of
		-- houses from along the row, Bloomingdale's terrace, and the way you came runs into the
		-- house front beside the door)
		local wnx, wnz = door_wall_normal(nav_for(), walk.x, walk.z, select(2, player_pos()), px, pz)
		if wnx and ((px - walk.x) * wnx + (pz - walk.z) * wnz) < 0.6 * d then
			-- off to one side of it: step round to the front first, then in
			walk.door = { x = walk.x, z = walk.z, nx = wnx, nz = wnz, flipped = true }
			walk.stage, walk.x, walk.z = "front", walk.x + wnx * 0.9, walk.z + wnz * 0.9
			walk.best, walk.progress, walk.tries, walk.push, walk.follow, walk.stall, walk.path, walk.co = 1e9, frame, 0, 0, nil, 0, nil, nil
			return
		end
		if wnx then nx, nz = wnx, wnz end
		walk.door = { x = walk.x, z = walk.z, nx = nx, nz = nz, flipped = true }
		walk.stage, walk.x, walk.z = "in", walk.x - nx * 1.2, walk.z - nz * 1.2
		walk.best, walk.progress, walk.tries, walk.push, walk.follow, walk.stall, walk.path, walk.co = 1e9, frame, 0, 0, nil, 0, nil, nil
		return
	end
	if walk.stage == "in" and walk.doorlike and d < 0.4 then
		-- (a door into another place, a house: the game is about to take you there and say
		-- where you are; what is round here now is not what is in there)
		local it = walk.item
		if it and it.id and it.id ~= 0 and it.id ~= u16(MAPID) then stop_walk() return end
		local msg = "Through " .. walk.label .. "."
		local ok, here = pcall(through_summary, walk.item, px, pz, walk.sx, walk.sz)
		if ok and here then msg = msg .. " " .. here end
		stop_walk(msg)
		return
	end
	if walk.stage == "in" then
		if d < 0.3 then walk.push = walk.push + 1 end
		if walk.push > 40 + WALK_LAG or (frame - walk.progress > 40 + WALK_LAG) then
			-- (first, square on: straight up, down, left or right on the screen at it, the way you
			-- walk into a door yourself - Stornway's Quester's Rest door did not open to auto walk's
			-- slanting push, and opened at once walking up into it; then the other side)
			if not door_locked_text() then
				walk.door.square = walk.door.square or frame
				if frame - walk.door.square < 90 then
					local ddx, ddz = walk.door.x - px, walk.door.z - pz
					pcall(function() joypad.set(DIRS[cardinal_dir(ddx, ddz) + 1]) end)
					return
				end
			end
			if not walk.door.flipped then
				-- nothing opened from this side: try the other side of the door
				local dr = walk.door
				dr.nx, dr.nz, dr.flipped = -dr.nx, -dr.nz, true
				walk.stage, walk.x, walk.z = "front", dr.x + dr.nx * 1.8, dr.z + dr.nz * 1.8
				walk.best, walk.progress, walk.tries, walk.push, walk.follow, walk.stall, walk.path, walk.co = 1e9, frame, 0, 0, nil, 0, nil, nil
				return
			end
			if walk.label == "entrance" then stop_walk("At the entrance. Walk into it or press A.") return end
			-- the game can take a moment to say a door is locked: wait for it before giving up
			walk.giveup = walk.giveup or frame
			if door_locked_text() then
				local label = walk.label
				stop_walk()
				door_locked.said = frame
				say(label:gsub("^%l", string.upper) .. " is locked.", true)
				return
			end
			if frame - walk.giveup < 40 + WALK_LAG then return end
			stop_walk("At " .. walk.label .. ", but it did not open. Try walking into it yourself.") return
		end
	elseif walk.exit and not walk.door and d < 0.7 then
		start_exit_push(walk, px, pz) return
	elseif walk.monster and walk.obj and d < 2.5 then
		-- a monster: walk right into it, and keep after it if it runs (metal slimes do), until the
		-- battle starts
		walk.close = walk.close or frame
		if frame - walk.close > 60 * 8 then
			stop_walk("Could not catch " .. walk.label .. ". It keeps running away. Try coming at it from behind, or between it and a wall.")
			return
		end
		if d > 0.05 then pcall(function() joypad.set(DIRS[dir_toward(dx, dz) + 1]) end) end
		return
	elseif walk.sea and walk.sea_shore and (d < 0.9 or walk.sea_push) then
		-- just off the coast you can land on: straight into it, until the game asks "Disembark?"
		-- (that question stops the sailing)
		walk.sea_push = walk.sea_push or frame
		if frame - walk.sea_push > 60 * 4 then
			local it = walk.item
			stop_walk("At the coast by " .. walk.label .. ", but it did not ask to go ashore. " .. walk.label .. " is " .. directions_to(it.x, it.z) .. ". Sail into the land yourself.") return
		end
		local sx, sz = walk.sea_shore[1] - px, walk.sea_shore[2] - pz
		pcall(function() joypad.set(DIRS[dir_toward(sx, sz) + 1]) end)
		return
	elseif walk.sea and not walk.sea_shore and d < 3 then
		stop_walk("Near " .. walk.label .. ". Sail into the land to go ashore.") return
	-- (not arrived right under or over a thing on another level: a chest up on the ledge over
	-- Gerzuun's lower path, with you on the path below it)
	elseif not walk.door and not (walk.item and walk.item.fy and walk.gy and py_l and math.abs(py_l - walk.gy) > 1.5)
		and (d < (walk.obj and (walk.boss and 3.5 or 1.4) or (walk.face and 0.35 or 0.7))
		-- (a boss is big: Lleviathan is talked to from a few steps away)
		or (walk.boss and walk.obj and d < 5 and walk.fbest and frame - walk.fprog > 45 + WALK_LAG)
		-- (nearly at the spot in front of someone and no closer for a second: a follower or a
		-- bit of furniture is in the way, and A reaches from here)
		-- (but a sign only reads from its front: not stuck against its back)
		or (walk.face and d < 1.1 and walk.fbest and frame - walk.fprog > 60 + WALK_LAG
			and (not walk.front_side or (px - walk.front_side[1]) * walk.front_side[3] + (pz - walk.front_side[2]) * walk.front_side[4] > 0.2)
			and (not walk.sign_box or in_sign_box({ walk.sign_box }, px, pz, -0.05)))) then
		-- (across a counter, the talk only reaches straight across: get right in front of them)
		-- next to someone: turn to them, so A talks to them
		if walk.obj and not walk.face then walk.face = { walk.x, walk.z } walk.face_msg = "Arrived at " .. walk.label .. "." end
		if walk.face and walk.square and not walk.settled then
			-- (in front of a chest: let go and let the game catch up first, it runs a moment
			-- behind the pad, then step back to the spot if that carried you past it)
			walk.settle = walk.settle or { at = frame, x = px, z = pz, still = frame }
			local st = walk.settle
			if math.abs(px - st.x) + math.abs(pz - st.z) > 0.02 then st.x, st.z, st.still = px, pz, frame end
			if frame - st.still < 12 + WALK_LAG and frame - st.at < 75 + WALK_LAG then return end
			walk.settle = nil
			if (d > 0.45 or (walk.sign_box and not in_sign_box({ walk.sign_box }, px, pz, -0.05))) and (walk.resettle or 0) < 3 then
				walk.resettle = (walk.resettle or 0) + 1
				walk.path, walk.co = nil, nil
				walk.fbest, walk.fprog = nil, nil
			else
				walk.settled = true
			end
			if not walk.settled then return end
		end
		if walk.face then
			-- turn to face them across the counter
			walk.face_end = walk.face_end or frame + 10 + (walk.face_push or 0)
			local fx, fz = walk.face[1] - px, walk.face[2] - pz
			-- (a chest or sign: straight at it, not on a slant)
			local fd = (walk.square and not walk.face8) and cardinal_dir(fx, fz) or dir_toward(fx, fz)
			-- keep turning until you really face it (the game runs a moment behind the pad: a
			-- last step's direction could leave you with your back to a sign), up to a second
			local facing = true
			do
				local pp = hero_obj()
				if inram(pp, 0x60) then
					local r = u16(pp + 0x54) / 4096
					local wx, wz = fx, fz
					if walk.square and not walk.face8 then
						local ux, uz, rx, rz = screen_axes()
						local f, rr = fx * ux + fz * uz, fx * rx + fz * rz
						if math.abs(f) >= math.abs(rr) then wx, wz = (f >= 0 and ux or -ux), (f >= 0 and uz or -uz)
						else wx, wz = (rr >= 0 and rx or -rx), (rr >= 0 and rz or -rz) end
					end
					local wl = math.sqrt(wx * wx + wz * wz)
					if wl > 0.01 then facing = (math.sin(r) * wx + math.cos(r) * wz) / wl > 0.9 end
				end
			end
			if frame < walk.face_end or (not facing and frame < walk.face_end + 50) then
				pcall(function() joypad.set(DIRS[fd + 1]) end)
				return
			end
			local fm = walk.face_msg
			if type(fm) == "function" then local okf, m = pcall(fm) fm = okf and m or nil end
			-- someone who walks about on the other side (the Gortress' slaves, going round inside
			-- their pen): they have moved off since. Wait here, and turn you to them when they
			-- come by again
			if walk.obj and inram(walk.obj, 0x70) then
				local ox, oz = s32(walk.obj + walk.posoff) / 4096, s32(walk.obj + walk.posoff + 8) / 4096
				if (ox - px) ^ 2 + (oz - pz) ^ 2 > 1.8 * 1.8 then
					TALK_WAIT = { obj = walk.obj, posoff = walk.posoff, label = walk.label, start = frame, x = px, z = pz }
					stop_walk("Arrived, but " .. walk.label .. " has walked off, " .. directions_to(ox, oz) .. ". Wait here: when they come back by, I turn you to them and say when to press A.")
					return
				end
			end
			stop_walk(fm or ("Arrived at " .. walk.label .. ", across the counter. Press A to talk.")) return
		end
		-- (a first leg, to the foot of the stairs of light: on to what was picked)
		if walk.then_item then
			local nx = walk.then_item
			stop_walk()
			sel_item = nx
			start_walk()
			return
		end
		stop_walk("Arrived at " .. walk.label .. ".") return
	end
	if math.abs(px - walk.sx) + math.abs(pz - walk.sz) > 0.3 then walk.moved = true end
	if not walk.moved and frame - (walk.checked_from or walk.start) > 150 and not walk.co then stop_walk("You cannot move right now.") return end
	if walk.stage == "in" then
		-- straight into the door
		if d < walk.best - 0.25 then walk.best, walk.progress = d, frame end
		pcall(function() joypad.set(DIRS[dir_toward(dx, dz) + 1]) end)
		return
	end
	-- Follow a planned route when the map's walls are known.
	local nv = not walk.nopath and nav_for()
	if nv then
		-- Nothing in the way: go straight there at once, without waiting for a route to be
		-- worked out (a metal slime is gone by then). A monster or person on the move is chased
		-- like this all the way. If something the walls do not show stops you, plan after all.
		if d < 25 and frame >= (walk.nodirect or 0) and not walk.door then
			local py0 = select(2, player_pos())
			nv.py = py0
			if walk.things == nil then walk.things = (not walk.obj and not walk.monster) and things_in_way(walk.tx0, walk.tz0, px, pz) or false end
			if (not walk.gy or not py0 or math.abs(walk.gy - 1 - py0) < 1.0) and line_ok(nv, px, pz, walk.x, walk.z, 0.3, walk.things or nil) then
				if not walk.direct then walk.direct, walk.dbest, walk.dprog = true, d, frame end
				if d < walk.dbest - 0.2 then walk.dbest, walk.dprog = d, frame end
				-- (a monster running away: keep after it straight, it is no nearer for a while)
				if frame - walk.dprog < 45 + WALK_LAG or walk.monster then
					if walk.obj then walk.co, walk.path = nil, nil end
					pcall(function() joypad.set(DIRS[dir_toward(dx, dz) + 1]) end)
					return
				end
				walk.nodirect, walk.direct = frame + 240, nil
			else
				walk.direct = nil
			end
		end
		-- (someone on the move: work out a new route, but keep to the old one meanwhile)
		if walk.path and walk.obj and not walk.co and ((walk.x - walk.goal[1]) ^ 2 + (walk.z - walk.goal[2]) ^ 2) > 4 then walk.stale = true end
		if not walk.path or walk.stale then
			if not walk.co then
				local sx, sz, gx, gz = px, pz, walk.x, walk.z
				walk.goal = { gx, gz }
				local avoid = avoid_list(walk.tx0, walk.tz0, px, pz)
				nv.py = select(2, player_pos())
				local sy = select(2, player_pos())
				local gy = walk.gy
				walk.co = coroutine.create(function()
					local p, rem = plan_path(nv, sx, sy, sz, gx, gz, gy, 0.45, true, 40000, avoid)
					-- a narrow way (between a wall and a stair rail): try again keeping less room
					if rem > 1.0 then
						local p2, rem2 = plan_path(nv, sx, sy, sz, gx, gz, gy, 0.3, true, 20000, avoid)
						if rem2 < rem - 0.4 then p, rem = p2, rem2 end
					end
					-- (a route ending well above or below where you are going is not there: on the
					-- rise over Batsureg's cave mouth, with the way in down below, auto walk said
					-- it had arrived)
					do
						local q = p and p[#p]
						if q and q[3] and gy and math.abs(q[3] - gy) > 1.6 and rem < 2.0 then rem = 2.0 end
					end
					-- at sea, a narrow channel between coasts you could land on (west of
					-- Swinedimples, past the little island, on the way to Batsureg): keep less
					-- room from those coasts
					if rem > 3.0 and SAILING_NOW() then
						SEA_AVOID_PAD = 0.7
						local okA, av2 = pcall(avoid_list, walk.tx0, walk.tz0, px, pz)
						SEA_AVOID_PAD = nil
						if okA and av2 then
							local p2, rem2 = plan_path(nv, sx, sy, sz, gx, gz, gy, 0.3, true, 40000, av2)
							if rem2 < rem - 1.0 then p, rem, avoid = p2, rem2, av2 end
						end
					end
					-- a narrow winding stair (Brigadoom's eastern tower): less room still (only for
					-- somewhere near: out in a big field each try is a long search)
					-- (or anywhere in a map that is not a big field: the Old School library's way
					-- over the shelf tops, from its far end, is more than 40 steps from the stairs
					-- as the crow flies, and without this the route came out as one to a dead end)
					if rem > 1.0 and ((gx - sx) ^ 2 + (gz - sz) ^ 2 < 1600 or not nv.reach_big) then
						local p2, rem2 = plan_path(nv, sx, sy, sz, gx, gz, gy, 0.2, true, 20000, avoid)
						if rem2 < rem - 0.4 then p, rem = p2, rem2 end
					end
					p, rem = plan_past_doors(nv, sx, sy, sz, gx, gz, gy, avoid, p, rem)
					-- the pots and barrels a route goes right past: in the way, so lift and smash them
					-- there (the Old School's B2: "break one pot"; and you would rather they were
					-- smashed than walked round)
					local function smash_on(P)
						local sm, prev = {}, { sx, sz }
						for _, q in ipairs(P or {}) do
							for _, a in ipairs(avoid) do
								if a.thing and a.cx and (a.label or ""):find("pot or barrel", 1, true) then
									local vx, vz = q[1] - prev[1], q[2] - prev[2]
									local L2 = vx * vx + vz * vz
									local t = L2 > 0 and math.max(0, math.min(1, ((a.cx - prev[1]) * vx + (a.cz - prev[2]) * vz) / L2)) or 0
									local qx, qz = prev[1] + t * vx, prev[2] + t * vz
									if (qx - a.cx) ^ 2 + (qz - a.cz) ^ 2 < 0.7 * 0.7 then
										local dup = false
										for _, o in ipairs(sm) do if o.x == a.cx and o.z == a.cz then dup = true end end
										if not dup then sm[#sm + 1] = { x = a.cx, z = a.cz, label = a.label } end
									end
								end
							end
							prev = q
						end
						return #sm > 0 and sm or nil
					end
					local function plen(P)
						local L, lx, lz = 0, sx, sz
						for _, q in ipairs(P or {}) do L = L + math.sqrt((q[1] - lx) ^ 2 + (q[2] - lz) ^ 2) lx, lz = q[1], q[2] end
						return L
					end
					local any_pot = false
					for _, a in ipairs(avoid) do if a.thing and (a.label or ""):find("pot or barrel", 1, true) then any_pot = true end end
					-- (still no way: past a pot or barrel in a narrow passage - the Old School's B2,
					-- where a pot stands in the one way round to the hole in the wall to the classroom -
					-- and past people and monsters too: they move, and one standing in a narrow part
					-- of the only way round left none)
					if rem > 1.5 then
						local av4, any = {}, false
						for _, a in ipairs(avoid) do if a.thing or a.person then any = true else av4[#av4 + 1] = a end end
						if any then
							local p2, rem2 = plan_path(nv, sx, sy, sz, gx, gz, gy, 0.3, true, 30000, av4)
							if rem2 > 1.0 then
								local p3, rem3 = plan_path(nv, sx, sy, sz, gx, gz, gy, 0.2, true, 30000, av4)
								if rem3 < rem2 then p2, rem2 = p3, rem3 end
							end
							if rem2 < rem - 0.4 then
								p, rem = p2, rem2
								SMASH_PLAN = smash_on(p2)
							end
						end
					elseif any_pot and p and #p > 0 then
						-- (a way round pots and barrels much longer than straight through them:
						-- through them, smashing them)
						local L1 = plen(p)
						local straight = math.sqrt((gx - sx) ^ 2 + (gz - sz) ^ 2)
						if L1 > straight * 1.3 + 3 then
							local av4 = {}
							for _, a in ipairs(avoid) do if not (a.thing and (a.label or ""):find("pot or barrel", 1, true)) then av4[#av4 + 1] = a end end
							local p2, rem2 = plan_path(nv, sx, sy, sz, gx, gz, gy, 0.3, true, 30000, av4)
							if p2 and rem2 <= rem + 0.3 and plen(p2) < L1 * 0.75 - 2 then
								local sm = smash_on(p2)
								if sm then p, rem, SMASH_PLAN = p2, rem2, sm end
							end
						end
					end
					if rem > 1.5 then
						local p2, rem2 = find_path(nv, sx, sz, gx, gz, 0.3, false, 20000, avoid)
						if rem2 < rem - 1 then p, rem = p2, rem2 end
					end
					return p, rem
				end)
			end
			local ok, p, rem = plan_resume(walk.co)
			-- (a long search, before the first route: say it is under way, so it does not seem
			-- that nothing happened)
			if ok and walk.co and coroutine.status(walk.co) ~= "dead" and not walk.seg0 and not walk.working_said and frame - walk.start > 150 then
				walk.working_said = true
				queue("Working out the way.")
			end
			if not ok then
				walk.nopath, walk.co, walk.stale = true, nil, nil
			elseif coroutine.status(walk.co) == "dead" and walk.stale and walk.path and walk.path[walk.pi] and (rem or 0) > (walk.rem or 0) + 2 then
				-- (worked out again because they moved, and this time the search gave out before
				-- getting there: keep the route you are on, which does)
				walk.co, walk.stale = nil, nil
				walk.goal = { walk.x, walk.z }
			elseif coroutine.status(walk.co) == "dead" then
				walk.co, walk.path, walk.pi, walk.wbest, walk.wprog, walk.rem = nil, p or {}, 1, 1e9, frame, rem or 0
				walk.stale = nil
				-- (not in the Realm of the Mighty, where the "buildings" are whole floors: the way from
				-- the door to Disc 3 to the foot of the stairs of light was sent in at that door and
				-- round through Disc 3, when the floor in between is open)
				if LAST_THROUGH and LAST_THROUGH.id and walk.item and not walk.through and (here_map_code() or ""):sub(1, 3) ~= "X04" then
					walk.through = LAST_THROUGH
					say("The way is through the " .. (LAST_THROUGH.label or "building"):gsub(" door$", ""):lower()
						.. ": in at its door, out by its other door, and on.", false)
				end
				LAST_THROUGH = nil
				walk.smash = SMASH_PLAN or walk.smash
				SMASH_PLAN = nil
				-- (the route was worked out over a few frames while you kept walking: start from
				-- the part of it you have got to, not from where you were, which is behind you)
				do
					local P = walk.path
					local function dd(a, x, z) return math.sqrt((a[1] - x) ^ 2 + (a[2] - z) ^ 2) end
					-- (never past a point where the way goes up or down: the Magmaroo's L4, where the
					-- slope down was skipped from right beside it, and the walk went on along the floor
					-- above, up onto a bridge, and stuck)
					while P[walk.pi + 1] and dd(P[walk.pi], px, pz) < 3
						and dd(P[walk.pi + 1], px, pz) <= dd(P[walk.pi], P[walk.pi + 1][1], P[walk.pi + 1][2]) + 0.3
						and not (py_l and ((P[walk.pi][3] and math.abs(P[walk.pi][3] - py_l) > 0.6)
							or (P[walk.pi + 1][3] and math.abs(P[walk.pi + 1][3] - py_l) > 0.6))) do
						walk.pi = walk.pi + 1
					end
				end
				-- just come in by stairs (the bottom of the Gortress' stairs down to the Slurry
				-- Quay, between the stair rail and the wall): the first step of the route brushed
				-- the end of the rail, slid along it up the stairs and out again. Step straight
				-- out from the way in first.
				if not walk.stepped_out and walk.path[walk.pi] then
					walk.stepped_out = true
					local okn, n = pcall(nav_ready)
					for _, e in ipairs(doors()) do
						if okn and n and e.x0 and not (walk.x >= e.x0 - 0.5 and walk.x <= e.x1 + 0.5 and walk.z >= e.z0 - 0.5 and walk.z <= e.z1 + 0.5) then
							local cx = math.max(e.x0, math.min(px, e.x1))
							local cz = math.max(e.z0, math.min(pz, e.z1))
							local d = math.sqrt((px - cx) ^ 2 + (pz - cz) ^ 2)
							if d < 1.8 then
								local mx, mz = px - (e.x0 + e.x1) / 2, pz - (e.z0 + e.z1) / 2
								local ml = math.sqrt(mx * mx + mz * mz)
								if ml > 0.1 then
									local ax, az = px + mx / ml * 1.2, pz + mz / ml * 1.2
									if clear_at(n, ax, az, 0.35, true) and not wall_between(n, px, pz, ax, az) then
										-- (and back to the route's first point: the next one, from out there, can
										-- cut back across the stairs)
										walk.pi = 1
										table.insert(walk.path, 1, { ax, az, py_l })
										log_line(string.format("walk: step out from %s first, to %.1f,%.1f", e.label or "the way in", ax, az))
									end
								end
								break
							end
						end
					end
				end
				walk.wpx, walk.wpz = px, pz
				walk.plan_d = math.sqrt((walk.x - px) ^ 2 + (walk.z - pz) ^ 2)
				walk.seg0 = { px, pz }
				walk.checked_from = frame
				-- (for working out later why a walk went wrong: where it planned to go)
				pcall(function()
					local P, t = walk.path, {}
					for k = 1, math.min(#P, 14) do t[#t + 1] = string.format("%.1f,%.1f%s", P[k][1], P[k][2], P[k][3] and string.format("@%.1f", P[k][3]) or "") end
					local _, wy = player_pos()
					log_line(string.format("walk from %.1f,%.1f,%.1f to %.1f,%.1f rem %.1f: %s", px, wy or 0, pz, walk.x, walk.z, walk.rem or -1, table.concat(t, " ")))
				end)
				-- a long way round, setting off away from it (the Old School library's stairs back up:
				-- north up the book stairs and over the shelves, though they lie south): say so once,
				-- so it does not seem to be going the wrong way
				if not walk.long_said and not walk.ladder then
					walk.long_said = true
					local P, len, lx, lz = walk.path, 0, px, pz
					for k = walk.pi or 1, #P do len = len + math.sqrt((P[k][1] - lx) ^ 2 + (P[k][2] - lz) ^ 2) lx, lz = P[k][1], P[k][2] end
					local straight = walk.plan_d
					-- (the way it heads: the first turn a few steps off, not one right beside you)
					local first = P[walk.pi or 1]
					for k = walk.pi or 1, #P do
						first = P[k]
						if (P[k][1] - px) ^ 2 + (P[k][2] - pz) ^ 2 > 16 then break end
					end
					local away = first and straight > 3 and ((first[1] - px) * (walk.x - px) + (first[2] - pz) * (walk.z - pz)) < 0
					if len > 25 and len > straight * 2.2 and away then
						say("The long way round, about " .. math.floor(len + 0.5) .. " steps: it sets off away from it.", false)
					elseif len > 25 and len > straight * 3 then
						say("The long way round, about " .. math.floor(len + 0.5) .. " steps.", false)
					end
				end
			end
			if not (walk.stale and walk.path) then
				-- while a long route is still being worked out (a second or so in a big town), make a
				-- start toward the place when the way straight on is open for a few steps, instead of
				-- standing and waiting; the route then carries on from wherever you have got to
				if walk.co and not walk.path and coroutine.status(walk.co) ~= "dead" and d > 3 and frame - walk.start > 6
					and not walk.door and not walk.through then
					local ux, uz = dx / d, dz / d
					if walk.things == nil then walk.things = (not walk.obj and not walk.monster) and things_in_way(walk.tx0, walk.tz0, px, pz) or false end
					local py0 = select(2, player_pos())
					if py0 and line_ok3(nv, px, pz, py0, px + ux * 1.5, pz + uz * 1.5, 0.35, walk.things or nil) then
						pcall(function() joypad.set(DIRS[dir_toward(dx, dz) + 1]) end)
					end
				end
				return
			end
		end
		local wp = walk.path[walk.pi]
		while wp and ((wp[1] - px) ^ 2 + (wp[2] - pz) ^ 2) < 0.25 do
			-- (over or under the point, on another floor: work the way out again from here,
			-- which goes by the slope or stairs between)
			if wp[3] and py_l and math.abs(wp[3] - py_l) > 0.9 and (walk.lvl_replans or 0) < 4 then
				walk.lvl_replans = (walk.lvl_replans or 0) + 1
				walk.path = nil
				return
			end
			walk.seg0 = { wp[1], wp[2] }
			walk.pi, walk.wbest, walk.wprog = walk.pi + 1, 1e9, frame
			wp = walk.path[walk.pi]
		end
		if wp then
			local wx, wz = wp[1] - px, wp[2] - pz
			local wd = math.sqrt(wx * wx + wz * wz)
			-- Keep to the line between the waypoints: with only eight directions to press, aiming
			-- straight at a far waypoint drifts sideways (off the top of a stairway). Aim at a
			-- point on the line a little ahead of you instead.
			local s0 = walk.pi > 1 and walk.path[walk.pi - 1] or walk.seg0 or { walk.sx, walk.sz }
			local ax, az = wp[1] - s0[1], wp[2] - s0[2]
			local L = math.sqrt(ax * ax + az * az)
			local aimx, aimz = wx, wz
			if L > 0.5 then
				local t = ((px - s0[1]) * ax + (pz - s0[2]) * az) / L
				local ahead = math.min(L, math.max(0, t) + 0.5)
				aimx, aimz = s0[1] + ax / L * ahead - px, s0[2] + az / L * ahead - pz
			end
			if wd < walk.wbest - 0.2 then walk.wbest, walk.wprog, walk.wpx, walk.wpz = wd, frame, px, pz end
			if frame - walk.wprog > 30 + WALK_LAG then
				-- something the walls do not show is in the way: remember it and plan around it
				-- (only when you have stood still against it: sliding along a slanted wall, or round
				-- a bend, gets no nearer for a moment without anything being there)
				walk.replans = (walk.replans or 0) + 1
				-- (stuck over and over: say so and stop, rather than feel along the walls, which in a
				-- town wanders in circles or in through someone's door)
				if walk.replans > 12 then
					local label, tx, tz = walk.label, walk.x, walk.z
					stop_walk()
					-- (what can be reached is worked out again next time)
					REACH, REACH_SHUT = nil, nil
					-- someone standing or lying in the way (Greygnarl across his lair's doorway at
					-- the Magmaroo's summit): say who, as talking to them is likely what to do
					local who = nil
					local ok, ppl = pcall(nearby_in_category, 1)
					if ok and ppl then
						local bd = 4.5
						for _, it in ipairs(ppl) do
							local d = math.sqrt((it.x - px) ^ 2 + (it.z - pz) ^ 2)
							if d < bd and it.label and it.label ~= label then who, bd = it.label, d end
						end
					end
					say("Stuck. " .. label:gsub("^%l", string.upper) .. " is " .. directions_to(tx, tz) .. "."
						.. (who and (" " .. who:gsub("^%l", string.upper) .. " is close by and may be in the way.") or "")
						.. " Walk a few steps another way, then try again.", true)
					return
				end
				local moved = walk.wpx and math.sqrt((px - walk.wpx) ^ 2 + (pz - walk.wpz) ^ 2) or 0
				-- (nor in the first second: setting off can take a moment)
				if moved < 0.5 and frame - walk.start > 60 then
					-- (small: a narrow way past it must stay open, as Dourbridge's slanting lane under
					-- the bridge, where a post stands in the near half of it)
					nav_block(nv, px + wx / math.max(wd, 0.01) * 0.6, pz + wz / math.max(wd, 0.01) * 0.6, 0.3)
				end
				walk.path = nil
				return
			end
			walk.lastdir = dir_toward(aimx, aimz)
			pcall(function() joypad.set(DIRS[walk.lastdir + 1]) end)
			return
		end
		-- the route is done: the last bit is straight
		dx, dz = walk.x - px, walk.z - pz
		-- (near enough its box, not its middle: out of Batsureg's cave the floor the map gives
		-- stops short of the way out, and its box's middle was just over 4 steps off)
		local dbox = d
		do
			local it = walk.item
			if walk.exit and it and it.x0 and it.x1 and it.z0 and it.z1 then
				local bx, bz = math.max(it.x0, math.min(px, it.x1)), math.max(it.z0, math.min(pz, it.z1))
				dbox = math.min(d, math.sqrt((bx - px) ^ 2 + (bz - pz) ^ 2))
			end
		end
		if walk.exit and (walk.rem or 0) > 1.0 and dbox < 4 then start_exit_push(walk, px, pz) return end
		if walk.door and (walk.rem or 0) > 3.0 and walk.stage == "front" and not walk.door.flipped and not walk.exit then
			-- no way to this side of the door: try its other side
			local dr = walk.door
			dr.nx, dr.nz, dr.flipped = -dr.nx, -dr.nz, true
			walk.x, walk.z = dr.x + dr.nx * 1.8, dr.z + dr.nz * 1.8
			walk.path, walk.co, walk.best, walk.progress = nil, nil, 1e9, frame
			return
		end
		if walk.door and (walk.rem or 0) > 3.0 and walk.stage == "front" and walk.door.flipped and not walk.exit then
			-- a door on the far side of a wall: reached from another part of the place
			local label = walk.label
			stop_walk()
			say("There is no way to " .. label .. " from here. It is reached from another part of this place, through another door.", true)
			return
		end
		-- a long way across a big field: the plan only reaches so far. Got a good way nearer:
		-- plan on from here instead of stopping
		local dnow = math.sqrt(dx * dx + dz * dz)
		if (walk.rem or 0) > 1.0 and dnow > 4 and walk.plan_d and dnow < walk.plan_d - 3 and (walk.extends or 0) < 12 then
			walk.extends = (walk.extends or 0) + 1
			walk.path, walk.co, walk.final = nil, nil, nil
			return
		end
		if (walk.rem or 0) > 1.0 and walk.stage ~= "in" then
			-- the route could not reach it (a shop counter, a fence): turn to face it and stop here
			-- someone close by, straight up, down, left or right: most likely across a counter,
			-- and the game lets you talk across one, so face them square on
			local ux, uz, rx, rz = screen_axes()
			local f, r = dx * ux + dz * uz, dx * rx + dz * rz
			local square = walk.person and math.sqrt(dx * dx + dz * dz) < 3.3 and math.min(math.abs(f), math.abs(r)) < 0.8
			local face = math.abs(f) >= math.abs(r) and (f >= 0 and "up" or "down") or (r >= 0 and "right" or "left")
			walk.final = walk.final or frame + 12
			if frame < walk.final then
				local dir = dir_toward(dx, dz)
				-- right by it (a treasure chest a step away): face it square on, not on a slant,
				-- or A goes to whoever stands beside it
				if square or math.sqrt(dx * dx + dz * dz) < 2.2 then dir = cardinal_dir(dx, dz) end
				pcall(function() joypad.set(DIRS[dir + 1]) end)
				return
			end
			local label, tx, tz = walk.label, walk.x, walk.z
			stop_walk()
			if square then
				pcall(sound.play, "chime", 0, 0, -0.5, 0.8)
				say("As close as you can get. " .. label:gsub("^%l", string.upper) .. " is " .. directions_to(tx, tz) .. ", most likely across a counter. Facing " .. face .. ". Press A to talk.", true)
			elseif math.sqrt(dx * dx + dz * dz) < 1.6 then
				-- a step away and turned to it (a treasure chest against a wall): that is there
				pcall(sound.play, "chime", 0, 0, -0.5, 0.8)
				say("In front of " .. label .. ", " .. directions_to(tx, tz) .. ". Press A.", true)
			else
				say("As close as you can get. " .. label:gsub("^%l", string.upper) .. " is " .. directions_to(tx, tz) .. ".", true)
			end
			return
		end
	end
	-- Head straight for the target. When a wall stops you, follow the wall (keeping it on one
	-- side) until you are closer than where you hit it, then head straight again. If one side
	-- leads nowhere for a long time, try the other side.
	walk.tick = walk.tick or frame
	walk.tx = walk.tx or px
	walk.tz = walk.tz or pz
	walk.hand = walk.hand or 1
	walk.dir = walk.dir or dir_toward(dx, dz)
	if frame - walk.tick >= 8 then
		local moved = math.sqrt((px - walk.tx) ^ 2 + (pz - walk.tz) ^ 2)
		walk.tick, walk.tx, walk.tz = frame, px, pz
		local goal = dir_toward(dx, dz)
		local f = walk.follow
		if not f then
			if moved < 0.2 then walk.stall = (walk.stall or 0) + 1 else walk.stall = 0 end
			walk.dir = goal
			if walk.stall >= 2 then
				walk.stall = 0
				walk.follow = { h = (goal - 2 * walk.hand) % 8, hit = d, since = frame, best = d, good = 0 }
				walk.dir = walk.follow.h
			end
		else
			if d < f.best - 0.25 then f.best, f.since = d, frame end
			if d < f.hit - 1.0 then
				walk.follow, walk.dir, walk.stall = nil, goal, 0
			else
				if moved >= 0.2 then
					f.good = f.good + 1
					if f.good >= 2 then f.good = 0 f.h = (f.h + walk.hand) % 8 end   -- lean back toward the wall
				else
					f.good = 0
					f.h = (f.h - walk.hand) % 8                                     -- turn away from it
				end
				walk.dir = f.h
				if frame - f.since > 60 * 20 then
					walk.flips = (walk.flips or 0) + 1
					if walk.flips > (walk.max_flips or 3) then stop_walk("Could not find a way there. Try walking part of the way, then press J again.") return end
					walk.hand = -walk.hand
					walk.follow = { h = (goal - 2 * walk.hand) % 8, hit = d, since = frame, best = d, good = 0 }
					walk.dir = walk.follow.h
				end
			end
		end
	end
	local b = {}
	for k, v in pairs(DIRS[walk.dir + 1]) do b[k] = v end	pcall(function() joypad.set(b) end)
end

-- auto walk, a frame: measures WALK_LAG on the walk's first steps, and steers by WALK_PRED
local function walk_step(host_pressed)
	if not walk then return end
	local px, py, pz = player_pos_real()
	if px then
		local h = walk.lag_hist or {}
		walk.lag_hist = h
		h[#h + 1] = { frame, px, py, pz }
		while #h > 6 do table.remove(h, 1) end
		if not walk.lag_done and walk.lag_p0 then                         -- (the first press, till the hero moves)
			local mx, mz = px - walk.lag_p0[2], pz - walk.lag_p0[3]
			local t = frame - walk.lag_p0[1]
			if mx * mx + mz * mz > 0.0004 then
				walk.lag_done = true
				-- (a few frames is the game's own way; already walking when auto walk began: no measure)
				local lag = t - 3
				if t >= 4 then WALK_LAG = lag >= 8 and math.min(30, lag) or 0 end
				if WALK_LAG > 0 then log_line("walk lag " .. WALK_LAG .. " frames") end
			elseif t > 60 then walk.lag_done = true end
		end
		if WALK_LAG > 0 and #h >= 3 then
			local a, b = h[1], h[#h]
			local dt = b[1] - a[1]
			if dt > 0 then
				local vx, vz = (b[2] - a[2]) / dt, (b[4] - a[4]) / dt
				WALK_PRED = { px + vx * WALK_LAG, py, pz + vz * WALK_LAG }
			end
		end
	end
	local pad0 = LAST_PAD
	local ok, err = pcall(walk_step_inner, host_pressed)
	WALK_PRED = nil
	local pd = LAST_PAD
	if walk and not walk.lag_p0 and px and pd ~= pad0 and type(pd) == "table" and (pd.Up or pd.Down or pd.Left or pd.Right) then
		walk.lag_p0 = { frame, px, pz }                                    -- (its first press)
	end
	if not ok then error(err, 0) end
end

------------------------------------------------------------------------------ alerts --------
-- "The door is locked.": the game leaves those words in its message buffer (and lets you go on
-- walking while it shows them), so walking into the same locked door again shows the message
-- with nothing new to read. Walking into a door that the buffer says is locked: say it again.
door_locked = { said = -1000 }
function door_locked_text()
	local t = clean(cstring(DLG, 120))
	if t:find("is locked", 1, true) then return t end
	return nil
end
local still_frames, last_px, last_pz, bumped = 0, nil, nil, false
local close_to = {}

-- the bump sound: a thud from the way you are pushing, a moment after you stop against something
-- (quicker than the spoken "blocked", and it says which side)
BUMP = { still = 0, done = false, lx = nil, lz = nil }
function bump_sound(pad)
	if not BUMP_SOUND_ON or not sound then return end
	local px, _, pz = player_pos()
	if not px then return end
	local push = pad.up or pad.down or pad.left or pad.right
	local b = BUMP
	if push and u8(0x02109DA4) == 1 and b.lx and math.abs(px - b.lx) < 0.01 and math.abs(pz - b.lz) < 0.01
	   and frame - last_dialogue_frame > 60 and frame - last_menu_frame > 120 and not in_battle() and not walk then
		b.still = b.still + 1
		if b.still == 5 and not b.done then
			b.done = true
			local x = (pad.right and 1 or 0) - (pad.left and 1 or 0)
			local z = (pad.down and 1 or 0) - (pad.up and 1 or 0)
			pcall(sound.play, "bump", x * 1.2, -0.3, z * 1.2, 0.9)
		end
	else
		b.still = 0
		if not push or (b.lx and (math.abs(px - b.lx) > 0.02 or math.abs(pz - b.lz) > 0.02)) then b.done = false end
	end
	b.lx, b.lz = px, pz
end

local function alerts(pad)
	-- Battle Records' screens leave the game's "walking" mark on: pushing the D-pad there is not
	-- walking into anything (until you are seen to move again)
	do
		local qx, _, qz = player_pos()
		if qx and last_px and (math.abs(qx - last_px) > 0.01 or math.abs(qz - last_pz) > 0.01) then
			if rec then rec.spoke_frame = nil end
			if ui then ui.spoke_frame = nil end
		end
		if (rec and rec.spoke_frame and frame - rec.spoke_frame < 3600) or (ui and ui.spoke_frame and frame - ui.spoke_frame < 3600) then
			last_px, last_pz = qx, qz
			return
		end
	end
	pcall(bump_sound, pad)
	if not ALERTS_ON then return end
	local px, _, pz = player_pos()
	if not px then return end
	local moving_input = pad.up or pad.down or pad.left or pad.right
	if moving_input and u8(0x02109DA4) == 1 and last_px and math.abs(px - last_px) < 0.01 and math.abs(pz - last_pz) < 0.01
	   and frame - last_dialogue_frame > 60 and frame - last_menu_frame > 120
	   and not in_battle() and not pending and kb_name == nil and not gk.on    -- (not while typing a name)
	   and frame - code_changed_frame > 60 and not fading() then
		still_frames = still_frames + 1
		if still_frames == 12 and not bumped then
			bumped = true
			-- against a door the game says is locked: say that
			local lt = door_locked_text()
			if lt then
				lt = nil
				for _, d in ipairs(doors()) do
					if d.kind == 1 and (d.x - px) ^ 2 + (d.z - pz) ^ 2 < 4 then lt = door_locked_text() break end
				end
			end
			say(lt or "blocked", true)
		end
	else
		still_frames = 0
		if not moving_input or (last_px and (math.abs(px - last_px) > 0.02 or math.abs(pz - last_pz) > 0.02)) then
			bumped = false
		end
	end
	last_px, last_pz = px, pz
	-- someone right next to you (off: the nearby list is where you hear about people and monsters)
	if NEARBY_ALERTS and frame % 10 == 0 and not in_battle() and frame - last_dialogue_frame > 60 and not pending then
		local around = characters()
		for _, m in ipairs(monsters()) do around[#around + 1] = m end
		for _, c in ipairs(around) do
			local d = math.sqrt((c.x - px) ^ 2 + (c.z - pz) ^ 2)
			local near = c.monster and 5 or 1.8
			if d > near + 1.2 then close_to[c.obj] = nil end
			if d < near and not close_to[c.obj] then
				close_to[c.obj] = true
				queue(c.label .. " " .. directions_to(c.x, c.z))
			end
		end
	end
end

------------------------------------------------------------------------------ party ---------
REC0, REC_SIZE = 0x020F3888, 0x964
VOCATIONS = { [0] = "", "Warrior", "Priest", "Mage", "Martial Artist", "Thief", "Minstrel",
	"Gladiator", "Armamentalist", "Paladin", "Sage", "Luminary", "Ranger" }
IN_BATTLE = 0x020EF0E8

function party_records()
	local list = {}
	local hero = cstring(0x020FB258, 12)
	for k = 0, 3 do
		local n = REC0 + k * REC_SIZE
		local name = cstring(n, 12)
		local maxhp = u16(n + 0x30)
		if printable(name) and maxhp > 1 and maxhp < 1000 and name ~= "NineJJ" then
			local r = { addr = n, name = name, hp = u16(n - 0x20), mp = u16(n - 0x1E), maxhp = maxhp,
			            maxmp = u16(n + 0x32), voc = u8(n + 0x914) }   -- the vocation (a word at +0x914)
			local lv = u16(n + 0x130 + 2 * r.voc)
			if lv > 0 and lv < 100 then r.level = lv end
			r.slot = k
			if name == hero then table.insert(list, 1, r) r.hero = true else list[#list + 1] = r end
		end
	end
	-- the hero's name is not always where it is looked for; the hero's record is the last of the
	-- four (the companions fill them from the first), and the party goes hero first, then the
	-- companions in the order they joined, as on the battle screen
	if not (list[1] and list[1].hero) then
		for i, r in ipairs(list) do
			if r.slot == 3 and i > 1 then table.remove(list, i) table.insert(list, 1, r) break end
		end
	end
	return list
end
party_records_g = party_records
-- "But nothing happens." out of battle (Heal All, or a healing spell or herb, with nothing it can
-- do) says why: someone is dead, which Heal All cannot mend (and when the one who heals is dead,
-- no one is left to cast), or everyone's HP is already full.
function heal_note(text)
	if not text:match("^%s*But nothing happens%.%s*$") or in_battle() then return text end
	local ok, list = pcall(party_records)
	if not ok or not list or #list == 0 then return text end
	local dead, full = {}, true
	for _, r in ipairs(list) do
		if r.hp == 0 then dead[#dead + 1] = (r.name:gsub("^%l", string.upper))
		elseif r.hp < r.maxhp then full = false end
	end
	if #dead == 1 then
		return text .. " " .. dead[1] .. " is dead. Heal All does not bring anyone back."
	elseif #dead > 1 then
		local last = table.remove(dead)
		return text .. " " .. table.concat(dead, ", ") .. " and " .. last .. " are dead. Heal All does not bring anyone back."
	elseif full then
		return text .. " Everyone's HP is full."
	end
	return text
end

-- Experience: remember everyone's total outside battles; the battle adds the reward just before
-- "... receives some experience!", so the difference is what was earned.
local exp_before = {}
battle_seen_frame, exp_frozen, exp_freeze_pos = -1000, false, nil
local function snapshot_experience()
	for _, r in ipairs(party_records()) do exp_before[r.name] = u32(r.addr + 0x114) end
end
experience_fix = function(text)
	if not text:lower():find("experience", 1, true) then return text end
	local gains = {}
	for _, r in ipairs(party_records()) do
		local before = exp_before[r.name]
		local now = u32(r.addr + 0x114)
		if before and now > before and now - before < 10000000 then gains[#gains + 1] = { r.name, now - before } end
	end
	if #gains == 0 then return text end
	if #gains == 1 and text:find("some experience", 1, true) then
		return (text:gsub("some experience", gains[1][2] .. " experience points"))
	end
	local parts = {}
	for _, g in ipairs(gains) do parts[#parts + 1] = g[1] .. " " .. g[2] end
	return text .. " Experience: " .. table.concat(parts, ", ") .. "."
end

-- In a battle the live numbers are kept in the battle's own copy of each fighter. Find it once per
-- battle by looking for the leader's maximum HP and MP side by side, then trust it while it checks out.
BATTLE_STRIDE = 0x448

-- Whose turn it is to pick a command: the battle keeps the number of that fighter here
-- (fighters are 0x448 bytes apart, in the battle's own order), with max HP and MP at the start.
BATTLE_ACTOR_IDX, BATTLE_FIGHTER0 = 0x0239532C, 0x02395B10
-- A party member's fighter: the fighters are in the party's own order, so the one at the same
-- place, if its max HP and MP are that member's; failing that, the only fighter with them.
-- (Matching by max HP and MP alone gave two members alike, Retro and Bish both 202 and 13, the
-- same fighter: Bish read as full while he was down to 68.)
function battle_fighter_of(members, i)
	local r = members[i]
	if not r then return nil end
	local function ok(b) return inram(b, 8) and u32(b - 8) - u32(b - 4) == 0x18 and u16(b) == r.maxhp and u16(b + 2) == r.maxmp end
	local b = BATTLE_FIGHTER0 + (i - 1) * BATTLE_STRIDE
	if i <= 4 and ok(b) then return b end
	local found = nil
	for k = 0, 3 do
		local c = BATTLE_FIGHTER0 + k * BATTLE_STRIDE
		if ok(c) then
			if found then return nil end
			found = c
		end
	end
	return found
end
function battle_actor_name()
	local idx = u8(BATTLE_ACTOR_IDX)
	if idx > 3 then return nil end
	local b = BATTLE_FIGHTER0 + idx * BATTLE_STRIDE
	if u32(b - 8) - u32(b - 4) ~= 0x18 then return nil end
	local mh, mm = u16(b), u16(b + 2)
	if u16(b + 4) == 0 then return nil end            -- the dead do not pick commands
	-- (the fighters are in the party's order)
	local members = party_records()
	if members[idx + 1] and battle_fighter_of(members, idx + 1) == b then return members[idx + 1].name end
	local found = nil
	for _, r in ipairs(members) do
		if r.maxhp == mh and r.maxmp == mm then
			if found then return nil end        -- two alike: can't tell
			found = r.name
		end
	end
	return found
end
function turn_text(name)
	return (name:gsub("^%l", string.upper)) .. "'s turn. "
end

-- everyone's HP and MP right now (in a battle, from the fighters)
-- In a battle the records keep the HP and MP from before it; the battle's own fighters (0x448
-- bytes apart from BATTLE_FIGHTER0, in their own order: max HP, max MP, HP, MP) have them now.
-- Each fighter goes to the party member with the same max HP and max MP.
function battle_values(members)
	if #members == 0 or not in_battle() then return members end
	local used, usedf = {}, {}
	-- (first each member's own fighter, at the same place in the party's order)
	for i, r in ipairs(members) do
		local b = battle_fighter_of(members, i)
		if b then
			local hp, mp = u16(b + 4), u16(b + 6)
			if hp <= r.maxhp and mp <= r.maxmp then r.hp, r.mp, used[r], usedf[b] = hp, mp, true, true end
		end
	end
	for i = 0, 3 do
		local b = BATTLE_FIGHTER0 + i * BATTLE_STRIDE
		if not usedf[b] and inram(b, 8) and u32(b - 8) - u32(b - 4) == 0x18 then
			local mh, mm, hp, mp = u16(b), u16(b + 2), u16(b + 4), u16(b + 6)
			if mh > 0 and hp <= mh and mp <= mm then
				for _, r in ipairs(members) do
					if not used[r] and r.maxhp == mh and r.maxmp == mm then
						r.hp, r.mp, used[r] = hp, mp, true
						break
					end
				end
			end
		end
	end
	return members
end
function party_now()
	return battle_values(party_records())
end
-- H: everyone's HP.  M: everyone's MP.
function say_hp_mp(which)
	local members = party_now()
	if #members == 0 then say("No party information.") return end
	local parts = {}
	for _, r in ipairs(members) do
		local name = r.name:gsub("^%l", string.upper)
		if which == "hp" then
			parts[#parts + 1] = name .. (r.hp == 0 and ", dead" or (", " .. r.hp .. " of " .. r.maxhp .. " HP"))
		elseif r.maxmp > 0 then
			parts[#parts + 1] = name .. ", " .. r.mp .. " of " .. r.maxmp .. " MP"
		else
			parts[#parts + 1] = name .. ", no MP"
		end
	end
	say(table.concat(parts, ". "), true)
end
local function say_party(short)
	local members = battle_values(party_records())
	if #members == 0 then say("No party information.") return end
	local in_battle = in_battle()
	local parts = {}
	for _, r in ipairs(members) do
		local s = r.name .. ", " .. r.hp .. " of " .. r.maxhp .. " HP"
		if r.maxmp > 0 then s = s .. ", " .. r.mp .. " of " .. r.maxmp .. " MP" end
		if not in_battle and not short then
			local voc = VOCATIONS[r.voc]
			if r.level then s = s .. ", level " .. r.level end
			if voc and voc ~= "" then s = s .. " " .. voc end
		end
		parts[#parts + 1] = s
	end
	say(table.concat(parts, ". "), true)
end


-- Each party record keeps the names of the equipment it is drawn with, in lower case, 0x30 bytes
-- apart starting at +0x534. Slot order seen in the game: body, legs, (2), feet, (4), weapon, shield.
-- Slots 2 and 4 were empty on every save tested; they are taken to be arms and head.
EQUIP_SLOTS = { { 5, "weapon" }, { 6, "shield" }, { 4, "head" }, { 0, "body" },
	{ 2, "arms" }, { 1, "legs" }, { 3, "feet" } }
local function say_equipment()
	local out = {}
	for _, r in ipairs(party_records()) do
		local worn = {}
		for _, slot in ipairs(EQUIP_SLOTS) do
			local item = clean(cstring(r.addr + 0x534 + slot[1] * 0x30, 0x30))
			if item ~= "" and printable(item) then worn[#worn + 1] = slot[2] .. " " .. item end
		end
		out[#out + 1] = r.name .. ": " .. (#worn > 0 and table.concat(worn, ", ") or "nothing equipped")
	end
	say(#out > 0 and table.concat(out, ". ") or "No party information.")
end

-- The equipment screen draws its list as pictures, so it is read here: the list control has a
-- recognisable shape (count, 1, 1, count, ..., cursor, then four pointers back into itself).
EQUIP_LIST = 0x0230FBB8
EQUIP_SCREEN_SLOTS = { { 5, "Weapon" }, { 6, "Shield" }, { 4, "Head" }, { 0, "Body" },
	{ 2, "Arms" }, { 1, "Legs" }, { 3, "Feet" }, { nil, "Accessory" } }
local equip_cursor = nil
local function list_control_ok(b, count)
	return u32(b) == count and u32(b + 0x20) == b + 8 and u32(b + 0x24) == b + 0xC
		and u32(b + 0x28) == b + 0x18 and u32(b + 0x2C) == b + 0x1C
end
EQUIP_SHOWN = 0x0230FB78          -- number of the item the top screen is showing
local equip_grid_item = nil
local function item_name(id)
	if id == 0xFFFF or id == 0 then return nil end
	local n = ITEM_NAMES[id]
	return n and (n:gsub("^%l", string.upper)) or ("item " .. id)
end
local equip_state, equip_due = nil, nil
------------------------------------------------------------------------------ shop screens --
-- Shops (and other screens built the same way) are laid out as a numbered list of boxes: text
-- boxes point at their words, number boxes hold a number (a price). The screen remembers which
-- box the cursor is on, so the script reads that box and the other boxes on the same line.
LAYOUT_PTR = 0x02108EE4
local lay_state, lay_pending, lay_since = nil, nil, 0
lay_base, lay_base_since = nil, 0
ls_cache, ls_table = {}, nil
function layout_string_raw(t, sid)
	local e, n = u32(t), u16(t + 4)
	if n > 2000 or not inram(e, n * 8) then return nil end
	for k = 0, n - 1 do
		if u16(e + k * 8) == sid then          -- the upper half of the id is sometimes junk
			local s = clean(cstring(u32(e + k * 8 + 4), 80))
			if s ~= "" and not s:match("^<") then return s end
			return nil
		end
	end
	return nil
end
-- (the words are kept while the table of them stays the same: where it is, how many, and a
-- sample of what is in it, checked once a frame, as every shop's table sits at the same place)
ls_sig, ls_sig_frame = nil, -1
local function layout_string(L, sid)
	local t = u32(L)
	if not inram(t, 8) then return nil end
	if t ~= ls_table then ls_cache, ls_table, ls_sig_frame = {}, t, -1 end
	if ls_sig_frame ~= frame then
		ls_sig_frame = frame
		local e, n = u32(t), u16(t + 4)
		local sig = e .. ":" .. n
		if n > 0 and n <= 2000 and inram(e, n * 8) then
			-- (16 entries spread through it: each one's id, and the first letters of its words)
			local h = 0
			for j = 0, 15 do
				local k = (j * (n - 1)) // 15
				local en = e + k * 8
				local sp = u32(en + 4)
				h = (h * 31 + u16(en) + (inram(sp, 8) and (u32(sp) + u32(sp + 4) * 3) or sp)) % 0x7FFFFFFF
			end
			sig = sig .. ":" .. h
		end
		if sig ~= ls_sig then ls_cache, ls_sig = {}, sig end
	end
	local c = ls_cache[sid]
	if type(c) == "string" then return c end
	if type(c) == "number" and frame - c < 30 then return nil end
	local v = layout_string_raw(t, sid)
	ls_cache[sid] = v or frame
	return v
end
local function layout_box(L, W, i)
	local a = W + 0x30 * i
	local v, fl = u32(a), u16(a + 0x12)
	local kind = fl >> 8
	if kind == 0xFA or kind == 0xAA then
		if inram(v, 1) then
			local s = clean(cstring(v, 80))
			if s ~= "" then return (s:gsub("^%l", string.upper)) end
		end
		local sid = u16(a + 0x0E)
		if sid ~= 0xFFFF then return layout_string(L, sid) end
	elseif (kind == 0xF8 or kind == 0xA8) and (fl & 0xFF) == 3 then
		return tostring(v)
	end
	return nil
end
-- The next fighter's command list can look exactly like the last one, so the menu reader
-- sees no change: say whose turn it is once the turn has moved on and held still.
battle_actor_since, battle_actor_seen = 0, nil
battle_actor_text, battle_actor_frame, battle_start_frame = nil, -1000, nil
function watch_battle_actor()
	if not in_battle() then battle_actor_said, battle_actor_seen, battle_start_frame, battle_fight_seen = nil, nil, nil, nil return end
	battle_start_frame = battle_start_frame or frame
	-- back at Fight / Examine / Flee: the first fighter's turn is news again
	if menu_raw_seen:find("<N=0>Fight</N>", 1, true) then battle_actor_said, battle_fight_seen = nil, true end
	if not battle_fight_seen and frame - battle_start_frame < 240 then return end
	-- the list left over from the last battle is not this battle's
	if last_menu_frame <= battle_start_frame or frame - last_menu_frame < 20 then return end
	if battle_phase() ~= 3 or not menu_raw_seen:find("<N=0>Attack</N>", 1, true) then return end
	local who = battle_actor_name()
	if who ~= battle_actor_seen then battle_actor_seen, battle_actor_since = who, frame return end
	if not who or who == battle_actor_said or frame - battle_actor_since < 8 then return end
	if frame - last_menu_spoken < 8 then return end
	local cursor = tonumber(menu_raw_seen:match("<CURSOR=(%d+)>") or "")
	local items, count = parse_menu(menu_raw_seen)
	pcall(mon_label_list, items, menu_raw_seen)
	local it = cursor and items[cursor]
	if not it then return end
	battle_actor_said = who
	battle_actor_text, battle_actor_frame = describe_item(it, cursor, count, items), frame
	last_menu_spoken = frame
	say(turn_text(who) .. battle_actor_text, true)
end

-- The "How many?" window (buying or selling several of an item) is part of the same layout as
-- the list under it: a box holding "How many?", then the number chosen and the total price.
-- The layout also lists its windows (+0x0C, count +0x10, 0x18 bytes each: the boxes in it +0,
-- window number +8, x y w h +0x0A, how many boxes +0x13). The windows on screen are kept in
-- slots of 0xE0 bytes after the window keeper (+0x30): width, height, x, y at +4 and the
-- window number at +0x20. While buying, a window under the list says how many each person
-- and the bag already hold: a name with a number on the same line.
qty = { W = nil, idx = nil, checked = -1000, said = nil, pending = nil, since = 0 }
function layout_windows(L)
	local t, n = u32(L + 0x0C), u16(L + 0x10)
	if n == 0 or n > 64 or not inram(t, n * 0x18) then return {} end
	local out = {}
	-- (the windows list their boxes by the boxes' ids, which are usually where they are in the
	-- list but not always: the Krak Pot's skip some, so turn them into places)
	local W, count = u32(L + 4), u16(L + 8)
	local at = nil
	if count > 0 and count < 400 and inram(W, count * 0x30) then
		for i = 0, count - 1 do
			local id = u16(W + 0x30 * i + 4)
			if id ~= i then at = at or {} end
			if at then break end
		end
		if at then for i = 0, count - 1 do at[u16(W + 0x30 * i + 4)] = i end end
	end
	for k = 0, n - 1 do
		local e = t + k * 0x18
		local list, c = u32(e), u8(e + 0x13)
		local boxes = {}
		if c > 0 and c < 64 and inram(list, c * 2) then
			for j = 0, c - 1 do
				local id = u16(list + j * 2)
				boxes[#boxes + 1] = at and at[id] or id
			end
		end
		out[#out + 1] = { id = u16(e + 8), x = u16(e + 0x0A), y = u16(e + 0x0C), w = u16(e + 0x0E), h = u16(e + 0x10), boxes = boxes }
	end
	return out
end
function window_open(L, win)
	local m = u32(L + 0x30)
	if not inram(m, 0xA4 + 16 * 0xE0) then return false end
	for k = 0, 15 do
		local sl = m + 0xA4 + k * 0xE0
		if u8(sl + 0x20) == (win.id & 0xFF) and u16(sl + 4) == win.w and u16(sl + 6) == win.h
			and u16(sl + 8) == win.x and u16(sl + 0x0A) == win.y then return true, u8(sl + 0x21) end
	end
	return false
end
-- (a screen can have more than one How many? window, such as the Krak Pot's: the one that is
-- open is the one)
function qty_find(L, W, count)
	-- (looked for again every second, or every sixth of a second while there is none)
	if qty.W ~= W or frame - qty.checked >= ((qty.list and #qty.list > 0) and 60 or 10) or not qty.list then
		qty.W, qty.checked, qty.list = W, frame, {}
		for i = 0, count - 1 do
			local a = W + 0x30 * i
			local k, sid = u16(a + 0x12) >> 8, u16(a + 0x0E)
			if (k == 0xFA or k == 0xAA) and sid ~= 0xFFFF and layout_string(L, sid) == "How many?" then
				local win = window_of(L, i)
				-- (a box no window lists: the list of windows is out of date)
				if not win then lw_cache.list = nil win = window_of(L, i) end
				if win then qty.list[#qty.list + 1] = { i = i, win = win } end
			end
		end
	end
	if #qty.list == 0 then qty.idx, qty.win = nil, nil return nil end
	local pick = qty.list[1]
	if #qty.list > 1 then
		for _, c in ipairs(qty.list) do if window_open(L, c.win) then pick = c break end end
	end
	qty.idx, qty.win = pick.i, pick.win
	return qty.idx
end
function qty_number(W, i)
	local a = W + 0x30 * i
	local k = u16(a + 0x12)
	if ((k >> 8) == 0xF8 or (k >> 8) == 0xFA or (k >> 8) == 0xA8 or (k >> 8) == 0xFC) and (k & 0xFF) == 3 then return u32(a) end
	return nil
end
-- "Retro 1, Bag 0": the rows of the other windows on screen that are a name and a number
-- (not the list the cursor is in, and not the How many? window itself)
function qty_held(L, W, count, sel, skip)
	local out = {}
	for _, w in ipairs(layout_windows(L)) do
		local mine = false
		for _, b in ipairs(w.boxes) do if b == sel or b == skip then mine = true end end
		local open, how = false, 0
		if not mine and #w.boxes > 1 then open, how = window_open(L, w) end
		-- (+0x21 bit 0x20: a window kept out of sight, such as the empty "Cannot Equip" one)
		-- (not the equipment comparison: the item's line already said that)
		if open then
			for _, i in ipairs(w.boxes) do
				local sid = u16(W + 0x30 * i + 0x0E)
				local t = sid ~= 0xFFFF and layout_string(L, sid) or nil
				if t == "Cannot Equip" or t == "Equipped" then open = false break end
			end
		end
		if open and how & 0x20 == 0 then
			local names, nums = {}, {}
			local held_win = false
			for _, i in ipairs(w.boxes) do
				if i < count and box_shown(W, i) then
					local a = W + 0x30 * i
					local n = qty_number(W, i)
					if n then nums[#nums + 1] = { u16(a + 6), u16(a + 8), n }
					elseif (u16(a + 0x12) >> 8) == 0xFA or (u16(a + 0x12) >> 8) == 0xAA then
						local t = layout_box(L, W, i)
						-- ("Number Held" is the window's title; "None Held" is a person's count)
						if t == "Number Held" then held_win = true
						elseif t == "None Held" then nums[#nums + 1] = { u16(a + 6), u16(a + 8), "none" }
						elseif t and t ~= "" then names[#names + 1] = { u16(a + 6), u16(a + 8), t } end
					end
				end
			end
			table.sort(names, function(x, y) return x[2] < y[2] end)
			for _, nm in ipairs(names) do
				local got = nil
				for _, nu in ipairs(nums) do
					if math.abs(nu[2] - nm[2]) <= 2 and nu[1] > nm[1] + 20 then got = nu[3] break end
				end
				out[#out + 1] = got and (nm[3] .. " " .. got) or (held_win and (nm[3] .. " none")) or nm[3]
			end
			-- (a shop's "Number Held" window with just the one number: how many you have in all)
			if held_win and #names == 0 and #nums >= 1 then
				local v = nums[1][3]
				out[#out + 1] = (v == 0 or v == "none") and "none" or tostring(v)
			end
		end
	end
	return out
end
-- true while the window is open (the list under it is then left alone)
function read_quantity(L, W, count, sel, keep)
	local i = qty_find(L, W, count)
	if not i or not window_open(L, qty.win) then
		if not keep then qty.said, qty.pending = nil, nil end
		return false
	end
	local n, total = nil, nil
	for j = i + 1, math.min(count - 1, i + 8) do
		local v = qty_number(W, j)
		if v then if not n then n = v elseif not total then total = v break end end
	end
	-- (the Krak Pot's number comes before the words, in the same window)
	if not n then
		for _, j in ipairs(qty.win.boxes) do
			local v = j < count and qty_number(W, j)
			if v then n = v break end
		end
	end
	if not n then return true end
	local line = tostring(n) .. (total and (", " .. total .. " gold") or "")
	if line == qty.said then qty.pending = nil return true end
	if line ~= qty.pending then qty.pending, qty.since = line, frame return true end
	if frame - qty.since < 3 then return true end
	local first = qty.said == nil
	qty.said, qty.pending = line, nil
	if first then
		local text = "How many? " .. line .. ". Up and down change it."
		-- (the Krak Pot: the list under it already says how many you have)
		local held = layout_box(L, W, 0) ~= "Krak Pot" and qty_held(L, W, count, sel, i) or {}
		if #held > 0 then text = text .. " Held: " .. table.concat(held, ", ") .. "." end
		say(text, true)
	else
		say(line, true)
	end
	return true
end

-- A box is drawn while it has a size and bit 0 of +0x2A is clear (the game hides the boxes
-- it does not need, such as "Cannot Equip" for someone who can).
function box_shown(W, i)
	local a = W + 0x30 * i
	return u16(a + 0x0A) ~= 0 and (u8(a + 0x2A) & 1) == 0
end
-- (kept while the layout stays the same. Every shop's layout sits at the same addresses, and a
-- list read while a layout was still being loaded is junk, so what is in the windows' table is
-- checked too, once a frame, not just where it is)
lw_cache = { L = nil, t = nil, list = nil, sig = nil, frame = -1 }
function layout_windows_sig(L)
	local t, n = u32(L + 0x0C), u16(L + 0x10)
	local W, count = u32(L + 4), u16(L + 8)
	local sig = t .. ":" .. n .. ":" .. W .. ":" .. count
	if n == 0 or n > 64 or not inram(t, n * 0x18) then return sig end
	local h = 0
	for k = 0, n - 1 do
		local e = t + k * 0x18
		h = (h * 31 + u32(e) + u8(e + 0x13) * 7 + u16(e + 8) * 13 + u16(e + 0x0A) * 17 + u16(e + 0x0C) * 19 + u16(e + 0x0E) * 23 + u16(e + 0x10) * 29) % 0x7FFFFFFF
	end
	return sig .. ":" .. h
end
function layout_windows_cached(L)
	local t = u32(L + 0x0C)
	if lw_cache.L == L and lw_cache.t == t and lw_cache.list and lw_cache.frame ~= frame then
		lw_cache.frame = frame
		if layout_windows_sig(L) ~= lw_cache.sig then lw_cache.list = nil end
	end
	if lw_cache.L ~= L or lw_cache.t ~= t or not lw_cache.list then
		lw_cache.L, lw_cache.t, lw_cache.list, lw_cache.sig, lw_cache.frame = L, t, layout_windows(L), layout_windows_sig(L), frame
	end
	return lw_cache.list
end
function window_of(L, i)
	for _, w in ipairs(layout_windows_cached(L)) do
		for _, b in ipairs(w.boxes) do if b == i then return w end end
	end
	return nil
end
-- The shop's comparison windows: while browsing, one line per person ("retro 40 > 45",
-- "hero Cannot Equip") under the name of the attribute; on the "Who?" list, one line for the
-- person the cursor is on. Read them as "Retro, Defence up 5, 40 to 45. Hero, cannot equip."
function compare_text(L, W, count, w)
	local items = {}
	local has_cannot = false
	for _, i in ipairs(w.boxes) do
		if i < count and box_shown(W, i) then
			local a = W + 0x30 * i
			local fl, sid = u16(a + 0x12), u16(a + 0x0E)
			local it = { x = u16(a + 6), y = u16(a + 8) }
			if (fl & 0xFF) == 3 and ((fl >> 8) & 0x0F) == 8 then it.num = u32(a)
			-- (a percentage, Evasion Chance on kung fu shoes, is a decimal: 0.5 to 3)
			elseif (fl & 0xFF) == 5 and ((fl >> 8) & 0x0F) == 8 then
				it.num = math.floor(string.unpack("<f", string.pack("<I4", u32(a))) * 10 + 0.5) / 10
				it.pct = true
			elseif ((fl >> 8) & 0x0F) == 0x0A then
				local named = sid ~= 0xFFFF and layout_string(L, sid) or nil
				if named == "Cannot Equip" then it.cannot, has_cannot = true, true
				elseif named == "Equipped" then it.equipped = true
				elseif named then it.label = named
				else it.name = layout_box(L, W, i) end
			end
			if it.num or it.cannot or it.equipped or it.label or it.name then items[#items + 1] = it end
		end
	end
	-- only the windows that can say "Cannot Equip" or "Equipped" are comparisons
	local can_say = false
	for _, i in ipairs(w.boxes) do
		local sid = u16(W + 0x30 * i + 0x0E)
		local t = sid ~= 0xFFFF and layout_string(L, sid) or nil
		if t == "Cannot Equip" or t == "Equipped" then can_say = true break end
	end
	if not can_say then return nil end
	table.sort(items, function(p, q) if p.y ~= q.y then return p.y < q.y end return p.x < q.x end)
	local rows, row = {}, nil
	for _, it in ipairs(items) do
		if not row or math.abs(it.y - row.y) > 2 then row = { y = it.y, nums = {} } rows[#rows + 1] = row end
		if it.num then row.nums[#row.nums + 1] = it.num end
		if it.pct then row.pct = true end
		if it.cannot then row.cannot = true end
		if it.equipped then row.equipped = true end
		if it.label then row.label = it.label end
		if it.name then row.name = it.name end
	end
	local stat, out = nil, {}
	for _, r in ipairs(rows) do
		if #r.nums == 0 and not r.cannot and not r.equipped then
			if r.label and not stat then stat = r.label end
		else
			local t
			if r.cannot then t = "cannot equip"
			elseif r.equipped then t = "already equipped"
			elseif #r.nums >= 2 then
				local d = r.nums[2] - r.nums[1]
				local function f(v) return (string.format("%.1f", v):gsub("%.0$", "")) .. (r.pct and "%" or "") end
				t = (stat and (stat .. " ") or "") .. (d > 0 and ("up " .. f(d)) or d < 0 and ("down " .. f(-d)) or "no change")
					.. ", " .. f(r.nums[1]) .. " to " .. f(r.nums[2])
			end
			if t then out[#out + 1] = (r.name and (r.name .. ", ") or "") .. t end
		end
	end
	if #out == 0 then return nil end
	return table.concat(out, ". "), out
end
-- the comparison on show next to the list the cursor is in
function open_slots(L)
	local m, out = u32(L + 0x30), {}
	if not inram(m, 0xA4 + 16 * 0xE0) then return out end
	for k = 0, 15 do
		local sl = m + 0xA4 + k * 0xE0
		local id = u8(sl + 0x20)
		if id ~= 0xFF and (u8(sl + 0x21) & 0x20) == 0 then
			out[#out + 1] = { id = id, w = u16(sl + 4), h = u16(sl + 6), x = u16(sl + 8), y = u16(sl + 0x0A) }
		end
	end
	return out
end
function shop_compare(L, W, count, selwin)
	local slots = open_slots(L)
	for _, w in ipairs(layout_windows_cached(L)) do
		if w ~= selwin and #w.boxes > 2 then
			local open = false
			for _, sl in ipairs(slots) do
				if sl.id == (w.id & 0xFF) and sl.w == w.w and sl.h == w.h and sl.x == w.x and sl.y == w.y then open = true break end
			end
			if open then
				local t, rows = compare_text(L, W, count, w)
				if t then return t, rows end
			end
		end
	end
	return nil
end

EQUIP_POPUP = { Equip = true, Move = true, Discard = true, Cancel = true }
layout_box_g = function(...) return layout_box(...) end
-- What is in the Krak Pot (Try Your Luck): three slots of an item and how many, found from a
-- table of pointers that stays put. Said when it changes, after the game's "... added to the pot!"
POT_PTRS = 0x02380814
pot_sig, pot_check = nil, 0
function pot_slots()
	local b = u32(POT_PTRS)
	if not inram(b, 0x100) then return nil end
	b = b + 0xBC
	local out = {}
	for k = 0, 2 do
		local id, n = u16(b + 2 * k), u8(b + 0x14 + k)
		if id ~= 0xFFFF and id ~= 0 and n > 0 and n < 100 then
			if not ITEM_NAMES[id] then return nil end       -- not the pot after all
			out[#out + 1] = { id = id, n = n }
		end
	end
	return out
end
function pot_text(slots)
	if #slots == 0 then return "The pot is empty." end
	local parts = {}
	for _, s in ipairs(slots) do parts[#parts + 1] = ITEM_NAMES[s.id] .. " " .. s.n end
	return "In the pot: " .. table.concat(parts, ", ") .. "."
end
local function watch_pot(L, W)
	if frame < pot_check then return end
	pot_check = frame + 6
	if layout_box(L, W, 0) ~= "Krak Pot" then pot_sig = nil return end
	local slots = pot_slots()
	if not slots then return end
	local sig = ""
	for _, s in ipairs(slots) do sig = sig .. s.id .. "x" .. s.n .. ";" end
	if pot_sig and sig ~= pot_sig then queue(pot_text(slots)) end
	pot_sig = sig
end
function access_shop_base(L, id)
	local shop = u32(0x021D840C)
	if not inram(shop, 0x8A0) then return end
	local layout = u32(shop + 0x89C)
	if layout ~= L then return end
	local card = shop + 0x3C
	if u8(card + 0x776) ~= 1 or u16(card + 0x770) ~= id or u16(card + 0x772) ~= id then
		return
	end
	-- A nonnegative member index switches the card to character comparison.
	if u8(card + 0x77A) < 0x80 then return {} end
	local record = u32(card + 0x4C)
	if not inram(record, 0x1A) or u16(record + 0x18) ~= id then return end
	local stats = u32(record)
	if not inram(stats, 0x18) then return {} end
	local labels = u32(0x021FF9F4)
	if not inram(labels, 8) then return end
	local count, entries = u16(labels) & 0xFFF, u32(labels + 4)
	if count == 0 or not inram(entries, count * 8) then return end
	local rows = {}
	for group = 0, 3 do
		local packed = u32(stats + 8 + group * 4)
		for field = 0, 2 do
			local index = group * 3 + field
			local value = (packed >> (field * 10)) & 0x3FF
			local percent = index >= 2 and index <= 4
			if value ~= 0 and index ~= 5 then
				local lo, hi, id, label = 0, count - 1, 12 + index
				while lo <= hi do
					local mid = (lo + hi) // 2
					local entry = entries + mid * 8
					local label_id = u16(entry)
					if label_id == id then
						local pointer = u32(entry + 4)
						if inram(pointer) then label = clean(cstring(pointer, 48)) end
						break
					elseif label_id < id then lo = mid + 1
					else hi = mid - 1 end
				end
				if not label or label == "" then return end
				local number = percent and value / 10 or value >= 512 and value - 1024 or value
				rows[#rows + 1] = "Base " .. label:lower() .. " " .. string.format("%.10g",number) .. (percent and "%" or "")
				if #rows == 4 then return rows end
			end
		end
	end
	return rows
end

function access_shop_item_review(L, W, selection, name, extra, comparison)
	local shop = u32(0x021D840C)
	if not inram(shop, 0x8A0) or u32(shop + 0x89C) ~= L then return end
	local id = ITEM_ID_BY_NAME and ITEM_ID_BY_NAME[name:lower()]
	if not id then item_desc_of(name) id = ITEM_ID_BY_NAME and ITEM_ID_BY_NAME[name:lower()] end
	if not id then return end
	local rows = {name}
	local desc = item_desc_of(name)
	if desc and desc ~= "" then rows[#rows + 1] = desc end
	for i, entry in ipairs(extra) do
		local value = entry[2]
		rows[#rows + 1] = value:match("^%d+$") and (i == 1 and value .. " gold" or value .. " held") or value
	end
	for _, row in ipairs(access_shop_base(L,id) or {}) do rows[#rows + 1] = row end
	if comparison then
		rows[#rows + 1] = "Character comparison"
		for _, row in ipairs(comparison) do rows[#rows + 1] = row end
	end
	ACCESS_ITEM_DETAILS:publish("shop", string.pack("<I4I4I2I2", L, W, selection, id), rows, frame)
end
local function read_layout()
	local p = u32(LAYOUT_PTR)
	if p == 0 or not inram(p, 0x40) then lay_state = nil return end
	local p0 = p
	-- two layouts can be up at once (a list below, details above): the pointer follows the one
	-- drawn last, which may have no cursor. Then use the last one that had a cursor.
	local fallback_ok, using_fallback = true, false
	if u16(p - 4 + 0x36) == 0xFFFF and not lay_good then lay_good = 0x02389268 end   -- where the list usually is
	if u16(p - 4 + 0x36) == 0xFFFF and fallback_ok and lay_good and lay_good ~= p and inram(lay_good, 0x40) then
		local g = lay_good - 4
		local gs, gn = u16(g + 0x36), u16(g + 8)
		if gs ~= 0xFFFF and gn > 0 and gn < 1000 and inram(u32(g + 4), gn * 0x30) then p, using_fallback = lay_good, true end
	end
	local L = p - 4
	local W, count, sel = u32(L + 4), u16(L + 8), u16(L + 0x36)
	if sel ~= 0xFFFF then lay_good, lay_good_frame = p, frame end
	if count == 0 or count > 1000 or not inram(W, count * 0x30) then return end
	pcall(watch_pot, L, W)
	-- the How many? window: in this layout, or in the list's, when the layout drawn last is
	-- the item's details on the top screen (as it is in a shop once you pick something to buy)
	local q = read_quantity(L, W, count, sel, true)
	if not q and lay_good and lay_good ~= p and inram(lay_good, 0x40) then
		local g = lay_good - 4
		local gW, gn = u32(g + 4), u16(g + 8)
		if gn > 0 and gn < 1000 and inram(gW, gn * 0x30) then q = read_quantity(g, gW, gn, u16(g + 0x36), true) end
	end
	-- (and the layout drawn last, when the list's was used instead of it)
	if not q and p0 ~= p then
		local g = p0 - 4
		local gW, gn = u32(g + 4), u16(g + 8)
		if gn > 0 and gn < 1000 and inram(gW, gn * 0x30) then q = read_quantity(g, gW, gn, u16(g + 0x36), true) end
	end
	if q then return end
	qty.said, qty.pending = nil, nil
	-- the cursor holds a box's id (+4), which is usually, but not always, its place in the array
	if sel >= count or u16(W + 0x30 * sel + 4) ~= sel then
		local found = nil
		for i = 0, count - 1 do if u16(W + 0x30 * i + 4) == sel then found = i break end end
		if not found then return end
		sel = found
	end
	-- a new message (the shopkeeper speaking again) means the same menu is news again
	-- (but not the list you just left, which stays in memory for a moment while the menu comes back)
	if lay_serial ~= dialogue_serial and not using_fallback then lay_serial, lay_skip, lay_state, lay_rearm = dialogue_serial, lay_state, nil, frame end
	local text = layout_box(L, W, sel)
	-- (a recipe you have not learnt yet, "???" in the Alchenomicon: a box of its own kind)
	if not text and (u16(W + 0x30 * sel + 0x12) >> 8) == 0x3A and (u16(W + 0x30 * sel + 0x12) & 0xFF) == 0x04 then text = "not found yet" end
	if not text then return end
	local a = W + 0x30 * sel
	local sx, sy = u16(a + 6), u16(a + 8)
	-- the boxes of one list are chained together: count them for "2 of 6"
	local first, guard = a, 0
	while guard < 60 do
		local pv = u32(first + 0x18)
		if not inram(pv, 0x30) or (pv - W) % 0x30 ~= 0 then break end
		first, guard = pv, guard + 1
	end
	local pos, total, it, last = 0, 0, first, sel
	local popup_like = true
	guard = 0
	while it and guard < 60 do
		local id = (it - W) // 0x30
		if id > last then last = id end
		local bt = layout_box(L, W, id)
		-- (a row not drawn now keeps its old words: the Krak Pot's ingredient lists)
		if bt and (it == a or box_shown(W, id)) then
			total = total + 1
			if it == a then pos = total end
			if not EQUIP_POPUP[bt] then popup_like = false end
		end
		local nx = u32(it + 0x1C)
		if not inram(nx, 0x30) or (nx - W) % 0x30 ~= 0 then break end
		it, guard = nx, guard + 1
	end
	-- the boxes on this line that belong to it (a price, how many you have): they come right
	-- after the list. Only lists of names have them.
	local extra = {}
	-- (only boxes in the same window: another window can have a line at the same height)
	local selwin = window_of(L, sel)
	local inwin = nil
	if selwin then inwin = {} for _, b in ipairs(selwin.boxes) do inwin[b] = true end end
	if u16(a + 0x12) == 0xFA04 or (u16(a + 0x12) >> 8) == 0xAA then
		for i = last + 1, math.min(count - 1, last + 45) do
			local b = W + 0x30 * i
			local bx, by = u16(b + 6), u16(b + 8)
			if math.abs(by - sy) <= 1 and bx >= sx + 30 and box_shown(W, i) and (not inwin or inwin[i]) then
				local t = layout_box(L, W, i)
				if t then extra[#extra + 1] = { bx, t } end
			end
		end
	end
	local shop = layout_string(L, 5) == "Buy"
	table.sort(extra, function(x, y) return x[1] < y[1] end)
	if text:match("^%?%?%?+$") then text = "not found yet" end      -- a monster or item not seen yet
	local line = text
	-- in a shop, what kind of weapon or gear it is ("oak staff, wand, 120 gold")
	if shop then
		local kind = item_kind_of(text)
		if kind then line = line .. ", " .. kind end
	end
	for k, e in ipairs(extra) do
		local t = e[2]
		if shop and t:match("^%d+$") then t = t .. (k == 1 and " gold" or " held") end
		if not shop and t:match("^%d+$") and layout_box(L, W, 0) == "Krak Pot" then t = "you have " .. t end
		line = line .. ", " .. t
	end
	line = line:gsub("Lv%.,%s*(%d+)", "level %1")
	-- the comparison is redrawn a few frames after the cursor moves: until then it still shows
	-- the last item, so wait for it before saying the line
	local compare, comparison_rows
	if shop then
		if line ~= lay_base then lay_base, lay_base_since = line, frame end
		if frame - lay_base_since < 10 then return end
		compare, comparison_rows = shop_compare(L, W, count, selwin)
		access_shop_item_review(L, W, sel, text, extra, comparison_rows)
	end
	-- the little Equip / Move / Discard / Cancel list on the equipment screen stays in memory
	-- after it closes, and the list of who to equip then moves its old cursor
	if total == 4 and popup_like then
		if not equip_popup_open and frame - (equip_popup_arm or -1000) < 60 then equip_popup_open = true end
		if not equip_popup_open then
			local w = equip_who_items and equip_who_items[pos - 1]
			if not w then return end
			line = w.text
		end
	end
	if total > 1 then line = line .. ", " .. pos .. " of " .. total end
	-- the page, when the list has more than one ("1 / 3" under it, two numbers side by side in
	-- the same window: the Krak Pot's ingredients)
	if inwin and total >= 1 then
		local maxy, it2, g2 = sy, first, 0
		while it2 and g2 < 60 do
			maxy = math.max(maxy, u16(it2 + 8))
			local nx = u32(it2 + 0x1C)
			if not inram(nx, 0x30) or (nx - W) % 0x30 ~= 0 then break end
			it2, g2 = nx, g2 + 1
		end
		local nums = {}
		for i in pairs(inwin) do
			local b = W + 0x30 * i
			if i < count and u16(b + 0x12) == 0xF803 and box_shown(W, i) and u16(b + 8) > maxy + 5 then
				nums[#nums + 1] = { x = u16(b + 6), y = u16(b + 8), v = u32(b) }
			end
		end
		if #nums == 2 and math.abs(nums[1].y - nums[2].y) <= 1 and math.abs(nums[1].x - nums[2].x) <= 12 then
			table.sort(nums, function(p, q) return p.x < q.x end)
			local pg, pgs = nums[1].v, nums[2].v
			if pgs > 1 and pg >= 1 and pg <= pgs and pgs < 100 then line = line .. ", page " .. pg .. " of " .. pgs end
		end
	end
	-- a list in two columns read across, each column chained on its own (the Alchenomicon:
	-- Strong medicine beside the first recipe, then Special medicine, Superior medicine ...,
	-- with "???" for the ones not learnt yet): count along the rows over the whole grid, and say
	-- the page
	do
		local f0 = u16(a + 0x12)
		if (f0 & 0xFF) == 0x04 and ((f0 >> 8) == 0xFA or (f0 >> 8) == 0x3A) then
			-- this box's column (its chain), and the columns that start level with it
			local function fam(b) local f = u16(b + 0x12) return (f & 0xFF) == 0x04 and ((f >> 8) == 0xFA or (f >> 8) == 0x3A) end
			local function chain_from(b)
				local out, g = {}, 0
				while b and inram(b, 0x30) and (b - W) % 0x30 == 0 and g < 60 do
					out[#out + 1] = b
					local nx = u32(b + 0x1C)
					if nx == 0 then break end
					b, g = nx, g + 1
				end
				return out
			end
			local head, g = a, 0
			while g < 60 do
				local pv = u32(head + 0x18)
				if pv == 0 or not inram(pv, 0x30) or (pv - W) % 0x30 ~= 0 then break end
				head, g = pv, g + 1
			end
			local cells, ncol = {}, 0
			local hy = u16(head + 8)
			-- (the columns of one grid have the same row spacing: the Alchenomicon's grid stays in
			-- memory behind Try Your Luck's single list, level with it)
			local function spacing(ch) return ch[2] and (u16(ch[2] + 8) - u16(ch[1] + 8)) or nil end
			local sp = spacing(chain_from(head))
			for i = 0, count - 1 do
				local b = W + 0x30 * i
				-- (a list that is not drawn now has boxes of no width)
				local ch = (fam(b) and u32(b + 0x18) == 0 and u32(b + 0x1C) ~= 0 and math.abs(u16(b + 8) - hy) <= 3 and u16(b + 0x0A) > 0) and chain_from(b) or nil
				local spb = ch and spacing(ch)
				if ch and sp and spb and math.abs(spb - sp) <= 1 then
					ncol = ncol + 1
					for _, c in ipairs(ch) do
						cells[#cells + 1] = { i = (c - W) // 0x30, x = u16(c + 6), y = u16(c + 8) }
					end
				end
			end
			if ncol >= 2 and #cells >= 4 then
				table.sort(cells, function(p, q) if math.abs(p.y - q.y) > 3 then return p.y < q.y end return p.x < q.x end)
				local at = 0
				for k, c in ipairs(cells) do if c.i == sel then at = k end end
				if at > 0 then
					line = text
					for _, e in ipairs(extra) do line = line .. ", " .. e[2] end
					line = line .. ", " .. at .. " of " .. #cells
					-- (a recipe: what it takes, and what you have of it)
					if text ~= "not found yet" and not (access_visible_alchemy_card and access_alchemy_book()) then
						local okr, rt = pcall(recipe_text, text)
						if okr and rt then line = line .. ". " .. rt end
					end
					local pg, pgs = nil, nil
					for i = 0, count - 1 do
						local b = W + 0x30 * i
						if u16(b + 0x12) == 0xF803 and u16(b + 8) > 110 and (not inwin or inwin[i]) then
							if not pg then pg = u32(b) else pgs = u32(b) end
						end
					end
					if pg and pgs and pgs > 1 then line = line .. ", page " .. pg .. " of " .. pgs end
				end
			end
		end
	end
	-- the Defeated Monster List's first choice (View All Monsters / View By Family): say how
	-- complete the list is, once (the numbers are boxes of kind 0xFA03 beside the words)
	if text:match("^View ") and layout_string(L, 2) == "Defeated Monster List Completion:" and MON_HEAD_SAID ~= W then
		MON_HEAD_SAID = W
		local nums = {}
		for i = 0, math.min(count - 1, 12) do
			local b = W + 0x30 * i
			if u16(b + 0x12) == 0xFA03 then nums[#nums + 1] = { y = u16(b + 8), v = u32(b) } end
		end
		table.sort(nums, function(p, q) return p.y < q.y end)
		if nums[1] and nums[2] then
			line = "Defeated Monster List, " .. nums[1].v .. " percent complete, " .. nums[2].v .. " kinds of monster defeated. " .. line
		end
	end
	-- the Defeated Monster List is two columns read across (Slime, Cruelcumber, Teeny sanguini
	-- ...): count along the rows, and say the page (its "1 / 3" at the bottom)
	if layout_string(L, 0x17) == "Defeated Monster List" and u16(a + 0x12) == 0xFA02 then
		local names = {}
		for i = 0, count - 1 do
			local b = W + 0x30 * i
			if u16(b + 0x12) == 0xFA02 and u16(b + 0x0E) == 0 and u16(b + 0x0A) > 0 then names[#names + 1] = { i = i, x = u16(b + 6), y = u16(b + 8) } end
		end
		table.sort(names, function(p, q) if math.abs(p.y - q.y) > 3 then return p.y < q.y end return p.x < q.x end)
		local at = 0
		for k, nb in ipairs(names) do if nb.i == sel then at = k end end
		local pg, pgs = nil, nil
		for i = 0, count - 1 do
			local b = W + 0x30 * i
			if u16(b + 0x12) == 0xF803 and u16(b + 8) > 110 then
				if not pg then pg = u32(b) else pgs = u32(b) end
			end
		end
		if at > 0 then
			line = (text:match("^%?%?%?+$") and "not found yet" or text) .. ", " .. at .. " of " .. #names
			if pg and pgs and pgs > 1 then line = line .. ", page " .. pg .. " of " .. pgs end
		end
	end
	-- its View By Family: three columns of families, read across, with how many of that family
	-- you have defeated (the number beside "... Family Monsters Defeated:")
	if layout_string(L, 0x17) == "Defeated Monster List" and text:match(" Family$") then
		local fams = {}
		for i = 0, count - 1 do
			local b = W + 0x30 * i
			local t = layout_box(L, W, i)
			-- (not the tab over a family's list or "View By Family" at the top: those sit higher)
			if t and t:match(" Family$") and u16(b + 0x12) == u16(a + 0x12) and u16(b + 8) > 5 and t ~= "View By Family" then fams[#fams + 1] = { i = i, x = u16(b + 6), y = u16(b + 8) } end
		end
		table.sort(fams, function(p, q) if math.abs(p.y - q.y) > 3 then return p.y < q.y end return p.x < q.x end)
		local at = 0
		for k, f in ipairs(fams) do if f.i == sel then at = k end end
		local got = nil
		for i = 0, math.min(count - 1, 12) do
			local b = W + 0x30 * i
			if u16(b + 0x12) == 0xFA03 and u16(b + 8) == 13 then got = u32(b) end
		end
		if at > 0 then line = text .. (got and (", " .. got .. " defeated") or "") .. ", " .. at .. " of " .. #fams end
	end
	if compare then line = line .. ". " .. (compare:gsub("^%l", string.upper)) end
	-- (two entries can read the same, "not found yet" in both columns of the monster list: the
	-- box the cursor is on tells them apart)
	local key = line .. "#" .. sel
	if key == lay_state then lay_pending = nil return end
	-- (just started or reloaded: a menu's boxes stay in memory after it closes, so the last shop's
	-- "Buy" would be said out in the street; take what is there as already said)
	if frame < 40 then lay_state, lay_pending = key, nil return end
	-- the list fills in over a few frames: wait until it holds still
	if key ~= lay_pending then lay_pending, lay_since = key, frame return end
	if frame - lay_since < 4 then return end
	-- the same line as before the shopkeeper spoke: wait a moment in case it is the old list
	if key == lay_skip and frame - lay_rearm < 90 then return end
	lay_skip = nil
	lay_state, lay_pending = key, nil
	-- (the description that goes with this item: any other item's description seen in the
	-- next moments is the last one's, still in its box)
	local okd, dsc = pcall(item_desc_of, text)
	LAYOUT_MOVE = { at = frame, prev = LAST_PLAIN_T, desc = okd and dsc and clean_text_g(dsc) or nil }
	if frame - last_dialogue_frame < 5 then queue(line) else say(line, true) end
	local dsc = item_desc_of(text)
	if dsc then queue(dsc) end
	-- the Defeated Monster List: the monster's page on the other screen comes after its name
	if layout_string(L, 0x17) == "Defeated Monster List" and text ~= "not found yet" then
		MON_DETAIL = { name = text, until_frame = frame + 90 }
	end
end

-- A monster's page in the Defeated Monster List (the other screen) is a run of small boxes of
-- 0x14 bytes: an id (+4), the kind (+6: 0xFA01 words, 0xF802 a number), x, y, and the value or
-- the words (+0x10). 0x15 the name, 0x16 the family, 0x17 experience, 0x18 gold, 0x19 how many
-- defeated, 0x1C how many of the first item dropped, 0x20 and 0x21 where it lives. The names of
-- the items and the description sit in a block that points 0x84 bytes past itself.
mon_page = { boxes = nil }
function mon_page_boxes()
	local function ok(b)
		return inram(b, 0x14 * 20) and u16(b + 4) == 0x15 and u16(b + 6) == 0xFA01 and u16(b + 0x18) == 0x16 and u16(b + 0x2C) == 0x17 and u16(b + 0x2E) == 0xF802
	end
	if mon_page.boxes and ok(mon_page.boxes) then return mon_page.boxes end
	mon_page.boxes = nil
	if not mainmemory.read_string then return nil end
	local from, len = 0x02380000, 0x60000
	local raw = mainmemory.read_string(from - BASE, len)
	local i = 1
	while true do
		local j = raw:find("\x15\x00\x01\xFA", i, true)
		if not j then break end
		local b = from + j - 1 - 4
		if ok(b) then mon_page.boxes = b return b end
		i = j + 1
	end
	return nil
end
function mon_page_box(b, id)
	for k = -2, 22 do
		local a = b + k * 0x14
		if u16(a + 4) == id then return a end
	end
	return nil
end
function mon_page_text()
	local b = mon_page_boxes()
	if not b then return nil end
	local function num(id) local a = mon_page_box(b, id) return a and u32(a + 0x10) or nil end
	local function str(id)
		local a = mon_page_box(b, id)
		local p = a and u32(a + 0x10)
		if p and inram(p, 1) then local t = clean(cstring(p, 60)) return t ~= "" and t or nil end
		return nil
	end
	local name = str(0x15)
	if not name then return nil end
	local parts = {}
	local fam = str(0x16)
	if fam then parts[#parts + 1] = fam end
	local e, g, d = num(0x17), num(0x18), num(0x19)
	if e then parts[#parts + 1] = "experience " .. e end
	if g then parts[#parts + 1] = "gold " .. g end
	if d then parts[#parts + 1] = "defeated " .. d end
	-- the block with the item names and the description
	local item, desc
	if find_selfptr then
		for _, x in ipairs(find_selfptr(0x02380000, 0x40000, 0x84, 64)) do
			local dp = u32(x + 0x0C)
			if inram(dp, 4) then
				local t = clean(cstring(dp, 300))
				if #t > 20 and t:match("%a%a%a") then
					local ip = u32(x + 4)
					if inram(ip, 1) then item = clean(cstring(ip, 40)) end
					desc = t
					break
				end
			end
		end
	end
	if item and item ~= "" then parts[#parts + 1] = "drops " .. item .. " " .. (num(0x1C) or 0) end
	-- where it lives: the names are packed one after another, so a second one that does not
	-- follow straight on from the first is left over from another monster
	local h1a, h2a = mon_page_box(b, 0x20), mon_page_box(b, 0x21)
	local h1 = str(0x20)
	if h1 then
		local haunt = "found in " .. h1
		local p1, p2 = h1a and u32(h1a + 0x10), h2a and u32(h2a + 0x10)
		local h2 = str(0x21)
		if h2 and p1 and p2 == p1 + #cstring(p1, 60) + 1 then haunt = haunt .. " and " .. h2 end
		parts[#parts + 1] = haunt
	end
	local line = table.concat(parts, ", ") .. "."
	if desc then line = line .. " " .. desc end
	return name, line
end
function watch_mon_page()
	if not MON_DETAIL then return end
	if frame > MON_DETAIL.until_frame then MON_DETAIL = nil return end
	if frame % 4 ~= 0 then return end
	local ok, name, line = pcall(mon_page_text)
	if ok and name and name:lower() == MON_DETAIL.name:lower() then
		MON_DETAIL = nil
		queue(line)
	end
end


------------------------------------------------------------------------------ record screens -
-- Battle Records (the item list and the like) are built from small "element" objects chained
-- together in memory: text boxes (function 0x021FE708) and cursor lists (function 0x021FE80C).
-- A list keeps the ids of the text boxes it moves over (+0x20 array, +0x24 count, +0x28 cursor).
-- A text box has its text at +0x20, or the number of a string in the screen's string table at
-- +0x38. The screen's string table is pointed to from 0x02108DC0.
UI_LIST_FN, UI_TEXT_FN, UI_STRINGS = 0x021FE80C, 0x021FE708, 0x02108DC0
UI_NUM_FN = 0x021FF078      -- a number box: its value at +0x2C
UI_GROUP_FN = 0x021FE604    -- a group of boxes: hidden while +0x0C has 8 set
-- DQVC (Sellma's shop): the six items' names are boxes 300-305, their prices 324-329 and how
-- many are left 318-323; box group 23 compares equipment for the party (names 450-453, now
-- 454-457, with it 458-461), group 28 says how many each holds (names 479-482 and the bag 483,
-- counts 484-488); 201 is your gold
function ui_shown(e) return e and (u32(e + 0x0C) & 8) == 0 end
function ui_num(id) local e = ui.nums and ui.nums[id] return (e and ui_shown(e)) and u32(e + 0x2C) or nil end
function dqvc_extra(line)
	if not (ui.texts[300] and ui.nums and ui.nums[324] and ui.nums[318]) then return nil end
	local nm = line:match("^([^,]+), (%d+) of %d+$")
	if not nm then return nil end
	local k = nil
	for i = 0, 5 do
		local t = ui_text(ui.texts[300 + i])
		if t and t == nm then k = i break end
	end
	if not k then return nil end
	local out = {}
	local price, left = ui_num(324 + k), ui_num(318 + k)
	if price then out[#out + 1] = price .. " gold" end
	if left then out[#out + 1] = left .. " left" end
	DQVC_K = k
	return #out > 0 and table.concat(out, ", ") or nil
end
-- the attribute equipment changes, from its number: weapons (20000-20999) Attack; shields
-- (21000-21999) and armour (12000-17999) Defence; accessories (18000-) vary
function equip_stat(name)
	if not name then return nil end
	local lname = name:lower()
	for id, n in pairs(ITEM_NAMES) do
		if n == lname then
			if id >= 20000 and id < 21000 then return "Attack" end
			if (id >= 21000 and id < 22000) or (id >= 12000 and id < 18000) then return "Defence" end
			return nil
		end
	end
	return nil
end
-- after the item: the comparison for equipment, or how many each person holds
function dqvc_detail()
	local parts = {}
	if ui_shown(ui.groups[23]) then
		local st = DQVC_K and equip_stat(ui_text(ui.texts[300 + DQVC_K]))
		if st then parts[#parts + 1] = st end
		for m = 0, 3 do
			local who = ui_text(ui.texts[450 + m])
			local a, b = ui_num(454 + m), ui_num(458 + m)
			if who and a and b then
				local d = b - a
				parts[#parts + 1] = who .. ", " .. (d > 0 and ("up " .. d) or d < 0 and ("down " .. -d) or "no change") .. ", " .. a .. " to " .. b
			elseif who then
				parts[#parts + 1] = who .. ", cannot equip"
			end
		end
	end
	if ui_shown(ui.groups[28]) then
		local held = {}
		for m = 0, 3 do
			local who = ui_text(ui.texts[479 + m])
			local c = ui_num(484 + m)
			if who then held[#held + 1] = who .. " " .. (c and c > 0 and c or "none") end
		end
		local bag = ui_num(488)
		held[#held + 1] = "bag " .. ((bag and bag > 0) and bag or "none")
		if #held > 0 then parts[#parts + 1] = "Held: " .. table.concat(held, ", ") end
	end
	return #parts > 0 and (table.concat(parts, ". ") .. ".") or nil
end
ui = { lists = {}, texts = {}, table = nil, focus = nil, said = {}, checked = -1000 }
ui_cache, ui_cache_table = {}, nil
function ui_string(sid)
	local h = u32(UI_STRINGS)
	if h ~= ui_cache_table then ui_cache, ui_cache_table = {}, h end
	-- found strings are kept; a miss is only trusted for a second (the table may still be loading)
	local c = ui_cache[sid]
	if type(c) == "string" then return c end
	if type(c) == "number" and frame - c < 60 then return nil end
	local v = ui_string_raw(sid, h)
	ui_cache[sid] = v or frame
	return v
end
function ui_string_raw(sid, h)
	if not inram(h, 8) then return nil end
	local e, n = u32(h), u16(h + 4)
	if n > 500 or not inram(e, n * 8) then return nil end
	for k = 0, n - 1 do
		if u16(e + k * 8) == sid then
			local s = clean(cstring(u32(e + k * 8 + 4), 100))
			return s ~= "" and s or nil
		end
	end
	return nil
end
function ui_text(e)
	if not e or u32(e) ~= UI_TEXT_FN then return nil end
	local p = u32(e + 0x20)
	if inram(p, 1) then
		local s = clean(cstring(p, 100))
		if s:match("^%?%?%?+$") then return "not found yet" end      -- a monster or item not seen yet
		if s ~= "" then return (s:gsub("^%l", string.upper)) end
		return nil
	end
	local s = ui_string(u16(e + 0x38))
	if s and s:match("^%?%?%?+$") then return "not found yet" end
	-- (the Quest List's first screen: its two choices have no words the table gives)
	if not s and rec and rec.active then s = QUEST_UI_SIDS[u16(e + 0x38)] end
	return s
end
function ui_scan()
	ui.lists, ui.texts, ui.focus = {}, {}, nil
	local from, len = 0x02380000, 0x40000
	-- (the title screen keeps its lists lower down, such as "Load quick save data. / Cancel":
	-- with the PC version's quick search, look there too)
	if FAST_MEM and cstring(MAPCODE, 12) == "" and u32(PLAYER_PTR) == 0 then from, len = 0x02300000, 0x100000 end
	local head = nil
	if FAST_MEM then
		ui.lists = find_words(from, len, UI_LIST_FN)
	else
	for off = 0, len - 4096, 4096 do
		-- a little at a time: this runs over several frames so the game does not stutter
		if off > 0 and coroutine.isyieldable() then coroutine.yield() end
		local t = read_bytes(from + off, 4096)
		for i = 1, #t - 3, 4 do
			if t[i + 3] == 0x02 and t[i + 2] == 0x1F and t[i + 1] == 0xE8 and t[i] == 0x0C then
				ui.lists[#ui.lists + 1] = from + off + i - 1
			end
		end
	end
	end
	-- (a list left over from the last screen has had its links and count cleared)
	local live = {}
	for _, o in ipairs(ui.lists) do
		if u16(o + 0x24) > 0 and (u32(o + 0x14) ~= 0 or u32(o + 0x18) ~= 0) then live[#live + 1] = o end
	end
	ui.lists = live
	if #ui.lists == 0 then return end
	-- walk back along the chain from the first list to its first box
	local e, guard = ui.lists[1], 0
	while inram(e, 0x40) and guard < 400 do
		head = e
		local pv = u32(e + 0x14)
		if not inram(pv, 0x40) then break end
		e, guard = pv, guard + 1
	end
	ui.head = head
	-- the screen keeps a pointer to the chain's first box; 0x98 bytes further on is the id of
	-- the list that has the cursor
	if FAST_MEM then
		for _, a in ipairs(find_words(from, len, head)) do
			local f = u32(a - 0x14)          -- a box's own back link is not it
			if not (f >= 0x02000000 and f < 0x02400000 and f & 0xFFF00000 == 0x02100000) then ui.focus = a + 0x98 end
		end
		return
	end
	for off = 0, len - 4096, 4096 do
		-- a little at a time: this runs over several frames so the game does not stutter
		if off > 0 and coroutine.isyieldable() then coroutine.yield() end
		local t = read_bytes(from + off, 4096)
		local b0, b1, b2, b3 = head & 0xFF, (head >> 8) & 0xFF, (head >> 16) & 0xFF, (head >> 24) & 0xFF
		for i = 1, #t - 3, 4 do
			if t[i] == b0 and t[i + 1] == b1 and t[i + 2] == b2 and t[i + 3] == b3 then
				local a = from + off + i - 1
				local f = u32(a - 0x14)          -- a box's own back link is not it
				if not (f >= 0x02000000 and f < 0x02400000 and f & 0xFFF00000 == 0x02100000) then ui.focus = a + 0x98 end
			end
		end
	end
end
function ui_describe(o)
	local n, cur, arr = u16(o + 0x24), u16(o + 0x28), u32(o + 0x20)
	-- a list in columns (the wardrobe's Swords / Spears, Knives / Wands ...): +0x24 is the
	-- number of rows and +0x26 of columns; the names go along each row; the cursor's row is at
	-- +0x28 and its column at +0x2A
	local cols = u16(o + 0x26)
	if cols >= 2 and cols <= 6 and n > 0 and n <= 32 and cur < n and u16(o + 0x2A) < cols and inram(arr, n * cols * 2) then
		local row, col = cur, u16(o + 0x2A)
		local text = ui_text(ui.texts[u16(arr + (row * cols + col) * 2)])
		if not text then return nil end
		return text .. ", row " .. (row + 1) .. ", column " .. (col + 1)
	end
	if n == 0 or n > 64 or cur >= n or not inram(arr, n * 2) then return nil end
	local text = ui_text(ui.texts[u16(arr + cur * 2)])
	if not text then return nil end
	local pos, total = 0, 0
	for k = 0, n - 1 do
		if ui_text(ui.texts[u16(arr + k * 2)]) then
			total = total + 1
			if k == cur then pos = total end
		end
	end
	return total > 1 and (text .. ", " .. pos .. " of " .. total) or text
end
function read_ui_screen()
	-- a search for the screen's boxes that is still going on
	if ui.co then
		local ok = coroutine.resume(ui.co)
		if not ok or coroutine.status(ui.co) == "dead" then ui.co = nil end
		if ui.co then return end
	end
	if frame - ui.checked < 4 then return end
	ui.checked = frame
	if DQVC_DETAIL_AT and frame >= DQVC_DETAIL_AT then
		DQVC_DETAIL_AT = nil
		local okd, dd = pcall(dqvc_detail)
		if okd and dd then queue(dd) end
	end
	-- an item in Battle Records' Wardrobe: its numbers ("Defence 11, Agility 20"), from the box of
	-- numbers beside it, filled in a moment after the cursor moves
	if REC_STATS_AT and frame >= REC_STATS_AT then
		REC_STATS_AT = nil
		-- (the box is looked for a little at a time: the first time, it takes a few goes)
		local okf, sp = pcall(find_stat_panel)
		if not (okf and sp) then
			REC_STATS_TRIES = (REC_STATS_TRIES or 0) + 1
			if REC_STATS_TRIES < 24 then REC_STATS_AT = frame + 1 end
			return
		end
		REC_STATS_TRIES = 0
		local oks, st = pcall(stat_panel_read)
		if oks and st and st ~= "" and st ~= "cannot equip" then
			st = st:gsub("^equipped, ", "")
			if st ~= "" and st ~= "cannot equip" then queue(st) end
		end
	end
	if UI_SAID_RESET and UI_SAID_RESET ~= ui.reset_seen then ui.reset_seen, ui.said = UI_SAID_RESET, {} end
	local tbl = u32(UI_STRINGS)
	local hf = ui.head and u32(ui.head) or 0
	local valid = hf >= 0x021F0000 and hf < 0x02200000
	if tbl ~= ui.table or (ui.head and not valid) then
		if tbl ~= ui.table then ui.table_frame = frame end
		ui.table = tbl
		ui.said, ui.head = {}, nil
		ui.co = coroutine.create(ui_scan)
		return
	end
	if not ui.head then
		-- nothing found the last time it looked (the screen was not built yet): a message that
		-- ends in a list of choices is a reason to look again, and so is a new screen's strings
		-- having just come in (Battle Records' Wardrobe builds its list a moment after)
		if ((UI_SAID_RESET and frame - UI_SAID_RESET < 300) or frame - (ui.table_frame or -1000) < 600)
			and frame - (ui.scan_frame or -1000) > 45 then
			ui.scan_frame = frame
			ui.co = coroutine.create(ui_scan)
		end
		return
	end
	-- boxes and lists come and go as the screen changes: walk the chain every time
	ui.lists, ui.texts, ui.nums, ui.groups = {}, {}, {}, {}
	local order, nums = {}, {}
	local e, guard = ui.head, 0
	while inram(e, 0x40) and guard < 400 do
		local f = u32(e)
		if f == UI_TEXT_FN then ui.texts[u16(e + 6)] = e order[#order + 1] = e
		elseif f == UI_LIST_FN then ui.lists[#ui.lists + 1] = e
		elseif f == UI_NUM_FN then nums[#nums + 1] = u32(e + 0x2C) ui.nums[u16(e + 6)] = e
		elseif f == UI_GROUP_FN then ui.groups[u16(e + 6)] = e end
		e, guard = u32(e + 0x18), guard + 1
	end
	-- nothing to read in it any more (the screen was closed and its boxes cleared): look again
	local usable = false
	for _, o in ipairs(ui.lists) do if u16(o + 0x24) > 0 then usable = true break end end
	if not usable then ui.lists = {} end
	if #ui.lists == 0 then ui.head = nil return end
	-- the words at the top of a new screen ("Wardrobe Completion:" 2 %, "Number Collected:"
	-- 19): the boxes no list moves over, each "...:" taking the next number box's value
	if ui.header_for ~= ui.head then
		ui.header_for = ui.head
		local inlist = {}
		for _, o in ipairs(ui.lists) do
			local n, arr = u16(o + 0x24) * math.max(1, u16(o + 0x26)), u32(o + 0x20)
			if n > 0 and n <= 200 and inram(arr, n * 2) then for k = 0, n - 1 do inlist[u16(arr + k * 2)] = true end end
		end
		local parts, ni = {}, 1
		for _, t in ipairs(order) do
			local w = not inlist[u16(t + 6)] and ui_text(t)
			if w and w:match(":$") and nums[ni] and #parts < 2 then
				parts[#parts + 1] = w .. " " .. nums[ni] .. (w:find("Completion", 1, true) and " percent" or "")
				ni = ni + 1
			end
		end
		ui.header = #parts > 0 and table.concat(parts, ". ") or nil
	end
	-- a list that has just come back (the other page of the monster list) is news again
	local now_in = {}
	for _, o in ipairs(ui.lists) do
		now_in[o] = true
		if ui.prev_in and not ui.prev_in[o] then ui.said[o] = nil end
	end
	ui.prev_in = now_in
	local focus = ui.focus and u16(ui.focus) or nil
	local pick, changed = nil, {}
	for _, o in ipairs(ui.lists) do
		-- (the title screen's own two menus have their own reader)
		if u32(o) == UI_LIST_FN and u16(o + 6) ~= 0x12D and u16(o + 6) ~= 0x12E then
			local line = ui_describe(o)
			local id = u16(o + 6)
			if line and line ~= ui.said[o] then
				changed[#changed + 1] = o
				if id == focus then pick = o end
			end
			ui.said[o] = line
		end
	end
	if not pick and #changed == 1 then pick = changed[1] end
	if not pick and #changed > 1 then
		-- no way to tell which one has the cursor: the one that moved, else the longest list
		local best = 0
		for _, o in ipairs(changed) do if u16(o + 0x24) > best then best, pick = u16(o + 0x24), o end end
	end
	if pick and (not focus or u16(pick + 6) == focus) then
		ui.spoke_frame = frame
		local line = ui.said[pick]
		if ui.header then line = ui.header .. ". " .. line ui.header = nil end
		-- DQVC: the price and how many are left, then the comparison or how many you hold
		local okx, extra = pcall(dqvc_extra, line)
		local detail = nil
		if okx and extra then
			line = line:gsub("(, %d+ of %d+)$", ", " .. extra .. "%1")
			-- (the comparison and counts are filled in a moment after the cursor moves)
			DQVC_DETAIL_AT = frame + 10
		end
		-- an item in the Wardrobe or the Item List: its description after it
		local nm = line:match("([^%.,]+), row %d+") or line:match("^([^%.,]+), %d+ of %d+$") or (okx and extra and line:match("^([^,]+),"))
		local dsc = nm and item_desc_of((nm:gsub("^%s+", "")))
		if dsc then UI_DESC = dsc end
		if detail then UI_DESC = (UI_DESC and (UI_DESC .. " ") or "") .. detail end
		-- (a row of the Quest List: "Quest 13, All Fired Up", or not found yet)
		do
			local qn, rest, pos = line:match("^(%d%d%d)%s*(.-)(, %d+ of %d+)$")
			if qn and rec and rec.active then
				local nm2 = rest:match("^%?+$") and nil or rest
				line = "Quest " .. tonumber(qn) .. ", " .. (nm2 or "not found yet") .. pos
				QUEST_ROW = { name = nm2, at = frame + 6, before = cstring(QUEST_BOX, 400) }
			end
		end
		if frame - last_dialogue_frame < 5 then queue(line) else say(line, true) end
		if UI_DESC then queue(UI_DESC) UI_DESC = nil end
		-- (a Wardrobe item: its numbers after the description)
		if rec and rec.active and nm and line:find(", row %d+, column %d+") and not line:find("not found yet", 1, true) then REC_STATS_AT, REC_STATS_TRIES = frame + 10, 0 end
	end
end


-- Battle Records (Stella's book): big picture buttons with no text in memory. The menu keeps a
-- small block: the ids of the buttons on show (+0, one byte each), how many (+8) and the cursor
-- (+0x28), followed by pointers back into itself (+0x2C = +0x14, +0x34 = +0x24, +0x38 = +0x28).
REC_LABELS = { [0] = "Defeated Monster List", "Wardrobe", "Item List", "Alchenomicon", "Accolades Earnt", "Quest List" }
-- The Quest List: rows "<number> <name>" ("??????" for one not found yet), and the quest's
-- words in the text box below (0x0211995C) once the cursor is on it: the request while you are
-- on it, the "You gave..." line once it is done. The game's quest strings, kept as name, request
-- and done line one after another, tell which.
QUEST_BOX = 0x0211995C
QUEST_UI_SIDS = { [8] = "Normal Quest List", [9] = "Extra Quest List" }
function quest_status(name, box)
	-- (the list comes sorted by state, quests underway first; the box gives the request for one
	-- underway, and what you did, "You took Angus...", for one complete)
	local t = clean((box or ""):gsub("\n", " "))
	if t:match("^You ") and not t:find("currently accept", 1, true) and not t:find("yet to", 1, true) then return "done" end
	return "accepted"
end
function quest_box_step()
	if not QUEST_ROW or frame < QUEST_ROW.at then return end
	local box = cstring(QUEST_BOX, 400)
	-- (the box is filled in a moment after the cursor moves, a bit at a time: wait for it to
	-- change, then to stay the same for a moment; read half written it lost letters)
	if box ~= QUEST_ROW.last then QUEST_ROW.last, QUEST_ROW.stable = box, frame return end
	if box == QUEST_ROW.before and frame - QUEST_ROW.at < 40 then return end
	if frame - QUEST_ROW.stable < 10 then return end
	local q = QUEST_ROW
	QUEST_ROW = nil
	-- (a line break in the box can stand for the space between two words: "wants\nsome")
	local t = clean((box:gsub("\n", " "))):gsub("%s+", " ")
	if t == "" or not printable(box) then return end
	local st = q.name and quest_status(q.name, box)
	local lead = st == "done" and "Complete. " or st == "accepted" and "Underway. " or ""
	queue(lead .. t)
end
rec = { addr = nil, until_frame = -1, last = nil, next_scan = 0 }
function rec_valid(m)
	return inram(m, 0x40) and u32(m + 0x38) == m + 0x28 and u32(m + 0x2C) == m + 0x14 and u32(m + 0x34) == m + 0x24
end
function read_records_menu(pad)
	if pad.a and not rec.pad_a and last_menu_item == "Battle Records" and frame - last_menu_spoken < 1200 then
		rec.until_frame, rec.addr, rec.last, rec.active = frame + 400, nil, nil, true
	end
	rec.pad_a = pad.a
	pcall(quest_box_step)
	-- the play time on show (only on this screen) also says you are in it (the mod may have been
	-- restarted inside, missing the A press)
	local clock = menu_raw_seen:match("^<PLTT=%d+><Y=%d+><XR=%d+>%d+</XR><X=%d+>:<XR=%d+>%d+</XR>$")
	if clock then rec.active, rec.until_frame = true, math.max(rec.until_frame, frame + 60) end
	-- still inside Battle Records (its lists) until the menu closes or the main menu is back
	if rec.active and not clock and (u8(0x02109DA4) == 1 or (last_menu_item ~= "Battle Records" and menu_raw_seen:find("<N=4>Battle Records</N>", 1, true))) then rec.active = false end
	if rec.active and frame > rec.until_frame then rec.until_frame = frame + 60 end
	if rec.addr and not rec_valid(rec.addr) then rec.addr, rec.last = nil, nil end
	if not rec.addr then
		if frame > rec.until_frame or frame < rec.next_scan then return end
		rec.next_scan = frame + 20
		for _, x in ipairs(find_selfptr(0x02380000, 0x40000, -0x10)) do
			local m = x - 0x38
			if rec_valid(m) then rec.addr = m break end
		end
		if not rec.addr then return end
	end
	local m = rec.addr
	-- one of the lists inside (the item list ...) is open: say the button again when you come back
	if ui.head and frame - (ui.spoke_frame or -1000) < 120 then rec.last = nil return end
	-- (how many: +8 in some builds of the block, +0x0C in others, where +8 is a pointer)
	local n, cur = u32(m + 8), u32(m + 0x28)
	if n == 0 or n > 8 then n = u32(m + 0x0C) end
	if n == 0 or n > 8 or cur >= n then return end
	local label = REC_LABELS[u8(m + cur)] or ("option " .. (cur + 1))
	local line = label .. ", " .. (cur + 1) .. " of " .. n
	if line ~= rec.last then
		-- coming in: the time played (the clock on show) and how complete the lists are (the
		-- page's <val_1>% <val_2>% <val_3>% numbers)
		if rec.summary_for ~= m then
			rec.summary_for = m
			local parts = {}
			local h, mi = menu_raw_seen:match("^<PLTT=%d+><Y=%d+><XR=%d+>(%d+)</XR><X=%d+>:<XR=%d+>(%d+)</XR>$")
			if h then parts[#parts + 1] = "Time played " .. tonumber(h) .. " hours " .. tonumber(mi) .. " minutes" end
			local v1, v2, v3 = u32(MSG_VALS + 4), u32(MSG_VALS + 8), u32(MSG_VALS + 12)
			if v1 <= 100 and v2 <= 100 and v3 <= 100 then
				parts[#parts + 1] = "Defeated Monster List " .. v1 .. " percent, Wardrobe " .. v2 .. " percent, Item List " .. v3 .. " percent complete"
			end
			if #parts > 0 then line = "Battle Records. " .. table.concat(parts, ". ") .. ". " .. line end
		end
		rec.last = label .. ", " .. (cur + 1) .. " of " .. n
		rec.spoke_frame = frame
		if frame - last_dialogue_frame < 5 then queue(line) else say(line, true) end
	end
end


-- Yes or no boxes that are neither the field's yes / no box nor a menu (Allocate Skill Points:
-- "End skill point allocation?"): a small two-choice control (the kind read_choice uses) that
-- comes up with the question. Those that were there before the question are not it.
gq = { ctl = nil, q = nil, before = nil, last = nil }
function two_choice_controls()
	local out = {}
	for _, x in ipairs(find_selfptr(0x02380000, 0x40000, -0x10)) do
		local c = x - 0x30
		if u32(c + 0x24) == c + 0x0C and u32(c + 0x2C) == c + 0x1C and u32(c + 4) == 2 and u32(c + 0x30) == c + 0x20 then out[#out + 1] = c end
	end
	return out
end
function watch_two_choice()
	if not FAST_MEM then return end
	if not QUESTION_FRAME or frame - QUESTION_FRAME > 900 then
		gq.cands, gq.q = nil, nil
		-- the boxes that are already there (left over from earlier): a question's box is a new one
		if frame % 30 == 0 then
			gq.known = {}
			for _, c in ipairs(two_choice_controls()) do gq.known[c] = true end
		end
		return
	end
	-- only a question that ends its message (the field's own yes / no has its own code)
	if gq.q ~= QUESTION_FRAME then
		gq.q, gq.cands, gq.ctl, gq.last, gq.seen = QUESTION_FRAME, nil, nil, nil, {}
		local raw = dlg_last_raw or ""
		gq.ok = not raw:find("\4\255", 1, true) and not raw:find("\10\255", 1, true)
		return
	end
	if not gq.ok then return end
	-- the other readers have it (the field's yes / no, a menu's Yes / No, a conversation's list)
	if yesno_visible or choice.items or menu_raw_seen:find("<N=0>Yes</N>", 1, true) then return end
	if not gq.cands then
		if frame - QUESTION_FRAME < 20 then return end
		-- (something else was said after the question: it was not waiting for an answer)
		if last_said ~= QUESTION_TEXT then gq.ok = false return end
		local all, fresh = two_choice_controls(), {}
		for _, c in ipairs(all) do if not (gq.known and gq.known[c]) then fresh[#fresh + 1] = c end end
		-- no new box: only a short message on its own (a screen's own question, whose box can be
		-- left from the last time) may be using one that was there; a conversation is not
		-- ("... like a headless chicken, okay?" is not asking)
		if #fresh == 0 and not (dlg_last_raw or ""):find("\13\255", 1, true) and not (dlg_last_raw or ""):find("//", 1, true) and not (dlg_last_raw or ""):find("*:", 1, true) then fresh = all end
		gq.cands = fresh
		if #gq.cands == 0 then gq.ok = false return end
		for _, c in ipairs(gq.cands) do gq.seen[c] = u32(c + 0x20) end
		gq.cur_box, gq.moved_at = gq.cands[#gq.cands], frame
		return
	end
	-- whichever box's cursor moves is the one on screen
	for _, c in ipairs(gq.cands) do
		if u32(c + 0x30) == c + 0x20 and u32(c + 4) == 2 then
			local cur = u32(c + 0x20)
			if cur <= 1 and cur ~= gq.seen[c] then gq.seen[c], gq.cur_box, gq.moved_at = cur, c, frame end
		end
	end
	local c = gq.cur_box
	if not c then return end
	local cur = u32(c + 0x20)
	if cur > 1 then return end
	local word = cur == 0 and "Yes" or "No"
	if gq.last == nil then
		-- the box sets itself up over a few frames: say it once it holds still
		if frame - gq.moved_at < 15 then return end
		gq.last = word
		queue("Yes or no? " .. word)
	elseif word ~= gq.last and frame - last_button_frame < 30 then
		-- (only when you moved it: the boxes shuffle their cursors as they are set up)
		gq.last = word
		say(word, true)
	end
end

-- Choices inside a conversation (Erinn's "Stay at the inn / Canvass for guests ..."): the message
-- that asks ends with <ADD> in the menu buffer, the choices are a "<N=0>...</N>" line among the
-- messages the game has loaded, and the cursor is copied to the player's record (+0x250), like
-- the yes or no answer.
choice = { sig = nil, items = nil, last = nil }
-- The Starflight Express's stops, as the game has them loaded: a bank of short names from "The
-- Observatory" to "Cancel" (the stops you have been to, and Cancel last)
function starflight_stops()
	for _, rg in ipairs({ { 0x0211C000, 0x24000 }, { 0x02300000, 0xC0000 } }) do
		local blob = mem_str(rg[1], rg[2])
		local i = blob:find("\0The Observatory\0", 1, true)
		if i then
			local items, p = {}, i + 1
			for _ = 1, 30 do
				local e = blob:find("\0", p, true)
				if not e then break end
				local t = clean(blob:sub(p, e - 1))
				if t == "" or #t > 40 then break end
				items[#items + 1] = t
				p = e + 1
				if t == "Cancel" then return items end
			end
		end
	end
	return nil
end
function find_choice_lists(speaker)
	local lists, seen = {}, {}
	-- (the game loads the place's messages where the heap has room: low down as a rule, but
	-- high up after DQVC has been open, Erinn's at 0x0238C6FF)
	for ri, rg in ipairs({ { 0x0211C000, 0x24000 }, { 0x02300000, 0xC0000 } }) do
		local from, len = rg[1], rg[2]
		local blob = mem_str(from, len)
		local at = 1
		while true do
			local i = blob:find("<N=0>", at, true)
			if not i then break end
			at = i + 5
			local a = from + i - 1
			local sraw = cstring(a, 400)
			if not sraw:find("%s", 1, true) then
				local items = {}
				for txt in sraw:gmatch("<N=%d+>(.-)</N>") do items[#items + 1] = clean(txt) end
				local key = table.concat(items, "|")
				if #items >= 2 and not seen[key] then
					seen[key] = true
					-- whose messages the list sits among (the person asking first)
					local near = speaker and blob:sub(math.max(1, i - 3000), i + 3000):find(speaker, 1, true)
					-- (up high, only lists among the asker's own messages: the place's other
					-- banks stay loaded there, Erinn's list while Patty asks)
					if ri == 1 or near then
						lists[#lists + 1] = { items = items, near = near and true or false }
					end
				end
			end
		end
	end
	if speaker then
		local mine = {}
		for _, l in ipairs(lists) do if l.near then mine[#mine + 1] = l end end
		if #mine > 0 then lists = mine end
	end
	local out = {}
	for _, l in ipairs(lists) do out[#out + 1] = l.items end
	return out
end
-- A question whose choices are the messages straight after it ("Visit which room?" at the
-- Quester's Rest door: Royal Suite, Prince Princeton's Room, ... 24 of them): n short labels
-- after the question's own message, in a message bank the game has loaded.
function question_items(m, n)
	local key = m .. "\0"
	for _, rg in ipairs({ { 0x0211C000 - 0x4000, 0x28000 }, { 0x02300000, 0xC0000 } }) do
		local blob = mem_str(rg[1], rg[2])
		local at = 1
		while true do
			local i = blob:find(key, at, true)
			if not i then break end
			at = i + 1
			local items, p, ok = {}, i + #key, true
			for _ = 1, n do
				local e = blob:find("\0", p, true)
				if not e then ok = false break end
				local raw = blob:sub(p, e - 1)
				local t = clean(raw)
				if t == "" or #raw > 60 or raw:find("//", 1, true) or raw:find("<PAGE>", 1, true) or raw:find("<YESNO>", 1, true)
					or raw:find("<ADD>", 1, true) or raw:find("<END>", 1, true) or t:find("[%.%?!]$") then ok = false break end
				items[#items + 1] = t
				p = e + 1
			end
			if ok and #items == n then return items end
		end
	end
	return nil
end
-- The places a choice window's cursor block can be: up high as a rule, but the Starflight
-- Express's list of stops has its own lower down (two copies at 0x022A5DA8), and with none found
-- up high the cursor was read from somewhere else ("Alltrades Abbey, 2 of 5" whatever was picked)
function choice_ctl_cands()
	local out = {}
	for _, rg in ipairs({ { 0x02280000, 0x40000 }, { 0x02380000, 0x40000 } }) do
		for _, x in ipairs(find_selfptr(rg[1], rg[2], -0x10)) do out[#out + 1] = x end
	end
	return out
end
function read_choice()
	local m = menu_raw_seen
	local asking = m:sub(-5) == "<ADD>" and (m:find("<PAGE>", 1, true) or m:find("//", 1, true) or m:find("<N_TURN>", 1, true))
	-- (a plain question with no speaker, such as the Quester's Rest door's "Visit which room?")
	-- (a question with no speaker, such as the Quester's Rest door's "Visit which room?", is only
	-- on the page, not in the menu buffer: its message in the bank is the page's text and <ADD>)
	local plain = false
	if not asking then
		local qt = cstring(u32(PAGE_START), 200):match("^([^\n\r\255<]-%?)\n\255")
		if qt and #qt > 3 and #qt < 100 and not qt:find("//", 1, true) then m, plain = qt .. "<ADD>", true end
	end
	-- (the Starflight Express's stops: Sterling's "Just let me know which stop you need droppin'
	-- off at, then." is a statement waiting on a choice, \10\255, and its list is a bank of its
	-- own, "The Observatory", "Alltrades Abbey", ... "Cancel")
	local starflight = false
	if not asking and not plain then
		local pgraw = cstring(u32(PAGE_START), 300)
		local q = pgraw:match("^(.-)\n\255")
		if q and pgraw:find("which stop", 1, true) then m, starflight = q .. "<ADD>", true end
	end
	if not asking and not plain and not starflight then choice.sig, choice.items, choice.last = nil, nil, nil return end
	-- the same question asked again (talking to Erinn twice) is a new question
	local sig = m .. "#" .. tostring(msg_serial)
	if sig ~= choice.sig then
		choice.sig, choice.last = sig, nil
		choice.items, choice.cands, choice.retry = nil, nil, frame
		choice.since, choice.ctl = frame, nil
	end
	if starflight and not choice.items and frame >= (choice.retry or 0) and frame - choice.since < 300 then
		choice.retry = frame + 15
		choice.items = starflight_stops()
	end
	-- the list of choices among the messages the game has loaded: look again for a while if it
	-- is not there yet, or if there are several to choose from (the window's count decides)
	if not starflight and not choice.items and frame >= (choice.retry or 0) and frame - choice.since < 300 then
		choice.retry = frame + 15
		local lists = find_choice_lists(m:match("//([^/]+)//") and ("//" .. m:match("//([^/]+)//") .. "//") or nil)
		if MENU_DEBUG then log_line("choice lists " .. #lists) end
		if #lists == 1 then choice.items, choice.cands = lists[1], nil
		elseif #lists > 1 then choice.cands = lists end
	end
	-- no list of choices among the messages: the messages after the question, as many as the
	-- window has (its cursor block's count)
	if not choice.items and not choice.cands and frame - choice.since >= 15 and frame >= (choice.next_scan or 0) and frame - choice.since < 300 then
		choice.next_scan = frame + 15
		for _, x in ipairs(choice_ctl_cands()) do
			local c = x - 0x30
			if u32(c + 0x24) == c + 0x0C and u32(c + 0x2C) == c + 0x1C then
				local n = u32(c + 4)
				if n >= 2 and n <= 60 then
					local its = question_items(m, n)
					if its then choice.items, choice.ctl = its, c break end
				end
			end
		end
	end
	if not choice.items and choice.cands and not choice.ctl and frame >= (choice.next_scan or 0) and frame - choice.since < 300 then
		choice.next_scan = frame + 15
		for _, x in ipairs(choice_ctl_cands()) do
			local c = x - 0x30
			if u32(c + 0x24) == c + 0x0C and u32(c + 0x2C) == c + 0x1C then
				local n, match = u32(c + 4), nil
				for _, l in ipairs(choice.cands) do
					if #l == n then if match then match = false break else match = l end end
				end
				if match then choice.items, choice.ctl = match, c break end
			end
		end
	end
	if not choice.items then return end
	-- only while the question itself is on screen (not the pages before it, not the reply after)
	local q = m:gsub("<ADD>$", ""):match(".*<PAGE>(.*)$") or m:gsub("<ADD>$", "")
	local nq = clean(q):gsub("[^%a]", ""):sub(-15)
	local pg = cstring(u32(PAGE_START), 400)
	local cut = pg:find("\13\255", 1, true)
	if cut then pg = pg:sub(1, cut - 1) end
	local nd = clean(pg):gsub("[^%a]", "")
	if nq == "" or nd:sub(-#nq) ~= nq then return end
	-- wait until the question has been written out
	if frame - choice.since < 20 then return end
	-- the window's own cursor: a small block that points back into itself (+0x24 = +0x0C,
	-- +0x2C = +0x1C, +0x30 = +0x20), with the count at +4 and the cursor at +0x20
	if choice.items and not choice.ctl and frame >= (choice.next_scan or 0) and frame - choice.since < 300 then
		choice.next_scan = frame + 15
		for _, x in ipairs(choice_ctl_cands()) do
			local c = x - 0x30
			if u32(c + 0x24) == c + 0x0C and u32(c + 0x2C) == c + 0x1C and u32(c + 4) == #choice.items then
				choice.ctl = c break
			end
		end
	end
	if not choice.ctl and frame - choice.since < 140 then return end
	local cur
	if choice.ctl and u32(choice.ctl + 0x30) == choice.ctl + 0x20 then
		cur = u32(choice.ctl + 0x20)
		-- a list in pages (the Quester's Rest rooms: 4 pages of 6, left and right turn the page):
		-- pages at +8, rows on a page at +0x10, the page at +0x18, the row at +0x20
		local pages, rows, page = u32(choice.ctl + 8), u32(choice.ctl + 0x10), u32(choice.ctl + 0x18)
		if pages > 1 and pages <= 20 and rows >= 1 and rows <= 20 and page < pages and cur < rows then cur = page * rows + cur end
	else
		local player = hero_obj()
		cur = inram(player, 0x260) and u8(player + 0x250) or 0
	end
	local n = #choice.items
	if cur >= n then return end
	local line = choice.items[cur + 1] .. ", " .. (cur + 1) .. " of " .. n
	if line ~= choice.last then
		local first = choice.last == nil
		-- the window can still hold the last cursor for a moment when it opens: the first
		-- reading must hold still for a quarter of a second
		if first then
			if line ~= choice.pending then choice.pending, choice.pending_at = line, frame return end
			if frame - choice.pending_at < 15 then return end
		end
		choice.last, choice.pending = line, nil
		if first then queue(line) else say(line, true) end
	end
end


-- Create a companion (Patty's): eight steps across the top (a row of tabs) and big buttons
-- below. Both are one grid control that changes shape: columns +8, rows +0xC, cursor column
-- +0x18 and row +0x1C, with pointers back to its own rows and columns at +0x20 and +0x24.
-- Only the gender buttons have words; the others are pictures, so they are read as numbers.
CREATE_STEPS = { "Gender", "Body type", "Hairstyle", "Hair colour", "Face", "Skin colour", "Eye colour", "Name" }
create = { grid = nil, next_scan = 0, last = nil, step = 1, said_title = false }
HERO_CREATE_GRID = 0x022A517C
-- Making a companion at Patty's: her string table is not always the one loaded (it can be the
-- vocations' and attributes'), so also go by the list of steps in the menu buffer (eight lines,
-- the one being changed highlighted) and, while the name is typed, by the name being written there.
function patty_creating()
	if ui_string(5) == "Recruit a Friend" then return true end
	if cstring(MAPCODE, 12) == "" then return false end
	local m = menu_raw_seen or ""
	local n = 0
	for _ in m:gmatch("<PLTT=1[45]>") do n = n + 1 end
	if n == 8 then create.patty_seen = frame return true end
	-- (in a town the only name keyboard is hers: the hero is named before the game starts)
	if m:match("^<X=%d+>[^<]*%**$") and (frame - (create.patty_seen or -1e9) < 54000 or kb_ok(0x023107A8)) then return true end
	return false
end
function create_grid_ok(g)
	return inram(g, 0x28) and u32(g + 0x20) == g + 0x0C and u32(g + 0x24) == g + 0x08
end
function read_create()
	-- Patty's screens load her own string table ("Recruit a Friend" is string 5)
	if not patty_creating() then
		-- making your own hero after "Create a new adventure log": its picture list lives here
		if cstring(MAPCODE, 12) == "" and u32(PLAYER_PTR) == 0 and create_grid_ok(HERO_CREATE_GRID) then
			create.grid = HERO_CREATE_GRID
			-- after the name: "Begin your adventure with this character?", drawn from text the
			-- game does not keep, so say it here along with the answer the cursor is on
			local yn = menu_raw_seen:find("<N=0>Yes</N>", 1, true) ~= nil
			if yn and create.step == 8 and not create.asked then
				create.asked = true
				local c = tonumber(menu_raw_seen:match("<CURSOR=(%d+)>") or "0") or 0
				say("Begin your adventure with this character? " .. (c == 0 and "Yes, 1 of 2" or "No, 2 of 2"), true)
				-- the menu reader need not say the answer again
				menu_raw_done, menu_sig, menu_cursor = menu_raw_seen, (menu_raw_seen:gsub("<CURSOR=%d+>", "")), c
				return
			elseif not yn and menu_raw_seen:match("^<X=%d+>[^<]*%*") then create.asked = false end   -- back at the keyboard
			local g = create.grid
			local cols, rows, cx, cy = u32(g + 8), u32(g + 0xC), u32(g + 0x18), u32(g + 0x1C)
			if cols == 0 or rows == 0 or cols > 12 or rows > 12 or cx >= cols or cy >= rows then return end
			-- Male or Female: the list at the top only shows the choice for a moment, so say it here
			if not (cols == 1 and rows == 2) then create.last = nil return end
			local line = "Gender: " .. (cy == 0 and "Male" or "Female") .. ", " .. (cy + 1) .. " of 2"
			if line ~= create.last then
				create.last = line
				creation_last = "Gender: " .. (cy == 0 and "Male" or "Female")
				say(line, true)
			end
			return
		end
		create.grid, create.last, create.said_title = nil, nil, false
		return
	end
	if create.grid and not create_grid_ok(create.grid) then create.grid = nil end
	if not create.grid and create_grid_ok(0x023107A8) then create.grid = 0x023107A8 end   -- where it usually is
	if not create.grid then
		if frame < create.next_scan then return end
		create.next_scan = frame + 150
		for _, x in ipairs(find_selfptr(0x02300000, 0x40000, -0x14)) do
			if u32(x + 4) == x - 0x18 then create.grid = x - 0x20 break end
		end
		if not create.grid then return end
	end
	local g = create.grid
	-- the last question ("Add this character to your character list?") is drawn from text the
	-- game does not keep, so say it here when the yes or no box comes up after the name
	local yn = menu_raw_seen:find("<N=0>Yes</N>", 1, true) ~= nil
	if yn and create.step == 8 and not create.asked then
		create.asked = true
		queue("Add this character to your character list?")
	elseif not yn then create.asked = false end
	-- which step: the highlighted line of the list at the top (palette 14)
	if menu_raw_seen:match("^<X=%d+>[^<]*%*+$") then create.step = 8 end   -- the name being typed
	if menu_raw_seen:match("^<PLTT=1[45]>") then
		local i = 0
		for pltt in menu_raw_seen:gmatch("<PLTT=(%d+)>") do
			i = i + 1
			if pltt == "14" then create.step = i end
		end
	end
	local cols, rows, cx, cy = u32(g + 8), u32(g + 0xC), u32(g + 0x18), u32(g + 0x1C)
	if cols == 0 or rows == 0 or cols > 12 or rows > 12 or cx >= cols or cy >= rows then return end
	local line
	if cols == 8 and rows == 1 then
		create.step = cx + 1
		line = CREATE_STEPS[cx + 1] .. ", step " .. (cx + 1) .. " of 8"
		if not create.said_title then line = "Create a companion. " .. line create.said_title = true end
	else
		local idx, n = cy * cols + cx, cols * rows
		-- the other steps are said by the list at the top, which shows each picture's name
		if not (create.step == 1 and n == 2) then create.last = nil return end
		line = (idx == 0 and "Male" or "Female") .. ", " .. (idx + 1) .. " of " .. n
	end
	if line ~= create.last then
		create.last = line
		say(line, true)
	end
end

function equip_shaped(b)
	local p1, p2 = u32(b + 0x20), u32(b + 0x24)
	return p1 ~= p2 and (p1 == b + 8 or p1 == b + 0xC) and (p2 == b + 8 or p2 == b + 0xC)
end
equip_grid, equip_next_scan = nil, 0

-- The top screen's box of numbers ("Attack 25 -> 34"). It is a small tree of parts:
-- a table of nodes (0x18 bytes: key, parent, first child, previous, next, shown flag)
-- followed by a list of part ids and then the parts (0x14 bytes: id, type, x, y, value).
-- Parts: 8-11 names of the numbers; 12,14,15,16 the number now (for what is worn);
-- 38-41 the number now, 42-45 the number with the highlighted thing; 35 "Cannot Equip".
function stat_panel_ok(s)
	local nodes, parts, n = u32(s), u32(s + 4), u16(s + 0xC)
	if n ~= 57 or u16(s + 0xE) ~= 42 then return false end
	if parts ~= nodes + n * 0x1C or not inram(parts, 42 * 0x14) then return false end
	return u16(parts + 0x14 * 27) == 38 and u16(parts + 0x14 * 27 + 4) == 122
end
stat_panel, stat_panel_pos = nil, 0
-- looked for a little at a time (64 KB a frame) so the game does not stutter
function find_stat_panel()
	if stat_panel and stat_panel_ok(stat_panel) then return stat_panel end
	stat_panel = nil
	local from, len = 0x02300000, 0x100000
	local base = from + stat_panel_pos
	stat_panel_pos = (stat_panel_pos + 0x10000) % len
	-- 57 nodes, 42 parts
	for _, a in ipairs(find_words(base, 0x10000, 57 | (42 << 16))) do
		local s = a - 0xC
		if stat_panel_ok(s) then stat_panel = s return s end
	end
	return nil
end
function stat_panel_read()
	local s = find_stat_panel()
	if not s then return nil end
	local nodes, n = u32(s), 57
	local ids = nodes + n * 0x18
	local parts = ids + n * 4
	local node_of, by_key, part_of = {}, {}, {}
	for k = 0, n - 1 do
		local nd = nodes + k * 0x18
		by_key[u16(nd)] = nd
		local p = u32(nd + 4)
		if inram(p, 2) and u16(nd + 2) == 1 then node_of[u16(p)] = nd end
	end
	for k = 0, 41 do local a = parts + k * 0x14 part_of[u16(a)] = a end
	local function shown(id)
		local nd, guard = node_of[id], 0
		if not nd then return false end
		while nd and guard < 20 do
			-- the box itself (key 0x0B) is shown whatever its flag says
			if u16(nd) == 0x0B then return true end
			if (u8(nd + 0x16) & 1) == 0 then return false end
			-- the parent is kept on the first child only
			local g2 = 0
			while u16(nd + 0x10) ~= 0 and g2 < 20 do nd, g2 = by_key[u16(nd + 0x10)], g2 + 1 if not nd then return true end end
			local up = u16(nd + 0xC)
			if up == 0 then return true end
			nd, guard = by_key[up], guard + 1
		end
		return true
	end
	local function value(id)
		local a = part_of[id]
		if not a then return nil end
		local kind, v = u8(a + 3), u32(a + 0xC)
		if (kind & 0xF) == 8 and u8(a + 2) == 2 then return tostring(v), kind >> 4 end
		if inram(v, 1) then
			local t = clean(cstring(v, 40))
			if t ~= "" and not t:match("^<") then return t, kind >> 4 end
		end
		return nil
	end
	if shown(35) then return "cannot equip", {"Cannot equip"} end
	local out = {}
	local worn = false
	for r = 0, 3 do
		local name = shown(8 + r) and value(8 + r)
		if name then
			local now_id = ({ 12, 14, 15, 16 })[r + 1]
			if shown(38 + r) and shown(42 + r) then
				local a, b = value(38 + r), value(42 + r)
				local na, nb = tonumber(a), tonumber(b)
				if na and nb then
					local d = nb - na
					local how = d > 0 and ("up " .. d) or d < 0 and ("down " .. -d) or "no change"
					out[#out + 1] = name .. " " .. how .. ", " .. a .. " to " .. b
				elseif a and b then
					out[#out + 1] = name .. " " .. a .. " to " .. b
				end
			elseif shown(now_id) then
				local a = value(now_id)
				if a then out[#out + 1] = name .. " " .. a worn = true end
			end
		end
	end
	if #out == 0 then return nil end
	return (worn and "equipped, " or "") .. table.concat(out, ", "), out
end

function access_equipment_item_review(grid, shown, state, mode)
	if not ACCESS_ITEM_DETAILS or equip_popup_open or state ~= equip_state or (equip_due and frame < equip_due) then return end
	local id = u16(shown)
	local title = item_name(id)
	if not title then return end
	local rows = {title}
	local description = item_desc_of(title)
	if description then rows[#rows + 1] = description end
	if mode == "grid" and not equip_stats_due then
		local _, comparisons = stat_panel_read()
		if comparisons then
			rows[#rows + 1] = "Character comparison"
			for _, row in ipairs(comparisons) do rows[#rows + 1] = row end
		end
	end
	local key = string.pack("<I4I2",grid,id) .. state
	ACCESS_ITEM_DETAILS:publish("equip", key, rows, frame)
end

local function read_equip_screen()
	-- straight from "Equip" in the menu, or from the list of who to equip (a party of more than one)
	local it = menu_items[menu_cursor]
	local popup_left = menu_items[0] and menu_items[0].text == "Equip" and menu_items[2] and menu_items[2].text == "Discard"
	local came_from_menu = equip_popup_open or popup_left or (it and (it.text == "Equip" or menu_title == "Equip"))
	if menu_title == "Equip" and it and not equip_popup_open then equip_who_name = it.text end
	if it and it.text == "Equip" and menu_title ~= "Equip" and not popup_left then equip_who_name = nil end
	if not came_from_menu then equip_cursor, equip_state, equip_due = nil, nil, nil return end
	-- the control is not always at the same place (it moves with the size of the party)
	local b = equip_grid
	if not (b and equip_shaped(b)) then
		b = nil
		if equip_shaped(EQUIP_LIST) then b = EQUIP_LIST
		elseif frame >= equip_next_scan then
			equip_next_scan = frame + 60
			local cands = find_selfptr(0x02300000, 0x80000, -0x18)
			for _, x in ipairs(find_selfptr(0x02300000, 0x80000, -0x14)) do cands[#cands + 1] = x end
			table.sort(cands)
			for _, x in ipairs(cands) do
				local c = x - 0x20
				if equip_shaped(c) then
					local cols, rows = u32(c + 8), u32(c + 12)
					if (cols == 1 and rows == 8) or (cols == 8 and rows == 1) or (cols >= 1 and cols <= 8 and rows >= 1 and rows <= 8) then b = c break end
				end
			end
		end
		equip_grid = b
	end
	if not b then equip_cursor, equip_state, equip_due = nil, nil, nil return end
	local shown = b - 0x40                 -- number of the item the top screen is showing
	-- the control is a grid: columns, rows, then the cursor's column and row
	local cols, rows, cx, cy = u32(b + 8), u32(b + 12), u32(b + 0x18), u32(b + 0x1C)
	local mode = (cols == 1 and rows == 8) and "slots" or (cols == 8 and rows == 1) and "tabs" or "grid"
	local state = mode .. cx .. "," .. cy
	access_equipment_item_review(b, shown, state, mode)
	-- what the highlighted thing does to the numbers, said once the top screen has caught up
	-- (the box empties a few frames after the cursor moves and is filled again after about ten)
	if equip_stats_due then
		if state ~= equip_stats_state or frame > equip_stats_due + 60 then
			equip_stats_due = nil
		elseif frame >= equip_stats_due then
			local st = stat_panel_read()
			if not st then equip_stats_blank = true
			elseif equip_stats_blank or frame >= equip_stats_due + 12 then
				say(st, false)
				equip_stats_due = nil
			end
		end
	end
	if state ~= equip_state then
		-- back out of the list of things to put on: the top screen takes a moment to show the slot again
		local wait = (equip_state and equip_state:sub(1, 4) == "grid" and mode ~= "grid") and 14 or 3
		equip_state, equip_due = state, frame + wait
		return
	end
	if not equip_due or frame < equip_due then return end
	equip_due = nil
	local who = party_records()[1]
	if equip_who_name then
		for _, r in ipairs(party_records()) do if r.name == equip_who_name then who = r end end
	end
	if mode == "grid" then
		local nm = item_name(u16(shown))
		say((nm or "empty space") .. ", row " .. (cy + 1) .. ", column " .. (cx + 1), true)
		local dsc = nm and item_desc_of(nm)
		if dsc then queue(dsc) end
		if nm then equip_stats_due, equip_stats_state, equip_stats_blank = frame, state, false else equip_stats_due = nil end
		return
	end
	local c = (mode == "slots") and cy or cx
	if c > 7 then return end
	local first = equip_cursor == nil
	equip_cursor = c
	local slot = EQUIP_SCREEN_SLOTS[c + 1]
	local item = item_name(u16(shown))
	if not item and who and slot[1] then
		local n = clean(cstring(who.addr + 0x534 + slot[1] * 0x30, 0x30))
		if n ~= "" and printable(n) then item = n end
	end
	item = item or "nothing equipped"
	local text = slot[2] .. ": " .. item .. ", " .. (c + 1) .. " of 8"
	if mode == "tabs" then text = text .. ". Down for things you can put on" end
	if first then say("Equipment" .. (who and (" for " .. who.name) or "") .. ". " .. text, true) else say(text, true) end
	local dsc = item_desc_of(item)
	if dsc then queue(dsc) end
end

-- The attributes: kept in the character's record as three words of three 10-bit numbers each.
local function attributes_of(r)
	local n = r.addr
	local w1, w2, w3 = u32(n + 0x8E0), u32(n + 0x8E4), u32(n + 0x8E8)
	local f = function(w, k) return (w >> (10 * k)) & 0x3FF end
	local voc = VOCATIONS[r.voc] or ""
	local parts = { r.name .. (voc ~= "" and (", " .. voc) or "") .. (r.level and (", level " .. r.level) or "") }
	parts[#parts + 1] = "Experience " .. u32(n + 0x114)
	parts[#parts + 1] = "Strength " .. f(w1, 0)
	parts[#parts + 1] = "Agility " .. f(w1, 1)
	parts[#parts + 1] = "Resilience " .. f(w1, 2)
	parts[#parts + 1] = "Deftness " .. f(w2, 0)
	parts[#parts + 1] = "Charm " .. f(w2, 1)
	parts[#parts + 1] = "Magical mending " .. f(w2, 2)
	parts[#parts + 1] = "Magical might " .. f(w3, 0)
	parts[#parts + 1] = "Max HP " .. r.maxhp
	parts[#parts + 1] = "Max MP " .. r.maxmp
	parts[#parts + 1] = "Attack " .. u16(n + 0x34)
	parts[#parts + 1] = "Defence " .. u16(n + 0x36)
	return parts
end
-- one at a time with L (Shift+L goes back): the first is who it is, then each attribute; after the
-- last one it goes on to the next person in the party
attr_step = { who = 1, item = 0 }
function step_attributes(delta)
	local recs = party_records()
	if #recs == 0 then say("No party information.", true) return end
	local st = attr_step
	if st.who > #recs then st.who, st.item = 1, 0 end
	local list = attributes_of(recs[st.who])
	st.item = st.item + delta
	if st.item > #list then
		st.who, st.item = st.who % #recs + 1, 1
		list = attributes_of(recs[st.who])
	elseif st.item < 1 then
		st.who = (st.who - 2) % #recs + 1
		list = attributes_of(recs[st.who])
		st.item = #list
	end
	say(list[st.item] .. (SAY_POSITION_IN_MENUS and (", " .. st.item .. " of " .. #list) or ""), true)
end
local function say_attributes(only)
	local out = {}
	for _, r in ipairs(party_records()) do
		if not only or r.name == only then out[#out + 1] = table.concat(attributes_of(r), ". ") end
	end
	say(#out > 0 and table.concat(out, ". Next, ") or "No party information.", true)
end

-- Status reads follow the native menu, rather than a timer after the old cursor.
pad_prev_a2 = false
function access_status_record(address, whole)
	local name, maxhp = cstring(address, 12), u16(address + 0x30)
	if not printable(name) or maxhp < 2 or maxhp >= 1000 or name == "NineJJ" then return end
	local record = {name = name}
	if whole then
		record.voc = u8(address + 0x914)
		local level = u16(address + 0x130 + 2 * record.voc)
		record.level = level > 0 and level < 100 and level or nil
	end
	return record
end
function access_statistics_source()
	local deadline
	local reader = dofile(DIR .. "dq9-access-attributes.lua")({
		u8 = u8, u16 = u16, u32 = u32, mem_str = mem_str,
		inram = inram, cstring = cstring, clean = clean, item_name = item_name,
		vocations = VOCATIONS, record = access_status_record,
		checkpoint = function() if deadline and os.clock() >= deadline then coroutine.yield() end end,
		resume = function(job)
			deadline = os.clock() + 0.00075
			local ok, result = coroutine.resume(job)
			deadline = nil
			return ok, result
		end,
	})
	return dofile(DIR .. "dq9-access-statistics.lua")(reader, {
		say = say, enabled = function()
			return u8(0x02109DA4) > 1 and not fading() and not in_battle() and not pending
		end,
	})
end

local function say_gold()
	local g = u32(0x020F6D48)
	if g > 9999999 then say("Gold unknown.") return end
	-- (at the Krak Pot, choosing ingredients: what is in the pot too)
	local extra = ""
	if pot_sig then
		local ok, slots = pcall(pot_slots)
		if ok and slots then extra = " " .. pot_text(slots) end
	end
	say(g .. " gold" .. (extra ~= "" and ("." .. extra) or ""), true)
end

local function say_where()
	local code = map_code()
	local px, py, pz = player_pos()
	local s = (settled and map_key(settled.code) == map_key(code) and settled.label) or map_name() or "Unknown place"
	if room_name() and map_name() and room_name() ~= map_name() then s = map_name() .. ", " .. room_name() end
	if px then
		local ex, sz = math.floor(px + 0.5), math.floor(pz + 0.5)
		s = s .. ". " .. (ex < 0 and ("west " .. -ex) or ("east " .. ex)) .. ", " ..
			(sz < 0 and ("north " .. -sz) or ("south " .. sz))
	end
	say(s)
end

------------------------------------------------------------------------------ debug ---------
local function hexdump(s)
	return (s:gsub(".", function(c)
		local b = c:byte()
		if b >= 32 and b < 127 then return c end
		return string.format("\\x%02X", b)
	end))
end
local function capture(quiet)
	local f = io.open(LOG_FILE, "a")
	if not f then say("Could not write the log.") return end
	f:write("==== frame " .. frame .. " " .. os.date() .. "\n")
	f:write("map " .. tostring(map_code()) .. " / " .. tostring(map_name()) .. "\n")
	local px, py, pz = player_pos()
	f:write(string.format("pos %s %s %s  battle %s\n", tostring(px), tostring(py), tostring(pz), tostring(in_battle())))
	f:write("dialogue " .. hexdump(cstring(DLG, 1200)) .. "\n")
	f:write(string.format("page %08X %08X\n", u32(PAGE_START), u32(PAGE_END)))
	-- the doors and exits here: where each one leads (map id), and what it is called
	pcall(function()
		local ds = {}
		for _, d in ipairs(doors_raw()) do ds[#ds + 1] = d end
		for _, d in ipairs(town_doors()) do ds[#ds + 1] = d end
		for _, d in ipairs(ds) do
			f:write(string.format("door kind %d id %d at %.1f %.1f label %s\n", d.kind or -1, d.id or -1, d.x or 0, d.z or 0, tostring(d.label)))
		end
	end)
	-- with a file called dq9-access-dump-ram.txt saying "on" in the access folder: all of main RAM to ram.bin (for working out the game)
	do local df = io.open(DIR .. "dq9-access-dump-ram.txt", "r")
	   local on = df and (df:read("a") or ""):find("on", 1, true)
	   if df then df:close() end
	   if on then
	       local out = io.open(DIR .. "ram.bin", "wb")
	       if out then
	           for base = 0x02000000, 0x023F0000, 0x10000 do
	               local t = read_bytes(base, 0x10000)
	               local parts = {}
	               for i = 1, #t, 4096 do parts[#parts + 1] = string.char(table.unpack(t, i, math.min(i + 4095, #t))) end
	               out:write(table.concat(parts))
	           end
	           out:close()
	       end
	   end end
	if MENU_DEBUG then
		for base = 0x02000000, 0x023F0000, 0x10000 do
			local t = read_bytes(base, 0x10000)
			for i = 1, #t - 3, 4 do
				if t[i] == 0x28 and t[i + 1] == 0xE6 and t[i + 2] == 0x14 and t[i + 3] == 0x02 then
					local a = base + i - 1
					f:write(string.format("yesno vtable at %08X: +28=%d\n", a, u8(a + 0x28)))
				end
			end
		end
	end
	f:write("menu " .. hexdump(cstring(MENU, 2400)) .. "\n")
	f:write(string.format("yesno %08X %d choice %d event %d %d\n", u32(yesno_obj), u8(yesno_obj + 0x28), u8(hero_obj() + 0x250), u32(EVENT_CHOICE_COUNT), u32(EVENT_CHOICE_CURSOR)))
	for _, c in ipairs(characters()) do f:write(string.format("obj %08X %.2f %.2f\n", c.obj, c.x, c.z)) end
	-- the screen's boxes of words and numbers, when the screen is built from them
	pcall(function()
		local lp = u32(LAYOUT_PTR)
		if lp ~= 0 and inram(lp, 0x40) then
			local L = lp - 4
			local W, count, sel = u32(L + 4), u16(L + 8), u16(L + 0x36)
			f:write(string.format("layout %08X widgets %08X count %d selected %d\n", L, W, count, sel))
			for i = 0, math.min(count, 600) - 1 do
				local a = W + 0x30 * i
				local t = layout_box(L, W, i)
				if t then f:write(string.format("  %d x%d y%d w%d fl%04X %s\n", i, u16(a + 6), u16(a + 8), u16(a + 0x0A), u16(a + 0x12), t)) end
			end
		end
	end)
	f:write(string.format("equip %d %d %d %d shown %d\n", u32(EQUIP_LIST), u32(EQUIP_LIST + 8), u32(EQUIP_LIST + 0x18), u32(EQUIP_LIST + 0x1C), u16(EQUIP_SHOWN)))
	pcall(function()
		f:write(string.format("qty W %s idx %s list %s checked %d said %s pending %s lay_good %s lw %s/%s ls %s\n",
			tostring(qty.W), tostring(qty.idx), tostring(qty.list and #qty.list), frame - (qty.checked or 0), tostring(qty.said), tostring(qty.pending),
			tostring(lay_good), tostring(lw_cache.L), tostring(lw_cache.t), tostring(ls_table)))
	end)
	f:write("last said: " .. last_said .. "\n\n")
	f:close()
	if not quiet then say("Snapshot saved.") end
end
-- (for working on the mod: a file called dq9-access-snap.txt in the access folder takes the same
-- snapshot as the capture key, without a word, and is removed)
function snap_file_step()
	if frame % 120 ~= 0 then return end
	local f = io.open(DIR .. "dq9-access-snap.txt", "r")
	if not f then return end
	f:close()
	os.remove(DIR .. "dq9-access-snap.txt")
	pcall(capture, true)
end

------------------------------------------------------------------------------ keys ----------
local keys_prev = {}
local controller_pressed = false      -- a button on a game controller went down this frame
-- Names of controller buttons as EmuHawk reports them (X1 = first Xbox controller; J1 = other pads)
local function pad_name(k, names)
	if type(k) ~= "string" or not (k:match("^X%d ") or k:match("^J%d ")) then return false end
	local rest = k:gsub("^%u%d ", ""):lower()
	for _, n in ipairs(names) do if rest == n then return true end end
	return false
end
LT_NAMES = { "lefttrigger", "triggerleft", "lt", "z+" }
L3_NAMES = { "leftthumb", "leftstick", "ls", "l3", "b9" }
R3_NAMES = { "rightthumb", "rightstick", "rs", "r3", "b10" }
DPAD = {
	up = { "dpadup", "dpup", "pov1u" }, down = { "dpaddown", "dpdown", "pov1d" },
	left = { "dpadleft", "dpleft", "pov1l" }, right = { "dpadright", "dpright", "pov1r" },
}
local lt_held = false
local seen_pad_names = {}
-- keys on the keyboard that are bound to the game's buttons (they take over from auto walk)
GAME_KEYS = { Z = true, X = true, A = true, S = true, Q = true, E = true, Enter = true,
	Up = true, Down = true, Left = true, Right = true }
kb_ctrl_prev, kb_ctrl_alone = false, false
local function key_edges()
	local ok, now = pcall(function() return input.get() end)
	if not ok or type(now) ~= "table" then return {} end
	local pressed = {}
	controller_pressed = false
	lt_held = false
	kb_ctrl, kb_shift = false, false
	for k, v in pairs(now) do
		if v and pad_name(k, LT_NAMES) then lt_held = true end
		if v and type(k) == "string" then
			local l = k:lower()
			if l:find("ctrl", 1, true) or l:find("control", 1, true) then kb_ctrl = true end
			if l:find("shift", 1, true) then kb_shift = true end
		end
	end
	for k, v in pairs(now) do
		if v and not keys_prev[k] then
			pressed[k] = true
			USER_INPUT_FRAME = frame
			if GAME_KEYS[k] then controller_pressed = true end
			if type(k) == "string" and (k:match("^X%d ") or k:match("^J%d ")) then
				-- the left trigger and the combinations made with it do not take over from auto walk
				if not lt_held and not pad_name(k, LT_NAMES) and not pad_name(k, R3_NAMES) and not pad_name(k, L3_NAMES) then controller_pressed = true end
				if not seen_pad_names[k] then seen_pad_names[k] = true log_line("controller button: " .. k) end
			elseif type(k) == "string" and #k > 1 and not seen_pad_names[k] then
				seen_pad_names[k] = true
				log_line("key: " .. k)
			end
		end
	end
	keys_prev = now
	return pressed
end
local function pad_edge(pressed, names)
	for k in pairs(pressed) do if pad_name(k, names) then return true end end
	return false
end

-- Following another player (playing together): LT + RB on them in the Players list. Auto walk
-- goes after them whenever they are more than a few steps off, and waits when you are close;
-- battles and talking pause it. Through doors and exits too: where they were last seen in this
-- place, the door or exit nearest it is the one they took, and auto walk goes through it after
-- them. Any button, or LT + RT again, stops it.
FOLLOW = nil
function follow_start(it)
	FOLLOW = { obj = it.obj, label = (it.label or "them"):gsub(",.*$", ""), start = frame, next = frame, trail = {} }
	say("Following " .. FOLLOW.label .. ". The D-pad stops it.", true)
end
function follow_stop(msg)
	FOLLOW = nil
	if walk then STOP_WALK() end
	if msg then say(msg, true) end
end
function follow_tick(pressed)
	local f = FOLLOW
	if not f then return end
	-- Your own buttons. In a battle, talking, a menu, or a few seconds after any of them (the A
	-- presses that see a battle through), they do not stop it: it carries on after. Out in the open,
	-- a button other than the D-pad (a menu, talking to someone) waits for you a few seconds; the
	-- D-pad or the stick (walking off yourself) stops it.
	-- (a menu is up: one read since A or B was last pressed, and not a battle's)
	local menu_up = last_menu_spoken > (MENU_AB_FRAME or -1) and last_menu_spoken > (battle_seen_frame or -1000)
	local busy = in_battle() or frame - (battle_seen_frame or -1000) < 240 or frame - last_dialogue_frame < 120 or menu_up
	if busy then f.idle = frame end
	if last_button_frame == frame and frame - f.start > 10 and not lt_held then
		local n = last_button_name
		local dir = n == "up" or n == "down" or n == "left" or n == "right"
		if dir and not busy and frame - (f.idle or -1000) > 60 and frame - (f.btn or -1000) > 240 then
			follow_stop("Stopped following " .. f.label .. ".") return
		end
		if not dir then f.btn = frame end
	end
	local p = f.obj
	if not inram(p, 0x380) or u32(p + 0x37c) == 0 then follow_stop(f.label .. " is no longer here. Stopped following.") return end
	local theirs, mine = u16(p + 6), u16(MAPID)
	local x, z = s32(p + 0x44) / 4096, s32(p + 0x4C) / 4096
	-- where they were last seen in each place (on their way through it)
	if theirs == mine or not f.trail[theirs] or frame - f.trail[theirs].frame > 2 then
		f.trail[theirs] = { x = x, z = z, frame = frame }
	end
	if mine ~= f.here then f.here, f.tries, f.next = mine, 0, frame + 60 end   -- (just come through: let the place settle)
	if busy or frame - (f.idle or -1000) < 60 or frame - (f.btn or -1000) < 240 or frame < f.next then return end
	local px, _, pz = player_pos()
	if not px then return end
	if theirs ~= mine then
		-- gone on: through the door or exit nearest where they were last seen here
		if walk then return end
		local seen = f.trail[mine]
		if not seen then
			local m = MAPIDS[theirs]
			follow_stop(f.label .. " is in " .. (m and m[2] or "another place") .. ", and I did not see which way they went. Stopped following.")
			return
		end
		if (f.tries or 0) >= 3 then follow_stop("Could not get through after " .. f.label .. ". Stopped following.") return end
		local best, bd = nil, 8 * 8
		for _, it in ipairs(build_nearby_g()) do
			if (it.kind == 0 or it.kind == 1) and not it.elsewhere and it.x then
				local dd = (it.x - seen.x) ^ 2 + (it.z - seen.z) ^ 2
				if dd < bd then best, bd = it, dd end
			end
		end
		if not best then follow_stop(f.label .. " went out of here, but I cannot find the way they took. Stopped following.") return end
		f.tries = (f.tries or 0) + 1
		f.next = frame + 60
		say("After " .. f.label .. ", through " .. (best.label or "the way out") .. ".", true)
		sel_item = best
		START_WALK()
		return
	end
	local d = math.sqrt((x - px) ^ 2 + (z - pz) ^ 2)
	if walk and walk.item and walk.item.player and d < 1.6 then STOP_WALK() return end
	if not walk and d > 3 then
		f.next = frame + 30
		sel_item = { label = f.label, x = x, z = z, obj = p, posoff = 0x44, player = true }
		START_WALK()
	end
end

-- The controller:
--   pressing in the left stick: everyone's HP and MP (in a battle too)
--   pressing in the right stick: gold (in a shop too)
-- Left trigger combinations:
--   LT + right / left on the D-pad: next / previous category of nearby things
--   LT + down / up on the D-pad: next / previous thing in that category
--   LT + pressing in the left stick: walk to the thing you picked
--   LT + pressing in the right stick: the 3D beacon to it
--   LT + the top face button (Y): the route to it, step by step (how far to go while the beacon is on)
Y_NAMES = { "y", "b4" }
BACK_NAMES = { "back", "select", "view", "b7" }
RT_NAMES = { "righttrigger", "triggerright", "rt", "z-" }
--   LT + RT (the right trigger): the story guide, where to go next (LT + Back does it too)
--   LT + RB (the right bumper), on another player in the Players list: follow them
RB_NAMES = { "rightshoulder", "rb", "r1", "b6" }
local function handle_pad_combos(k)
	if not lt_held then
		if pad_edge(k, L3_NAMES) then say_party(true) end
		if pad_edge(k, R3_NAMES) then say_gold() end
		return
	end
	-- keep the D-pad and that face button away from the game while the trigger is held
	pcall(function() joypad.set({ Up = false, Down = false, Left = false, Right = false, X = false, Select = false, R = false }) end)
	if pad_edge(k, DPAD.right) then step_category(1) end
	if pad_edge(k, DPAD.left) then step_category(-1) end
	if pad_edge(k, DPAD.down) then step_nearby(1) end
	if pad_edge(k, DPAD.up) then step_nearby(-1) end
	if pad_edge(k, L3_NAMES) then if walk then stop_walk("Stopped.") else start_walk() end end
	if pad_edge(k, R3_NAMES) then
		if BEACON or (sel_item and sel_item.code == here_code()) then beacon_toggle()
		else say("Pick something on the list first.") end
	end
	if pad_edge(k, Y_NAMES) then
		if BEACON then beacon_status() else route_request() end
	end
	if pad_edge(k, RT_NAMES) or pad_edge(k, BACK_NAMES) then say_guide() end
	if pad_edge(k, RB_NAMES) then
		-- (on another player, in the Players list: follow them about, till any button)
		if FOLLOW then follow_stop("Stopped following " .. FOLLOW.label .. ".")
		elseif sel_item and sel_item.player and not sel_item.elsewhere and sel_item.obj then follow_start(sel_item)
		else say("Pick another player in the Players list first.") end
	end
end

------------------------------------------------------------------------------ route ---------
-- Spoken directions along the planned route to the thing picked on the list: the same planner
-- as walking there, but you walk it yourself. "Up" and "left" are as on screen right now.
route = nil
counter_route = false
function route_request(beacon)
	local it = sel_item
	if not it then say("Pick something on the list first.") return end
	if it.code and it.code ~= here_code() then say("Pick something here first.") return end
	local px, py, pz = player_pos()
	if not px then say("Cannot plan a route right now.") return end
	local nv = nav_for()
	if not nv then say(it.label .. ", " .. directions_to(it.x, it.z) .. ". There is no map of the walls here to plan a route.", true) return end
	if reach_mark then reach_mark({ it }) end
	if it.unreachable then say(unreachable_msg(it), true) return end
	nv.bb = {}
	local gx, gz = it.x, it.z
	if it.nx then
		-- a door: go to just in front of it, on your side
		local sgn = ((px - it.x) * it.nx + (pz - it.z) * it.nz) >= 0 and 1 or -1
		if it.facing then sgn = 1 end
		gx, gz = it.x + it.nx * sgn * 1.2, it.z + it.nz * sgn * 1.2
	elseif it.thing and not it.item and (it.rot or sign_entry(it)) and sign_front(nv, it) then
		-- a sign: the route goes to the side it can be read from
		local fr = sign_front(nv, it)
		gx, gz, counter_route = fr.x, fr.z, "sign"
	elseif it.obj and not it.monster and not it.boss then
		-- someone behind a counter: the route goes to the front of it
		local ap = counter_approach(nv, it.x, it.z, it.y0 or py or 0, it.obj)
		if ap then gx, gz, counter_route = ap.x, ap.z, true else counter_route = false end
	end
	if math.sqrt((gx - px) ^ 2 + (gz - pz) ^ 2) < 1.2 then
		if beacon then beacon_stop() end
		say(it.label .. " is " .. directions_to(it.x, it.z) .. ".", true)
		return
	end
	local avoid = avoid_list(it.x, it.z, px, pz)
	nv.py = select(2, player_pos())
	if beacon then
		local ok = sound and select(1, pcall(sound.ready)) and sound.ready()
		if not ok then
			say(sound and "No sound: the file openal_soft.dll is missing from the DQ9 access folder." or
				"The beacon needs the new game part of the mod: run Install DQ9 Access.bat once.", true)
			return
		end
		pcall(steam_audio_check)
		beacon_start(it, gx, gz, nv, avoid, (it.obj or it.rot) and counter_route or nil)
		return
	end
	route = { it = it, sx = px, sz = pz, gx = gx, gz = gz, start = frame, counter = (it.obj or it.rot) and counter_route or nil,
		co = coroutine.create(function()
			local p, rem = plan_path(nv, px, py, pz, gx, gz, it.y0 and (it.y0 + 1) or nil, 0.45, true, 20000, avoid)
			for _, cl in ipairs({ 0.3, 0.2 }) do
				if rem > 1.0 and (gx - px) ^ 2 + (gz - pz) ^ 2 < 1600 then
					local p2, rem2 = plan_path(nv, px, py, pz, gx, gz, it.y0 and (it.y0 + 1) or nil, cl, true, 20000, avoid)
					if rem2 < rem - 0.4 then p, rem = p2, rem2 end
				end
			end
			p, rem = plan_past_doors(nv, px, py, pz, gx, gz, it.y0 and (it.y0 + 1) or nil, avoid, p, rem)
			if rem > 1.5 then
				local p2, rem2 = find_path(nv, px, pz, gx, gz, 0.3, false, 20000, avoid)
				if rem2 < rem - 1 then p, rem = p2, rem2 end
			end
			return p, rem
		end) }
end
local function dirs_between(fx, fz, tx, tz)
	local ux, uz, rx, rz = screen_axes()
	local dx, dz = tx - fx, tz - fz
	local f, r = dx * ux + dz * uz, dx * rx + dz * rz
	local a = steps(f, f >= 0 and "up" or "down")
	local b = steps(r, r >= 0 and "right" or "left")
	if a and b then return math.abs(f) >= math.abs(r) and (a .. ", " .. b) or (b .. ", " .. a) end
	return a or b
end
function route_step()
	if not route then return end
	local ok, p, rem = plan_resume(route.co)
	if not ok then route = nil say("Could not plan a route.") return end
	if coroutine.status(route.co) ~= "dead" then
		if frame - route.start > 1800 then route = nil say("Could not plan a route.") end
		if frame - route.start == 90 then queue("Working out the route.") end
		return
	end
	local r = route
	route = nil
	local ux, uz, rx, rz = screen_axes()
	local pts = { { r.sx, r.sz } }
	for _, q in ipairs(p or {}) do pts[#pts + 1] = q end
	-- each leg: straight up, down, left or right, or a diagonal
	local legs = {}
	local function add(kind, n, n2)
		local last = legs[#legs]
		if last and last.kind == kind then last.n, last.n2 = last.n + n, (last.n2 or 0) + (n2 or 0)
		else legs[#legs + 1] = { kind = kind, n = n, n2 = n2 } end
	end
	for i = 2, #pts do
		local dx, dz = pts[i][1] - pts[i - 1][1], pts[i][2] - pts[i - 1][2]
		local f, s = dx * ux + dz * uz, dx * rx + dz * rz
		local af, as = math.abs(f), math.abs(s)
		local v, h = f >= 0 and "up" or "down", s >= 0 and "right" or "left"
		if af >= 0.2 or as >= 0.2 then
			if as < 0.4 * af then add(v, af)
			elseif af < 0.4 * as then add(h, as)
			elseif math.abs(af - as) < 0.35 * math.max(af, as) then add(v .. " and " .. h, math.max(af, as))
			elseif af > as then add(v, af) add(h, as)
			else add(h, as) add(v, af) end
		end
	end
	local words = {}
	for _, l in ipairs(legs) do
		local n = math.floor(l.n + 0.5)
		if n >= 1 then
			if l.kind:find(" and ") then
				words[#words + 1] = n .. (n == 1 and " step " or " steps ") .. "diagonally " .. l.kind
			else
				words[#words + 1] = steps(l.n, l.kind)
			end
		end
	end
	local label = r.it.label
	local tail, here
	local last = pts[#pts]
	local rest = dirs_between(last[1], last[2], r.it.x, r.it.z)
	if (rem or 0) > 1.5 then
		local person = r.it.obj and not r.it.thing and not r.it.item and not r.it.monster
		local counter = person and rest and (rem or 0) < 3.3 and not rest:find(",") and ", most likely across a counter; face it and press A to talk" or ""
		tail = "that is as close as the way goes" .. (rest and ("; it is then " .. rest .. counter) or "")
		here = "you are as close as the way goes" .. (rest and (". It is " .. rest .. counter) or "")
	elseif r.counter == "sign" then
		tail = rest and ("then it is " .. rest .. "; face it and press A to read it") or "then face it and press A to read it"
		here = rest and ("it is " .. rest .. "; face it and press A to read it") or "face it and press A to read it"
	elseif r.counter then
		tail = rest and ("then it is " .. rest .. " across the counter; face it and press A to talk") or "then talk across the counter"
		here = rest and ("it is " .. rest .. " across the counter; face it and press A to talk") or "talk across the counter"
	elseif r.it.nx or r.it.kind == 1 then
		tail = r.it.kind == 1 and "then walk into the door" or "then walk on through"
	else
		tail = "then you are there"
	end
	if #words == 0 then say(label:gsub("^%l", string.upper) .. ": " .. (here or tail) .. ".", true) return end
	local more = ""
	if #words > 8 then
		for i = #words, 9, -1 do table.remove(words, i) end
		more = ", and after that press again for the rest"
		tail = nil
	end
	say("Route to " .. label .. ": " .. table.concat(words, ", then ") .. (tail and (", " .. tail) or more) .. ".", true)
end

------------------------------------------------------------------------------ beacon --------
-- The 3D beacon (left trigger + right stick, or F): walk there yourself, following a knock placed
-- all round you on headphones where the next turn of the way is. Faster the nearer that turn is;
-- lower when it is behind you; a second, higher knock with it when you are heading straight for
-- it; a chime at each turn and on arriving. "Ahead" is up on the screen, the way the D-pad walks
-- you. The way is worked out again when you wander off it.
BEACON = nil
-- the only way passes in front of a house door (Bloomingdale's street past the workshop's two
-- doors): go by it after all, rather than not at all
function plan_past_doors(nv, sx, sy, sz, gx, gz, gy, avoid, p, rem)
	LAST_THROUGH = nil
	if rem <= 1.0 then return p, rem end
	local av2, any = {}, false
	-- (first keeping off just the doorway itself, then not at all)
	for _, a in ipairs(avoid) do
		if a.tdoor then
			any = true
			local cx, cz = (a.x0 + a.x1) / 2, (a.z0 + a.z1) / 2
			av2[#av2 + 1] = { x0 = cx - 0.45, x1 = cx + 0.45, z0 = cz - 0.45, z1 = cz + 0.45, y0 = a.y0, y1 = a.y1, pad = 0.05, tdoor = true }
		else av2[#av2 + 1] = a end
	end
	if not any then return p, rem end
	local p2, rem2 = plan_path(nv, sx, sy, sz, gx, gz, gy, 0.3, true, 30000, av2)
	if rem2 < rem - 0.4 then p, rem = p2, rem2 end
	if rem <= 1.0 then return p, rem end
	local av3 = {}
	for _, a in ipairs(avoid) do if not a.tdoor then av3[#av3 + 1] = a end end
	p2, rem2 = plan_path(nv, sx, sy, sz, gx, gz, gy, 0.3, true, 30000, av3)
	if rem2 < rem - 0.4 then
		-- (and the route goes in at a door: the way is through that building, Bloomingdale's
		-- workshop from its yard; say which door, for the walk to go on through it)
		local prev = { sx, sz }
		for _, q in ipairs(p2 or {}) do
			for _, a in ipairs(avoid) do
				if a.tdoor and not LAST_THROUGH then
					local cx, cz = (a.x0 + a.x1) / 2, (a.z0 + a.z1) / 2
					local vx, vz = q[1] - prev[1], q[2] - prev[2]
					local L2 = vx * vx + vz * vz
					local t = L2 > 0 and math.max(0, math.min(1, ((cx - prev[1]) * vx + (cz - prev[2]) * vz) / L2)) or 0
					local qx, qz = prev[1] + t * vx, prev[2] + t * vz
					if (qx - cx) ^ 2 + (qz - cz) ^ 2 < 0.5 then LAST_THROUGH = { x = cx, z = cz, id = a.door_id, label = a.door_label } end
				end
			end
			prev = q
		end
		return p2, rem2
	end
	return p, rem
end
function beacon_stop(msg)
	BEACON = nil
	if msg then say(msg, true) end
end
function beacon_plan(b, nv, px, py, pz)
	local gx, gz, gy, avoid = b.gx, b.gz, b.gy, b.avoid
	b.co = coroutine.create(function()
		local p, rem = plan_path(nv, px, py, pz, gx, gz, gy, 0.45, true, 20000, avoid)
		for _, cl in ipairs({ 0.3, 0.2 }) do
			if rem > 1.0 and (gx - px) ^ 2 + (gz - pz) ^ 2 < 1600 then
				local p2, rem2 = plan_path(nv, px, py, pz, gx, gz, gy, cl, true, 20000, avoid)
				if rem2 < rem - 0.4 then p, rem = p2, rem2 end
			end
		end
		p, rem = plan_past_doors(nv, px, py, pz, gx, gz, gy, avoid, p, rem)
		if rem > 1.5 then
			local p2, rem2 = find_path(nv, px, pz, gx, gz, 0.3, false, 20000, avoid)
			if rem2 < rem - 1 then p, rem = p2, rem2 end
		end
		return p, rem
	end)
	b.plan_start = frame
end
function beacon_start(it, gx, gz, nv, avoid, counter)
	local px, py, pz = player_pos()
	walk = nil                 -- the beacon takes over from an auto walk: you walk yourself now
	BEACON = { it = it, label = it.label, gx = gx, gz = gz, gy = it.y0 and (it.y0 + 1) or nil, avoid = avoid, counter = counter,
	           code = here_code(), path = nil, pi = 1, next_knock = frame, best = 1e9, progress = frame,
	           obj = (not counter) and it.obj or nil, posoff = it.posoff or 0x24, moved = frame }
	beacon_plan(BEACON, nv, px, py, pz)
	say("Beacon to " .. it.label .. ".", true)
end
function beacon_step()
	local b = BEACON
	if not b then return end
	if here_code() ~= b.code then beacon_stop() return end
	local px, py, pz = player_pos()
	if not px then return end
	-- quiet while someone talks, a menu is open, a scene plays or a battle is on; on again after
	if u8(0x02109DA4) ~= 1 or in_battle() or frame - last_dialogue_frame < 20 then
		b.next_knock = math.max(b.next_knock, frame + 20)
		b.progress = frame
		b.lock_at = nil
		return
	end
	-- someone who walks about: follow them, working the way out again when they have moved
	if b.obj and inram(b.obj, 0x80) then
		local ox, oz = s32(b.obj + b.posoff) / 4096, s32(b.obj + b.posoff + 8) / 4096
		if (ox - b.gx) ^ 2 + (oz - b.gz) ^ 2 > 2.25 and frame - b.moved > 90 and not b.co then
			b.gx, b.gz, b.moved = ox, oz, frame
			local nv = nav_for()
			if nv then nv.py = py beacon_plan(b, nv, px, py, pz) end
		end
	end
	if b.co then
		local ok, p, rem = plan_resume(b.co)
		if not ok then b.co = nil
		elseif coroutine.status(b.co) == "dead" then
			b.co, b.path, b.pi, b.rem = nil, p or {}, 1, rem or 0
			b.best, b.progress = 1e9, frame
		end
	end
	-- arrived
	local gd = math.sqrt((b.gx - px) ^ 2 + (b.gz - pz) ^ 2)
	-- the way ends short of it (a counter, a fence) and you are at that end: stop here
	local endp = b.path and b.path[#b.path]
	if not b.co and (b.rem or 0) > 1.5 and endp and ((endp[1] - px) ^ 2 + (endp[2] - pz) ^ 2) < 0.64
		and gd >= (b.it.obj and 1.2 or 0.8) then
		pcall(sound.play, "chime", 0, 0, -0.5, 0.8)
		local ux, uz, rx, rz = screen_axes()
		local f, r = (b.gx - px) * ux + (b.gz - pz) * uz, (b.gx - px) * rx + (b.gz - pz) * rz
		local face = math.abs(f) >= math.abs(r) and (f >= 0 and "up" or "down") or (r >= 0 and "right" or "left")
		local person = b.it.obj and not b.it.thing and not b.it.item and not b.it.monster
		local msg = "As close as the way goes. " .. b.label:gsub("^%l", string.upper) .. " is " .. directions_to(b.gx, b.gz)
		if person and gd < 3.3 and math.min(math.abs(f), math.abs(r)) < 0.8 then
			msg = msg .. ", most likely across a counter. Face " .. face .. " and press A to talk"
		end
		beacon_stop(msg .. ".")
		return
	end
	if gd < (b.it.obj and 1.2 or 0.8) then
		pcall(sound.play, "chime", 0, 0, -0.5, 0.8)
		-- which way to face: up, down, left or right on the screen
		local ux, uz, rx, rz = screen_axes()
		local tx, tz = b.gx, b.gz
		if b.it.x and b.counter then tx, tz = b.it.x, b.it.z end
		local f, r = (tx - px) * ux + (tz - pz) * uz, (tx - px) * rx + (tz - pz) * rz
		local face = math.abs(f) >= math.abs(r) and (f >= 0 and "up" or "down") or (r >= 0 and "right" or "left")
		local what
		if b.counter == "sign" then what = ". Face " .. face .. " and press A to read it"
		elseif b.counter then what = ". Face " .. face .. " and press A to talk across the counter"
		elseif b.it.kind == 1 then what = ". Walk " .. face .. " into the door"
		elseif b.it.kind == 0 then what = ". Walk " .. face .. " to go through"
		elseif b.it.monster then what = ". It is " .. face .. " from you; walk into it to fight"
		elseif b.it.obj and not b.it.thing then what = ". Face " .. face .. " and press A to talk"
		else what = ". It is " .. face .. " from you; face it and press A" end
		beacon_stop("Arrived at " .. b.label .. what .. ".")
		return
	end
	-- the next turn of the way: passed ones are left behind
	local path = b.path or {}
	local wp = path[b.pi]
	while wp and ((wp[1] - px) ^ 2 + (wp[2] - pz) ^ 2) < 0.64 do
		b.pi = b.pi + 1
		wp = path[b.pi]
		b.best, b.progress = 1e9, frame
		if wp and TURN_CHIME_ON then pcall(sound.play, "chime", 0, 0, -0.5, 0.45 * BEACON_VOL / 10) end
		if wp and TURN_SPEECH_ON then say("Then " .. beacon_leg(px, pz, wp[1], wp[2]) .. ".", true) end
	end
	local tx, tz = b.gx, b.gz
	if wp then tx, tz = wp[1], wp[2] end
	local dx, dz = tx - px, tz - pz
	local d = math.sqrt(dx * dx + dz * dz)
	-- wandered off the way, or getting no nearer: work it out again from here
	if not b.co then
		if d < b.best - 0.3 then b.best, b.progress = d, frame end
		local off = false
		if wp and b.pi > 1 then
			local a = path[b.pi - 1]
			off = seg_dist2(px, pz, a[1], a[2], wp[1], wp[2]) > 2.5 * 2.5
		end
		if off or frame - b.progress > 360 then
			local nv = nav_for()
			if nv then nv.py = py beacon_plan(b, nv, px, py, pz) end
		end
	end
	-- the knock
	if frame >= b.next_knock then
		local ux, uz, rx, rz = screen_axes()
		local f, r = dx * ux + dz * uz, dx * rx + dz * rz
		local ang = (math.atan2 or math.atan)(r, f)          -- 0 straight ahead (up), more than 0 to the right
		local hd = math.max(0.6, math.min(d, 12))
		local sx, sz = math.sin(ang) * hd, -math.cos(ang) * hd
		local behind = math.abs(ang) > 1.75
		local okb, blocked = pcall(sound_blocked, tx, tz)
		blocked = okb and blocked or 0
		pcall(sound.play, "knock", sx, 0, sz, 1.25 * BEACON_VOL / 10, behind and 0.7 or 1.0, blocked)
		if math.abs(ang) < 0.25 then b.lock_at, b.lock_pos, b.lock_blocked = frame + 4, { sx, sz }, blocked end
		b.next_knock = frame + math.floor(60 * math.max(0.18, math.min(1.1, 0.12 + d * 0.09)) + 0.5)
	end
	if b.lock_at and frame >= b.lock_at then
		pcall(sound.play, "lock", b.lock_pos[1], 0, b.lock_pos[2], 0.9 * BEACON_VOL / 10, 1.0, b.lock_blocked or 0)
		b.lock_at = nil
	end
end
-- one leg of the way, as you would walk it on the D-pad: "5 steps left" (and "2 steps up" when it
-- is slanted)
function beacon_leg(x0, z0, x1, z1)
	local ux, uz, rx, rz = screen_axes()
	local dx, dz = x1 - x0, z1 - z0
	local f, r = dx * ux + dz * uz, dx * rx + dz * rz
	local a = steps(f, f >= 0 and "up" or "down")
	local c = steps(r, r >= 0 and "right" or "left")
	if a and c then
		if math.abs(f) >= math.abs(r) then
			return math.abs(r) < 0.35 * math.abs(f) and a or (a .. " and " .. c)
		end
		return math.abs(f) < 0.35 * math.abs(r) and c or (c .. " and " .. a)
	end
	return a or c or "a step"
end
-- where the beacon is taking you, said when you ask (the route key while the beacon is on)
function beacon_status()
	local b = BEACON
	local px, _, pz = player_pos()
	if not b or not px then return end
	if b.co then say("Working out the way to " .. b.label .. ".", true) return end
	local path = b.path or {}
	local x, z, left = px, pz, 0
	for i = b.pi, #path do
		left = left + math.sqrt((path[i][1] - x) ^ 2 + (path[i][2] - z) ^ 2)
		x, z = path[i][1], path[i][2]
	end
	left = left + math.sqrt((b.gx - x) ^ 2 + (b.gz - z) ^ 2)
	local n = math.max(1, math.floor(left + 0.5))
	local t = b.label .. ", " .. n .. (n == 1 and " step" or " steps") .. " to go. "
	local wp = path[b.pi]
	if wp then
		t = t .. "Next: " .. beacon_leg(px, pz, wp[1], wp[2])
		local nx = path[b.pi + 1] or { b.gx, b.gz }
		if (nx[1] - wp[1]) ^ 2 + (nx[2] - wp[2]) ^ 2 > 0.8 then
			t = t .. ", then " .. beacon_leg(wp[1], wp[2], nx[1], nx[2])
		end
		t = t .. "."
	else
		t = t .. beacon_leg(px, pz, b.gx, b.gz) .. "."
	end
	say(t, true)
end
function beacon_toggle()
	if BEACON then beacon_stop("Beacon off.") return end
	route_request(true)
end

-- The auto walk beep tells you how near you are, like a parking sensor: slow when you are far
--   from where you are going (about one a second from 25 steps away or more), faster and faster
--   as you get closer (about eight a second for the last step), and higher in pitch too. The
--   distance is along the way, not as the crow flies. It beeps while you are moving; while you are
--   standing still (working out the way, turning, held up by something) a soft low knock about
--   once a second instead, so you know it is still on.
WALK_BEEP_NEXT = 0
wbeep = { x = nil, z = nil, moved = 0, still = 0, knock_next = 0 }
-- The auto walk beep, louder than a sound can be played at once: the same beep on two or three
-- sounds together adds up (volume 10 is a little over twice the old loudest)
function walk_beep_sound(pitch)
	local g = 2.2 * WALK_BEEP_VOL / 10
	local copies = math.max(1, math.ceil(g))
	for _ = 1, copies do pcall(sound.play, "beep", 0, 0, -1, g / copies, pitch or 1.0) end
end
local function walk_left(px, pz)
	local left
	if walk.path and walk.pi then
		local x, z = px, pz
		left = 0
		for i = walk.pi, #walk.path do
			local q = walk.path[i]
			left = left + math.sqrt((q[1] - x) ^ 2 + (q[2] - z) ^ 2)
			x, z = q[1], q[2]
		end
		left = left + math.sqrt(((walk.tx0 or walk.x) - x) ^ 2 + ((walk.tz0 or walk.z) - z) ^ 2)
	else
		left = math.sqrt(((walk.tx0 or walk.x) - px) ^ 2 + ((walk.tz0 or walk.z) - pz) ^ 2)
	end
	return left
end
function walk_beep()
	if not walk or not sound or not WALK_BEEP_ON or WALK_BEEP_VOL <= 0 then
		wbeep.x, wbeep.moved, wbeep.still = nil, 0, 0
		return
	end
	local px, _, pz = player_pos()
	if not px then return end
	if not wbeep.x or wbeep.walk ~= walk then
		-- a new walk: a beep straight away, so you know it has started
		wbeep.x, wbeep.z, wbeep.moved, wbeep.still, wbeep.walk = px, pz, 0, 0, walk
		local left0 = walk_left(px, pz)
		walk_beep_sound(walk_beep_pitch(left0))
		wbeep.next = frame + walk_beep_gap(left0)
		wbeep.knock_next = frame + 60
		return
	end
	local d = math.sqrt((px - wbeep.x) ^ 2 + (pz - wbeep.z) ^ 2)
	wbeep.x, wbeep.z = px, pz
	if d > 3 then d = 0 end                      -- (put somewhere else: a scene, a door)
	if d > 0.01 then
		wbeep.moved = wbeep.moved + d
		wbeep.still = 0
	else
		wbeep.still = wbeep.still + 1
	end
	local left = walk_left(px, pz)
	-- moving: the next beep comes sooner the nearer you are
	if wbeep.still <= 10 and frame >= (wbeep.next or 0) then
		walk_beep_sound(walk_beep_pitch(left))
		wbeep.next = frame + walk_beep_gap(left)
		wbeep.knock_next = frame + 60
	elseif wbeep.still <= 10 and wbeep.next and wbeep.next > frame + walk_beep_gap(left) then
		-- (got much nearer since the last beep: do not wait out a long gap)
		wbeep.next = frame + walk_beep_gap(left)
	elseif wbeep.still > 30 and frame >= wbeep.knock_next then
		-- standing still: a soft low knock, once a second
		pcall(sound.play, "knock", 0, 0, -1, 0.5 * WALK_BEEP_VOL / 10, 0.6)
		wbeep.knock_next = frame + 60
	end
end
-- frames to the next beep: 60 (a second) from 25 steps away, down to 7 at the target
function walk_beep_gap(left)
	local t = math.max(0, math.min(1, left / 25))
	return math.floor(7 + 53 * t ^ 0.8 + 0.5)
end
-- higher the nearer you are: an octave up over the last 20 steps
function walk_beep_pitch(left)
	local t = math.max(0, math.min(1, (20 - left) / 20))
	return 0.8 * (2 ^ t)
end

------------------------------------------------------------------------------ mod settings --
-- An extra item at the end of the game's Misc. menu: "Mod settings". Down from the last item
-- (Quick Save) or up from the first (Heal All) gets to it, as the menu wraps round; A opens the
-- mod's settings. While you are on it, or in the settings, the game does not get the D-pad, A
-- or B (the buttons are read as you press them: joypad.getraw).
SETTINGS_FILE = DIR .. "dq9-access-settings.txt"
-- Steam Audio places the sounds (the game's part of the mod from patch 6). When it could not
-- start, say so once, with the first beacon: the knocks are then only panned left and right.
function steam_audio_check()
	if STEAM_AUDIO_TOLD or not sound or not sound.engine then return end
	local ok, got = pcall(sound.engine)
	if ok and got == "plain" then
		STEAM_AUDIO_TOLD = true
		queue("Steam Audio did not start (phonon.dll missing from the DQ9 access folder?), so the knocks are only panned left and right.")
	end
end
-- How much a wall is in the way of a sound at (tx, tz) from where you are, 0 to 1: three lines
-- to it side by side, half a step apart, and how many of them the game's walls at your height
-- cut. (Round a corner it is partly in the way, and the sound is partly muffled.)
function sound_blocked(tx, tz)
	local n = nav_ready and nav_ready()
	local px, py, pz = player_pos()
	if not n or not n.wb or not px then return 0 end
	local dx, dz = tx - px, tz - pz
	local d = math.sqrt(dx * dx + dz * dz)
	if d < 0.6 then return 0 end
	local ux, uz = dx / d, dz / d
	local h = floor_near(n, px, pz, py, 1.5) or py
	local walls, seen = {}, {}
	local steps = math.ceil(d / (NB * 0.5)) + 1
	for i = 0, steps do
		local x, z = px + dx * i / steps, pz + dz * i / steps
		for a = -1, 1 do for b = -1, 1 do
			local bl = n.wb[(math.floor(x / NB) + a) * 100000 + math.floor(z / NB) + b]
			if bl then for _, w in ipairs(bl) do if not seen[w] then seen[w] = true walls[#walls + 1] = w end end end
		end end
	end
	local cut = 0
	for k = -1, 1 do
		local ox, oz = -uz * 0.25 * k, ux * 0.25 * k
		local x0, z0, x1, z1 = px + ox, pz + oz, tx + ox, tz + oz
		for _, w in ipairs(walls) do
			if seg_cross(x0, z0, x1, z1, w[1], w[2], w[3], w[4]) and wall_in_band(w, h, (x0 + x1) / 2, (z0 + z1) / 2) then cut = cut + 1 break end
		end
	end
	return cut / 3
end
SETTINGS = {
	{ name = "Auto walk beep", get = function() return WALK_BEEP_ON end, set = function(v) WALK_BEEP_ON = v end, key = "walk_beep" },
	{ name = "Auto walk beep volume", level = true, get = function() return WALK_BEEP_VOL end, set = function(v) WALK_BEEP_VOL = v end, key = "walk_beep_volume" },
	{ name = "Beacon volume", level = true, get = function() return BEACON_VOL end, set = function(v) BEACON_VOL = v end, key = "beacon_volume" },
	{ name = "Beacon chime at each turn", get = function() return TURN_CHIME_ON end, set = function(v) TURN_CHIME_ON = v end, key = "turn_chime" },
	{ name = "Beacon says each turn of the way", get = function() return TURN_SPEECH_ON end, set = function(v) TURN_SPEECH_ON = v end, key = "turn_speech" },
	{ name = "Test the beacon on headphones", action = "test" },
	{ name = "Bump sound when you walk into something", get = function() return BUMP_SOUND_ON end, set = function(v) BUMP_SOUND_ON = v end, key = "bump_sound" },
	{ name = "Blocked alert, when you walk into something", get = function() return ALERTS_ON end, set = function(v) ALERTS_ON = v end, key = "blocked_alert" },
	{ name = "Say the position in menus, such as 2 of 6", get = function() return SAY_POSITION_IN_MENUS end, set = function(v) SAY_POSITION_IN_MENUS = v end, key = "menu_position" },
	{ name = "Say people and monsters coming close", get = function() return NEARBY_ALERTS end, set = function(v) NEARBY_ALERTS = v end, key = "nearby_alerts" },
	{ name = "Close", action = "close" },
}
function settings_load()
	local f = io.open(SETTINGS_FILE, "r")
	if not f then return end
	SETTINGS_LOADING = true
	for line in f:lines() do
		local k, v = line:match("^%s*([%w_]+)%s*=%s*(%S+)")
		for _, s in ipairs(SETTINGS) do
			if s.key and s.key == k then
				if s.level then local n = tonumber(v) if n then s.set(math.max(0, math.min(10, math.floor(n)))) end
				else s.set(v == "on" or v == "true") end
			end
		end
	end
	SETTINGS_LOADING = false
	f:close()
end
function settings_save()
	local f = io.open(SETTINGS_FILE, "w")
	if not f then return end
	f:write("# DQ9 Access settings (Mod settings, at the end of the game's Misc. menu)\n")
	for _, s in ipairs(SETTINGS) do
		if s.key then
			local v = s.get()
			f:write(s.key .. " = " .. (s.level and tostring(v) or (v and "on" or "off")) .. "\n")
		end
	end
	f:close()
end
function setting_text(s, i)
	local t = s.name
	if s.get then
		local v = s.get()
		t = t .. ", " .. (s.level and tostring(v) or (v and "on" or "off"))
	end
	return t .. ", " .. i .. " of " .. #SETTINGS
end
MS = { on_item = false, open = false, sel = 1, prev = {}, inject = nil, test = nil }
MS_BUTTONS = { "Up", "Down", "Left", "Right", "A", "B" }
function misc_menu_now()
	if u8(0x02109DA4) == 1 then return nil end
	local m = cstring(MENU, 700)
	if not m:find("^<CURSOR=%d+>Misc%.") then return nil end
	local cursor = tonumber(m:match("^<CURSOR=(%d+)>"))
	local count = 0
	for _ in m:gmatch("<N=%d+>") do count = count + 1 end
	if count == 0 then return nil end
	return cursor, count
end
function misc_say_item(cursor, count)
	local m = cstring(MENU, 700)
	local name = m:match("<N=" .. cursor .. ">(.-)</N>")
	name = name and clean(name) or "item"
	say(name .. (SAY_POSITION_IN_MENUS and (", " .. (cursor + 1) .. " of " .. (count + 1)) or ""), true)
end
function ms_say_item(count)
	say("Mod settings" .. (SAY_POSITION_IN_MENUS and (", " .. (count + 1) .. " of " .. (count + 1)) or ""), true)
end
-- the beacon test: a knock in front, to the right, behind and to the left, each said first
function ms_test_step()
	local t = MS.test
	if not t or frame < t.next then return end
	-- (and last, with Steam Audio on and working, the same knock in front again from behind a
	-- wall: muffled, the way the beacon sounds when what it leads to is behind one)
	local spots = { { "In front.", 0, -2 }, { "To the right.", 2, 0 }, { "Behind.", 0, 2 }, { "To the left.", -2, 0 } }
	local okE, eng = pcall(function() return sound.engine and sound.engine() end)
	if okE and eng == "steam" and STEAM_AUDIO_ON ~= false then spots[#spots + 1] = { "In front, behind a wall.", 0, -2, 1.0 } end
	local spot = spots[t.spot]
	if not spot then MS.test = nil say("Done.") return end
	if t.knock == 0 then
		local intro = ""
		if t.spot == 1 then
			if okE and eng == "steam" then intro = (STEAM_AUDIO_ON ~= false) and "Steam Audio is working. " or "Steam Audio is off in the settings. "
			elseif okE and eng == "plain" then intro = "Steam Audio did not start, so this is plain left and right. " end
		end
		say(intro .. spot[1], true) t.knock, t.next = 1, frame + (intro ~= "" and 110 or 50) return
	end
	pcall(sound.play, "knock", spot[2], 0, spot[3], 1.25 * BEACON_VOL / 10, spot[3] > 0.5 and 0.7 or 1.0, spot[4] or 0)
	t.knock = t.knock + 1
	t.next = frame + 26
	if t.knock > 3 then t.spot, t.knock, t.next = t.spot + 1, 0, frame + 40 end
end
function misc_step()
	if not joypad.getraw then return end
	ms_test_step()
	local cursor, count = misc_menu_now()
	if not cursor then
		-- (gone for a moment while the game writes the text afresh: wait a little before
		-- taking the menu as closed)
		MS.gone = (MS.gone or 0) + 1
		if MS.gone < 20 then return end
		if MS.open or MS.on_item then MS.open, MS.on_item = false, false end
		MS.inject, MS.maxc, MS.pc = nil, nil, nil
		return
	end
	MS.gone = 0
	-- (the game writes the menu's text afresh as the cursor moves, and for a frame it can stop
	-- at the item the cursor is on: "Tactics" looked like the last item, and down from it went
	-- to Mod settings. The longest list seen while the menu is open is the real one.)
	MS.maxc = math.max(MS.maxc or 0, count)
	count = MS.maxc
	local was = MS.pc or cursor
	MS.pc = cursor
	local ok, raw = pcall(joypad.getraw)
	if not ok or type(raw) ~= "table" then return end
	local edge = {}
	for _, b in ipairs(MS_BUTTONS) do edge[b] = raw[b] and not MS.prev[b] MS.prev[b] = raw[b] end
	-- a button pressed for the mod stays away from the game until you let go of it
	MS.held = MS.held or {}
	local keep = {}
	for b in pairs(MS.held) do if raw[b] then keep[b] = false else MS.held[b] = nil end end
	if next(keep) then pcall(joypad.set, keep) end
	local function used(b) MS.held[b] = true end
	-- a press made for you (moving the game's cursor round the end of the list)
	if MS.inject then
		local i = MS.inject
		pcall(joypad.set, { [i.button] = true })
		i.frames = i.frames - 1
		if i.frames <= 0 then MS.inject = nil end
		return
	end
	local last = count - 1
	if MS.open then
		pcall(joypad.set, { Up = false, Down = false, Left = false, Right = false, A = false, B = false })
		for _, b in ipairs(MS_BUTTONS) do if edge[b] then used(b) end end
		local s = SETTINGS[MS.sel]
		if edge.Down then MS.sel = MS.sel % #SETTINGS + 1 say(setting_text(SETTINGS[MS.sel], MS.sel), true)
		elseif edge.Up then MS.sel = (MS.sel - 2) % #SETTINGS + 1 say(setting_text(SETTINGS[MS.sel], MS.sel), true)
		elseif (edge.Left or edge.Right) and s.get then
			if s.level then s.set(math.max(0, math.min(10, s.get() + (edge.Right and 1 or -1))))
			else s.set(not s.get()) end
			settings_save()
			say(s.level and tostring(s.get()) or (s.get() and "on" or "off"), true)
			if s.level and sound then
				if s.key == "beacon_volume" then pcall(sound.play, "knock", 0, 0, -2, 1.25 * BEACON_VOL / 10)
				else walk_beep_sound() end
			end
		elseif edge.A then
			if s.action == "close" then MS.open = false ms_say_item(count)
			elseif s.action == "test" then
				if sound and select(2, pcall(sound.ready)) then MS.test = { spot = 1, knock = 0, next = frame }
				elseif sound and sound.engine then say("No 3D sound: Steam Audio did not start (phonon.dll missing from the DQ9 access folder?), or openal_soft.dll is missing.", true)
				else say("No 3D sound: the game part of the mod needs installing again (run Install DQ9 Access.bat).", true) end
			elseif s.get then
				if s.level then s.set(s.get() >= 10 and 0 or s.get() + 1) else s.set(not s.get()) end
				settings_save()
				say(s.level and tostring(s.get()) or (s.get() and "on" or "off"), true)
			end
		elseif edge.B then MS.open = false ms_say_item(count) end
		return
	end
	if MS.on_item then
		pcall(joypad.set, { Up = false, Down = false, A = false })
		if edge.A then used("A") end
		if edge.Down then
			MS.on_item = false
			used("Down")
			if cursor == last then MS.inject = { button = "Down", frames = 4 } else misc_say_item(cursor, count) end
		elseif edge.Up then
			MS.on_item = false
			used("Up")
			if cursor == 0 then MS.inject = { button = "Up", frames = 4 } else misc_say_item(cursor, count) end
		elseif edge.A then
			MS.open = true
			say("Mod settings. Up and down choose, left and right or A change, B goes back. " .. setting_text(SETTINGS[MS.sel], MS.sel), true)
		end
		return
	end
	-- on the last item: down goes to Mod settings; on the first: up does
	-- (judged by where the cursor was before this frame: the game has already moved it for a
	-- press made this frame, and down onto Quick Save went straight on to Mod settings)
	local hold = {}
	if cursor == last then hold.Down = false end
	if cursor == 0 then hold.Up = false end
	if next(hold) then pcall(joypad.set, hold) end
	if (cursor == last and was == last and edge.Down) or (cursor == 0 and was == 0 and edge.Up) then
		used(edge.Down and "Down" or "Up")
		MS.on_item = true
		ms_say_item(count)
	end
end

HELP_LINES = {
	"Access help. Up and Down read a line. Left and Right jump to the first and last line. K or I closes help.",
	"R repeats the last announcement. Press and release Control to stop speech.",
	"W reads your location.",
	"H reads party health. M reads magic points.",
	"L reads the next attribute. Shift plus L reads the previous attribute.",
	"U reads equipment. G reads gold.",
	"I reads the current information. O reads the menu options.",
	"Page Down or N selects the next nearby destination.",
	"Page Up or B selects the previous nearby destination.",
	"V or Control plus Page Down selects the next category.",
	"Control plus Page Up selects the previous category.",
	"D reads directions to the selected destination.",
	"P or Control plus Home requests the route to the selected destination.",
	"J or Control plus End starts or stops Autowalk.",
	"F starts or stops the 3D beacon for manual navigation.",
	"Shift plus M marks the current spot.",
	"Y reads the story guide, including what opens locked doors.",
	"T toggles the alerts.",
	"C saves a debug snapshot.",
	"On a controller, hold the left trigger and press D-pad Left or Right to change category.",
	"Hold the left trigger and press D-pad Up or Down to change destination.",
	"Hold the left trigger and press the left stick to start or stop Autowalk.",
	"Hold the left trigger and press the right stick to start or stop the beacon.",
	"Hold the left trigger and press the top face button for the route.",
	"Hold the left trigger and press the right trigger for the story guide.",
	"Hold the left trigger and press the right bumper to follow another player picked in the Players list. Shift plus J does the same on the keyboard.",
	"On someone's Attributes, or on Whole Party, I goes through it line by line.",
	"Without holding the left trigger, press the left stick for party vitals or the right stick for gold.",
}

-- Optional screen readers all use the same contextual I-key review (from bladestorm360's pull
-- request #6).
ACCESS_DETAILS = dofile(DIR .. "dq9-access-details.lua")(say)
ACCESS_STATISTICS = access_statistics_source()
ACCESS_DETAILS.sources[#ACCESS_DETAILS.sources + 1] = ACCESS_STATISTICS
ACCESS_HELP = {current = function() return "help", HELP_LINES, true end}
ACCESS_ITEM_DETAILS = dofile(DIR .. "dq9-access-item-details.lua")({
	u8 = u8, u16 = u16, u32 = u32, inram = inram, clean = clean, cstring = cstring,
	guest_pointer = function(pointer, length)
		if not pointer or pointer < 0x02000000 or pointer >= 0x03000000 then return end
		local address = 0x02000000 + ((pointer - 0x02000000) & 0x3FFFFF)
		return inram(address, length) and address or nil
	end,
	enabled = function() return u8(0x02109DA4) > 1 and not pending and not fading() end,
	equipment = function()
		local depth = u8(0x02109DA4)
		return depth >= 2 and depth <= 8 and u8(0x02109DAE + depth - 1) == 5 and not equip_popup_open
	end,
	frame = function() return frame end,
	rarity = access_visible_item_rarity, sources = access_visible_inventory_sources,
})
ACCESS_DETAILS.sources[#ACCESS_DETAILS.sources + 1] = ACCESS_ITEM_DETAILS
function access_alchemy_pointer(address, length)
	if not address or address < 0x02000000 or address >= 0x03000000 then return end
	local canonical = 0x02000000 + ((address - 0x02000000) & 0x3FFFFF)
	return inram(canonical,length) and canonical or nil
end
function access_alchemy_book()
	local p = access_alchemy_pointer(u32(LAYOUT_PTR),0x3C)
	if not p or not inram(p - 4,0x40) then return end
	local L, W = p - 4, access_alchemy_pointer(u32(p),62*0x30)
	if W and u16(L+8) >= 62 and box_shown(W,61) and layout_box(L,W,61) == "Alchenomicon" then
		return p
	end
end
function access_alchemy_window(L,id)
	for _, window in ipairs(layout_windows_cached(L)) do
		if window.id & 0xFF == id and window_open(L,window) then return true end
	end
	return false
end
ACCESS_ALCHEMY = dofile(DIR .. "dq9-access-alchemy.lua")({
	u8 = u8, u16 = u16, u32 = u32, inram = inram, cstring = cstring, clean = clean,
	guest_pointer = access_alchemy_pointer, recipe_list = access_alchemy_book,
	recipe_card = access_visible_alchemy_card, vocation_mask = access_visible_recipe_vocations,
	vocations = VOCATIONS, window = access_alchemy_window, layout_box = layout_box, queue = queue,
	enabled = function() return u8(0x02109DA4) > 0 and not in_battle() and not pending and not fading() end,
})
ACCESS_DETAILS.sources[#ACCESS_DETAILS.sources + 1] = ACCESS_ALCHEMY
function access_detail_input(k)
	ACCESS_ITEM_DETAILS.read_at = frame
	if kb_ctrl or kb_shift then return false end
	local pressed, held = {}, false
	for _, name in ipairs({"Up", "Down", "Left", "Right"}) do
		local pad_names = DPAD[name:lower()]
		pressed[name] = k[name] or pad_edge(k, pad_names)
		held = held or keys_prev[name] or pad_edge(keys_prev, pad_names)
	end
	local function mask()
		joypad.set({Up = false, Down = false, Left = false, Right = false})
	end
	if k[KEYS.help] and not gk.on and kb_name == nil then
		ACCESS_DETAILS:toggle(ACCESS_HELP, "Help closed.")
		ACCESS_DETAILS:input(false, {}, held, mask)
		return true
	end
	return ACCESS_DETAILS:input(k[KEYS.info], pressed, held, mask)
end

-- the nearby list on the keyboard: Page Up / Page Down go through the things in a category,
-- with Ctrl through the categories; Ctrl+Home gives the route, Ctrl+End walks there
PAGE_UP, PAGE_DOWN = { "PageUp", "Prior" }, { "PageDown", "Next" }
function any_key(k, names)
	for _, n in ipairs(names) do if k[n] then return true end end
	return false
end
local function handle_keys()
	local k = key_edges()
	if not lt_held and access_detail_input(k) then return end
	handle_pad_combos(k)
	-- Ctrl pressed and let go on its own stops speech (as with a screen reader)
	if kb_ctrl and not kb_ctrl_prev then kb_ctrl_alone = true end
	for key in pairs(k) do
		local l = type(key) == "string" and key:lower() or ""
		if not (l:find("ctrl", 1, true) or l:find("control", 1, true)) then kb_ctrl_alone = false end
	end
	if kb_ctrl_prev and not kb_ctrl and kb_ctrl_alone then kb_ctrl_alone = false stop_speech() end
	kb_ctrl_prev = kb_ctrl
	if any_key(k, PAGE_UP) then if kb_ctrl then step_category(-1) else step_nearby(-1) end end
	if any_key(k, PAGE_DOWN) then if kb_ctrl then step_category(1) else step_nearby(1) end end
	if kb_ctrl then
		if k["Home"] then route_request() end
		if k["End"] then if walk then stop_walk("Stopped.") else start_walk() end end
		return                          -- Ctrl with a letter is left to the emulator
	end
	if k[KEYS.repeat_last] then say(last_said) end
	if k[KEYS.stop] then stop_speech() end
	if k[KEYS.where] then say_where() end
	if k[KEYS.party] then say_hp_mp("hp") end
	if k[KEYS.mp] and not kb_shift then say_hp_mp("mp") end
	if k[KEYS.gold] then say_gold() end
	if k[KEYS.equipment] then say_equipment() end
	if k[KEYS.stats] then step_attributes(kb_shift and -1 or 1) end
	if k[KEYS.info] then say(last_info ~= "" and last_info or "No information yet.") end
	if k[KEYS.options] then read_all_options() end
	if k[KEYS.next_thing] then step_nearby(1) end
	if k[KEYS.category] then step_category(1) end
	if k[KEYS.prev_thing] then step_nearby(-1) end
	if k[KEYS.directions] then
		if nearby[selected] then
			local it = nearby[selected]
			say(it.label .. ", " .. directions_to(it.x, it.z))
		else say("Pick something on the list first.") end
	end
	if k[KEYS.mark] and kb_shift then
		local code = map_code()
		local x, _, z = player_pos()
		if code and x then
			local n = 1
			for _, p in ipairs(places) do if p.code == place_key() and p.kind == "mark" then n = n + 1 end end
			add_place(place_key(), "mark", x, z, "mark " .. n)
			say("Marked, mark " .. n)
		else say("Cannot mark here.") end
	end
	if k[KEYS.walk] and kb_shift then                                   -- Shift+J: follow another player (as LT + RB)
		if FOLLOW then follow_stop("Stopped following " .. FOLLOW.label .. ".")
		elseif sel_item and sel_item.player and not sel_item.elsewhere and sel_item.obj then follow_start(sel_item)
		else say("Pick another player in the Players list first.") end
	elseif k[KEYS.walk] then if FOLLOW then follow_stop("Stopped following " .. FOLLOW.label .. ".") elseif walk then stop_walk("Stopped.") else start_walk() end end
	if k[KEYS.route] then if BEACON then beacon_status() else route_request() end end
	if k[KEYS.beacon] then beacon_toggle() end
	if k[KEYS.alerts] then
		ALERTS_ON = not ALERTS_ON
		say(ALERTS_ON and "Alerts on" or "Alerts off")
	end
	if k[KEYS.capture] then capture() end
	if k[KEYS.guide] then say_guide() end
end

------------------------------------------------------------------------------ start ---------
local function game_ok()
	local ok, code = pcall(function()
		local c = {}
		for i = 0, 3 do c[#c + 1] = string.char(memory.read_u8(0x0C + i, "ROM")) end
		return table.concat(c)
	end)
	if ok and code == "YDQE" then return true end
	local ok2, name = pcall(function() return gameinfo.getromname() end)
	return ok2 and type(name) == "string" and name:lower():find("dragon quest ix", 1, true) ~= nil
end

if not game_ok() then
	say("This script is for Dragon Quest 9, US version. Load that game first, then open the script again.")
	return
end

load_places()
pcall(settings_load)
menu_raw_done = cstring(MENU, 2400)     -- do not read out a menu left over from before the script started
menu_raw_seen, menu_seen_count = menu_raw_done, 2
-- the message buffer keeps the last message after its box closes, so do not read it out at start
do
	local raw = cstring(DLG, 1200)
	dlg_last_raw = raw
	local offset = u32(PAGE_START) - DLG
	dlg_last_page = 1
	if raw ~= "" and offset > 0 and offset < #raw then
		for k, pg in ipairs(split_pages(raw)) do if offset + 1 >= pg[1] then dlg_last_page = k end end
	end
	dlg_sig = mem_str(DLG, 48) .. ":" .. u32(PAGE_START) .. ":" .. u32(PAGE_END)
end
say("Dragon Quest 9 access " .. MOD_VERSION .. (DQIX_PC and " for the PC version" or "") .. " is running. Press K for keys.")
pcall(function() event.onexit(function() stop_speech() if SPEECH_LOG_FILE then pcall(function() SPEECH_LOG_FILE:close() end) SPEECH_LOG_FILE = nil end end) end)
local last_error = nil

-- Timing of each part of a frame (a file called dq9-access-profile.txt saying "on"): frames that
-- take longer than 4 ms are written to the speech log with the slowest parts.
PROFILE_ON = false
do local f = io.open(DIR .. "dq9-access-profile.txt", "r") if f then PROFILE_ON = (f:read("a") or ""):find("on", 1, true) ~= nil f:close() end end
prof = { t0 = nil, name = nil, parts = {}, start = nil }
function PT(name)
	if not PROFILE_ON then return end
	local now = os.clock()
	if prof.name then prof.parts[prof.name] = (prof.parts[prof.name] or 0) + (now - prof.t0) end
	if not prof.start then
		prof.start = now
		-- (the time from one frame to the next, the game's own part included: a long one is a
		-- stutter, whoever caused it; the mod's part of the frame before it is shown with it)
		if prof.fstart then
			local gap = now - prof.fstart
			prof.gaps = prof.gaps or {}
			local g = prof.gaps
			g[#g + 1] = gap
			if #g > 120 then table.remove(g, 1) end
			local sorted = {}
			for i = 1, #g do sorted[i] = g[i] end
			table.sort(sorted)
			local med = sorted[math.floor(#sorted / 2) + 1]
			if #g >= 30 and gap > med * 1.8 and gap > 0.02 then
				log_line(string.format("long frame %.0f ms (usual %.0f), the mod's part of it %.1f ms", gap * 1000, med * 1000, (prof.last_total or 0) * 1000))
			end
			prof.frames = (prof.frames or 0) + 1
			if prof.frames % 1800 == 0 then
				log_line(string.format("frames: usual %.1f ms, the mod %.1f ms on average", med * 1000, (prof.mod_sum or 0) / 1800 * 1000))
				prof.mod_sum = 0
			end
		end
		prof.fstart = now
	end
	prof.name, prof.t0 = name, now
	if not name then
		local total = now - prof.start
		prof.last_total = total
		prof.mod_sum = (prof.mod_sum or 0) + total
		if total > 0.004 then
			local list = {}
			for k, v in pairs(prof.parts) do if v > 0.0005 then list[#list + 1] = { k, v } end end
			table.sort(list, function(a, b) return a[2] > b[2] end)
			local t = {}
			for i = 1, math.min(5, #list) do t[#t + 1] = string.format("%s %.1f", list[i][1], list[i][2] * 1000) end
			log_line(string.format("slow frame %.1f ms: %s", total * 1000, table.concat(t, ", ")))
		end
		prof.parts, prof.start = {}, nil
	end
end
----------------------------------------------------------------------- movie descriptions ---
-- The game's few drawn movies (the opening, Greygnarl's battle, the title screen's demo and the
-- "to be continued" card) play from files in the cartridge (start and end address of each
-- below). The descriptions are timed in seconds from the start.
MOVIES = {
	{ name = "opening", files = { { 0x0C8DB600, 0x0CABD23C }, { 0x0CABD400, 0x0CCDAF0C } }, lines = {
		{ 0, "Movie. Light breaks through the leaves of a huge tree. Two hands reach up towards its glowing trunk." },
		{ 5, "A brilliant light swells among the branches, and round pink fruit hang glowing from the twigs." },
		{ 10, "Night. The great tree stands on a high ledge under a green, starry sky, tiny lights drifting in its leaves." },
		{ 16, "A streak of pink light crosses the stars: a glowing train flying through the sky." },
		{ 22, "The train races through the clouds, past a tall tower floating above them." },
		{ 26, "A round stone walkway circles the great tree, where a winged figure stands watching. The train glides along the walkway towards it." },
		{ 36, "Green lightning bursts round the train, and it breaks apart in a blinding flash." },
		{ 39, "A stone observatory floats among the stars and clouds. Pieces of the train tumble down through the clouds below it." },
		{ 44, "Winged people with halos stand on its balcony, staring out." },
		{ 49, "A huge pillar of green light blasts up past the observatory, shaking it." },
		{ 55, "A hand reaches out across the grass towards a winged figure lying there." },
		{ 58, "An old winged man with a long white beard and a halo crouches on the ground, holding his staff, in pain. He looks up, startled." },
		{ 65, "Lightning pours down." },
		{ 68, "A young bald angel with great white wings crouches, gritting his teeth against the blast, and reaches out a hand." },
		{ 76, "The light swallows everything. The observatory blazes white." },
		{ 81, "In the bright haze, a small winged figure tumbles away." },
		{ 82, "The observatory stands quiet again, the green light fading above it, sparks drifting down." },
		{ 90, "Through the clouds below fall streaks of white light, like shooting stars." },
		{ 97, "They fall towards a dark land of mountains and forest." },
		{ 102, "Dusk over green hills. One bright star glows low in the sky. The credits begin." },
		{ 112, "A herd of cattle crosses a plain at sunset." },
		{ 116, "A little girl with a shepherd's crook stands among the cattle, looking up at the sky in surprise." },
		{ 122, "A village street of stone houses hung with bunting. Villagers stop and look up. A red-haired boy runs out, a little white dog barking at his heels." },
		{ 128, "A shooting star streaks past the brick tower of a big building, scattering sparkles over the trees." },
		{ 133, "A wooden arch over the village gate, the green sky beyond it." },
		{ 137, "The falling light plunges into a waterfall in a burst of spray beside a little wooden jetty." },
		{ 145, "Sparks scatter across the sky between white clouds." },
		{ 150, "Stars gather into the Dragon Quest Nine title. End of the movie." },
	} },
	{ name = "dragon", files = { { 0x0C497C00, 0x0C8DB45C } }, lines = {
		{ 0, "Movie. Long ago: cliffs glowing red over a valley of fire." },
		{ 3, "A great white dragon with pink horns and long whiskers swoops past: Greygnarl, a knight riding on his head." },
		{ 4, "Far off, two dragons clash in bursts of pink fire." },
		{ 6, "Greygnarl roars, his rider holding on." },
		{ 8, "Coils and wings of another dragon twist through the air: a dark green dragon with a pale blue mane." },
		{ 10, "Greygnarl flies above jagged black mountains." },
		{ 12, "Close up, the rider: a white helmet with a red eye-slit, and a red cape." },
		{ 14, "The dark dragon soars through red clouds." },
		{ 17, "Greygnarl bares his teeth." },
		{ 19, "The dark green dragon snarls, one eye glowing." },
		{ 21, "The two dragons circle each other above a sea of pink fire." },
		{ 25, "A lake of glowing red fire below." },
		{ 28, "The dark dragon rises, spreading orange wings." },
		{ 29, "Greygnarl and his rider glare at it." },
		{ 30, "Green lightning bursts in a cloud of smoke round a dragon." },
		{ 33, "Greygnarl spreads his wings wide, his rider on his head." },
		{ 37, "From behind the rider, the dark dragon ahead in the gloom." },
		{ 39, "Two tiny dragons chase each other through dark clouds." },
		{ 41, "The dark dragon, wings spread. A green flash." },
		{ 43, "Greygnarl twists aside, struck, a pink spark on his side." },
		{ 44, "The dark dragon gathers a yellow glow. A huge ball of yellow and pink energy crashes into it." },
		{ 46, "Pink rings of energy spin; a pink blast bursts against a cliff in a cloud of smoke." },
		{ 49, "Thick fog. The shadow of a dragon in it." },
		{ 52, "Greygnarl comes out of the fog." },
		{ 56, "The dark dragon perches on top of a tower, looming over him." },
		{ 61, "Its yellow eyes glow under its pale blue mane. It spreads its wings." },
		{ 64, "It gathers a ball of green lightning." },
		{ 67, "The lightning strikes Greygnarl. He cries out, mouth wide." },
		{ 70, "Greygnarl roars back. The dark dragon is wreathed in lightning." },
		{ 73, "Another ball of green lightning. A white flash." },
		{ 76, "Greygnarl, battered, grits his teeth, his eyes wide." },
		{ 80, "The dark dragon glares, its eye blazing green." },
		{ 88, "Beams of green lightning sweep across the sky; the dragons are dark shapes in the explosions." },
		{ 92, "Greygnarl cries out, lightning all round him." },
		{ 94, "The dragons circle in the gloom." },
		{ 98, "Greygnarl faces the dark dragon, his rider on his head." },
		{ 102, "A ring of green light forms in the sky and opens into a black hole, like an eclipse." },
		{ 106, "Far below, a town on the cliffs, with a long stone bridge." },
		{ 109, "Greygnarl flies over it." },
		{ 111, "The dark dragon's glowing eye, close up." },
		{ 118, "The dark dragon flies across the blazing ring." },
		{ 122, "Greygnarl strains forward." },
		{ 123, "The burning ring hangs above the dark spikes of a tower." },
		{ 125, "Greygnarl's face. His eyes narrow." },
		{ 130, "He dives, his rider aboard." },
		{ 132, "From behind, the rider's long fair hair streams in the wind, red cape flying." },
		{ 136, "Greygnarl's blue eye, sad and calm." },
		{ 140, "The rider turns away. A small figure in a red cape falls away into the sky." },
		{ 142, "A walled town below: a torch burning pink by a gate, a windmill on a tower in the sunlight." },
		{ 146, "The burning ring above the tower." },
		{ 149, "The armoured rider crawls forward, red cape spread, Greygnarl behind." },
		{ 155, "Greygnarl's face, fierce." },
		{ 160, "Greygnarl flies up through the clouds towards the ring." },
		{ 163, "The dark dragon hangs in the middle of the ring, blocking it." },
		{ 168, "Greygnarl breathes a blinding white blast." },
		{ 174, "It strikes the dark dragon in the ring; lightning bursts all over it. A white flash." },
		{ 177, "A huge explosion in the sky." },
		{ 179, "Smoke. Armoured feet, standing." },
		{ 181, "The rider's helmet, close up, the red eye-slit." },
		{ 182, "The rider falls through the clouds, cape fluttering, shrinking to a speck of light." },
		{ 189, "Only the clouds are left. End of the movie." },
	} },
	{ name = "demo", files = { { 0x0C266600, 0x0C435C9C } }, lines = {
		{ 3, "Movie. Credits for the game's makers on black." },
		{ 13, "A young hero with a sword creeps through a dark cave towards a light, then leaps into it." },
		{ 18, "A cave by a stream. The hero stands ready." },
		{ 19, "A huge winged monster rises in the shadows, its mouth glowing red." },
		{ 21, "The hero runs through pink fire, then crouches, gritting his teeth." },
		{ 26, "A mage girl in a helmet casts a spell of blue ice." },
		{ 28, "The hero charges, glowing blue." },
		{ 30, "A girl in a green turban whirls a long staff in a storm of magic letters." },
		{ 32, "Blue sparks fly in the cave as the party fight a monster." },
		{ 37, "A giant green creature lunges; the hero leaps at it." },
		{ 39, "A grinning slime, close up. A pink slime bounces in a rocky valley." },
		{ 42, "The hero walks into a grand hall of pillars." },
		{ 44, "The party walk into a bright town." },
		{ 48, "Townsfolk in the streets; the party chat with them." },
		{ 54, "A town square with bunting." },
		{ 56, "In a tavern, the hero leans on the bar, talking to a barmaid." },
		{ 60, "The party sit together at a table." },
		{ 63, "White doves fly up." },
		{ 66, "A girl smiles at a window full of flowers." },
		{ 70, "The party toast each other with mugs." },
		{ 72, "The mage girl holds out her hand to the hero." },
		{ 75, "A great tree glows in the light." },
		{ 79, "The observatory floats in the clouds." },
		{ 82, "A bird glides over pink mountains." },
		{ 85, "The party stand in a field of flowers, looking at a snowy mountain." },
		{ 88, "A bird flies high in the sky." },
		{ 92, "Stars gather into the Dragon Quest Nine title. End of the movie." },
	} },
	{ name = "to be continued", files = { { 0x0C436000, 0x0C471D9C }, { 0x0C471E00, 0x0C497A88 } }, lines = {
		{ 0, "Movie. A white feather writes the words To be continued in glowing pink handwriting. Copyright notices follow." },
	} },
}
MV = { cur = nil, t0 = 0, nxt = 1, check = 0, slot = nil }
MOVIE_LEN = { opening = 163, dragon = 193, demo = 100, ["to be continued"] = 19 }
-- The game streams files it plays from the cartridge through one reader, marked a1416657, with
-- the cartridge address it is reading next just after the mark: while a movie plays, that is
-- inside the movie's file. Which movie, and how far into it.
function movie_now()
	local a = MV.slot
	if not a or u32(a) ~= 0xA1416657 then
		a = nil
		-- (the last place it was is tried first; the whole of memory is looked through only
		-- once a second, and never in a battle)
		local last = MV.last_slot
		if last and u32(last) == 0xA1416657 and u32(last - 4) >> 24 == 0x02 then a = last
		elseif frame >= (MV.scan_at or 0) and not in_battle() then
			MV.scan_at = frame + 60
			for _, x in ipairs(find_words(BASE, SIZE, 0xA1416657, 4)) do
				if u32(x - 4) >> 24 == 0x02 then a = x break end
			end
		end
		MV.slot = a
		if a then MV.last_slot = a end
	end
	if not a then return nil end
	local off = u32(a + 4)
	for _, mv in ipairs(MOVIES) do
		for _, f in ipairs(mv.files) do
			if off >= f[1] and off < f[2] then return mv, (off - f[1]) / (f[2] - f[1]) end
		end
	end
	return nil
end
function movie_step()
	if MV.cur then
		local t = os.time() - MV.t0
		local L = MV.cur.lines
		while L[MV.nxt] and L[MV.nxt][1] <= t do
			queue(L[MV.nxt][2])
			MV.nxt = MV.nxt + 1
		end
	end
	if frame < MV.check then return end
	MV.check = frame + 20
	local mv, frac = movie_now()
	if MV.cur then
		if mv ~= MV.cur then
			log_line("movie ended: " .. MV.cur.name)
			MV.cur = nil
		end
		return
	end
	if mv and MV.seen ~= mv then
		-- (caught a little way in: start the descriptions from there, the parts already gone
		-- left out)
		local into = math.floor((frac or 0) * (MOVIE_LEN[mv.name] or 0))
		if into < 3 then into = 0 end
		MV.cur, MV.t0, MV.nxt, MV.seen = mv, os.time() - into, 1, mv
		while into > 0 and mv.lines[MV.nxt + 1] and mv.lines[MV.nxt + 1][1] <= into do MV.nxt = MV.nxt + 1 end
		log_line(string.format("movie started: %s, %d s in", mv.name, into))
	elseif not mv then
		MV.seen = nil
	end
end

-- waiting for someone who walks about to come by (see walk_step's arrival): when they are close,
-- turn to them and say to press A
TALK_WAIT = nil
function talk_wait_step()
	local tw = TALK_WAIT
	if not tw then return end
	local px, _, pz = player_pos()
	-- (you walked off, auto walk started, a message came up, a battle, or half a minute went by)
	if not px or walk or in_battle() or frame - last_dialogue_frame < 30
		or math.abs(px - tw.x) + math.abs(pz - tw.z) > 0.6 or frame - tw.start > 1800 then
		if tw.turning == nil and frame - tw.start > 1800 and not walk then say(tw.label:gsub("^%l", string.upper) .. " did not come back by. Try auto walk again.", false) end
		TALK_WAIT = nil
		return
	end
	if not inram(tw.obj, 0x70) then TALK_WAIT = nil return end
	local ox, oz = s32(tw.obj + tw.posoff) / 4096, s32(tw.obj + tw.posoff + 8) / 4096
	local dx, dz = ox - px, oz - pz
	local d = math.sqrt(dx * dx + dz * dz)
	if tw.turning then
		if frame - tw.turning < 10 then pcall(function() joypad.set(DIRS[dir_toward(dx, dz) + 1]) end) return end
		say(tw.label:gsub("^%l", string.upper) .. " is in front of you now. Press A.", true)
		TALK_WAIT = nil
		return
	end
	if d < 1.8 then tw.turning = frame tw.x, tw.z = px, pz end
end
function talk_wait_moved()
	-- (the turn itself moves you a hair: follow it)
	local tw = TALK_WAIT
	if tw and tw.turning then local px, _, pz = player_pos() if px then tw.x, tw.z = px, pz end end
end

----------------------------------------------------------------------- scene description ---
-- Audio description of story scenes, from where the game puts its characters: while a scene is
-- going on (a message up in the last ten seconds, or you being walked about by the game), say
-- who appears and who leaves. (Who moves where was told too, and taken out on request.)
SC = { map = nil, map_frame = 0, snap = nil }
USER_DIR_FRAME = -1000
function scene_rel(dx, dz)
	local ux, uz, rx, rz = screen_axes()
	local fwd, right = dx * ux + dz * uz, dx * rx + dz * rz
	local a = steps(fwd, fwd >= 0 and "up" or "down")
	local b = steps(right, right >= 0 and "right" or "left")
	if a and b then
		if math.abs(fwd) >= math.abs(right) then return a .. ", " .. b else return b .. ", " .. a end
	end
	return a or b
end
function scene_cap(t) return (t:gsub("^%l", string.upper)) end
function scene_label(it)
	local l = it.label or "someone"
	l = l:gsub(", story character$", ""):gsub(", the boss$", "")
	-- "old man" reads as "the old man"; names stay as they are
	if l:match("^%l") and not l:match("^the ") then l = "the " .. l end
	return l
end
function scene_step()
	if frame % 15 ~= 0 then return end
	if not SCENE_DESC_ON or in_battle() or walk then SC.snap = nil return end
	local mid = u16(MAPID)
	if mid ~= SC.map then SC.map, SC.map_frame, SC.snap = mid, frame, nil return end
	-- (the first two seconds in a place: everyone is just being put in place)
	if frame - SC.map_frame < 120 then SC.snap = nil return end
	local px, _, pz = player_pos()
	if not px then SC.snap = nil return end
	-- you moved, but not by your own hand: the game is walking you somewhere
	if SC.pp and frame - USER_DIR_FRAME > 20 and math.abs(px - SC.pp[1]) + math.abs(pz - SC.pp[2]) > 0.08 then
		SC.scripted = frame
	end
	SC.pp = { px, pz }
	local scene = frame - last_dialogue_frame < 600 or frame - (SC.scripted or -10000) < 300
	local cur = {}
	for _, it in ipairs(characters()) do
		if it.obj and not it.thing and not it.item then
			cur[it.obj] = { label = scene_label(it), x = it.x, z = it.z, big = it.story or it.boss or false }
		end
	end
	local old = SC.snap
	if not old or not scene then
		for _, c in pairs(cur) do c.ax, c.az, c.lx, c.lz = c.x, c.z, c.x, c.z end
		SC.snap, SC.you = cur, { px, pz, px, pz }
		return
	end
	local said = {}
	for o, c in pairs(cur) do
		local p = old[o]
		local d1 = math.sqrt((c.x - px) ^ 2 + (c.z - pz) ^ 2)
		if not p then
			c.ax, c.az, c.lx, c.lz = c.x, c.z, c.x, c.z
			if d1 < 14 then
				said[#said + 1] = scene_cap(c.label) .. " appears" .. (d1 < 1.2 and ", right next to you" or (", " .. (scene_rel(c.x - px, c.z - pz) or "close by")))
			end
		else
			c.ax, c.az = p.ax, p.az
			c.lx, c.lz = c.x, c.z
		end
	end
	for o, p in pairs(old) do
		if not cur[o] then
			local d = math.sqrt((p.x - px) ^ 2 + (p.z - pz) ^ 2)
			if d < 14 then said[#said + 1] = scene_cap(p.label) .. " leaves" end
		end
	end
	SC.snap = cur
	if #said > 0 and #said <= 4 then queue(table.concat(said, ". ") .. ".") end
end

-- Playing together, the game's menus move a third of a second after the button (every press
-- reaches the game late, on every PC). So the mod says where the cursor is going as the button
-- goes down: once it has seen how far that button moves the cursor in this menu (one down, two
-- down in a grid...), and only if that delay is there (MENU_LAG, from the last moves). When the
-- game catches up it says nothing more, or puts right a wrong guess.
MENU_LAG, MENU_STEP, MENU_PRESSQ, MENU_PRED = 0, {}, {}, nil
function menu_pred_arrived(sig, from, to, text)
	MENU_PRED_HIT = nil
	while #MENU_PRESSQ > 0 and frame - MENU_PRESSQ[1].frame > 90 do table.remove(MENU_PRESSQ, 1) end
	local p = table.remove(MENU_PRESSQ, 1)
	if p then
		MENU_STEP[sig] = MENU_STEP[sig] or {}
		local was = MENU_STEP[sig][p.dir]
		if not p.chained then MENU_LAG = frame - p.frame end
		if p.from == from then
			MENU_STEP[sig][p.dir] = to - from
			if was and was ~= to - from then MENU_STEP[sig][p.dir] = nil end   -- (wraps, or not a plain list: no guessing)
		end
		local pr = p.pred                                                 -- (what was said for this press)
		if pr and pr.sig == sig and pr.cursor == to then
			if text == pr.text then MENU_PRED_HIT = true
			elseif text:sub(1, #pr.text) == pr.text then
				MENU_PRED_HIT = text:sub(#pr.text + 1):gsub("^,%s*", "")
				if MENU_PRED_HIT == "" then MENU_PRED_HIT = true end
			end
		end
	end
	if #MENU_PRESSQ == 0 or (MENU_PRED and MENU_PRED.sig ~= sig) then MENU_PRED = nil end
end
function menu_pred_press(dir)
	while #MENU_PRESSQ > 0 and frame - MENU_PRESSQ[1].frame > 90 do table.remove(MENU_PRESSQ, 1) end
	-- (where this press moves the cursor from: after the presses still on their way)
	local from = menu_cursor
	if #MENU_PRESSQ > 0 then from = MENU_PRED and MENU_PRED.sig == menu_sig and MENU_PRED.cursor or nil end
	local p = { dir = dir, frame = frame, chained = #MENU_PRESSQ > 0, from = from }
	MENU_PRESSQ[#MENU_PRESSQ + 1] = p
	local lag = math.max(MENU_LAG or 0, WALK_LAG or 0)
	if lag < 8 or in_battle() or not menu_sig or menu_sig == "" or not menu_items or not from then MENU_PRED = nil return end
	-- (a menu is up: one has been read since A or B was last pressed, which may have closed it)
	if last_menu_spoken <= (MENU_AB_FRAME or -1) or frame - last_menu_spoken > 60 * 120 then MENU_PRED = nil return end
	local step = MENU_STEP[menu_sig] and MENU_STEP[menu_sig][dir]
	local it = step and step ~= 0 and menu_items[from + step]
	if not it then MENU_PRED = nil return end
	local text = describe_item_g(it, from + step, last_menu_count or 0, menu_items)
	MENU_PRED = { sig = menu_sig, cursor = from + step, text = text }
	p.pred = MENU_PRED
	say(text, true)
end

while true do
	frame = frame + 1
	local pad = pad_state()
	for _, n in ipairs({ "a", "b", "x", "y", "start", "select", "up", "down", "left", "right", "l", "r" }) do
		if pad[n] and not pad_prev[n] then last_button_frame, last_button_name = frame, n USER_INPUT_FRAME = frame end
	end
	for _, n in ipairs({ "up", "down", "left", "right" }) do
		if pad[n] and not pad_prev[n] and not walk then pcall(menu_pred_press, n) end
	end
	if (pad.a and not pad_prev.a) or (pad.b and not pad_prev.b) or (pad.x and not pad_prev.x) then MENU_PRED, MENU_PRESSQ, MENU_AB_FRAME = nil, {}, frame end
	-- A on something in the equipment list opens its little Equip / Move / Discard list; A or B there closes it
	if last_button_frame == frame and (last_button_name == "a" or last_button_name == "b") then
		if equip_popup_open then equip_popup_open, equip_popup_arm = false, nil
		elseif last_button_name == "a" and equip_state and equip_state:sub(1, 4) == "grid" then equip_popup_arm = frame end
	end
	if pad.up or pad.down or pad.left or pad.right then USER_DIR_FRAME = frame end
	pad_prev = pad

	local ok, err = pcall(function()
		-- remember experience only out in the world with no message up (the reward is added
		-- while the battle's closing messages are still showing)
		if battle_phase() ~= round_phase then
			if battle_phase() == 3 then battle_round = battle_round + 1 end
			round_phase = battle_phase()
		end
		if not in_battle() then mon_reset() end
		if in_battle() then
			battle_seen_frame, exp_frozen = frame, true
		elseif exp_frozen then
			-- after a battle, wait until you are walking again (or the reward has been read)
			local px, _, pz = player_pos()
			if px and not exp_freeze_pos then exp_freeze_pos = { px, pz } end
			if px and exp_freeze_pos and math.abs(px - exp_freeze_pos[1]) + math.abs(pz - exp_freeze_pos[2]) > 0.5 then
				exp_frozen, exp_freeze_pos = false, nil
			end
		elseif frame % 30 == 0 and frame - last_dialogue_frame > 90 and frame - battle_seen_frame > 120 then snapshot_experience() end
		ACCESS_DETAILS:observe(frame, last_button_frame == frame and last_button_name or nil)
		if not ACCESS_STATISTICS:owns() and not ACCESS_ALCHEMY:owns_prompt() then
			PT("read_dialogue") read_dialogue()
			PT("spell_cost_tick") spell_cost_tick()
			PT("read_menu") read_menu()
		end
		pcall(watch_target_sub, menu_items, menu_cursor, menu_raw_seen)
		PT("watch_spinner") watch_spinner()
		PT("read_greeting_entry") read_greeting_entry()
		if not ACCESS_ALCHEMY:owns_prompt() then PT("read_yesno") read_yesno() end
		PT("read_battle_phase") read_battle_phase()
		PT("watch_battle_actor") watch_battle_actor()
		PT("read_title") read_title()
		PT("read_equip_screen") read_equip_screen()
		if not ACCESS_STATISTICS:owns() then
			if not ACCESS_ALCHEMY:owns_prompt() then PT("read_layout") read_layout() end
			PT("watch_mon_page") watch_mon_page()
			PT("read_ui_screen") read_ui_screen()
		end
		PT("read_records_menu") read_records_menu(pad)
		if not ACCESS_ALCHEMY:owns_prompt() then PT("read_choice") read_choice() end
		PT("watch_two_choice") watch_two_choice()
		PT("read_create") read_create()
		PT("watch_events") if frame % 15 == 0 then watch_events() end
		PT("mark_searched")
		if pad.a and not pad_prev_a2 and not in_battle() and frame - last_menu_frame > 30 then pcall(mark_searched) end
		if SEARCH_PENDING then pcall(confirm_searched) end
		if frame % 5 == 0 then pcall(watch_not_there) end
		pad_prev_a2 = pad.a
		PT("read_name_entry") read_name_entry()
		PT("track_map") track_map() pcall(reach_map_tick)
		PT("guide_tick") guide_tick()
		PT("movie_step") pcall(movie_step)
		PT("talk_wait") pcall(talk_wait_step) pcall(talk_wait_moved)
		PT("alerts") if not walk then alerts(pad) end
		PT("handle_keys") handle_keys() pcall(snap_file_step)
		pcall(watch_tricks, pad)
		pcall(follow_tick, controller_pressed)
		PT("walk_step") walk_step(controller_pressed)
		PT("learn_walls") pcall(learn_walls_tick)
		PT("learn_locked") pcall(learn_locked_tick)
		PT("ship") pcall(ship_tick)
		walk_resume_step()
		pcall(through_step)
		PT("route_step") route_step()
		beacon_step()
		pcall(reach_big_step)
		pcall(reach_job_step)
		walk_beep()
		misc_step()
		PT("nav_prefetch") nav_prefetch()

		PT(nil)	end)
	if not ok and tostring(err) ~= last_error then
		last_error = tostring(err)
		console.log("dq9-access error: " .. last_error)
		log_line("ERROR " .. last_error)
	end
	emu.frameadvance()
end
