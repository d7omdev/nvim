local provider = require("custom.ai-inline.provider")
local context = require("custom.ai-inline.context")
local ui = require("custom.ai-inline.ui")
local input = require("custom.ai-inline.input")

local M = {}

---@type table<integer, table>
M.sessions = {}

local function notify(msg, level)
  vim.notify("AI inline: " .. msg, level or vim.log.levels.INFO)
end

local function range(sess)
  if not sess.mark or not vim.api.nvim_buf_is_valid(sess.buf) then
    return nil
  end
  local m = vim.api.nvim_buf_get_extmark_by_id(sess.buf, ui.ns, sess.mark, { details = true })
  if not m[1] then
    return nil
  end
  return m[1], m[3].end_row
end

local function region_intact(sess)
  local s, e = range(sess)
  return s ~= nil and vim.deep_equal(vim.api.nvim_buf_get_lines(sess.buf, s, e + 1, false), sess.original)
end

local function clear_maps(sess)
  for _, m in ipairs(sess.maps) do
    pcall(vim.keymap.del, "n", m.lhs, { buffer = sess.buf })
    if m.saved and vim.api.nvim_buf_is_valid(sess.buf) then
      vim.api.nvim_buf_call(sess.buf, function()
        pcall(vim.fn.mapset, "n", false, m.saved)
      end)
    end
  end
  sess.maps = {}
end

local function set_maps(sess, maps)
  clear_maps(sess)
  for _, m in ipairs(maps) do
    local saved = vim.api.nvim_buf_call(sess.buf, function()
      return vim.fn.maparg(m[1], "n", false, true)
    end)
    vim.keymap.set("n", m[1], m[2], { buffer = sess.buf, nowait = true, silent = true, desc = "AI inline: " .. m[3] })
    table.insert(sess.maps, { lhs = m[1], saved = saved.buffer == 1 and saved or nil })
  end
end

local function stop_work(sess)
  if sess.job then
    sess.job.kill()
    sess.job = nil
  end
  if sess.spinner then
    sess.spinner.stop()
    sess.spinner = nil
  end
  if sess.dim then
    pcall(vim.api.nvim_buf_del_extmark, sess.buf, ui.ns, sess.dim)
    sess.dim = nil
  end
end

local function finish(sess)
  if M.sessions[sess.buf] ~= sess then
    return
  end
  M.sessions[sess.buf] = nil
  stop_work(sess)
  if sess.proposal then
    sess.proposal.clear()
  end
  clear_maps(sess)
  pcall(vim.api.nvim_del_augroup_by_id, sess.augroup)
  if vim.api.nvim_buf_is_valid(sess.buf) then
    vim.api.nvim_buf_clear_namespace(sess.buf, ui.ns, 0, -1)
  end
end

local function busy(buf)
  if M.sessions[buf] then
    notify("a request is already active in this buffer (<C-c> to cancel)", vim.log.levels.WARN)
    return true
  end
end

local function show_proposal(sess, lines)
  if not sess.proposal then
    local s, e = range(sess)
    sess.proposal = ui.proposal(sess.buf, s, e, sess.kind == "edit")
  end
  sess.proposal.set(context.reindent(lines, sess.base))
end

local request

local function on_result(sess, prompt, out)
  stop_work(sess)
  if sess.kind == "explain" then
    finish(sess)
    return ui.explain(out, provider.describe() .. " explain")
  end
  local lines = provider.extract(out, false)
  if not lines or #lines == 0 then
    finish(sess)
    return notify("empty response", vim.log.levels.WARN)
  end
  sess.result = context.reindent(lines, sess.base)
  table.insert(sess.turns, { prompt = prompt, result = sess.result })
  show_proposal(sess, lines)
  sess.proposal.hint({ { "ga", "accept" }, { "gx", "reject" }, { "gR", "refine" } })
  set_maps(sess, {
    { "ga", M.accept, "accept" },
    { "gx", M.reject, "reject" },
    { "gR", M.refine, "refine" },
    { "<C-c>", M.reject, "reject" },
  })
end

function request(sess, prompt)
  local s, e = range(sess)
  sess.req = (sess.req or 0) + 1
  local req = sess.req
  local function live()
    return M.sessions[sess.buf] == sess and sess.req == req
  end
  if sess.kind ~= "insert" then
    sess.dim = ui.range_hl(sess.buf, ui.ns, s, e, "AiInlineDim")
  end
  sess.spinner = ui.spinner(sess.buf, function()
    return (range(sess))
  end, provider.describe())
  set_maps(sess, { { "<C-c>", M.cancel, "cancel request" } })

  local job, err = provider.run(context.build(sess, s, e, prompt), {
    on_text = function(out)
      if not live() or sess.kind == "explain" then
        return
      end
      local lines = provider.extract(out, true)
      if lines and #lines > 0 then
        sess.spinner.status(" · receiving")
        show_proposal(sess, lines)
      end
    end,
    on_done = function(out)
      if live() then
        sess.job = nil
        on_result(sess, prompt, out)
      end
    end,
    on_error = function(msg)
      if live() then
        sess.job = nil
        finish(sess)
        notify(provider.describe() .. " failed: " .. msg, vim.log.levels.ERROR)
      end
    end,
  })
  if not job then
    finish(sess)
    return notify(err, vim.log.levels.ERROR)
  end
  sess.job = job
end

