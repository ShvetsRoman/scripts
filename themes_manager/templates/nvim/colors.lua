-- ============================================================
-- Згенеровано themes_manager — не редагувати вручну
-- Тема: @THEME_LABEL@
-- ============================================================

local p = require("config.palette")

vim.cmd("hi clear")
if vim.fn.exists("syntax_on") == 1 then
	vim.cmd("syntax reset")
end

vim.o.background = "@THEME_MODE@"
vim.g.colors_name = "themes-manager-@THEME_SLUG@"

-- ------------------------------------------------------------
-- Прозорість — єдиний перемикач для редактора й усіх плагінів.
-- Якщо вона увімкнена для Neovim, фони «полотен» стають NONE;
-- якщо ні, використовуються кольори палітри (як у редакторі).
-- ------------------------------------------------------------
local transparent = vim.g.transparent_background == true

-- Семантичні виділення, чий фон несе сенс і зберігається завжди.
local keep_bg = {
	Cursor = true,
	lCursor = true,
	CursorIM = true,
	TermCursor = true,
	Visual = true,
	VisualNOS = true,
	Search = true,
	IncSearch = true,
	CurSearch = true,
	Substitute = true,
	MatchParen = true,
	QuickFixLine = true,
	PmenuSel = true,
	PmenuKindSel = true,
	PmenuExtraSel = true,
	TelescopeSelection = true,
	Todo = true,
	DiffAdd = true,
	DiffChange = true,
	DiffDelete = true,
	DiffText = true,
	LspReferenceText = true,
	LspReferenceRead = true,
	LspReferenceWrite = true,
	CursorLine = true,
	CursorColumn = true,
	ColorColumn = true,
	MiniStatuslineModeNormal = true,
	MiniStatuslineModeInsert = true,
	MiniStatuslineModeVisual = true,
	MiniStatuslineModeReplace = true,
	MiniStatuslineModeCommand = true,
	MiniStatuslineModeOther = true,
}

local set = function(group, opts)
	if transparent and opts.bg and not keep_bg[group] then
		opts = vim.tbl_extend("force", opts, { bg = "NONE" })
	end
	vim.api.nvim_set_hl(0, group, opts)
end

-- ------------------------------------------------------------
-- Непрозорий фон редактора.
--
-- kitty (і подібні термінали) роблять клітинку прозорою, якщо її
-- фон ТОЧНО збігається з фоном термінала. Оскільки themes_manager
-- задає однаковий @BG@ і терміналу, і Neovim, у режимі off фон
-- просвічував. Тому зсуваємо кожен канал на 1/255 — на око це
-- непомітно, але збігу з фоном термінала вже немає.
-- ------------------------------------------------------------
local function opaque_bg(hex)
	if transparent then
		return hex
	end

	local r = tonumber(hex:sub(2, 3), 16)
	local g = tonumber(hex:sub(4, 5), 16)
	local b = tonumber(hex:sub(6, 7), 16)
	if not (r and g and b) then
		return hex
	end

	-- Зсуваємо канал, який ще можна збільшити без переповнення.
	if r < 255 then
		r = r + 1
	elseif g < 255 then
		g = g + 1
	elseif b < 255 then
		b = b + 1
	else
		r = r - 1
	end

	return string.format("#%02X%02X%02X", r, g, b)
end

-- Фон «полотна» редактора: у прозорому режимі NONE, у непрозорому —
-- колір палітри, зсунутий на 1, щоб термінал не робив його прозорим.
local editor_bg = transparent and "NONE" or opaque_bg(p.bg)

-- ------------------------------------------------------------
-- Редактор
-- ------------------------------------------------------------

