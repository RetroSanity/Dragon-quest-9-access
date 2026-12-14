-- Review rows for the selected item. The renderer remains the owner of the
-- active card and its counts, descriptions, and party comparisons.
return function(read)
	local u8, u16, u32, inram = read.u8, read.u16, read.u32, read.inram
	local reader = {}
	-- The buy formatter decodes the same five extended price tags as the
	-- original item resolver. The sell formatter uses the 16-bit price.
	local buy_price = {
		[0xFFFF] = function(n) return n * 2 end,
		[0xFFFE] = function(n) return n * 2 + 1 end,
		[0xFFFD] = function(n) return n * 2 - 1 end,
		[0xFFFC] = function(n) return n * 10 end,
		[0xFFFB] = function(n) return n * 100 end,
	}

	function reader:inventory_item()
		-- Field menu modes 5 and 10 own the list and its upper item card.
		local owner = read.guest_pointer(u32(0x021D83AC), 0x2480)
		if not owner or u8(0x02109DA4) <= 1 or u32(owner + 0x1BC0) ~= 1 then return end
		local mode = u32(owner + 0x1BB8)
		if mode ~= 5 and mode ~= 10 then return end
		local card, id = owner + 0x50, u16(owner + 0x1C22)
		if id == 0 or id >= 0x8000 then return end
		if u8(card + 0x776) == 1 and u16(card + 0x770) == id and u16(card + 0x772) == id then
			local record = read.guest_pointer(u32(card + 0x4C), 0x20)
			if record and u16(record + 0x18) == id then return card, id, record end
		end
		return card, id
	end

	function reader:inventory_rows(card, record, sources, stars)
		local name = read.guest_pointer(u32(record + 4), 1)
		local title = name and read.clean(read.cstring(name, 96)) or ""
		if title == "" then return end
		local rows = {title}
		local description = read.clean(read.cstring(card + 0x630, 0x100))
		if description ~= "" then rows[#rows + 1] = description end

		if stars then rows[#rows + 1] = "Rarity, " .. stars .. (stars == 1 and " star" or " stars") end

		-- These are the upper card's actual buy/sell and unavailable widgets.
		local count = u16(card + 0xE0)
		local widgets = count <= 96 and read.guest_pointer(u32(card + 0xD4), count * 0x18)
		if widgets and count > 0 then
			local displayed = {}
			for index = 0, count - 1 do
				local widget = widgets + index * 0x18
				local id = u16(widget)
				if id == 5 or id == 6 or id == 0x19 or id == 0x1A then
					displayed[id] = u8(widget + 0x16) & 1 ~= 0
				end
			end
			local sell, buy = u16(record + 0x1A), u16(record + 0x1C)
			if displayed[5] then
				if buy_price[buy] then buy = buy_price[buy](sell) end
				rows[#rows + 1] = "Buy price, " .. buy .. " gold"
			elseif displayed[0x19] then
				rows[#rows + 1] = "Cannot buy"
			end
			if displayed[6] then
				rows[#rows + 1] = "Sell price, " .. sell .. " gold"
			elseif displayed[0x1A] then
				rows[#rows + 1] = "Cannot sell"
			end
		end
		local entries = sources and sources(card, record)
		if entries then
			for i = 1, #entries, 2 do
				local label = read.clean(entries[i + 1])
				if label ~= "" then
					rows[#rows + 1] = (entries[i] == 4 and "Dropped by, "
						or entries[i] == 2 and "Found in, " or "") .. label
				end
			end
		end
		return rows
	end


	function reader:publish(kind, key, rows, at)
		local old = self[kind]
		if not key then self[kind] = nil return end
		if old and old.key == key and table.concat(old.rows, "\0") == table.concat(rows, "\0") then
			old.at = at
		else
			self[kind] = {key = key, rows = rows, at = at}
		end
	end

	function reader:observe(at)
		self.read_at = at - 1
	end

	function reader:current()
		if not read.enabled() then return end
		local card, id, record = self:inventory_item()
		if card then
			local key = string.pack("<I4I2", card, id)
			if not record then return key, nil, true end
			if key ~= self.key or record ~= self.record or not self.rows then
				local stars = read.rarity and read.rarity(id, card)
				self.key, self.record = key, record
				self.rows = self:inventory_rows(card, record, read.sources, stars)
			end
			return key, self.rows, true
		end
		self.key, self.record, self.rows = nil, nil, nil
		local detail = read.equipment() and self.equip or self.shop
		if detail and detail.at == (self.read_at or read.frame()) then return detail.key, detail.rows, true end
	end

	return reader
end
