-- Pluggable Language & Dialect Linguistic Registry for the Neovim language framework.
-- Separates language/dialect specifics (IPA plain-English guides, accent folding, lmap tables)
-- from the core SRS, Course Map, and 1-card Practice engine.
local M = {}

local _packs = {}

local FR_ACCENT_FOLD = {
  ["à"] = "a", ["â"] = "a", ["ä"] = "a", ["À"] = "a", ["Â"] = "a", ["Ä"] = "a",
  ["é"] = "e", ["è"] = "e", ["ê"] = "e", ["ë"] = "e", ["É"] = "e", ["È"] = "e", ["Ê"] = "e", ["Ë"] = "e",
  ["î"] = "i", ["ï"] = "i", ["Î"] = "i", ["Ï"] = "i",
  ["ô"] = "o", ["ö"] = "o", ["Ô"] = "o", ["Ö"] = "o",
  ["ù"] = "u", ["û"] = "u", ["ü"] = "u", ["Ù"] = "u", ["Û"] = "u", ["Ü"] = "u",
  ["ç"] = "c", ["Ç"] = "c",
  ["œ"] = "oe", ["Œ"] = "oe", ["æ"] = "ae", ["Æ"] = "ae",
  ["ñ"] = "n", ["Ñ"] = "n", ["ß"] = "ss",
  ["’"] = "'",
}

local FR_IPA_PLAIN = {
  ["a"]  = "bright, crisp 'a' — closer to American English 'can'/'cat' (without twang) than 'father'",
  ["ɑ"]  = "deeper 'ah' — like 'a' in American English 'father'",
  ["e"]  = "pure tense 'ay' — like 'a' in 'day', without gliding into 'ee'",
  ["ɛ"]  = "open 'eh' — like 'e' in American English 'bet' or 'red'",
  ["i"]  = "bright 'ee' — like 'ee' in American English 'see'",
  ["o"]  = "pure tight 'oh' — like 'o' in 'go', without a 'w' glide",
  ["ɔ"]  = "open 'aw/uh' — like 'o' in American English 'more' or 'cloth'",
  ["u"]  = "tight 'oo' — like 'oo' in American English 'food'",
  ["y"]  = "French 'u' — shape tongue for 'ee' ('see'), but round lips tightly for 'oo' ('too')",
  ["ø"]  = "closed 'eu' — shape tongue for 'ay' ('day'), with rounded lips",
  ["œ"]  = "open 'eu/œ' — shape tongue for 'eh' ('bet'), with relaxed rounded lips",
  ["ə"]  = "relaxed 'uh' — like 'a' in 'about' (often dropped in casual speech)",
  ["ɔ̃"] = "nasal 'on' — 'oh/aw' sent through the nose, no tongue-tip 'n' at the end",
  ["ɑ̃"] = "nasal 'an/en' — open 'ah' sent through the nose, no tongue-tip 'n'",
  ["ɛ̃"] = "nasal 'in/ain' — like vowel in American English 'can'/'man' through the nose, no 'n'",
  ["œ̃"] = "nasal 'un' — rounded nasal 'uh' (very close to nasal /ɛ̃/ in everyday Parisian speech)",
  ["ʁ"]  = "French 'r' — soft breathy friction in the back of the throat (never curl tongue tip)",
  ["ʒ"]  = "soft 'zh' — like the 's' in American English 'measure' or 'treasure'",
  ["ʃ"]  = "'sh' — like 'sh' in American English 'shoe'",
  ["ɲ"]  = "'ny' — like 'ny' in American English 'canyon'",
  ["ɥ"]  = "tight 'w-ee' glide — fast French 'u' (/y/) sliding into the next vowel ('suis', 'nuit')",
  ["j"]  = "'y' glide — like 'y' in American English 'yes'",
  ["w"]  = "'w' glide — like 'w' in American English 'water'",
}

local FR_CA_IPA_PLAIN = vim.tbl_extend("force", FR_IPA_PLAIN, {
  ["t͡s"] = "Québécois affricate 'ts' — 't' before 'i'/'u' softens to 'ts' ('tu' -> 'tsu')",
  ["d͡z"] = "Québécois affricate 'dz' — 'd' before 'i'/'u' softens to 'dz' ('du' -> 'dzu')",
  ["ɪ"]   = "lax 'ih' — short 'i' in closed syllables (as in 'bit', e.g. Québécois 'vite')",
  ["ʊ"]   = "lax 'oo' — short 'ou' in closed syllables (as in 'book', e.g. Québécois 'route')",
  ["œ̃"]  = "distinct rounded nasal 'un' — preserved clearly in Canadian French",
})

--- Register a language or regional dialect pack (`locale` like "fr-FR", "fr-CA", "es-MX").
function M.register(pack)
  if not pack or not pack.language then return end
  local lang = pack.language:lower()
  local loc = (pack.locale or lang):lower()
  _packs[loc] = pack
  if not _packs[lang] then
    _packs[lang] = pack
  end
end

--- Retrieve the registered language pack for `(language, locale)` with safe fallback.
function M.get(language, locale)
  local loc = (locale or ""):lower()
  local lang = (language or "fr"):lower()
  if loc ~= "" and _packs[loc] then
    return _packs[loc]
  end
  if _packs[lang] then
    return _packs[lang]
  end
  return {
    language = lang,
    locale = locale or lang,
    name = locale or language or "Target Language",
    accent_fold = FR_ACCENT_FOLD,
    ipa_plain = {},
    liaison_hint = "",
  }
end

M.register({
  language = "fr",
  locale = "fr-FR",
  name = "Parisian / Metropolitan French",
  accent_fold = FR_ACCENT_FOLD,
  ipa_plain = FR_IPA_PLAIN,
  liaison_hint = "liaison: link the consonant smoothly into the next vowel as one word",
})

M.register({
  language = "fr",
  locale = "fr-CA",
  name = "Canadian / Québécois French",
  accent_fold = FR_ACCENT_FOLD,
  ipa_plain = FR_CA_IPA_PLAIN,
  liaison_hint = "liaison: link the consonant smoothly into the next vowel as one word",
})

return M
