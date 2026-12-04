local helpers = require("codecompanion.interactions.chat.tools.builtin.helpers")

local fmt = string.format

-- Default DUT connection settings, read from the untracked agents/local/lab.lua
local ok, lab = pcall(dofile, vim.fn.stdpath("config") .. "/agents/local/lab.lua")
if not ok or type(lab) ~= "table" then
  lab = {}
end
local DEFAULT_USER = lab.user
local DEFAULT_HOST = lab.host
local DEFAULT_KEY = lab.key and vim.fn.expand(lab.key)
local DEFAULT_REMOTE_DIR = "~/google_source/src/scripts"

--- Build a timestamped image name: ec_<board>_YYYY-MM-DD-HHMM.bin
---@param board string
---@return string
local function build_image_name(board)
  return fmt("ec_%s_%s.bin", board, os.date("%Y-%m-%d-%H%M"))
end

--- Build the scp command to copy the image to the DUT host
---@param local_image string Absolute path to the local ec.bin
---@param remote_name string Destination filename on the DUT host
---@param user string SSH user
---@param host string SSH host/IP
---@param key string Path to the SSH private key
---@return string
local function build_scp_cmd(local_image, remote_name, user, host, key)
  return fmt(
    "scp -i %s -o StrictHostKeyChecking=no %s %s@%s:%s/%s",
    key, local_image, user, host, DEFAULT_REMOTE_DIR, remote_name
  )
end

--- Build the remote flash command via SSH
---@param remote_name string Image filename on the DUT host
---@param user string SSH user
---@param host string SSH host/IP
---@param key string Path to the SSH private key
---@return string
local function build_flash_cmd(remote_name, user, host, key)
  local remote_image = fmt("/mnt/host/source/src/scripts/%s", remote_name)
  local flash = fmt(
    "/mnt/host/source/src/platform/ec/util/flash_ec --chip=rtk_uart --board=brtk --image %s",
    remote_image
  )
  return fmt(
    "ssh -i %s -o StrictHostKeyChecking=no %s@%s "
      .. "'cd ~/google_source && chromite/bin/cros_sdk -- %s'",
    key, user, host, flash
  )
end

---@class CodeCompanion.Tool.FlashTestDevice: CodeCompanion.Tools.Tool
return {
  name = "flash_test_device",
  cmds = {},
  schema = {
    type = "function",
    ["function"] = {
      name = "flash_test_device",
      description = "Flash an EC firmware image to the test device (DUT). "
        .. "Copies the compiled ec.bin to the DUT host, then runs flash_ec "
        .. "inside cros_sdk over SSH. Currently only supports the atriarvp-rtk board "
        .. "(chip=rtk_uart, board=brtk). The flash takes a while — roughly 256 progress "
        .. "dots are printed during a normal flash.",
      parameters = {
        type = "object",
        properties = {
          board = {
            type = "string",
            description = "The board that was compiled (e.g. 'atriarvp-rtk'). "
              .. "Used to locate the image and generate the remote filename.",
          },
          image_path = {
            anyOf = {
              { type = "string" },
              { type = "null" },
            },
            description = "Optional absolute path to the ec.bin to flash. "
              .. "Defaults to /build/zephyr/<board>/output/ec.bin if not provided.",
          },
          host = {
            anyOf = {
              { type = "string" },
              { type = "null" },
            },
            description = "DUT host IP. Defaults to the host in agents/local/lab.lua.",
          },
          user = {
            anyOf = {
              { type = "string" },
              { type = "null" },
            },
            description = "SSH user for the DUT host. Defaults to the user in agents/local/lab.lua.",
          },
        },
        required = { "board" },
        additionalProperties = false,
      },
      strict = true,
    },
  },

  handlers = {
    ---@param self CodeCompanion.Tool.FlashTestDevice
    ---@param meta { tools: CodeCompanion.Tools }
    setup = function(self, meta)
      local args = self.args
      local board = args.board
      local host = args.host or DEFAULT_HOST
      local user = args.user or DEFAULT_USER
      local key = DEFAULT_KEY
      assert(host and user and key, "flash_test_device: set host/user/key in agents/local/lab.lua")
      local local_image = args.image_path
        or fmt("/build/zephyr/%s/output/ec.bin", board)
      local remote_name = build_image_name(board)

      -- Step 1: copy image to the DUT host
      local scp = build_scp_cmd(local_image, remote_name, user, host, key)
      table.insert(self.cmds, { cmd = vim.split(scp, " "), flag = "testing" })

      -- Step 2: flash over SSH
      -- The flash command contains quotes so we run it through bash -c
      local flash = build_flash_cmd(remote_name, user, host, key)
      table.insert(self.cmds, {
        cmd = { "bash", "-c", flash },
        flag = "testing",
      })
    end,
  },

  output = {
    ---@param self CodeCompanion.Tool.FlashTestDevice
    ---@param meta { tools: CodeCompanion.Tools }
    ---@return string
    cmd_string = function(self, meta)
      return fmt("flash %s → %s@%s",
        self.args.board,
        self.args.user or DEFAULT_USER,
        self.args.host or DEFAULT_HOST
      )
    end,

    ---@param self CodeCompanion.Tool.FlashTestDevice
    ---@param meta { tools: CodeCompanion.Tools }
    ---@return string
    prompt = function(self, meta)
      return fmt(
        "Flash EC image for `%s` to %s@%s?",
        self.args.board,
        self.args.user or DEFAULT_USER,
        self.args.host or DEFAULT_HOST
      )
    end,

    ---@param self CodeCompanion.Tool.FlashTestDevice
    ---@param stdout table|nil
    ---@param meta { tools: CodeCompanion.Tools, cmd: table }
    success = function(self, stdout, meta)
      local chat = meta.tools.chat
      if stdout then
        local output = vim.iter(stdout[#stdout]):flatten():join("\n")

        -- Estimate progress from dots in the flash output
        local dots = select(2, output:gsub("%.", "")) or 0
        local pct = math.min(100, math.floor((dots / 256) * 100))
        local status = pct >= 100 and "Flash complete" or fmt("Flash progress: ~%d%%", pct)

        local message = fmt(
          "%s for `%s`\n\n````\n%s\n````",
          status,
          self.args.board,
          output
        )
        return chat:add_tool_output(self, message)
      end
      return chat:add_tool_output(self, "Flash produced no output — check the DUT connection.")
    end,

    ---@param self CodeCompanion.Tool.FlashTestDevice
    ---@param stderr table
    ---@param meta { tools: CodeCompanion.Tools, cmd: table }
    error = function(self, stderr, meta)
      local chat = meta.tools.chat
      if stderr then
        local errors = vim.iter(stderr):flatten():join("\n")
        local message = fmt(
          "Flash failed for `%s`:\n\n````\n%s\n````",
          self.args.board,
          errors
        )
        return chat:add_tool_output(self, message)
      end
    end,

    ---@param self CodeCompanion.Tool.FlashTestDevice
    ---@param meta { tools: CodeCompanion.Tools }
    rejected = function(self, meta)
      local message = "The user rejected the flash operation"
      meta = vim.tbl_extend("force", { message = message }, meta or {})
      helpers.rejected(self, meta)
    end,
  },
}
