-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here
local opt = vim.opt

vim.g.lazygit_config = true
vim.g.lazyvim_php_lsp = "intelephense"
vim.g.node_host_prog = vim.fn.expand("$HOME") .. "/.bun/bin/neovim-node-host"

-- Disable unused language-host providers (silences checkhealth warnings)
vim.g.loaded_perl_provider = 0
vim.g.loaded_ruby_provider = 0

-- tmux masks the real terminal (TERM_PROGRAM=tmux), so snacks.image can't auto-detect
-- kitty/ghostty graphics support. The terminal's own env vars survive into tmux, so bridge
-- them to snacks' SNACKS_<TERM> override hook to force-enable the correct protocol.
if vim.env.KITTY_WINDOW_ID then
  vim.env.SNACKS_KITTY = "1"
elseif vim.env.GHOSTTY_RESOURCES_DIR or vim.env.GHOSTTY_BIN_DIR then
  vim.env.SNACKS_GHOSTTY = "1"
end

opt.clipboard = "unnamedplus"

-- Make cursor blink
opt.guicursor = {
  "n-v-c:block,i-ci-ve:ver25,r-cr:hor20,o:hor50",
  "a:blinkwait700-blinkoff400-blinkon250-Cursor/lCursor",
  "sm:block-blinkwait175-blinkoff150-blinkon175",
}
-- Set tab width
opt.expandtab = false
opt.tabstop = 4
opt.shiftwidth = 4

vim.cmd([[cab Wq wq]])

vim.cmd([[tnoremap <C-A-_> pwd\|wl-copy<CR><C-\><C-n>:cd <C-r>+<CR>]])

opt.fillchars = {
  diff = "╱",
}

opt.diffopt = {
  "internal",
  "filler",
  "closeoff",
  "context:12",
  "algorithm:histogram",
  "linematch:200",
  "indent-heuristic",
}

opt.fillchars:append({ eob = " " })

opt.redrawtime = 1500
opt.ttimeoutlen = 10

-- Better search performance
opt.inccommand = "split" -- Show preview of substitutions

opt.exrc = true
opt.secure = true

vim.g.suda_smart_edit = 1
