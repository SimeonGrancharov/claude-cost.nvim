local M = {}

local LOG_PATH = vim.fn.stdpath("log") .. "/claude_cost.log"

local config = {
  poll_interval_ms = 5 * 60 * 1000,
  config_path = nil,
  admin_api_key = nil,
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

  config.admin_api_key = data.admin_api_key
  config.user_email = data.user_email

  local valid = config.admin_api_key ~= nil and config.user_email ~= nil
  log(valid and "Config loaded OK" or "ERROR: Missing required config fields (admin_api_key, user_email)")
  return valid
end

local function process_response(all_data)
  local cost_by_email = {}

  for _, entry in ipairs(all_data) do
    local email = entry.actor and entry.actor.email_address
    if email then
      if not cost_by_email[email] then
        cost_by_email[email] = 0
      end
      for _, model in ipairs(entry.model_breakdown or {}) do
        local amount_cents = model.estimated_cost and model.estimated_cost.amount or 0
        cost_by_email[email] = cost_by_email[email] + amount_cents
      end
    end
  end

  local user_list = {}
  for email, total_cents in pairs(cost_by_email) do
    table.insert(user_list, { email = email, cost = total_cents / 100 })
  end

  table.sort(user_list, function(a, b)
    return a.cost > b.cost
  end)

  state.users = {}
  state.cost = nil
  state.rank = nil

  for i, user in ipairs(user_list) do
    table.insert(state.users, {
      rank = i,
      email = user.email,
      cost = user.cost,
    })
    if user.email == config.user_email then
      state.cost = user.cost
      state.rank = i
      log("Found user! Rank: #" .. i .. " Cost: $" .. string.format("%.2f", state.cost))
    end
  end

  if not state.cost then
    log("WARNING: User " .. config.user_email .. " not found in response")
  end
end

local function fetch_page(all_data, next_page)
  local today = os.date("*t")
  local start_date = string.format("%04d-%02d-01", today.year, today.month)

  local url
  if next_page then
    url = next_page
  else
    url = string.format(
      "https://api.anthropic.com/v1/organizations/usage_report/claude_code?starting_at=%s&limit=100",
      start_date
    )
  end

  log("URL: " .. url)

  local cmd = {
    "curl", "-s", url,
    "-H", "anthropic-version: 2023-06-01",
    "-H", "x-api-key: " .. config.admin_api_key,
  }

  vim.system(cmd, { text = true }, function(result)
    if result.code ~= 0 then
      log("ERROR: curl exit code " .. result.code)
      state.loading = false
      state.error = true
      return
    end

    log("Response received (" .. #result.stdout .. " bytes)")

    vim.schedule(function()
      local ok, data = pcall(vim.fn.json_decode, result.stdout)
      if not ok then
        log("ERROR: Failed to parse response JSON: " .. tostring(data))
        state.loading = false
        state.error = true
        return
      end

      if not data or not data.data then
        log("ERROR: No 'data' in response. Raw: " .. result.stdout:sub(1, 300))
        state.loading = false
        state.error = true
        return
      end

      log("Got " .. #data.data .. " entries (has_more: " .. tostring(data.has_more) .. ")")

      for _, entry in ipairs(data.data) do
        table.insert(all_data, entry)
      end

      if data.has_more and data.next_page then
        fetch_page(all_data, data.next_page)
      else
        log("All pages fetched, total entries: " .. #all_data)
        process_response(all_data)
        state.loading = false
      end
    end)
  end)
end

local function fetch()
  if state.loading then
    log("Skipping fetch - already loading")
    return
  end
  if not config.admin_api_key and not load_credentials() then
    state.error = true
    return
  end

  state.loading = true
  state.error = false
  log("Fetching cost...")

  fetch_page({}, nil)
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
