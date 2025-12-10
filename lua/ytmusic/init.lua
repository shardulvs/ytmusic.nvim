local M = {}
local player = require("ytmusic.player")
local api = vim.api
local ns_id = api.nvim_create_namespace("ytmusic")
local PLAYING_EXTMARK_ID = 1

-- State
local current_buf = nil
local animation_timer = nil
local animation_frame = 1
-- 5-char wide wave animation
local spinner_frames = {
  " ▂▃▄▅", "▂ ▂▃▄", "▃▂ ▂▃", "▄▃▂ ▂", "▅▄▃▂ ", "▆▅▄▃▂", "▇▆▅▄▃", "█▇▆▅▄", "▇█▇▆▅", "▆▇█▇▆", "▅▆▇█▇", "▄▅▆▇█", "▃▄▅▆▇", "▂▃▄▅▆"
}

-- Helper to get where the song is currently playing (row, col)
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
  -- 1. Check if player is actually running
  if not player.is_playing() then
    stop_playback()
    return
  end

  -- 2. Check if buffer and extmark still exist
  local row, col = get_playing_position()
  if not row then
    stop_playback()
    return
  end

  -- 3. Check if the line content is still valid
  local lines = api.nvim_buf_get_lines(current_buf, row, row + 1, false)
  if not lines or #lines == 0 or not lines[1]:match("https?://") then
     stop_playback()
     return
  end

  -- 4. Update Animation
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

local function fetch_title(url, callback)
  -- Use global yt-dlp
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
        callback(title)
      end
    end
  })
end

function M.scan_and_fetch_titles()
  local buf = api.nvim_get_current_buf()
  local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
  
  for i, line in ipairs(lines) do
    if line:match("^https?://") and not line:match("|") then
       local url = line:match("^(https?://[^%s]+)")
       if url then
         fetch_title(url, function(title)
            if not api.nvim_buf_is_valid(buf) then return end
            -- Simple re-scan for safety
            local cur_lines = api.nvim_buf_get_lines(buf, 0, -1, false)
            for idx, l in ipairs(cur_lines) do
               if l:find(url, 1, true) and not l:find("|") then
                   local new_line = url .. " | " .. title
                   api.nvim_buf_set_lines(buf, idx-1, idx, false, { new_line })
                   break
               end
            end
         end)
       end
    end
  end
end

function M.toggle_play()
  local cursor_line = api.nvim_win_get_cursor(0)[1] - 1
  local buf = api.nvim_get_current_buf()
  local line_content = api.nvim_buf_get_lines(buf, cursor_line, cursor_line + 1, false)[1]

  if not line_content then return end

  -- Logic: Are we currently playing THIS line?
  local playing_row, _ = get_playing_position()
  local is_playing_this_line = (playing_row == cursor_line and current_buf == buf)

  -- ALWAYS stop first.
  stop_playback()

  -- If we were just playing this line, we are done (toggle off).
  if is_playing_this_line then
    return
  end

  -- If not playing this line, verify it has a URL
  local url = line_content:match("^(https?://[^%s|]+)")
  if not url then
     return
  end

  -- Start new song
  current_buf = buf
  
  api.nvim_buf_set_extmark(buf, ns_id, cursor_line, 0, {
    id = PLAYING_EXTMARK_ID,
    virt_text = { { " ⠋ Starting...", "Comment" } },
    virt_text_pos = "eol",
  })

  vim.notify("ytmusic.nvim: Requesting playback...", vim.log.levels.INFO)
  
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

function M.attach()
  local buf = api.nvim_get_current_buf()
  
  api.nvim_create_user_command("YtStop", function()
      stop_playback()
  end, {})

  local mpv_ok, mpv_err = player.check_dependencies()
  if not mpv_ok then
      vim.notify(mpv_err, vim.log.levels.ERROR)
      return
  end

  vim.keymap.set("n", "<CR>", M.toggle_play, { buffer = buf, desc = "Toggle Music Playback" })

  M.scan_and_fetch_titles()
  
  api.nvim_create_autocmd("BufHidden", {
    buffer = buf,
    callback = function()
       if current_buf == buf then stop_playback() end
    end
  })
end

return M