local g = vim.g

g.toggle_theme_icon = "   "

local txt = function(str, hl)
  str = str or ""
  local a = "%#Tb" .. hl .. "#" .. str
  return a
end

vim.cmd("function! TbToggle_theme(a,b,c,d) \n lua require('base46').toggle_theme() \n endfunction")
vim.cmd("function! TbCloseAllBufs(a,b,c,d) \n lua Utils.close_all_buffers() \n endfunction")

return function(_, opts)
  local ok, colors = pcall(dofile, vim.g.base46_cache .. "colors")
  colors = ok and type(colors) == "table" and colors or {}
  local bg = colors.black or "#1E2122"
  local lightbg = colors.lightbg or "#2D3031"

  return vim.tbl_deep_extend("force", opts, {
    highlights = {
      buffer_selected = {
        bg = bg,
      },
      duplicate_selected = {
        bg = bg,
        bold = true,
      },
      duplicate_visible = {
        bg = bg,
        bold = false,
        italic = false,
      },
      duplicate = {
        bold = false,
        italic = false,
      },
      close_button_selected = {
        fg = "#CA6169",
        bg = lightbg,
      },
      separator_selected = {
        fg = bg,
        bg = bg,
      },
      modified_selected = {
        bg = lightbg,
      },
      indicator_selected = {
        bg = bg,
      },
      diagnostic = {
        bg = bg,
      },
      diagnostic_selected = {
        bg = bg,
      },
      hint_selected = {
        bg = bg,
      },
      hint_diagnostic_selected = {
        bg = bg,
      },
      info_selected = {
        bg = bg,
      },
      info_diagnostic_selected = {
        bg = bg,
      },
      warning_selected = {
        bg = bg,
      },
      warning_diagnostic_selected = {
        bg = bg,
      },
      error_selected = {
        bg = bg,
      },
      error_diagnostic_selected = {
        bg = bg,
      },
      pick_selected = {
        bg = bg,
      },
    },

    options = {
      always_show_bufferline = true,
      separator_style = { "", "" },
      buffer_close_icon = " ",
      modified_icon = " ",
      diagnostics = "nvim_lsp", -- Enable LSP diagnostics
      diagnostics_indicator = function(_, _, diagnostics_dict, _)
        local s = ""
        for e, n in pairs(diagnostics_dict) do
          local sym = e == "error" and " " or (e == "warning" and " " or "󱩎 ")
          s = s .. sym .. n .. " "
        end
        return s
      end,
      custom_areas = {
        right = function()
          local g = vim.g
          local btn = function(str, hl, func, arg)
            str = hl and txt(str, hl) or str
            arg = arg or ""
            return "%" .. arg .. "@Tb" .. func .. "@" .. str .. "%X"
          end

          local toggle_theme = {
            text = btn(g.toggle_theme_icon, "ThemeToggleBtn", "Toggle_theme"),
          }
          local close_all_bufs = {
            text = btn(" 󰅖 ", "CloseAllBufsBtn", "CloseAllBufs"),
          }
          if vim.bo.filetype == "snacks_dashboard" then
            return {}
          else
            return { toggle_theme, close_all_bufs }
          end
        end,
      },
    },
  })
end
