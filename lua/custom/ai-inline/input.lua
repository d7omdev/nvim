local M = {}

M.file = vim.fn.stdpath("data") .. "/ai-inline-history.json"
local MAX = 50

M.presets = {
  {
    label = "Fix diagnostics",
    prompt = "Fix the reported diagnostics and any obvious bugs. Keep behavior otherwise unchanged.",
  },
  {
    label = "Add types",
    prompt = "Add precise type annotations/hints idiomatic for this language. Do not change behavior.",
  },
  { label = "Refactor", prompt = "Refactor for readability and maintainability without changing behavior." },
  {
    label = "Add docs",
    prompt = "Add concise doc comments in this language's idiomatic doc style. Do not change the code.",
  },
  { label = "Optimize", prompt = "Optimize where it measurably matters, without changing behavior." },
  { label = "Explain", prompt = "Explain this code.", explain = true },
}

function M.load()
  local f = io.open(M.file, "r")
  if not f then
    return {}
  end
  local ok, data = pcall(vim.json.decode, f:read("*a"))
  f:close()
  return (ok and type(data) == "table") and data or {}
end

function M.push(prompt)
  local list = { prompt }
  for _, p in ipairs(M.load()) do
    if p ~= prompt and #list < MAX then
      table.insert(list, p)
    end
  end
  local f = io.open(M.file, "w")
  if f then
    f:write(vim.json.encode(list))
    f:close()
  end
end

---@param cb fun(prompt: string, explain: boolean)
function M.pick(cb)
  local items = vim.deepcopy(M.presets)
  for _, h in ipairs(M.load()) do
    table.insert(items, { label = "  " .. h, prompt = h })
  end
  vim.ui.select(items, {
    prompt = "AI inline: preset / history",
    format_item = function(item)
      return item.label
    end,
  }, function(item)
    if item then
      if not item.explain then
        M.push(item.prompt)
      end
      cb(item.prompt, item.explain == true)
    end
  end)
end

---Empty input opens presets + history; Snacks.input also cycles its own history with <Up>/<Down>.
---@param cb fun(prompt: string, explain: boolean)
function M.ask(title, cb)
  vim.ui.input({ prompt = title .. " (empty: presets/history): " }, function(value)
    if value == nil then
      return
    end
    value = vim.trim(value)
    if value == "" then
      return M.pick(cb)
    end
    M.push(value)
    cb(value, false)
  end)
end

return M
