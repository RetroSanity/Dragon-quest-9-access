-- A review owns directional input only while one visible source is selected.
-- Sources provide copied rows and a native context key. The game owns A, B and Y.
return function(say)
	local request
	local self, page, release = {sources = {}}, nil, false
	local directions = {"Up", "Down", "Left", "Right"}

	function self:toggle(source, close_label)
		request = nil
		if page and page.source == source then
			page, release = nil, true
			say(close_label, true)
			return
		end
		local key, rows, owns = source:current()
		if owns and rows and rows[1] then
			page = {source = source, key = key, rows = rows, line = 1, closed = close_label}
			say(rows[1], true)
		end
	end

	function self:observe(frame, button)
		for _, source in ipairs(self.sources) do
			if source.observe then source:observe(frame, button) end
		end
		if request then
			local key, rows, owns = request.source:current()
			if not owns or key ~= request.key or frame > request.deadline
				or button == "a" or button == "b" or button == "start" or button == "select" then
				request = nil
			elseif rows and rows[1] then
				page = {source = request.source, key = key, rows = rows, line = 1}
				request = nil
				say(rows[1], true)
			end
		end
		self.frame = frame
		if not page then return end
		if button == "a" or button == "b" or button == "start" or button == "select" then
			page, release = nil, true
			return
		end
		local key, rows, owns, refresh = page.source:current()
		if not owns or (key ~= page.key and not refresh) then
			page, release = nil, true
		elseif key ~= page.key or rows ~= page.rows then
			page.key, page.rows, page.line = key, rows, 1
		end
	end

	function self:input(detail, pressed, held, mask)
		if detail then
			if request then request = nil return true end
			if page then
				local label = page.closed or "Details closed."
				page, release = nil, true
				say(label, true)
			else
				for _, source in ipairs(self.sources) do
					local key, rows, owns = source:current()
					if owns then
						if rows and rows[1] then
							page = {source = source, key = key, rows = rows, line = 1}
							say(rows[1], true)
						elseif source.defer then
							request = {source = source, key = key, deadline = (self.frame or 0) + 60}
						else
							say("Details are still loading.", true)
						end
						return true
					end
				end
			end
			if page then return true end
			if release then
				if held then mask() else release = false end
				return true
			end
		end
		if not page then
			if release and held then mask() elseif release then release = false end
			return false
		end
		mask()
		local rows = page.rows
		if not rows or not rows[1] then return true end
		for _, direction in ipairs(directions) do
			if pressed[direction] then
				if direction == "Left" then page.line = 1
				elseif direction == "Right" then page.line = #rows
				elseif direction == "Up" then page.line = math.max(1, page.line - 1)
				else page.line = math.min(#rows, page.line + 1) end
				say(string.format("%s, %d of %d", rows[page.line], page.line, #rows), true)
				break
			end
		end
		return true
	end
	return self
end
