local poles = {}

-- Only compare positions within one cell of the query.
local function spatial_index(cell_size)
	local cells = {}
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
	local function add(site, visit)
		local col, row = nearby(site.x, site.y, visit)
		cells[col] = cells[col] or {}
		cells[col][row] = cells[col][row] or {}
		table.insert(cells[col][row], site)
	end
	return nearby, add
end

-- Factorio can auto-connect long poles into separate networks. Link the
-- closest reachable pairs first while the poles are still ghosts.
function poles.connect(nodes, wire)
	if #nodes < 2 then return end
	local _, add = spatial_index(wire)
	local edges, distances = {}, {}
	for _, node in ipairs(nodes) do
		add(node, function(other, dx, dy)
			local d = dx*dx + dy*dy
			if d > wire*wire then return end
			if not edges[d] then
				edges[d] = {}
				distances[#distances+1] = d
			end
			local list = edges[d]
			list[#list+1], list[#list+2] = node, other
		end)
	end
	local function root(node)
		while node.parent do
			node.parent = node.parent.parent or node.parent
			node = node.parent
		end
		return node
	end
	table.sort(distances)
	local remaining = #nodes-1
	for _, d in ipairs(distances) do
		local list = edges[d]
		for i=1,#list,2 do
			local a, b = list[i], list[i+1]
			local ra, rb = root(a), root(b)
			if ra ~= rb and (a.wire.is_connected_to(b.wire) or a.wire.connect_to(b.wire)) then
				ra.parent = rb
				remaining = remaining-1
				if remaining == 0 then return end
			end
		end
	end
end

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

function poles.thin(state)
	local poles, sites = state.builder_power_poles, {}
	local wire = state.pole.wire
	local radius = state.pole.radius + state.miner.size/2
	local nearby, add = spatial_index(math.max(wire, radius))

	for _,pole in ipairs(poles) do
		local site = {pole=pole,x=pole.grid_x,y=pole.grid_y,neighbours={},drills={}}
		add(site,function(other,dx,dy)
			if dx*dx+dy*dy <= wire*wire then
				table.insert(site.neighbours,other)
				table.insert(other.neighbours,site)
			end
		end)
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

-- Power poles in the Sparse and Sparse Logistics layouts.
local floor, min, max = math.floor, math.min, math.max

function poles.place_sparse(state)
	local m, p, attempt = state.miner, state.pole, state.best_attempt
	local poles = {}
	state.builder_power_poles = poles
	local x0, y0 = attempt.sx + m.outer_span, attempt.sy + m.outer_span
	local width, height = state.miner_max_column, state.miner_lane_count

	-- Each drill needs one powered tile. Limit spacing by both the supply
	-- square and the copper wire distance at the selected quality.
	local span = p.supply_width + m.size - 2
	local stride = max(1, min(floor(span/m.area)+1, floor(p.wire/m.area)))
	local function place(x, y)
		poles[#poles+1] = {
			name=state.pole_choice, quality=state.pole_quality_choice,
			thing="pole", grid_x=x+(p.size-1)/2, grid_y=y+(p.size-1)/2, radius=p.size/2,
		}
		state.grid:build_thing(x, y, "pole", p.size-1)
	end

	if p.size == 1 then
		-- Use the side gap beside the back of each drill. This leaves the
		-- fluid ports clear. Bridge short wire spans in the same gap.
		local previous_y
		local step = min(2, floor(p.wire/m.area))
		for row = 1, height do
			local y = y0 + (row-1)*m.area
			if row % 2 == 0 then y = y + m.size - 1 end
			local first_x = x0 + m.size
			if previous_y then
				local segments = math.ceil((y-previous_y)/floor(p.wire))
				for i=1,segments-1 do
					place(first_x, previous_y + floor((y-previous_y)*i/segments))
				end
			end
			for col=1,width,max(1,step) do
				local x = first_x + (col-1)*m.area
				place(x, y)
				if step == 0 and col < width then
					place(x+floor(m.area/2), y)
				end
			end
			previous_y = y
		end
	elseif m.size >= 5 and m.area >= m.size + 2 then
		-- Use the side gap. Stay on the back two tiles of each drill to
		-- clear its pipe connections and the belt between facing rows.
		for col = 1, width, stride do
			local count = min(stride, width-col+1)
			local x = x0 + (col-1)*m.area + m.size
			if count > 1 then
				x = x0 + (col-1)*m.area + floor(((count-1)*m.area+m.size-2)/2)
			end
			for row = 1, height do
				local y = y0 + (row-1)*m.area
				if row % 2 == 0 then y = y + m.size - 2 end
				place(x, y)
			end
		end
	else
		-- Adjacent pairs of electric drills share the two-tile back gap.
		local period = 2*m.area
		local pairs_reached = floor((p.radius-1 + m.size-1)/m.area)
		local row_step = max(1, min(pairs_reached, floor(p.wire/period)))
		local start = min(floor(height/2), floor(pairs_reached/2))
		local function place_row(pair)
			for col = 1, width, stride do
				local count = min(stride, width-col+1)
				local x = x0 + (col-1)*m.area + floor(((count-1)*m.area+m.size-2)/2)
				place(x, y0 + pair*period - 2)
			end
		end
		local pair = start
		place_row(pair)
		while pair*2+max(1,pairs_reached) < height do
			pair = min(math.floor(height/2), pair + row_step)
			place_row(pair)
		end
	end
end

return poles