set("Normal", { fg = p.fg, bg = editor_bg })
set("NormalNC", { fg = p.fg, bg = editor_bg })
set("NormalFloat", { fg = p.fg, bg = p.surface })
set("FloatBorder", { fg = p.border, bg = p.surface })
set("FloatTitle", { fg = p.accent, bg = p.surface, bold = true })
set("Cursor", { fg = p.on_accent, bg = p.cursor })
set("lCursor", { fg = p.on_accent, bg = p.cursor })
set("CursorIM", { fg = p.on_accent, bg = p.cursor })
set("TermCursor", { fg = p.on_accent, bg = p.cursor })
set("CursorLine", { bg = p.bg_alt })
set("CursorColumn", { bg = p.bg_alt })
set("ColorColumn", { bg = p.bg_alt })
set("CursorLineNr", { fg = p.accent, bg = p.bg_alt, bold = true })
set("LineNr", { fg = p.muted })
set("LineNrAbove", { fg = p.muted })
set("LineNrBelow", { fg = p.muted })
set("SignColumn", { fg = p.muted, bg = editor_bg })
set("FoldColumn", { fg = p.muted, bg = editor_bg })
set("Folded", { fg = p.fg_dim, bg = p.surface })
set("Visual", { fg = p.selection_fg, bg = p.selection })
set("VisualNOS", { fg = p.selection_fg, bg = p.selection })
set("Search", { fg = p.on_accent, bg = p.yellow })
set("IncSearch", { fg = p.on_accent, bg = p.orange })
set("CurSearch", { fg = p.on_accent, bg = p.orange })
set("Substitute", { fg = p.on_accent, bg = p.red })
set("MatchParen", { fg = p.accent, bg = p.surface_alt, bold = true })
set("Pmenu", { fg = p.fg, bg = p.surface })
set("PmenuSel", { fg = p.on_accent, bg = p.accent, bold = true })
set("PmenuKind", { fg = p.blue, bg = p.surface })
set("PmenuKindSel", { fg = p.on_accent, bg = p.accent })
set("PmenuExtra", { fg = p.muted, bg = p.surface })
set("PmenuExtraSel", { fg = p.on_accent, bg = p.accent })
set("PmenuSbar", { bg = p.surface_alt })
set("PmenuThumb", { bg = p.overlay })
set("StatusLine", { fg = p.fg, bg = p.surface_alt })
set("StatusLineNC", { fg = p.muted, bg = p.surface })
set("StatusLineTerm", { fg = p.fg, bg = p.surface_alt })
set("StatusLineTermNC", { fg = p.muted, bg = p.surface })
set("TabLine", { fg = p.muted, bg = p.surface })
set("TabLineFill", { bg = editor_bg })
set("TabLineSel", { fg = p.fg_bright, bg = p.surface_alt, bold = true })
set("WinSeparator", { fg = p.border, bg = editor_bg })
set("VertSplit", { fg = p.border, bg = editor_bg })
set("WinBar", { fg = p.fg, bg = editor_bg })
set("WinBarNC", { fg = p.muted, bg = editor_bg })
set("QuickFixLine", { fg = p.on_accent, bg = p.accent })
set("Directory", { fg = p.blue, bold = true })
set("Title", { fg = p.accent, bold = true })
set("NonText", { fg = p.overlay })
set("EndOfBuffer", { fg = p.bg })
set("SpecialKey", { fg = p.overlay })
set("Whitespace", { fg = p.overlay })
set("Conceal", { fg = p.muted })
set("ModeMsg", { fg = p.green, bold = true })
set("MoreMsg", { fg = p.green })
set("Question", { fg = p.green })
set("ErrorMsg", { fg = p.red, bold = true })
set("WarningMsg", { fg = p.yellow })
set("MsgArea", { fg = p.fg, bg = editor_bg })
set("MsgSeparator", { fg = p.border, bg = editor_bg })
set("SpellBad", { undercurl = true, sp = p.red })
set("SpellCap", { undercurl = true, sp = p.yellow })
set("SpellLocal", { undercurl = true, sp = p.cyan })
set("SpellRare", { undercurl = true, sp = p.purple })

-- ------------------------------------------------------------
-- Синтаксис
-- ------------------------------------------------------------

