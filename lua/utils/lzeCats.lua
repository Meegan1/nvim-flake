local nix = require("utils.nix")

local M = {}

-- lze handler for nix wrapper-module categories
M.for_cat = {
	spec_field = "for_cat",
	set_lazy = false,
	modify = function(plugin)
		if type(plugin.for_cat) == "table" and plugin.for_cat.cat ~= nil then
			if nix.isNix then
				plugin.enabled = nix.cat(plugin.for_cat.cat) or false
			else
				plugin.enabled = plugin.for_cat.default
			end
		else
			plugin.enabled = nix.cat(plugin.for_cat) or false
		end
		return plugin
	end,
}

-- lze handler for nix category value matching
M.for_cat_value = {
	spec_field = "for_cat_value",
	set_lazy = false,
	modify = function(plugin)
		if plugin.for_cat == nil then
			return plugin
		end

		if plugin.for_cat_value == nil then
			return plugin
		end

		plugin.enabled = (nix.cat(plugin.for_cat) == plugin.for_cat_value)

		return plugin
	end,
}

return M
