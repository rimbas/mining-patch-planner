local count = require("mpp.output_count")
local EAST, NORTH, SOUTH, WEST = require("mpp.mpp_util").directions()
local wide = {}

-- One empty row between feeds gives each crossing room to pass above its
-- neighbour. Coordinates run west. The caller handles rotation and mirroring.
function wide.plan(inputs, start, add)
	local n, size = #inputs, 1
	while size < n do size = size * 2 end
	local spare = size - n
	local rows = {}
	for i=1,n do rows[i] = inputs[1].y + 2*(i-1) end
	local _, edge = count.route(inputs, rows, start, add)
	local top = rows[1] - 2*spare
	local x = edge-1

	local function cross(y)
		-- The upper feed dives under the lower feed, then turns south.
		add(x,y,WEST,"input")
		add(x-2,y,WEST,"output")
		add(x-3,y,SOUTH)
		add(x-3,y+1,SOUTH)
		add(x-3,y+2,WEST)
		add(x-4,y+2,WEST)
		add(x,y+2,WEST)
		for j=y+2,y,-1 do add(x-1,j,NORTH) end
		for i=1,3 do add(x-i,y-1,WEST) end
		add(x-4,y-1,SOUTH)
		add(x-4,y,WEST)
	end

	-- At each stage interleave equal-sized groups, then mix adjacent
	-- pairs. After log2(size) stages every outlet sees every input.
	local half = 1
	while half < size do
		for step=1,half-1 do
			for base=0,size-1,2*half do
				for j=0,2*half-1 do
					local y = top + 2*(base+j)
					if j < half-step or j >= half+step then
						for k=0,4 do add(x-k,y,WEST) end
					elseif (j-half+step)%2 == 0 then
						cross(y)
					end
				end
			end
			x = x-5
		end
		for i=0,size-1,2 do
			local y = top+2*i
			add(x,y,WEST)
			add(x,y+2,NORTH)
			add(x,y+1,WEST)
			add(x-1,y+0.5,WEST,"splitter")
			add(x-2,y,WEST)
			add(x-2,y+1,SOUTH)
			add(x-2,y+2,WEST)
		end
		x = x-3
		half = half*2
	end

	-- Return unused shares to spare inputs. Nested turns keep the loops
	-- independent and leave all real inputs and outputs unobstructed.
	for i=0,spare-1 do
		local y, above = top+2*i, top-2-i
		local left, right = x-i, edge+i
		for col=x,left+1,-1 do add(col,y,WEST) end
		for row=y,above+1,-1 do add(left,row,NORTH) end
		for col=left,right-1 do add(col,above,EAST) end
		for row=above,y-1 do add(right,row,SOUTH) end
		for col=right,edge,-1 do add(col,y,WEST) end
	end
	local outlets = {}
	for i,y in ipairs(rows) do outlets[i] = {x_start=x+1, y=y, is_output=true} end
	return count.pack(outlets,x+1,add)
end

return wide
