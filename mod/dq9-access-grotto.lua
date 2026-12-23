-- Route geometry for the generated floor the game has already loaded. A floor
-- has 16 columns of tile storage regardless of its usable width and height.
local grotto = { tile_size = 8 }
local passable = { [0] = true, [2] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true }

function grotto.is_generated(id)
	return id >= 40001 and id <= 40096
end

function grotto.is_boss_room(id)
	return id >= 41101 and id <= 41505
end

function grotto.entrance_volume(mark)
	-- The field action checks a box around the active map mark. Leave a
	-- vertical margin for the hero's standing offset from collision ground.
	local radius, height = (0x2666 - 1) / 4096, 0.875
	return {x0 = mark.x - radius, x1 = mark.x + radius, z0 = mark.z - radius, z1 = mark.z + radius,
		y0 = mark.y - height, y1 = mark.y + height, precise_clearance = true, subgrid = true}
end

function grotto.tile(data, width, height, x, z)
	if x < 0 or x >= width or z < 0 or z >= height then return nil end
	return data:byte(1 + x + 16 * z)
end

local function tile_coordinate(value)
	return math.floor(value / grotto.tile_size + 0.5)
end

function grotto.standing_on_floor(data, width, height, x, z)
	return passable[grotto.tile(data, width, height, tile_coordinate(x), tile_coordinate(z))] == true
end

function grotto.stairs(data, width, height, coordinates)
	-- The generator can leave several type-four tiles. The stair publisher
	-- uses the two coordinate pairs stored separately in FloorMap.
	local ux, uz = coordinates & 255, coordinates >> 8 & 255
	local dx, dz = coordinates >> 16 & 255, coordinates >> 24 & 255
	if grotto.tile(data, width, height, ux, uz) ~= 4 or grotto.tile(data, width, height, dx, dz) ~= 5 then return nil end
	return { ux = ux, uz = uz, dx = dx, dz = dz }
end

