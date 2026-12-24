-- Remove a pole only if every drill it supplies has another source
-- and all of its neighbours still connect. Leave the reserved tiles
-- clear for the underground belt and pipe patterns.
local function can_remove(site)
	for _, drill in ipairs(site.drills) do
		if drill.count <= 1 then return false end
	end

	-- Each neighbour must still reach the others without this site.
	local remaining, first = {}, nil
	for _,other in ipairs(site.neighbours) do
		if not other.removed then
			if first then remaining[other] = true else first = other end
		end
	end
	local stack = {first}
	while next(remaining) and #stack > 0 do
		local node = table.remove(stack)
		for _,other in ipairs(node.neighbours) do
			if remaining[other] then
				remaining[other] = nil
				stack[#stack+1] = other
			end
		end
	end
	return not next(remaining)
end

return function(state)
	local poles, sites, cells = state.builder_power_poles, {}, {}
	local wire = state.pole.wire
	local radius = state.pole.radius + state.miner.size/2
	local cell_size = math.max(wire, radius)
	local function nearby(x, y, visit)
		local col, row = math.floor(x/cell_size), math.floor(y/cell_size)
		for i=col-1,col+1 do
			for j=row-1,row+1 do
				local cell = cells[i] and cells[i][j]
				if cell then
					for _,other in ipairs(cell) do visit(other,x-other.x,y-other.y) end
				end
			end
		end
		return col,row
	end

	for _,pole in ipairs(poles) do
		local site = {pole=pole,x=pole.grid_x,y=pole.grid_y,neighbours={},drills={}}
		local col,row = nearby(site.x,site.y,function(other,dx,dy)
			if dx*dx+dy*dy <= wire*wire then
				table.insert(site.neighbours,other)
				table.insert(other.neighbours,site)
			end
		end)
		cells[col] = cells[col] or {}
		cells[col][row] = cells[col][row] or {}
		table.insert(cells[col][row],site)
		table.insert(sites,site)
	end

	for _,drill in ipairs(state.best_attempt.miners) do
		local coverage = {count=0}
		nearby(drill.origin_x,drill.origin_y,function(site,dx,dy)
			if math.abs(dx)<radius and math.abs(dy)<radius then
				coverage.count = coverage.count+1
				table.insert(site.drills,coverage)
			end
		end)
	end

	local kept = List()
	for _,site in ipairs(sites) do
		if can_remove(site) then
			site.removed = true
			for _,drill in ipairs(site.drills) do drill.count = drill.count-1 end
		else
			kept:push(site.pole)
		end
	end
	state.builder_power_poles = kept
end
