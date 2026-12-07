return {
  "akinsho/bufferline.nvim",
  opts = function(_, opts)
    opts.options = opts.options or {}
    opts.options.auto_toggle_bufferline = false
  end,
  init = function()
    vim.o.showtabline = 0
  end,
}
