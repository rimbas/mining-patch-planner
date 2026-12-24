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
				local p = ghost.position
				nodes[#nodes+1] = {x=p.x, y=p.y, wire=connector, ghost=ghost}
				reach = math.max(reach, range)
			end
		end
	end
	connect_nearest(nodes, reach)
	local patch = state.player.mod_settings["mpp-patch-reader"].value
	local modes = defines.control_behavior.mining_drill.resource_read_mode
	if patch then
		-- Pick a central drill in each connected group. A drill at the
		-- edge is more likely to run out of ore before the other drills.
		for _,node in ipairs(nodes) do
			local group = node
			while group.parent do
				group.parent = group.parent.parent or group.parent
				group = group.parent
			end
			node.group = group
			group.sx = (group.sx or 0) + node.x
			group.sy = (group.sy or 0) + node.y
			group.count = (group.count or 0) + 1
		end
		for _,node in ipairs(nodes) do
			local group = node.group
			local d = (node.x-group.sx/group.count)^2 + (node.y-group.sy/group.count)^2
			if not group.distance or d < group.distance then
				group.reader, group.distance = node, d
			end
		end
	end
	for _,node in ipairs(nodes) do
		local behavior = node.ghost.get_or_create_control_behavior()
		if behavior then
			behavior.circuit_read_resources = not patch or node.group.reader == node
			behavior.resource_read_mode = patch and modes.entire_patch or modes.this_miner
		end
	end
end

return drill_circuits
