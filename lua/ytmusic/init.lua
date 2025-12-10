local M = {}
local player = require("ytmusic.player")
local api = vim.api
local ns_id = api.nvim_create_namespace("ytmusic")
local PLAYING_EXTMARK_ID = 1

-- State
local current_buf = nil
local animation_timer = nil
local animation_frame = 1
local spinner_frames = {
  " ▂▃▄▅", "▂ ▂▃▄", "▃▂ ▂▃", "▄▃▂ ▂", "▅▄▃▂ ", "▆▅▄▃▂", "▇▆▅▄▃", "█▇▆▅▄", "▇█▇▆▅", "▆▇█▇▆", "▅▆▇█▇", "▄▅▆▇█", "▃▄▅▆▇", "▂▃▄▅▆"
}

-- Progress Window State
local progress_win = nil
local progress_buf = nil
local progress_timer = nil
local progress_current = 0
local progress_total = 0
local progress_frame = 1

-- UI Helpers
local function close_progress()
  if progress_timer then
    progress_timer:stop()
    progress_timer:close()
    progress_timer = nil
  end
  
  if progress_win and api.nvim_win_is_valid(progress_win) then
    api.nvim_win_close(progress_win, true)
  end
  if progress_buf and api.nvim_buf_is_valid(progress_buf) then
    api.nvim_buf_delete(progress_buf, { force = true })
  end
  progress_win = nil
  progress_buf = nil
end

