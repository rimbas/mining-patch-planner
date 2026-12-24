local options = {}

local choices = {
	["mpp-drill-circuit-wire"] = {"off", "red", "green"},
	["mpp-preferred-ore"] = {"automatic", "iron-ore", "copper-ore", "coal", "stone", "uranium-ore"},
}
local channels = {"r", "g", "b"}
local lamp = "mpp-lamp-color"

local function number_field(parent, key, channel)
	local field = parent.add{
		type="textfield", name=channel or key, numeric=true,
		allow_decimal=false, allow_negative=false,
		tags={mpp_option=key, channel=channel},
		tooltip={"mod-setting-description."..key},
	}
	field.style.width = channel and 48 or 70
	return field
end

function options.create(section)
	local grid = section.add{type="table", name="mpp_options", column_count=2}
	for _, key in ipairs{
		"mpp-protect-buildings", "mpp-double-ended", "mpp-output-count", "mpp-output-balancer",
		"mpp-module-limit", "mpp-drill-circuit-wire", "mpp-patch-reader", "mpp-preferred-ore", lamp,
	} do
		local tooltip = {"mod-setting-description."..key}
		grid.add{type="label", caption={"mpp-options."..key}, tooltip=tooltip}
		if choices[key] then
			local items = {}
			for i, value in ipairs(choices[key]) do
				items[i] = {"string-mod-setting."..key.."-"..value}
			end
			local dropdown = grid.add{
				type="drop-down", name=key, items=items, tags={mpp_option=key}, tooltip=tooltip,
			}
			dropdown.style.width = 155
		elseif key == lamp then
			local row = grid.add{type="flow", name=key, direction="horizontal"}
			for _, channel in ipairs(channels) do
				number_field(row, key, channel).tooltip = {"mpp-options."..channel}
			end
		elseif key == "mpp-output-count" or key == "mpp-module-limit" then
			number_field(grid, key)
		else
			grid.add{type="checkbox", name=key, state=false, tags={mpp_option=key}, tooltip=tooltip}
		end
	end
end

function options.sync(player, changed)
	local data = storage.players[player.index]
	local section = data and data.gui.section.misc
	if not section or not section.valid or not section.mpp_options then return end
	local grid = section.mpp_options
	local settings = player.mod_settings
	for _, element in ipairs(grid.children) do
		local key = element.name
		if element.type ~= "label" and (not changed or key == changed) then
			local value = settings[key].value
			if choices[key] then
				for i, item in ipairs(choices[key]) do
					if value == item then element.selected_index = i end
				end
			elseif key == lamp then
				for _, channel in ipairs(channels) do
					local number = math.floor(value[channel]*255 + 0.5)
					if tonumber(element[channel].text) ~= number then element[channel].text = tostring(number) end
				end
			elseif element.type == "textfield" then
				if tonumber(element.text) ~= value then element.text = tostring(value) end
			else
				element.state = value
			end
		end
	end
	local simple = data.choices.layout_choice == "simple"
	grid["mpp-protect-buildings"].enabled = simple
	grid["mpp-double-ended"].enabled = simple
	grid["mpp-output-count"].enabled = simple
	grid["mpp-output-balancer"].enabled = simple
	grid["mpp-patch-reader"].enabled = settings["mpp-drill-circuit-wire"].value ~= "off"
end

function options.changed(event)
	local element = event.element
	local key = element.tags.mpp_option
	if not key then return end
	local player = game.get_player(event.player_index)
	local value
	if choices[key] then
		value = choices[key][element.selected_index]
		if not value then return end
	elseif element.type == "checkbox" then
		value = element.state
	else
		local maximum = key == lamp and 255 or key == "mpp-output-count" and 64 or 2147483647
		local number = math.min(maximum, math.max(0, tonumber(element.text) or 0))
		if element.text ~= "" and tonumber(element.text) ~= number then element.text = tostring(number) end
		if key == lamp then
			value = player.mod_settings[key].value
			value[element.tags.channel] = number / 255
		else
			value = number
		end
	end
	player.mod_settings[key] = {value=value}
	if key == "mpp-drill-circuit-wire" then options.sync(player, key) end
end

script.on_event({defines.events.on_gui_checked_state_changed, defines.events.on_gui_text_changed}, options.changed)
script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
	if event.player_index and event.setting:sub(1,4) == "mpp-" then
		options.sync(game.get_player(event.player_index), event.setting)
	end
end)

return options
