-- Read the rendered US status.stb panels, while the game owns page/member input.
local FIELD, STATUS_VM, STATUS = 0x021D82E4, 0x021D83F4, 0x021707E8
local ACTORS, STATUS_VOCATIONS = 0x020F33E0, 0x02170854
local TEXT, NUMBER, GROUP = 8, 15, 6
local titles = { [100] = "Attributes", [101] = "Spells", [102] = "Abilities", [103] = "Traits", [104] = "Vocation Levels" }
local stats = {
	"Strength", "Agility", "Resilience", "Deftness", "Charm", "Magical Mending",
	"Magical Might", "Max. HP", "Max. MP", "Attack", "Defence", "Style",
}
local slots = {
	{ "Weapon", 7 }, { "Shield", 8 }, { "Head", 6 }, { "Torso", 0 },
	{ "Arms", 4 }, { "Legs", 1 }, { "Feet", 5 }, { "Accessory", 9 },
}

return function(read)
	local u8, u16, u32, inram = read.u8, read.u16, read.u32, read.inram
	local reader = {}

	local function member_address(id)
		if id > 232 then return nil end
		local actor = u32(ACTORS + id * 4)
		if not inram(actor, 0x154) or (u16(actor) & 0x100) == 0 then return nil end
		local member = u32(actor + 0x150)
		return inram(member, 0x964) and (member + 0x3C) or nil, actor
	end

	function reader:party(include_vitals)
		-- Native party IDs are stored in actual menu order, outside the member records.
		local n = u8(0x020F8AF9)
		if n < 1 or n > 4 then return nil end
		local records = {}
		for i = 0, n - 1 do
			local id = u8(0x020F8AF5 + i)
			local member, actor = member_address(id)
			local record = member and read.record(member, include_vitals)
			if record then
				if include_vitals then
					local vitals = u32(actor + 0x130)
					local values = u32(actor + 0x134)
					if inram(vitals, 8) then record.hp, record.mp = u16(vitals + 4), u16(vitals + 6)
					else record.hp, record.mp = u16(member - 0x20), u16(member - 0x1E) end
					if not inram(values, 0x38) then values = member end
					record.maxhp, record.maxmp = u16(values + 0x30), u16(values + 0x32)
					record.attack, record.defence = u16(values + 0x34), u16(values + 0x36)
					record.agility = (u32(member - 0x3C) >> 10) & 0x3FF
				end
				records[#records + 1] = record
			end
		end
		return #records > 0 and records or nil
	end

	local function name_from(ptr)
		if not inram(ptr, 1) then return nil end
		local result = read.clean(read.cstring(ptr, 100))
		return result ~= "" and result or nil
	end

	local function strings(table_ptr)
		if not inram(table_ptr, 8) then return {} end
		local base, count = u32(table_ptr), u16(table_ptr + 4)
		if count < 1 or count > 500 or not inram(base, count * 8) then return {} end
		local raw = read.mem_str(base, count * 8)
		if #raw ~= count * 8 then return {} end
		local index = {}
		for start = 1, #raw, 8 do
			local id, ptr = string.unpack("<I2xxI4", raw, start)
			if not index[id] then index[id] = ptr end
		end
		return index
	end

	local function widgets(head)
		local objects, cells, seen = {}, {}, {}
		-- status.stb assigns every lower-screen page to group 3. The same
		-- interpreter also keeps the portrait and equipment card's objects.
		for i = 1, 300 do
			if i % 24 == 0 then read.checkpoint() end
			if not inram(head, 0x40) or seen[head] then break end
			seen[head] = true
			local class, id = u16(head + 4), u16(head + 6)
			-- The native widget lookup at 021F6880 uses the first ID in
			-- list order. Retained instances can still hold the old values.
			if class == 4 or class == GROUP then
				if not objects[id] then objects[id] = head end
			elseif not cells[id] and (class == TEXT or class == NUMBER)
				and u8(head + 0x0C) & 8 == 0
				and u16(head + (class == TEXT and 0x34 or 0x30)) == 3 then
				cells[id] = { head, class }
			end
			head = u32(head + 0x18)
		end
		local group = objects[3]
		if not group or u16(group + 4) ~= GROUP or u8(group + 0x0C) & 8 ~= 0 then return nil end
		local tables = {}
		return function(id, class)
			local cell = cells[id]
			if not cell or cell[2] ~= class then return nil end
			local ptr = cell[1]
			if class == NUMBER then return u32(ptr + 0x2C) end
			local str = u32(ptr + 0x20)
			if str == 0 then
				local resource = objects[u16(ptr + 0x36)]
				if resource and u16(resource + 4) == 4 then
					tables[resource] = tables[resource] or strings(resource + 0x20)
					str = tables[resource][u16(ptr + 0x38)]
				end
			end
			return name_from(str)
		end
	end

	local function attributes_values(member, actor, vocation, active_vocation)
		local values = {
			[93] = u16(member + 0x130 + 2 * vocation),
			[94] = u32(member + 0xFC + 4 * vocation),
		}
		if vocation ~= active_vocation then return values end
		local totals = u32(actor + 0x134)
		if not inram(totals, 0x38) then return nil end

		-- The active-vocation renderer uses the member's packed attributes
		-- and equipment-adjusted actor totals. Numeric widgets can keep the
		-- alternate-vocation values after the character changes.
		local record = member - 0x3C
		for i = 0, 6 do
			values[81 + i] = (u32(record + 4 * (i // 3)) >> (10 * (i % 3))) & 0x3FF
		end
		for i = 0, 3 do values[88 + i] = u16(totals + 0x30 + 2 * i) end
		values[92] = u32(record + 0x0C) & 0x3FF
		return values
	end

	local function page_rows(widget, page, vocation_name, values)
		local rows, title = {}, titles[page]
		local function field(label, value)
			if label and value then rows[#rows + 1] = label .. ": " .. value end
		end
		local native_title = widget(12, TEXT)
		if native_title and native_title:find(title, 1, true) == 1 then title = native_title end
		if page == 100 then
			field("Gender", widget(14, TEXT))
			local function visible_number(id)
				local drawn = widget(id, NUMBER)
				return drawn and (values[id] or drawn)
			end
			field("Vocation", vocation_name)
			field("Level", visible_number(93))
			field("Experience", visible_number(94))
			-- The native callback advances names past the colon widget in
			-- each row. The point counters use consecutive IDs.
			for i = 0, 4 do field(widget(42 + 2 * i, TEXT), widget(95 + i, NUMBER)) end
			for i, label in ipairs(stats) do field(label, visible_number(80 + i)) end
		elseif page == 104 then
			for i = 0, 11 do
				local level = widget(81 + i, NUMBER)
				if level then field(widget(13 + i, TEXT), "level " .. level) end
			end
		else
			if page == 101 then
				local vocation = widget(14, TEXT)
				if vocation and title == titles[page] then title = title .. ": " .. vocation end
			end
			-- The list IDs follow the native columns top to bottom.
			for id = 15, page == 101 and 34 or 28 do
				local name = widget(id, TEXT)
				if name then rows[#rows + 1] = name end
			end
			if #rows == 0 then
				local first, second = widget(49, TEXT), widget(50, TEXT)
				if first and second then rows[1] = first .. " " .. second end
			end
		end
		return rows, title
	end

	function reader:status_task()
		local field = u32(FIELD)
		if not inram(field, 0x3B50) then return nil end
		local task = u32(field + 0x3B4C)
		if not inram(task, 0x50) or u8(task) ~= 0x2D or u8(task + 1) ~= 0
			or u32(task + 0x30) ~= 0x021633AC then return nil end
		local active = u8(task + 2)
		-- An initialized task can own speech before its first render. A
		-- completed task may still retain the callback and the old page.
		if active ~= 1 and (active ~= 0 or u32(task + 8) ~= 0) then return nil end
		return task
	end

	function reader:individual(task)
		if not task or u8(task + 2) ~= 1 or u32(task + 8) ~= 2 then return nil end
		-- 0215FE1C marks a member change before the actor ID is written.
		-- 02160304 clears it after refreshing all widgets for the selected page.
		if u8(STATUS) ~= 0 or u8(STATUS + 1) ~= 1 then return nil end
		local vm = u32(STATUS_VM)
		if not inram(vm, 0x11C) then return nil end
		local head, page = u32(vm + 0x118), u8(STATUS + 7)
		if not inram(head, 0x40) or not titles[page] then return nil end
		local member, actor = member_address(u32(STATUS + 0x1C))
		if not member then return nil end
		local index, active_vocation = u8(STATUS + 8), u8(STATUS + 2)
		local vocation = 0
		if page == 100 then
			-- Attributes uses the selected vocation slot. The horizontal
			-- scroll position and the current-vocation text are separate.
			if index >= 13 or active_vocation == 0 or active_vocation ~= u8(member + 0x914) then return nil end
			vocation = u32(STATUS_VOCATIONS + index * 4)
			if vocation == 0 or not read.vocations[vocation] then return nil end
		end
		local key = string.pack("<I4I4I4I4BBBBB", vm, head, member, actor, page, index,
			u8(STATUS + 0x0B), active_vocation, vocation)
		return key, head, page, member, actor, vocation, active_vocation
	end

	function reader:read_page(head, page, member, actor, vocation, active_vocation)
		local record = read.record(member)
		if not record then return nil end
		local widget = widgets(head)
		if not widget then return nil end
		local values
		if page == 100 then
			values = attributes_values(member, actor, vocation, active_vocation)
			if not values then return nil end
		end
		local cells, title = page_rows(widget, page, read.vocations[vocation], values)
		if #cells == 0 then return nil end
		local heading = record.name .. ". " .. title
		local rows = { heading }
		for _, row in ipairs(cells) do rows[#rows + 1] = row end
		-- The native card reads these slots from the selected actor's own record.
		-- Reading that producer also works for active actors whose IDs exceed 3.
		rows[#rows + 1] = "Current equipment"
		for _, slot in ipairs(slots) do
			local item = u16(member - 0x3C + 0x488 + slot[2] * 2)
			rows[#rows + 1] = slot[1] .. ": " .. (read.item_name(item) or "Nothing equipped")
		end
		return { groups = { rows }, heading = heading, native_page = page }
	end

	local function whole_party_mode()
		local menu = u32(0x021D83AC)
		return inram(menu, 0x2550) and u32(menu + 0x1BB8) == 15 and u32(menu + 0x1BC0) == 4 and menu or nil
	end

	local function whole_party(menu)
		local records = reader:party(true)
		if not records then return nil end
		local groups = {}
		local summary = { "Whole Party" }
		local hours, minutes = u16(menu + 0xEC2), u8(menu + 0xEC4)
		if minutes < 60 then summary[#summary + 1] = string.format("Time spent adventuring %d hours, %d minutes", hours, minutes) end
		local gold, banked = u32(0x020F6D48), u32(0x020F6D44)
		summary[#summary + 1] = "Gold carried " .. gold
		summary[#summary + 1] = "Gold banked " .. banked
		summary[#summary + 1] = "Mini medals plundered " .. u32(0x020F6D50)
		for _, r in ipairs(records) do
			local level = r.level and ", level " .. r.level or ""
			local vocation = read.vocations[r.voc] or ""
			local heading = r.name .. (vocation ~= "" and ", " .. vocation or "") .. level
			groups[#groups + 1] = { heading, "HP " .. r.hp .. " of " .. r.maxhp,
				"MP " .. r.mp .. " of " .. r.maxmp, "Attack " .. r.attack,
				"Defence " .. r.defence, "Agility " .. r.agility }
		end
		groups[#groups + 1] = summary
		return { groups = groups, heading = "Whole Party", continuous = true }
	end

	function reader:main_menu_card(slot)
		-- Preserve native card positions even if a preceding actor is
		-- missing. These cards show current vitals and the vocation level.
		local count = u8(0x020F8AF9)
		if slot < 1 or slot > count or count > 4 then return end
		local member, actor = member_address(u8(0x020F8AF4 + slot))
		if not member then return end
		local name = read.clean(read.cstring(member, 12))
		if name == "" then return end
		local vitals = u32(actor + 0x130)
		if not inram(vitals, 8) then return end
		local hp, mp = u16(vitals + 4), u16(vitals + 6)
		if hp >= 0x8000 or mp >= 0x8000 then return end
		local vocation = u8(member + 0x914)
		local level = vocation < 16 and u16(member + 0x130 + 2 * vocation)
		local label = read.vocations[vocation]
		local heading = name .. (label and label ~= "" and (", " .. label) or "")
			.. (level and level > 0 and level < 100 and (", level " .. level) or "")
		return heading, "HP " .. hp .. ", MP " .. mp
	end

	function reader:main_menu_gold()
		-- The main-menu gold window opens with the party cards when both
		-- native display flags tested at 021567D0 are clear.
		local menu = u32(0x021D83AC)
		if inram(menu, 0x2550) and u8(menu + 0x2485) == 0 and u8(menu + 0x253C) == 0 then
			return u32(0x020F6D48)
		end
	end

	function reader:main_menu()
		local rows = {}
		for slot = 1, 4 do
			local heading, vitals = self:main_menu_card(slot)
			if heading then rows[#rows + 1] = heading rows[#rows + 1] = vitals end
		end
		local gold = self:main_menu_gold()
		if gold then rows[#rows + 1] = "Gold carried " .. gold end
		if #rows == 0 then return nil end
		return { rows }
	end

	local current_key, current_panel, job
	function reader:observe(frame, enabled)
		if not enabled then current_key, current_panel, job = nil, nil, nil return nil end
		local task = self:status_task()
		local key, head, page, member, actor, vocation, active_vocation = self:individual(task)
		local whole = not task and whole_party_mode()
		key = key or whole
		if key ~= current_key then
			current_key, current_panel, job = key, nil, nil
		end
		if not key or current_panel then return current_panel, task ~= nil or whole ~= nil, task end
		if not job then
			job = coroutine.create(function()
				if whole then return whole_party(whole) end
				return self:read_page(head, page, member, actor, vocation, active_vocation)
			end)
		end
		if job then
			local ok, result = read.resume(job)
			if not ok or coroutine.status(job) == "dead" then
				job = nil
				if ok then current_panel = result end
			end
		end
		return current_panel, task ~= nil or whole ~= nil, task
	end

	return reader
end
