-- liteipc - async IPC for lite

local liteipc = {}

local Process = {}
Process.__index = Process

function liteipc.start_process(args, cwd)
  local proc = setmetatable({
    popen = process.start(args, { cwd = cwd, stdout = process.REDIRECT_PIPE, stderr = process.REDIRECT_PIPE }),
    read_from = "",
    buf = "",
  }, Process)
  return proc
end

function Process.poll(self, callback)
  if not self.popen then
    return "exit", -1, "process failed to start"
  end

  local chunk_err = self.popen:read_stderr(4096)
  if chunk_err and #chunk_err > 0 then
    self.buf = self.buf .. chunk_err
  end
  local chunk_out = self.popen:read_stdout(4096)
  if chunk_out and #chunk_out > 0 then
    self.buf = self.buf .. chunk_out
  end

  local pos = 1
  local buf = self.buf
  while true do
    local nl = buf:find("\n", pos, true)
    if not nl then break end
    local line = buf:sub(pos, nl - 1):gsub("\r$", "")
    if line ~= "" then callback(line) end
    pos = nl + 1
  end
  if pos > 1 then
    self.buf = buf:sub(pos)
  end

  if not self.popen:running() then
    -- Drain any trailing pipe data after exit
    while true do
      local ce = self.popen:read_stderr(4096)
      local co = self.popen:read_stdout(4096)
      local got = false
      if ce and #ce > 0 then self.buf = self.buf .. ce; got = true end
      if co and #co > 0 then self.buf = self.buf .. co; got = true end
      if not got then break end
    end
    for line in (self.buf .. "\n"):gmatch("([^\r\n]*)\r?\n") do
      if line ~= "" then callback(line) end
    end
    self.buf = ""
    local exit = "exit"
    local retcode = self.popen:returncode()
    if retcode ~= 1 and retcode ~= 0 then
      exit = "signal"
    end
    local errmsg = process.strerror(retcode)
    return exit, retcode, errmsg
  end

  return nil, nil, nil
end

return liteipc
