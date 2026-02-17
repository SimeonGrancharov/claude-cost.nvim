local M = {}

local LOG_PATH = vim.fn.stdpath("log") .. "/claude_cost.log"

local config = {
  poll_interval_ms = 5 * 60 * 1000,
  config_path = nil,
  session_key = nil,
  org_uuid = nil,
  user_email = nil,
}

local state = {
  users = {},
  cost = nil,
  rank = nil,
  timer = nil,
  loading = false,
  error = false,
  started = false,
}

local function log(msg)
  local f = io.open(LOG_PATH, "a")
  if not f then return end
  f:write(string.format("[%s] %s\n", os.date("%Y-%m-%d %H:%M:%S"), msg))
  f:close()
end

local function load_credentials()
  log("Loading config from " .. config.config_path)
  local f = io.open(config.config_path, "r")
  if not f then
    log("ERROR: Config file not found")
    return false
  end

  local content = f:read("*a")
  f:close()

  local ok, data = pcall(vim.fn.json_decode, content)
  if not ok or type(data) ~= "table" then
    log("ERROR: Failed to parse config JSON")
    return false
  end

  config.session_key = data.session_key
  config.org_uuid = data.org_uuid
  config.user_email = data.user_email

  local valid = config.session_key ~= nil and config.org_uuid ~= nil and config.user_email ~= nil
  log(valid and "Config loaded OK" or "ERROR: Missing required config fields")
  return valid
end

local function fetch()
  if state.loading then
    log("Skipping fetch - already loading")
    return
  end
  if not config.session_key and not load_credentials() then
    state.error = true
    return
  end

  state.loading = true
  state.error = false
  log("Fetching cost...")

  local today = os.date("*t")
  local start_date = string.format("%04d-%02d-01", today.year, today.month)
  local next_month = today.month + 1
  local next_year = today.year
  if next_month > 12 then
    next_month = 1
    next_year = next_year + 1
  end
  local end_date = string.format("%04d-%02d-01", next_year, next_month)

  local url = string.format(
    "https://platform.claude.com/api/claude_code/metrics_aggs/users?start_date=%s&end_date=%s&limit=50&offset=0&sort_by=total_cost_usd&sort_order=desc&organization_uuid=%s",
    start_date, end_date, config.org_uuid
  )

  log("URL: " .. url)

  local cmd = {
    "curl", "-s", url,
    "-H", "accept: */*",
    "-H", "content-type: application/json",
    "-b", string.format("sessionKey=%s; lastActiveOrg=%s", config.session_key, config.org_uuid),
    "-H", "anthropic-client-platform: web_console",
    "-H", "user-agent: Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/145.0.0.0 Safari/537.36",
  }

  vim.system(cmd, { text = true }, function(result)
    state.loading = false

    if result.code ~= 0 then
      log("ERROR: curl exit code " .. result.code)
      state.error = true
      return
    end

    log("Response received (" .. #result.stdout .. " bytes)")

    vim.schedule(function()
      local ok, data = pcall(vim.fn.json_decode, result.stdout)
      if not ok then
        log("ERROR: Failed to parse response JSON: " .. tostring(data))
        state.error = true
        return
      end

      if not data or not data.users then
        log("ERROR: No 'users' in response. Raw: " .. result.stdout:sub(1, 300))
        state.error = true
        return
      end

      log("Got " .. #data.users .. " users, looking for " .. config.user_email)

      table.sort(data.users, function(a, b)
        return tonumber(a.total_cost) > tonumber(b.total_cost)
      end)

      state.users = {}
      state.cost = nil
      state.rank = nil

      for i, user in ipairs(data.users) do
        table.insert(state.users, {
          rank = i,
          email = user.email,
          cost = tonumber(user.total_cost),
        })
        if user.email == config.user_email then
          state.cost = tonumber(user.total_cost)
          state.rank = i
          log("Found user! Rank: #" .. i .. " Cost: $" .. string.format("%.2f", state.cost))
        end
      end

      if not state.cost then
        log("WARNING: User " .. config.user_email .. " not found in response")
      end
    end)
  end)
end

function M.start(opts)
  config.poll_interval_ms = opts.poll_interval_ms or (5 * 60 * 1000)
  config.config_path = opts.config_path or vim.fn.expand("~/.claude_cost_config")

  log("=== Claude Cost plugin starting ===")
  if not load_credentials() then return end

  state.started = true
  fetch()

  state.timer = vim.fn.timer_start(config.poll_interval_ms, function()
    fetch()
  end, { ["repeat"] = -1 })

  log("Timer started (interval: " .. config.poll_interval_ms .. "ms)")
end

function M.refresh()
  log("Manual refresh triggered")
  load_credentials()
  fetch()
end

function M.get_my_cost()
  if state.cost == nil then return nil end
  return { cost = state.cost, rank = state.rank }
end

function M.get_all_users()
  return state.users
end

function M.get_status()
  if not state.started then return "idle" end
  if state.loading then return "loading" end
  if state.error then return "error" end
  return "ok"
end

function M.get_user_email()
  return config.user_email
end

function M.log_path()
  return LOG_PATH
end

return M
