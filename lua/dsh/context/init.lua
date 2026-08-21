---@mod dsh.context Editor context
---
--- Builds the text carried to dsh-TUI from the current editor state. The
--- first release carries the current buffer as an `@<path>` file reference —
--- dsh-TUI's `@` completion resolves it to the file. Paths are made relative
--- to the target session's cwd (falling back to an absolute path) so the
--- reference matches what the TUI's file index expects, mirroring how
--- opencode.nvim renders `@this`.

local M = {}

---Format a buffer's file path as an `@<path>` reference relative to `cwd`.
---Returns nil when the buffer has no file name (unnamed/scratch buffer).
---@param bufnr integer Buffer handle (0 for current).
---@param cwd string Session working directory to relativize against.
---@return string? reference `@<relpath>` or `@<abspath>`, or nil if the buffer has no file.
---Resolve a path through symlinks when possible, falling back to a normalized
---form. macOS resolves the buffer name under `/private/var/...` while a passed
---cwd may still read `/var/...`; without realpath the two never share a prefix
---and relativization silently fails.
---@param path string
---@return string
local function real(path)
  local resolved = vim.uv.fs_realpath(path)
  return vim.fs.normalize(resolved or path)
end

function M.buffer_reference(bufnr, cwd)
  local name = vim.api.nvim_buf_get_name(bufnr == 0 and vim.api.nvim_get_current_buf() or bufnr)
  if name == nil or name == "" then
    return nil
  end
  local abs = real(vim.fn.fnamemodify(name, ":p"))
  local base = real(cwd)
  local relpath
  if base ~= "" and abs:sub(1, #base + 1) == base .. "/" then
    relpath = abs:sub(#base + 2)
  else
    relpath = abs
  end
  return "@" .. relpath
end

---Build the full prompt text for a "send buffer" action against `server`.
---Combines the configured prefix, the buffer reference, and a trailing space
---(so appends stay editable; the api layer decides whether to submit).
---@param server dsh.server.Server Target session (its cwd relativizes the path).
---@param prefix string Configured prompt prefix.
---@return string? text The prompt text, or nil when the current buffer has no file.
function M.send_buffer_text(server, prefix)
  local ref = M.buffer_reference(0, server.cwd)
  if not ref then
    return nil
  end
  return prefix .. ref .. " "
end

return M
