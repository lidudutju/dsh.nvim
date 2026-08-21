-- dsh.nvim command and default-keymap registration.
--
-- Loaded once at startup. Registers the `:Dsh*` user commands and, unless
-- `vim.g.dsh_opts.default_keymaps == false`, a small set of `<leader>d*`
-- keymaps mirroring opencode.nvim's recommended bindings.

if vim.g.loaded_dsh_nvim then
  return
end
vim.g.loaded_dsh_nvim = true

vim.api.nvim_create_user_command("DshSendBuffer", function()
  require("dsh").send_buffer()
end, { desc = "Send the current buffer to dsh-TUI as an @file reference" })

vim.api.nvim_create_user_command("DshAsk", function(cmd)
  require("dsh").ask(cmd.args ~= "" and cmd.args or nil)
end, { nargs = "?", desc = "Prompt for text and send it to dsh-TUI" })

vim.api.nvim_create_user_command("DshAskBuffer", function()
  require("dsh").ask_buffer()
end, { desc = "Prefill the current buffer @reference, then send to dsh-TUI" })

local ok, config = pcall(require, "dsh.config")
if ok and config.opts().default_keymaps ~= false then
  vim.keymap.set("n", "<leader>db", function()
    require("dsh").send_buffer()
  end, { desc = "dsh: send buffer" })
  vim.keymap.set("n", "<leader>da", function()
    require("dsh").ask_buffer()
  end, { desc = "dsh: ask about buffer" })
  vim.keymap.set("n", "<leader>dp", function()
    require("dsh").ask()
  end, { desc = "dsh: prompt" })
end
