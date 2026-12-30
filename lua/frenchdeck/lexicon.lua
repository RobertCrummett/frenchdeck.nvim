-- Pure-Lua offline French starter lexicon (instant 0ms lookup; falls back to Kaikki SQLite if installed).
local M = {}

local SEED = {
  chais = { word = "chais", pos = "verb", ipa = "ʃɛ", glosses = { "(informal, spoken) contraction of je sais ('I know'), especially in 'chais pas'." }, tags = { "colloquial", "contraction" }, form_of = "savoir" },
  chuis = { word = "chuis", pos = "verb", ipa = "ʃɥi", glosses = { "(informal, spoken) contraction of je suis ('I am')." }, tags = { "colloquial", "contraction" }, form_of = "être" },
  savoir = { word = "savoir", pos = "verb", ipa = "sa.vwaʁ", glosses = { "to know (a fact, how to do something)" }, etymology = "From Old French savoir, from Latin sapere.", forms = { "je sais", "nous savons", "j'ai su", "que je sache" } },
  susse = { word = "susse", pos = "verb", ipa = "sys", glosses = { "1st-person singular imperfect subjunctive of savoir ('that I knew'). Literary." }, tags = { "literary", "subjunctive" }, form_of = "savoir" },
  ["être"] = { word = "être", pos = "verb", ipa = "ɛtʁ", glosses = { "to be; auxiliary verb for motion & reflexive verbs" }, forms = { "je suis", "tu es", "il est", "nous sommes", "vous êtes", "ils sont" } },
  avoir = { word = "avoir", pos = "verb", ipa = "a.vwaʁ", glosses = { "to have; main compound-tense auxiliary" }, forms = { "j'ai", "tu as", "il a", "nous avons", "vous avez", "ils ont" } },
  aller = { word = "aller", pos = "verb", ipa = "a.le", glosses = { "to go; near-future auxiliary (futur proche)" }, forms = { "je vais", "tu vas", "il va", "nous allons", "que j'aille" } },
  aille = { word = "aille", pos = "verb", ipa = "aj", glosses = { "1st/3rd-person singular present subjunctive of aller" }, form_of = "aller" },
  falloir = { word = "falloir", pos = "verb", ipa = "fa.lwaʁ", glosses = { "(impersonal, il faut) to be necessary, must" }, forms = { "il faut", "il fallait", "il faudra" } },
  faut = { word = "faut", pos = "verb", ipa = "fo", glosses = { "3rd-person singular present of falloir ('one must')" }, form_of = "falloir" },
  ["cœur"] = { word = "cœur", pos = "noun", gender = "m (le cœur)", ipa = "kœʁ", glosses = { "heart; core; courage" }, etymology = "From Latin cor." },
  yeux = { word = "yeux", pos = "noun", gender = "m pl (les yeux)", ipa = "jø", glosses = { "plural of œil ('eyes')" }, form_of = "œil" },
  ["œil"] = { word = "œil", pos = "noun", gender = "m (l'œil)", ipa = "œj", glosses = { "eye" }, etymology = "From Latin oculus.", forms = { "pl. yeux" } },
  mouton = { word = "mouton", pos = "noun", gender = "m (le mouton)", ipa = "mu.tɔ̃", glosses = { "sheep; mutton" } },
  guerre = { word = "guerre", pos = "noun", gender = "f (la guerre)", ipa = "ɡɛʁ", glosses = { "war, warfare" }, etymology = "From Frankish *werra." },
  coup = { word = "coup", pos = "noun", gender = "m (le coup)", ipa = "ku", glosses = { "blow, hit; in 'du coup': so, as a result (spoken connector)" }, tags = { "colloquial in 'du coup'" } },
  truc = { word = "truc", pos = "noun", gender = "m (le truc)", ipa = "tʁyk", glosses = { "(informal) thing, stuff; trick, knack" }, tags = { "colloquial" } },
  ouais = { word = "ouais", pos = "interjection", ipa = "wɛ", glosses = { "(informal) yeah, yep (spoken variant of oui)" }, tags = { "colloquial" } },
  comprends = { word = "comprends", pos = "verb", ipa = "kɔ̃.pʁɑ̃", glosses = { "1st/2nd-person singular present of comprendre ('to understand')" }, form_of = "comprendre" },
  comprendre = { word = "comprendre", pos = "verb", ipa = "kɔ̃.pʁɑ̃dʁ", glosses = { "to understand; to include" }, forms = { "je comprends", "nous comprenons", "j'ai compris" } },
  donc = { word = "donc", pos = "conjunction", ipa = "dɔ̃k", glosses = { "therefore, so, thus" } },
  besoin = { word = "besoin", pos = "noun", gender = "m (le besoin)", ipa = "bə.zwɛ̃", glosses = { "need; in 'avoir besoin de': to need" } },
  hasard = { word = "hasard", pos = "noun", gender = "m (le hasard)", ipa = "a.zaʁ", glosses = { "chance, coincidence (aspirate 'h': never l'hasard)" } },
}

local function strip_elision(w)
  return w:gsub("^[cdjlmnstCDJLMNST]['’]", ""):gsub("^[qQ][uU]['’]", "")
end

--- Instant pure-Lua lookup. Returns formatted lines or nil if not in seed.
---@param word string
---@return string[]|nil
function M.lookup_local(word)
  local w = vim.fn.tolower(vim.trim(word or ""))
  if w == "" then return nil end
  local hit = SEED[w] or SEED[strip_elision(w)]
  if not hit then
    return nil
  end
  local entries = { hit }
  if hit.form_of and SEED[hit.form_of] then
    table.insert(entries, SEED[hit.form_of])
  end
  local lines = {}
  for _, e in ipairs(entries) do
    local hdr = e.word
    if e.pos then hdr = hdr .. " [" .. e.pos .. "]" end
    if e.gender then hdr = hdr .. " (" .. e.gender .. ")" end
    if e.ipa then hdr = hdr .. "  /" .. e.ipa .. "/" end
    table.insert(lines, hdr)
    if e.tags then table.insert(lines, "  Tags: " .. table.concat(e.tags, ", ")) end
    for i, g in ipairs(e.glosses or {}) do
      table.insert(lines, string.format("  %d. %s", i, g))
    end
    if e.forms then table.insert(lines, "  Forms: " .. table.concat(e.forms, ", ")) end
    if e.etymology then table.insert(lines, "  Etymology: " .. e.etymology) end
  end
  return lines
end

return M
