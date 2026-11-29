local autocmd = vim.api.nvim_create_autocmd
local function augroup(name)
  return vim.api.nvim_create_augroup("user_" .. name, { clear = true })
end

vim.filetype.add({
  pattern = {
    [".*%.blade%.php"] = "blade",
  },
  filename = {
    [".aliasesrc"] = "zsh",
  },
})

local gdproject = io.open(vim.fn.getcwd() .. "/project.godot", "r")
if gdproject then
  io.close(gdproject)
  local godotserver = io.open("./godothost", "r")
  if godotserver then
    io.close(godotserver)
  else
    vim.fn.serverstart("./godothost")
  end
end

-- Auto save buffer on leave (debounced per buffer)
local save_timers = {}
autocmd({ "BufLeave", "FocusLost" }, {
  group = augroup("autosave"),
  callback = function(args)
    local buf = args.buf
    if save_timers[buf] then
      vim.fn.timer_stop(save_timers[buf])
    end
    save_timers[buf] = vim.fn.timer_start(200, function()
      save_timers[buf] = nil
      if
        not vim.api.nvim_buf_is_valid(buf)
        or vim.bo[buf].buftype ~= ""
        or vim.bo[buf].readonly
        or not vim.bo[buf].modifiable
      then
        return
      end
      vim.api.nvim_buf_call(buf, function()
        vim.cmd("silent! update")
      end)
    end)
  end,
})

-- Remove trailing whitespace on save
autocmd("BufWritePre", {
  group = augroup("trim_whitespace"),
  callback = function(args)
    -- markdown hard breaks and diff context lines rely on trailing spaces
    if vim.tbl_contains({ "markdown", "diff", "gitcommit", "mail" }, vim.bo[args.buf].filetype) then
      return
    end
    -- stripping would invalidate a pending AI inline proposal
    local ai = package.loaded["custom.ai-inline"]
    if ai and ai.sessions[args.buf] then
      return
    end
    local view = vim.fn.winsaveview()
    vim.cmd([[silent! keeppatterns %s/\s\+$//e]])
    vim.fn.winrestview(view)
  end,
})

autocmd("FileType", {
  group = augroup("hyprlang_commentstring"),
  pattern = "hyprlang",
  callback = function()
    vim.bo.commentstring = "# %s"
  end,
})

-- PHP: override gR with grep-based references (LSP gR unreliable in PHP)
autocmd("FileType", {
  group = augroup("php_references"),
  pattern = { "php", "blade" },
  callback = function(args)
    vim.keymap.set("n", "gR", function()
      require("custom.utils").php_goto_references()
    end, { buffer = args.buf, silent = true, desc = "PHP: Grep references" })
  end,
})

-- typeof hint: virtual line under `typeof X` with up-arrow + resolved type
require("custom.typeof-hint").setup()

-- Listen for opencode events
autocmd("User", {
  group = augroup("opencode_events"),
  pattern = "OpencodeEvent",
  callback = function(args)
    if args.data and args.data.type == "session.idle" then
      vim.notify("Opencode finished responding")
    end
  end,
})
