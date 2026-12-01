-- ============================================================
-- Згенеровано themes_manager — не редагувати вручну
-- Тема: @THEME_LABEL@
-- ============================================================

-- themes_manager: скидає кеш Lua-модуля, щоб перегенерована палітра
-- завжди читалась знову (float_appearance та кольорові схеми її використовують).
package.loaded["config.palette"] = nil

return {
	bg = "@BG@",
	bg_alt = "@BG_ALT@",
	bg_deep = "@BG_DEEP@",
	surface = "@SURFACE@",
	surface_alt = "@SURFACE_ALT@",
	surface_high = "@SURFACE_HIGH@",
	overlay = "@OVERLAY@",
	border = "@BORDER@",
	muted = "@MUTED@",

	fg = "@FG@",
	fg_dim = "@FG_DIM@",
	fg_bright = "@FG_BRIGHT@",
	on_accent = "@ON_ACCENT@",

	selection = "@SELECTION_BG@",
	selection_fg = "@SELECTION_FG@",
	cursor = "@CURSOR@",

	accent = "@ACCENT@",
	accent_alt = "@ACCENT_ALT@",
	red = "@RED@",
	orange = "@ORANGE@",
	yellow = "@YELLOW@",
	green = "@GREEN@",
	cyan = "@CYAN@",
	blue = "@BLUE@",
	purple = "@PURPLE@",
	magenta = "@MAGENTA@",
	dark_blue = "@DARK_BLUE@",

	-- Похідні ролі для lualine, bufferline та інтерфейсу.
	status_bg = "@SURFACE@",
	panel = "@BG_DEEP@",
	selected = "@SELECTION_BG@",
	dark = "@BG_DEEP@",
	normal = "@ORANGE@",
	insert = "@GREEN@",
	visual = "@PURPLE@",
	replace = "@RED@",
	command = "@YELLOW@",
	location = "@ORANGE@",

	-- bufferline
	fill = "@BG@",
	inactive = "@SURFACE@",
	active = "@BLUE@",
	active_fg = "@FG_BRIGHT@",
}
