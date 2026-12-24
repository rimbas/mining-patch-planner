local tested = false
script.on_nth_tick(11,function()
 if tested then return end
 tested=true
 local player=game.get_player(1)
 local s=game.create_surface("mpp-pole-check")
 s.request_to_generate_chunks({0,0},3)
 s.force_generate_chunk_requests()
 local area={{-40,-40},{80,80}}
 local tiles={}
 for x=-40,79 do for y=-40,79 do tiles[#tiles+1]={name="grass-1",position={x,y}} end end
 s.set_tiles(tiles,true,true,true)
 for _,v in pairs(s.find_entities_filtered{area=area}) do if v.valid then v.destroy() end end
 local choices=storage.players[1].choices
 local function check(name,miner,pole,quality,dir)
   local logistics=name:find("logistics")~=nil
   local label=table.concat({name,miner,pole,quality,dir}," ")
   log("POLECHECK "..label)
   local ore={}
   for x=1,35 do for y=1,28 do
     ore[#ore+1]=assert(s.create_entity{name="iron-ore",position={x+.5,y+.5},amount=1000})
   end end
   choices.miner_choice=miner
   choices.direction_choice=dir
   choices.layout_choice=name
   choices.pole_choice=pole
   choices.pole_quality_choice=quality
   choices.lamp_choice=algorithm.layouts[name].restrictions.lamp_available
   choices.belt_choice=logistics and "transport-belt" or "express-transport-belt"
   choices.logistics_choice="passive-provider-chest"
   choices.pipe_choice="pipe"
   choices.belt_merge_choice=false
   choices.force_pipe_placement_choice=false
   choices.display_lane_filling_choice=false
   choices.belt_planner_choice=false
   gui.show_interface(player)
   assert(choices.pole_choice==pole and choices.layout_choice==name and choices.miner_choice==miner,"Filtered selection "..choices.miner_choice.." "..choices.pole_choice)
   gui.hide_interface(player)
   choices.pole_quality_choice=quality
   local state,err=algorithm.on_player_selected_area{player_index=1,surface=s,entities=ore,area={{1,1},{36,29}}}
   assert(state,serpent.line(err))
   local layout=algorithm.layouts[name]
   for i=1,500 do
      local result=layout:tick(state)
      if result==false then break elseif result~=true then state._callback=result end
      assert(i<500)
   end
   for _,g in pairs(state._collected_ghosts) do assert(g.valid,"Overlapping ghosts") end
   local poles=s.find_entities_filtered{ghost_type="electric-pole"}
   local drills=s.find_entities_filtered{ghost_type="mining-drill"}
   local lamps=s.find_entities_filtered{ghost_type="lamp"}
   log("POLECOUNT "..#poles.." "..#drills.." "..#lamps)
   assert(#poles>0 and #poles==#state.builder_power_poles,"Missing poles")
   assert(#drills>0 and #drills==#state.best_attempt.miners,"Missing drills")
   local network
   for _,g in ipairs(poles) do
      assert(g.ghost_name==pole and g.quality.name==quality,"Unexpected pole")
      local _,real=g.revive{}
      assert(real)
   end
   for _,g in ipairs(drills) do
      local _,real=g.revive{}
      assert(real)
      network=network or real.electric_network_id
      assert(network and real.electric_network_id==network,"Disconnected drill "..serpent.line(real.position))
      local target=s.find_entities_filtered{type="entity-ghost",position=real.drop_position}
      local t=target[1] and target[1].ghost_type
      assert(logistics and t=="logistic-container" or not logistics and (t=="transport-belt" or t=="underground-belt"),"Drop at "..serpent.line(real.drop_position).." found "..tostring(t))
   end
   for _,g in ipairs(lamps) do
      local _,real=g.revive{}
      assert(real and real.electric_network_id==network,"Disconnected lamp")
   end
   for _,v in pairs(s.find_entities_filtered{area=area}) do if v.valid then v.destroy() end end
 end
 for _,name in ipairs{"logistics","compact","pipe","compact_logistics","super_compact","sparse","sparse_logistics"} do
   for _,miner in ipairs{"electric-mining-drill","big-mining-drill"} do
     for _,pole in ipairs{"substation","big-electric-pole","small-electric-pole","medium-electric-pole"} do
       for _,q in ipairs{"normal","uncommon","rare","epic","legendary"} do
         local unsupported = miner=="big-mining-drill" and q=="normal" and pole=="small-electric-pole"
            and (name=="compact_logistics" or name=="super_compact")
         if not unsupported then check(name,miner,pole,q,"west") end
       end
       if pole=="substation" or pole=="big-electric-pole" then
         for _,d in ipairs{"east","north","south"} do check(name,miner,pole,"normal",d) end
       end
     end
   end
 end
 log("MPPTEST passed")
end)
