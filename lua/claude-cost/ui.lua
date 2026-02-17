local M = {}

function M.show(fetcher)
  local users = fetcher.get_all_users()
  local user_email = fetcher.get_user_email()
  local status = fetcher.get_status()

  if status == "idle" then
    vim.notify("Claude Cost: plugin not started", vim.log.levels.WARN)
    return
  end

  if status == "loading" and #users == 0 then
    vim.notify("Claude Cost: loading...", vim.log.levels.INFO)
    return
  end

  if status == "error" and #users == 0 then
    vim.notify("Claude Cost: error fetching data", vim.log.levels.ERROR)
    return
  end

  local lines = {}
  local highlight_line = nil

  local header = string.format("  %-4s %-30s %10s", "#", "User", "Cost")
  table.insert(lines, header)
  table.insert(lines, "  " .. string.rep("─", #header - 2))

  for _, user in ipairs(users) do
    local name = user.email:match("^(.+)@") or user.email
    local line = string.format("  %-4d %-30s %9s", user.rank, name, string.format("$%.2f", user.cost))
    table.insert(lines, line)
    if user.email == user_email then
      highlight_line = #lines
    end
  end

  local max_width = 0
  for _, line in ipairs(lines) do
    max_width = math.max(max_width, #line)
  end
  local width = max_width + 4
  local height = math.min(#lines, 20)

  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.api.nvim_set_option_value("modifiable", false, { buf = buf })
  vim.api.nvim_set_option_value("bufhidden", "wipe", { buf = buf })

  local editor_width = vim.o.columns
  local editor_height = vim.o.lines
  local row = math.floor((editor_height - height) / 2)
  local col = math.floor((editor_width - width) / 2)

  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    row = row,
    col = col,
    width = width,
    height = height,
    style = "minimal",
    border = "rounded",
    title = " Claude Code Spending ",
    title_pos = "center",
  })

  vim.api.nvim_set_option_value("winhl", "Normal:NormalFloat,FloatBorder:FloatBorder", { win = win })
  vim.api.nvim_set_option_value("cursorline", true, { win = win })

  if highlight_line then
    local ns = vim.api.nvim_create_namespace("claude_cost_highlight")
    vim.api.nvim_buf_add_highlight(buf, ns, "CurSearch", highlight_line - 1, 0, -1)
    vim.api.nvim_win_set_cursor(win, { highlight_line, 0 })
  end

  local function close()
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_close(win, true)
    end
  end

  vim.keymap.set("n", "q", close, { buffer = buf, nowait = true })
  vim.keymap.set("n", "<Esc>", close, { buffer = buf, nowait = true })
end

return M
