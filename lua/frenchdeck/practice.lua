-- Distraction-free, 1-card-at-a-time Duolingo-style practice buffer for Neovim.
-- Built around CLT (minimal chrome), Audio-First dual-coding, Progressive Hints, Visual Pitch & A/B self-replay.
local M = {}

local function fd()
  return require("frenchdeck")
end

local function run_learn(root, args)
  local cmd = { fd().find_python(root), "-m", "learn" }
  vim.list_extend(cmd, args)
  local res = vim.system(cmd, { cwd = root, text = true }):wait()
  return (res.stdout or ""):gsub("%s+$", ""), (res.stderr or ""):gsub("%s+$", ""), res.code or 0
end

local function run_learn_async(root, args, cb)
  local cmd = { fd().find_python(root), "-m", "learn" }
  vim.list_extend(cmd, args)
  vim.system(cmd, { cwd = root, text = true }, function(res)
    vim.schedule(function()
      cb((res.stdout or ""):gsub("%s+$", ""), (res.stderr or ""):gsub("%s+$", ""), res.code or 0)
    end)
  end)
end

local function wrap_indent(text, prefix, width)
  width = width or 72
  if not text or text == "" then
    return {}
  end
  local out = {}
  local cur = prefix
  for word in text:gmatch("%S+") do
    if #cur + #word + 1 > width and cur ~= prefix then
      table.insert(out, cur)
      cur = string.rep(" ", #prefix) .. word
    else
      cur = (cur == prefix) and (cur .. word) or (cur .. " " .. word)
    end
  end
  if cur ~= prefix then
    table.insert(out, cur)
  end
  return out
end

--- Build a progressive hint string (level 1 = first letters, level 2 = first half).
local function build_hint_text(target, level)
  if not target or target == "" then
    return ""
  end
  local chars = vim.fn.split(target, "\\zs")
  local n = #chars
  if level == 1 then
    local show = math.min(2, math.max(1, math.floor(n / 4)))
    local out = {}
    for i = 1, n do
      if i <= show or chars[i]:match("[%s%p]") then
        table.insert(out, chars[i])
      else
        table.insert(out, "_")
      end
    end
    return table.concat(out)
  end
  local show = math.max(2, math.ceil(n * 0.5))
  local out = {}
  for i = 1, n do
    if i <= show or chars[i]:match("[%s%p]") then
      table.insert(out, chars[i])
    else
      table.insert(out, "_")
    end
  end
  return table.concat(out)
end

--- Auto-play cached French audio silently if Audio-First is enabled (zero GPU wake).
local function maybe_autoplay_cached(state)
  if not state.audio_first then
    return
  end
  local card = state.cards[state.idx]
  if not card or (card.minimal_pair and card.minimal_pair ~= vim.NIL) then
    return
  end
  local fr = (state.register == "spoken" and card.fr_spoken and card.fr_spoken ~= vim.NIL)
      and card.fr_spoken
      or card.fr_written
  if fr and fr ~= "" then
    run_learn_async(state.root, { "--speak", fr, "--cached-only" }, function() end)
  end
end

--- Render the current single card cleanly inside the practice buffer.
---@param state table
local function render(state)
  if not vim.api.nvim_buf_is_valid(state.buf) then
    return
  end
  local card = state.cards[state.idx]
  if not card then
    return
  end

  local reg = state.register
  local fr_main = (reg == "spoken" and card.fr_spoken and card.fr_spoken ~= vim.NIL) and card.fr_spoken or card.fr_written
  local ipa_main = (reg == "spoken" and card.ipa_spoken and card.ipa_spoken ~= "" and card.ipa_spoken ~= vim.NIL)
      and card.ipa_spoken
      or card.ipa_written
  local has_spoken_alt = card.fr_spoken and card.fr_spoken ~= vim.NIL and card.fr_spoken ~= "" and card.fr_spoken ~= card.fr_written

  local lines = {}
  local rule = "  " .. string.rep("─", 70)

  local reg_badge = reg == "spoken" and "SPOKEN" or "WRITTEN"
  local af_badge = state.audio_first and " [AUDIO-FIRST]" or ""
  local header = string.format(
    "  [%s] %s   (%d / %d)   [%s] [%s]%s",
    card.cefr or state.cefr,
    state.title,
    state.idx,
    #state.cards,
    card.badge or "new",
    reg_badge,
    af_badge
  )
  table.insert(lines, "")
  table.insert(lines, header)
  table.insert(lines, rule)
  table.insert(lines, "")

  -- Actionable single-task view
  if card.minimal_pair and card.minimal_pair ~= vim.NIL then
    local mp = card.minimal_pair
    table.insert(lines, "  TASK: Ear Training (HVPT) — press <Enter> to hear a talker, then pick (A) or (B)")
    table.insert(lines, "")
    if mp.contrast and mp.contrast ~= "" then
      table.insert(lines, "  Pattern:  " .. mp.contrast)
      table.insert(lines, "")
    end
    table.insert(lines, string.format("      (A) %s  —  %s", mp.a_fr, mp.a_en))
    table.insert(lines, string.format("      (B) %s  —  %s", mp.b_fr, mp.b_en))
    table.insert(lines, "")
    if state.revealed then
      table.insert(lines, "  French:   " .. fr_main)
      if ipa_main and ipa_main ~= "" then
        table.insert(lines, "  IPA:      /" .. ipa_main .. "/")
      end
    end
  else
    local is_cloze = card.masked and card.masked ~= "" and card.cloze_answer and card.cloze_answer ~= vim.NIL
    if state.passed_this_card then
      table.insert(lines, "  TASK: Completed! Press <Enter> or <Tab> for the next card.")
    elseif is_cloze then
      table.insert(lines, "  TASK: Press <Enter> to fill in the blank  ([H] hint, [r] listen, <Space> reveal)")
    else
      table.insert(lines, "  TASK: Press <Enter> to type in French  ([H] hint, [r] listen, [v] speak)")
    end
    table.insert(lines, "")

    if card.is_variant then
      table.insert(lines, "  (Fresh everyday variant — testing the grammar pattern, not rote memory)")
      table.insert(lines, "")
    end

    for _, l in ipairs(wrap_indent('"' .. (card.en or "") .. '"', "  Prompt:   ", 74)) do
      table.insert(lines, l)
    end
    table.insert(lines, "")

    if is_cloze and not state.revealed then
      for _, l in ipairs(wrap_indent(card.masked, "  Cloze:    ", 74)) do
        table.insert(lines, l)
      end
      table.insert(lines, "")
    end

    -- Progressive Hint Ladder (CLT scaffolding)
    if state.hint_level > 0 and not state.revealed then
      local target = is_cloze and card.cloze_answer or fr_main
      local hint_str = build_hint_text(target, state.hint_level)
      local tag = state.hint_level == 1 and " (Hint 1/2 — press [H] again for slow audio + more)" or " (Hint 2/2 — playing 0.72x slow)"
      table.insert(lines, "  Hint:     " .. hint_str .. tag)
      if card.pattern and card.pattern ~= "" then
        for _, l in ipairs(wrap_indent(card.pattern, "  Pattern:  ", 74)) do
          table.insert(lines, l)
        end
      end
      table.insert(lines, "")
    elseif card.pattern and card.pattern ~= "" and state.revealed then
      for _, l in ipairs(wrap_indent(card.pattern, "  Pattern:  ", 74)) do
        table.insert(lines, l)
      end
    end

    if state.revealed then
      table.insert(lines, "")
      for _, l in ipairs(wrap_indent(fr_main, "  French:   ", 74)) do
        table.insert(lines, l)
      end
      if has_spoken_alt then
        if reg == "written" then
          for _, l in ipairs(wrap_indent(card.fr_spoken, "  Spoken:   ", 74)) do
            table.insert(lines, l)
          end
        else
          for _, l in ipairs(wrap_indent(card.fr_written, "  Written:  ", 74)) do
            table.insert(lines, l)
          end
        end
      end
      if ipa_main and ipa_main ~= "" then
        table.insert(lines, "  IPA:      /" .. ipa_main .. "/")
      end
    end
  end

  if state.revealed then
    if card.source_label and card.source_label ~= "" then
      table.insert(lines, "")
      local src = "[" .. (card.source_kind or "source") .. "] " .. card.source_label
      for _, l in ipairs(wrap_indent(src, "  Source:   ", 74)) do
        table.insert(lines, l)
      end
    end
    if card.notes and card.notes ~= "" then
      for _, l in ipairs(wrap_indent(card.notes, "  Note:     ", 74)) do
        table.insert(lines, l)
      end
    end
  end

  if state.show_ipa then
    local guide = (reg == "spoken" and card.ipa_guide_spoken) or card.ipa_guide_written or {}
    table.insert(lines, "")
    table.insert(lines, "  Pronunciation Guide:")
    if #guide == 0 then
      table.insert(lines, "    (No IPA symbols on this card)")
    else
      for _, g in ipairs(guide) do
        table.insert(lines, "  " .. g)
      end
    end
  end

  if state.feedback and #state.feedback > 0 then
    table.insert(lines, "")
    table.insert(lines, rule)
    for _, fl in ipairs(state.feedback) do
      table.insert(lines, "  " .. fl)
    end
  end

  -- Minimal single-line footer by default (press [?] to expand full keys)
  table.insert(lines, "")
  table.insert(lines, rule)
  table.insert(lines, "  [Enter] Practice   [Space] Reveal   [H] Hint   [Tab/S-Tab] Next/Prev   [?] Keys")
  if state.show_keys then
    table.insert(lines, "  [r/s] Audio 1x/0.72x  [R] Multi-voice HVPT  [a] Audio-First  [c] Spoken/Written")
    table.insert(lines, "  [v] Speak+IPA  [S] Shadow  [A] A/B Self-Replay  [p] Produce  [N] Novel Glimmer")
    table.insert(lines, "  [i] IPA Guide  [w] Lookup  [g] Coach  [y/x] Got it/Again  [u] Undo  [C] Complete  [q] Quit")
  end
  table.insert(lines, "")

  vim.bo[state.buf].modifiable = true
  vim.api.nvim_buf_set_lines(state.buf, 0, -1, false, lines)
  vim.bo[state.buf].modifiable = false
end

local function reset_card_view(state)
  state.revealed = false
  state.show_ipa = false
  state.hint_level = 0
  state.passed_this_card = false
  state.feedback = {}
end

local function next_card(state, delta)
  local nxt = state.idx + delta
  if nxt < 1 then
    vim.notify("frenchdeck: already on the first card", vim.log.levels.INFO)
    return
  end
  if nxt > #state.cards then
    vim.notify("frenchdeck: end of lesson! Press [C] to complete deck or [q] to exit.", vim.log.levels.INFO)
    return
  end
  state.idx = nxt
  reset_card_view(state)
  render(state)
  maybe_autoplay_cached(state)
end

local function do_ear_drill(state)
  local card = state.cards[state.idx]
  state.feedback = { "Playing blind HVPT minimal-pair clip..." }
  render(state)
  run_learn_async(state.root, { "--drill-ear", card.id, "--ear-play" }, function(out, err, code)
    if code ~= 0 then
      state.feedback = { "[RETRY] " .. (err ~= "" and err or out) }
      render(state)
      return
    end
    local ok, info = pcall(vim.json.decode, out)
    if not ok or not info.target then
      return
    end
    local talker = info.profile and (" | talker: " .. info.profile) or ""
    local choices = {
      { key = "a", label = "(A) " .. info.a_label },
      { key = "b", label = "(B) " .. info.b_label },
    }
    vim.ui.select(choices, {
      prompt = "Which sound did you hear? [" .. (info.contrast or "") .. talker .. "]:",
      format_item = function(item) return item.label end,
    }, function(pick)
      if not pick then
        return
      end
      local gout = run_learn(state.root, { "--drill-ear", card.id, "--ear-target", info.target, "--answer", pick.key })
      local passed = gout:match("^%[PASS%]") ~= nil
      state.revealed = true
      state.passed_this_card = passed
      if passed then
        card.badge = "ok"
      end
      state.feedback = vim.split(gout, "\r?\n")
      render(state)
    end)
  end)
end

local function do_type_drill(state, novel)
  local card = state.cards[state.idx]
  local drill_mode = (card.masked and card.masked ~= "" and card.cloze_answer and card.cloze_answer ~= vim.NIL)
      and "cloze"
      or state.register
  local expected = drill_mode == "cloze" and card.cloze_answer
      or (drill_mode == "spoken" and card.fr_spoken and card.fr_spoken ~= vim.NIL and card.fr_spoken or card.fr_written)
  local prompt

  if novel then
    state.feedback = { "Asking Glimmer for a brand-new sentence on this pattern..." }
    render(state)
    local pout, perr, pcode = run_learn(state.root, { "--drill-prompt", card.id, "--novel" })
    if pcode == 0 then
      local ok, info = pcall(vim.json.decode, pout)
      if ok and type(info) == "table" and info.en then
        drill_mode = info.mode or "written"
        expected = info.expected or info.fr_written
        if drill_mode == "cloze" and info.masked and info.masked ~= "" then
          prompt = "[NOVEL] Cloze (" .. info.en .. ") | " .. info.masked .. " > "
        else
          prompt = "[NOVEL] Type French (" .. info.en .. ") > "
        end
      end
    else
      state.feedback = { perr ~= "" and perr or pout }
      render(state)
      return
    end
  end

  if not prompt then
    if drill_mode == "cloze" then
      prompt = "Fill the blank (" .. card.masked .. ") > "
    else
      prompt = "Type in French (" .. card.en .. ") > "
    end
  end

  vim.ui.input({ prompt = prompt }, function(answer)
    if not answer or answer:gsub("%s+", "") == "" then
      return
    end
    local out, err, code = run_learn(state.root, {
      "--drill-type",
      card.id,
      "--drill-mode",
      drill_mode,
      "--expected",
      expected or "",
      "--answer",
      answer,
    })
    if code ~= 0 then
      state.feedback = { "[RETRY] " .. (err ~= "" and err or out) }
      render(state)
      return
    end
    local passed = out:match("^%[PASS%]") ~= nil
    state.revealed = true
    state.passed_this_card = passed
    card.badge = passed and "ok" or "due"
    state.feedback = { "Your Attempt: " .. answer, out }
    render(state)
  end)
end

local function do_speak_or_shadow(state, shadow)
  local card = state.cards[state.idx]
  local flag = shadow and "--shadow" or "--drill-speak"
  state.feedback = {
    shadow and "Shadowing: listen slow (0.72x) -> native (1.0x) -> repeat aloud..."
      or "Listening on mic... speak aloud now!",
  }
  render(state)
  run_learn_async(state.root, { flag, card.id, "--register", state.register }, function(out, err, code)
    if code ~= 0 then
      state.feedback = { "[RETRY] " .. (err ~= "" and err or out) }
      render(state)
      return
    end
    state.revealed = true
    local lines = vim.split(out, "\r?\n")
    local passed = out:match("Great pronunciation") ~= nil or out:match("Understandable") ~= nil
    state.passed_this_card = passed
    card.badge = passed and "ok" or "due"
    state.feedback = lines
    render(state)
  end)
end

local function do_produce(state)
  local card = state.cards[state.idx]
  local pat = (card.pattern and card.pattern ~= "") and card.pattern or card.fr_written
  vim.ui.input({ prompt = "Invent YOUR French sentence [" .. pat .. "] > " }, function(sentence)
    if not sentence or sentence:gsub("%s+", "") == "" then
      return
    end
    state.feedback = { "Evaluating your original sentence..." }
    render(state)
    run_learn_async(state.root, { "--produce", card.id, "--answer", sentence }, function(out, err, code)
      if code ~= 0 then
        state.feedback = { "[RETRY] " .. (err ~= "" and err or out) }
        render(state)
        return
      end
      local passed = out:match("^%[PASS%]") ~= nil
      state.revealed = true
      state.passed_this_card = passed
      card.badge = passed and "ok" or "due"
      local lines = { "Your Attempt: " .. sentence }
      vim.list_extend(lines, vim.split(out, "\r?\n"))
      state.feedback = lines
      render(state)
    end)
  end)
end

local function do_lookup(state)
  local card = state.cards[state.idx]
  local fr = (state.register == "spoken" and card.fr_spoken and card.fr_spoken ~= vim.NIL)
      and card.fr_spoken
      or card.fr_written
  local words = {}
  local seen = {}
  for w in fr:gmatch("[%a\192-\255'’-]+") do
    local lw = w:lower()
    if not seen[lw] then
      seen[lw] = true
      table.insert(words, w)
    end
  end
  vim.ui.select(words, { prompt = "Look up French word (offline Wiktionary):" }, function(choice)
    if not choice then
      return
    end
    local out = run_learn(state.root, { "--lookup", choice })
    state.feedback = vim.split(out, "\r?\n")
    render(state)
  end)
end

--- Open the clean, distraction-free 1-card Duolingo-style practice buffer.
---@param target string|nil  "daily" | "a1".."c2" | "<unit_id>"
---@param start_card_id string|nil
function M.open(target, start_card_id)
  local root = fd().find_repo_root(0)
  if not root then
    vim.notify("frenchdeck: open Neovim inside your french repo first", vim.log.levels.WARN)
    return
  end

  local resolved_target = target
  if not resolved_target or resolved_target == "" then
    if vim.bo.filetype == "frenchdeck" then
      local _, _, fields = fd().current_card()
      if fields.unit then
        resolved_target = fields.unit
        start_card_id = start_card_id or fields.id
      end
    end
    resolved_target = resolved_target or "daily"
  end

  local out, err, code = run_learn(root, { "--practice-json", resolved_target })
  if code ~= 0 then
    vim.notify("frenchdeck: " .. (err ~= "" and err or out), vim.log.levels.ERROR)
    return
  end
  local ok, data = pcall(vim.json.decode, out)
  if not ok or type(data) ~= "table" or type(data.cards) ~= "table" or #data.cards == 0 then
    vim.notify("frenchdeck: no cards available for '" .. resolved_target .. "'", vim.log.levels.WARN)
    return
  end

  local start_idx = 1
  if start_card_id then
    for i, c in ipairs(data.cards) do
      if c.id == start_card_id then
        start_idx = i
        break
      end
    end
  end

  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_set_current_buf(buf)
  vim.bo[buf].buftype = "nofile"
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].swapfile = false
  vim.bo[buf].filetype = "frenchcard"
  pcall(vim.api.nvim_buf_set_name, buf, "FrenchPractice://" .. data.unit_id)

  vim.wo.wrap = true
  vim.wo.linebreak = true
  vim.wo.number = false
  vim.wo.relativenumber = false
  vim.wo.signcolumn = "no"
  vim.wo.colorcolumn = ""

  local state = {
    buf = buf,
    root = root,
    unit_id = data.unit_id,
    cefr = data.cefr,
    title = data.title,
    deck_path = data.deck_path,
    cards = data.cards,
    idx = start_idx,
    register = "written",
    audio_first = fd().config.audio_first ~= false,
    revealed = false,
    show_ipa = false,
    show_keys = false,
    hint_level = 0,
    passed_this_card = false,
    feedback = {},
  }

  local map = function(lhs, fn, desc)
    vim.keymap.set("n", lhs, fn, { buffer = buf, silent = true, nowait = true, desc = desc })
  end

  local function current_fr()
    local card = state.cards[state.idx]
    return (state.register == "spoken" and card.fr_spoken and card.fr_spoken ~= vim.NIL)
        and card.fr_spoken
        or card.fr_written
  end

  map("<CR>", function()
    local card = state.cards[state.idx]
    if state.passed_this_card then
      next_card(state, 1)
    elseif card.minimal_pair and card.minimal_pair ~= vim.NIL then
      do_ear_drill(state)
    else
      do_type_drill(state, false)
    end
  end, "Practice current card (or advance if passed)")

  map("<Space>", function()
    state.revealed = not state.revealed
    render(state)
  end, "Reveal / hide answer")

  -- Progressive Hint Ladder (H): 1 = pattern + first letters, 2 = half + slow audio, 3 = full reveal
  map("H", function()
    if state.revealed then
      return
    end
    state.hint_level = state.hint_level + 1
    if state.hint_level == 2 then
      run_learn_async(state.root, { "--speak", current_fr(), "--slow" }, function() end)
    elseif state.hint_level >= 3 then
      state.revealed = true
    end
    render(state)
  end, "Progressive hint (1: letters/pattern, 2: slow audio, 3: reveal)")

  map("a", function()
    state.audio_first = not state.audio_first
    render(state)
  end, "Toggle Audio-First auto-play on cached cards")

  map("<Tab>", function() next_card(state, 1) end, "Next card")
  map("l", function() next_card(state, 1) end, "Next card")
  map("n", function() next_card(state, 1) end, "Next card")
  map("<S-Tab>", function() next_card(state, -1) end, "Previous card")
  map("h", function() next_card(state, -1) end, "Previous card")
  map("b", function() next_card(state, -1) end, "Previous card")

  map("r", function()
    run_learn_async(state.root, { "--speak", current_fr() }, function(_, e, c)
      if c ~= 0 and e ~= "" then
        state.feedback = { "[RETRY] " .. e }
        render(state)
      end
    end)
  end, "Play French audio (1.0x)")

  map("R", function()
    run_learn_async(state.root, { "--speak", current_fr(), "--hvpt" }, function(_, e, c)
      if c ~= 0 and e ~= "" then
        state.feedback = { "[RETRY] " .. e }
        render(state)
      end
    end)
  end, "Play French with random HVPT talker variation")

  map("s", function()
    run_learn_async(state.root, { "--speak", current_fr(), "--slow" }, function(_, e, c)
      if c ~= 0 and e ~= "" then
        state.feedback = { "[RETRY] " .. e }
        render(state)
      end
    end)
  end, "Play French audio slow (0.72x)")

  map("A", function()
    state.feedback = { "Playing A/B comparison: Native -> Your Recording -> Native..." }
    render(state)
    run_learn_async(state.root, { "--ab-replay", current_fr() }, function(_, e, c)
      if c ~= 0 then
        state.feedback = { "[RETRY] " .. (e ~= "" and e or "Speak [v] or shadow [S] first.") }
      else
        state.feedback = { "Finished A/B comparison (Native -> Yours -> Native)." }
      end
      render(state)
    end)
  end, "A/B self-replay (Native -> Your Recording -> Native)")

  map("c", function()
    state.register = state.register == "written" and "spoken" or "written"
    render(state)
  end, "Toggle written / spoken register")

  map("e", function() do_ear_drill(state) end, "Minimal-pair ear check")
  map("t", function() do_type_drill(state, false) end, "Type / cloze drill")
  map("N", function() do_type_drill(state, true) end, "Novel Glimmer sentence drill")
  map("v", function() do_speak_or_shadow(state, false) end, "Speak & IPA check")
  map("S", function() do_speak_or_shadow(state, true) end, "Shadowing drill")
  map("p", function() do_produce(state) end, "Pushed output (write your own sentence)")

  map("i", function()
    state.show_ipa = not state.show_ipa
    render(state)
  end, "Toggle plain-English pronunciation guide")

  map("w", function() do_lookup(state) end, "Offline Wiktionary word lookup")

  map("g", function()
    local card = state.cards[state.idx]
    state.feedback = { "Asking Glimmer coach..." }
    render(state)
    run_learn_async(state.root, { "--coach", card.id, "--register", state.register }, function(o, e)
      state.feedback = vim.split(o ~= "" and o or e, "\r?\n")
      render(state)
    end)
  end, "Ask Glimmer coach")

  map("y", function()
    local card = state.cards[state.idx]
    local o = run_learn(state.root, { "--pass-card", card.id })
    card.badge = "ok"
    vim.notify(o, vim.log.levels.INFO)
    if state.idx < #state.cards then
      next_card(state, 1)
    else
      state.passed_this_card = true
      state.feedback = { "[PASS] " .. o }
      render(state)
    end
  end, "Log Got It (Pass) and advance")

  map("x", function()
    local card = state.cards[state.idx]
    local o = run_learn(state.root, { "--fail-card", card.id })
    card.badge = "due"
    state.revealed = true
    state.feedback = { "[RETRY] " .. o }
    render(state)
  end, "Log Practice Again (saves to struggles.yaml)")

  map("u", function()
    local o = run_learn(state.root, { "--undo" })
    state.feedback = { o }
    render(state)
  end, "Undo last logged card")

  map("C", function()
    local uid = state.unit_id ~= "daily" and state.unit_id or state.cards[state.idx].unit
    local o = run_learn(state.root, { "--complete-unit", uid })
    for _, c in ipairs(state.cards) do
      if c.unit == uid then
        c.badge = "ok"
      end
    end
    state.feedback = { "[PASS] " .. o }
    render(state)
  end, "Mark lesson complete")

  map("o", function()
    if state.deck_path and state.deck_path ~= "" then
      vim.cmd("edit " .. vim.fn.fnameescape(state.deck_path))
    end
  end, "Open raw YAML deck")

  map("?", function()
    state.show_keys = not state.show_keys
    render(state)
  end, "Toggle inline keymap legend")

  map("g?", function() vim.cmd("help frenchdeck-practice") end, "Open FrenchDeck practice help")
  map("q", function() vim.cmd("bdelete!") end, "Close practice buffer")

  render(state)
  maybe_autoplay_cached(state)
end

return M
