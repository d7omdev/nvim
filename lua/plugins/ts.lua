return {
  {
    "davidosomething/format-ts-errors.nvim",
    config = function()
      require("format-ts-errors").setup({
        add_markdown = true,
        start_indent_level = 0,
      })
    end,
  },
  {
    "pmizio/typescript-tools.nvim",
    enabled = function()
      -- TS7+ projects have no tsserver.js; lua/lsp/typescript.lua serves them via tsgo.
      return not (
        vim.fn.filereadable("src/App.vue") == 1
        or vim.fn.filereadable("nuxt.config.ts") == 1
        or require("lsp.typescript").ts7_cmd ~= nil
      )
    end,
    dependencies = {
      "nvim-lua/plenary.nvim",
      "neovim/nvim-lspconfig",
      "davidosomething/format-ts-errors.nvim",
    },
    ft = { "typescript", "typescriptreact", "javascript", "javascriptreact" },
    config = function()
      local api = require("typescript-tools.api")

      require("typescript-tools").setup({

        handlers = {
          ["textDocument/publishDiagnostics"] = require("lsp.typescript").publish_diagnostics,
        },

        settings = {
          -- typescript-tools only searches npm/yarn globals; fall back to bun's when the project has no local typescript
          tsserver_path = (function()
            local bun = vim.fn.expand("~/.bun/install/global/node_modules/typescript/lib/tsserver.js")
            local nm = vim.fs.find("node_modules", { upward = true, type = "directory", path = vim.uv.cwd() })[1]
            local is_local = nm and vim.uv.fs_stat(nm .. "/typescript/lib/tsserver.js") ~= nil
            return (not is_local and vim.uv.fs_stat(bun)) and bun or nil
          end)(),
          expose_as_code_action = "all",
          complete_function_calls = true,
          jsx_close_tag = {
            enable = true,
            filetypes = { "javascriptreact", "typescriptreact" },
          },
        },
        on_attach = function(_, buf)
          local function map(mode, lhs, rhs, desc)
            vim.keymap.set(mode, lhs, rhs, { buffer = buf, desc = desc })
          end
          map("n", "gd", function()
            api.go_to_source_definition(true)
          end, "Go to source definition")
          map("n", "gR", function()
            api.file_references(true)
          end, "File References")
          map({ "n", "v" }, "<leader>co", api.organize_imports, "Organize Imports")
          map({ "n", "v" }, "<leader>cS", api.sort_imports, "Sort Imports")
          map({ "n", "v" }, "<leader>cu", api.remove_unused_imports, "Remove Unused Imports")
          map({ "n", "v" }, "<leader>cM", function()
            api.add_missing_imports(true)
          end, "Add Missing Imports")
          map({ "n", "v" }, "<leader>rF", function()
            api.rename_file(true)
          end, "Rename File")
          map({ "n", "v" }, "<leader>cD", function()
            api.fix_all(true)
          end, "Fix All Diagnostics")
        end,
      })
    end,
  },
}