set("Comment", { fg = p.muted, italic = true })
set("Constant", { fg = p.purple })
set("String", { fg = p.green })
set("Character", { fg = p.green })
set("Number", { fg = p.purple })
set("Boolean", { fg = p.purple })
set("Float", { fg = p.purple })
set("Identifier", { fg = p.fg })
set("Function", { fg = p.accent })
set("Statement", { fg = p.blue })
set("Conditional", { fg = p.blue })
set("Repeat", { fg = p.blue })
set("Label", { fg = p.blue })
set("Operator", { fg = p.fg_dim })
set("Keyword", { fg = p.blue, bold = true })
set("Exception", { fg = p.red })
set("PreProc", { fg = p.cyan })
set("Include", { fg = p.blue })
set("Define", { fg = p.blue })
set("Macro", { fg = p.cyan })
set("PreCondit", { fg = p.cyan })
set("Type", { fg = p.cyan })
set("StorageClass", { fg = p.blue })
set("Structure", { fg = p.cyan })
set("Typedef", { fg = p.cyan })
set("Special", { fg = p.orange })
set("SpecialChar", { fg = p.orange })
set("Tag", { fg = p.red })
set("Delimiter", { fg = p.fg_dim })
set("SpecialComment", { fg = p.muted, italic = true })
set("Debug", { fg = p.orange })
set("Underlined", { fg = p.url or p.accent, underline = true })
set("Ignore", { fg = p.overlay })
set("Error", { fg = p.red, bold = true })
set("Todo", { fg = p.on_accent, bg = p.yellow, bold = true })

-- ------------------------------------------------------------
-- Diff
-- ------------------------------------------------------------

set("DiffAdd", { fg = p.green, bg = p.bg_alt })
set("DiffChange", { fg = p.yellow, bg = p.bg_alt })
set("DiffDelete", { fg = p.red, bg = p.bg_alt })
set("DiffText", { fg = p.fg_bright, bg = p.surface_alt, bold = true })
set("Added", { fg = p.green })
set("Changed", { fg = p.yellow })
set("Removed", { fg = p.red })

-- ------------------------------------------------------------
-- Діагностика та LSP
-- ------------------------------------------------------------

set("DiagnosticError", { fg = p.red })
set("DiagnosticWarn", { fg = p.yellow })
set("DiagnosticInfo", { fg = p.cyan })
set("DiagnosticHint", { fg = p.blue })
set("DiagnosticOk", { fg = p.green })
set("DiagnosticVirtualTextError", { fg = p.red, bg = p.bg_alt })
set("DiagnosticVirtualTextWarn", { fg = p.yellow, bg = p.bg_alt })
set("DiagnosticVirtualTextInfo", { fg = p.cyan, bg = p.bg_alt })
set("DiagnosticVirtualTextHint", { fg = p.blue, bg = p.bg_alt })
set("DiagnosticUnderlineError", { undercurl = true, sp = p.red })
set("DiagnosticUnderlineWarn", { undercurl = true, sp = p.yellow })
set("DiagnosticUnderlineInfo", { undercurl = true, sp = p.cyan })
set("DiagnosticUnderlineHint", { undercurl = true, sp = p.blue })
set("LspReferenceText", { bg = p.surface_alt })
set("LspReferenceRead", { bg = p.surface_alt })
set("LspReferenceWrite", { bg = p.surface_alt })
set("LspSignatureActiveParameter", { fg = p.accent, bold = true })
set("LspCodeLens", { fg = p.muted })
set("LspInlayHint", { fg = p.muted, bg = p.bg_alt })

-- ------------------------------------------------------------
-- Treesitter
-- ------------------------------------------------------------

local treesitter = {
	["@comment"] = { link = "Comment" },
	["@string"] = { link = "String" },
	["@number"] = { link = "Number" },
	["@boolean"] = { link = "Boolean" },
	["@keyword"] = { link = "Keyword" },
	["@keyword.function"] = { fg = p.blue, bold = true },
	["@keyword.operator"] = { fg = p.fg_dim },
	["@function"] = { link = "Function" },
	["@function.call"] = { fg = p.accent },
	["@function.builtin"] = { fg = p.cyan },
	["@variable"] = { fg = p.fg },
	["@variable.parameter"] = { fg = p.fg_dim },
	["@variable.builtin"] = { fg = p.orange },
	["@type"] = { link = "Type" },
	["@type.builtin"] = { fg = p.cyan },
	["@constant"] = { link = "Constant" },
	["@constant.builtin"] = { fg = p.purple },
	["@operator"] = { link = "Operator" },
	["@punctuation"] = { fg = p.fg_dim },
	["@tag"] = { fg = p.red },
	["@tag.attribute"] = { fg = p.yellow },
	["@tag.delimiter"] = { fg = p.fg_dim },
	["@property"] = { fg = p.cyan },
	["@field"] = { fg = p.cyan },
	["@namespace"] = { fg = p.blue },
	["@module"] = { fg = p.blue },
	["@label"] = { fg = p.blue },
	["@markup.heading"] = { fg = p.accent, bold = true },
	["@markup.link"] = { fg = p.blue, underline = true },
	["@markup.italic"] = { fg = p.fg_dim, italic = true },
	["@markup.strong"] = { fg = p.yellow, bold = true },
	["@markup.raw"] = { fg = p.green },
	["@markup.quote"] = { fg = p.muted, italic = true },
	["@diff.plus"] = { fg = p.green },
	["@diff.minus"] = { fg = p.red },
	["@diff.delta"] = { fg = p.yellow },
}

