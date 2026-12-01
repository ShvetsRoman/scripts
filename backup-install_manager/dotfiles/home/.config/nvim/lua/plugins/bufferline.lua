-- ============================================================
-- Bufferline — панель відкритих файлів
-- ============================================================

local colors = require("config.palette")

return {
	{
		"akinsho/bufferline.nvim",
		version = "*",

		dependencies = {
			"nvim-tree/nvim-web-devicons",
		},

		event = "VeryLazy",

		opts = {
			options = {
				-- Режим відображення відкритих буферів
				mode = "buffers",

				numbers = "none",

				-- Закриття буферів
				close_command = "bdelete! %d",
				right_mouse_command = "bdelete! %d",

				-- Індикатор активного буфера
				-- "underline" Підкреслення активної вкладки
				-- "icon" Вертикальна смужка-індикатор
				-- "none" Без додаткового індикатора
				indicator = {
					style = "underline",
				},

				-- Іконки
				buffer_close_icon = "",
				modified_icon = "●",
				close_icon = "",
				left_trunc_marker = "",
				right_trunc_marker = "",

				-- Компактні роздільники
				separator_style = { "", "" },
				tab_size = 8,

				-- Діагностика
				diagnostics = false,

				-- Відображення елементів
				show_buffer_icons = false,
				show_buffer_close_icons = false,
				show_close_icon = false,
				show_tab_indicators = false,
				show_duplicate_prefix = false,

				-- Поведінка
				persist_buffer_sort = true,
				move_wraps_at_ends = true,
				enforce_regular_tabs = false,
				always_show_bufferline = true,

				offsets = {},
			},

			-- Підсвічування активного індикатора
			highlights = {
				indicator_selected = {
					fg = colors.accent,
					-- У прозорому режимі не малюємо фон індикатора.
					bg = vim.g.transparent_background == true and "NONE" or colors.bg_deep,
					underline = true,
					sp = colors.accent,
				},
			},
		},

		keys = {
			-- Перемикання між буферами
			{
				"<S-h>",
				"<cmd>BufferLineCyclePrev<cr>",
				desc = "Попередній буфер",
			},
			{
				"<Tab>",
				"<cmd>BufferLineCyclePrev<cr>",
				desc = "Попередній буфер",
			},
			{
				"<S-l>",
				"<cmd>BufferLineCycleNext<cr>",
				desc = "Наступний буфер",
			},
			{
				"<S-Tab>",
				"<cmd>BufferLineCyclePrev<cr>",
				desc = "Попередній буфер",
			},

			-- Керування буферами
			{
				"<leader>bp",
				"<cmd>BufferLineTogglePin<cr>",
				desc = "Закріпити буфер",
			},
			{
				"<leader>bc",
				"<cmd>bdelete<cr>",
				desc = "Закрити буфер",
			},
			{
				"<leader>x",
				"<cmd>bdelete<cr>",
				desc = "Закрити буфер",
			},

			-- Перехід до буфера за номером
			{
				"<leader>b1",
				"<cmd>BufferLineGoToBuffer 1<cr>",
				desc = "Буфер 1",
			},
			{
				"<leader>b2",
				"<cmd>BufferLineGoToBuffer 2<cr>",
				desc = "Буфер 2",
			},
			{
				"<leader>b3",
				"<cmd>BufferLineGoToBuffer 3<cr>",
				desc = "Буфер 3",
			},
		},
	},
}
