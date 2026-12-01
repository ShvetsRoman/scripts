-- NEOVIM
-- Персональна конфігурація Neovim 0.12

vim.g.mapleader = " "
vim.g.maplocalleader = "\\"

require("config.options")
require("config.filetypes")
require("config.lanmap")
require("config.keymaps")
require("config.autocmds")
require("config.lazy")

-- Єдина палітра для плаваючих вікон після завантаження Lazy.
require("config.float_appearance").setup()

require("config.folding")

-- >>> themes_manager >>>
vim.cmd.colorscheme("themes-manager-mcmojave-dark")
-- <<< themes_manager <<<

-- Прозорість: єдиний прапорець vim.g.transparent_background
-- і команда :Transparency on|off|toggle|status без перезапуску.
require("config.transparency").setup()
