-- Pure-Lua accent-tolerant text/cloze grader + language-pack plain-English IPA explainer.
local M = {}

local function lang_pack(language, locale)
  return require("frenchdeck.lang").get(language or "fr", locale or "fr-FR")
end

local function normalize(s, strip_accents, language, locale)
  s = vim.trim(s or ""):gsub("’", "'")
  s = vim.fn.tolower(s)
  if strip_accents then
    local fold = lang_pack(language, locale).accent_fold or {}
    local chars = vim.fn.split(s, "\\zs")
    for i, ch in ipairs(chars) do
      chars[i] = fold[ch] or ch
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
function M.offline_evaluate_output(card, learner_text)
  local text = vim.trim(learner_text or "")
  local words = 0
  for _ in text:gmatch("%S+") do words = words + 1 end
  if words < 3 then
    return false, 0.35, "Write a complete sentence (at least 3 words) using the pattern."
  end
  if normalize(text, true) == normalize(card.fr_written or "", true) then
    return false, 0.55, "That matches the anchor quote verbatim — swap the subject or nouns to make it yours!"
  end
  return true, 0.90, "Nice original output! Saved to your notes (AI coach offline)."
end

--- Translate scientific IPA into beginner-friendly plain-English sound analogies via language pack.
---@param ipa string
---@param language string|nil
---@param locale string|nil
---@return string[]
function M.explain_ipa(ipa, language, locale)
  if not ipa or vim.trim(ipa) == "" then
    return {}
  end
  local pack = lang_pack(language, locale)
  local table_ipa = pack.ipa_plain or {}
  local lines = {}
  if ipa:find("‿", 1, true) and pack.liaison_hint and pack.liaison_hint ~= "" then
    table.insert(lines, "  /‿/  -> " .. pack.liaison_hint)
  end
  local seen = {}
  local chars = vim.fn.split(ipa, "\\zs")
  local i = 1
  while i <= #chars do
    local tok = chars[i]
    -- vim.fn.split(..., "\\zs") keeps combining marks on `tok` (e.g. "ɔ̃", "t͡");
    -- for tie-bar affricates ("t͡" + "s" -> "t͡s", "d͡" + "z" -> "d͡z"), join the next consonant!
    if i < #chars and (tok:sub(-2) == "\205\161" or tok:sub(-2) == "\205\156") then
      tok = tok .. chars[i + 1]
      i = i + 2
    elseif i < #chars and chars[i + 1] == "\204\131" then
      tok = tok .. chars[i + 1]
      i = i + 2
    else
      i = i + 1
    end
    if not seen[tok] and table_ipa[tok] then
      seen[tok] = true
      table.insert(lines, "  /" .. tok .. "/  -> " .. table_ipa[tok])
    end
  end
  return lines
end

return M
