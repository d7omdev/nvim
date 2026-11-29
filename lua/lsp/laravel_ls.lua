---@type table<string, vim.lsp.Config>
return {
  laravel_ls = {
    cmd = { "laravel-ls" },
    filetypes = { "php", "blade" },
    root_markers = { "artisan" },
    workspace_required = true,
    init_options = {
      php = {
        bin = vim.fn.exepath("php") ~= "" and vim.fn.exepath("php") or "php",
      },
    },
  },
}
