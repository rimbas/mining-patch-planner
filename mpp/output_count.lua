local _, NORTH, SOUTH, WEST = require("mpp.mpp_util").directions()
local count = {}

local function endpoint(x,y)
	return {is_output=true, x_start=x, y=y}
end

-- Bend one belt per column, starting with the innermost belt. The
-- destinations and sources are both in strictly increasing row order.
local function route(inputs, rows, start, add)
	local bends, left = {}, start
	for i, source in ipairs(inputs) do
		local offset = source.y < rows[i] and #inputs-i+1 or i
		if source.y == rows[i] then offset = 0 end
		bends[i] = start-offset
		left = math.min(left, bends[i])
	end
	local outputs = {}
	for i, source in ipairs(inputs) do
		local bend, target = bends[i], rows[i]
		for x = source.x_start-1, bend+1, -1 do add(x, source.y, WEST) end
		if source.y ~= target then
			local step = source.y < target and 1 or -1
			for y = source.y, target-step, step do
				add(bend, y, step == 1 and SOUTH or NORTH)
			end
		end
		for x = math.min(source.x_start-1,bend), left, -1 do add(x, target, WEST) end
		outputs[i] = endpoint(left, target)
	end
	return outputs, left
end

count.route = route

function count.pack(inputs, start, add)
	local rows = {}
	local top = math.floor((inputs[1].y + inputs[#inputs].y - #inputs + 1)/2)
	for i=1,#inputs do rows[i] = top+i-1 end
	return route(inputs, rows, start, add)
end

-- One binary splitter tree per group. For a reduction, the leaves are
-- drill rows. For an expansion they are the requested station outputs.
-- The empty tile beside each single connection keeps the other port closed.
function count.resize(inputs, wanted, start, balance, add)
	local expand = wanted > #inputs
	local small, large = math.min(wanted,#inputs), math.max(wanted,#inputs)
	local leaves, roots = {}, {}
	if expand then
		local pitch = balance and 4 or 1
		local top = math.floor((inputs[1].y + inputs[#inputs].y - (wanted-1)*pitch)/2)
		for i=1,wanted do leaves[i] = top+(i-1)*pitch end
	else
		for i,input in ipairs(inputs) do leaves[i] = input.y end
	end
	local function root(a,b)
		if a == b then return leaves[a] end
		local mid = math.floor((a+b)/2)
		return math.floor((leaves[mid]+leaves[mid+1]-1)/2)
	end
	local function span(i)
		return math.floor((i-1)*large/small)+1, math.floor(i*large/small)
	end
	for i=1,small do roots[i] = root(span(i)) end
	if expand then inputs,start = route(inputs, roots, start, add) end

	local depth, width = 0, 1
	while width*small < large do depth,width = depth+1,width*2 end
	local finish = start-3*depth-(expand and 0 or 1)
	local function connect(x, from, to)
		local step = from < to and 1 or -1
		for y = from, to-step, step do
			add(x, y, step == 1 and SOUTH or NORTH)
		end
		add(x,to,WEST)
	end
	local function tree(a,b,x)
		local y = root(a,b)
		if a == b then
			if expand then
				for col=x,finish,-1 do add(col,y,WEST) end
			else
				for col=inputs[a].x_start-1,x,-1 do add(col,y,WEST) end
			end
			return
		end
		-- A westbound merger uses the north (right) port. This stays
		-- right after rotation and avoids buffering ore in the idle port.
		add(x,y+0.5,WEST,"splitter",not expand and "right" or nil)
		local mid = math.floor((a+b)/2)
		local function branch(lo,hi,row)
			local child = root(lo,hi)
			if expand then
				add(x-1,row,WEST)
				connect(x-2,row,child)
				tree(lo,hi,x-3)
			else
				tree(lo,hi,x+3)
				add(x+2,child,WEST)
				connect(x+1,child,row)
			end
		end
		branch(a,mid,y)
		branch(mid+1,b,y+1)
	end
	local outputs = {}
	for i=1,small do
		local a,b = span(i)
		tree(a,b,expand and start-1 or finish+1)
		if not expand then add(finish,roots[i],WEST) end
	end
	for i=1,wanted do outputs[i] = endpoint(finish,expand and leaves[i] or roots[i]) end
	return outputs, finish
end

return count
