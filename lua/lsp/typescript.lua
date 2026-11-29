---@type table<string, vim.lsp.Config>

-- TypeScript 7+ (the native Go port) ships no tsserver.js, so typescript-tools
-- can never attach. It serves LSP from the platform binary instead.
local function ts7_lsp_cmd()
  local pkg = vim.fs.find("node_modules/typescript/package.json", { path = vim.fn.getcwd(), upward = true })[1]
  if not pkg then
    return nil
  end
  local ok, decoded = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(pkg), "\n"))
  end)
  if not ok or tonumber(tostring(decoded.version):match("^(%d+)") or 0) < 7 then
    return nil
  end
  local root = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(pkg)))
  local bin = vim.fn.glob(root .. "/node_modules/@typescript/typescript-*/lib/tsc", false, true)[1]
  if not bin or vim.fn.executable(bin) == 0 then
    return nil
  end
  return { bin, "--lsp", "--stdio" }
end

local ts7_cmd = ts7_lsp_cmd()

local function publish_diagnostics(err, result, ctx)
  if not result.diagnostics then
    return
  end
  local formatters = require("format-ts-errors")
  local idx = 1
  while idx <= #result.diagnostics do
    local entry = result.diagnostics[idx]
    local formatter = formatters[entry.code]
    entry.message = formatter and formatter(entry.message) or entry.message
    -- 80001: "File is a CommonJS module; it may be converted to an ES module"
    if entry.code == 80001 then
      table.remove(result.diagnostics, idx)
    else
      idx = idx + 1
    end
  end
  vim.lsp.diagnostic.on_publish_diagnostics(err, result, ctx)
end

return {
  ts7_cmd = ts7_cmd,
  publish_diagnostics = publish_diagnostics,
  -- ts_ls configuration
  ts_ls = {
    enabled = false,
  },

  -- vtsls configuration (for Vue projects)
  vtsls = {
    enabled = vim.fn.filereadable("src/App.vue") == 1 or vim.fn.filereadable("nuxt.config.ts") == 1,
  },

  -- ESLint configuration
  eslint = {
    enabled = false,
  },

  -- Vue configuration
  vue_ls = {
    -- Checked before mason prepends its bin to PATH, so look there explicitly too.
    enabled = vim.fn.executable("vue-language-server") == 1
      or vim.fn.executable(vim.fn.stdpath("data") .. "/mason/bin/vue-language-server") == 1,
  },

  -- TSGo (experimental TypeScript LSP)
  tsgo = {
    enabled = ts7_cmd ~= nil,
    cmd = ts7_cmd or { "tsgo", "--lsp", "--stdio" },
    filetypes = {
      "javascript",
      "javascriptreact",
      "javascript.jsx",
      "typescript",
      "typescriptreact",
      "typescript.tsx",
    },
    root_markers = {
      "tsconfig.json",
      "jsconfig.json",
      "package.json",
      ".git",
      "tsconfig.base.json",
    },
  },
}
