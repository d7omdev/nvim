---@type vim.lsp.Config
return {
  cmd = { "qml-language-server" },
  filetypes = { "qml", "qmljs" },
  root_dir = function(bufnr, on_dir)
    local fname = vim.api.nvim_buf_get_name(bufnr)
    local root = vim.fs.root(fname, function(name)
      return name == "qmldir"
        or name == "CMakeLists.txt"
        or name == ".git"
        or name:match("%.pro$") ~= nil
        or name:match("%.qmlproject$") ~= nil
    end)
    on_dir(root or vim.fs.dirname(fname))
  end,

  -- Ensure all capabilities are properly advertised
  capabilities = (function()
    local capabilities = vim.lsp.protocol.make_client_capabilities()
    capabilities.textDocument.definition = {
      dynamicRegistration = true,
      linkSupport = true,
    }
    capabilities.textDocument.hover = {
      dynamicRegistration = true,
      contentFormat = { "markdown", "plaintext" },
    }
    capabilities.textDocument.completion = {
      dynamicRegistration = true,
      completionItem = {
        snippetSupport = true,
        commitCharactersSupport = true,
        documentationFormat = { "markdown", "plaintext" },
      },
    }
    return capabilities
  end)(),

  before_init = function(params, config)
    local root = config.root_dir or vim.fn.getcwd()
    for _, dir in ipairs({ "build", "build-debug", "build-release", ".build" }) do
      local build_path = root .. "/" .. dir
      if vim.fn.isdirectory(build_path) == 1 then
        params.initializationOptions = vim.tbl_extend("force", params.initializationOptions or {}, { buildDir = build_path })
        break
      end
    end
  end,
}
