vim.pack.add({ "https://github.com/carlos-algms/agentic.nvim" })

local agentic = require("agentic")

agentic.setup({
  provider = "antigravity-acp",
  acp_providers = {
    ["antigravity-acp"] = {
      name = "Antigravity ACP",
      command = "agy",
      args = { "acp" },
      env = {
        PAGER = "cat",
      },
    },
  },
  keymaps = {
    widget = {
      switch_provider = "<leader>s",
      switch_model = "<leader>m",
      change_thought_level = "<leader>t",
      open_options = "<leader>o",
      select_session = "<leader>l",
      destroy_session = "<leader>D",
    },
    prompt = {
      paste_image = {
        { "<leader>p", mode = { "n" } },
        { "<C-v>", mode = { "i" } },
      },
    },
  },
})

vim.keymap.set({ "n", "v" }, "<leader>aa", function()
  agentic.toggle()
end, { desc = "Agentic: Toggle chat" })

vim.keymap.set({ "n", "v" }, "<leader>ac", function()
  agentic.add_selection_or_file_to_context()
end, { desc = "Agentic: Add file or selection to context" })

vim.keymap.set({ "n", "v" }, "<leader>an", function()
  agentic.new_session()
end, { desc = "Agentic: New session" })

vim.keymap.set({ "n", "v" }, "<leader>ar", function()
  agentic.restore_session()
end, { desc = "Agentic: Restore session" })

vim.keymap.set("n", "<leader>ad", function()
  agentic.add_current_line_diagnostics()
end, { desc = "Agentic: Add line diagnostics" })

vim.keymap.set("n", "<leader>aD", function()
  agentic.add_buffer_diagnostics()
end, { desc = "Agentic: Add buffer diagnostics" })

vim.keymap.set("n", "<leader>as", function()
  agentic.switch_provider()
end, { desc = "Agentic: Switch ACP provider" })
