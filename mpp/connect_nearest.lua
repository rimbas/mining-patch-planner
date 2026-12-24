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

return function(nodes, reach)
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
