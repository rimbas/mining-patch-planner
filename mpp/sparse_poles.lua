-- Power poles in the Sparse and Sparse Logistics layouts.
local floor, min, max = math.floor, math.min, math.max

return function(state)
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
