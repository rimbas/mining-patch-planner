data:extend{
	{
		type = "bool-setting",
		name = "mpp-patch-reader",
		setting_type = "runtime-per-user",
		default_value = false,
	},
	{
		type = "string-setting",
		name = "mpp-drill-circuit-wire",
		setting_type = "runtime-per-user",
		allowed_values = {"off", "red", "green"},
		default_value = "off",
	},
}
