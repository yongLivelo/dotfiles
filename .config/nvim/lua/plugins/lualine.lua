-- Statusline shows the file name only: no folders (LazyVim's pretty_path is the 4th lualine_c entry)
-- and no symbol breadcrumbs (Trouble/aerial/navic append them after it; <leader>cs still opens the outline).
return {
  "nvim-lualine/lualine.nvim",
  opts = function(_, opts)
    local c = opts.sections.lualine_c
    opts.sections.lualine_c = { c[1], c[2], c[3], { "filename", path = 0 } }
  end,
}
