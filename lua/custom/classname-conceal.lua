local M = {}

local ns = vim.api.nvim_create_namespace("classname_conceal")
local augroup = "ClassNameConceal"
local hl_group = "ClassNameConceal"
local filetypes = { "typescriptreact", "javascriptreact" }
local min_length = 20
local debounce_ms = 150

local enabled = false
local timers = {}
local saved_wo = {}
local queries = {}

local function set_hl()
  vim.api.nvim_set_hl(0, hl_group, { fg = "#38BDF8", bg = "NONE" })
end

local function get_queries(lang)
  if queries[lang] == nil then
    local ok_attr, attr = pcall(
      vim.treesitter.query.parse,
      lang,
      [[(jsx_attribute (property_identifier) @_name (#any-of? @_name "className" "class") [(string) (jsx_expression)] @value)]]
    )
    local ok_frag, frag = pcall(vim.treesitter.query.parse, lang, "(string_fragment) @frag")
    queries[lang] = ok_attr and ok_frag and { attr = attr, frag = frag } or false
  end
  return queries[lang]
end

local function get_class_ranges(bufnr)
  local results = {}
  local ok, parser = pcall(vim.treesitter.get_parser, bufnr)
  if not ok or not parser then
    return results
  end
  local q = get_queries(parser:lang())
  if not q then
    return results
  end

  for _, tree in ipairs(parser:parse()) do
    for id, value in q.attr:iter_captures(tree:root(), bufnr) do
      if q.attr.captures[id] == "value" then
        for _, frag in q.frag:iter_captures(value, bufnr) do
          if #vim.treesitter.get_node_text(frag, bufnr) >= min_length then
            table.insert(results, { frag:range() })
          end
        end
      end
    end
  end
  return results
end

local function is_target(bufnr)
  return vim.api.nvim_buf_is_valid(bufnr) and vim.tbl_contains(filetypes, vim.bo[bufnr].filetype)
end

local function set_window_opts(bufnr)
  for _, win in ipairs(vim.fn.win_findbuf(bufnr)) do
    if not saved_wo[win] then
      saved_wo[win] = { conceallevel = vim.wo[win].conceallevel, concealcursor = vim.wo[win].concealcursor }
    end
    vim.wo[win].conceallevel = 2
    vim.wo[win].concealcursor = ""
  end
end

local function set_conceal(bufnr)
  if not enabled or not is_target(bufnr) then
    return
  end

  vim.api.nvim_buf_clear_namespace(bufnr, ns, 0, -1)
  set_window_opts(bufnr)

  for _, range in ipairs(get_class_ranges(bufnr)) do
    local s_row, s_col, e_row, e_col = unpack(range)
    if e_row == s_row then
      vim.api.nvim_buf_set_extmark(bufnr, ns, s_row, s_col, {
        end_row = e_row,
        end_col = e_col,
        conceal = "󱏿",
        hl_group = hl_group,
        spell = false,
      })
    end
  end
end

local function debounced(bufnr)
  local timer = timers[bufnr]
  if not timer then
    timer = vim.uv.new_timer()
    timers[bufnr] = timer
  end
  timer:start(
    debounce_ms,
    0,
    vim.schedule_wrap(function()
      set_conceal(bufnr)
    end)
  )
end

local function stop_timer(bufnr)
  local timer = timers[bufnr]
  if timer then
    timer:stop()
    timer:close()
    timers[bufnr] = nil
  end
end

function M.enable()
  enabled = true
  set_hl()
  local group = vim.api.nvim_create_augroup(augroup, { clear = true })

  vim.api.nvim_create_autocmd("ColorScheme", { group = group, callback = set_hl })
  vim.api.nvim_create_autocmd({ "FileType", "BufWinEnter", "InsertLeave" }, {
    group = group,
    callback = function(args)
      set_conceal(args.buf)
    end,
  })
  vim.api.nvim_create_autocmd("TextChanged", {
    group = group,
    callback = function(args)
      if is_target(args.buf) then
        debounced(args.buf)
      end
    end,
  })
  vim.api.nvim_create_autocmd("BufWipeout", {
    group = group,
    callback = function(args)
      stop_timer(args.buf)
    end,
  })

  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(bufnr) then
      set_conceal(bufnr)
    end
  end
end

function M.disable()
  enabled = false
  pcall(vim.api.nvim_del_augroup_by_name, augroup)
  for bufnr in pairs(timers) do
    stop_timer(bufnr)
  end
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(bufnr) then
      vim.api.nvim_buf_clear_namespace(bufnr, ns, 0, -1)
    end
  end
  for win, opts in pairs(saved_wo) do
    if vim.api.nvim_win_is_valid(win) then
      vim.wo[win].conceallevel = opts.conceallevel
      vim.wo[win].concealcursor = opts.concealcursor
    end
  end
  saved_wo = {}
  vim.notify("ClassName conceal disabled", vim.log.levels.INFO)
end

function M.toggle()
  if enabled then
    M.disable()
  else
    M.enable()
  end
end

function M.setup()
  vim.api.nvim_create_user_command("ClassNameConcealToggle", M.toggle, {})
  vim.api.nvim_create_user_command("ClassNameConcealEnable", M.enable, {})
  vim.api.nvim_create_user_command("ClassNameConcealDisable", M.disable, {})
  M.enable()
end

return M
