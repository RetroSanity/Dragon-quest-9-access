-- Read the compositor's selected recipe and the pot's foreground choice.
-- The game owns all recipe selection, menu transitions, and input.
return function(read)
	local u8, u16, u32, inram = read.u8, read.u16, read.u32, read.inram
	local reader, prompt = {}, {}
	function reader:recipe_owner(owner)
		-- The render publication owns this card. The input-side recipe
		-- pointers and async load phase can lead the displayed content.
		if not inram(owner, 0x1280) then return end
		local card = owner + 0xAE4
		local record = read.guest_pointer(u32(card + 0x4C), 0x20)
		if not record then return end
		local id = u16(record + 0x18)
		if id == 0 or id == 0xFFFF or u16(card + 0x770) ~= id then return end
		local visible = u8(card + 0x79B) & 2 ~= 0
		return card, record, id, visible
	end

	-- The buy formatter decodes the same five extended price tags as the
	-- original item resolver. The sell formatter uses the 16-bit price.
	local buy_price = {
		[0xFFFF] = function(n) return n * 2 end,
		[0xFFFE] = function(n) return n * 2 + 1 end,
		[0xFFFD] = function(n) return n * 2 - 1 end,
		[0xFFFC] = function(n) return n * 10 end,
		[0xFFFB] = function(n) return n * 100 end,
	}

	function reader:recipe_rows(card, record, visible, vocation_mask, vocations)
		local function item_name(item)
			local name = read.guest_pointer(u32(item + 4), 1)
			if not name then return end
			local text = read.clean(read.cstring(name, 96))
			return text ~= "" and text:gsub("^%l", string.upper) or nil
		end
		local title = item_name(record)
		if not title then return end
		local rows = {title}
		local unmade = u16(card + 0x774) & 0x1000 ~= 0
		local stars = unmade and 0 or (u32(record + 8) >> 9) & 7
		if stars <= 5 then rows[#rows + 1] = string.format("Rarity, %d of 5 stars", stars) end
		rows[#rows + 1] = unmade and "Not made yet." or "Made."
		-- The formatted description box contains the native unmade message
		-- or the revealed item description. It is cleared on item changes.
		local description = read.clean(read.cstring(card + 0x630, 0x100))
		if not unmade and description ~= "" then rows[#rows + 1] = description end
		local category = u32(record + 8) & 0xF
		if category <= 7 then
			local mask = vocation_mask and vocation_mask(card, record)
			if mask then
				local allowed = {}
				for job, name in ipairs(vocations) do
					if mask & (1 << (job - 1)) ~= 0 then allowed[#allowed + 1] = name end
				end
				rows[#rows + 1] = "Used by, " .. (#allowed > 0 and table.concat(allowed, ", ") or "none of the shown vocations")
			end
		else
			local sell, buy = u16(record + 0x1A), u16(record + 0x1C)
			if buy_price[buy] then buy = buy_price[buy](sell) end
			rows[#rows + 1] = category ~= 9 and buy > 0 and "Buy price, " .. buy .. " gold" or "Cannot buy"
			rows[#rows + 1] = category ~= 9 and sell > 0 and "Sell price, " .. sell .. " gold" or "Cannot sell"
		end
		if visible then
			rows[#rows + 1] = "Recipe ingredients."

			local batches = u8(card + 0x799)
			for slot = 0, 2 do
				-- The original row renderer reads the formatted name
				-- directly. These slots never contain item records.
				local label = read.guest_pointer(u32(card + 0x784 + slot * 4), 1)
				if label then
					local name = read.clean(read.cstring(label, 128))
					local need = u8(card + 0x790 + slot) * batches & 255
					if need > 0 and name ~= "" then
						local stock, equipped = u8(card + 0x793 + slot), u8(card + 0x796 + slot)
						local shortage = stock < need and string.format(", short by %d", need - stock) or ""
						rows[#rows + 1] = string.format("%s, need %d, stock %d, equipped %d%s",
							name, need, stock, equipped, shortage)
					end
				end
			end
		else
			rows[#rows + 1] = "Recipe hidden."
		end
		return rows
	end

	-- Look up the published message ID in the native menu text bank.
	local function native_text(bank, id, limit)
		limit = limit or 96
		local count, entries = u16(bank) & 0xFFF, u32(bank + 4)
		if count < 1 or count > 256 or not inram(entries, count * 8) then return end
		local lo, hi = 0, count - 1
		while lo <= hi do
			local mid = (lo + hi) // 2
			local entry = entries + mid * 8
			local key = u16(entry)
			if key == id then
				local ptr = u32(entry + 4)
				if inram(ptr, limit) then return read.clean(read.cstring(ptr, limit)) end
				return
			elseif key < id then lo = mid + 1
			else hi = mid - 1 end
		end
	end


	function reader:alchemy_question(task, id)
		-- The original formatter resolves these fixed prompts through str_ren.
		return native_text(task + 0x158, id, 256)
	end


	local current_key, current_rows

	function reader:current()
		if not read.enabled() or prompt.kind or not read.recipe_list() then
			current_key, current_rows = nil, nil
			return
		end
		local owner = read.recipe_card and read.recipe_card()
		if not owner then return end
		local card, record, id, visible = self:recipe_owner(owner)
		if not card then
			current_key, current_rows = nil, nil
			return owner, nil, true
		end
		local key = string.pack("<I4I4I2B",card,record,id,visible and 1 or 0)
		if key ~= current_key then
			current_key = key
			current_rows = self:recipe_rows(card, record, visible, read.vocation_mask, read.vocations)
		end
		return key, current_rows, true
	end

	function reader:owns_prompt()
		return prompt.kind ~= nil
	end

	function reader:observe()
		local depth = u8(0x02109DA4)
		local task = read.enabled() and depth >= 1 and depth <= 8
			and u8(0x02109DAE + depth - 1) == 6 and read.guest_pointer(u32(0x021D83EC),0x3B4)
		local layout = task and read.guest_pointer(u32(task+0x14),0x40)
		if not layout then prompt = {} return end
		local mode, phase = u8(task+0x38F), u8(task+0x390)
		local kind, id, selecting, caption
		if mode == 4 or (mode == 1 and u16(task+0x394) & 2 == 0) then
			kind,id,selecting,caption = 1,0,mode == 4 and phase == 1,mode == 1
		elseif mode == 10 and (phase == 2 or phase == 3) then
			kind,id,selecting = 2,3,phase == 3
		elseif mode == 7 and (phase == 6 or phase == 7) then
			kind,id,selecting = 2,10,phase == 7
		end
		if prompt.task ~= task or prompt.layout ~= layout or prompt.kind ~= kind or prompt.id ~= id then
			prompt = {task=task,layout=layout,kind=kind,id=id}
		end
		if not kind then return end
		local confirmation = kind == 2
		local first, last, window = 2,4,2
		if confirmation then first,last,window = 34,35,7 end
		local ready = selecting and u16(task+0x36E) == window
			and (confirmation or read.window(layout,window))
		local showing_caption = caption or (u16(task+0x37E) == id and u32(task+0x3B0) == 1)
		if not prompt.spoken and (ready or showing_caption and read.window(layout,1)) then
			local question = self:alchemy_question(task,id)
			if question and question ~= "" then
				read.queue(question)
				prompt.spoken = true
			end
		end
		if not ready or not prompt.spoken then return end
		local cursor = confirmation and u16(task+0x36C) or u16(layout+0x36)
		if cursor < first or cursor > last or cursor == prompt.cursor then return end
		local widgets, count = u32(layout+4),u16(layout+8)
		if count < 1 or count > 128 or not inram(widgets,count*0x30) then return end
		for slot=0,count-1 do
			if u16(widgets+slot*0x30+4) == cursor then
				local label = read.layout_box(layout,widgets,slot)
				if label and label ~= "" then
					read.queue(label..", "..(cursor-first+1).." of "..(last-first+1))
					prompt.cursor = cursor
				end
				return
			end
		end
	end

	return reader
end
