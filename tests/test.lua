local planner_options=require("gui.options")
local tested = false
script.on_nth_tick(11,function()
 if tested then return end
 tested=true
 local player=game.get_player(1)
 local s=game.create_surface("mpp-check")
 s.request_to_generate_chunks({0,0},4)
 s.force_generate_chunk_requests()
 local tiles={}
 for x=-80,115 do for y=-80,115 do tiles[#tiles+1]={name="grass-1",position={x,y}} end end
 s.set_tiles(tiles,true,true,true)
 for _,v in pairs(s.find_entities_filtered{area={{-80,-80},{115,115}}}) do if v.valid then v.destroy() end end
 local choices=storage.players[1].choices
 choices.pole_choice="big-electric-pole"
 gui.show_interface(player)
 assert(choices.pole_choice=="big-electric-pole","Big pole was filtered")
 local options=planner_options
 local controls=storage.players[1].gui.section.misc.mpp_options
 local function change(element,property,value)
    element[property]=value
    options.changed{element=element,player_index=1}
 end
 change(controls["mpp-double-ended"],"state",true)
 assert(controls["mpp-output-count"].enabled and controls["mpp-output-balancer"].enabled)
 change(controls["mpp-double-ended"],"state",false)
 assert(controls["mpp-output-count"].enabled)
 change(controls["mpp-output-count"],"text","77")
 assert(player.mod_settings["mpp-output-count"].value==64)
 change(controls["mpp-drill-circuit-wire"],"selected_index",3)
 assert(player.mod_settings["mpp-drill-circuit-wire"].value=="green")
 change(controls["mpp-lamp-color"].b,"text","0")
 assert(player.mod_settings["mpp-lamp-color"].value.b==0)
 gui.hide_interface(player)
 choices.pole_choice="substation"
 gui.show_interface(player)
 assert(choices.pole_choice=="substation","Substation was filtered")
 local body=player.gui.screen.mpp_settings_frame.mpp_settings_scroll
 assert(body.style.maximal_height==math.max(100,math.floor(player.display_resolution.height/player.display_scale)-140))
 gui.hide_interface(player)
 choices.belt_merge_choice=true
 choices.display_lane_filling_choice=false
 conf.save_defaults(player,false)
 choices.pole_choice="small-electric-pole"
 choices.belt_merge_choice=false
 choices.display_lane_filling_choice=true
 storage.players[1].pending_defaults=true
 gui.show_interface(player)
 assert(choices.pole_choice=="substation" and choices.belt_merge_choice and not choices.display_lane_filling_choice)
 conf.save_defaults(player,true)
 assert(choices.belt_merge_choice and player.mod_settings["mpp-planner-defaults"].value=="")
 gui.hide_interface(player)
 local function check(dir,miner,w,h,pole,pipe,quality,layoutChoice,merge,mixed,dual,wanted)
   local ore={}
   for x=1,w do for y=1,h do
     ore[#ore+1]=assert(s.create_entity{name=mixed and x<=12 and "copper-ore" or "iron-ore",position={x+.5,y+.5},amount=1000})
   end end
   choices.ore_filtering_choice=mixed or false
   player.mod_settings["mpp-preferred-ore"]={value="copper-ore"}
   player.mod_settings["mpp-lamp-color"]={value={r=0,g=1,b=0,a=1}}
   choices.display_lane_filling_choice=true
   player.mod_settings["mpp-double-ended"]={value=dual or false}
   player.mod_settings["mpp-output-count"]={value=wanted or 0}
   player.mod_settings["mpp-patch-reader"]={value=dual or false}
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
   if wanted and not dual then
      assert(#state.belts==wanted and state.belt_count==wanted,"Incorrect output count")
      for i,row in ipairs(state.belts) do
         assert(row.x_start==state.belts[1].x_start and row.y==state.belts[1].y+i-1,"Output spacing")
      end
   end
   if dual then
      local readers=0
      for _,m in ipairs(miners) do
         local b=m.get_control_behavior()
         if b and b.circuit_read_resources then
            assert(b.resource_read_mode==defines.control_behavior.mining_drill.resource_read_mode.entire_patch)
            readers=readers+1
         end
      end
      assert(readers==1,"Patch reader count "..readers)
      local count,reverse=0,0
      for _,row in ipairs(state.dual_outputs) do
         count=count+#(row.lane1 or {})+#(row.lane2 or {})
         if row.reverse then reverse=reverse+1 end
         assert((row.x_start>row.x2)==row.reverse)
      end
      assert(count==#miners and reverse>0 and splitters>0)
      assert(state.balanced_outputs and #state.belts==(wanted and wanted*2 or #state.dual_outputs))
      assert(state.belts[#state.belts].reverse and not state.belts[1].reverse)
      local fwd,back=0,0
      for _,g in pairs(s.find_entities_filtered{ghost_type="transport-belt"}) do
         if g.direction==defines.direction[dir] then fwd=fwd+1
         elseif g.direction==(defines.direction[dir]+8)%16 then back=back+1
         end
      end
      assert(fwd>0 and back>0)
   end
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
   if pole=="big-electric-pole" or quality then
      log("QPOLE "..pole.." "..(quality or "normal").." "..miner.." "..#poles)
      local built={}
      local network
      for _,g in ipairs(poles) do
         assert(g.ghost_name==pole and g.quality.name==(quality or "normal"))
         local _,real=g.revive{}
         built[#built+1]=assert(real)
      end
      for _,g in ipairs(miners) do
         local _,real=g.revive{}
         built[#built+1]=assert(real)
         network=network or real.electric_network_id
         assert(network and real.electric_network_id==network,"Disconnected big pole "..serpent.line(real.position).." "..tostring(network).." "..tostring(real.electric_network_id))
      end
      for _,g in pairs(s.find_entities_filtered{ghost_type="lamp"}) do
         local _,real=g.revive{raise_revive=true}
         assert(real.electric_network_id==network,"Disconnected lamp")
         assert(real.color.g==1 and real.color.r==0 and real.color.b==0)
         real.destroy()
      end
      for _,real in ipairs(built) do real.destroy() end
   end
   for _,g in pairs(s.find_entities_filtered{ghost_type="lamp"}) do
      local _,real=g.revive{raise_revive=true}
      assert(real.color.g==1 and real.color.r==0 and real.color.b==0)
      real.destroy()
   end
   for _,v in pairs(s.find_entities_filtered{type={"entity-ghost","resource"}}) do v.destroy() end
 end
 for _,d in ipairs{"north","east","south","west"} do
   check(d,"electric-mining-drill",35,28,"big-electric-pole",true)
   check(d,"big-mining-drill",39,44,"big-electric-pole",true)
   check(d,"electric-mining-drill",8,8,"big-electric-pole",false)
   for _,count in ipairs{1,2,4,6} do
      check(d,"electric-mining-drill",35,28,"substation",false,nil,"simple",false,false,false,count)
   end
   check(d,"electric-mining-drill",35,28,"substation",true,nil,"simple",true,false,true)
   check(d,"electric-mining-drill",35,28,"substation",false,nil,"simple",false,false,true,5)
   check(d,"big-mining-drill",39,44,"substation",true,nil,"simple",true,false,true)
   check(d,"electric-mining-drill",35,28,"substation",false,nil,"simple",false,true)
   check(d,"big-mining-drill",50,46,"medium-electric-pole",false,nil,"super_compact")
   check(d,"electric-mining-drill",35,28,"substation")
   check(d,"big-mining-drill",45,32,"substation")
   check(d,"electric-mining-drill",27,32,"substation",true,"legendary")
   check(d,"big-mining-drill",39,44,"substation",true,"normal","simple",true)
 end
 for _,pole in ipairs{"big-electric-pole","substation","medium-electric-pole","small-electric-pole"} do
   for _,quality in ipairs{"normal","uncommon","rare","epic","legendary"} do
     for _,miner in ipairs{"electric-mining-drill","big-mining-drill"} do
       check("west",miner,42,38,pole,false,quality)
     end
   end
 end
 check("east","electric-mining-drill",57,68,"big-electric-pole",false,"legendary")
 check("south","electric-mining-drill",57,68,"big-electric-pole",false)
 check("north","electric-mining-drill",57,68,"substation",false)
 check("north","electric-mining-drill",8,8,"substation")
 check("north","electric-mining-drill",22,28,"medium-electric-pole")
 -- Protect existing structures, including the previous plan, in each rotation.
 player.mod_settings["mpp-protect-buildings"]={value=true}
 player.mod_settings["mpp-output-count"]={value=0}
 player.mod_settings["mpp-output-balancer"]={value=false}
 choices.layout_choice,choices.miner_choice="simple","electric-mining-drill"
 choices.pole_choice,choices.belt_choice="medium-electric-pole","express-transport-belt"
 choices.belt_merge_choice,choices.ore_filtering_choice=false,false
 choices.deconstruction_choice,choices.force_pipe_placement_choice=false,false
 for _,dir in ipairs{"north","east","south","west"} do
   choices.direction_choice=dir
   player.mod_settings["mpp-double-ended"]={value=dir=="east" or dir=="south"}
   local ore={}
   for x=1,36 do for y=1,28 do
     ore[#ore+1]=assert(s.create_entity{name="iron-ore",position={x+.5,y+.5},amount=1000})
   end end
   local port=assert(s.create_entity{name="roboport",position={10,10},force=player.force})
   local ghost=assert(s.create_entity{name="entity-ghost",inner_name="roboport",position={28,18},force=player.force})
   local protected={port,ghost}
   for y=1,29,2 do
     protected[#protected+1]=assert(s.create_entity{name="straight-rail",position={19,y},force=player.force})
   end
   local state,err=algorithm.on_player_selected_area{player_index=1,surface=s,entities=ore,area={{1,1},{37,29}}}
   assert(state,serpent.line(err))
   state._previous_state={_collected_ghosts={ghost}}
   for i=1,500 do
      local result=algorithm.layouts.simple:tick(state)
      if result==false then break elseif result~=true then state._callback=result end
      assert(i<500)
   end
   for _,entity in ipairs(protected) do
      assert(entity.valid and not entity.to_be_deconstructed(player.force),"Existing entity removed")
   end
   local miners=s.find_entities_filtered{ghost_type="mining-drill"}
   assert(#miners>0 and #miners==#state.builder_miners,"Drill blocked by building")
   for _,m in ipairs(miners) do
      local p=m.position
      assert(math.abs(p.x-19)>2.2,"Drill on rail")
      for _,b in ipairs{port,ghost} do
         assert(math.abs(p.x-b.position.x)>3 or math.abs(p.y-b.position.y)>3,"Drill on roboport")
      end
   end
   local ends=s.count_entities_filtered{ghost_type="underground-belt"}
   if dir=="west" then assert(ends>=2,"Missing underground rail crossing") end
   log("MPPTEST protected "..dir.." "..#miners.." drills "..ends.." underground ends")
   for _,v in pairs(s.find_entities_filtered{type={"entity-ghost","resource","straight-rail","roboport"}}) do v.destroy() end
 end
 player.mod_settings["mpp-protect-buildings"]={value=false}

 log("MPPTEST passed")
end)
