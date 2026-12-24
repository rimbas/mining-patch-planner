data:extend{
	{
		type="bool-setting", name="mpp-default-belt-planner",
		setting_type="runtime-per-user", default_value=false,
	},
	{
		type="bool-setting", name="mpp-default-belt-merge",
		setting_type="runtime-per-user", default_value=false,
	},
	{
		type="string-setting", name="mpp-planner-defaults",
		setting_type="runtime-per-user", default_value="", allow_blank=true, hidden=true,
	},
}
