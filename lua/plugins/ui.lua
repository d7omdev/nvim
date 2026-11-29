return {
  { "tiagovla/scope.nvim", event = "VeryLazy", config = true },
  {
    "akinsho/bufferline.nvim",
    enabled = true,
    opts = require("plugins.config.bufferline"),
  },
  {
    "mvllow/modes.nvim",
    event = "BufRead",
    enabled = true,
    config = require("plugins.config.modes"),
  },
  {
    "rachartier/tiny-inline-diagnostic.nvim",
    event = "LspAttach",
    enabled = true,
    priority = 1000, -- needs to be loaded in first
    opts = {
      preset = "simple",
      options = {
        show_source = true,
        use_icons_from_diagnostic = true,
        show_all_diags_on_cursorline = true,
      },
    },
  },

  {
    "rachartier/tiny-glimmer.nvim",
    branch = "main",
    event = "TextYankPost",
    opts = {
      default_animation = "fade",
      overwrite = {
        search = {
          enabled = false,
          default_animation = "pulse",
          next_mapping = "nzzzv",
          prev_mapping = "Nzzzv",
        },
        -- its hijack replays the old rhs via feedkeys("n"), which can't expand yanky's <Plug> maps
        paste = {
          enabled = false,
          default_animation = "reverse_fade",
          paste_mapping = "p",
          Paste_mapping = "P",
        },
        undo = {
          enabled = true,
          default_animation = {
            name = "fade",
          },
          undo_mapping = "u",
        },
        redo = {
          enabled = true,
          default_animation = {
            name = "reverse_fade",
          },
          redo_mapping = "<c-r>",
        },
      },
    },
  },
  {
    "folke/drop.nvim",
    event = "VimEnter",
    opts = {
      filetypes = { "dashboard", "alpha", "ministarter", "snacks_dashboard" },
    },
  },
}
