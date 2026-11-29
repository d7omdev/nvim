local M = {}

M.ns = vim.api.nvim_create_namespace("ai_inline")
M.prop_ns = vim.api.nvim_create_namespace("ai_inline_proposal")
local prop_ns = M.prop_ns
local fade_ns = vim.api.nvim_create_namespace("ai_inline_fade")
local SPINNER = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }
local FADE_STEPS, FADE_MS = 8, 50
local REVEAL_TICK_MS, REVEAL_TICKS = 16, 36
local fade_ready = false

local function animate()
  return not vim.g.ai_inline_no_animation
end

local function blend(a, b, t)
  local function ch(x, shift)
    return math.floor(x / 2 ^ shift) % 256
  end
  local out = 0
  for _, shift in ipairs({ 16, 8, 0 }) do
    out = out + math.floor(ch(a, shift) + (ch(b, shift) - ch(a, shift)) * t + 0.5) * 2 ^ shift
  end
  return out
end

function M.setup_highlights()
  for name, link in pairs({
    AiInlineAdd = "DiffAdd",
    AiInlineDelete = "DiffDelete",
    AiInlineDim = "Comment",
    AiInlineSpinner = "DiagnosticInfo",
    AiInlineHint = "Comment",
    AiInlineKey = "Special",
  }) do
    vim.api.nvim_set_hl(0, name, { link = link, default = true })
  end
  local add = vim.api.nvim_get_hl(0, { name = "AiInlineAdd", link = false }).bg
  local normal = vim.api.nvim_get_hl(0, { name = "Normal", link = false }).bg
    or (vim.o.background == "dark" and 0x000000 or 0xffffff)
  fade_ready = add ~= nil
  for i = 1, FADE_STEPS do
    vim.api.nvim_set_hl(0, "AiInlineFade" .. i, add and { bg = blend(add, normal, i / FADE_STEPS) } or {})
  end
end

local group = vim.api.nvim_create_augroup("ai_inline_hl", { clear = true })
vim.api.nvim_create_autocmd("ColorScheme", { group = group, callback = M.setup_highlights })
vim.api.nvim_create_autocmd("User", { group = group, pattern = "NvThemeReload", callback = M.setup_highlights })

local function new_timer()
  local timer = vim.uv.new_timer()
  return timer,
    function()
      if timer and not timer:is_closing() then
        timer:stop()
        timer:close()
      end
    end
end

---Linewise highlight over 0-based inclusive rows [s,e].
function M.range_hl(buf, ns, s, e, hl, id)
  local last = vim.api.nvim_buf_get_lines(buf, e, e + 1, false)[1] or ""
  local ok, mark = pcall(vim.api.nvim_buf_set_extmark, buf, ns or M.ns, s, 0, {
    id = id,
    end_row = e,
    end_col = #last,
    end_right_gravity = true,
    hl_group = hl,
    hl_eol = hl and true or nil,
    priority = 200,
  })
  return ok and mark or nil
end

---@param get_row fun(): integer|nil
function M.spinner(buf, get_row, label)
  local start, frame, status, id, stopped = vim.uv.hrtime(), 0, "", nil, false
  local timer, close = new_timer()
  local function draw()
    if stopped or not vim.api.nvim_buf_is_valid(buf) then
      return
    end
    local row = get_row()
    if not row then
      return
    end
    frame = frame % #SPINNER + 1
    local text = string.format(" %s %s %.1fs%s ", SPINNER[frame], label, (vim.uv.hrtime() - start) / 1e9, status)
    local ok, mark = pcall(vim.api.nvim_buf_set_extmark, buf, M.ns, row, 0, {
      id = id,
      virt_text = { { text, "AiInlineSpinner" } },
      virt_text_pos = "eol",
    })
    id = ok and mark or id
  end
  timer:start(0, 80, vim.schedule_wrap(draw))
  return {
    status = function(s)
      status = s
    end,
    stop = function()
      stopped = true
      close()
      if id then
        pcall(vim.api.nvim_buf_del_extmark, buf, M.ns, id)
      end
    end,
  }
end

local function display(buf, line)
  return (line:gsub("\t", string.rep(" ", vim.bo[buf].tabstop)))
end

