-- This program runs in its own Lua state. The host supplies loaded modules,
-- copied geometry and a cancellation checkpoint without live game bindings.
local wire, grotto = ...
assert(not io and not os and not package and not loadfile and not dofile)
local cached, wall_key, ladders
nav_checkpoint = assert(route_checkpoint)
function ladder_list() return ladders end

-- Keep a few completed paths for the current generated collision layout.
-- Keys include the exact destination, trigger and current obstructions.
local MAX_GROTTO_PATHS, MAX_CACHED_POINTS = 4, 256
local REJOIN_DISTANCE = 1.5

local function rejoin_grotto_path(view, q, entry)
	if q.x == entry.x and q.y == entry.y and q.z == entry.z then return entry.points end
	local points = entry.points
	local ax, az, ay = entry.x, entry.z, entry.y
	local best, distance2 = nil, REJOIN_DISTANCE^2
	-- Preserve the terminal trigger approach, especially the narrow ramp.
	for i = 1, #points - (q.trigger and 1 or 0) do
		local bx, bz, by = table.unpack(points[i])
		if math.abs(ay - by) <= 0.12 and math.abs(q.y - ay) <= 0.12 then
			local dx, dz = bx - ax, bz - az
			local length2 = dx * dx + dz * dz
			if length2 > 0 then
				local t = math.max(0, math.min(1, ((q.x - ax) * dx + (q.z - az) * dz) / length2))
				local x, z = ax + dx * t, az + dz * t
				local candidate = (q.x - x)^2 + (q.z - z)^2
				if candidate <= distance2 then
					distance2, best = candidate, {i, x, z, ay + (by - ay) * t}
				end
			end
		end
		ax, az, ay = bx, bz, by
	end
	if not best then return end
	local i, x, z, wanted_y = table.unpack(best)
	local y = floor_near(view, x, z, wanted_y, 0.12)
	local next_point = points[i]
	-- Recheck the connector and the first retained leg. Both still use
	-- the current floor, directed faces and the request's exclusions.
	if not y or not line_ok3(view, q.x, q.z, q.y, x, z, 0.48, q.boxes, y, nil, 0.12)
		or not line_ok3(view, x, z, y, next_point[1], next_point[2], 0.48, q.boxes, next_point[3], nil, 0.12) then
		return
	end
	local suffix = {{x, z, y}}
	for j = i, #points do suffix[#suffix + 1] = points[j] end
	if x == next_point[1] and z == next_point[2] and y == next_point[3] then table.remove(suffix, 1) end
	return suffix
end

function access_route_run(bytes, bake, scale)
	local q = wire.request(bytes)
	ladders = q.ladders
	local n
	if q.floor then
		local f = q.floor
		n = grotto.build(q.name, f.tiles, f.width, f.height, f.y, bucket_add)
	elseif cached and cached.name == q.name and wall_key == q.wall_key
		and cached.bake_scale == scale and cached.bake == bake then
		n = cached
	else
		WALLS_PASS = { [q.name] = q.walls }
		n = nav_from_bake(q.name, bake, scale)
		cached, wall_key = n, q.wall_key
	end
	assert(n, "Route geometry is unavailable.")
	local view = { name = n.name, wb = n.wb, fb = n.fb, bb = {}, bounds = n.bounds,
		nfloors = n.nfloors, generated = n.generated, variant = n.variant, directed_walls = n.directed_walls,
		grotto_tiles = n.grotto_tiles, grotto_stair = n.grotto_stair, py = q.y }
	for _, b in ipairs(q.bumps) do nav_block(view, b[1], b[2], b[3]) end
	if q.raw and q.raw.water then
		local path, remaining = plan_sailing_path(view, q.x, q.z, q.gx, q.gz, q.raw.clear)
		return wire.result(path, remaining)
	end
	if q.raw then
		local path, remaining = plan_path(view, q.x, q.y, q.z, q.gx, q.gz, q.gy,
			q.raw.clear, q.raw.floors, q.boxes, q.exact)
		return wire.result(path, remaining)
	end
	local key, grotto_paths
	if n.grotto_tiles and q.y and (not q.trigger or not q.trigger.actor) then
		n.grotto_paths = n.grotto_paths or {}
		grotto_paths = n.grotto_paths
		-- The start is three doubles following the scene name. Scene
		-- equality comes from the decoded geometry above.
		local _, start = string.unpack("<s1", bytes)
		key = bytes:sub(start + 24)
		for i, entry in ipairs(grotto_paths) do
			if entry.key == key then
				local points = rejoin_grotto_path(view, q, entry)
				table.remove(grotto_paths, i)
				if points then
					table.insert(grotto_paths, 1, entry)
					return wire.result(points, 0)
				end
				break
			end
		end
	end
	local points, remaining, through = navigation_path(view, q.x, q.y, q.z,
		q.gx, q.gz, q.gy, q.boxes, q.exact, q.interaction, q.trigger)
	local result = wire.result(points, remaining, through)
	if key and remaining == 0 and not through and #points > 0 and #points <= MAX_CACHED_POINTS then
		nav_checkpoint()
		table.insert(grotto_paths, 1, {key = key, x = q.x, y = q.y, z = q.z, points = points})
		grotto_paths[MAX_GROTTO_PATHS + 1] = nil
	end
	return result
end
