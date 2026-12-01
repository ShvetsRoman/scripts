-- ============================================================
-- Згенеровано themes_manager — не редагувати вручну
-- Тема: McMojave Dark
-- ============================================================

-- themes_manager: скидає кеш Lua-модуля, щоб перегенерована палітра
-- завжди читалась знову (float_appearance та кольорові схеми її використовують).
package.loaded["config.palette"] = nil

return {
	bg = "#252629",
	bg_alt = "#222326",
	bg_deep = "#202124",
	surface = "#292A2E",
	surface_alt = "#303136",
	surface_high = "#393A40",
	overlay = "#3A3D43",
	border = "#48494F",
	muted = "#A6A7AC",

	fg = "#E6E6E8",
	fg_dim = "#C3C4C9",
	fg_bright = "#F2F3F5",
	on_accent = "#FFFFFF",

	selection = "#244A70",
	selection_fg = "#D8E9FF",
	cursor = "#5E9FE8",

	accent = "#5E9FE8",
	accent_alt = "#91B8D8",
	red = "#F07178",
	orange = "#F0A878",
	yellow = "#E8C57B",
	green = "#8FD18F",
	cyan = "#91B8D8",
	blue = "#5E9FE8",
	purple = "#C29AE0",
	magenta = "#E39AC0",
	dark_blue = "#244A70",

	-- Похідні ролі для lualine, bufferline та інтерфейсу.
	status_bg = "#292A2E",
	panel = "#202124",
	selected = "#244A70",
	dark = "#202124",
	normal = "#F0A878",
	insert = "#8FD18F",
	visual = "#C29AE0",
	replace = "#F07178",
	command = "#E8C57B",
	location = "#F0A878",

	-- bufferline
	fill = "#252629",
	inactive = "#292A2E",
	active = "#5E9FE8",
	active_fg = "#F2F3F5",
}
