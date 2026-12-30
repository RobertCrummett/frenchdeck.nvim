-- Pure-Lua accent-tolerant French text/cloze grader + plain American-English IPA explainer.
local M = {}

local ACCENT_MAP = {
  ["à"] = "a", ["â"] = "a", ["ä"] = "a", ["À"] = "a", ["Â"] = "a", ["Ä"] = "a",
  ["é"] = "e", ["è"] = "e", ["ê"] = "e", ["ë"] = "e", ["É"] = "e", ["È"] = "e", ["Ê"] = "e", ["Ë"] = "e",
  ["î"] = "i", ["ï"] = "i", ["Î"] = "i", ["Ï"] = "i",
  ["ô"] = "o", ["ö"] = "o", ["Ô"] = "o", ["Ö"] = "o",
  ["ù"] = "u", ["û"] = "u", ["ü"] = "u", ["Ù"] = "u", ["Û"] = "u", ["Ü"] = "u",
  ["ç"] = "c", ["Ç"] = "c",
  ["œ"] = "oe", ["Œ"] = "oe", ["æ"] = "ae", ["Æ"] = "ae",
  ["’"] = "'",
}

local IPA_PLAIN = {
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
  ["œ̃"] = "nasal 'un' — rounded nasal 'uh' (very close to nasal /ɛ̃/ in modern speech)",
  ["ʁ"]  = "French 'r' — soft breathy friction in the back of the throat (never curl tongue tip)",
  ["ʒ"]  = "soft 'zh' — like the 's' in American English 'measure' or 'treasure'",
  ["ʃ"]  = "'sh' — like 'sh' in American English 'shoe'",
  ["ɲ"]  = "'ny' — like 'ny' in American English 'canyon'",
  ["ɥ"]  = "tight 'w-ee' glide — fast French 'u' (/y/) sliding into the next vowel ('suis', 'nuit')",
  ["j"]  = "'y' glide — like 'y' in American English 'yes'",
  ["w"]  = "'w' glide — like 'w' in American English 'water'",
}

local function normalize(s, strip_accents)
  s = vim.trim(s or ""):gsub("’", "'")
  s = vim.fn.tolower(s)
  if strip_accents then
    local chars = vim.fn.split(s, "\\zs")
    for i, ch in ipairs(chars) do
      chars[i] = ACCENT_MAP[ch] or ch
    end
    s = table.concat(chars)
  end
  s = s:gsub("[%.,!%?;:\"«»%(%)%[%]]", " ")
  s = s:gsub("%s+", " ")
  return vim.trim(s)
end

local function levenshtein_ratio(a, b)
  if a == b then return 1.0 end
  local ca = vim.fn.split(a, "\\zs")
  local cb = vim.fn.split(b, "\\zs")
  local la, lb = #ca, #cb
  if la == 0 or lb == 0 then return 0.0 end

  local prev = {}
  for j = 0, lb do prev[j] = j end
  for i = 1, la do
    local curr = { [0] = i }
    for j = 1, lb do
      local cost = (ca[i] == cb[j]) and 0 or 1
      curr[j] = math.min(prev[j] + 1, curr[j - 1] + 1, prev[j - 1] + cost)
    end
    prev = curr
  end
  return math.max(0.0, 1.0 - (prev[lb] / math.max(la, lb)))
end

--- Grade typed French/cloze input in pure Lua (<0.1ms).
---@param expected string
---@param actual string
---@return { passed: boolean, score: number, feedback: string }
function M.grade_text(expected, actual)
  local ne = normalize(expected, false)
  local na = normalize(actual, false)
  if ne ~= "" and ne == na then
    return { passed = true, score = 1.0, feedback = "Exact match!" }
  end
  local fe = normalize(expected, true)
  local fa = normalize(actual, true)
  if fe ~= "" and fe == fa then
    return { passed = true, score = 0.90, feedback = "Good! Watch accents/spelling: " .. expected }
  end
  local ratio = levenshtein_ratio(fe, fa)
  local passed = ratio >= 0.85
  local fb = passed
      and string.format("Close (%d%%): %s", math.floor(ratio * 100 + 0.5), expected)
      or ("Expected: " .. expected)
  return { passed = passed, score = math.floor(ratio * 1000 + 0.5) / 1000, feedback = fb }
end

--- Offline pushed-output check (rejects verbatim quote copies).
function M.offline_evaluate_output(card, learner_french)
  local text = vim.trim(learner_french or "")
  local words = 0
  for _ in text:gmatch("%S+") do words = words + 1 end
  if words < 3 then
    return false, 0.35, "Write a complete French sentence (at least 3 words) using the pattern."
  end
  if normalize(text, true) == normalize(card.fr_written or "", true) then
    return false, 0.55, "That matches the anchor quote verbatim — swap the subject or nouns to make it yours!"
  end
  return true, 0.90, "Nice original output! Saved to your notes (Glimmer offline)."
end

--- Translate scientific IPA into beginner-friendly American English sound analogies.
---@param ipa string
---@return string[]
function M.explain_ipa(ipa)
  if not ipa or vim.trim(ipa) == "" then
    return {}
  end
  local lines = {}
  if ipa:find("‿", 1, true) then
    table.insert(lines, "  /‿/  -> liaison: link the consonant smoothly into the next vowel as one word")
  end
  -- Check multi-byte nasal clusters first, then single phonemes
  local seen = {}
  local chars = vim.fn.split(ipa, "\\zs")
  local i = 1
  while i <= #chars do
    local tok = chars[i]
    -- Combining tilde U+0303 = \xcc\x83
    if i < #chars and chars[i + 1] == "\204\131" then
      tok = tok .. chars[i + 1]
      i = i + 2
    else
      i = i + 1
    end
    if not seen[tok] and IPA_PLAIN[tok] then
      seen[tok] = true
      table.insert(lines, "  /" .. tok .. "/  -> " .. IPA_PLAIN[tok])
    end
  end
  return lines
end

return M