function grotto.build(name, data, width, height, y, bucket_add)
	if #data ~= 256 or width < 8 or width > 16 or height < 8 or height > 16 then return nil end
	local nav = { name = name, generated = true, walls = {}, wb = {}, fb = {}, bb = {}, nfloors = 0 }
	local function wall(x0, z0, x1, z1)
		local edge = { x0, z0, x1, z1, -math.huge, math.huge }
		nav.walls[#nav.walls + 1] = edge
		bucket_add(nav.wb, x0 - 0.8, z0 - 0.8, x1 + 0.8, z1 + 0.8, edge)
	end
	local size = grotto.tile_size
	local half = size / 2
	local up, down = false, false
	for z = 0, height - 1 do
		if coroutine.isyieldable() then coroutine.yield() end
		for x = 0, width - 1 do
			local tile = grotto.tile(data, width, height, x, z)
			if tile > 8 then return nil end
			if passable[tile] then
				local cx, cz = x * size, z * size
				local x0, z0, x1, z1 = cx - half, cz - half, cx + half, cz + half
				local upper = { x0, z0, x1, z0, x0, z1, y, y, y }
				local lower = { x1, z0, x1, z1, x0, z1, y, y, y }
				bucket_add(nav.fb, x0, z0, x1, z1, upper)
				bucket_add(nav.fb, x0, z0, x1, z1, lower)
				nav.nfloors = nav.nfloors + 2
				if not passable[grotto.tile(data, width, height, x - 1, z)] then wall(x0, z0, x0, z1) end
				if not passable[grotto.tile(data, width, height, x + 1, z)] then wall(x1, z0, x1, z1) end
				if not passable[grotto.tile(data, width, height, x, z - 1)] then wall(x0, z0, x1, z0) end
				if not passable[grotto.tile(data, width, height, x, z + 1)] then wall(x0, z1, x1, z1) end
				up, down = up or tile == 4, down or tile == 5
			end
		end
	end
	return up and down and nav or nil
end

function grotto.stair_label(stairs, x, z)
	local column, row = tile_coordinate(x), tile_coordinate(z)
	if column == stairs.ux and row == stairs.uz then return "Stairs up" end
	if column == stairs.dx and row == stairs.dz then return "Stairs down" end
end

function grotto.read_catalog(data)
	if not data or #data > 256 * 1024 or data:sub(1, 5) ~= "DQ9G\2" then return nil end
	local themes, at = {}, 6
	local function part()
		if at + 3 > #data then return end
		local shift, count, first = string.unpack("<I2I2", data, at)
		local next_part = first + count * 24
		if shift > 12 or count < 1 or count > 512 or next_part > #data + 1 then return end
		local header = string.pack("<I2I2", shift | 0x8000, count)
		local triangles = data:sub(first, next_part - 1)
		at = next_part
		return header, triangles
	end
	for theme = 1, 5 do
		if data:byte(at) ~= theme or data:byte(at + 1) ~= 46 then return nil end
		at = at + 2
		local tiles = {}
		for _ = 1, 46 do
			local mask = data:byte(at)
			if not mask or tiles[mask] then return nil end
			at = at + 1
			local header, triangles = part()
			if not header then return nil end
			tiles[mask] = { header = header, triangles = triangles }
		end
		local stairs = {}
		for quarter = 0, 3 do
			local header, triangles = part()
			if not header then return nil end
			stairs[quarter] = { header = header, triangles = triangles }
		end
		local header, triangles = part()
		if not header then return nil end
		themes[theme] = { tiles = tiles, stairs = stairs, boss = header .. string.rep("\0", 12) .. triangles }
	end
	return at == #data + 1 and themes or nil
end

function grotto.floor_bake(tiles, neighbours, width, height, mesh, stair_pose)
	if #tiles ~= 256 or #neighbours ~= 256 or width < 8 or width > 16 or height < 8 or height > 16 then return nil end
	local units, parts = grotto.tile_size * 4096, {}
	for z = 0, height - 1 do
		for x = 0, width - 1 do
			local i = 1 + x + 16 * z
			local kind = tiles:byte(i)
			if kind > 8 then return nil end
			if passable[kind] then
				local part = mesh.tiles[neighbours:byte(i)]
				if not part then return nil end
				parts[#parts + 1] = part.header .. string.pack("<i4i4i4", x * units, 0, z * units) .. part.triangles
			end
		end
	end
	if stair_pose and #stair_pose == 16 then
		local x, _, z, yaw = string.unpack("<i4i4i4i4", stair_pose)
		local i, j = tile_coordinate(x / 4096), tile_coordinate(z / 4096)
		if passable[grotto.tile(tiles, width, height, i, j)] then
			-- The original supplemental mesh is queried in the tile solver
			-- with world X and Z, a quarter turn, and no Y translation.
			local quarter = math.floor(yaw / 6434 + 0.5) % 4
			local part = mesh.stairs[quarter]
			local shift, count = string.unpack("<I2I2", part.header)
			-- The stair's solid treads cover any original floor below them.
			parts[#parts + 1] = string.pack("<I2I2i4i4i4", shift | 0x4000, count, x, 0, z) .. part.triangles
		end
	end
	return #parts > 0 and table.concat(parts) or nil
end

-- Copy the collision already attached to each loaded tile. The game owns
-- the placements and resources. Only the resulting bytes reach the planner.
function grotto.live_floor_bake(tiles, width, height, placements, models, stair_pose, read, checkpoint)
	if #tiles ~= 256 or width < 8 or width > 16 or height < 8 or height > 16 then return end
	local meshes, parts = {}, {}
	local model_count, bake_bytes = 0, 0
	local function word(address)
		local data = read(address, 4)
		return data and string.unpack("<I4", data)
	end
	local function part(model, turn)
		if model == 0 then return end
		local mesh = meshes[model]
		if not mesh then
			model_count = model_count + 1
			if model_count > 19 then return end
			local placement = word(model + 0x44)
			local collider = placement and placement ~= 0 and word(placement + 0x2c)
			if not collider or collider == 0 then return end
			local resource = word(collider + 0x24)
			local object = resource and resource ~= 0 and word(resource + 4)
			local raw = object and object ~= 0 and word(object)
			local node = collider
			for _ = 1, 16 do
				local flags = read(node + 2, 2)
				if not flags or string.unpack("<I2", flags) & 4 ~= 0 then return end
				node = word(node + 0x28)
				if not node then return end
				if node == 0 then break end
			end
			if node ~= 0 or not raw or raw == 0 then return end
			local header = read(raw, 40)
			if not header then return end
			local version, shift = string.unpack("<I4I4", header)
			local count = string.unpack("<I4", header, 21)
			local offset = string.unpack("<I4", header, 37)
			if version < 1 or version > 3 or shift > 12 or count < 1 or count > 512
				or offset < 40 or offset + count * 28 > 65536 then return end
			local rows = {}
			for start = 0, count - 1, 32 do
				checkpoint()
				local bytes = read(raw + offset + start * 28, math.min(32, count - start) * 28)
				if not bytes then return end
				rows[#rows + 1] = bytes
			end
			mesh = {shift = shift, count = count, rows = table.concat(rows), orientations = {}}
			meshes[model] = mesh
		end
		if mesh.orientations[turn] then return mesh end
		local faces = {}
		for i = 1, #mesh.rows, 28 do
			if #faces % 32 == 0 then checkpoint() end
			local vertices = {string.unpack("<i2i2i2i2i2i2i2i2i2", mesh.rows, i)}
			for j = 1, 9, 3 do
				local x, z = vertices[j], vertices[j + 2]
				if turn == 1 then vertices[j], vertices[j + 2] = z, -x
				elseif turn == 2 then vertices[j], vertices[j + 2] = -x, -z
				elseif turn == 3 then vertices[j], vertices[j + 2] = -z, x end
				if vertices[j] > 32767 or vertices[j + 2] > 32767 then return end
			end
			faces[#faces + 1] = string.pack("<i2i2i2i2i2i2i2i2i2", table.unpack(vertices, 1, 9))
				.. mesh.rows:sub(i + 20, i + 21) .. mesh.rows:sub(i + 24, i + 27)
		end
		mesh.orientations[turn] = table.concat(faces)
		return mesh
	end
	local function add(model, x, z, yaw, flag)
		local angle = yaw % 25736
		local quarter = math.floor(angle / 6434 + 0.5)
		if math.abs(angle - quarter * 6434) > 2 then return end
		local turn = quarter % 4
		local mesh = part(model, turn)
		if not mesh then return end
		local faces = mesh.orientations[turn]
		bake_bytes = bake_bytes + 16 + #faces
		if bake_bytes > 2 * 1024 * 1024 then return end
		parts[#parts + 1] = string.pack("<I2I2i4i4i4", mesh.shift | flag, mesh.count, x, 0, z) .. faces
		return true
	end
	for z = 0, height - 1 do
		for x = 0, width - 1 do
			local index = x + 16 * z
			local kind = tiles:byte(index + 1)
			if kind > 8 then return end
			if passable[kind] then
				checkpoint()
				local tile = placements + index * 0x48
				local model, pose = word(tile), read(tile + 0x38, 16)
				if not model or not pose then return end
				local yaw, tx, _, tz = string.unpack("<i4i4i4i4", pose)
				if tx ~= x * 32768 or tz ~= z * 32768 or not add(model, tx, tz, yaw, 0x8000) then return end
			end
		end
	end
	if stair_pose and #stair_pose == 16 then
		local x, _, z, yaw = string.unpack("<i4i4i4i4", stair_pose)
		if grotto.standing_on_floor(tiles, width, height, x / 4096, z / 4096) then
			-- The supplemental stair uses the fifth model in the loaded list.
			local model = models
			for _ = 1, 4 do
				model = word(model + 0x54)
				if not model or model == 0 then return end
			end
			if not add(model, x, z, yaw, 0xc000) then return end
		end
	end
	return #parts > 0 and table.concat(parts) or nil
end

return grotto
