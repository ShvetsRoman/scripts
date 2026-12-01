-- ============================================================
-- YAZI
-- Інтеграція файлового менеджера Yazi у Neovim
-- ============================================================

return {
	{
		"mikavilpas/yazi.nvim",

		-- Використовувати останню стабільну версію.
		version = "*",

		-- Завантажувати після основного запуску.
		event = "VeryLazy",

		dependencies = {
			{
				"nvim-lua/plenary.nvim",
				lazy = true,
			},
		},

		-- ====================================================
		-- ГАРЯЧІ КЛАВІШІ
		-- ====================================================

		keys = {
			-- Відкрити Yazi в каталозі поточного файла.
			{
				"<leader>y",
				"<cmd>Yazi<cr>",
				mode = { "n", "v" },
				desc = "Відкрити Yazi",
			},

			-- Відкрити Yazi в робочому каталозі Neovim.
			{
				"<leader>Y",
				"<cmd>Yazi cwd<cr>",
				desc = "Yazi: робочий каталог",
			},

			-- Відновити попередню сесію Yazi.
			{
				"<C-Up>",
				"<cmd>Yazi toggle<cr>",
				desc = "Yazi: відновити сесію",
			},
		},

		-- ====================================================
		-- НАЛАШТУВАННЯ
		-- ====================================================

		opts = {
			-- Не замінювати стандартний NetRW.
			open_for_directories = false,

			-- Не змінювати cwd Neovim після закриття Yazi.
			change_neovim_cwd_on_close = false,

			-- Масштаб плаваючого вікна.
			floating_window_scaling_factor = 0.90,

			-- Заокруглена рамка.
			yazi_floating_window_border = "rounded",

			-- Прозорість вікна як у самого Neovim.
			yazi_floating_window_winblend = vim.o.winblend,

			-- Підсвічувати відкриті буфери.
			highlight_hovered_buffers_in_same_directory = true,

			-- Гарячі клавіші Yazi.
			keymaps = {
				-- Показати довідку.
				show_help = "<F1>",

				-- Відкрити файл у вертикальному розділенні.
				open_file_in_vertical_split = "<C-v>",

				-- Відкрити файл у горизонтальному розділенні.
				open_file_in_horizontal_split = "<C-x>",

				-- Відкрити файл у новій вкладці.
				open_file_in_tab = "<C-t>",

				-- Перемикатися між відкритими буферами.
				cycle_open_buffers = "<Tab>",

				-- Відправити вибрані файли у Quickfix.
				send_to_quickfix_list = "<C-q>",

				-- Змінити робочий каталог Neovim.
				change_working_directory = "<C-\\>",

				-- Відкрити файл і вибрати вікно.
				open_and_pick_window = "<C-o>",

				-- Копіювати відносний шлях.
				copy_relative_path_to_selected_files = "<C-y>",
			},

			-- ====================================================
			-- ІНТЕГРАЦІЯ З SNACKS
			-- ====================================================

			integrations = {
				-- Додати копіювання відносного шляху
				-- до дій Snacks Picker.
				picker_add_copy_relative_path_action = "snacks.picker",
			},
		},
	},
}
