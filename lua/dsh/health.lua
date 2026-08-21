---@mod dsh.health Health check
---
--- `:checkhealth dsh` — reports whether Neovim can reach a running dsh-TUI
--- injection endpoint and lists the sessions it discovered.

local config = require("dsh.config")
local discovery = require("dsh.server.discovery")

local M = {}

---Run the health check (invoked by `:checkhealth dsh`).
function M.check()
  local health = vim.health
  health.start("dsh.nvim")

  if not vim.uv or not vim.uv.new_pipe then
    health.error("vim.uv pipe support is unavailable (Neovim too old?)")
    return
  end
  health.ok("libuv pipe transport available")

  local dir = config.inject_dir()
  health.info("Injection directory: " .. dir)

  local records = discovery.read_records()
  if #records == 0 then
    health.warn(
      "No running dsh-TUI session found",
      { "Open a session with `dsh-tui` in a terminal, then re-run :checkhealth dsh" }
    )
    return
  end

  health.ok(string.format("Discovered %d dsh-TUI session(s):", #records))
  local nvim_cwd = vim.fs.normalize(vim.fn.getcwd())
  for _, record in ipairs(records) do
    local cwd = vim.fs.normalize(record.cwd)
    local overlaps = cwd == nvim_cwd
      or cwd:sub(1, #nvim_cwd + 1) == nvim_cwd .. "/"
      or nvim_cwd:sub(1, #cwd + 1) == cwd .. "/"
    local tag = overlaps and " [matches cwd]" or ""
    health.info(string.format("  %s  %s%s", record.session_id:sub(1, 8), vim.fn.fnamemodify(record.cwd, ":~"), tag))
  end
end

return M
