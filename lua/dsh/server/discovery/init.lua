---@mod dsh.server.discovery Server discovery
---
--- Reads dsh-TUI's discovery file (`~/.dsh-tui/inject/servers.json`) and
--- resolves the session to inject into. Mirrors opencode.nvim's discovery:
--- prefer sessions whose working directory overlaps Neovim's cwd; auto-select
--- when exactly one matches, otherwise prompt with `vim.ui.select`.

local config = require("dsh.config")

local M = {}

---One live dsh-TUI injection endpoint, as recorded in servers.json.
---@class dsh.server.Record
---@field pid integer
---@field session_id string
---@field cwd string
---@field socket_path string
---@field started_at integer

---Read and parse the discovery file into records. Returns an empty list when
---the file is absent or unreadable (no dsh-TUI running).
---@return dsh.server.Record[]
function M.read_records()
  local path = config.servers_file()
  local fd = io.open(path, "r")
  if not fd then
    return {}
  end
  local text = fd:read("*a")
  fd:close()
  if not text or text == "" then
    return {}
  end
  local ok, parsed = pcall(vim.json.decode, text)
  if not ok or type(parsed) ~= "table" then
    return {}
  end
  local records = {}
  for _, entry in ipairs(parsed) do
    if
      type(entry) == "table"
      and type(entry.sessionId) == "string"
      and type(entry.cwd) == "string"
      and type(entry.socketPath) == "string"
    then
      records[#records + 1] = {
        pid = entry.pid,
        session_id = entry.sessionId,
        cwd = entry.cwd,
        socket_path = entry.socketPath,
        started_at = entry.startedAt or 0,
      }
    end
  end
  return records
end

---Whether two directory paths overlap in either direction (one contains the
---other). Matches opencode.nvim's cwd overlap test.
---@param a string
---@param b string
---@return boolean
local function cwd_overlaps(a, b)
  if a == "" or b == "" then
    return false
  end
  local na = vim.fs.normalize(a)
  local nb = vim.fs.normalize(b)
  return na == nb or na:sub(1, #nb + 1) == nb .. "/" or nb:sub(1, #na + 1) == na .. "/"
end

---Convert a record to the server the client sends through.
---@param record dsh.server.Record
---@return dsh.server.Server
local function to_server(record)
  return {
    socket_path = record.socket_path,
    session_id = record.session_id,
    cwd = record.cwd,
  }
end

---Resolve a single dsh-TUI session to inject into, asynchronously.
---
--- 1. No records → `on_error` with a "not running" message.
--- 2. Records overlapping Neovim's cwd: one → auto-select; many → `vim.ui.select`.
--- 3. No cwd overlap but records exist → prompt across all of them.
---
---@param on_server fun(server: dsh.server.Server)
---@param on_error fun(message: string)
function M.get(on_server, on_error)
  local records = M.read_records()
  if #records == 0 then
    on_error("No running dsh-TUI session found (is dsh-tui open in a terminal?)")
    return
  end

  local nvim_cwd = vim.fs.normalize(vim.fn.getcwd())
  local matching = vim.tbl_filter(function(record)
    return cwd_overlaps(record.cwd, nvim_cwd)
  end, records)

  local candidates = #matching > 0 and matching or records

  if #candidates == 1 then
    on_server(to_server(candidates[1]))
    return
  end

  vim.ui.select(candidates, {
    prompt = "Select dsh-TUI session:",
    ---@param record dsh.server.Record
    format_item = function(record)
      return string.format("%s  (%s)", vim.fn.fnamemodify(record.cwd, ":~"), record.session_id:sub(1, 8))
    end,
  }, function(choice)
    if not choice then
      -- User cancelled: not an error, just no-op.
      return
    end
    on_server(to_server(choice))
  end)
end

return M