---Inline diff: original rows [s,e] marked as deleted (unless insert) and proposed lines as virt_lines below e.
function M.proposal(buf, s, e, is_edit)
  local del_id = is_edit and M.range_hl(buf, prop_ns, s, e, "AiInlineDelete") or nil
  local ok, add_id = pcall(vim.api.nvim_buf_set_extmark, buf, prop_ns, e, 0, {})
  add_id = ok and add_id or nil
  local target, shown, total, step = {}, 0, 0, 8
  local timer, close = nil, function() end
  local self = {}

  local function render()
    if not vim.api.nvim_buf_is_valid(buf) then
      return
    end
    local pos = add_id and vim.api.nvim_buf_get_extmark_by_id(buf, prop_ns, add_id, {}) or {}
    if not pos[1] then
      return
    end
    local win = vim.fn.bufwinid(buf)
    local width = vim.api.nvim_win_get_width(win ~= -1 and win or 0)
    local virt, budget = {}, shown
    for _, line in ipairs(target) do
      if budget <= 0 then
        break
      end
      local part = budget >= #line and line
        or line:sub(1, vim.str_byteindex(line, "utf-32", vim.str_utfindex(line, "utf-32", budget, false), false))
      budget = budget - #line - 1
      table.insert(virt, {
        { part, "AiInlineAdd" },
        { string.rep(" ", math.max(0, width - vim.fn.strdisplaywidth(part))), "AiInlineAdd" },
      })
    end
    pcall(vim.api.nvim_buf_set_extmark, buf, prop_ns, pos[1], 0, { id = add_id, virt_lines = virt })
  end

  function self.set(lines)
    target = vim.tbl_map(function(l)
      return display(buf, l)
    end, lines)
    total = 0
    for _, l in ipairs(target) do
      total = total + #l + 1
    end
    step = math.max(8, math.ceil((total - shown) / REVEAL_TICKS))
    if not animate() then
      shown = total
      return render()
    end
    if timer then
      return
    end
    timer, close = new_timer()
    timer:start(
      0,
      REVEAL_TICK_MS,
      vim.schedule_wrap(function()
        shown = math.min(total, shown + step)
        render()
        if shown >= total then
          close()
          timer = nil
        end
      end)
    )
  end

  function self.hint(keys)
    local chunks = { { "  ", "AiInlineHint" } }
    for _, k in ipairs(keys) do
      vim.list_extend(chunks, { { k[1], "AiInlineKey" }, { " " .. k[2] .. "  ", "AiInlineHint" } })
    end
    local row = del_id and vim.api.nvim_buf_get_extmark_by_id(buf, prop_ns, del_id, {})[1] or s
    pcall(vim.api.nvim_buf_set_extmark, buf, prop_ns, row or s, 0, { virt_text = chunks, virt_text_pos = "eol" })
  end

  function self.clear()
    close()
    timer = nil
    pcall(vim.api.nvim_buf_clear_namespace, buf, prop_ns, 0, -1)
  end

  return self
end

---Fade a just-inserted region from the add color to the normal background.
function M.fade(buf, s, e)
  if not animate() or not fade_ready or e < s then
    return
  end
  local step, id = 0, nil
  local timer, close = new_timer()
  timer:start(
    0,
    FADE_MS,
    vim.schedule_wrap(function()
      step = step + 1
      if step > FADE_STEPS or not vim.api.nvim_buf_is_valid(buf) then
        close()
        return pcall(vim.api.nvim_buf_clear_namespace, buf, fade_ns, 0, -1)
      end
      local pos = id and vim.api.nvim_buf_get_extmark_by_id(buf, fade_ns, id, { details = true }) or {}
      local fs, fe = pos[1] or s, pos[3] and pos[3].end_row or e
      id = M.range_hl(buf, fade_ns, fs, fe, "AiInlineFade" .. step, id)
    end)
  )
end

function M.explain(text, title)
  local lines = vim.split(vim.trim(text), "\n")
  local ok, Snacks = pcall(require, "snacks")
  if ok and Snacks.win then
    return Snacks.win({
      text = lines,
      ft = "markdown",
      title = " " .. title .. " ",
      width = 0.6,
      height = 0.6,
      border = "rounded",
      wo = { wrap = true, linebreak = true, conceallevel = 2 },
      keys = { q = "close" },
    })
  end
  vim.lsp.util.open_floating_preview(
    lines,
    "markdown",
    { border = "rounded", max_width = 100, max_height = 30, focus_id = "ai_inline_explain" }
  )
end

M.setup_highlights()

return M
