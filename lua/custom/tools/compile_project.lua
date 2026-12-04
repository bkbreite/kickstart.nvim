local cmd_tool = require("codecompanion.interactions.chat.tools.builtin.cmd_tool")

local fmt = string.format

---@class CodeCompanion.Tool.CompileProject: CodeCompanion.Tools.Tool
return cmd_tool({
  name = "compile_project",
  description = "Compile the EC firmware image using zmake inside the cros_sdk sandbox. "
    .. "Runs: cd ~/google_tot && chromite/bin/cros_sdk -- zmake build <board> --clobber. "
    .. "The output image will be at /build/zephyr/<board>/output/ec.bin.",

  schema = {
    properties = {
      board = {
        type = "string",
        description = "The target board name to build (e.g. 'atriarvp-rtk'). "
          .. "Confirm with the user before the first build.",
      },
    },
    required = { "board" },
  },

  build_cmd = function(args)
    return fmt(
      "bash -c 'cd ~/google_tot && chromite/bin/cros_sdk -- zmake build %s --clobber'",
      args.board
    )
  end,

  output = {
    ---@param self CodeCompanion.Tool.CompileProject
    ---@param meta { tools: CodeCompanion.Tools }
    ---@return string
    prompt = function(self, meta)
      return fmt("Compile EC firmware for board `%s`?", self.args.board)
    end,

    ---@param self CodeCompanion.Tool.CompileProject
    ---@param stdout table|nil
    ---@param meta { tools: CodeCompanion.Tools, cmd: table }
    success = function(self, stdout, meta)
      local chat = meta.tools.chat
      if stdout then
        local output = vim.iter(stdout[#stdout]):flatten():join("\n")
        local board = self.args.board
        local message = fmt(
          "EC build for `%s` completed.\nImage at: `/build/zephyr/%s/output/ec.bin`\n\n````\n%s\n````",
          board,
          board,
          output
        )
        return chat:add_tool_output(self, message)
      end
      return chat:add_tool_output(self, "Build produced no output — check the cros_sdk environment.")
    end,
  },
})