for group, opts in pairs(treesitter) do
	set(group, opts)
end

-- ------------------------------------------------------------
-- Інтерфейсні плагіни
-- ------------------------------------------------------------

set("BufferLineFill", { bg = editor_bg })
set("BufferLineBackground", { fg = p.muted, bg = p.surface })
-- Активна вкладка: підкреслюємо назву файла.
set("BufferLineBufferSelected", {
	fg = p.fg_bright,
	bg = p.surface_alt,
	bold = true,
	underline = true,
	sp = p.accent,
})
set("BufferLineBufferVisible", { fg = p.fg_dim, bg = p.surface })
set("BufferLineSeparator", { fg = p.border, bg = p.surface })
set("BufferLineSeparatorSelected", { fg = p.border, bg = p.surface_alt })
-- Індикатор активного буфера (Bufferline: indicator.style = "underline").
set("BufferLineIndicatorSelected", {
	fg = p.accent,
	bg = p.panel,
	underline = true,
	sp = p.accent,
})
set("BufferLineModified", { fg = p.yellow, bg = p.surface })
set("BufferLineModifiedSelected", { fg = p.yellow, bg = p.surface_alt })
set("BufferLineCloseButton", { fg = p.muted, bg = p.surface })
set("BufferLineCloseButtonSelected", { fg = p.red, bg = p.surface_alt })
set("BufferLineDiagnostic", { fg = p.red, bg = p.surface })
set("BufferLineDiagnosticSelected", { fg = p.red, bg = p.surface_alt })
set("BufferLineHint", { fg = p.blue, bg = p.surface })
set("BufferLineHintSelected", { fg = p.blue, bg = p.surface_alt })
set("BufferLineInfo", { fg = p.cyan, bg = p.surface })
set("BufferLineInfoSelected", { fg = p.cyan, bg = p.surface_alt })
set("BufferLineWarning", { fg = p.yellow, bg = p.surface })
set("BufferLineWarningSelected", { fg = p.yellow, bg = p.surface_alt })
set("BufferLineError", { fg = p.red, bg = p.surface })
set("BufferLineErrorSelected", { fg = p.red, bg = p.surface_alt })

set("TelescopeBorder", { fg = p.border, bg = p.surface })
set("TelescopePromptBorder", { fg = p.accent, bg = p.surface })
set("TelescopeResultsBorder", { fg = p.border, bg = p.surface })
set("TelescopePreviewBorder", { fg = p.border, bg = p.surface })
set("TelescopeMatching", { fg = p.yellow, bold = true })
set("TelescopeSelection", { fg = p.fg_bright, bg = p.surface_alt })

set("NeoTreeNormal", { fg = p.fg, bg = editor_bg })
set("NeoTreeNormalNC", { fg = p.fg, bg = editor_bg })
set("NeoTreeDirectoryName", { fg = p.blue })
set("NeoTreeDirectoryIcon", { fg = p.blue })
set("NeoTreeFileName", { fg = p.fg })
set("NeoTreeFileIcon", { fg = p.muted })
set("NeoTreeRootName", { fg = p.accent, bold = true })
set("NeoTreeGitAdded", { fg = p.green })
set("NeoTreeGitModified", { fg = p.yellow })
set("NeoTreeGitDeleted", { fg = p.red })
set("NeoTreeIndentMarker", { fg = p.border })