local function new_session(buf, s, e, kind)
  local sess = {
    buf = buf,
    kind = kind,
    turns = {},
    maps = {},
    original = vim.api.nvim_buf_get_lines(buf, s, e + 1, false),
    mark = ui.range_hl(buf, ui.ns, s, e, nil),
    augroup = vim.api.nvim_create_augroup("ai_inline_buf" .. buf, { clear = true }),
  }
  sess.base = kind == "insert" and context.insert_indent(buf, e) or context.common_indent(sess.original)
  M.sessions[buf] = sess
  vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
    group = sess.augroup,
    buffer = buf,
    callback = function()
      if not region_intact(sess) then
        finish(sess)
        notify("target changed, request discarded", vim.log.levels.WARN)
      end
    end,
  })
  vim.api.nvim_create_autocmd({ "BufUnload", "BufWipeout" }, {
    group = sess.augroup,
    buffer = buf,
    callback = function()
      finish(sess)
    end,
  })
  return sess
end

---@param opts? {prompt?: string, explain?: boolean}
local function begin(buf, s, e, kind, opts)
  opts = opts or {}
  if busy(buf) then
    return
  end
  local function go(prompt, explain)
    if busy(buf) or not vim.api.nvim_buf_is_valid(buf) then
      return
    end
    request(new_session(buf, s, e, explain and "explain" or kind), prompt)
  end
  if opts.prompt then
    return go(opts.prompt, opts.explain)
  end
  input.ask("󰚩 " .. provider.describe() .. (kind == "insert" and " generate" or " edit"), go)
end

---Visual mode: rewrite the selected lines.
function M.edit_selection(opts)
  local s, e = context.visual_range()
  begin(vim.api.nvim_get_current_buf(), s, e, "edit", opts)
end

---Normal mode: rewrite the enclosing function/class node, or the current line.
function M.edit(opts)
  local buf = vim.api.nvim_get_current_buf()
  local row = vim.api.nvim_win_get_cursor(0)[1] - 1
  local s, e = context.enclosing_node(buf, row, row)
  begin(buf, s or row, e or row, "edit", opts)
end

---Normal mode: generate new code below the cursor line.
function M.generate(opts)
  local row = vim.api.nvim_win_get_cursor(0)[1] - 1
  begin(vim.api.nvim_get_current_buf(), row, row, "insert", opts)
end

---Explain the selection (visual) or enclosing node (normal) in a float.
function M.explain()
  local buf = vim.api.nvim_get_current_buf()
  local s, e
  if vim.fn.mode():match("^[vV\22]") then
    s, e = context.visual_range()
  else
    local row = vim.api.nvim_win_get_cursor(0)[1] - 1
    s, e = context.enclosing_node(buf, row, row)
    s, e = s or row, e or row
  end
  begin(buf, s, e, "edit", { prompt = "Explain this code.", explain = true })
end

function M.accept()
  local sess = M.sessions[vim.api.nvim_get_current_buf()]
  if not sess or not sess.result then
    return
  end
  if not region_intact(sess) then
    finish(sess)
    return notify("target changed, proposal discarded", vim.log.levels.WARN)
  end
  local s, e = range(sess)
  local result, buf, kind = sess.result, sess.buf, sess.kind
  finish(sess)
  if kind == "insert" then
    vim.api.nvim_buf_set_lines(buf, e + 1, e + 1, false, result)
    ui.fade(buf, e + 1, e + #result)
  else
    local last = vim.api.nvim_buf_get_lines(buf, e, e + 1, false)[1]
    vim.api.nvim_buf_set_text(buf, s, 0, e, #last, result)
    ui.fade(buf, s, s + #result - 1)
  end
end

function M.reject()
  local sess = M.sessions[vim.api.nvim_get_current_buf()]
  if sess then
    finish(sess)
    notify("proposal rejected")
  end
end

function M.cancel()
  local sess = M.sessions[vim.api.nvim_get_current_buf()]
  if not sess then
    return notify("nothing to cancel")
  end
  finish(sess)
  notify("cancelled")
end

---Ask for a follow-up instruction and regenerate from the current proposal.
function M.refine(opts)
  local sess = M.sessions[vim.api.nvim_get_current_buf()]
  if not sess or not sess.result or sess.job then
    return notify("no proposal to refine", vim.log.levels.WARN)
  end
  local function go(prompt)
    if M.sessions[sess.buf] ~= sess or prompt == "" then
      return
    end
    sess.result = nil
    if sess.proposal then
      sess.proposal.clear()
      sess.proposal = nil
    end
    request(sess, prompt)
  end
  if opts and opts.prompt then
    return go(opts.prompt)
  end
  vim.ui.input({ prompt = "󰚩 Refine: " }, function(v)
    if v then
      go(vim.trim(v))
    end
  end)
end

function M.select_model()
  local items = vim.deepcopy(provider.config.models)
  table.insert(items, { custom = true })
  vim.ui.select(items, {
    prompt = "AI inline model (current: " .. provider.describe() .. ")",
    format_item = function(item)
      return item.custom and "Custom…" or provider.describe(item.provider, item.model or false)
    end,
  }, function(item)
    if not item then
      return
    end
    if not item.custom then
      return provider.set(item.provider, item.model)
    end
    local names = table.concat(vim.tbl_keys(provider.config.providers), "|")
    vim.ui.input({ prompt = "Provider (" .. names .. "): ", default = provider.config.provider }, function(p)
      if not p or p == "" then
        return
      end
      vim.ui.input({ prompt = "Model (optional): ", default = provider.config.model or "" }, function(m)
        if m then
          provider.set(vim.trim(p), vim.trim(m))
        end
      end)
    end)
  end)
end

---@param opts? {provider?: string, model?: string, timeout?: integer, providers?: table, models?: table}
function M.setup(opts)
  opts = opts or {}
  for name, p in pairs(opts.providers or {}) do
    provider.config.providers[name] = p
  end
  for k, v in pairs(opts) do
    if k ~= "providers" then
      provider.config[k] = v
    end
  end
end

provider.load_state()

return M
