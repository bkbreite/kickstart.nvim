return {
  {
    'olimorris/codecompanion.nvim',
    version = '^19.0.0',
    dependencies = {
      'nvim-lua/plenary.nvim',
      'nvim-treesitter/nvim-treesitter',
    },
    config = function()
      -- Yolo mode: disabled by default, toggle with :YoloToggle or <leader>cy
      vim.g.codecompanion_yolo = false

      local function get_copilot_cmd()
        local cmd = { 'copilot', '--acp', '--stdio' }
        if vim.g.codecompanion_yolo then table.insert(cmd, '--yolo') end
        return cmd
      end

      local function get_claude_code_cmd()
        local cmd = { 'claude', 'code', '--acp', '--stdio' }
        if vim.g.codecompanion_yolo then table.insert(cmd, '--yolo') end
        return cmd
      end

      local function update_claude_settings()
        local settings_path = vim.fn.expand '~/.claude/settings.json'
        local settings = {}

        -- Read existing settings if file exists
        if vim.fn.filereadable(settings_path) == 1 then
          local content = vim.fn.readfile(settings_path)
          local ok, decoded = pcall(vim.json.decode, table.concat(content, '\n'))
          if ok then settings = decoded end
        end

        -- Update permissions mode
        settings.permissions = settings.permissions or {}
        settings.permissions.defaultMode = vim.g.codecompanion_yolo and 'bypassPermissions' or 'default'

        -- Write settings file
        vim.fn.mkdir(vim.fn.expand '~/.claude', 'p')
        vim.fn.writefile({ vim.json.encode(settings) }, settings_path)
      end

      vim.api.nvim_create_user_command('YoloToggle', function()
        vim.g.codecompanion_yolo = not vim.g.codecompanion_yolo
        update_claude_settings()
        local state = vim.g.codecompanion_yolo and 'ENABLED' or 'DISABLED'
        vim.notify('Yolo mode: ' .. state .. ' (takes effect on next chat)', vim.log.levels.INFO)
      end, { desc = 'Toggle CodeCompanion yolo mode' })

      vim.keymap.set('n', '<leader>cy', '<cmd>YoloToggle<CR>', { desc = 'Toggle CodeCompanion [Y]olo mode' })

      require('codecompanion').setup {
        adapters = {
          acp = {
            copilot_acp = function()
              return require('codecompanion.adapters').extend('copilot_acp', {
                commands = {
                  default = get_copilot_cmd(),
                },
              })
            end,
            claude_code = function()
              return require('codecompanion.adapters').extend('claude_code', {
                handlers = {
                  -- Route the Claude Code CLI (spawned by claude-agent-acp via
                  -- the Claude Agent SDK) through the GNAI proxy at
                  -- gnai.intel.com instead of AWS Bedrock. The SDK execs
                  -- CLAUDE_CODE_EXECUTABLE directly when it is not a .js file,
                  -- so we point it at a shim that mints fresh GNAI proxy
                  -- credentials on each launch. See ~/.config/nvim/bin/.
                  --
                  -- Must run in `setup` (before start_agent_process spawns the
                  -- child); the `auth` handler fires after the process is
                  -- already running, which is too late for env-var handoff.
                  setup = function(self)
                    vim.env.CLAUDE_CODE_EXECUTABLE = vim.fs.joinpath(vim.fn.stdpath 'config', 'bin', 'gnai-claude-shim')
                    vim.env.CLAUDE_CODE_USE_BEDROCK = nil
                    vim.env.AWS_BEARER_TOKEN_BEDROCK = nil
                    return true
                  end,
                },
              })
            end,
          },
        },
        interactions = {
          chat = {
            adapter = {
              name = 'claude_code',
              -- name = 'copilot_acp',
            },
            roles = {
              user = 'Brandon',
            },
          },
        },
        rules = {
          default = {
            files = {
              '.clinerules',
              '.cursorrules',
              '.goosehints',
              '.rules',
              '.windsurfrules',
              '.github/copilot-instructions.md',
              'AGENT.md',
              'AGENTS.md',
              { path = 'CLAUDE.md', parser = 'claude' },
              { path = 'CLAUDE.local.md', parser = 'claude' },
              { path = '~/.claude/CLAUDE.md', parser = 'claude' },
              '~/.config/nvim/agents/codecompanion-context.md',
            },
            is_preset = true,
          },
        },
      }
    end,
  },
}
