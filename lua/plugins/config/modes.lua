return function()
  require("modes").setup({
    line_opacity = 0.2,
    set_cursorline = false,
    set_number = false,
    ignore = { "snacks_picker_input", "snacks_dashboard", "minifiles" },
  })

  -- modes.nvim's *:n reset calls :redraw synchronously; when snacks runs `norm! zzze`
  -- from a prompt buffer that redraw fires mid-:normal and shifts the insert cursor
  -- one column left. Deferring the reset one tick keeps the highlight behavior intact.
  for _, au in ipairs(vim.api.nvim_get_autocmds({ event = "ModeChanged", pattern = { "*:n", "*:ni*" } })) do
    local info = au.callback and debug.getinfo(au.callback, "S")
    if info and info.short_src:find("modes.nvim", 1, true) then
      local reset = au.callback
      vim.api.nvim_del_autocmd(au.id)
      vim.api.nvim_create_autocmd("ModeChanged", {
        pattern = au.pattern,
        callback = function()
          vim.schedule(reset)
        end,
      })
    end
  end
end