local function draw_progress()
  if not progress_win or not api.nvim_win_is_valid(progress_win) then return end
  
  -- ASCII Spinner
  local frames = { "|", "/", "-", "\\" }
  local spin = frames[progress_frame]
  progress_frame = (progress_frame % #frames) + 1
  
  local percentage = 0
  if progress_total > 0 then
      percentage = math.floor((progress_current / progress_total) * 100)
  end
  if progress_current > progress_total then progress_current = progress_total end

  local text = string.format(" %s Fetching: %d/%d (%d%%) ", spin, progress_current, progress_total, percentage)  
  
  api.nvim_buf_set_lines(progress_buf, 0, -1, false, { text })
  
  -- Dynamic resize
  local win_width = #text + 2
  api.nvim_win_set_config(progress_win, {
      relative = 'editor',
      row = vim.o.lines - 2,
      col = vim.o.columns - win_width - 1,
      width = win_width,
  })
end

local function start_progress_ui(total)
  progress_total = total
  progress_current = 0
  progress_frame = 1
  
  -- Create Window if needed
  if not progress_win or not api.nvim_win_is_valid(progress_win) then
    progress_buf = api.nvim_create_buf(false, true)
    local width = vim.o.columns
    local height = vim.o.lines
    local text_width = 25 -- Initial guess
    
    progress_win = api.nvim_open_win(progress_buf, false, {
      relative = 'editor',
      width = text_width,
      height = 1,
      col = width - text_width - 1,
      row = height - 2,
      anchor = 'NW',
      style = 'minimal',
      border = 'rounded',
      focusable = false,
      zindex = 50,
    })
    
    vim.o.winblend = 10 
    pcall(api.nvim_set_option_value, 'winblend', 10, { win = progress_win })
    pcall(api.nvim_set_option_value, 'winhighlight', 'Normal:NormalFloat,FloatBorder:FloatBorder', { win = progress_win })
  end
  
  -- Start Animation Loop
  if progress_timer then
    progress_timer:stop()
    progress_timer:close()
  end
  progress_timer = vim.loop.new_timer()
  progress_timer:start(0, 100, vim.schedule_wrap(draw_progress))
end

-- Plugin Logic Helpers
local function get_plugin_root()
  local str = debug.getinfo(1, "S").source:sub(2)
  return str:match("(.*)/lua/ytmusic/init.lua$")
end

local function get_playing_position()
  if not current_buf or not api.nvim_buf_is_valid(current_buf) then return nil end
  local mark = api.nvim_buf_get_extmark_by_id(current_buf, ns_id, PLAYING_EXTMARK_ID, {})
  if not mark or #mark == 0 then return nil end
  return mark[1], mark[2]
end

local function stop_playback()
  player.stop()
  
  if animation_timer then
    animation_timer:stop()
    animation_timer:close()
    animation_timer = nil
  end
  
  if current_buf and api.nvim_buf_is_valid(current_buf) then
    pcall(api.nvim_buf_del_extmark, current_buf, ns_id, PLAYING_EXTMARK_ID)
  end
  
  current_buf = nil
  vim.notify("ytmusic.nvim: Stopped", vim.log.levels.INFO)
end

local function check_and_animate()
  if not player.is_playing() then
    stop_playback()
    return
  end

  local row, col = get_playing_position()
  if not row then
    stop_playback()
    return
  end

  local lines = api.nvim_buf_get_lines(current_buf, row, row + 1, false)
  if not lines or #lines == 0 or not lines[1]:match("https?://") then
     stop_playback()
     return
  end

  local icon = spinner_frames[animation_frame]
  animation_frame = (animation_frame % #spinner_frames) + 1

  pcall(api.nvim_buf_set_extmark, current_buf, ns_id, row, 0, {
    id = PLAYING_EXTMARK_ID,
    virt_text = { { " " .. icon .. " Playing", "String" } },
    virt_text_pos = "eol",
  })
end

local function start_monitoring()
  if animation_timer then
    animation_timer:stop()
    animation_timer:close()
  end
  animation_timer = vim.loop.new_timer()
  animation_timer:start(0, 100, vim.schedule_wrap(check_and_animate))
end

local function play_song_at_line(buf, row)
  local lines = api.nvim_buf_get_lines(buf, row, row + 1, false)
  if not lines or #lines == 0 then return end
  local line_content = lines[1]
  
  local url = line_content:match("^(https?://[^%s|]+)")
  if not url then return end

  stop_playback()
  current_buf = buf

  api.nvim_buf_set_extmark(buf, ns_id, row, 0, {
    id = PLAYING_EXTMARK_ID,
    virt_text = { { " ⠋ Starting...", "Comment" } },
    virt_text_pos = "eol",
  })
  
  vim.schedule(function()
    if api.nvim_buf_is_valid(buf) and api.nvim_get_current_buf() == buf then
       pcall(api.nvim_win_set_cursor, 0, { row + 1, 0 })
    end
  end)

  vim.notify("ytmusic.nvim: Playing...", vim.log.levels.INFO)
  
  player.play(url, function(code, _, err) 
    if code ~= 0 and code ~= 143 and code ~= nil then
       vim.schedule(function()
          vim.notify("Playback Error: " .. (err or "Unknown"), vim.log.levels.ERROR)
          stop_playback()
       end)
    else
       vim.schedule(stop_playback)
    end
  end)

  start_monitoring()
end

function M.toggle_play()
  local cursor_line = api.nvim_win_get_cursor(0)[1] - 1
  local buf = api.nvim_get_current_buf()
  local line_content = api.nvim_buf_get_lines(buf, cursor_line, cursor_line + 1, false)[1]

  if not line_content then return end

  local playing_row, _ = get_playing_position()
  local is_playing_this_line = (playing_row == cursor_line and current_buf == buf)

  if is_playing_this_line then
    stop_playback()
    return
  end
  
  play_song_at_line(buf, cursor_line)
end

local function fetch_title(url, on_success, on_complete)
  local cmd = { "yt-dlp", "--get-title", url }
  local cookies_file = os.getenv("YOUTUBE_COOKIES_FILE")
  if cookies_file and cookies_file ~= "" then
    table.insert(cmd, "--cookies")
    table.insert(cmd, cookies_file)
  end

  vim.fn.jobstart(cmd, {
    stdout_buffered = true,
    on_stdout = function(_, data)
      if not data then return end
      local title = nil
      for _, line in ipairs(data) do
          if line and line ~= "" then
              title = line
              break
          end
      end
      if title then
        title = title:gsub("&#39;", "'")
        title = title:gsub("&quot;", '"')
        title = title:gsub("&amp;", '&')
        on_success(title)
      end
    end,
    on_exit = function()
       if on_complete then on_complete() end
    end
  })
end

function M.scan_and_fetch_titles(buf)
  buf = buf or api.nvim_get_current_buf()
  if not api.nvim_buf_is_valid(buf) then return end

  local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
  local tasks = {}
  
  -- Collect all lines that need fetching (Raw URL and NO '|')
  for i, line in ipairs(lines) do
    if line:match("^https?://") and not line:match("|") then
       local url = line:match("^(https?://[^%s]+)")
       if url then
         table.insert(tasks, { url = url, original_line = line })
       end
    end
  end

  local total = #tasks
  if total == 0 then return end

  start_progress_ui(total)

  for _, task in ipairs(tasks) do
     fetch_title(task.url, function(title)
        -- ON SUCCESS: Update the buffer
        if not api.nvim_buf_is_valid(buf) then return end
        
        -- We need to find the line again because it might have moved
        local cur_lines = api.nvim_buf_get_lines(buf, 0, -1, false)
        for idx, l in ipairs(cur_lines) do
           -- Match URL and ensure it doesn't already have a title (optimistic check)
           if l:find(task.url, 1, true) and not l:find("|") then
               local new_line = task.url .. " | " .. title
               api.nvim_buf_set_lines(buf, idx-1, idx, false, { new_line })
               break
           end
        end
     end, function()
        -- ON COMPLETE (Success or Fail)
        progress_current = progress_current + 1
        
        if progress_current >= progress_total then
             -- Close after short delay
             vim.defer_fn(close_progress, 1500)
        end
     end)
  end
end

function M.attach()
  local buf = api.nvim_get_current_buf()
  
  api.nvim_create_user_command("YtStop", function()
      stop_playback()
  end, {})
  
  api.nvim_create_user_command("FetchTitles", function()
      M.scan_and_fetch_titles(api.nvim_get_current_buf())
  end, {})

  local mpv_ok, mpv_err = player.check_dependencies()
  if not mpv_ok then
      vim.notify(mpv_err, vim.log.levels.ERROR)
      return
  end

  vim.keymap.set("n", "<CR>", M.toggle_play, { buffer = buf, desc = "Toggle Music Playback" })

  vim.defer_fn(function()
    if api.nvim_buf_is_valid(buf) then
        M.scan_and_fetch_titles(buf)
    end
  end, 500)
  
  api.nvim_create_autocmd("BufHidden", {
    buffer = buf,
    callback = function()
       if current_buf == buf then stop_playback() end
    end
  })
end

return M