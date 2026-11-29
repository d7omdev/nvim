local M = {}
local hl = vim.api.nvim_set_hl

local function load_colors()
  local colors = dofile(vim.g.base46_cache .. "colors")
  _G.Colors = colors
  M.is_transparent = require("custom.utils").is_transparent_theme()
  return colors
end

local colors = load_colors()

local function apply_explicit(c)
  if not M.is_transparent then
    hl(0, "TelescopeBorder", { fg = "#242728", bg = "#242728" })
    hl(0, "SnacksPickerBorder", { fg = "#1E2122", bg = "#1E2122" })
    hl(0, "SnacksPickerInputBorder", { fg = "#242728", bg = "#242728" })
  else
    hl(0, "SnacksPickerBorder", { fg = "#1E2122", bg = "None" })
    hl(0, "AvantePromptInput", { fg = c.white, bg = "#1E2122" })
    hl(0, "AvantePromptInputBorder", { fg = "#2D3031", bg = "#1E2122" })
    hl(0, "TinyInlineDiagnosticVirtualTextArrow", { fg = c.white, bg = "NONE" })
  end
  hl(0, "St_HtmlServer", { fg = c.teal, bg = "NONE" })
end

local highlight_maps = {
  -- Basic mappings
  menu = {
    ["BlinkCmpMenu"] = "CmpPmenu",
    ["BlinkCmpMenuBorder"] = "CmpBorder",
    ["BlinkCmpDoc"] = "CmpDoc",
    ["BlinkCmpDocBorder"] = "CmpDocBorder",
    ["BlinkCmpMenuSelection"] = "CmpSel",
  },

  lspSaga = {
    ["HoverNormal"] = "CmpPmenu",
    ["HoverBorder"] = "CmpDocBorder",
  },

  -- Label mappings
  label = {
    ["BlinkCmpLabel"] = "CmpItemAbbr",
    ["BlinkCmpLabelMatch"] = "CmpItemAbbrMatch",
  },

  -- Additional UI elements
  ui = {
    ["BlinkCmpScrollBarThumb"] = "CmpBorder",
    ["BlinkCmpScrollBarGutter"] = "CmpPmenu",
    ["BlinkCmpSignatureHelp"] = "CmpDoc",
    ["BlinkCmpSignatureHelpBorder"] = "CmpDocBorder",
    ["BlinkCmpSignatureHelpActiveParameter"] = "CmpItemAbbrMatch",
    ["BlinkCmpGhostText"] = "CmpBorder",
    ["BlinkCmpDocSeparator"] = "CmpDocBorder",
    ["BlinkCmpDocCursorLine"] = "PmenuSel",
  },

  -- SnacksPicker mappings to Telescope highlights
  snacksPicker = {
    ["SnacksPickerBorder"] = "TelescopeBorder",
    ["SnacksPickerInput"] = "TelescopePromptNormal",
    ["SnacksPickerInputBorder"] = "TelescopePromptBorder",
    ["SnacksPickerBoxBorder"] = "TelescopeBorder",
    ["SnacksPickerTitle"] = "TelescopePromptTitle",
    ["SnacksPickerBoxTitle"] = "TelescopePromptTitle",
    ["SnacksPickerList"] = "TelescopePromptNormal",
    ["SnacksPickerPrompt"] = "TelescopePromptPrefix",
    ["SnacksPickerPreviewTitle"] = "TelescopePreviewTitle",
    ["SnacksPickerPreview"] = "TelescopePreviewNormal",
    ["SnacksPickerToggle"] = "TelescopeSelectionCaret",
    ["SnacksNormal"] = "TelescopeNormal",
    ["SnacksBackdrop"] = "TelescopeNormal",
  },

  minifiles = {
    ["MiniFilesBorder"] = "Comment",
    ["MiniFilesBorderModified"] = "TelescopeBorder",
    ["MiniFilesDirectory"] = "TelescopePreviewDirectory",
    -- ["MiniFilesFile"] = "TelescopePreviewNormal",
    ["MiniFilesNormal"] = "TelescopeNormal",
    ["MiniFilesTitle"] = "TelescopePreviewTitle",
    ["MiniFilesTitleFocused"] = "TelescopePromptTitle",
  },

  misc = {
    ["SagaBorder"] = "@symbol",
  },
}

-- Kind mappings table
local kind_types = {
  "SuperMaven",
  "TabNine",
  "Codium",
  "Copilot",
  "TypeParameter",
  "Operator",
  "Event",
  "Value",
  "Struct",
  "EnumMember",
  "Reference",
  "Color",
  "Interface",
  "File",
  "Class",
  "Unit",
  "Enum",
  "Property",
  "Module",
  "Folder",
  "Constructor",
  "Method",
  "Keyword",
  "Type",
  "Structure",
  "Text",
  "Snippet",
  "Variable",
  "Identifier",
  "Function",
  "Constant",
  "Field",
}

function M.setup_highlights()
  for _, group in pairs(highlight_maps) do
    for blink_hl, cmp_hl in pairs(group) do
      vim.cmd(string.format("hi! link %s %s", blink_hl, cmp_hl))
    end
  end

  for _, kind in ipairs(kind_types) do
    local blink_hl = string.format("BlinkCmpKind%s", kind)
    local cmp_hl = string.format("CmpItemKind%s", kind)
    vim.cmd(string.format("hi! link %s %s", blink_hl, cmp_hl))
  end
  apply_explicit(colors)
end

-- ========================
-- Custom highlights
-- ========================

function M.set_hl(group, fg, bg, opts)
  opts = opts or {}
  opts.fg = fg
  opts.bg = bg
  hl(0, group, opts)
end

function M.apply_highlights()
  M.statusline_bg = Snacks.util.color("StatusLine", "bg")
  M.file_bg = Snacks.util.color("St_file", "bg")
  M.highlights = {
    St_macro_recording = { fg = "#CA6169", bg = M.statusline_bg, opts = { bold = true } },
    Updates = { fg = colors.teal, bg = "NONE" },
    St_Updates_Icon = { fg = colors.teal, bg = "NONE" },
    St_Updates_sep = { fg = colors.teal, bg = M.statusline_bg },
  }
  for group, highlight in pairs(M.highlights) do
    M.set_hl(group, highlight.fg, highlight.bg, highlight.opts)
  end
end

M.apply_highlights()

local group = vim.api.nvim_create_augroup("custom_hl", { clear = true })
local function reload()
  colors = load_colors()
  M.setup_highlights()
  M.apply_highlights()
end
vim.api.nvim_create_autocmd("User", { group = group, pattern = "NvThemeReload", callback = reload })
vim.api.nvim_create_autocmd("ColorScheme", { group = group, callback = reload })

return M
