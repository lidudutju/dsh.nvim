---@mod dsh.server Injection socket client
---
--- Connects to one dsh-TUI session's injection socket (a Unix domain socket,
--- or a named pipe on Windows) and sends newline-delimited JSON messages that
--- mirror the TUI's inject-channel.ts wire format:
---   - { "type": "prompt.append", "text": "@src/foo.ts " }
---   - { "type": "command.execute", "command": "prompt.submit" }
---
--- This is dsh.nvim's analogue of opencode.nvim's HTTP `Server:tui_append_prompt`
--- / `Server:tui_execute_command`, over a per-session local socket.

local M = {}

---@class dsh.server.Server
---@field socket_path string Connectable socket path or named-pipe name.
---@field session_id string DSH session id this endpoint injects into.
---@field cwd string Session working directory (for display / matching).

---Send one already-encoded JSON line to a socket path, then close.
---Connect → write → shutdown is one shot per message: the TUI reads
---newline-delimited lines, so each call is self-contained and needs no
---persistent connection.
---@param socket_path string Socket path or pipe name.
---@param line string A single JSON object (no trailing newline; added here).
---@param on_done fun(err?: string) Called once with nil on success or an error string.
local function send_line(socket_path, line, on_done)
  local handle = vim.uv.new_pipe(false)
  if not handle then
    on_done("failed to create pipe handle")
    return
  end

  local settled = false
  local function finish(err)
    if settled then
      return
    end
    settled = true
    if not handle:is_closing() then
      handle:close()
    end
    vim.schedule(function()
      on_done(err)
    end)
  end

  handle:connect(socket_path, function(connect_err)
    if connect_err then
      finish("connect failed: " .. connect_err)
      return
    end
    handle:write(line .. "\n", function(write_err)
      if write_err then
        finish("write failed: " .. write_err)
        return
      end
      -- Half-close our side so the TUI sees the line boundary immediately,
      -- then let `finish` close the handle.
      handle:shutdown(function()
        finish(nil)
      end)
    end)
  end)
end

---Append text to the connected session's prompt input (no submit).
---@param server dsh.server.Server
---@param text string Text to append at the caret.
---@param on_done fun(err?: string)
function M.append_prompt(server, text, on_done)
  local line = vim.json.encode({ type = "prompt.append", text = text })
  send_line(server.socket_path, line, on_done)
end

---Submit the connected session's current prompt input as a turn.
---@param server dsh.server.Server
---@param on_done fun(err?: string)
function M.submit(server, on_done)
  local line = vim.json.encode({ type = "command.execute", command = "prompt.submit" })
  send_line(server.socket_path, line, on_done)
end

return M
