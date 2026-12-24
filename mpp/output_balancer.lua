local wide = require("mpp.wide_balancer")
local util = require("mpp.mpp_util")
local count = require("mpp.output_count")
local EAST, NORTH, SOUTH, WEST = util.directions()
local balancer = {}

-- Work in the same westbound grid as the Simple layout. The entity builder
-- handles rotation, underground ends, quality, deconstruction and undo.
local function bank(inputs, first, n, x, add, outputs)
	local y = math.floor((inputs[first].y + inputs[first+n-1].y - n + 1) / 2)
	-- Bend the inner belts first. A belt further out crosses the original
	-- row of its neighbour only after that neighbour has turned.
	for i = 1, n do
		local source = inputs[first+i-1]
		local target = y + i - 1
		local step = source.y < target and 1 or -1
		local bend = x + 2 + (step == 1 and i or n-i+1)
		for col = source.x_start-1, bend+1, -1 do add(col, source.y, WEST) end
		for row = source.y, target-step, step do
			add(bend, row, step == 1 and SOUTH or NORTH)
		end
		for col = bend, x+1, -1 do add(col, target, WEST) end
	end

	local function split(col, row)
		add(col, row+0.5, WEST, "splitter")
	end
	if n == 2 then
		split(x, y)
		for row = y, y+1 do
			for col = x-1, x-5, -1 do add(col, row, WEST) end
		end
	else
		-- Split A/B and C/D, then cross one C/D stream over both A/B
		-- streams. Each final splitter sees half of each input pair.
		local top = y - (n == 3 and 1 or 0)
		split(x, top)
		split(x, top+2)
		for row = top, top+1 do
			add(x-1, row, WEST, "input")
			add(x-3, row, WEST, "output")
		end
		add(x-1, top+2, WEST)
		for row = top+2, top, -1 do add(x-2, row, NORTH) end
		add(x-2, top-1, WEST)
		add(x-3, top-1, WEST)
		add(x-1, top+3, WEST)
		add(x-2, top+3, WEST)
		add(x-3, top+3, NORTH)
		add(x-3, top+2, WEST)
		split(x-4, top-1)
		split(x-4, top+1)
		if n == 3 then
			-- Feed the fourth equal share back into the unused first input.
			add(x-5, top-1, NORTH)
			for col = x-5, x+1 do add(col, top-2, EAST) end
			add(x+2, top-2, SOUTH)
			add(x+2, top-1, SOUTH)
			add(x+2, top, WEST)
			add(x+1, top, WEST)
		end
		y = y-1
		for row = y, y+n-1 do add(x-5, row, WEST) end
	end
	for row = y, y+n-1 do
		outputs[#outputs+1] = {is_output=true, index=#outputs+1, x_start=x-5, y=row}
	end
end

local function plan_side(state, inputs, reverse, balance, wanted, objects, all_outputs)
	if #inputs == 0 then return true end
	local start = math.huge
	for _,belt in ipairs(inputs) do start = math.min(start, belt.x_start) end
	local target = wanted > 0 and wanted or #inputs
	balance = balance and target > 1
	if balance and target > 64 then
		state.player.print({"mpp.balancer-too-wide"})
		return false
	end
	table.sort(inputs, function(a,b) return a.y < b.y end)

	local splitter = state.belt_choice:gsub("transport%-belt$", "splitter")
	local proto = prototypes.entity[splitter]
	local underground = state.belt.related_underground_belt
	if (balance or target ~= #inputs) and (not proto or proto.type ~= "splitter" or proto.tile_width ~= 2 or proto.tile_height ~= 1
		or proto.belt_speed ~= prototypes.entity[state.belt_choice].belt_speed
		or (balance and target > 2 and (not underground or (state.belt.underground_reach or 0) < 2))) then
		state.player.print({"mpp.balancer-unavailable"})
		return false
	end

	local outputs = {}
	local function add(x, y, direction, kind, output_priority)
		if reverse then
			x = -x
			if direction == WEST then direction = EAST
			elseif direction == EAST then direction = WEST end
			if output_priority then output_priority = "left" end
		end
		local split = kind == "splitter"
		local name = split and splitter or kind and underground or state.belt_choice
		objects[#objects+1] = {
			name=name, quality=state.belt_quality_choice, thing="belt",
			grid_x=x, grid_y=y, direction=direction,
			output_priority=output_priority,
			type=not split and kind or nil,
			extent_w=0.5, extent_h=split and 1 or 0.5,
		}
	end
	if target ~= #inputs then
		inputs,start = count.resize(inputs,target,start,balance and target <= 4,add)
	end
	if balance and target > 4 then
		outputs = wide.plan(inputs,start,add)
	elseif balance then
		bank(inputs, 1, target, start-7, add, outputs)
	elseif wanted > 0 then
		outputs = count.pack(inputs,start,add)
	else
		outputs = inputs
	end
	for _,belt in ipairs(outputs) do
		all_outputs[#all_outputs+1] = {
			is_output=true, index=#all_outputs+1, y=belt.y,
			x_start=reverse and -belt.x_start or belt.x_start, reverse=reverse,
		}
	end
	return true
end

function balancer.plan(state)
	if state.layout_choice ~= "simple" or state.balanced_outputs then return false end
	local options = settings.get_player_settings(state.player.index)
	local balance = options["mpp-output-balancer"].value
	local wanted = options["mpp-output-count"].value
	if not balance and wanted == 0 then return false end
	local front, back = {}, {}
	for _, belt in ipairs(state.dual_outputs or state.belts) do
		if belt.is_output and belt.has_drills then
			if belt.reverse then
				back[#back+1] = {x_start=-belt.x_start, y=belt.y}
			else
				front[#front+1] = belt
			end
		end
	end
	-- Commit only when both sides fit, so blocked plans keep all original outputs.
	local objects, outputs = {}, {}
	if not plan_side(state,front,false,balance,wanted,objects,outputs)
		or not plan_side(state,back,true,balance,wanted,objects,outputs) then return false end
	state.output_plan = {objects=objects, outputs=outputs, cursor=1}
	return true
end

-- Keep the design pending until the entire footprint passes validation.
-- Large layouts can contain tens of thousands of belts.
function balancer.validate(state, budget)
	local pending = state.output_plan
	local c, dir = state.coords, state.direction_choice
	local stop = math.min(#pending.objects, pending.cursor+budget-1)
	for i=pending.cursor,stop do
		local obj = pending.objects[i]
		local x,y = obj.grid_x,obj.grid_y
		local blocked = false
		for row=math.floor(y),math.ceil(y) do
			local tile = state.grid:get_tile(x,row)
			if tile and (tile.built_thing or tile.protected) then blocked = true end
		end
		if blocked or not state.surface.can_place_entity{
			name=obj.name, force=state.player.force,
			position=util.revert_world(c.gx, c.gy, dir, x, y, c.tw, c.th),
			direction=util.bp_direction[dir][obj.direction],
			build_check_type=defines.build_check_type.blueprint_ghost,
		} then
			state.player.print({"mpp.balancer-blocked"})
			state.output_plan = nil
			return true
		end
	end
	pending.cursor = stop+1
	if stop < #pending.objects then return false end
	for _, object in ipairs(pending.objects) do
		state.builder_belts[#state.builder_belts+1] = object
	end
	state.balanced_outputs = pending.outputs
	state.belt_count = #pending.outputs
	state.output_plan = nil
	return true
end

return balancer
