-- End-to-end verification for dsh.nvim, run headless:
--   nvim --headless -u NONE -c "luafile test/verify_e2e.lua"
--
-- Stands up a fake dsh-TUI injection endpoint (a Unix socket + a servers.json
-- discovery file under a temp HOME), points dsh.nvim at it, opens a file
-- buffer, calls send_buffer(), and asserts the server received the expected
-- `@file` append followed by a prompt.submit — exercising the real
-- discovery → context → server → api chain.

local uv = vim.uv

-- Headless sandbox hygiene: no swapfiles, no shada, no backups.
vim.opt.swapfile = false
vim.opt.shadafile = "NONE"
vim.opt.backup = false
vim.opt.writebackup = false

local failures = 0
local function check(name, cond)
  if cond then
    io.write("  ok   " .. name .. "\n")
  else
    io.write("  FAIL " .. name .. "\n")
    failures = failures + 1
  end
end

-- Temp workspace so nothing touches the real ~/.dsh-tui.
local tmp = vim.fs.normalize(uv.fs_mkdtemp((uv.os_tmpdir() or "/tmp") .. "/dsh-nvim-XXXXXX"))
local inject_dir = tmp .. "/inject"
vim.fn.mkdir(inject_dir, "p")
local cwd = tmp .. "/proj"
vim.fn.mkdir(cwd, "p")
local sock_path = inject_dir .. "/sess-abc.sock"

-- Discovery file the plugin reads.
local servers = {
  {
    pid = uv.os_getpid(),
    sessionId = "sess-abcdef123456",
    cwd = cwd,
    socketPath = sock_path,
    startedAt = 1,
  },
}
local fd = io.open(inject_dir .. "/servers.json", "w")
fd:write(vim.json.encode(servers))
fd:close()

-- Fake dsh-TUI: a Unix socket server collecting newline-delimited lines.
local received = {}
local server = uv.new_pipe(false)
server:bind(sock_path)
-- Each injected message is its own short connection (connect → write →
-- close), so accept every incoming client, not just the first.
server:listen(128, function(err)
  assert(not err, err)
  local client = uv.new_pipe(false)
  server:accept(client)
  local buffer = ""
  client:read_start(function(rerr, chunk)
    if rerr then
      client:close()
      return
    end
    if chunk then
      buffer = buffer .. chunk
      while true do
        local nl = buffer:find("\n", 1, true)
        if not nl then
          break
        end
        local line = buffer:sub(1, nl - 1)
        buffer = buffer:sub(nl + 1)
        table.insert(received, line)
      end
    else
      client:close()
    end
  end)
end)

-- Point the plugin at our temp inject dir; keep auto_submit on.
vim.g.dsh_opts = { inject_dir = inject_dir, auto_submit = true }

-- Load the plugin from the repo (this file lives in <repo>/test/).
local this_file = debug.getinfo(1, "S").source:sub(2)
local repo = vim.fs.normalize(vim.fn.fnamemodify(this_file, ":p:h:h"))
vim.opt.runtimepath:append(repo)
package.path = repo .. "/lua/?.lua;" .. repo .. "/lua/?/init.lua;" .. package.path

-- Neovim cwd must overlap the session cwd for auto-discovery.
vim.cmd.cd(cwd)

-- Open a real file buffer so buffer_reference resolves an @path.
local target = cwd .. "/hello.lua"
local wf = io.open(target, "w")
wf:write("print('hi')\n")
wf:close()
vim.cmd.edit(target)

-- Unit: context builds the expected relative @reference.
local context = require("dsh.context")
local ref = context.buffer_reference(0, cwd)
check("buffer_reference is @hello.lua", ref == "@hello.lua")

-- Drive the api directly so we can observe delivery errors (send_buffer
-- swallows them into vim.notify). Two scenarios:
--   1. send_buffer_text ends in a space → append only, NO submit (editable).
--   2. an explicit no-trailing-space prompt → append + submit.
local discovery = require("dsh.server.discovery")
local prompt_api = require("dsh.api.prompt")
local send_err = nil
local phase2_err = nil
discovery.get(function(srv)
  local text = context.send_buffer_text(srv, "")
  check("send_buffer_text keeps a trailing space", text == "@hello.lua ")
  prompt_api.send(srv, text, true, function(e)
    send_err = e or "<ok>"
    -- After the append-only send settles, send an explicit prompt that DOES
    -- submit (no trailing space) to exercise the submit path.
    prompt_api.send(srv, "review @hello.lua", true, function(e2)
      phase2_err = e2 or "<ok>"
    end)
  end)
end, function(m)
  send_err = "discovery: " .. m
end)

-- Pump until all three messages arrive: phase 1 append-only (1) + phase 2
-- append + submit (2).
local deadline = uv.now() + 3000
while #received < 3 and uv.now() < deadline do
  vim.wait(50)
end

check("phase 1 append delivered ok", send_err == "<ok>")
check("phase 2 append+submit delivered ok", phase2_err == "<ok>")
check("received three messages total", #received == 3)

-- Phase 1: append only (trailing space suppresses submit).
if #received >= 1 then
  local m = vim.json.decode(received[1])
  check("msg1 is prompt.append", m.type == "prompt.append")
  check("msg1 text is '@hello.lua '", m.text == "@hello.lua ")
end
-- Phase 2: append then submit.
if #received >= 2 then
  local m = vim.json.decode(received[2])
  check("msg2 is prompt.append", m.type == "prompt.append")
  check("msg2 text is 'review @hello.lua'", m.text == "review @hello.lua")
end
if #received >= 3 then
  local m = vim.json.decode(received[3])
  check("msg3 is command.execute", m.type == "command.execute")
  check("msg3 command is prompt.submit", m.command == "prompt.submit")
end

if not server:is_closing() then
  server:close()
end

io.write(failures == 0 and "\nAll dsh.nvim e2e checks passed.\n" or ("\n" .. failures .. " check(s) failed.\n"))
vim.cmd("qa" .. (failures == 0 and "" or "!"))
