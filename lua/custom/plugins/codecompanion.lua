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

      vim.api.nvim_create_user_command('YoloToggle', function()
        vim.g.codecompanion_yolo = not vim.g.codecompanion_yolo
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
                env = {},
                handlers = {
                  auth = function(self) return vim.env.CLAUDE_CODE_USE_BEDROCK == '1' end,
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
              -- model = 'claude-opus-4.6',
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
