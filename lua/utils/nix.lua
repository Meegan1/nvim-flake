-- Access to the values provided by the nix wrapper module.
--
-- The neovim wrapper derivation (nix-wrapper-modules) installs an "info
-- plugin" that exposes the module's settings to lua:
--   https://nix-community.github.io/nix-wrapper-modules/wrapperModules/neovim.html
--
-- This module wraps that API:
--   - `nix.cat(name)`    looks up a category in `settings.cats` (booleans,
--                        plus value categories like `colorscheme`). Accepts
--                        a dotted string or a list of keys.
--   - `nix.setting(...)` looks up any value in `settings` (variadic path).
--
-- When the config runs outside of the nix-wrapped build (plain nvim, or the
-- `unwrap-nvim` variant), the info plugin is absent or carries no categories,
-- and every lookup returns nil/false so plugins fall back to their
-- `for_cat.default`.
local M = {}

local ok, info = pcall(require, vim.g.nix_info_plugin_name or "nix-info")

local cats

local function load_cats()
	if cats == nil then
		cats = (ok and info(nil, "settings", "cats")) or false
	end
	return cats
end

-- True only when the running neovim was built by the wrapper module with
-- categories provided. Plugins are only managed by nix in that case.
M.isNix = ok and type(load_cats()) == "table" and next(load_cats()) ~= nil

--- Look up a category value.
--- `path` is a dotted string ("lsp", "colorscheme") or a list of keys
--- ({ "hydra" }). Returns `default` (nil) when missing or not under nix.
function M.cat(path, default)
	if not M.isNix then
		return default
	end

	local segments
	if type(path) == "table" then
		segments = path
	else
		segments = {}
		for segment in string.gmatch(tostring(path), "[^.]+") do
			segments[#segments + 1] = segment
		end
	end

	local value = load_cats()
	for _, segment in ipairs(segments) do
		if type(value) ~= "table" then
			return default
		end
		value = value[segment]
	end

	if value == nil then
		return default
	end
	return value
end

--- Look up a value from the wrapper module's `settings` (variadic path),
--- e.g. `nix.setting("options", "noice", "cmdline", "view")`.
function M.setting(...)
	if not ok then
		return nil
	end
	return info(nil, "settings", ...)
end

return M
