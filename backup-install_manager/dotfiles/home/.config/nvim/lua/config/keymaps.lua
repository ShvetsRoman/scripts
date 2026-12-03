-- КЛАВІШІ
-- Базові клавіатурні скорочення

local map = vim.keymap.set

map("n", "<leader>n", "<Nop>", { desc = "+Noice" })

map({ "n", "v" }, "L", "$", { desc = "Перейти на кінець рядка" })
map({ "n", "v" }, "H", "0", { desc = "Перейти на початок рядка" })

map("n", "<leader>a", "GVgg0", { desc = "Виділити весь текст в файлі" })

map("n", "<leader>E", function()
	Snacks.explorer({
		cwd = vim.fn.expand("~"),
	})
end, { desc = "Провідник файлів з home" })

map(
	"n",
	"<leader>X",
	"<cmd>!chmod +x %<CR>",
	{ silent = true, desc = "Зробити файл виконуваним (+x)" }
)

map(
	"n",
	"<leader>/",
	"gcc",
	{ remap = true, desc = "Коментувати або розкоментувати рядок" }
)

map(
	"v",
	"<leader>/",
	"gc",
	{ remap = true, desc = "Коментувати або розкоментувати виділення" }
)

map("n", ";", ":", { desc = "Відкрити командний рядок" })

map("i", "jk", "<ESC>", { desc = "Вийти з режиму введення через jk" })

map({ "n", "i", "v" }, "<C-s>", "<cmd> :w <CR>", { desc = "Зберегти файл через Ctrl+S" })

map("n", "<S-CR>", "O<ESC>", { desc = "Додати порожній рядок вище" })
map("n", "<CR>", "o<ESC>", { desc = "Додати порожній рядок нижче" })

map("n", "<F4>", ":%s///gc<LEFT><LEFT><LEFT><LEFT>", { desc = "Пошук та заміна" })
map("i", "<F4>", "<ESC>:%s///gc<LEFT><LEFT><LEFT><LEFT>", { desc = "Пошук та заміна" })

map("n", "<F5>", ":g/^$/d", { desc = "Видалення абсолютно всіх порожніх рядків" })

map(
	"n",
	"<F6>",
	[[:%s/\n\{3,}/\r\r/g]],
	{ desc = "Видалити зайві порожні рядки (залишиться тільки 1)" }
)

map("n", "<F11>", "<cmd> :Mason <CR>", { desc = "Відкрити менеджер LSP Mason" })

map("n", "<F12>", "<cmd> :Lazy sync <CR>", { desc = "Синхронізувати плагіни Lazy" })

map("n", "<Esc>", "<cmd>nohlsearch<CR>", { desc = "Прибрати підсвічування пошуку" })

map("n", "<leader>w", "<cmd>write<CR>", { desc = "Зберегти файл" })

map("n", "<leader>s", "<Nop>", { desc = "+Split" })
map("n", "<leader>sv", "<C-w>v", { desc = "Розділити вікно вертикально" })
map("n", "<leader>sh", "<C-w>s", { desc = "Розділити вікно горизонтально" })
map("n", "<leader>sx", "<cmd>close<CR>", { desc = "Закрити вікно" })

map("n", "<C-h>", "<C-w>h", { desc = "Перейти у вікно ліворуч" })
map("n", "<C-j>", "<C-w>j", { desc = "Перейти у вікно вниз" })
map("n", "<C-k>", "<C-w>k", { desc = "Перейти у вікно вгору" })
map("n", "<C-l>", "<C-w>l", { desc = "Перейти у вікно праворуч" })

map("n", "<C-Up>", "<cmd>resize +2<CR>", { desc = "Збільшити висоту вікна" })
map("n", "<C-Down>", "<cmd>resize -2<CR>", { desc = "Зменшити висоту вікна" })
map("n", "<C-Left>", "<cmd>vertical resize -2<CR>", { desc = "Зменшити ширину вікна" })
map("n", "<C-Right>", "<cmd>vertical resize +2<CR>", { desc = "Збільшити ширину вікна" })

map("v", "J", ":m '>+1<CR>gv=gv", { desc = "Перемістити виділення вниз" })
map("v", "K", ":m '<-2<CR>gv=gv", { desc = "Перемістити виділення вгору" })
map("v", "<", "<gv", { desc = "Зменшити відступ" })
map("v", ">", ">gv", { desc = "Збільшити відступ" })

map("n", "<leader>z", "<Nop>", { desc = "+Згортання коду" })
map("n", "<leader>zc", "zc", { desc = "Згорнути блок" })
map("n", "<leader>zo", "zo", { desc = "Розгорнути блок" })
map("n", "<leader>za", "za", { desc = "Перемкнути згортання" })
map("n", "<leader>zC", "zC", { desc = "Рекурсивно згорнути блок" })
map("n", "<leader>zO", "zO", { desc = "Рекурсивно розгорнути блок" })
map("n", "<leader>zA", "zA", { desc = "Рекурсивно перемкнути згортання" })
map("n", "<leader>zM", "zM", { desc = "Згорнути всі блоки" })
map("n", "<leader>zR", "zR", { desc = "Розгорнути всі блоки" })
map("n", "<leader>zj", "zj", { desc = "Наступний блок" })
map("n", "<leader>zk", "zk", { desc = "Попередній блок" })
map("n", "<leader>zh", "<cmd>help fold-commands<CR>", {
	desc = "Довідка зі згортання",
})

map({ "n", "x" }, "j", "v:count == 0 ? 'gj' : 'j'", {
	expr = true,
	silent = true,
})

map({ "n", "x" }, "k", "v:count == 0 ? 'gk' : 'k'", {
	expr = true,
	silent = true,
})

map("x", "p", [["_dP]], { desc = "Вставити без перезапису регістра" })
