local function set_colors()
  local colors = dofile(vim.g.base46_cache .. "colors")
  local color_mappings = {
    RainbowRed = colors.red,
    RainbowYellow = colors.yellow,
    RainbowBlue = colors.blue,
    RainbowOrange = colors.orange,
    RainbowGreen = colors.green,
    RainbowViolet = colors.purple,
    RainbowCyan = colors.cyan,
    RainbowMagenta = colors.magenta,
    RainbowPink = colors.pink,
    RainbowBrown = colors.brown,
  }

  for name, color in pairs(color_mappings) do
    vim.api.nvim_set_hl(0, name, { fg = color })
  end
end

return {
  "HiPhish/rainbow-delimiters.nvim",
  enabled = true,
  event = "LazyFile",
  config = function()
    local rainbow_delimiters = require("rainbow-delimiters")

    set_colors()
    local group = vim.api.nvim_create_augroup("rainbow_delimiters_colors", { clear = true })
    vim.api.nvim_create_autocmd("User", { group = group, pattern = "NvThemeReload", callback = set_colors })
    vim.api.nvim_create_autocmd("ColorScheme", { group = group, callback = set_colors })

    ---@type rainbow_delimiters.config
    vim.g.rainbow_delimiters = {
      strategy = {
        [""] = rainbow_delimiters.strategy["global"],
        vim = rainbow_delimiters.strategy["local"],
      },
      query = {
        [""] = "rainbow-delimiters",
      },
      priority = {
        [""] = 110,
        lua = 210,
      },
      highlight = {
        "RainbowRed",
        "RainbowYellow",
        "RainbowBlue",
        -- "RainbowOrange",
        "RainbowGreen",
        "RainbowViolet",
        "RainbowCyan",
        "RainbowMagenta",
        "RainbowBrown",
      },
    }
  end,
}
