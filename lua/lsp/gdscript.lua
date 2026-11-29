---@type vim.lsp.Config
return {
  -- cmd comes from nvim-lspconfig (vim.lsp.rpc.connect to Godot on GDScript_Port/6005)
  filetypes = { "gd", "gdscript", "gdscript3" },
  root_markers = { "project.godot" },
}
