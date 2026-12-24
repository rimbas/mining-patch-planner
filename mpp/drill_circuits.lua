local drill_circuits = {}

local connect_nearest = require("mpp.connect_nearest")

function drill_circuits.connect(state)
	local color = settings.get_player_settings(state.player)["mpp-drill-circuit-wire"].value
	if color == "off" then return end
	local id = defines.wire_connector_id["circuit_" .. color]
	local nodes, reach = {}, 0
	for _, ghost in ipairs(state._collected_ghosts) do
		if ghost.valid and ghost.type == "entity-ghost" and ghost.ghost_type == "mining-drill" then
			local range = ghost.ghost_prototype.get_max_circuit_wire_distance(ghost.quality)
			local connector = range > 0 and ghost.get_wire_connector(id, true)
			if connector then
				local behavior = ghost.get_or_create_control_behavior()
				if behavior then
					behavior.circuit_read_resources = true
					behavior.resource_read_mode = defines.control_behavior.mining_drill.resource_read_mode.this_miner
				end
				local p = ghost.position
				nodes[#nodes+1] = {x=p.x, y=p.y, wire=connector}
				reach = math.max(reach, range)
			end
		end
	end
	connect_nearest(nodes, reach)
end

return drill_circuits
