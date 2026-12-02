-- ============================================
-- LSP Configuration using vim.lsp.config (Nvim 0.11+)
-- Configs are loaded from lsp/ folder
-- ============================================

return {
  {
    "neovim/nvim-lspconfig",
    opts = function(_, opts)
      local ts = require("lsp.typescript")
      opts.diagnostics = vim.tbl_deep_extend("force", opts.diagnostics or {}, {
        virtual_text = false,
        float = {
          border = "rounded",
          max_width = 60,
          max_height = 10,
          focusable = false,
          source = true,
        },
      })
      opts.inlay_hints = vim.tbl_deep_extend("force", opts.inlay_hints or {}, {
        enabled = true,
      })
      opts.codelens = vim.tbl_deep_extend("force", opts.codelens or {}, { enabled = false })

      opts.servers = vim.tbl_deep_extend("force", opts.servers or {}, {
        ts_ls = ts.ts_ls,
        vtsls = ts.vtsls,
        tsgo = ts.tsgo,
        eslint = ts.eslint,
        vue_ls = ts.vue_ls,
        cssls = require("lsp.css").cssls,
        qmlls = require("lsp.qml"),
        intelephense = require("lsp.php").intelephense,
        laravel_ls = require("lsp.laravel_ls").laravel_ls,
        gdscript = require("lsp.gdscript"),
      })

      -- K/<S-k> belongs to Treewalker Up; LazyVim's buffer-local K hover would shadow it
      local all = opts.servers["*"] or {}
      opts.servers["*"] = all
      all.keys = all.keys or {}
      vim.list_extend(all.keys, {
        { "K", false },
        { "gh", vim.lsp.buf.hover, desc = "Hover" },
      })

      opts.setup = vim.tbl_deep_extend("force", opts.setup or {}, {
        vtsls = function(_, opts)
          opts.handlers = opts.handlers or {}
          opts.handlers["textDocument/publishDiagnostics"] = ts.publish_diagnostics
        end,

        -- GDScript custom keymaps
        gdscript = function(_, opts)
          vim.api.nvim_create_autocmd("LspAttach", {
            group = vim.api.nvim_create_augroup("user_gdscript_lsp", { clear = true }),
            callback = function(args)
              local client = vim.lsp.get_client_by_id(args.data.client_id)
              if client and client.name == "gdscript" then
                vim.keymap.set("n", "gd", vim.lsp.buf.definition, {
                  desc = "Go to definition",
                  silent = true,
                  buffer = args.buf,
                })
              end
            end,
          })
        end,

        -- QML custom setup
        qmlls = function(_, opts)
          vim.api.nvim_create_autocmd("LspAttach", {
            group = vim.api.nvim_create_augroup("user_qmlls_lsp", { clear = true }),
            callback = function(args)
              local client = vim.lsp.get_client_by_id(args.data.client_id)
              if client and client.name == "qmlls" then
                -- Explicitly set go-to-definition keymap
                vim.keymap.set("n", "gd", vim.lsp.buf.definition, {
                  desc = "Go to definition",
                  silent = true,
                  buffer = args.buf,
                })
              end
            end,
          })
        end,
      })
    end,
  },

  -- LSPSaga Configuration
  {
    "nvimdev/lspsaga.nvim",
    enabled = true,
    config = function()
      require("lspsaga").setup({
        ui = { border = "single" },
        lightbulb = { enable = false, sign = false },
        code_action = { extend_gitsigns = false, num_shortcut = true },
        diagnostic = {
          show_layout = "float",
          max_height = 0.8,
          max_width = 0.6,
          keys = { quit = { "q", "<ESC>" } },
        },
        hover = {
          max_width = 0.6,
          max_height = 0.8,
        },
      })

      -- Inject "Fix with Agentic AI" into lspsaga's code action picker.
      -- Patched here (eager) so it's always active before any LspAttach fires.
      local act = require("lspsaga.codeaction")
      local orig_send_request = act.send_request
      act.send_request = function(self, main_buf, options, callback)
        orig_send_request(self, main_buf, options, function(tuples, enriched_ctx)
          local cursor_line = vim.api.nvim_win_get_cursor(0)[1] - 1
          local diags = vim.diagnostic.get(main_buf, { lnum = cursor_line })

          if #diags > 0 then
            table.insert(tuples, {
              "agentic",
              {
                title = "  Fix with Agentic AI",
                kind = "quickfix",
                action = function()
                  local SessionRegistry = require("agentic.session_registry")
                  SessionRegistry.get_session_for_tab_page(nil, function(session)
                    session:add_current_line_diagnostics_to_context()
                    session:_handle_input_submit(
                      "Fix the diagnostic error(s) shown in the diagnostics context."
                        .. " Analyze the error carefully and make the minimal necessary changes to resolve it."
                    )
                    session.widget:show({ focus_prompt = false })
                  end)
                end,
              },
            })
          end

          callback(tuples, enriched_ctx)
        end)
      end
    end,
  },

  -- Formatting configuration
  {
    "stevearc/conform.nvim",
    optional = true,
    opts = function(_, opts)
      opts.formatters_by_ft = opts.formatters_by_ft or {}
      opts.formatters = opts.formatters or {}

      local prettier_filetypes = {
        "javascript",
        "javascriptreact",
        "typescript",
        "typescriptreact",
        "vue",
        "json",
        "css",
        "scss",
        "less",
        "html",
        "yaml",
      }

      for _, ft in ipairs(prettier_filetypes) do
        opts.formatters_by_ft[ft] = opts.formatters_by_ft[ft] or {}
        table.insert(opts.formatters_by_ft[ft], "prettierd")
      end

      opts.formatters_by_ft["php"] = { "pint", "php_cs_fixer", stop_after_first = true }
      opts.formatters_by_ft["blade"] = { "blade-formatter" }

      opts.formatters.prettierd = {
        condition = function(self, ctx)
          return vim.fs.find(
            { ".prettierrc", ".prettierrc.js", ".prettierrc.json", "prettier.config.js" },
            { path = ctx.filename, upward = true }
          )[1] or vim.g.lazyvim_prettier_needs_config ~= true
        end,
        options = {
          ["vue"] = {
            indent_script_and_style = false,
          },
        },
      }
    end,
  },
}
