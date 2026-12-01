-- ============================================================
-- Керування прозорістю Neovim і всіх плагінів.
-- Єдине джерело істини — vim.g.transparent_background:
--   true  — прозорий фон редактора та плагінів;
--   false — непрозорий фон із палітри теми.
-- Зміна прапорця під час роботи застосовується без перезапуску
-- через :Transparency on|off|toggle|status. Команда on/off/toggle
-- також записує значення у lua/config/options.lua, тому воно
-- зберігається після закриття Neovim.
-- ============================================================

local M = {}

-- Останній стан, який реально застосовано до інтерфейсу.
-- Потрібен, щоб помітити ручну зміну vim.g.transparent_background
-- без виклику :Transparency і перезастосувати тему.
M._applied = nil

-- Повертає поточне значення прапорця як boolean.
function M.enabled()
	return vim.g.transparent_background == true
end

-- Повертає назву активної кольорової схеми.
-- Жодної теми «за замовчуванням» не підставляє: якщо схема невідома,
-- повертає nil, щоб не перемикати редактор на іншу тему випадково.
local function current_colorscheme()
	local name = vim.g.colors_name
	if type(name) == "string" and name ~= "" then
		return name
	end
	return nil
end

-- Чи належить тема до згенерованих themes_manager.
-- Лише такі теми читають vim.g.transparent_background.
local function is_managed_theme(name)
	return type(name) == "string" and name:match("^themes%-manager%-") ~= nil
end

-- Перезастосовує тему: базові групи Neovim перераховуються з
-- colors/themes-manager-*.lua, а групи плагінів — через ColorScheme
-- (float_appearance, lualine та інші реагують на цю подію).
-- Якщо активна тема не themes_manager, нічого не перемикаємо:
-- чужа тема не знає про прапорець, тож лише попереджаємо.
function M.apply()
	local desired = M.enabled()
	vim.g.transparent_background = desired
	M._pending = false

	local name = current_colorscheme()
	if not name then
		M._applied = desired
		vim.notify(
			"Transparency: не вдалося визначити активну кольорову схему",
			vim.log.levels.WARN
		)
		return false
	end

	if not is_managed_theme(name) then
		M._applied = desired
		vim.notify(
			string.format(
				"Transparency: тема %s не читає vim.g.transparent_background. "
					.. "Значення збережено й застосується після повернення "
					.. "до теми themes_manager.",
				name
			),
			vim.log.levels.WARN
		)
		return false
	end

	vim.cmd.colorscheme(name)
	M._applied = desired
	return true
end

-- Синхронізує інтерфейс із поточним значенням прапорця.
-- Викликається на події, тому працює й тоді, коли користувач
-- змінив vim.g.transparent_background вручну, без :Transparency.
function M.sync()
	if M._applied == M.enabled() then
		return
	end
	if M._pending then
		return
	end

	-- Перезастосування відкладаємо: :colorscheme всередині autocmd
	-- не генерує подію ColorScheme, і плагіни не оновлюють групи.
	M._pending = true
	vim.schedule(function()
		M._pending = false
		if M._applied ~= M.enabled() then
			M.apply()
		end
	end)
end

-- Шлях до options.lua у поточному конфігу Neovim.
local function options_path()
	return vim.fs.joinpath(vim.fn.stdpath("config"), "lua", "config", "options.lua")
end

-- Зберігає значення прапорця в options.lua, щоб воно пережило
-- перезапуск Neovim. Замінює наявний рядок або додає новий у кінець.
function M.persist(value)
	local path = options_path()
	local literal = "vim.g.transparent_background = " .. (value and "true" or "false")

	local ok_read, lines = pcall(vim.fn.readfile, path)
	if not ok_read or type(lines) ~= "table" then
		vim.notify("Transparency: не вдалося прочитати " .. path, vim.log.levels.ERROR)
		return false
	end

	local pattern = "^%s*vim%.g%.transparent_background%s*="
	local found = false
	for i, line in ipairs(lines) do
		if line:match(pattern) then
			lines[i] = literal
			found = true
			break
		end
	end
	if not found then
		table.insert(lines, literal)
	end

	-- Пишемо у тимчасовий файл і перейменовуємо: так файл не
	-- залишиться напівзаписаним, якщо запис обірветься.
	local tmp = path .. ".tmp"
	local rc = vim.fn.writefile(lines, tmp)
	if rc ~= 0 then
		vim.notify("Transparency: не вдалося записати " .. tmp, vim.log.levels.ERROR)
		return false
	end

	local ok_rename, err = pcall(vim.uv.fs_rename, tmp, path)
	if not ok_rename then
		pcall(vim.fn.delete, tmp)
		vim.notify("Transparency: не вдалося оновити " .. path .. ": " .. tostring(err), vim.log.levels.ERROR)
		return false
	end

	return true
end

-- Встановлює прапорець і одразу застосовує його.
-- persist = true зберігає значення в options.lua (для :Transparency).
function M.set(value, persist)
	vim.g.transparent_background = value and true or false
	if persist then
		M.persist(vim.g.transparent_background)
	end
	M.apply()
end

-- Перемикає прозорість у протилежний стан.
function M.toggle(persist)
	M.set(not M.enabled(), persist)
end

-- Друкує поточний стан прапорця.
function M.status()
	local function state(value)
		return value == true and "on" or "off"
	end
	vim.notify(
		string.format(
			"transparent_background = %s (застосовано: %s)",
			tostring(M.enabled()),
			M._applied == nil and "ще ні" or state(M._applied)
		),
		vim.log.levels.INFO
	)
end

-- Реєструє команду :Transparency.
function M.setup()
	vim.api.nvim_create_user_command("Transparency", function(opts)
		local arg = opts.args

		if arg == "" or arg == "toggle" then
			M.toggle(true)
		elseif arg == "on" or arg == "true" then
			M.set(true, true)
		elseif arg == "off" or arg == "false" then
			M.set(false, true)
		elseif arg == "status" then
			M.status()
		else
			vim.notify("Transparency: on | off | toggle | status", vim.log.levels.WARN)
			return
		end

		M.status()
	end, {
		nargs = "?",
		complete = function()
			return { "on", "off", "toggle", "status" }
		end,
		desc = "Прозорість Neovim і всіх плагінів",
	})

	-- Застосувати поточне значення після старту, коли тема вже завантажена.
	M.apply()

	-- Ручна зміна vim.g.transparent_background не викликає події,
	-- тому перевіряємо розбіжність на звичайних подіях редактора.
	local group = vim.api.nvim_create_augroup("ThemesManagerTransparency", { clear = true })
	vim.api.nvim_create_autocmd(
		{ "CursorHold", "CursorHoldI", "FocusGained", "WinEnter", "BufEnter" },
		{
			group = group,
			callback = M.sync,
			desc = "Синхронізація прозорості з vim.g.transparent_background",
		}
	)
end

return M
