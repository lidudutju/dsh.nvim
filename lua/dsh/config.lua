---@mod dsh.config Configuration
---
--- Configuration for dsh.nvim. Set `vim.g.dsh_opts` before the plugin loads,
--- or leave it unset for the defaults below.
---
---@brief [[
--- Example: >lua
---   vim.g.dsh_opts = {
---     inject_dir = nil,       -- default: ~/.dsh-tui/inject
---     auto_submit = true,     -- submit after sending, unless the text ends in a space
---     prompt_prefix = "",     -- text prepended to every send (e.g. "explain: ")
---   }
--- <
---@brief ]]

local M = {}

---@class dsh.Opts
---@field inject_dir? string Directory holding dsh-TUI's injection sockets + servers.json. Defaults to ~/.dsh-tui/inject.
---@field auto_submit? boolean Submit the prompt after appending, unless the appended text ends with a space. Default true.
---@field prompt_prefix? string Text prepended to every prompt sent to dsh-TUI. Default "".
---@field default_keymaps? boolean Install the default `<leader>d*` keymaps. Default true.

---Resolved defaults merged with `vim.g.dsh_opts`.
---@type dsh.Opts
local defaults = {
  inject_dir = nil,
  auto_submit = true,
  prompt_prefix = "",
  default_keymaps = true,
}

---The effective options: defaults deep-merged with `vim.g.dsh_opts`.
---Read fresh each call so `vim.g.dsh_opts` set after load still applies.
---@return dsh.Opts
function M.opts()
  local user = vim.g.dsh_opts or {}
  return vim.tbl_deep_extend("force", vim.deepcopy(defaults), user)
end

---Absolute path to dsh-TUI's injection directory (`~/.dsh-tui/inject` unless
---overridden). Mirrors the `INJECT_DIR` the TUI's inject-channel.ts writes.
---@return string
function M.inject_dir()
  local override = M.opts().inject_dir
  if override and override ~= "" then
    return vim.fn.expand(override)
  end
  local home = vim.uv.os_homedir() or vim.fn.expand("~")
  return home .. "/.dsh-tui/inject"
end

---Absolute path to the discovery file listing live dsh-TUI sessions.
---@return string
function M.servers_file()
  return M.inject_dir() .. "/servers.json"
end

return M
