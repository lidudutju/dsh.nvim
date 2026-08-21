---@mod dsh dsh.nvim
---
--- Carry editor context into a running dsh-TUI session, in the flow you
--- already know — the dsh-TUI counterpart of opencode.nvim.
---
--- Public API:
---   - `require("dsh").send_buffer()` — send the current buffer as an `@file` reference
---   - `require("dsh").prompt(text)`  — send arbitrary text (trailing space = don't submit)
---   - `require("dsh").ask(default)`  — prompt for input, prefilled, then send
---
--- All calls discover the target session from dsh-TUI's `servers.json`
--- (preferring one whose cwd overlaps Neovim's), prompting to choose when
--- several match.

local config = require("dsh.config")
local discovery = require("dsh.server.discovery")
local context = require("dsh.context")
local prompt_api = require("dsh.api.prompt")

local M = {}

---Send arbitrary text to the resolved dsh-TUI session. A trailing space
---leaves the prompt unsubmitted (OpenCode convention); otherwise it submits
---when `auto_submit` is enabled.
---@param text string Prompt text.
function M.prompt(text)
  local opts = config.opts()
  discovery.get(function(server)
    prompt_api.send(server, text, opts.auto_submit ~= false)
  end, function(message)
    vim.notify(message, vim.log.levels.WARN, { title = "dsh" })
  end)
end

---Send the current buffer to dsh-TUI as an `@<path>` file reference. When
---`auto_submit` is enabled the turn is submitted immediately.
function M.send_buffer()
  local opts = config.opts()
  discovery.get(function(server)
    local text = context.send_buffer_text(server, opts.prompt_prefix or "")
    if not text then
      vim.notify("Current buffer has no file to reference", vim.log.levels.WARN, { title = "dsh" })
      return
    end
    prompt_api.send(server, text, opts.auto_submit ~= false)
  end, function(message)
    vim.notify(message, vim.log.levels.WARN, { title = "dsh" })
  end)
end

---Prompt for input (prefilled with `default`), then send it to dsh-TUI.
---@param default? string Text to pre-fill the input box with.
function M.ask(default)
  vim.ui.input({ prompt = "dsh: ", default = default or "" }, function(input)
    if input == nil or input == "" then
      return
    end
    M.prompt(input)
  end)
end

---Send the current buffer reference plus a prompt asked from the user. The
---buffer `@file` reference is resolved against the target session's cwd and
---prefills the input box, so you edit one line and send.
function M.ask_buffer()
  local opts = config.opts()
  discovery.get(function(server)
    local ref = context.buffer_reference(0, server.cwd)
    local default = ref and (ref .. " ") or (opts.prompt_prefix or "")
    vim.ui.input({ prompt = "dsh: ", default = default }, function(input)
      if input == nil or input == "" then
        return
      end
      prompt_api.send(server, (opts.prompt_prefix or "") .. input, opts.auto_submit ~= false)
    end)
  end, function(message)
    vim.notify(message, vim.log.levels.WARN, { title = "dsh" })
  end)
end

return M
