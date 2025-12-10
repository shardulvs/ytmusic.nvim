if vim.g.loaded_ytmusic then
  return
end
vim.g.loaded_ytmusic = 1

local api = vim.api

-- When the filetype is set to ytmusic (by ftdetect or manually), attach the plugin
api.nvim_create_autocmd("FileType", {
  pattern = "ytmusic",
  callback = function()
    vim.notify("ytmusic.nvim: Filetype detected (plugin), attaching...", vim.log.levels.INFO)
    require("ytmusic").attach()
  end,
})