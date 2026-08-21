---@mod dsh.api.prompt Prompt delivery
---
--- Orchestrates append-then-submit against a resolved dsh-TUI session, the
--- analogue of opencode.nvim's `api/prompt.prompt`: append the text, and
--- submit unless it ends in a space (OpenCode's convention that a trailing
--- space leaves the prompt open for editing). Auto-submit is also gated by
--- the `auto_submit` option.

local server_client = require("dsh.server")

local M = {}

---@param err? string
local function notify_err(err)
  if err then
    vim.notify(err, vim.log.levels.ERROR, { title = "dsh" })
  end
end

---Send `text` to `server`: append it, then submit per the rules above.
---@param server dsh.server.Server Resolved target session.
---@param text string Prompt text to deliver.
---@param auto_submit boolean Whether to submit when the text does not end in a space.
---@param on_done? fun(err?: string) Optional completion callback.
function M.send(server, text, auto_submit, on_done)
  local done = on_done or notify_err
  server_client.append_prompt(server, text, function(append_err)
    if append_err then
      done(append_err)
      return
    end
    local should_submit = auto_submit and not text:match("%s$")
    if not should_submit then
      done(nil)
      return
    end
    server_client.submit(server, done)
  end)
end

return M
