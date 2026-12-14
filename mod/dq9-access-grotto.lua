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

return grotto
