-- ============================================================
-- BUFFERLINE
-- Панель відкритих файлів у стилі Kitty + Nordic
-- ============================================================

-- ============================================================
-- КОЛЬОРОВА ПАЛІТРА
-- ============================================================

local colors = {
	fill = "#242933",
	inactive = "#3B4252",
	active = "#5E81AC",
	fg = "#D8DEE9",
	active_fg = "#ECEFF4",
	muted = "#BAC3D0",
}

-- ============================================================
-- BUFFERLINE UI OVERRIDE
-- Видалення зайвих відступів без зміни файлів плагіна
-- ============================================================

local function setup_bufferline_override()
	local ui = require("bufferline.ui")

	-- Захист від повторного перевизначення.
	if ui._custom_spacing_override then
		return
	end

	local original_element = ui.element

	-- Перевірка сегмента, який містить лише пробіли.
	local function is_whitespace(segment)
		if not segment or type(segment.text) ~= "string" then
			return false
		end

		return segment.text:match("^%s+$") ~= nil
	end

	-- Перевизначення компонування вкладки.
	ui.element = function(current_state, element)
		local result = original_element(current_state, element)
		local original_component = result.component

		result.component = function(next_item)
			local original_parts = original_component(next_item)

			-- Створюємо власний список, не змінюючи оригінальний.
			local parts = {}

			for index, part in ipairs(original_parts) do
				parts[index] = part
			end

			-- ------------------------------------------------
			-- 1. Видалення початкових відступів
			-- ------------------------------------------------

			-- Перший сегмент — службовий обробник кліку.
			local index = 1

			if parts[index] and parts[index].attr and parts[index].attr.global then
				index = index + 1
			end

			-- Видаляємо індикаторний пробіл і лівий відступ.
			while parts[index] and is_whitespace(parts[index]) do
				table.remove(parts, index)
			end

			-- ------------------------------------------------
			-- 2. Видалення пробілу після назви файла
			-- ------------------------------------------------

			for part_index, part in ipairs(parts) do
				local id = part.attr and part.attr.__id

				if id == "name" then
					local next_part = parts[part_index + 1]

					if is_whitespace(next_part) then
						table.remove(parts, part_index + 1)
					end

					break
				end
			end

			return parts
		end

		return result
	end

	ui._custom_spacing_override = true
end

-- ============================================================
-- BUFFERLINE
-- ============================================================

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
				mode = "buffers",
				numbers = "none",
				diagnostics = "nvim_lsp",

				tab_size = 8,
				enforce_regular_tabs = false,

				separator_style = { "", "" },

				buffer_close_icon = "",

				indicator = {
					style = "none",
				},

				show_buffer_icons = true,
				show_buffer_close_icons = false,
				show_close_icon = false,

				always_show_bufferline = false,
				auto_toggle_bufferline = true,

				offsets = {},
			},

			highlights = {
				fill = {
					bg = colors.fill,
				},

				background = {
					fg = colors.muted,
					bg = colors.inactive,
					italic = false,
				},

				buffer = {
					fg = colors.muted,
					bg = colors.inactive,
					italic = false,
				},

				buffer_visible = {
					fg = colors.muted,
					bg = colors.inactive,
					italic = false,
				},

				buffer_selected = {
					fg = colors.active_fg,
					bg = colors.active,
					bold = true,
					italic = false,
				},

				separator = {
					fg = colors.inactive,
					bg = colors.inactive,
				},

				separator_selected = {
					fg = colors.active,
					bg = colors.active,
				},

				separator_visible = {
					fg = colors.inactive,
					bg = colors.inactive,
				},

				diagnostic = {
					bg = colors.inactive,
					italic = false,
				},

				diagnostic_selected = {
					bg = colors.active,
					italic = false,
				},

				diagnostic_visible = {
					bg = colors.inactive,
					italic = false,
				},

				modified = {
					bg = colors.inactive,
				},

				modified_selected = {
					bg = colors.active,
				},

				modified_visible = {
					bg = colors.inactive,
				},
			},
		},

		-- =================================================
		-- ВЛАСНЕ ПЕРЕВИЗНАЧЕННЯ
		-- =================================================

		config = function(_, opts)
			setup_bufferline_override()
			require("bufferline").setup(opts)
		end,

		-- =================================================
		-- ГАРЯЧІ КЛАВІШІ
		-- =================================================

		keys = {
			{
				"<S-Tab>",
				"<cmd>BufferLineCyclePrev<CR>",
				desc = "Попередній буфер",
			},

			{
				"<Tab>",
				"<cmd>BufferLineCycleNext<CR>",
				desc = "Наступний буфер",
			},

			{
				"<leader>bp",
				"<cmd>BufferLinePick<CR>",
				desc = "Вибрати буфер",
			},

			{
				"<leader>bc",
				"<cmd>bdelete<CR>",
				desc = "Закрити буфер",
			},

			{
				"<leader>x",
				"<cmd>bdelete<CR>",
				desc = "Закрити буфер",
			},
		},
	},
}
