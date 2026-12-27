-- factorio --test-scenario base/freeplay --test-arg mpp:poles
local gui = require("gui.gui")
local algorithm = require("algorithm")

return function()
	local player = game.get_player(1)
	local choices = storage.players[1].choices
	local surface = game.create_surface("mpp-pole-check")
	surface.request_to_generate_chunks({0,0}, 3)
	surface.force_generate_chunk_requests()
	local area, tiles = {{-40,-40},{80,80}}, {}
	for x=-40,79 do
		for y=-40,79 do tiles[#tiles+1] = {name="grass-1", position={x,y}} end
	end
	surface.set_tiles(tiles, true, true, true)
	local count = 0

	local function check(name, miner, pole, quality, dir, w, h)
		local layout = algorithm.layouts[name]
		local logistics = layout.restrictions.logistics_available
		local label = table.concat({name, miner, pole, quality, dir}, " ")
		for _,entity in pairs(surface.find_entities_filtered{area=area}) do entity.destroy() end
		local ore = {}
		for x=1,w do
			for y=1,h do
				ore[#ore+1] = assert(surface.create_entity{name="iron-ore", position={x+.5,y+.5}, amount=1000})
			end
		end

		choices.layout_choice, choices.direction_choice, choices.miner_choice = name, dir, miner
		choices.pole_choice, choices.pole_quality_choice = pole, quality
		choices.lamp_choice = layout.restrictions.lamp_available
		choices.belt_choice, choices.logistics_choice = "express-transport-belt", "passive-provider-chest"
		choices.pipe_choice, choices.force_pipe_placement_choice = "pipe", false
		choices.belt_merge_choice, choices.belt_planner_choice, choices.display_lane_filling_choice = false, false, false
		gui.show_interface(player)
		assert(choices.pole_choice == pole and choices.miner_choice == miner, "Filtered choice in "..label)
		gui.hide_interface(player)

		local state, err = algorithm.on_player_selected_area{
			player_index=1, surface=surface, entities=ore, area={{1,1},{w+1,h+1}},
		}
		assert(state, serpent.line(err))
		for tick=1,500 do
			local result = layout:tick(state)
			if result == false then break end
			if result ~= true then state._callback = result end
			assert(tick < 500, "Planner did not finish in "..label)
		end

		for _,ghost in pairs(state._collected_ghosts) do assert(ghost.valid, "Overlap in "..label) end
		local poles = surface.find_entities_filtered{ghost_type="electric-pole"}
		local drills = surface.find_entities_filtered{ghost_type="mining-drill"}
		assert(#poles > 0 and #poles == #state.builder_power_poles, "Missing poles in "..label)
		assert(#drills > 0 and #drills == #state.best_attempt.miners, "Missing drills in "..label)
		local function build(ghost)
			local _, entity = ghost.revive{}
			return assert(entity, "Failed to build "..label)
		end
		for _,ghost in ipairs(poles) do
			assert(ghost.ghost_name == pole and ghost.quality.name == quality, "Wrong pole in "..label)
			build(ghost)
		end
		-- Compare network IDs only after the last pole has joined the network.
		local network
		for _,entity in pairs(surface.find_entities_filtered{type="electric-pole"}) do
			network = network or entity.electric_network_id
			assert(network and entity.electric_network_id == network, "Split network in "..label)
		end
		for _,ghost in ipairs(drills) do
			local drill = build(ghost)
			assert(drill.electric_network_id == network, "Unpowered drill in "..label)
			local target = surface.find_entities_filtered{type="entity-ghost", position=drill.drop_position}[1]
			local kind = target and target.ghost_type
			local belt = kind == "transport-belt" or kind == "underground-belt"
			assert(logistics and kind == "logistic-container" or not logistics and belt, "Blocked drill output in "..label)
		end
		for _,ghost in pairs(surface.find_entities_filtered{ghost_type="lamp"}) do
			assert(build(ghost).electric_network_id == network, "Unpowered lamp in "..label)
		end
		count = count+1
		return #drills, #poles
	end

	local qualities = script.feature_flags.quality and {"normal","uncommon","rare","epic","legendary"} or {"normal"}
	for _,name in ipairs{"simple","compact","super_compact","pipe","sparse","logistics","compact_logistics","sparse_logistics"} do
		local miners = {"electric-mining-drill"}
		if prototypes.entity["big-mining-drill"] and algorithm.layouts[name].restrictions.miner_size[2] >= 5 then
			miners[2] = "big-mining-drill"
		end
		for _,miner in ipairs(miners) do
			for _,pole in ipairs{"substation","big-electric-pole","small-electric-pole","medium-electric-pole"} do
				for _,quality in ipairs(qualities) do check(name, miner, pole, quality, "west", 35, 28) end
				if pole == "substation" or pole == "big-electric-pole" then
					for _,dir in ipairs{"east","north","south"} do check(name, miner, pole, "normal", dir, 35, 28) end
				end
			end
		end
	end
	local drills, poles = check("simple", "electric-mining-drill", "substation", "normal", "west", 42, 38)
	assert(drills >= 140 and poles <= 9, "Unnecessary substation lanes")
	log("MPPTEST passed: "..count.." pole cases")
	script.finish_test(true)
end
