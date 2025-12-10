local M = {}
local loop = vim.loop or vim.uv

M.current_handle = nil
M.current_pid = nil

function M.check_dependencies()
  if vim.fn.executable("mpv") == 0 then
    return false, "'mpv' is not installed or not in PATH."
  end
  if vim.fn.executable("yt-dlp") == 0 then
    return false, "'yt-dlp' is required (latest version). Not found in PATH."
  end
  return true, nil
end

function M.stop()
  -- 1. Kill the handle we know about
  if M.current_handle and not M.current_handle:is_closing() then
    M.current_handle:kill("SIGTERM")
    M.current_handle:close()
  end

  -- 2. Double tap: If we have a PID, kill it via system command to be sure
  if M.current_pid then
    vim.fn.system({"kill", tostring(M.current_pid)})
  end

  M.current_handle = nil
  M.current_pid = nil
end

function M.play(url, on_exit_cb)
  -- STRONG STOP: Ensure absolutely nothing is running before we start
  M.stop()

  local ok, err = M.check_dependencies()
  if not ok then
    vim.notify("ytmusic.nvim: " .. err, vim.log.levels.ERROR)
    return
  end

  local stdout = loop.new_pipe(false)
  local stderr = loop.new_pipe(false)

  -- Use system yt-dlp implicitly via mpv
  local mpv_args = { "--no-video", "--loop", url }
  
  local cookies_file = os.getenv("YOUTUBE_COOKIES_FILE")
  if cookies_file and cookies_file ~= "" then
    table.insert(mpv_args, "--ytdl-raw-options=cookies=" .. cookies_file)
  end

  M.current_handle, M.current_pid = loop.spawn("mpv", {
    args = mpv_args,
    stdio = { nil, stdout, stderr }
  }, function(code, signal)
    stdout:close()
    stderr:close()
    
    local dead_pid = M.current_pid
    M.current_handle = nil
    M.current_pid = nil
    
    if on_exit_cb then
      vim.schedule(function()
        on_exit_cb(code, signal, M.last_error)
      end)
    end
  end)

  M.last_error = ""
  loop.read_start(stderr, function(err, data)
    if data then
      M.last_error = M.last_error .. data
    end
  end)
end

function M.is_playing()
  return M.current_handle ~= nil and not M.current_handle:is_closing()
end

return M