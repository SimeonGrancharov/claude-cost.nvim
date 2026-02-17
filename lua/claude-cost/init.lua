local M = {}

local fetcher = require("claude-cost.fetcher")
local ui = require("claude-cost.ui")

function M.setup(opts)
  opts = opts or {}
  fetcher.start({
    poll_interval_ms = opts.poll_interval_ms,
    config_path = opts.config_path,
  })

  vim.api.nvim_create_user_command("ClaudeCost", function()
    M.show()
  end, { desc = "Show Claude Code spending leaderboard" })
end

function M.lualine()
  local status = fetcher.get_status()
  if status == "loading" then return "CC ..." end
  if status == "error" then return "CC err" end

  local data = fetcher.get_my_cost()
  if data then
    local rank_str = data.rank and string.format(" (%d)", data.rank) or ""
    return string.format("$%.2f%s", data.cost, rank_str)
  end

  return ""
end

function M.show()
  ui.show(fetcher)
end

function M.refresh()
  fetcher.refresh()
end

function M.log_path()
  return fetcher.log_path()
end

return M
