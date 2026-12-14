-- Keep the existing field stat hotkeys. This adapter owns I in native status panels.
return function(reader, api)
	local source, panel, owns, task = {}, nil, false, nil
	local rows
	function source:observe(frame)
		local previous = panel
		panel, owns, task = reader:observe(frame, api.enabled())
		if panel == previous then return end
		rows = nil
		if not panel then return end
		rows = {}
		for _, group in ipairs(panel.groups) do
			for _, line in ipairs(group) do rows[#rows + 1] = line end
		end
		api.say(panel.heading, true)
	end
	function source:current()
		return task or panel, rows, owns, task ~= nil
	end
	function source:owns()
		return owns
	end
	return source
end
