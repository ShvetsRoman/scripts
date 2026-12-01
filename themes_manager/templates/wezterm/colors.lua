-- ============================================================
-- Згенеровано themes_manager — не редагувати вручну
-- Тема: @THEME_LABEL@
-- ============================================================

return {
	foreground = "@FG@",
	background = "@BG@",

	cursor_bg = "@CURSOR@",
	cursor_fg = "@CURSOR_TEXT@",
	cursor_border = "@CURSOR@",

	selection_fg = "@SELECTION_FG@",
	selection_bg = "@SELECTION_BG@",

	scrollbar_thumb = "@OVERLAY@",
	split = "@BORDER@",
	compose_cursor = "@ACCENT@",

	ansi = {
		"@ANSI_BLACK@",
		"@ANSI_RED@",
		"@ANSI_GREEN@",
		"@ANSI_YELLOW@",
		"@ANSI_BLUE@",
		"@ANSI_MAGENTA@",
		"@ANSI_CYAN@",
		"@ANSI_WHITE@",
	},

	brights = {
		"@ANSI_BRIGHT_BLACK@",
		"@ANSI_BRIGHT_RED@",
		"@ANSI_BRIGHT_GREEN@",
		"@ANSI_BRIGHT_YELLOW@",
		"@ANSI_BRIGHT_BLUE@",
		"@ANSI_BRIGHT_MAGENTA@",
		"@ANSI_BRIGHT_CYAN@",
		"@ANSI_BRIGHT_WHITE@",
	},

	tab_bar = {
		background = "@BG_ALT@",
		active_tab = {
			bg_color = "@TAB_ACTIVE_BG@",
			fg_color = "@TAB_ACTIVE_FG@",
			intensity = "Bold",
		},
		inactive_tab = {
			bg_color = "@TAB_INACTIVE_BG@",
			fg_color = "@TAB_INACTIVE_FG@",
		},
		inactive_tab_hover = {
			bg_color = "@TAB_INACTIVE_HOVER_BG@",
			fg_color = "@TAB_INACTIVE_HOVER_FG@",
			italic = true,
		},
		new_tab = {
			bg_color = "@TAB_INACTIVE_BG@",
			fg_color = "@TAB_INACTIVE_FG@",
		},
		new_tab_hover = {
			bg_color = "@TAB_INACTIVE_HOVER_BG@",
			fg_color = "@TAB_INACTIVE_HOVER_FG@",
			italic = true,
		},
	},
}
