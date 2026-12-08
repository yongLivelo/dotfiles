-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here

vim.keymap.set("n", "<C-c>", "<cmd>qa<cr>", { desc = "Quit Neovim" })
vim.keymap.set("n", "<C-A-c>", "<cmd>q<cr>", { desc = "Close window" })
vim.keymap.set({ "n", "i", "v" }, "<C-S-c>", "<cmd>wqa<cr>", { desc = "Save and quit" })

-- same half-page scroll keys as the agent CLIs (OpenCode, Claude, agy, Codex)
vim.keymap.set({ "n", "x" }, "<C-A-u>", "<C-u>", { remap = true, desc = "Scroll half page up" })
vim.keymap.set({ "n", "x" }, "<C-A-d>", "<C-d>", { remap = true, desc = "Scroll half page down" })

vim.keymap.set("t", "<C-h>", "<C-\\><C-n><C-w>h")
vim.keymap.set("t", "<C-j>", "<C-\\><C-n><C-w>j")
vim.keymap.set("t", "<C-k>", "<C-\\><C-n><C-w>k")
vim.keymap.set("t", "<C-l>", "<C-\\><C-n><C-w>l")

local function yank_ai_ref()
  local file = vim.api.nvim_buf_get_name(0)
  if file == "" then
    vim.notify("Buffer has no file path", vim.log.levels.WARN)
    return
  end
  local rel = vim.fn.fnamemodify(file, ":.")
  local mode = vim.fn.mode()
  local start_line = vim.fn.line(".")
  local end_line = start_line
  if mode:match("[vV\22]") then
    start_line = vim.fn.line("v")
    if start_line > end_line then
      start_line, end_line = end_line, start_line
    end
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "n", false)
  end
  local ref = start_line == end_line and string.format("@%s#L%d", rel, start_line)
    or string.format("@%s#L%d-L%d", rel, start_line, end_line)
  vim.fn.setreg("+", ref)
  vim.notify("Yanked " .. ref)
end

vim.keymap.set({ "n", "x" }, "<leader>ay", yank_ai_ref, { desc = "Yank @file#Lstart-Lend for AI" })
