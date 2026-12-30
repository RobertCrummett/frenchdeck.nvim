-- Pure-Lua, colorscheme-adaptive syntax highlighting for French YAML decks.
-- Links strictly to built-in Neovim highlight groups so it looks clean in any theme.
if vim.b.current_syntax then
  return
end

local rules = {
  { "fdComment",      [[/^\s*#.*$/]] },
  { "fdCardMarker",   [[/^-\s\+id:/ nextgroup=fdCardId skipwhite]] },
  { "fdCardId",       [[/.*$/ contained]] },
  { "fdMetaKey",      [[/^\s*\(unit\|cefr\|type\):/ nextgroup=fdMetaVal skipwhite]] },
  { "fdMetaVal",      [[/.*$/ contained]] },
  { "fdEnKey",        [[/^\s*en:/ nextgroup=fdEnVal skipwhite]] },
  { "fdEnVal",        [[/.*$/ contained]] },
  { "fdFrWrittenKey", [[/^\s*fr_written:/ nextgroup=fdFrWrittenVal skipwhite]] },
  { "fdFrWrittenVal", [[/.*$/ contained]] },
  { "fdFrSpokenKey",  [[/^\s*fr_spoken:/ nextgroup=fdFrSpokenVal skipwhite]] },
  { "fdFrSpokenVal",  [[/.*$/ contained]] },
  { "fdNullVal",      [[/\<null\>/ contained containedin=fdFrSpokenVal]] },
  { "fdIpaKey",       [[/^\s*ipa_\(written\|spoken\):/ nextgroup=fdIpaVal skipwhite]] },
  { "fdIpaVal",       [[/.*$/ contained]] },
  { "fdPatternKey",   [[/^\s*pattern:/ nextgroup=fdPatternVal skipwhite]] },
  { "fdPatternVal",   [[/.*$/ contained]] },
  { "fdStructKey",    [[/^\s*\(variants\|minimal_pair\|a_fr\|a_en\|a_ipa\|b_fr\|b_en\|b_ipa\|contrast\):/ nextgroup=fdStructVal skipwhite]] },
  { "fdStructVal",    [[/.*$/ contained]] },
  { "fdClozeKey",     [[/^\s*cloze_answer:/ nextgroup=fdClozeVal skipwhite]] },
  { "fdClozeVal",     [[/.*$/ contained]] },
  { "fdNoteKey",      [[/^\s*notes:/ nextgroup=fdNoteVal skipwhite]] },
  { "fdNoteVal",      [[/.*$/ contained]] },
  { "fdSourceKey",    [[/^\s*\(source\|kind\|title\|author\|year\):/ nextgroup=fdSourceVal skipwhite]] },
  { "fdSourceVal",    [[/.*$/ contained]] },
}

for _, r in ipairs(rules) do
  vim.cmd("syntax match " .. r[1] .. " " .. r[2])
end

local links = {
  fdComment = "Comment",
  fdCardMarker = "Title",
  fdCardId = "Identifier",
  fdMetaKey = "Label",
  fdMetaVal = "Constant",
  fdEnKey = "Keyword",
  fdEnVal = "Normal",
  fdFrWrittenKey = "Type",
  fdFrWrittenVal = "String",
  fdFrSpokenKey = "PreProc",
  fdFrSpokenVal = "Special",
  fdNullVal = "Comment",
  fdIpaKey = "Label",
  fdIpaVal = "Number",
  fdPatternKey = "Macro",
  fdPatternVal = "Identifier",
  fdStructKey = "Label",
  fdStructVal = "String",
  fdClozeKey = "Label",
  fdClozeVal = "Underlined",
  fdNoteKey = "Comment",
  fdNoteVal = "Comment",
  fdSourceKey = "Statement",
  fdSourceVal = "Function",
}

for group, target in pairs(links) do
  vim.api.nvim_set_hl(0, group, { link = target, default = true })
end

vim.b.current_syntax = "frenchdeck"
