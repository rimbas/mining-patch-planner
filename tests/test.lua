local tested = false
script.on_nth_tick(11,function()
 if tested then return end
 tested=true
 local player=game.get_player(1)
 local s=game.create_surface("mpp-check")
 s.request_to_generate_chunks({0,0},3)
 s.force_generate_chunk_requests()
 local tiles={}
 for x=-48,80 do for y=-48,80 do tiles[#tiles+1]={name="grass-1",position={x,y}} end end
 s.set_tiles(tiles,true,true,true)
 for _,v in pairs(s.find_entities_filtered{area={{-48,-48},{80,80}}}) do if v.valid then v.destroy() end end
 local choices=storage.players[1].choices
 choices.pole_choice="substation"
 gui.show_interface(player)
 assert(choices.pole_choice=="substation","Substation was filtered")
 gui.hide_interface(player)
 local function check(dir,miner,w,h,pole,pipe,quality,layoutChoice,merge,mixed)
   local ore={}
   for x=1,w do for y=1,h do
     ore[#ore+1]=assert(s.create_entity{name=mixed and x<=12 and "copper-ore" or "iron-ore",position={x+.5,y+.5},amount=1000})
   end end
   choices.ore_filtering_choice=mixed or false
   player.mod_settings["mpp-preferred-ore"]={value="copper-ore"}
   player.mod_settings["mpp-lamp-color"]={value={r=0,g=1,b=0,a=1}}
   choices.miner_choice=miner
   choices.direction_choice=dir
   choices.pole_choice=pole
   choices.layout_choice=layoutChoice or "simple"
   choices.force_pipe_placement_choice=pipe or false
   choices.belt_merge_choice=merge or false
   choices.pole_quality_choice=quality or "normal"
   choices.lamp_choice=true
   choices.module_choice="speed-module"
   choices.belt_choice="express-transport-belt"
   player.mod_settings["mpp-module-limit"]={value=2}
   player.mod_settings["mpp-output-balancer"]={value=true}
   player.mod_settings["mpp-drill-circuit-wire"]={value="red"}
   local state,err=algorithm.on_player_selected_area{player_index=1,surface=s,entities=ore,area={{1,1},{w+1,h+1}}}
   assert(state,serpent.line(err))
   local layout=algorithm.layouts[state.layout_choice]
   for i=1,500 do
      local result=layout:tick(state)
      if result==false then break elseif result~=true then state._callback=result end
      assert(i<500)
   end
   local miners,poles,splitters,lamps={},{},0,0
   for _,g in pairs(s.find_entities_filtered{type="entity-ghost"}) do
      if g.ghost_type=="mining-drill" then miners[#miners+1]=g
      elseif g.ghost_type=="electric-pole" then poles[#poles+1]=g
      elseif g.ghost_type=="splitter" then splitters=splitters+1
      elseif g.ghost_type=="lamp" then lamps=lamps+1 assert(g.tags.mpp_lamp_color.g==1) end
   end
   log("MPPTEST "..choices.layout_choice.." "..dir.." "..miner.." "..#miners.."/"..#state.builder_miners.." poles "..#poles.."/"..#state.builder_power_poles.." belts "..#state.belts.." splitters "..splitters.." lamps "..lamps)
   assert(#miners==#state.builder_miners and #miners>0 and #poles==#state.builder_power_poles and #poles>0)
   local connected={[poles[1]]=true}
   for i=1,#poles do
      for _,p in pairs(poles) do
         if connected[p] then
            for _,other in pairs(poles) do
               local a,b=p.position,other.position
               if (a.x-b.x)^2+(a.y-b.y)^2<=state.pole.wire^2 then connected[other]=true end
            end
         end
      end
   end
   assert(table_size(connected)==#poles,"Split power network")
   for _,g in pairs(state._collected_ghosts) do assert(g.valid,"Overlapping ghosts") end
   assert(#state._collected_ghosts == #state.builder_miners+#state.builder_power_poles+#(state.builder_pipes or {})+#(state.builder_lamps or {})+#(state.builder_belts or {}),"Missing ghosts")
   for _,m in pairs(miners) do
      if mixed then
         assert(state.ore_filtering_selected=="copper-ore")
         assert(m.position.x+2.5<=13,"Mixed drill at "..serpent.line(m.position))
      end
      local powered=false
      for _,p in pairs(poles) do
         local reach=state.pole.radius + state.miner.size/2
         if math.abs(p.position.x-m.position.x)<reach and math.abs(p.position.y-m.position.y)<reach then powered=true end
      end
      assert(powered,"No power "..serpent.line(m.position))
      if #miners>1 then assert(m.get_wire_connector(defines.wire_connector_id.circuit_red,false).connection_count>0) end
      assert(#m.insert_plan[1].items.in_inventory==2)
   end
   for _,g in pairs(s.find_entities_filtered{ghost_type="lamp"}) do
      local _,real=g.revive{raise_revive=true}
      assert(real.color.g==1 and real.color.r==0 and real.color.b==0)
      real.destroy()
   end
   for _,v in pairs(s.find_entities_filtered{type={"entity-ghost","resource"}}) do v.destroy() end
 end
 for _,d in ipairs{"north","east","south","west"} do
   check(d,"electric-mining-drill",35,28,"substation",false,nil,"simple",false,true)
   check(d,"big-mining-drill",50,46,"medium-electric-pole",false,nil,"super_compact")
   check(d,"electric-mining-drill",35,28,"substation")
   check(d,"big-mining-drill",45,32,"substation")
   check(d,"electric-mining-drill",27,32,"substation",true,"legendary")
   check(d,"big-mining-drill",39,44,"substation",true,"normal","simple",true)
 end
 check("north","electric-mining-drill",57,68,"substation",false)
 check("north","electric-mining-drill",8,8,"substation")
 check("north","electric-mining-drill",22,28,"medium-electric-pole")
 log("MPPTEST passed")
end)
