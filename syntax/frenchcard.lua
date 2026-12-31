-- Pure-Lua, colorscheme-adaptive syntax highlighting for 1-card practice & story buffers.
if vim.b.current_syntax then
  return
end

local rules = {
  { "fcHeader",      [[/^\s*\[[A-Z0-9-]\+\].*$/]] },
  { "fcSection",     [[/^\s*──\s.*$/]] },
  { "fcDailyRow",    [[/^\s*★\s.*$/]] },
  { "fcDoneRow",     [[/^\s*[▶ ]\s*✓\s\[100%\].*$/]] },
  { "fcNextRow",     [[/^\s*▶\s.*$/]] },
  { "fcLockedRow",   [[/^\s*·\s\[LOCK\].*$/]] },
  { "fcRule",        [[/^\s*─\+$/]] },
  { "fcTask",        [[/^\s*TASK:.*$/]] },
  { "fcLabel",       [[/^\s*\(Overall\|Prompt\|Cloze\|Hint\|Pattern\|French\|Spoken\|Written\|IPA\|Source\|Note\|Pronunciation Guide\|Coach\|Feedback\|Your Attempt\|Native pitch\|Your pitch\|Target\|Heard\|Result\|Focus\|Prosody\|FSRS\|Shadowed\|Question\):/]] },
  { "fcFrenchLine",  [[/^\s*French:\s*\zs.*$/]] },
  { "fcSpokenLine",  [[/^\s*Spoken:\s*\zs.*$/]] },
  { "fcHintLine",    [[/^\s*Hint:\s*\zs.*$/]] },
  { "fcPatternLine", [[/^\s*Pattern:\s*\zs.*$/]] },
  { "fcIpaLine",     [[/^\s*IPA:\s*\zs.*$/]] },
  { "fcPitchLine",   [[/^\s*\(Native pitch\|Your pitch\):\s*\zs.*$/]] },
  { "fcChoice",      [[/^\s*([AB])\s.*$/]] },
  { "fcPass",        [[/^\s*\[PASS\].*$/]] },
  { "fcRetry",       [[/^\s*\[RETRY\].*$/]] },
  { "fcFooter",      [[/^\s*\[Enter\].*$/]] },
  { "fcKeyLegend",   [[/^\s*\[[a-zA-Z?/ -]\+\]\s.*$/]] },
  { "fcGuideItem",   [[/^\s*\/[^/]\+\/\s*->.*$/]] },
}

for _, r in ipairs(rules) do
  vim.cmd("syntax match " .. r[1] .. " " .. r[2])
end

local links = {
  fcHeader = "Title",
  fcSection = "Title",
  fcDailyRow = "Special",
  fcDoneRow = "DiagnosticOk",
  fcNextRow = "Statement",
  fcLockedRow = "Comment",
  fcRule = "Comment",
  fcTask = "Statement",
  fcLabel = "Label",
  fcFrenchLine = "String",
  fcSpokenLine = "Special",
  fcHintLine = "Underlined",
  fcPatternLine = "Identifier",
  fcIpaLine = "Number",
  fcPitchLine = "Special",
  fcChoice = "Identifier",
  fcPass = "DiagnosticOk",
  fcRetry = "DiagnosticWarn",
  fcFooter = "Comment",
  fcKeyLegend = "Comment",
  fcGuideItem = "Comment",
}

for group, target in pairs(links) do
  vim.api.nvim_set_hl(0, group, { link = target, default = true })
end

vim.b.current_syntax = "frenchcard"
