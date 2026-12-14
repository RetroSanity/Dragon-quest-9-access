-- Collision and route math. The caller owns the world state and cancellation.
NAV_FILE = DIR and DIR .. "dq9-access-maps.bin"
NAV_LOCAL_FILE = DIR and DIR .. "dq9-access-local-maps.bin"
NAV_SURFACE_FILE = DIR and DIR .. "dq9-access-walk-surfaces.txt"
local nav_index = nil          -- name -> { off, n }
WALLS_PASS = {}
NB = 2.0                 -- bucket size in world units
NCELL = 0.5              -- path grid size
local NARROW_STAIR_WIDTH = 0.75
local GROTTO_TILE_SIZE, GROTTO_TILE_COLUMNS = 8, 16

local function read_verified_surfaces(index)
	local f = NAV_SURFACE_FILE and io.open(NAV_SURFACE_FILE, "rb")
	if not f then return end
	local data = f:read(131073)
	f:close()
	if not data or #data > 131072 or not data:match("^DQ9%-LEVEL%-SURFACES 1[\r\n]") then return end
	for line in data:gmatch("[\r\n]+([^\r\n]+)") do
		local name, key, coords = line:match("^(%u%d%dA%d%d%d%d) (%x+) (.+)$")
		local entry = name and index[name]
		if entry and entry.variant and #key >= 28 and #key <= 28 * 126 and #key % 28 == 0 then
			local values = {}
			for token in coords:gmatch("%S+") do values[#values + 1] = math.tointeger(token) or math.huge end
			local x0, x1, z0, z1, y = table.unpack(values)
			if #values == 5 and x0 < x1 and z0 < z1
				and math.max(math.abs(x0), math.abs(x1), math.abs(z0), math.abs(z1), math.abs(y)) < 4096000 then
				local revision = key:gsub("..", function(pair) return string.char(tonumber(pair, 16)) end)
				local dx, dz, shift = x1 - x0, z1 - z0, 0
				while math.max(dx, dz) > 32767 do dx, dz, shift = dx >> 1, dz >> 1, shift + 1 end
				if dx > 0 and dz > 0 then
					local triangle = "<hhhhhhhhhhhh"
					local triangles = string.pack(triangle, 0, 0, 0, 0, 0, dz, dx, 0, 0, 4096, 0, 0)
						.. string.pack(triangle, dx, 0, 0, 0, 0, dz, dx, 0, dz, 4096, 0, 0)
					local surfaces = entry.verified_surfaces or {}
					local chunks = surfaces[revision] or {}
					chunks[#chunks + 1] = string.pack("<I2I2i4i4i4", shift | 0x8000, 2, x0, y, z0) .. triangles
					surfaces[revision], entry.verified_surfaces = chunks, surfaces
				end
			end
		end
	end
end

function nav_load_index()
	if nav_index then return nav_index end
	nav_index = {}
	local function read_catalog(path, components)
		if not path then return end
		local f = io.open(path, "rb")
		if not f then return end
		local head = f:read(8)
		if head and #head == 8 and head:sub(1, 4) == (components and "DQ9C" or "DQ9N") then
			local count = string.unpack("<I4", head, 5)
			local length = f:seek("end")
			local start = 8 + count * 16
			if length and count <= 4096 and start <= length and f:seek("set", 8) then
				local idx = f:read(count * 16) or ""
				if #idx == count * 16 then
					for at = 1, #idx, 16 do
						local name, off = string.unpack("<c8I4", idx, at)
						if components then
							local size = string.unpack("<I4", idx, at + 12)
							local variant = size & 0x80000000 ~= 0
							size = size & 0x7fffffff
							if off >= start and off + size <= length and size >= 28 and size <= 2 * 1024 * 1024 then
								nav_index[name] = { file = path, off = off, size = size, components = true, variant = variant, fallback = nav_index[name] }
							end
						else
							local n, shift = string.unpack("<I2I2", idx, at + 12)
							if off >= start and off + n * 24 <= length and n > 0 and shift <= 12 then
								nav_index[name] = { file = path, off = off, size = n * 24, scale = 2 ^ (12 - shift) }
							end
						end
					end
				end
			end
		end
		f:close()
	end
	read_catalog(NAV_FILE)
	read_catalog(NAV_LOCAL_FILE, true)
	read_verified_surfaces(nav_index)
	-- The exterior cell archive has the same collision bytes as the
	-- Gortress root. Keep a separate key for learned walls and route state.
	nav_index.S07A0700 = nav_index.S07A0700 or nav_index.S07A0000
	return nav_index
end

function wall_passable(name, w)
	for _, q in ipairs(WALLS_PASS[name] or {}) do
		if math.abs(q[1] - w[1]) < 0.02 and math.abs(q[2] - w[2]) < 0.02 and math.abs(q[3] - w[3]) < 0.02 and math.abs(q[4] - w[4]) < 0.02 then return true end
	end
	return false
end
function bucket_add(t, x0, z0, x1, z1, v)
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
local function read_nav_parts(e)
	local f = io.open(e.file, "rb")
	if not f then return nil end
	local raw = f:seek("set", e.off) and f:read(e.size)
	f:close()
	if not raw or #raw ~= e.size then return nil end
	return raw, e.components and 0 or e.scale
end

local function scene_components(entry)
	if entry.parts then return entry.parts end
	local raw = read_nav_parts(entry)
	if not raw then return end
	local count, at = string.unpack("<I2", raw)
	if count < 1 or count > 128 then return end
	local parts = {}
	for _ = 1, count do
		if at + 21 > #raw then return end
		local id, shift, rows, a, b, c, d, first = string.unpack("<I2I2I2I4I4I4I4", raw, at)
		at = first + 24 * rows
		if parts[id] or shift > 12 or rows == 0 or at > #raw + 1 then return end
		parts[id] = { shift = shift, rows = rows, a = a, b = b, c = c, d = d, data = raw:sub(first, at - 1) }
	end
	if at ~= #raw + 1 then return end
	entry.parts = parts
	return parts
end

-- The field's type-one query subtracts both the placement and the collision
-- object's translations. It skips disabled placements and disabled ancestors.
-- Only this small published list is observed. The mesh bytes stay baked.
function nav_scene_snapshot(entry, zone, u16, u32, s32, inram, previous, automatic_doors)
	local parts = scene_components(entry)
	if not parts then return end
	local list, count = u32(zone + 0x824), u32(zone + 0x82c)
	if count < 1 or count > 128 or not inram(list, count * 4) then return end
	local selected, key, seen = {}, {}, {}
	for i = 0, count - 1 do
		local placement = u32(list + 4 * i)
		if not inram(placement, 0x70) then return end
		local enabled = u16(placement + 2) & 5 == 0
		local parent, depth = u32(placement + 0x28), 0
		while enabled and parent ~= 0 do
			depth = depth + 1
			if depth > 32 or not inram(parent, 0x2c) then return end
			enabled = u16(parent + 2) & 4 == 0
			parent = u32(parent + 0x28)
		end
		if enabled then
			local id, resource = u16(placement), u32(placement + 0x24)
			local part = parts[id]
			if seen[id] or not part or not inram(resource, 8) or u16(resource) ~= 1 then return end
			local object = u32(resource + 4)
			if not inram(object, 0x3c) then return end
			local raw = u32(object)
			if not inram(raw, 40) or u32(raw + 4) ~= part.shift or u32(raw + 20) ~= part.rows then return end
			local offset = u32(raw + 36)
			local first, last = raw + offset, raw + offset + 28 * (part.rows - 1)
			if offset < 40 or not inram(first, last - first + 8) or u32(first) ~= part.a or u32(first + 4) ~= part.b
				or u32(last) ~= part.c or u32(last + 4) ~= part.d then return end
			local x, y, z = s32(placement + 8) + s32(object + 0x30),
				s32(placement + 12) + s32(object + 0x34), s32(placement + 16) + s32(object + 0x38)
			if math.max(math.abs(x), math.abs(y), math.abs(z)) > 0x7fffffff then return end
			seen[id] = true
			-- A qualified same-room door removes this exact panel as part of
			-- normal walking input. Other colliders stay in the planning mesh.
			if not automatic_doors or not automatic_doors[id] then
				local index = #selected + 1
				selected[index] = part
				key[index] = string.pack("<I2i4i4i4", id, x, y, z)
			end
		end
	end
	if #selected == 0 then return end
	local revision = table.concat(key)
	if previous and previous.revision == revision then
		previous.enabled = seen
		return previous
	end
	local bake = {}
	for i, part in ipairs(selected) do
		bake[i] = string.pack("<I2I2", 0x8000 | part.shift, part.rows) .. key[i]:sub(3) .. part.data
	end
	-- Original movement can retain ground height through a level gap.
	-- Use a tested surface only with the exact checked native layout.
	local supplements = entry.verified_surfaces and entry.verified_surfaces[revision]
	if supplements and #selected + #supplements <= 128 then
		bake[#bake + 1] = table.concat(supplements)
	end
	return { revision = revision, raw = table.concat(bake), enabled = seen }
end

-- The game owner reads the installed bake. The route worker uses exactly
-- these immutable bytes and can build its indexes without filesystem access.
function nav_from_bake(name, raw, scale)
	if not raw or #raw == 0 then return nil end
	local parts = {}
	if scale == 0 then
		local at = 1
		local max_parts = name:match("^Z0[1-5]A0000$") and 257 or 128
		while at <= #raw do
			nav_checkpoint()
			if at + 3 > #raw or #parts >= max_parts then return nil end
			local shift, count, first = string.unpack("<I2I2", raw, at)
			local raised = max_parts == 257 and shift & 0x4000 ~= 0
			if raised then shift = shift & ~0x4000 end
			local dx, dy, dz = 0, 0, 0
			if shift & 0x8000 ~= 0 then
				if first + 11 > #raw then return nil end
				dx, dy, dz, first = string.unpack("<i4i4i4", raw, first)
				dx, dy, dz, shift = dx / 4096, dy / 4096, dz / 4096, shift & 0x7fff
			end
			local after = first + count * 24
			if shift > 12 or count == 0 or after > #raw + 1 then return nil end
			parts[#parts + 1] = { first = first, after = after, scale = 2 ^ (12 - shift), x = dx, y = dy, z = dz, raised = raised }
			at = after
		end
	else
		if #raw % 24 ~= 0 or not scale or scale < 1 or scale > 4096 or scale & (scale - 1) ~= 0 then return nil end
		parts[1] = { first = 1, after = #raw + 1, scale = scale, x = 0, y = 0, z = 0 }
	end
	local n = { name = name, walls = {}, wb = {}, fb = {}, bb = {}, nfloors = 0,
		bake = raw, bake_scale = scale, variant = scale == 0 and raw:byte(2) >= 128 }
	local generated_floor = n.variant and name:match("^Z0[1-5]A0000$") ~= nil
	-- The fixed arenas use the same face directions as generated floors.
	-- Their collision is a single scene mesh without a generated tile grid.
	n.directed_walls = generated_floor or scale == 0 and name:match("^Z0[1-5]A9900$") ~= nil
	if generated_floor then n.grotto_tiles = {} end
	local gittish_empire = name == "F34A0000"
	local min_x, min_z, max_x, max_z = math.huge, math.huge, -math.huge, -math.huge
	for _, part in ipairs(parts) do
		local sc = part.scale
		local dx, dy, dz = part.x, part.y, part.z
		if part.raised then n.grotto_stair = {dx, dz} end
		if n.grotto_tiles and not part.raised then
			local column, row = dx / GROTTO_TILE_SIZE, dz / GROTTO_TILE_SIZE
			n.grotto_tiles[row * GROTTO_TILE_COLUMNS + column] = true
		end
		for at = part.first, part.after - 1, 24 do
			if (at - part.first) % (16 * 24) == 0 then nav_checkpoint() end
			local v = { string.unpack("<hhhhhhhhhh", raw, at) }
			local ny = v[10] / 4096
			local x1, z1, x2, z2, x3, z3 = v[1] / sc + dx, v[3] / sc + dz, v[4] / sc + dx,
				v[6] / sc + dz, v[7] / sc + dx, v[9] / sc + dz
			local y1, y2, y3 = v[2] / sc + dy, v[5] / sc + dy, v[8] / sc + dy
			min_x, min_z = math.min(min_x, x1, x2, x3), math.min(min_z, z1, z2, z3)
			max_x, max_z = math.max(max_x, x1, x2, x3), math.max(max_z, z1, z2, z3)
			if ny >= 0.5 then
				-- The flat background plane lies below the original mover's
				-- standing surface. The flag also occurs on real sloped terrain.
				if gittish_empire and y1 == 0.0703125 and y2 == y1 and y3 == y1
					and raw:byte(at + 23) & 2 ~= 0 then goto next_face end
				local tri = { x1, z1, x2, z2, x3, z3, y1, y2, y3 }
				if part.raised then
					tri.raised = true
					local stair = n.grotto_stair
					if not stair[3] and math.max(y1, y2, y3) - math.min(y1, y2, y3) > 0.5 then
						-- The rotated ramp face gives the direction down to its
						-- approach. The warp box can keep its original rotation.
						local nx = (y2 - y1) * (z3 - z1) - (z2 - z1) * (y3 - y1)
						local nz = (x2 - x1) * (y3 - y1) - (y2 - y1) * (x3 - x1)
						if math.abs(nx) > math.abs(nz) then
							stair[3], stair[4] = nx > 0 and 1 or -1, 0
						else
							stair[3], stair[4] = 0, nz > 0 and 1 or -1
						end
					end
				end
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
					local w = { p[ba][1], p[ba][2], p[bb][1], p[bb][2], math.min(y1, y2, y3), math.max(y1, y2, y3) }
					if part.raised then w.raised = true end
					if n.directed_walls then
						-- The grotto solver allows motion out of the back of a face.
						w.nx = (y2 - y1) * (z3 - z1) - (z2 - z1) * (y3 - y1)
						w.nz = (x2 - x1) * (y3 - y1) - (y2 - y1) * (x3 - x1)
					end
					-- the kind of wall, from the low bits of its flags: 3 is furniture (counters, tables,
					-- shelves) that the game lets you talk across; 0 and 6 are the building's walls
					w.k = (raw:byte(at + 20) or 0) % 16
					w.land = raw:byte(at + 23)
					-- where each corner sits along the footprint (0..1) and its height, so the wall's
					-- height at any point along it can be worked out (a slanted wall beside a ramp)
					local ax, az = w[3] - w[1], w[4] - w[2]
					local l = ax * ax + az * az
					local ys = { y1, y2, y3 }
					for c = 1, 3 do
						w[5 + 2 * c] = ((p[c][1] - w[1]) * ax + (p[c][2] - w[2]) * az) / l
						w[6 + 2 * c] = ys[c]
					end
					if n.variant and math.abs((x2 - x1) * (z3 - z1) - (x3 - x1) * (z2 - z1)) > 0.0001 then
						w.slanted = { x1, y1, z1, x2, y2, z2, x3, y3, z3 }
					end
					if n.variant or not wall_passable(name, w) then
						n.walls[#n.walls + 1] = w
						bucket_add(n.wb, math.min(x1, x2, x3) - 0.8, math.min(z1, z2, z3) - 0.8,
						           math.max(x1, x2, x3) + 0.8, math.max(z1, z2, z3) + 0.8, w)
					end
				end
			end
			::next_face::
		end
	end
	n.bounds = { min_x, min_z, max_x, max_z }
	return n
end
function nav_build(name, scene)
	local entry = nav_load_index()[name]
	if not entry then return nil end
	if entry.variant then
		local geometry = scene and nav_from_bake(name, scene.raw, 0)
		return geometry and geometry.nfloors > 0 and geometry or nil
	end
	local raw, scale = read_nav_parts(entry)
	local nav = nav_from_bake(name, raw, scale)
	if not nav and entry.fallback then
		raw, scale = read_nav_parts(entry.fallback)
		nav = nav_from_bake(name, raw, scale)
	end
	return nav
end
function seg_dist2(px, pz, ax, az, bx, bz)
	local abx, abz = bx - ax, bz - az
	local l = abx * abx + abz * abz
	local t = l > 0 and ((px - ax) * abx + (pz - az) * abz) / l or 0
	if t < 0 then t = 0 elseif t > 1 then t = 1 end
	local dx, dz = px - (ax + t * abx), pz - (az + t * abz)
	return dx * dx + dz * dz
end
local function cross(ox, oz, px, pz, qx, qz) return (px - ox) * (qz - oz) - (pz - oz) * (qx - ox) end
function seg_cross(ax, az, bx, bz, cx, cz, dx, dz)
	local d1, d2 = cross(cx, cz, dx, dz, ax, az), cross(cx, cz, dx, dz, bx, bz)
	local d3, d4 = cross(ax, az, bx, bz, cx, cz), cross(ax, az, bx, bz, dx, dz)
	return ((d1 > 0) ~= (d2 > 0)) and ((d3 > 0) ~= (d4 > 0))
end
function has_floor(n, x, z)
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
function clear_at(n, x, z, clear, floors)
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
function nav_block(n, x, z, r)
	bucket_add(n.bb, x - r - 1, z - r - 1, x + r + 1, z + r + 1, { x, z, r })
end
-- (walls wholly below your feet, or high above your head, are on another level)
function wall_between(n, x0, z0, x1, z1)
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
function warp_coordinates(b, x, z, inverse)
	if not b.sine then return x, z end
	local cx, cz = (b.x0 + b.x1) / 2, (b.z0 + b.z1) / 2
	local sin = inverse and -b.sine or b.sine
	x, z = x - cx, z - cz
	return cx + b.cosine * x + sin * z, cz - sin * x + b.cosine * z
end

function box_depth(b, x, z)
	x, z = warp_coordinates(b, x, z, true)
	return math.min(x - b.x0, b.x1 - x, z - b.z0, b.z1 - z)
end

function line_ok(n, x0, z0, x1, z1, clear, avoid)
	local d = math.sqrt((x1 - x0) ^ 2 + (z1 - z0) ^ 2)
	local steps = math.max(1, math.ceil(d / 0.3))
	local lx, lz = x0, z0
	for i = 1, steps do
		if i % 16 == 0 then nav_checkpoint() end
		local x, z = x0 + (x1 - x0) * i / steps, z0 + (z1 - z0) * i / steps
		if not clear_at(n, x, z, clear, false) or wall_between(n, lx, lz, x, z) then return false end
		if avoid then
			for _, b in ipairs(avoid) do
				if box_depth(b, x, z) > -0.5 then return false end
			end
		end
		lx, lz = x, z
	end
	return true
end

function index_avoid(avoid)
	if not avoid or #avoid < 4 then return nil end
	local bins = {}
	for _, b in ipairs(avoid) do
		local pad = b.pad or 0.6
		local x0, x1, z0, z1 = b.x0 - pad, b.x1 + pad, b.z0 - pad, b.z1 + pad
		if b.sine then
			local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
			local c, s = math.abs(b.cosine), math.abs(b.sine)
			local dx, dz = (x1 - x0) / 2, (z1 - z0) / 2
			local w, d = c * dx + s * dz, s * dx + c * dz
			x0, x1, z0, z1 = cx - w, cx + w, cz - d, cz + d
		end
		bucket_add(bins, x0, z0, x1, z1, b)
		nav_checkpoint()
	end
	return bins
end
function avoid_at(bins, avoid, x, z)
	if not bins then return avoid end
	return bins[math.floor(x / NB) * 100000 + math.floor(z / NB)]
end
function reverse_points(points)
	for a = 1, #points // 2 do
		local b = #points - a + 1
		points[a], points[b] = points[b], points[a]
		if a % 32 == 0 then nav_checkpoint() end
	end
end
NEIGH = { { 1, 0, 1 }, { -1, 0, 1 }, { 0, 1, 1 }, { 0, -1, 1 }, { 1, 1, 1.4142 }, { 1, -1, 1.4142 }, { -1, 1, 1.4142 }, { -1, -1, 1.4142 } }
-- Probe a bounded number of shortcuts. A failed long chord does not rule
-- out shorter ones, and every shortcut we take has passed its own check.
function furthest_smoothing_point(first, last, can_reach)
	if last <= first + 1 or can_reach(last) then return last end
	local best, blocked = first + 1, last
	while blocked - best > 1 do
		nav_checkpoint()
		local probe = (best + blocked) // 2
		if can_reach(probe) then best = probe else blocked = probe end
	end
	return best
end
local function find_sailing_path(n, sx, sz, gx, gz, clear, floors, avoid, fast, precise)
	local C = NCELL
	if precise and line_ok(n, sx, sz, gx, gz, clear, avoid) then
		return {{gx, gz}}, 0
	end
	local avoid_bins = index_avoid(avoid)
	local si, sj = math.floor(sx / C + 0.5), math.floor(sz / C + 0.5)
	local gi, gj = math.floor(gx / C + 0.5), math.floor(gz / C + 0.5)
	-- Wall-only maps have no floor graph. Search the baked envelope including
	-- the two endpoints and room to step around the edge of a baked wall.
	local bounds = n.bounds or { sx, sz, gx, gz }
	local left = math.floor((math.min(bounds[1], sx, gx) - NB) / C)
	local right = math.ceil((math.max(bounds[3], sx, gx) + NB) / C)
	local near = math.floor((math.min(bounds[2], sz, gz) - NB) / C)
	local far = math.ceil((math.max(bounds[4], sz, gz) + NB) / C)
	if precise then
		-- Stay inside the native ocean wrap boundary during this course.
		left, right = math.max(left, -144 / C), math.min(right, 144 / C - 1)
		near, far = math.max(near, -112 / C), math.min(far, 112 / C - 1)
	end
	local function key(i, j) return (i - left) * (far - near + 1) + j - near end
	local function h(i, j) local a, b = math.abs(i - gi), math.abs(j - gj) return math.max(a, b) + 0.4142 * math.min(a, b) end
	local ok = {}
	local function passable(i, j)
		if i < left or i > right or j < near or j > far then return false end
		local k = key(i, j)
		local v = ok[k]
		if v == nil then
			local x, z = i * C, j * C
			v = clear_at(n, x, z, clear, floors)
			local boxes = v and avoid_at(avoid_bins, avoid, x, z)
			if boxes then
				-- keep out of doorways and exits you are not going to
				for _, b in ipairs(boxes) do
					local pd = b.pad or 0.6
					if box_depth(b, x, z) > -pd then v = false break end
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
	local weight = fast and 1.5 or 1
	local sk = key(si, sj)
	if precise then
		for _, d in ipairs({{0, 0}, table.unpack(NEIGH)}) do
			local i, j = si + d[1], sj + d[2]
			if passable(i, j) and line_ok(n, sx, sz, i * C, j * C, clear, avoid) then
				local k, distance = key(i, j), math.sqrt((sx / C - i)^2 + (sz / C - j)^2)
				g[k] = distance
				push(distance + weight * h(i, j), k, i, j)
			end
		end
	else
		g[sk] = 0
		push(weight * h(si, sj), sk, si, sj)
	end
	local best, bestk, bi, bj = h(si, sj), sk, si, sj
	local joined = false
	local count = 0
	while hn > 0 do
		local e = pop()
		local k, i, j = e[2], e[3], e[4]
		local gc = g[k]
		if e[1] - weight * h(i, j) <= gc + 0.0001 then
			local hd = h(i, j)
			if hd < best then best, bestk, bi, bj = hd, k, i, j end
			-- (a goal right against a wall or the edge can never be stood on exactly: once the
			-- search has gone on a while, a step or so short of it will do)
			if precise then
				if hd <= 2 and line_ok(n, i * C, j * C, gx, gz, clear, avoid) then
					best, bestk, bi, bj = 0, k, i, j
					joined = true
					break
				end
			elseif hd < 1 then break end
			count = count + 1
			if count % 16 == 0 then nav_checkpoint() end
			for _, d in ipairs(NEIGH) do
				local ni, nj = i + d[1], j + d[2]
				local nk, ng = key(ni, nj), gc + d[3]
				if ng < (g[nk] or 1e18) and passable(ni, nj)
					and not wall_between(n, i * C, j * C, ni * C, nj * C) then
					g[nk] = ng came[nk] = { k, i, j }
					push(ng + weight * h(ni, nj), nk, ni, nj)
				end
			end
		end
	end
	if precise and not joined then return {}, math.huge end
	-- walk back from the closest point reached
	local pts = {}
	local k, i, j = bestk, bi, bj
	while k do
		pts[#pts + 1] = { i * C, j * C }
		if #pts % 32 == 0 then nav_checkpoint() end
		local c = came[k]
		if not c then break end
		k, i, j = c[1], c[2], c[3]
	end
	reverse_points(pts)
	if precise then
		table.insert(pts, 1, {sx, sz})
		pts[#pts + 1] = {gx, gz}
	end
	-- straighten it: from each point jump to the farthest point you can walk to in a line
	local out = {}
	local a = 1
	while a < #pts do
		nav_checkpoint()
		local b = furthest_smoothing_point(a, math.min(#pts, a + 40), function(probe)
			return line_ok(n, pts[a][1], pts[a][2], pts[probe][1], pts[probe][2], precise and clear or clear * 0.8, avoid)
		end)
		out[#out + 1] = pts[b]
		a = b
	end
	return out, best * C
end

function plan_sailing_path(n, sx, sz, gx, gz, clear)
	return find_sailing_path(n, sx, sz, gx, gz, clear, false, {}, true, true)
end

-- The same, but knowing about levels: a bridge over a hall, a balcony, stairs between them.
-- Every half step it keeps the height of the floor you would be standing on; you can only step
-- onto floor near that height, and only walls at the height of your body are in the way.
function floor_heights(n, x, z)
	local b = n.fb[math.floor(x / NB) * 100000 + math.floor(z / NB)]
	local out = {}
	local raised
	if not b then return out end
	for _, t in ipairs(b) do
		local x1, z1, x2, z2, x3, z3 = t[1], t[2], t[3], t[4], t[5], t[6]
		local d = (z2 - z3) * (x1 - x3) + (x3 - x2) * (z1 - z3)
		if d ~= 0 and t[7] then
			local l1 = ((z2 - z3) * (x - x3) + (x3 - x2) * (z - z3)) / d
			local l2 = ((z3 - z1) * (x - x3) + (x1 - x3) * (z - z3)) / d
			if l1 >= -0.001 and l2 >= -0.001 and l1 + l2 <= 1.001 then
				local height = l1 * t[7] + l2 * t[8] + (1 - l1 - l2) * t[9]
				if t.raised then raised = math.max(height, raised or height) end
				out[#out + 1] = height
			end
		end
	end
	if n.name == "F34A0000" and x >= -79.7 and x <= -76 and z >= 5 and z <= 31.1 then
		-- Along the west road the original mover stays on the raised shelf.
		-- Keep the lower surface wherever it extends beyond that shelf.
		for _, height in ipairs(out) do
			if math.abs(height - 2.15625) < 0.01 then
				for i = #out, 1, -1 do
					if math.abs(out[i] - 1.15625) < 0.01 then table.remove(out, i) end
				end
				break
			end
		end
	end
	if raised then
		-- A solid stair occupies the space below its upper surface.
		local highest = raised
		for _, height in ipairs(out) do highest = math.max(highest, height) end
		return {highest}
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
function navigation_arrival_floor(n, target, height)
	if not target.monster_height then return floor_near(n, target.x, target.z, target.gy or height, 0.55) end
	-- The encounter selector tests the hero and monster collision spans
	-- (02196644). Two supported floors can overlap the same encounter.
	-- Qualify the route's actual floor, including a floor below the monster.
	local floor, distance = nil, 0.55
	for _, h in ipairs(floor_heights(n, target.x, target.z)) do
		local stand = h + 409 / 4096
		local gap = math.abs(h - height)
		if stand + target.hero_height >= target.gy and stand <= target.gy + target.monster_height and gap <= distance then
			floor, distance = h, gap
		end
	end
	return floor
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
-- ledge above you start just under where the band used to end)
function wall_in_band(w, h, x, z)
	if w[5] >= h + 1.35 or w[6] <= h + 0.3 then return false end
	if not x then return true end
	local lo, hi = wall_span_at(w, x, z)
	return lo < h + 1.35 and hi > h + 0.3
end
local function wall_slice(v, height)
	local sx, sz
	for i = 1, 7, 3 do
		local j = i == 7 and 1 or i + 3
		local low, high = v[i + 1], v[j + 1]
		if low ~= high and (height >= low and height < high or height >= high and height < low) then
			local t = (height - low) / (high - low)
			local x, z = v[i] + t * (v[j] - v[i]), v[i + 2] + t * (v[j + 2] - v[i + 2])
			if sx then return sx, sz, x, z end
			sx, sz = x, z
		end
	end
end
function clear_at3(n, x, z, h, clear, dx, dz, stair_clearance2)
	local k = math.floor(x / NB) * 100000 + math.floor(z / NB)
	local bl = n.bb[k]
	if bl then
		for _, o in ipairs(bl) do
			if (x - o[1]) ^ 2 + (z - o[2]) ^ 2 < (o[3] + clear) ^ 2 then return false end
		end
	end
	local b = n.wb[k]
	if not b then return true end
	local width2 = clear * clear
	for _, w in ipairs(b) do
		if not w.nx or not dx or dx * w.nx + dz * w.nz <= 0 then
			local c2 = w.raised and stair_clearance2 or width2
			if w.slanted and w[5] < h + 0.8 and w[6] > h + 0.35 then
				for _, height in ipairs({h + 0.35, h + 0.8}) do
					local ax, az, bx, bz = wall_slice(w.slanted, height)
					if ax and seg_dist2(x, z, ax, az, bx, bz) < c2 then return false end
				end
			end
			if seg_dist2(x, z, w[1], w[2], w[3], w[4]) < c2 and wall_in_band(w, h, x, z) then return false end
		end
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
	local first = math.floor(x1 / NB) * 100000 + math.floor(z1 / NB)
	local second = math.floor(x0 / NB) * 100000 + math.floor(z0 / NB)
	local lo_x, hi_x = math.min(x0, x1), math.max(x0, x1)
	local lo_z, hi_z = math.min(z0, z1), math.max(z0, z1)
	local dx, dz = x1 - x0, z1 - z0
	for index = 1, first == second and 1 or 2 do
		local bucket = n.wb[index == 1 and first or second]
		if bucket then
			for _, w in ipairs(bucket) do
				if not w.nx or dx * w.nx + dz * w.nz <= 0 then
					if w.slanted and w[5] < h + 0.35 and w[6] > h + 0.35 then
						local ax, az, bx, bz = wall_slice(w.slanted, h + 0.35)
						if ax and seg_cross(x0, z0, x1, z1, ax, az, bx, bz) then return true end
					end
					if (w[1] >= lo_x or w[3] >= lo_x) and (w[1] <= hi_x or w[3] <= hi_x)
						and (w[2] >= lo_z or w[4] >= lo_z) and (w[2] <= hi_z or w[4] <= hi_z)
						and seg_cross(x0, z0, x1, z1, w[1], w[2], w[3], w[4])
						and wall_in_band(w, h, (x0 + x1) / 2, (z0 + z1) / 2) then return true end
				end
			end
		end
	end
	return false
end
function in_avoid(avoid, x, z, h, pad)
	if not avoid then return false end
	for _, b in ipairs(avoid) do
		local pad = b.pad or pad
		if not b.y0 or h > b.y0 - 0.5 and h < b.y1 + 0.5 then
			if b.round then
				local dx, dz = x - (b.x0 + b.x1) / 2, z - (b.z0 + b.z1) / 2
				if dx^2 + dz^2 < ((b.x1 - b.x0) / 2 + pad)^2 then return true end
			elseif box_depth(b, x, z) > -pad then return true end
		end
	end
	return false
end
STEP_RISE = 0.6
function route_actor_heading(goal, x, z)
	local target = goal.actors[goal.actor]
	local octant = math.pi / 4
	return math.floor(math.atan(target.x - x, target.z - z) / octant + 0.5) * octant
end

function route_actor_selected(goal, x, y, z, heading)
	-- Ordinary field A uses registration order, angle, the standing box,
	-- and the three-dimensional reach of each actor's interaction anchor.
	local winner, angle, ordinary_angle, reach = nil, math.pi, math.pi, 1.75
	for index, actor in ipairs(goal.actors) do
		local boxed = false
		for _, b in ipairs(actor.areas) do
			if x > b[1] and z > b[2] and x < b[3] and z < b[4] then boxed = true break end
		end
		local ax, az = actor.x - x, actor.z - z
		local dx, dz = ax + actor.dx, az + actor.dz
		local axis = 1.5
		if actor.radius >= 0 then axis, reach = actor.radius + 1, actor.radius + 1.25 end
		if boxed or actor.ordinary and math.abs(dx) <= axis and math.abs(dz) <= axis then
			local error = math.abs((math.atan(ax, az) - heading + math.pi) % (2 * math.pi) - math.pi)
			local height = actor.y + actor.dy - y
			if boxed and error <= angle then
				winner, angle = index, error
			elseif not boxed and error < angle and error < ordinary_angle and dx^2 + dz^2 + height^2 < reach^2 then
				winner, angle, ordinary_angle = index, error, error
			end
		end
	end
	return winner == goal.actor
end

local function grotto_chest_selected(trigger, x, y, z, heading)
	-- The generated field selector ranks all nearby records by bearing,
	-- then checks that the winning record is still closed.
	local winner, best = nil, 0xC91 / 4096
	for i, chest in ipairs(trigger.chests) do
		local dx, dz = chest.x - x, chest.z - z
		if dx^2 + dz^2 <= 1.5 and math.abs(chest.y - y) <= 1 then
			local angle = math.abs((math.atan(dx, dz) - heading + math.pi) % (2 * math.pi) - math.pi)
			if angle < best then winner, best = i, angle end
		end
	end
	return winner == trigger.chest and trigger.chests[winner].state == 1
end

local function interaction_goal_clear(n, trigger, x, y, z)
	if trigger.chest then
		local chest = trigger.chests[trigger.chest]
		local dx, dz = chest.x - x, chest.z - z
		local distance = dx^2 + dz^2
		if distance < 0.87^2 or distance > 0.99^2 then return false end
		if wall_between3(n, x, z, chest.x, chest.z, y) then return false end
		local octant = math.pi / 4
		local heading = math.floor(math.atan(dx, dz) / octant + 0.5) * octant
		local hero_y = y + 409 / 4096
		if not grotto_chest_selected(trigger, x, hero_y, z, heading) then return false end
		-- Let the eight-way mover settle before the live action check.
		for _, delta in ipairs({-0.10, 0.10}) do
			if not grotto_chest_selected(trigger, x + delta, hero_y, z, heading)
				or not grotto_chest_selected(trigger, x, hero_y, z + delta, heading) then return false end
		end
		return true
	end
	if not trigger.actors then return true end
	local actor = trigger.actors[trigger.actor]
	if (actor.x - x)^2 + (actor.z - z)^2 < 0.48^2 then return false end
	local hero_y = y + 409 / 4096
	local heading = route_actor_heading(trigger, x, z)
	if not route_actor_selected(trigger, x, hero_y, z, heading) then return false end
	-- Reserve a little space for the movement controller to stop and turn.
	for _, delta in ipairs({0.12, -0.12}) do
		if not route_actor_selected(trigger, x + delta, hero_y, z, heading)
			or not route_actor_selected(trigger, x, hero_y, z + delta, heading) then return false end
	end
	return true
end

function line_ok3(n, x0, z0, h0, x1, z1, clear, avoid, h1, avoid_bins, sample_interval, stair_clearance2)
	local dx, dz = x1 - x0, z1 - z0
	local d = math.sqrt(dx * dx + dz * dz)
	local steps = math.max(1, math.ceil(d / (sample_interval or 0.3)))
	local lx, lz, h = x0, z0, h0
	for i = 1, steps do
		if i % 16 == 0 then nav_checkpoint() end
		local x, z = x0 + (x1 - x0) * i / steps, z0 + (z1 - z0) * i / steps
		-- keep to the floor the route is on (not a floor above or below it)
		local want = h1 and (h0 + (h1 - h0) * i / steps) or h
		local nh = floor_near(n, x, z, want, h1 and 0.45 or STEP_RISE * 0.6)
		if nh and math.abs(nh - h) > STEP_RISE then nh = nil end
		if not nh or not clear_at3(n, x, z, nh, clear, dx, dz, stair_clearance2) or wall_between3(n, lx, lz, x, z, math.max(h, nh))
			or in_avoid(avoid_at(avoid_bins, avoid, x, z), x, z, nh, 0.5) then return false end
		lx, lz, h = x, z, nh
	end
	return true
end

local function grotto_tile_index(x, z)
	local column = math.floor(x / GROTTO_TILE_SIZE + 0.5)
	local row = math.floor(z / GROTTO_TILE_SIZE + 0.5)
	if column >= 0 and column < GROTTO_TILE_COLUMNS and row >= 0 and row < GROTTO_TILE_COLUMNS then
		return row * GROTTO_TILE_COLUMNS + column
	end
end

local function grotto_tile_distances(tiles, x, z)
	if not tiles then return end
	local goal = grotto_tile_index(x, z)
	if not goal or not tiles[goal] then return end
	local distance, queue = {[goal] = 0}, {goal}
	local function visit(id, cost)
		if tiles[id] and not distance[id] then
			distance[id], queue[#queue + 1] = cost, id
		end
	end
	local next_tile = 1
	while next_tile <= #queue do
		local id = queue[next_tile]
		local cost, column = distance[id] + 1, id % GROTTO_TILE_COLUMNS
		if column > 0 then visit(id - 1, cost) end
		if column < GROTTO_TILE_COLUMNS - 1 then visit(id + 1, cost) end
		visit(id - GROTTO_TILE_COLUMNS, cost)
		visit(id + GROTTO_TILE_COLUMNS, cost)
		next_tile = next_tile + 1
	end
	return distance
end

function find_path3(n, sx, sy, sz, gx, gz, gy, clear, budget, avoid, exact_height, search)
	local C = search and search.cell or NCELL
	local trigger = search and search.trigger
	local stair_clearance2 = search and search.stair_clearance2
	local precise_clearance = n.variant or trigger and trigger.precise_clearance
	local step_clearance = precise_clearance and clear or clear * 0.8
	local sample_interval = precise_clearance and 0.12 or nil
	local trigger_inset = 0.32
	local narrow_stair
	if trigger then
		local width, depth = trigger.x1 - trigger.x0, trigger.z1 - trigger.z0
		narrow_stair = n.directed_walls and math.min(width, depth) <= NARROW_STAIR_WIDTH
		if width <= 2 and depth <= 2 then
			local fraction = narrow_stair and 0.45 or 0.125
			trigger_inset = math.min(trigger_inset, width * fraction, depth * fraction)
		end
	end
	local terminal_points, chest_corner, center_x, center_z
	if trigger and trigger.chest and n.grotto_tiles then
		center_x = math.floor(gx / GROTTO_TILE_SIZE + 0.5) * GROTTO_TILE_SIZE
		center_z = math.floor(gz / GROTTO_TILE_SIZE + 0.5) * GROTTO_TILE_SIZE
		chest_corner = math.abs(gx - center_x) > GROTTO_TILE_SIZE / 4
			and math.abs(gz - center_z) > GROTTO_TILE_SIZE / 4
	end
	if trigger and precise_clearance and (trigger.subgrid or narrow_stair) then
		-- An action box can leave a standing lane between grid columns.
		-- Sample the local box once and connect on foot from the graph.
		terminal_points = {}
		local width, depth = trigger.x1 - trigger.x0, trigger.z1 - trigger.z0
		local function add_lane(x, z, stop)
			local h = floor_near(n, x, z, stop[3], 0.25)
			if h and line_ok3(n, x, z, h, stop[1], stop[2], clear, avoid, stop[3], nil, sample_interval) then
				terminal_points[#terminal_points + 1] = {x, z, h, stop}
			end
		end
		local function add_point(x, z)
			if narrow_stair and box_depth(trigger, x, z) < trigger_inset then return end
			for _, h in ipairs(floor_heights(n, x, z)) do
				if h >= trigger.y0 and h <= trigger.y1 and clear_at3(n, x, z, h, clear)
					and interaction_goal_clear(n, trigger, x, h, z) then
					local stop = {x, z, h}
					if chest_corner then
						-- Align inside the chest's tile before walking along a corner wall.
						if (center_x - x) * (x - gx) > 0 then add_lane(center_x, z, stop) end
						if (center_z - z) * (z - gz) > 0 then add_lane(x, center_z, stop) end
					end
					terminal_points[#terminal_points + 1] = stop
				end
			end
		end
		if trigger.chest then
			-- Test every side with room to settle and turn within native reach.
			for _, direction in ipairs(NEIGH) do
				nav_checkpoint()
				for _, radius in ipairs({0.97, 0.88, 0.99}) do
					add_point(gx + direction[1] * radius / direction[3], gz + direction[2] * radius / direction[3])
				end
			end
		else
			local samples = {0, -0.25, 0.25, -0.375, 0.375, -0.488, 0.488}
			for _, u in ipairs(samples) do
				nav_checkpoint()
				for _, v in ipairs(samples) do
					add_point(warp_coordinates(trigger, gx + u * width, gz + v * depth))
				end
			end
		end
	end
	local max_rise = STEP_RISE * C / NCELL
	local avoid_bins = index_avoid(avoid)
	local function accepts_trigger(x, z, h)
		return math.abs(x - gx) <= search.trigger_radius and math.abs(z - gz) <= search.trigger_radius
			and h >= trigger.y0 and h <= trigger.y1 and box_depth(trigger, x, z) >= trigger_inset
			and clear_at3(n, x, z, h, clear) and floor_near(n, x, z, h, 0.01)
			and interaction_goal_clear(n, trigger, x, h, z)
			and not in_avoid(avoid_at(avoid_bins, avoid, x, z), x, z, h, 0.6)
	end
	if search and search.verify_terminal and not terminal_points then
		-- The coarse grid can miss a compact stair volume entirely. Check the
		-- same arrival condition first and let the full fine search handle it.
		local radius = search.trigger_radius
		local can_finish
		for i = math.ceil((gx - radius) / C), math.floor((gx + radius) / C) do
			for j = math.ceil((gz - radius) / C), math.floor((gz + radius) / C) do
				local x, z = i * C, j * C
				for _, h in ipairs(floor_heights(n, x, z)) do
					if not trigger.chest and accepts_trigger(x, z, h) then can_finish = true break end
				end
				if can_finish then break end
			end
			if can_finish then break end
		end
		if not can_finish then return {}, math.huge end
	end
	local si, sj = math.floor(sx / C + 0.5), math.floor(sz / C + 0.5)
	local gi, gj = math.floor(gx / C + 0.5), math.floor(gz / C + 0.5)
	local sh = floor_near(n, sx, sz, sy, 1.5) or sy
	local terminal_margin = chest_corner and 6 or 1.2
	if terminal_points and (sx - gx)^2 + (sz - gz)^2 < (search.trigger_radius + terminal_margin + 1.8)^2 then
		for _, point in ipairs(terminal_points) do
			local x, z, h = point[1], point[2], point[3]
			if math.abs(h - sh) <= 0.6 and not in_avoid(avoid_at(avoid_bins, avoid, x, z), x, z, h, 0.6)
				and line_ok3(n, sx, sz, sh, x, z, step_clearance, avoid, h, avoid_bins, sample_interval) then
				return {point, point[4]}, 0
			end
		end
	end
	local function key(i, j, h) return ((i + 20000) * 40000 + (j + 20000)) * 64 + (math.floor(h * 2 + 0.5) % 64) end
	local function hd(i, j, h)
		local a, b = math.abs(i - gi), math.abs(j - gj)
		local v = math.max(a, b) + 0.4142 * math.min(a, b)
		if gy then v = v + math.max(0, math.abs(h - gy) - (exact_height and 0.55 or 1.2)) * (exact_height and 4 or 2) end
		return v
	end
	-- The generated tile topology provides a direction through irregular
	-- corridors. Geometry still decides whether each individual step works.
	local tile_distances = grotto_tile_distances(n.grotto_tiles, gx, gz)
	local priority_distance = hd
	if tile_distances then
		local tile_to_grid = GROTTO_TILE_SIZE / C
		priority_distance = function(i, j, h)
			local tile_steps = tile_distances[grotto_tile_index(i * C, j * C)] or 0
			return math.max(hd(i, j, h), tile_steps * tile_to_grid)
		end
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
	local g, came, expanded = {}, {}, {}
	-- Nearby clearance and door retries share the same static floor samples.
	local fh_memo, clear_memo = search and search.floors or {}, {}
	local weight = search and (search.cell and 3.5 or 1.9) or 1
	local check_steps = n.directed_walls or search and search.check_steps
	local snapped_height = precise_clearance and floor_near(n, si * C, sj * C, sh, 0.45)
	local start_height = snapped_height or sh
	local s0 = { si, sj, start_height, key(si, sj, start_height), 0 }
	if not precise_clearance or (snapped_height and line_ok3(n, sx, sz, sh, si * C, sj * C,
		step_clearance, avoid, start_height, avoid_bins, sample_interval, stair_clearance2)) then
		g[s0[4]] = 0
		push(weight * priority_distance(si, sj, start_height), s0)
	end
	-- (just stepped off a ladder onto the lip of a ledge, the cell you are in can be hemmed in by
	-- the edge: start from the spots round you too, a step away)
	local no_floor = not floor_near(n, sx, sz, sy, 1.5)
	if not no_floor and sy then
		for _, L in ipairs(ladder_list()) do
			if (L.x - sx) ^ 2 + (L.z - sz) ^ 2 < 2.25 and (math.abs(L.top - sy) < 0.6 or math.abs(L.bot - sy) < 0.6) then no_floor = true end
		end
	end
	for di = -2, 2 do for dj = -2, 2 do
		nav_checkpoint()
		if di ~= 0 or dj ~= 0 then
			local x, z = (si + di) * C, (sj + dj) * C
			for _, h in ipairs(floor_heights(n, x, z)) do
				-- (at the very top of a ladder, or with no floor under you at all: the ledge's own
				-- edge counts as a wall between you and it, so do not look for walls)
				-- (and only spots you can get to in a straight line: not one past a person beside you)
				if math.abs(h - sh) < 0.7 and clear_at3(n, x, z, h, clear) and (no_floor or not wall_between3(n, sx, sz, x, z, math.max(h, sh)))
					and not in_avoid(avoid, x, z, h, 0.6)
					and (no_floor and not precise_clearance or line_ok3(n, sx, sz, sh, x, z,
						precise_clearance and clear or 0.2, avoid, h, avoid_bins, sample_interval, stair_clearance2)) then
					local k = key(si + di, sj + dj, h)
					local gc = math.sqrt(di * di + dj * dj)
					if gc < (g[k] or 1e18) then
						g[k] = gc
						push(gc + weight * priority_distance(si + di, sj + dj, h), { si + di, sj + dj, h, k, gc })
					end
				end
			end
		end
	end end
	local goal_open
	if search and not exact_height then
		local h = floor_near(n, gi * C, gj * C, gy or sy, 1.2)
		goal_open = h and clear_at3(n, gi * C, gj * C, h, clear)
			and not in_avoid(avoid, gi * C, gj * C, h, 0.6)
	end
	local best, bestn = hd(si, sj, sh), s0
	local count, reached_trigger, terminal_stop = 0, false, nil
	while hn > 0 do
		local e = pop()
		local i, j, h, k = e[1], e[2], e[3], e[4]
		local gc = e[5]
		if gc == g[k] and (not expanded[k] or gc < expanded[k]) then
			expanded[k] = gc
			local dd = hd(i, j, h)
			if dd < best then best, bestn = dd, e end
			if trigger then
				local x, z = i * C, j * C
				if accepts_trigger(x, z, h) then
					best, bestn = 0, e
					reached_trigger = true
					break
				end
				if terminal_points and (x - gx)^2 + (z - gz)^2 <= (search.trigger_radius + terminal_margin)^2 then
					for _, point in ipairs(terminal_points) do
						local tx, tz, ty = point[1], point[2], point[3]
						if (tx - x)^2 + (tz - z)^2 < 1.2^2 and math.abs(ty - h) <= 0.6
							and not in_avoid(avoid_at(avoid_bins, avoid, tx, tz), tx, tz, ty, 0.6)
							and line_ok3(n, x, z, h, tx, tz, step_clearance, avoid, ty, avoid_bins, sample_interval) then
							best, bestn = 0, {tx / C, tz / C, ty, false}
							came[false], reached_trigger, terminal_stop = e, true, point[4]
							break
						end
					end
					if reached_trigger then break end
				end
			elseif exact_height then
				if (i * C - gx)^2 + (j * C - gz)^2 < 1.2^2 and math.abs(h - gy) <= 0.55
					and line_ok3(n, i * C, j * C, h, gx, gz, step_clearance, avoid, gy, avoid_bins, sample_interval, stair_clearance2) then
					best, bestn = 0, { gx / C, gz / C, gy, false }
					came[false] = e
					break
				end
			else
				local close = search and not goal_open and (i * C - gx)^2 + (j * C - gz)^2 <= 1.5^2
					and (not gy or math.abs(h - gy) <= 1.2)
				if dd < 1 or close then break end
			end
			count = count + 1
			if budget and count >= budget then break end
			if count % 8 == 0 then nav_checkpoint() end
			for _, d in ipairs(NEIGH) do
				local ni, nj = i + d[1], j + d[2]
				local x, z = ni * C, nj * C
				-- every floor within a step's reach is a way on (a ramp over a floor: both)
				local ck = (ni + 20000) * 40000 + (nj + 20000)
				local fhs = fh_memo[ck]
				if not fhs then fhs = floor_heights(n, x, z) fh_memo[ck] = fhs end
				for _, nh in ipairs(fhs) do
					if math.abs(nh - h) <= max_rise * d[3] then
						local nk, ng = ck * 64 + (math.floor(nh * 2 + 0.5) % 64), gc + d[3]
						if ng < (g[nk] or 1e18) then
							local ok_here = clear_memo[nk]
							if ok_here == nil then
								ok_here = not in_avoid(avoid_at(avoid_bins, avoid, x, z), x, z, nh, 0.6)
									and (n.directed_walls or clear_at3(n, x, z, nh, clear))
								clear_memo[nk] = ok_here
							end
							if ok_here and not wall_between3(n, i * C, j * C, x, z, math.max(h, nh))
								and (not check_steps or line_ok3(n, i * C, j * C, h, x, z,
									step_clearance, avoid, nh, avoid_bins, sample_interval, stair_clearance2))
								and (C <= 1 or math.abs(h - nh) <= 0.45
									or line_ok3(n, i * C, j * C, h, x, z, clear * 0.8, avoid, nh, avoid_bins)) then
								g[nk], came[nk] = ng, e
								push(ng + weight * priority_distance(ni, nj, nh), { ni, nj, nh, nk, ng })
							end
						end
					end
				end
			end
		end
	end
	local pts = {}
	local e = bestn
	while e do
		pts[#pts + 1] = { e[1] * C, e[2] * C, e[3] }
		if #pts % 32 == 0 then nav_checkpoint() end
		e = came[e[4]]
	end
	reverse_points(pts)
	local out = {}
	local a = 1
	while a < #pts do
		nav_checkpoint()
		local b = furthest_smoothing_point(a, math.min(#pts, a + 40), function(probe)
			return line_ok3(n, pts[a][1], pts[a][2], pts[a][3], pts[probe][1], pts[probe][2],
				step_clearance, avoid, pts[probe][3], avoid_bins, sample_interval, stair_clearance2)
		end)
		out[#out + 1] = pts[b]
		a = b
	end
	-- The route starts from the middle of a square near you, not where you stand: when the
	-- straight line from you to its first turn is blocked (you are tucked in beside the end of
	-- a ramp's wall, Bloomingdale's steps up to Marion's gate), go to that square first.
	if out[1] and #pts >= 2 and sh then
		local first = pts[1]
		local fx, fz = out[1][1], out[1][2]
		local start_clearance = precise_clearance and clear or math.min(clear, 0.3) * 0.8
		-- Keep the checked departure from the player's actual position to
		-- the generated grid, even when a straight shortcut looks walkable.
		local keep_departure = n.directed_walls and (first[1] - sx)^2 + (first[2] - sz)^2 > 0.04
		if keep_departure or not line_ok3(n, sx, sz, sh, fx, fz, start_clearance, avoid, out[1][3], avoid_bins, sample_interval, stair_clearance2) then
			if not precise_clearance and (first[1] - sx) ^ 2 + (first[2] - sz) ^ 2 < 0.04 and pts[2] ~= out[1] then
				first = pts[2]
			end
			if first ~= out[1] then table.insert(out, 1, first) end
		end
	end
	local rem = best * C
	if exact_height and not trigger and math.abs(bestn[3] - gy) > 0.55 then rem = math.max(rem, 2) end
	if trigger and not reached_trigger then rem = math.max(rem, 2) end
	if trigger and rem == 0 and not out[1] then
		out[1] = {bestn[1] * C, bestn[2] * C, bestn[3]}
	end
	if terminal_stop then out[#out + 1] = terminal_stop end
	return out, rem
end
function plan_path(n, sx, sy, sz, gx, gz, gy, clear, floors, avoid, exact_height, search)
	if not floors or not sy or n.nfloors == 0 then return {}, math.huge end
	return find_path3(n, sx, sy, sz, gx, gz, gy, clear, nil, avoid, exact_height, search)
end

-- A marked object may have collision around its own origin. Stand on its
-- floor within its interaction area, then let the game handle the action.
function marked_object_approach(n, x, y, z, bounds, px, pz, avoid)
	local x0, z0, x1, z1 = table.unpack(bounds)
	local inset_x, inset_z = math.min(0.18, (x1 - x0) / 4), math.min(0.18, (z1 - z0) / 4)
	local inside = x >= x0 and x <= x1 and z >= z0 and z <= z1
	local best
	local function sample(tx, tz)
		if tx < x0 + inset_x or tx > x1 - inset_x or tz < z0 + inset_z or tz > z1 - inset_z then return end
		local d = math.sqrt((tx - x)^2 + (tz - z)^2)
		if inside and d < 0.55 then return end
		local h = floor_near(n, tx, tz, y, 0.65)
		if not h or not clear_at3(n, tx, tz, h, 0.3) or in_avoid(avoid, tx, tz, h, 0.25) then return end
		local distance = math.sqrt((tx - px)^2 + (tz - pz)^2)
		local score = math.abs(d - 1.05) + 0.25 * distance
		if distance < 8 and line_ok3(n, px, pz, y, tx, tz, 0.24, avoid, h) then score = score - 3 end
		if not best or score < best.score then best = {x = tx, z = tz, y = h, score = score} end
	end
	if not inside then sample(math.max(x0 + inset_x, math.min(x, x1 - inset_x)),
		math.max(z0 + inset_z, math.min(z, z1 - inset_z))) end
	for i = 0, 15 do
		nav_checkpoint()
		local angle = i * math.pi / 8
		for _, r in ipairs({0.75, 1, 1.2, 1.4, 1.6, 1.8, 2}) do
			sample(x + r * math.cos(angle), z + r * math.sin(angle))
		end
	end
	if not best and not inside then
		for i = 0, 4 do for j = 0, 4 do
			sample(x0 + inset_x + (x1 - x0 - 2 * inset_x) * i / 4,
				z0 + inset_z + (z1 - z0 - 2 * inset_z) * j / 4)
		end end
	end
	return best
end

-- A measured approach is usable only if its remaining segments and the
-- player's join pass the current floor, wall and live warp checks.
do
local function checked_approach(n, sx, sy, sz, points, avoid, clear)
	local best, shortest, onward = nil, nil, 0
	for i = #points, 1, -1 do
		local a, b = points[i], points[i + 1]
		nav_checkpoint()
		if b then
			if not line_ok3(n, a[1], a[2], a[3], b[1], b[2], clear, avoid, b[3]) then break end
			onward = onward + math.sqrt((b[1] - a[1])^2 + (b[2] - a[2])^2)
		end
		local d = math.sqrt((a[1] - sx)^2 + (a[2] - sz)^2)
		if d < 20 and (not shortest or d + onward < shortest)
			and math.abs(a[3] - sy) < d * 2 + 0.45
			and line_ok3(n, sx, sz, sy, a[1], a[2], clear, avoid, a[3]) then
			shortest, best = d + onward, i
		end
	end
	if best then return {table.unpack(points, best)}, shortest end
end
function great_hall_path(n, sx, sy, sz, gx, gz, gy, avoid)
	if n.name ~= "X01A0500" or not sy or not gy or math.abs(gx) >= 0.4
		or math.abs(gy - 2.15) >= 0.4 or math.abs(gz - 12) >= 0.5 then return nil end
	local best, shortest
	for _, side in ipairs({ -1, 1 }) do
		local path, distance = checked_approach(n, sx, sy, sz, {
			{4.5 * side, 9.5, 0.15}, {5.5 * side, 20.5, 0.15}, {5 * side, 21, 0.15},
			{1 * side, 21, 2.15}, {0.5 * side, 20, 2.15}, {0.5 * side, 13, 2.15}, {gx, gz, gy}
		}, avoid, 0.3)
		if path and (not shortest or distance < shortest) then best, shortest = path, distance end
	end
	return best
end
function tree_climb_path(n, sx, sy, sz, gx, gz, gy, avoid)
	if not sy or not gy then return nil end
	-- The exterior terraces double back over lower walkable surfaces.
	-- Coordinates here are from the US scene's collision bake.
	if n.name == "X01A0100" and gx == -8 and gz == 16 and math.abs(gy - 13.88) < 0.25 then
		return checked_approach(n, sx, sy, sz, {
			{-9.5,31,4.15}, {-10.5,30,4.15}, {-8,28.5,5.075}, {-2.5,28.5,8.15},
			{-2,27.5,8.15}, {-12.5,21.5,8.15}, {-12,20.5,8.15}, {-9.5,20,8.9343},
			{-5,22.5,11.15}, {1,19.5,11.15}, {1,18.5,11.15}, {-1.5,16.5,11.7669}, {gx,gz,gy}
		}, avoid, 0.35)
	end
	if n.name == "X01A0300" and math.abs(gx) < 0.1 and math.abs(gz - 11.3) < 0.1
		and math.abs(gy - 10.15) < 0.25 then
		return checked_approach(n, sx, sy, sz, {
			{-12.5,11,4.5601}, {-15.5,5.5,7.15}, {-16.5,0.5,7.2044}, {-15,0,7.2079},
			{-12.5,5.5,10.15}, {-2.5,12,10.15}, {0,11.5,10.15}, {gx,gz,gy}
		}, avoid, 0.35)
	end
end
end
local function coarse_route(nv, sx, sy, sz, gx, gz, gy, avoid, cell)
	local coarse, left = find_path3(nv, sx, sy, sz, gx, gz, gy, 0.45, 2800, avoid, nil, { floors = {}, cell = cell })
	if left > 3 or #coarse == 0 then return end
	local last = coarse[#coarse]
	-- A coarse cell can straddle the goal. Finish the offset at full resolution.
	if (last[1] - gx)^2 + (last[2] - gz)^2 > 1.5^2 then
		local tail
		tail, left = find_path3(nv, last[1], last[3], last[2], gx, gz, gy, 0.3, 160, avoid, nil, { floors = {} })
		for _, point in ipairs(tail) do coarse[#coarse + 1] = point end
	end
	if left > 1.5 then return end
	last = coarse[#coarse]
	local floor = floor_near(nv, gx, gz, gy or last[3], 0.55)
	if floor and line_ok3(nv, last[1], last[2], last[3], gx, gz, 0.24, avoid, floor) then
		if last[1] ~= gx or last[2] ~= gz then coarse[#coarse + 1] = { gx, gz, floor } end
		left = 0
	elseif cell > 1 then
		return
	end
	local previous = { sx, sz, sy }
	for _, point in ipairs(coarse) do
		if not line_ok3(nv, previous[1], previous[2], previous[3], point[1], point[2], 0.24, avoid, point[3]) then return end
		previous = point
	end
	return coarse, left
end
local function grotto_stair_path(n, sx, sy, sz, cx, cz, trigger, avoid)
	local stair = n.grotto_stair
	if not stair or not stair[3] or cx ~= stair[1] or cz ~= stair[2] then return end
	-- Join the narrow ramp's centreline from level ground before climbing.
	local h = floor_near(n, cx, cz, (trigger.y0 + trigger.y1) / 2, 1)
	if not h or h < trigger.y0 or h > trigger.y1 or not clear_at3(n, cx, cz, h, 0.24) then return end
	local x, z = cx + stair[3] * 1.8, cz + stair[4] * 1.8
	local y = floor_near(n, x, z, trigger.y0, 0.5)
	if not y or not clear_at3(n, x, z, y, 0.48)
		or not line_ok3(n, x, z, y, cx, cz, 0.24, avoid, nil, nil, 0.12) then return end
	-- The eight-way follower needs turning room beside the raised stair.
	-- Its separate collision component supplies the faces that need that room.
	local search = {floors = {}, stair_clearance2 = 0.48^2}
	local path, remaining = find_path3(n, sx, sy, sz, x, z, y, 0.3, nil, avoid, true, search)
	if remaining == 0 then
		if #path == 0 then path[1] = {x, z, y} end
		path[#path + 1] = {cx, cz, h}
		return path
	end
end

local function generated_chest_departure(n, x, y, z, avoid)
	for index, box in ipairs(avoid) do
		if box.round and y >= box.y0 - 0.5 and y <= box.y1 + 0.5 then
			local dx, dz = x - (box.x0 + box.x1) / 2, z - (box.z0 + box.z1) / 2
			local distance = dx^2 + dz^2
			if distance > 0 and distance < 1.24^2 then
				local best, away = nil, 0
				for _, d in ipairs(NEIGH) do
					local direction = (dx * d[1] + dz * d[2]) / d[3]
					if direction > away then
						local ax, az = x + d[1] / d[3], z + d[2] / d[3]
						local ay = floor_near(n, ax, az, y, 0.25)
						if ay and line_ok3(n, x, z, y, ax, az, 0.24, avoid, ay, nil, 0.12) then
							best, away = {ax, az, ay}, direction
						end
					end
				end
				return best, index
			end
		end
	end
end

function navigation_path(nv, sx, sy, sz, gx, gz, gy, avoid, exact_height, interaction, trigger, departed)
	if nv.nfloors == 0 or not sy then return {}, math.huge end
	if nv.grotto_tiles and not departed and (gx - sx)^2 + (gz - sz)^2 > 3^2 then
		-- Move away from a chest before turning. A diagonal shortcut can
		-- catch the player's body on the chest just opened.
		local leave, index = generated_chest_departure(nv, sx, sy, sz, avoid)
		if leave then
			local previous = avoid[index]
			local x, z = (previous.x0 + previous.x1) / 2, (previous.z0 + previous.z1) / 2
			local exclusions = {table.unpack(avoid)}
			-- Once clear of the chest, keep the returning turn clear of both bodies.
			exclusions[index] = {x0 = x - 1.18, x1 = x + 1.18, z0 = z - 1.18, z1 = z + 1.18,
				y0 = previous.y0, y1 = previous.y1, round = true, pad = 0}
			local path, remaining, through = navigation_path(nv, leave[1], leave[3], leave[2], gx, gz, gy,
				exclusions, exact_height, interaction, trigger, true)
			if remaining == 0 and not through then
				table.insert(path, 1, leave)
				return path, remaining
			end
		end
	end
	if trigger then
		-- A wide region exit can cover disconnected terrain or stacked
		-- floors. Search for a reachable point inside the same native volume.
		local wx, wz = trigger.x1 - trigger.x0, trigger.z1 - trigger.z0
		local radius = math.sqrt(wx * wx + wz * wz) / 2
		local cx, cz = (trigger.x0 + trigger.x1) / 2, (trigger.z0 + trigger.z1) / 2
		local search = {floors = {}, check_steps = true, trigger = trigger, trigger_radius = radius}
		-- A narrow grotto stair requires close spacing to climb its raised
		-- surface. Start with that spacing so the coarse search cannot sweep
		-- the floor before finding that none of its routes reach the stair.
		if trigger.chest then
			-- One floor search can finish on any reachable side of the selected chest.
			return find_path3(nv, sx, sy, sz, cx, cz, nil, 0.24, nil, avoid, true, search)
		end
		local narrow_stair = nv.directed_walls and math.min(wx, wz) <= NARROW_STAIR_WIDTH
		if narrow_stair then
			local route = grotto_stair_path(nv, sx, sy, sz, cx, cz, trigger, avoid)
			if route then return route, 0 end
		end
		if not narrow_stair and (cx - sx)^2 + (cz - sz)^2 > 30^2 then
			search.cell = 1
			search.verify_terminal = radius <= 2.5 and nv.name and nv.name:match("^Z0[1-5]A0000$")
			local path, rem = find_path3(nv, sx, sy, sz, cx, cz, nil, 0.3, nil, avoid, true, search)
			if rem == 0 then return path, rem end
			search.verify_terminal, search.cell, search.floors = nil, nil, {}
		end
		return find_path3(nv, sx, sy, sz, cx, cz, nil, 0.24, nil, avoid, true, search)
	end
	-- Keep the ordinary nearby walk's instant response when the exact approach
	-- is on the same clear stretch of floor. Both callers get this same path.
	if (gx - sx)^2 + (gz - sz)^2 < 25^2 then
		-- Exact approaches must finish on the target's supported floor.
		-- The floor closest to the player can be underneath the target.
		local h = floor_near(nv, gx, gz, exact_height and gy or sy, exact_height and 0.12 or 0.55)
		if h and (not gy or math.abs(h - gy) <= 1.2)
			and line_ok3(nv, sx, sz, sy, gx, gz, 0.45, avoid, h) then
			return { { gx, gz, h } }, 0
		end
	end
	local steps = exact_height and (great_hall_path(nv, sx, sy, sz, gx, gz, gy, avoid)
		or tree_climb_path(nv, sx, sy, sz, gx, gz, gy, avoid))
	if steps then return steps, 0 end
	local distance2 = (gx - sx)^2 + (gz - sz)^2
	if sy and nv.nfloors > 0 and not exact_height and distance2 > 30^2 then
		local target_height = floor_near(nv, gx, gz, gy or sy, 1.2)
		if target_height and line_ok3(nv, sx, sz, sy, gx, gz, 0.45, avoid, target_height) then
			return {{gx, gz, target_height}}, 0
		end
		local coarse, left = coarse_route(nv, sx, sy, sz, gx, gz, gy, avoid, 1)
		-- The wider grid helps long regional crossings that are expensive
		-- at half-step resolution. The complete search remains the fallback.
		if not coarse and distance2 > 120^2 then
			coarse, left = coarse_route(nv, sx, sy, sz, gx, gz, gy, avoid, 2)
		end
		if coarse then return coarse, left end
	end
	-- Exact interactions require a complete continuous floor route. Adjacent
	-- grid cells alone can miss a lip, a corner or a narrow interruption.
	-- The Hexagon also has stacked stair landings with adjacent grid nodes
	-- whose connecting segment crosses the edge of the upper floor.
	local hexagon = nv.name and nv.name:match("^D01A0[0-5]00$")
	local search = { floors = {}, check_steps = interaction or hexagon or nv.variant }
	local p, rem = plan_path(nv, sx, sy, sz, gx, gz, gy, 0.45, true, avoid, exact_height, search)
	for _, cl in ipairs({ 0.3, nv.variant and 0.24 or 0.2 }) do
		if rem > (exact_height and 1.0 or 1.5) then
			local p2, rem2 = plan_path(nv, sx, sy, sz, gx, gz, gy, cl, true, avoid, exact_height, search)
			if rem2 < rem - 0.4 then p, rem = p2, rem2 end
		end
	end
	local through
	if not interaction and rem > (exact_height and 1.0 or 1.5) then
		p, rem, through = plan_past_doors(nv, sx, sy, sz, gx, gz, gy, avoid, p, rem, exact_height, search)
	end
	if exact_height then
		local last = p[#p] or { sx, sz, sy }
		if last[3] and math.abs(last[3] - gy) <= 0.6 and (last[1] - gx)^2 + (last[2] - gz)^2 < 1.5^2
			and line_ok3(nv, last[1], last[2], last[3], gx, gz, 0.2, avoid, gy) then
			if last[1] ~= gx or last[2] ~= gz then p[#p + 1] = { gx, gz, gy } end
			rem = 0
		else
			rem = math.max(rem, 2)
		end
	end
	return p, rem, through
end

function set_route_trigger_endpoint(target, path, remaining)
	local last = target.route_trigger and remaining == 0 and path[#path]
	if last then
		target.x, target.z, target.gy, target.approach_height = last[1], last[2], last[3], last[3]
	end
end

function plan_past_doors(nv, sx, sy, sz, gx, gz, gy, avoid, p, rem, exact_height, search)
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
	local p2, rem2 = plan_path(nv, sx, sy, sz, gx, gz, gy, 0.3, true, av2, exact_height, search)
	if rem2 < rem - 0.4 then p, rem = p2, rem2 end
	if rem <= 1.0 then return p, rem end
	local av3 = {}
	for _, a in ipairs(avoid) do if not a.tdoor then av3[#av3 + 1] = a end end
	p2, rem2 = plan_path(nv, sx, sy, sz, gx, gz, gy, 0.3, true, av3, exact_height, search)
	if rem2 < rem - 0.4 then
		-- (and the route goes in at a door: the way is through that building, Bloomingdale's
		-- workshop from its yard; say which door, for the walk to go on through it)
		local prev = { sx, sz }
		local through
		for _, q in ipairs(p2 or {}) do
			nav_checkpoint()
			for _, a in ipairs(avoid) do
				if a.tdoor and not through then
					local cx, cz = (a.x0 + a.x1) / 2, (a.z0 + a.z1) / 2
					local vx, vz = q[1] - prev[1], q[2] - prev[2]
					local L2 = vx * vx + vz * vz
					local t = L2 > 0 and math.max(0, math.min(1, ((cx - prev[1]) * vx + (cz - prev[2]) * vz) / L2)) or 0
					local qx, qz = prev[1] + t * vx, prev[2] + t * vz
					if (qx - cx) ^ 2 + (qz - cz) ^ 2 < 0.5 then through = { x = cx, z = cz, id = a.door_id, label = a.door_label } end
				end
			end
			prev = q
		end
		return p2, rem2, through
	end
	return p, rem
end
