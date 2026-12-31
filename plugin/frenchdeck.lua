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
end, { desc = "Toggle frenchdeck study mode on the current buffer" })

vim.api.nvim_create_user_command("FrenchAccents", function()
  fd().toggle_accents(0)
end, { desc = "Toggle buffer-local LaTeX accent lmap (\\'e -> é, \\cc -> ç, \\oe -> œ)" })

vim.api.nvim_create_user_command("FrenchMap", function()
  fd().map()
end, { desc = "Open Global Course Map & Navigation Dashboard" })

vim.api.nvim_create_user_command("FrenchCourse", function(opts)
  if opts.args ~= "" then
    fd().switch_course(opts.args)
  else
    fd().map()
  end
end, { nargs = "?", desc = "Open Global Course Map (or switch course/dialect by ID)" })

-- Language-agnostic framework commands (work across Parisian French, Canadian French, etc.)
vim.api.nvim_create_user_command("CourseMap", function()
  fd().map()
end, { desc = "Open Global Course Map & Navigation Dashboard" })

vim.api.nvim_create_user_command("CourseSwitch", function(opts)
  fd().switch_course(opts.args ~= "" and opts.args or nil)
end, { nargs = "?", desc = "Switch active language or dialect course pack" })

vim.api.nvim_create_user_command("CoursePractice", function(opts)
  fd().practice(opts.args ~= "" and opts.args or nil)
end, {
  nargs = "?",
  complete = function()
    return { "daily", "a1", "a2", "b1", "b2", "c1", "c2" }
  end,
  desc = "Open clean 1-card-at-a-time practice buffer for the active course",
})

vim.api.nvim_create_user_command("CourseDaily", function()
  fd().open_daily()
end, { desc = "Open today's interleaved daily session for the active course" })

vim.api.nvim_create_user_command("CourseStory", function(opts)
  fd().story(opts.args ~= "" and opts.args or "A1", false)
end, {
  nargs = "?",
  complete = function()
    return { "a1", "a2", "b1", "b2", "c1" }
  end,
  desc = "Open a graded i+1 micro-story for the active course",
})

vim.api.nvim_create_user_command("CourseStats", function()
  fd().show_stats()
end, { desc = "Show streak, XP, and active struggles for the active course" })

vim.api.nvim_create_user_command("FrenchPractice", function(opts)
  local target = opts.args ~= "" and opts.args or nil
  fd().practice(target)
end, {
  nargs = "?",
  complete = function()
    return { "daily", "a1", "a2", "b1", "b2", "c1", "c2" }
  end,
  desc = "Open clean 1-card-at-a-time Duolingo-style French practice buffer",
})

vim.api.nvim_create_user_command("FrenchDaily", function()
  fd().open_daily()
end, { desc = "Open today's interleaved French session in clean 1-card practice view" })

vim.api.nvim_create_user_command("FrenchStory", function(opts)
  local target = opts.args ~= "" and opts.args or "A1"
  fd().story(target, false)
end, {
  nargs = "?",
  complete = function()
    return { "a1", "a2", "b1", "b2", "c1" }
  end,
  desc = "Open a graded i+1 French micro-story buffer with audio & comprehension questions",
})

vim.api.nvim_create_user_command("FrenchAudioPack", function()
  fd().build_audio_pack()
end, { desc = "Export today's due cards + struggles to a hands-free offline WAV audio walk" })

vim.api.nvim_create_user_command("FrenchUnits", function()
  fd().pick_unit(false)
end, { desc = "Pick any CEFR French lesson and launch 1-card practice view" })

vim.api.nvim_create_user_command("FrenchUnitsRaw", function()
  fd().pick_unit(true)
end, { desc = "Pick any CEFR French lesson and open its raw read-only YAML deck" })

vim.api.nvim_create_user_command("FrenchEar", function()
  fd().drill_ear()
end, { desc = "Blind minimal-pair ear discrimination check" })

vim.api.nvim_create_user_command("FrenchShadow", function()
  fd().drill_shadow()
end, { desc = "Shadowing loop: 0.72x slow -> 1.0x native -> record & score" })

vim.api.nvim_create_user_command("FrenchProduce", function()
  fd().drill_produce()
end, { desc = "Pushed output: write your own original French sentence for card pattern" })

vim.api.nvim_create_user_command("FrenchDeckNovel", function()
  fd().drill_type(nil, true)
end, { desc = "Generate a brand-new Glimmer sentence for the card's grammar pattern" })

vim.api.nvim_create_user_command("FrenchStats", function()
  fd().show_stats()
end, { desc = "Show French learning streak, XP, and weak phonemes" })

vim.api.nvim_create_user_command("FrenchStruggles", function()
  fd().open_struggles()
end, { desc = "Open editable, portable struggle history (data/struggles.yaml)" })

vim.api.nvim_create_user_command("FrenchLogStruggle", function()
  fd().log_struggle_note()
end, { desc = "Log a struggle note for the current card into data/struggles.yaml" })

vim.api.nvim_create_user_command("FrenchCoach", function(opts)
  fd().coach(opts.args)
end, { nargs = "?", desc = "Ask Glimmer (or offline IPA guide) about the current card" })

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

vim.api.nvim_create_user_command("FrenchDeckDrill", function(opts)
  local mode = opts.args ~= "" and opts.args or nil
  fd().drill_type(mode)
end, { nargs = "?", desc = "Auto-graded typing/cloze drill for the current card" })

vim.api.nvim_create_user_command("FrenchDeckSpeakCheck", function()
  fd().drill_speak()
end, { desc = "Auto-graded speaking + IPA pronunciation check for the current card" })

vim.api.nvim_create_user_command("FrenchDeckPass", function()
  fd().log_card(true)
end, { desc = "Log current card as Got It (FSRS Good) and move to next" })

vim.api.nvim_create_user_command("FrenchDeckAgain", function()
  fd().log_card(false)
end, { desc = "Log current card as Practice Again (FSRS Again)" })

vim.api.nvim_create_user_command("FrenchDeckComplete", function()
  fd().complete_deck()
end, { desc = "Mark the entire current deck/unit complete" })

vim.api.nvim_create_user_command("FrenchDeckUndo", function()
  fd().undo_last()
end, { desc = "Undo the most recent logged card review" })

vim.api.nvim_create_user_command("FrenchDeckLookup", function(opts)
  fd().lookup(opts.args)
end, { nargs = "?", desc = "Offline-first French Wiktionary lookup" })

vim.api.nvim_create_user_command("FrenchDeckIPA", function()
  fd().explain_ipa()
end, { desc = "Explain current card IPA in plain American English" })

vim.api.nvim_create_user_command("FrenchDeckNotes", function()
  fd().open_notes()
end, { desc = "Open sidecar Markdown notes for this unit" })
