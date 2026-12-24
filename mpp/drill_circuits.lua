local drill_circuits = {}

-- A cell is as wide as the longest wire. Compare each pair only once,
-- and group candidates by squared distance to prefer short, straight runs.
local function candidates(nodes, reach)
	local cells, edges, distances = {}, {}, {}
	for _, node in ipairs(nodes) do
		local x, y = math.floor(node.x / reach), math.floor(node.y / reach)
		for cx = x-1, x+1 do
			local column = cells[cx]
			if column then
				for cy = y-1, y+1 do
					local cell = column[cy]
					if cell then
						for _, other in ipairs(cell) do
							local dx, dy = node.x-other.x, node.y-other.y
							local d = dx*dx + dy*dy
							if d <= reach*reach then
								if not edges[d] then
									edges[d] = {}
									distances[#distances+1] = d
								end
								local list = edges[d]
								list[#list+1], list[#list+2] = node, other
							end
						end
					end
				end
			end
		end
		cells[x] = cells[x] or {}
		local cell = cells[x][y] or {}
		cells[x][y] = cell
		cell[#cell+1] = node
	end
	table.sort(distances)
	return edges, distances
end

local function root(node)
	while node.parent do
		node.parent = node.parent.parent or node.parent
		node = node.parent
	end
	return node
end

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
	if #nodes < 2 then return end

	-- Kruskal's algorithm. Let Factorio enforce each pair's actual wire reach.
	local edges, distances = candidates(nodes, reach)
	local networks = #nodes
	for _, d in ipairs(distances) do
		local list = edges[d]
		for i = 1, #list, 2 do
			local a, b = list[i], list[i+1]
			local ra, rb = root(a), root(b)
			if ra ~= rb and (a.wire.is_connected_to(b.wire) or a.wire.connect_to(b.wire)) then
				ra.parent = rb
				networks = networks - 1
				if networks == 1 then return end
			end
		end
	end
end

return drill_circuits
