package.loaded["mpp.mpp_util"]={directions=function()return 1,2,3,4 end}
local plan=require("mpp.wide_balancer").plan
local dx,dy={1,0,0,-1},{0,-1,1,0}
local function pos(x,y)return y*10000+x end
for n=5,64 do
 local inputs,cells,edges,indeg,ends={},{},{},{},{}
 local function add(x,y,d,k)
   for r=math.floor(y),math.ceil(y)do
      local p=pos(x,r)
      assert(not cells[p],"overlap "..x..","..r)
      cells[p]={x=x,y=r,d=d,k=k,y0=y}
   end
 end
 for i=1,n do inputs[i]={x_start=0,y=i,is_output=true};add(0,i,4,"source") end
 local outputs,left=plan(inputs,0,add)
 assert(#outputs==n)
 for i,b in ipairs(outputs)do
   assert(b.x_start==left and b.y==outputs[1].y+i-1)
   add(left-1,b.y,4,"sink");ends[pos(left-1,b.y)]=i
 end
 local count=0
 for p,c in pairs(cells)do
   count=count+1
   local x,y,d=c.x,c.y,c.d
   local function nextrow(r)
      local q=pos(x+dx[d],r+dy[d])
      local target=cells[q]
      assert(target and not (target.d+d==5),"missing or reverse connection "..x..","..r)
      return q
   end
   if c.k=="input" then
     local q=pos(x+dx[d]*2,y+dy[d]*2)
     assert(cells[q].k=="output" and cells[q].d==d)
     edges[p]={q};indeg[q]=(indeg[q] or 0)+1
   elseif c.k~="sink" then
     local q=nextrow(y)
     edges[p]={q};indeg[q]=(indeg[q] or 0)+1
     if c.k=="splitter" then edges[p][2]=nextrow(c.y0*2-y) end
   end
 end
 for p,c in pairs(cells)do
   assert((indeg[p] or 0)==(c.k=="source" and 0 or 1),"multiple feeders "..c.x..","..c.y)
 end
 local seen,queue={},{}
 local function push(p,mask)
   local old=seen[p] or 0
   if old|mask~=old then seen[p]=old|mask;queue[#queue+1]=p end
 end
 for i=1,n do push(pos(0,i),1<<(i-1)) end
 while #queue>0 do
   local p=table.remove(queue)
   if edges[p]then for _,q in pairs(edges[p])do push(q,seen[p]) end end
 end
 for p,i in pairs(ends)do assert(seen[p]==(1<<n)-1,"not reachable "..i) end
 if n%8==0 or n==33 then print(n.." wide "..count.." cells, width "..(-left)) end
end
print("PASS 5-64")
