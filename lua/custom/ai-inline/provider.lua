local M = {}

M.config = {
  provider = "claude",
  model = nil,
  timeout = 180000,
  state_file = vim.fn.stdpath("state") .. "/ai-inline.json",
  providers = {
    claude = {
      label = "Claude",
      cmd = {
        "claude",
        "-p",
        "--output-format",
        "stream-json",
        "--verbose",
        "--include-partial-messages",
        "--tools",
        "",
        "--no-session-persistence",
        "--disable-slash-commands",
        "--strict-mcp-config",
      },
      model_flag = "--model",
      format = "claude-stream",
    },
    codex = {
      label = "Codex",
      cmd = {
        "codex",
        "exec",
        "--skip-git-repo-check",
        "--ephemeral",
        "-s",
        "read-only",
        "--color",
        "never",
        "-c",
        "features.shell_tool=false",
        "-c",
        "features.exec_policy=false",
      },
      model_flag = "-m",
      output_flag = "-o",
      format = "text",
    },
  },
  models = {
    { provider = "claude" },
    { provider = "claude", model = "opus" },
    { provider = "claude", model = "sonnet" },
    { provider = "claude", model = "haiku" },
    { provider = "codex" },
  },
}

function M.current()
  return M.config.providers[M.config.provider]
end

function M.describe(provider, model)
  provider = provider or M.config.provider
  if model == nil and provider == M.config.provider then
    model = M.config.model
  end
  local p = M.config.providers[provider]
  return (p and p.label or provider) .. (model and (" (" .. model .. ")") or "")
end

function M.load_state()
  local f = io.open(M.config.state_file, "r")
  if not f then
    return
  end
  local ok, data = pcall(vim.json.decode, f:read("*a"))
  f:close()
  if ok and type(data) == "table" and M.config.providers[data.provider] then
    M.config.provider = data.provider
    M.config.model = type(data.model) == "string" and data.model or nil
  end
end

function M.set(provider, model)
  if not M.config.providers[provider] then
    return vim.notify("AI inline: unknown provider " .. tostring(provider), vim.log.levels.ERROR)
  end
  M.config.provider = provider
  M.config.model = (model and model ~= "") and model or nil
  local f = io.open(M.config.state_file, "w")
  if f then
    f:write(vim.json.encode({ provider = M.config.provider, model = M.config.model }))
    f:close()
  end
  vim.notify("AI inline: using " .. M.describe(), vim.log.levels.INFO)
end

local OPEN, CLOSE = "<<<CODE>>>", "<<<END_CODE>>>"

local function to_lines(body, partial)
  local lines = vim.split(body, "\n", { plain = true })
  if lines[1] and lines[1]:match("^%s*```") then
    table.remove(lines, 1)
  end
  while #lines > 0 and lines[#lines]:match("^%s*$") do
    table.remove(lines)
  end
  if not partial and lines[#lines] and lines[#lines]:match("^%s*```%s*$") then
    table.remove(lines)
  end
  while #lines > 0 and lines[1]:match("^%s*$") do
    table.remove(lines, 1)
  end
  return lines
end

---Pull the replacement code out of a model answer; partial=true tolerates an unfinished stream.
---@return string[]|nil
function M.extract(out, partial)
  local tag_end
  local i = 1
  while true do
    local _, b = out:find(OPEN, i, true)
    if not b then
      break
    end
    tag_end, i = b, b + 1
  end
  local body
  if tag_end then
    local rest = out:sub(tag_end + 1):gsub("^\r?\n", "")
    local c = rest:find(CLOSE, 1, true)
    if c then
      body = rest:sub(1, c - 1)
    elseif partial then
      body = rest:gsub("\n?<+[%u_]*>*$", "")
    else
      body = rest
    end
  elseif partial then
    return nil
  else
    for block in out:gmatch("```[^\n]*\n(.-)```") do
      body = block
    end
    body = body or out
  end
  return to_lines(body, partial)
end

local function tail(chunks, n)
  local lines = vim.split(vim.trim(table.concat(chunks)), "\n")
  return table.concat(vim.list_slice(lines, math.max(1, #lines - n + 1)), "\n")
end

---@param prompt string
---@param cb {on_text?: fun(text: string), on_done: fun(text: string), on_error: fun(msg: string)}
---@return {kill: fun()}|nil, string|nil
function M.run(prompt, cb)
  local p = M.current()
  if not p then
    return nil, "unknown provider " .. tostring(M.config.provider)
  end
  local argv = vim.list_extend({}, p.cmd)
  if vim.fn.executable(argv[1]) ~= 1 then
    return nil, argv[1] .. " not found in PATH"
  end
  if p.model_flag and M.config.model then
    vim.list_extend(argv, { p.model_flag, M.config.model })
  end
  local outfile
  if p.output_flag then
    outfile = vim.fn.tempname()
    vim.list_extend(argv, { p.output_flag, outfile })
  end

  local text, pending, final, stream_err, stderr = "", "", nil, nil, {}
  local killed = false

  local function feed(chunk)
    if p.format ~= "claude-stream" then
      text = text .. chunk
      return cb.on_text and cb.on_text(text)
    end
    pending = pending .. chunk
    local changed = false
    for line in pending:gmatch("([^\n]*)\n") do
      local ok, ev = pcall(vim.json.decode, line)
      if ok and type(ev) == "table" then
        local d = type(ev.event) == "table" and ev.event.delta
        if ev.type == "stream_event" and type(d) == "table" and d.type == "text_delta" then
          text, changed = text .. d.text, true
        elseif ev.type == "result" then
          if ev.is_error == true then
            stream_err = tostring(ev.result)
          elseif type(ev.result) == "string" then
            final = ev.result
          end
        end
      end
    end
    pending = pending:match("[^\n]*$")
    if changed and cb.on_text then
      cb.on_text(text)
    end
  end

  local ok, job = pcall(vim.system, argv, {
    stdin = prompt,
    timeout = M.config.timeout,
    stdout = function(_, data)
      if data then
        vim.schedule(function()
          feed(data)
        end)
      end
    end,
    stderr = function(_, data)
      if data then
        table.insert(stderr, data)
      end
    end,
  }, function(obj)
    vim.schedule(function()
      local out = final or text
      if outfile then
        local f = io.open(outfile, "r")
        if f then
          local content = f:read("*a")
          f:close()
          if content ~= "" then
            out = content
          end
        end
        os.remove(outfile)
      end
      if killed then
        return
      end
      if obj.code == 124 then
        return cb.on_error(string.format("timed out after %ds", M.config.timeout / 1000))
      end
      if obj.code ~= 0 or stream_err then
        local detail = stream_err or tail(stderr, 15)
        return cb.on_error(string.format("exit %d%s", obj.code, detail ~= "" and (": " .. detail) or ""))
      end
      cb.on_done(out)
    end)
  end)
  if not ok then
    return nil, tostring(job)
  end
  return {
    pid = job.pid,
    kill = function()
      killed = true
      pcall(job.kill, job, "sigterm")
    end,
  }
end

return M
