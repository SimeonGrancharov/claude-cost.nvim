# claude-cost.nvim

Neovim plugin to track Claude Code spending across your org — statusline component + leaderboard modal.

## Features

- **Statusline component** — shows your current month spend and rank (e.g. `$206.47 (2)`)
- **Leaderboard modal** — floating window with full org spending breakdown via `:ClaudeCost`
- Async polling with configurable interval
- Logs to `stdpath("log")/claude_cost.log`

## Requirements

- Neovim >= 0.10
- `curl` in PATH
- An Anthropic Admin API key (created in Console → Settings → Admin Keys)
- A `~/.claude_cost_config` JSON file with your credentials:

```json
{
  "admin_api_key": "sk-ant-admin-...",
  "user_email": "you@company.com"
}
```

To create an Admin API key, go to [console.anthropic.com](https://console.anthropic.com) → Settings → Admin Keys. Admin API keys don't expire, so you won't need to rotate them regularly.

## Installation

### [lazy.nvim](https://github.com/folke/lazy.nvim)

```lua
{
  "SimeonGrancharov/claude-cost.nvim",
  config = function()
    require("claude-cost").setup()
  end,
}
```

## Configuration

```lua
require("claude-cost").setup({
  poll_interval_ms = 5 * 60 * 1000,       -- default: 5 minutes
  config_path = "~/.claude_cost_config",   -- credentials file path
})
```

## Usage

### Lualine component

```lua
lualine_x = {
  { function() return require("claude-cost").lualine() end },
}
```

### Leaderboard modal

```vim
:ClaudeCost
```

Or via keymap:

```lua
vim.keymap.set("n", "<leader>cc", function()
  require("claude-cost").show()
end)
```

### Force refresh

```lua
require("claude-cost").refresh()
```

### Check log file

```lua
:lua print(require("claude-cost").log_path())
```

## API

| Function | Description |
|---|---|
| `require("claude-cost").setup(opts)` | Start polling with options |
| `require("claude-cost").lualine()` | Returns display string for statusline |
| `require("claude-cost").show()` | Open the leaderboard floating window |
| `require("claude-cost").refresh()` | Force re-fetch data |
| `require("claude-cost").log_path()` | Returns path to the log file |

## License

MIT
