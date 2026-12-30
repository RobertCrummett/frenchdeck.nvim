-- Global commands for frenchdeck.nvim (loaded automatically by Neovim).
if vim.g.loaded_frenchdeck then
  return
end
vim.g.loaded_frenchdeck = true

local function fd()
  return require("frenchdeck")
end

vim.api.nvim_create_user_command("FrenchStudy", function()
  fd().toggle_study_mode(0)
end, { desc = "Toggle frenchdeck language-learning mode (Tab/S-Tab card flip + audio/lookup)" })

vim.api.nvim_create_user_command("FrenchDeckNext", function()
  fd().jump_card(1)
end, { desc = "Jump to the next French flashcard" })

vim.api.nvim_create_user_command("FrenchDeckPrev", function()
  fd().jump_card(-1)
end, { desc = "Jump to the previous French flashcard" })

vim.api.nvim_create_user_command("FrenchDeckSpeak", function()
  fd().speak(false)
end, { desc = "Speak current card or line in French (1.0x)" })

vim.api.nvim_create_user_command("FrenchDeckSpeakSlow", function()
  fd().speak(true)
end, { desc = "Speak current card or line slowly in French (0.72x)" })

vim.api.nvim_create_user_command("FrenchDeckLookup", function(opts)
  fd().lookup(opts.args)
end, { nargs = "?", desc = "Offline-first French Wiktionary lookup" })

vim.api.nvim_create_user_command("FrenchDeckIPA", function()
  fd().explain_ipa()
end, { desc = "Explain current card IPA in plain American English" })

vim.api.nvim_create_user_command("FrenchDeckNotes", function()
  fd().open_notes()
end, { desc = "Open sidecar Markdown notes for this unit" })

vim.api.nvim_create_user_command("FrenchDeckTUI", function()
  fd().launch_tui()
end, { desc = "Launch the interactive terminal drill runner for this unit" })
