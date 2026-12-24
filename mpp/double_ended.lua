local util = require("mpp.mpp_util")
local EAST, NORTH, SOUTH, WEST = util.directions()

-- Keep one row per drill pair for the pole joiner. Track both outlets
-- separately for the throughput overlay and the final output count.
local function plan(state, env)
	local outputs = {}
	local edge = -math.huge
	for _, row in ipairs(state.belts) do
		if row.has_drills then edge = math.max(edge, row.x_end) end
	end

	local offsets = state.miner.output_rotated
	local function place(row, start, stop, reverse, cut)
		local part = {
			has_drills=true, is_output=true, reverse=reverse, y=row.y,
			x_start=start, x2=stop, overlay_line={{start,row.y},{stop,row.y}},
		}
		for i, dir in ipairs{SOUTH, NORTH} do
			local key = "lane"..i
			local lane = row[key]
			if lane and #lane > 0 then
				local drills = {}
				for _, drill in ipairs(lane) do
					if (drill.x + offsets[dir].x > cut) == reverse then
						drills[#drills+1] = drill
					end
				end
				part[key] = drills
				part["merged_throughput"..i] = row["throughput"..i] * #drills / #lane
			else
				part["merged_throughput"..i] = 0
			end
		end
		env.place_horizontal_belt(start, stop, row.y, reverse and EAST or WEST)
		outputs[#outputs+1] = part
	end

	for _, row in ipairs(state.belts) do
		if row.has_drills then
			-- A single drop tile cannot feed two directions.
			local cut = math.floor((row.x1 + row.x2) / 2)
			place(row, row.x_start, cut, false, cut)
			if cut < row.x2 then
				place(row, edge, cut+1, true, cut)
			end
		end
	end
	state.dual_outputs = outputs
	state.belt_count = #outputs
end

return plan
