return {
  {
    "delphinus/md-render.nvim",
    ft = "markdown",
    cmd = "MdRender",
    version = "*",
    dependencies = {
      { "nvim-tree/nvim-web-devicons", version = "*" }, -- optional: file type icons in code blocks
      { "delphinus/budoux.lua", version = "*" }, -- optional: CJK phrase-level line breaking
    },
    init = function()
      vim.api.nvim_create_autocmd("FileType", {
        pattern = "markdown",
        group = vim.api.nvim_create_augroup("md_render_auto", { clear = true }),
        callback = function(ev)
          -- LSP hover, picker previews and plugin scratch buffers are markdown too; only real files
          if vim.bo[ev.buf].buftype ~= "" or vim.b[ev.buf].md_render then return end
          vim.schedule(function()
            if vim.api.nvim_get_current_buf() == ev.buf then vim.cmd "silent! MdRender auto on" end
          end)
        end,
      })
    end,
    keys = {
      { "<leader>mr", "<cmd>MdRender toggle<cr>", desc = "Markdown: source/render toggle" },
      { "<leader>ma", "<cmd>MdRender auto toggle<cr>", desc = "Markdown: auto render toggle" },
      { "<leader>mv", "<cmd>vert MdRender split<cr>", desc = "Markdown: render in vsplit" },
      { "<leader>mh", "<cmd>MdRender split<cr>", desc = "Markdown: render in split" },
      { "<leader>mp", "<Plug>(md-render-preview)", desc = "Markdown: float preview" },
      { "<leader>mt", "<Plug>(md-render-preview-tab)", desc = "Markdown: tab preview" },
      { "<leader>md", "<Plug>(md-render-demo)", desc = "Markdown: render demo" },
    },
  },
}
