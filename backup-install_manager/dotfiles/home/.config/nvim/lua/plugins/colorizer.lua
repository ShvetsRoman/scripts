-- ============================================================
-- COLORIZER
-- Підсвічування кольорів у файлах конфігурації та коді
-- ============================================================

return {
	{
		"catgoose/nvim-colorizer.lua",

		-- Завантажувати під час відкриття файла.
		event = { "BufReadPre", "BufNewFile" },

		-- Використовувати актуальну версію.
		opts = {
			-- Підтримувати всі типи файлів.
			filetypes = { "*" },

			options = {
				-- Розпізнавання форматів кольорів.
				parsers = {
					hex = {
						default = true,
						enable = true,
					},

					rgb = {
						enable = true,
					},

					hsl = {
						enable = true,
					},

					css = {
						enable = true,
					},

					names = {
						enable = true,
					},
				},

				-- Відображення кольорів.
				display = {
					mode = {
						"background",
						-- "virtualtext",
					},

					-- virtualtext = {
					-- 	char = "■",
					-- 	position = "after",
					-- 	hl_mode = "foreground",
					-- },
				},
			},
		},
	},
}
