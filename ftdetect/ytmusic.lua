vim.api.nvim_create_autocmd({ "BufRead", "BufNewFile" }, {
  pattern = "*.ytmusic",
  command = "set filetype=ytmusic",
})