set("GitSignsAdd", { fg = p.green })
set("GitSignsChange", { fg = p.yellow })
set("GitSignsDelete", { fg = p.red })
set("GitSignsAddNr", { fg = p.green })
set("GitSignsChangeNr", { fg = p.yellow })
set("GitSignsDeleteNr", { fg = p.red })

set("WhichKey", { fg = p.accent, bold = true })
set("WhichKeyGroup", { fg = p.blue })
set("WhichKeyDesc", { fg = p.fg })
set("WhichKeySeparator", { fg = p.muted })
set("WhichKeyFloat", { bg = p.surface })

set("NoiceCmdline", { fg = p.fg, bg = editor_bg })
set("NoiceCmdlineIcon", { fg = p.accent })
set("NoiceCmdlinePopup", { fg = p.fg, bg = p.surface })
set("NoiceCmdlinePopupBorder", { fg = p.border, bg = p.surface })
set("NoiceConfirm", { fg = p.fg, bg = p.surface })
set("NoiceConfirmBorder", { fg = p.accent, bg = p.surface })

set("TroubleNormal", { fg = p.fg, bg = editor_bg })
set("TroubleText", { fg = p.fg })
set("TroubleFile", { fg = p.blue })
set("TroubleSource", { fg = p.muted })

set("NotifyERRORBorder", { fg = p.red })
set("NotifyWARNBorder", { fg = p.yellow })
set("NotifyINFOBorder", { fg = p.cyan })
set("NotifyDEBUGBorder", { fg = p.muted })
set("NotifyTRACEBorder", { fg = p.purple })
set("NotifyERRORTitle", { fg = p.red })
set("NotifyWARNTitle", { fg = p.yellow })
set("NotifyINFOTitle", { fg = p.cyan })
set("NotifyDEBUGTitle", { fg = p.muted })
set("NotifyTRACETitle", { fg = p.purple })

set("MiniStatuslineModeNormal", { fg = p.on_accent, bg = p.orange, bold = true })
set("MiniStatuslineModeInsert", { fg = p.on_accent, bg = p.green, bold = true })
set("MiniStatuslineModeVisual", { fg = p.on_accent, bg = p.purple, bold = true })
set("MiniStatuslineModeReplace", { fg = p.on_accent, bg = p.red, bold = true })
set("MiniStatuslineModeCommand", { fg = p.on_accent, bg = p.yellow, bold = true })
set("MiniStatuslineModeOther", { fg = p.on_accent, bg = p.blue, bold = true })
set("MiniStatuslineFilename", { fg = p.fg, bg = p.surface })
set("MiniStatuslineFilenameActive", { fg = p.fg_bright, bg = p.surface_alt, bold = true })
set("MiniStatuslineInactive", { fg = p.muted, bg = p.surface })

-- Термінальні кольори Neovim.
vim.g.terminal_color_0 = "@ANSI_BLACK@"
vim.g.terminal_color_1 = "@ANSI_RED@"
vim.g.terminal_color_2 = "@ANSI_GREEN@"
vim.g.terminal_color_3 = "@ANSI_YELLOW@"
vim.g.terminal_color_4 = "@ANSI_BLUE@"
vim.g.terminal_color_5 = "@ANSI_MAGENTA@"
vim.g.terminal_color_6 = "@ANSI_CYAN@"
vim.g.terminal_color_7 = "@ANSI_WHITE@"
vim.g.terminal_color_8 = "@ANSI_BRIGHT_BLACK@"
vim.g.terminal_color_9 = "@ANSI_BRIGHT_RED@"
vim.g.terminal_color_10 = "@ANSI_BRIGHT_GREEN@"
vim.g.terminal_color_11 = "@ANSI_BRIGHT_YELLOW@"
vim.g.terminal_color_12 = "@ANSI_BRIGHT_BLUE@"
vim.g.terminal_color_13 = "@ANSI_BRIGHT_MAGENTA@"
vim.g.terminal_color_14 = "@ANSI_BRIGHT_CYAN@"
vim.g.terminal_color_15 = "@ANSI_BRIGHT_WHITE@"
