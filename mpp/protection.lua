local util = require("mpp.mpp_util")
local protection = {}
local floor, ceil = math.floor, math.ceil
local EAST, NORTH, SOUTH, WEST = util.directions()

-- Share one set of exclusions across all drill placement attempts.
function protection.scan(state, area)
	local grid, c, size = state.grid, state.coords, state.miner.size
	local convert = util.coord_convert[state.direction_choice]
	local function mark(box, underground)
		if not box then return end
		local a, b = box.left_top, box.right_bottom
		local x1, y1, x2, y2 = a.x, a.y, b.x, b.y
		if box.orientation and box.orientation ~= 0 then
			-- Enclose the rotated collision box of a diagonal rail.
			local angle = box.orientation * 2 * math.pi
			local cos, sin = math.abs(math.cos(angle)), math.abs(math.sin(angle))
			local w, h = (x2-x1)/2, (y2-y1)/2
			local dx, dy = w*cos+h*sin, w*sin+h*cos
			x1, x2 = a.x+w-dx, a.x+w+dx
			y1, y2 = a.y+h-dy, a.y+h+dy
		end
		for wy = floor(y1), ceil(y2)-1 do
			for wx = floor(x1), ceil(x2)-1 do
				local x, y = convert(wx+0.5-c.ix1, wy+0.5-c.iy1, c.w, c.h)
				x, y = ceil(x), ceil(y)
				local tile = grid:get_tile(x, y)
				if tile and underground then tile.existing_underground = true end
				if tile and not tile.protected then
					tile.protected = true
					grid:forbid(x-size+1, y-size+1, size)
				end
			end
		end
	end
	-- Detours may use the outer three tiles of grid padding.
	local scan_area = {{area.left_top[1]-3, area.left_top[2]-3}, {area.right_bottom[1]+3, area.right_bottom[2]+3}}
	for _, entity in pairs(state.surface.find_entities_filtered{area=scan_area, type="resource", invert=true}) do
		local ghost = entity.type == "entity-ghost"
		if ghost or entity.prototype.is_building or entity.type:find("rail") then
			local name = ghost and entity.ghost_name or entity.name
			local underground = name == state.belt.related_underground_belt
			mark(entity.bounding_box, underground)
			mark(entity.secondary_bounding_box, underground)
		end
	end
end

function protection.blocked(grid, x, y)
	local tile = grid:get_tile(x, y)
	return tile and tile.protected
end

function protection.warn(state)
	if state.protection_warning then return end
	state.protection_warning = true
	state.player.print{"mpp.protected-obstacle"}
end

local moves = {{1,0,EAST}, {-1,0,WEST}, {0,-1,NORTH}, {0,1,SOUTH}}

-- Find a short surface path between the two exposed ends. Bound the search
-- so a continuous rail corridor cannot route a belt across the whole patch.
local function detour(state, occupied, result, left, right)
	local grid, y = state.grid, left.grid_y
	local start, finish = left, right
	if left.direction == WEST then start, finish = right, left end
	local first = grid:get_tile(start.grid_x, y)
	local last = grid:get_tile(finish.grid_x, y)
	local queue, seen = {{tile=first}}, {[first]=true}
	local i = 1
	while i <= #queue and i <= 512 do
		local current = queue[i]
		i = i+1
		for _, move in ipairs(moves) do
			local x, ty = current.tile.x + move[1], current.tile.y + move[2]
			local tile = grid:get_tile(x, ty)
			if tile == last then
				-- Commit only a complete route. The exit keeps its original direction.
				local direction = move[3]
				while current.previous do
					local t = current.tile
					result[#result+1] = {
						name=state.belt_choice, quality=state.belt_quality_choice, thing="belt",
						grid_x=t.x, grid_y=t.y, direction=direction,
					}
					occupied[t] = true
					direction = current.direction
					current = current.previous
				end
				start.direction = direction
				return true
			elseif tile and not seen[tile] and not occupied[tile] and not tile.protected
				and not tile.built_thing and not tile.avoid and math.abs(ty-y) <= 8
				and x >= left.grid_x and x <= right.grid_x then
				seen[tile] = true
				queue[#queue+1] = {tile=tile, previous=current, direction=move[3]}
			end
		end
	end
	return false
end

-- Merged belts are not stored in travel order. Group horizontal runs by row.
function protection.bridge(state, belts)
	local rows, result, occupied = {}, {}, {}
	local underground = state.belt.related_underground_belt
	local reach = state.belt.underground_reach or 0
	for _, belt in ipairs(belts) do
		local x, y = belt.grid_x, belt.grid_y
		occupied[state.grid:get_tile(x,y)] = true
		if belt.direction == EAST or belt.direction == WEST then
			rows[y] = rows[y] or {}
			rows[y][x] = belt
		end
		if not protection.blocked(state.grid, x, y) then
			result[#result+1] = belt
		elseif belt.direction ~= EAST and belt.direction ~= WEST then
			protection.warn(state)
		end
	end
	for y, row in pairs(rows) do
		for x, belt in pairs(row) do
			if protection.blocked(state.grid, x, y) and
				not (row[x-1] and protection.blocked(state.grid, x-1, y)) then
				local finish = x+1
				while row[finish] and protection.blocked(state.grid, finish, y) do
					finish = finish+1
				end
				local left, right = row[x-1], row[finish]
				local straight = left and right
				local clear = underground and finish-x+1 <= reach
				for col = x-1, finish do
					local part = row[col]
					if not part or part.name ~= state.belt_choice or part.direction ~= belt.direction then
						straight = false
						break
					end
					-- An existing end of the same tier could steal the new connection.
					if state.grid:get_tile(col, y).existing_underground then clear = false end
				end
				if straight and clear then
					left.name, right.name = underground, underground
					left.type = belt.direction == WEST and "output" or "input"
					right.type = belt.direction == WEST and "input" or "output"
				elseif not straight or not detour(state, occupied, result, left, right) then
					protection.warn(state)
				end
			end
		end
	end
	return result
end

return protection
