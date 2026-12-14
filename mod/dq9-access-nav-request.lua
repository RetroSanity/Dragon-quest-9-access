-- Values crossing the route worker boundary. All lengths are checked before
-- the handoff. A request contains no live object handles or Lua closures.
local wire = {}
local HEADER = "<s1ddddddI1I1I2I2I2I2"
local BOX = "<dddddddddI1I4s1"
local ACTOR = "<dddddddI1I1"
local MAX_BOXES, MAX_LADDERS, MAX_WALLS, MAX_BUMPS = 384, 100, 256, 32
local MAX_ACTORS, MAX_ACTOR_AREAS = 32, 32
local MAX_POINTS = 1600
local MISSING = math.huge

local function value(n)
	return n ~= MISSING and n or nil
end

function wire.snapshot(nav, x, y, z, gx, gz, gy, exact, interaction, boxes, ladders, removed, raw, trigger)
	local walls, bumps, seen = removed or {}, {}, {}
	if #boxes > MAX_BOXES or #ladders > MAX_LADDERS or #walls > MAX_WALLS then
		return nil, "Route snapshot exceeds its bounds."
	end
	for _, bucket in pairs(nav.bb) do
		for _, bump in ipairs(bucket) do
			if not seen[bump] then
				seen[bump] = true
				bumps[#bumps + 1] = bump
				if #bumps > MAX_BUMPS then return nil, "Too many temporary route obstructions." end
			end
		end
	end
	local floor = nav.floor_snapshot
	if nav.generated and not floor then return nil, "Grotto geometry is unavailable." end
	local flags = (exact and 1 or 0) + (interaction and 2 or 0)
	if raw then flags = flags + 4 + (raw.floors and 8 or 0) end
	if raw and raw.water then flags = flags | 128 end
	if trigger then flags = flags | 16 end
	if trigger and trigger.precise_clearance then flags = flags | 32 end
	if trigger and trigger.subgrid then flags = flags | 64 end
	local out = { string.pack(HEADER, nav.name, x, y or MISSING, z, gx, gz, gy or MISSING,
		flags, floor and 1 or 0,
		#boxes, #ladders, #walls, #bumps) }
	if raw then out[#out + 1] = string.pack("<d", raw.clear) end
	if trigger then
		out[#out + 1] = string.pack("<dddddddd", trigger.x0, trigger.x1, trigger.y0, trigger.y1,
			trigger.z0, trigger.z1, trigger.sine or 0, trigger.cosine or 1)
		if trigger.chests then
			local chests, selected = trigger.chests, trigger.chest
			if #chests > 6 or not chests[selected] then return nil, "Invalid generated chest snapshot." end
			out[#out + 1] = string.pack("<I1I1", 128 | #chests, selected)
			for _, chest in ipairs(chests) do
				out[#out + 1] = string.pack("<dddI1", chest.x, chest.y, chest.z, chest.state)
			end
		else
			local actors = trigger.actors or {}
			if #actors > MAX_ACTORS then return nil, "Too many field interaction actors." end
			out[#out + 1] = string.pack("<I1I1", #actors, trigger.actor or 0)
			for _, a in ipairs(actors) do
				if #a.areas > MAX_ACTOR_AREAS then return nil, "Too many field interaction areas." end
				out[#out + 1] = string.pack(ACTOR, a.x, a.y, a.z, a.dx, a.dy, a.dz, a.radius, a.ordinary and 1 or 0, #a.areas)
				for _, b in ipairs(a.areas) do out[#out + 1] = string.pack("<dddd", table.unpack(b)) end
			end
		end
	end
	if floor then
		out[#out + 1] = string.pack("<I1I1dc256", floor.width, floor.height, floor.y, floor.tiles)
	end
	for _, b in ipairs(boxes) do
		out[#out + 1] = string.pack(BOX, b.x0, b.x1, b.z0, b.z1, b.y0 or MISSING,
			b.y1 or MISSING, b.pad or MISSING, b.sine or MISSING, b.cosine or MISSING,
			(b.tdoor and 1 or 0) | (b.round and 2 or 0), b.door_id or 0, (b.door_label or ""):sub(1, 255))
	end
	for _, l in ipairs(ladders) do out[#out + 1] = string.pack("<dddd", l.x, l.z, l.bot, l.top) end
	for _, w in ipairs(walls) do out[#out + 1] = string.pack("<dddd", w[1], w[2], w[3], w[4]) end
	for _, b in ipairs(bumps) do out[#out + 1] = string.pack("<ddd", b[1], b[2], b[3]) end
	return table.concat(out)
end

function wire.request(bytes)
	local name, x, y, z, gx, gz, gy, flags, generated, bn, ln, wn, on, at = string.unpack(HEADER, bytes)
	assert(bn <= MAX_BOXES and ln <= MAX_LADDERS and wn <= MAX_WALLS and on <= MAX_BUMPS)
	local raw
	if flags & 4 ~= 0 then
		local clear
		clear, at = string.unpack("<d", bytes, at)
		assert(clear >= 0 and clear <= 1)
		raw = { clear = clear, floors = flags & 8 ~= 0, water = flags & 128 ~= 0 }
	end
	local trigger
	if flags & 16 ~= 0 then
		local x0, x1, y0, y1, z0, z1, sine, cosine
		x0, x1, y0, y1, z0, z1, sine, cosine, at = string.unpack("<dddddddd", bytes, at)
		assert(x0 < x1 and y0 < y1 and z0 < z1 and math.abs(sine) <= 1 and math.abs(cosine) <= 1)
		trigger = { x0 = x0, x1 = x1, y0 = y0, y1 = y1, z0 = z0, z1 = z1, sine = sine, cosine = cosine,
			precise_clearance = flags & 32 ~= 0, subgrid = flags & 64 ~= 0 }
		local count, selected
		count, selected, at = string.unpack("<I1I1", bytes, at)
		if count & 128 ~= 0 then
			count = count & 127
			assert((generated == 1 or name:match("^Z0[1-5]A0000$")) and count <= 6 and selected >= 1 and selected <= count)
			local chests = {}
			trigger.chest, trigger.chests = selected, chests
			for i = 1, count do
				local cx, cy, cz, state
				cx, cy, cz, state, at = string.unpack("<dddI1", bytes, at)
				chests[i] = {x = cx, y = cy, z = cz, state = state}
			end
			assert(chests[selected].state == 1)
		elseif count ~= 0 then
			assert(count <= MAX_ACTORS and selected >= 1 and selected <= count)
			local actors = {}
			trigger.actor, trigger.actors = selected, actors
			for i = 1, count do
				local x, y, z, dx, dy, dz, radius, ordinary, size
				x, y, z, dx, dy, dz, radius, ordinary, size, at = string.unpack(ACTOR, bytes, at)
				assert(size <= MAX_ACTOR_AREAS and radius >= -1 and radius <= 16)
				local areas = {}
				for j = 1, size do
					local x0, z0, x1, z1
					x0, z0, x1, z1, at = string.unpack("<dddd", bytes, at)
					assert(x0 < x1 and z0 < z1)
					areas[j] = {x0, z0, x1, z1}
				end
				actors[i] = {x = x, y = y, z = z, dx = dx, dy = dy, dz = dz, radius = radius,
					ordinary = ordinary ~= 0, areas = areas}
			end
		else
			assert(selected == 0)
		end
	end
	local floor
	if generated ~= 0 then
		local w, h, height, tiles
		w, h, height, tiles, at = string.unpack("<I1I1dc256", bytes, at)
		floor = { width = w, height = h, y = height, tiles = tiles }
	else
		assert(name:match("^%u%d%dA%d%d%d%d$"))
	end
	local boxes, ladders, walls, bumps = {}, {}, {}, {}
	for i = 1, bn do
		local x0, x1, z0, z1, y0, y1, pad, sine, cosine, door, id, label
		x0, x1, z0, z1, y0, y1, pad, sine, cosine, door, id, label, at = string.unpack(BOX, bytes, at)
		boxes[i] = { x0 = x0, x1 = x1, z0 = z0, z1 = z1, y0 = value(y0), y1 = value(y1),
			pad = value(pad), sine = value(sine), cosine = value(cosine), tdoor = door & 1 ~= 0, round = door & 2 ~= 0,
			door_id = id ~= 0 and id or nil, door_label = label ~= "" and label or nil }
	end
	for i = 1, ln do
		local a, b, lo, hi
		a, b, lo, hi, at = string.unpack("<dddd", bytes, at)
		ladders[i] = { x = a, z = b, bot = lo, top = hi }
	end
	local wall_start = at
	for i = 1, wn do
		local a, b, c, d
		a, b, c, d, at = string.unpack("<dddd", bytes, at)
		walls[i] = { a, b, c, d }
	end
	local wall_key = bytes:sub(wall_start, at - 1)
	for i = 1, on do
		local a, b, r
		a, b, r, at = string.unpack("<ddd", bytes, at)
		bumps[i] = { a, b, r }
	end
	assert(at == #bytes + 1)
	return {
		name = name, x = x, y = value(y), z = z, gx = gx, gz = gz, gy = value(gy),
		exact = flags & 1 ~= 0, interaction = flags & 2 ~= 0, floor = floor, raw = raw, trigger = trigger,
		boxes = boxes, ladders = ladders, walls = walls, wall_key = wall_key, bumps = bumps,
	}
end

function wire.result(points, remaining, through)
	assert(#points <= MAX_POINTS, "Route waypoints exceed their bound.")
	local out = { string.pack("<I2dI1", #points, remaining, through and 1 or 0) }
	for _, p in ipairs(points) do out[#out + 1] = string.pack("<ddd", p[1], p[2], p[3] or MISSING) end
	if through then
		out[#out + 1] = string.pack("<ddI4s1", through.x, through.z, through.id or 0, through.label or "")
	end
	return table.concat(out)
end

function wire.route(bytes)
	local count, remaining, has_through, at = string.unpack("<I2dI1", bytes)
	assert(count <= MAX_POINTS)
	local points, through = {}, nil
	for i = 1, count do
		local x, z, y
		x, z, y, at = string.unpack("<ddd", bytes, at)
		points[i] = { x, z, value(y) }
	end
	if has_through ~= 0 then
		local x, z, id, label
		x, z, id, label, at = string.unpack("<ddI4s1", bytes, at)
		through = { x = x, z = z, id = id ~= 0 and id or nil, label = label ~= "" and label or nil }
	end
	assert(at == #bytes + 1)
	return points, remaining, through
end

return wire
