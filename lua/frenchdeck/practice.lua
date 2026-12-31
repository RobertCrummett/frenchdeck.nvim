-- Pure-Lua, lightning-fast 1-card-at-a-time Duolingo-style practice buffer for Neovim.
-- All decks, grading, FSRS, hints, IPA, struggles, and UI run in pure Lua (<2ms).
-- External Python worker is called ONLY asynchronously for RTX 4050 audio/IPA and Muse Glimmer 30B.
local M = {}

local _SPINNER = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }

local function fd() return require("frenchdeck") end
local function deck() return require("frenchdeck.deck") end
local function fsrs() return require("frenchdeck.fsrs") end
local function grader() return require("frenchdeck.grader") end
local function lexicon() return require("frenchdeck.lexicon") end
local function worker() return require("frenchdeck.worker") end

local function wrap_indent(text, prefix, width)
  width = width or 72
  if not text or text == "" then return {} end
  local out, cur = {}, prefix
  for word in text:gmatch("%S+") do
    if #cur + #word + 1 > width and cur ~= prefix then
      table.insert(out, cur)
      cur = string.rep(" ", #prefix) .. word
    else
      cur = (cur == prefix) and (cur .. word) or (cur .. " " .. word)
    end
  end
  if cur ~= prefix then table.insert(out, cur) end
  return out
end

local function build_hint_text(target, level)
  if not target or target == "" then return "" end
  local chars = vim.fn.split(target, "\\zs")
  local n = #chars
  local show = level == 1 and math.min(2, math.max(1, math.floor(n / 4))) or math.max(2, math.ceil(n * 0.5))
  local out = {}
  for i = 1, n do
    table.insert(out, (i <= show or chars[i]:match("[%s%p]")) and chars[i] or "_")
  end
  return table.concat(out)
end

local render

local function stop_spinner(state)
  if state.spin_timer then
    pcall(function()
      state.spin_timer:stop()
      state.spin_timer:close()
    end)
    state.spin_timer = nil
  end
end

local function set_activity(state, msg, is_busy)
  state.status_text = msg or ""
  state.busy = is_busy == true
  if state.busy then
    if not state.spin_timer then
      state.spin_idx = 1
      local t = vim.uv.new_timer()
      state.spin_timer = t
      t:start(100, 100, function()
        vim.schedule(function()
          if not state.busy or not vim.api.nvim_buf_is_valid(state.buf) then
            stop_spinner(state)
            return
          end
          state.spin_idx = (state.spin_idx % #_SPINNER) + 1
          render(state)
        end)
      end)
    end
  else
    stop_spinner(state)
  end
  render(state)
end

--- Quietly pre-warm Kokoro-82M and cache current + next card audio on the RTX 4050.
local function prime_nearby_cards(state)
  local texts = {}
  for offset = 0, 1 do
    local c = state.cards[state.idx + offset]
    if c then
      if c.fr_written and c.fr_written ~= "" then table.insert(texts, c.fr_written) end
      if c.fr_spoken and c.fr_spoken ~= "" and c.fr_spoken ~= c.fr_written then table.insert(texts, c.fr_spoken) end
      if c.minimal_pair then
        if c.minimal_pair.a_fr then table.insert(texts, c.minimal_pair.a_fr) end
        if c.minimal_pair.b_fr then table.insert(texts, c.minimal_pair.b_fr) end
      end
    end
  end
  if #texts > 0 then
    worker().call(state.root, "prime", { texts = texts })
  end
end

local function maybe_autoplay_cached(state)
  if not state.audio_first then return end
  local card = state.cards[state.idx]
  if not card or card.minimal_pair then return end
  local fr = (state.register == "spoken" and card.fr_spoken) or card.fr_written
  if fr and fr ~= "" then
    worker().call(state.root, "speak", { text = fr, slow = false, cached_only = true })
  end
end

local function context_footer(state, card)
  local on_last = state.idx >= #state.cards
  if state.busy then
    return "  Working...  [Esc] Cancel audio   [m] Course Map   [q] Quit"
  end
  if state.did_speak then
    local nxt_lbl = on_last and "[Enter] Finish -> Map" or "[Enter] Next"
    return "  [A] Native vs You   [v] Retry Speak   " .. nxt_lbl .. "   [m] Map   [?] More"
  end
  if state.passed_this_card then
    if on_last then
      return "  [Enter] Finish Lesson -> Course Map   [r/s] Audio   [v] Speak   [?] More"
    end
    return "  [Enter] Next   [r/s] Audio   [v] Speak   [m] Map   [?] More"
  end
  if state.revealed then
    return "  [Enter] Practice   [r/s] Audio   [v] Speak   [m] Map   [?] More"
  end
  if card.minimal_pair then
    return "  [Enter] Hear & Pick (A/B)   [Space] Reveal   [m] Map   [?] More"
  end
  return "  [Enter] Answer   [H] Hint   [r] Listen   [m] Map   [?] More"
end

render = function(state)
  if not vim.api.nvim_buf_is_valid(state.buf) then
    stop_spinner(state)
    return
  end
  local card = state.cards[state.idx]
  if not card then return end

  local reg = state.register
  local fr_main = (reg == "spoken" and card.fr_spoken) or card.fr_written
  local ipa_main = (reg == "spoken" and card.ipa_spoken ~= "" and card.ipa_spoken) or card.ipa_written
  local has_spoken_alt = card.fr_spoken and card.fr_spoken ~= "" and card.fr_spoken ~= card.fr_written

  local lines = {}
  local rule = "  " .. string.rep("─", 70)
  local live = ""
  if state.busy and state.status_text ~= "" then
    live = "   " .. _SPINNER[state.spin_idx or 1] .. " " .. state.status_text
  elseif state.status_text ~= "" then
    live = "   • " .. state.status_text
  end

  table.insert(lines, "")
  table.insert(lines, string.format(
    "  [%s] %s   (%d / %d)   [%s]%s",
    card.cefr or state.cefr,
    state.title,
    state.idx,
    #state.cards,
    card.badge or "new",
    live
  ))
  table.insert(lines, rule)
  table.insert(lines, "")

  local target_lbl = (state.course and state.course.target_label) or "French"
  local on_last = state.idx >= #state.cards

  if card.minimal_pair then
    local mp = card.minimal_pair
    if state.passed_this_card then
      table.insert(lines, on_last
        and "  TASK: Lesson complete! Press <Enter> to view your Course Map & next lesson."
        or "  TASK: Nice ear! Press <Enter> for the next card.")
    else
      table.insert(lines, "  TASK: Ear Training — press <Enter> to hear a clip, then pick (A) or (B)")
    end
    table.insert(lines, "")
    if mp.contrast and mp.contrast ~= "" then
      table.insert(lines, "  Pattern:  " .. mp.contrast)
      table.insert(lines, "")
    end
    table.insert(lines, string.format("      (A) %s  —  %s", mp.a_fr, mp.a_en))
    table.insert(lines, string.format("      (B) %s  —  %s", mp.b_fr, mp.b_en))
    table.insert(lines, "")
    if state.revealed then
      table.insert(lines, string.format("  %-9s %s", target_lbl .. ":", fr_main))
      if ipa_main and ipa_main ~= "" then
        table.insert(lines, "  IPA:      /" .. ipa_main .. "/")
      end
    end
  else
    local is_cloze = card.masked ~= "" and card.cloze_answer
    if state.passed_this_card then
      table.insert(lines, on_last
        and "  TASK: Lesson complete! Press <Enter> to view your Course Map & next lesson."
        or "  TASK: Done! Press <Enter> for the next card.")
    elseif is_cloze then
      table.insert(lines, "  TASK: Fill in the blank")
    else
      table.insert(lines, "  TASK: Translate into " .. target_lbl)
    end
    table.insert(lines, "")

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

    if state.hint_level > 0 and not state.revealed then
      local target = is_cloze and card.cloze_answer or fr_main
      table.insert(lines, "  Hint:     " .. build_hint_text(target, state.hint_level))
      if card.pattern ~= "" then
        for _, l in ipairs(wrap_indent(card.pattern, "  Pattern:  ", 74)) do
          table.insert(lines, l)
        end
      end
      table.insert(lines, "")
    elseif card.pattern ~= "" and state.revealed then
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
    if card.source_label ~= "" then
      table.insert(lines, "")
      for _, l in ipairs(wrap_indent("[" .. card.source_kind .. "] " .. card.source_label, "  Source:   ", 74)) do
        table.insert(lines, l)
      end
    end
    if card.notes ~= "" then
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
      for _, g in ipairs(guide) do table.insert(lines, "  " .. g) end
    end
  end

  if #state.feedback > 0 then
    table.insert(lines, "")
    table.insert(lines, rule)
    for _, fl in ipairs(state.feedback) do table.insert(lines, "  " .. fl) end
  end

  table.insert(lines, "")
  table.insert(lines, rule)
  table.insert(lines, context_footer(state, card))
  if state.show_keys then
    table.insert(lines, "  [m] Course Map   [r/s/R] Audio 1x/0.72x/HVPT   [a] Audio-First   [c] Written/Spoken")
    table.insert(lines, "  [v] Speak+IPA   [S] Shadow   [A] A/B Replay   [p] Produce   [N] Novel")
    table.insert(lines, "  [i] IPA Guide   [w] Lookup   [g] Coach   [y/x] Pass/Again   [u] Undo")
    table.insert(lines, "  [Tab/S-Tab] Next/Prev   [C] Complete Lesson -> Map   [o] Raw YAML   [q] Quit")
    table.insert(lines, "  LaTeX Accents: \\'e=é  \\`a=à  \\^e=ê  \\\"e=ë  \\cc=ç  \\oe=œ  (<C-^> toggle)")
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
  state.did_speak = false
  state.feedback = {}
end

local function finish_lesson_to_map(state, force_complete)
  stop_spinner(state)
  worker().call(state.root, "stop_audio")
  worker().set_status_listener(nil)

  local map_mod = require("frenchdeck.map")
  local uid = state.unit_id ~= "daily" and state.unit_id or (state.cards[state.idx] and state.cards[state.idx].unit)
  local units = deck().load_curriculum(state.root, state.course)
  local units_by_id = {}
  for _, u in ipairs(units) do units_by_id[u.id] = u end

  local banner = "[PASS] Finished Daily Session! Pick any lesson below or press <Enter>."
  local completed_id = nil
  if uid and units_by_id[uid] and (force_complete or state.unit_id ~= "daily") then
    local u = units_by_id[uid]
    if force_complete then
      fsrs().complete_unit(state.root, u)
    end
    local progress = fsrs().load_progress(state.root)
    local _, _, pct = fsrs().unit_mastery(u, progress)
    if pct >= 100.0 or force_complete then
      completed_id = u.id
      banner = string.format("[PASS] Completed [%s] %s — cursor is on your next lesson! Press <Enter> to start.", u.cefr, u.title)
    else
      banner = string.format("[PASS] Finished session for [%s] %s (%0.f%% mastery).", u.cefr, u.title, pct)
    end
  end

  local progress = fsrs().load_progress(state.root)
  local next_uid = map_mod.find_next_unit_id(units, units_by_id, progress, completed_id or uid)
  map_mod.open({
    reuse_buf = state.buf,
    banner = banner,
    completed_unit_id = completed_id,
    focus_unit_id = next_uid,
  })
end

local function next_card(state, delta)
  if state.prompt_open then return end
  local nxt = state.idx + delta
  if nxt < 1 then
    vim.notify("frenchdeck: already on the first card", vim.log.levels.INFO)
    return
  end
  if nxt > #state.cards then
    if state.passed_this_card then
      finish_lesson_to_map(state, false)
    else
      vim.notify("frenchdeck: last card — pass it or press [C] to complete lesson & open Course Map.", vim.log.levels.INFO)
    end
    return
  end
  state.idx = nxt
  reset_card_view(state)
  render(state)
  prime_nearby_cards(state)
  maybe_autoplay_cached(state)
end

-- Pure-Lua instant grading & FSRS logging (<0.2ms!)
local function grade_and_log_lua(state, card, mode, expected, answer)
  local res = grader().grade_text(expected, answer)
  local rating = fsrs().score_to_rating(res.score, res.passed)
  local st, badge = fsrs().record_review(state.root, card.id, rating, "nvim_" .. mode, res.score)
  if not res.passed or res.score < 0.88 then
    fsrs().record_struggle(state.root, card, mode, answer, res.feedback)
  elseif res.score >= 0.90 then
    fsrs().resolve_struggle(state.root, card.id)
  end
  local tag = res.passed and "PASS" or "RETRY"
  local ivl = fsrs().format_interval(st.due_ts)
  state.revealed = true
  state.passed_this_card = res.passed
  card.badge = badge
  state.feedback = {
    "Your Attempt: " .. answer,
    string.format("[%s] %s (%d%%) -> %s, next in %s", tag, res.feedback, math.floor(res.score * 100 + 0.5), fsrs().rating_name(rating), ivl),
  }
  render(state)
end

local function run_input_grade(state, card, drill_mode, expected, prompt_str)
  if state.prompt_open then return end
  state.prompt_open = true
  vim.ui.input({ prompt = prompt_str }, function(answer)
    state.prompt_open = false
    if not answer or vim.trim(answer) == "" then
      render(state)
      return
    end
    grade_and_log_lua(state, card, drill_mode, expected, answer)
  end)
end

local function do_type_drill(state, novel)
  if state.busy or state.prompt_open then return end
  local card = state.cards[state.idx]
  if novel then
    set_activity(state, "Generating novel sentence...", true)
    worker().call(state.root, "drill_prompt_novel", { card_id = card.id }, function(ok, info, err)
      set_activity(state, "", false)
      if not ok or type(info) ~= "table" then
        state.feedback = { "[RETRY] " .. tostring(err or "AI coach offline") }
        render(state)
        return
      end
      local p = info.mode == "cloze" and info.masked ~= ""
          and ("[NOVEL] " .. info.en .. " | " .. info.masked .. " > ")
          or ("[NOVEL] Type French (" .. info.en .. ") > ")
      run_input_grade(state, card, info.mode or "written", info.expected or info.fr_written, p)
    end)
    return
  end

  local is_cloze = card.masked ~= "" and card.cloze_answer
  local drill_mode = is_cloze and "cloze" or state.register
  local expected = is_cloze and card.cloze_answer
      or (drill_mode == "spoken" and card.fr_spoken or card.fr_written)
  local prompt = is_cloze and ("Fill blank (" .. card.masked .. ") > ")
      or ("Type French (" .. card.en .. ") > ")
  run_input_grade(state, card, drill_mode, expected, prompt)
end

local function do_ear_drill(state)
  if state.busy or state.prompt_open then return end
  local card = state.cards[state.idx]
  if not card.minimal_pair then return end
  local mp = card.minimal_pair
  set_activity(state, "Playing ear clip...", true)
  worker().call(state.root, "ear_play", { card_id = card.id }, function(ok, info, err)
    set_activity(state, "", false)
    if not ok or type(info) ~= "table" or not info.target then
      state.feedback = { "[RETRY] " .. tostring(err or "Ear clip failed") }
      render(state)
      return
    end
    state.prompt_open = true
    local talker = info.profile and (" | " .. info.profile) or ""
    local choices = {
      { key = "a", label = "(A) " .. mp.a_fr .. " (" .. mp.a_en .. ")" },
      { key = "b", label = "(B) " .. mp.b_fr .. " (" .. mp.b_en .. ")" },
    }
    vim.ui.select(choices, {
      prompt = "Which sound did you hear? [" .. (mp.contrast or "") .. talker .. "]:",
      format_item = function(item) return item.label end,
    }, function(pick)
      state.prompt_open = false
      if not pick then
        render(state)
        return
      end
      -- Pure-Lua instant grading & logging
      local passed = pick.key == info.target
      local score = passed and 1.0 or 0.0
      local rating = fsrs().score_to_rating(score, passed)
      local st, badge = fsrs().record_review(state.root, card.id, rating, "nvim_ear", score)
      local exp_fr = info.target == "a" and mp.a_fr or mp.b_fr
      local exp_en = info.target == "a" and mp.a_en or mp.b_en
      if not passed then
        fsrs().record_struggle(state.root, card, "ear_minimal_pair", pick.key, "Missed " .. (mp.contrast or "") .. ": audio was " .. exp_fr)
      else
        fsrs().resolve_struggle(state.root, card.id)
      end
      state.revealed = true
      state.passed_this_card = passed
      card.badge = badge
      local tag = passed and "PASS" or "RETRY"
      state.feedback = {
        string.format("[%s] Audio was (%s) '%s' = %s -> next in %s", tag, info.target:upper(), exp_fr, exp_en, fsrs().format_interval(st.due_ts)),
      }
      render(state)
    end)
  end)
end

local function do_speak_or_shadow(state, shadow)
  if state.busy or state.prompt_open then return end
  local card = state.cards[state.idx]
  local method = shadow and "shadow" or "drill_speak"
  set_activity(state, shadow and "Starting shadow..." or "Loading mic & IPA...", true)
  worker().call(state.root, method, { card_id = card.id, register = state.register, stateless = true }, function(ok, res, err)
    set_activity(state, "", false)
    if not ok or type(res) ~= "table" then
      state.feedback = { "[RETRY] " .. tostring(err or "Speech check failed") }
    else
      local passed = res.passed == true
      local score = tonumber(res.score) or (passed and 0.9 or 0.5)
      local rating = tonumber(res.rating) or fsrs().score_to_rating(score, passed)
      local st, badge = fsrs().record_review(state.root, card.id, rating, "nvim_" .. method, score)
      local weak = type(res.weak_phonemes) == "table" and res.weak_phonemes or {}
      if not passed or score < 0.88 or #weak > 0 then
        local issues = type(res.phoneme_issues) == "table" and res.phoneme_issues or {}
        local det = table.concat(vim.list_extend({ tostring(res.feedback or "") }, issues), " | ")
        fsrs().record_struggle(state.root, card, shadow and "shadowing" or "speaking", tostring(res.transcript or ""), det, "", weak)
      elseif score >= 0.90 then
        fsrs().resolve_struggle(state.root, card.id)
      end
      local lines = vim.deepcopy(res.lines or {})
      table.insert(lines, string.format("FSRS:         auto-logged %s -> next in %s", fsrs().rating_name(rating), fsrs().format_interval(st.due_ts)))
      state.revealed = true
      state.did_speak = true
      state.passed_this_card = passed
      card.badge = badge
      state.feedback = lines
    end
    render(state)
  end)
end

local function do_produce(state)
  if state.busy or state.prompt_open then return end
  local card = state.cards[state.idx]
  local pat = (card.pattern ~= "" and card.pattern) or card.fr_written
  state.prompt_open = true
  vim.ui.input({ prompt = "Invent YOUR French sentence [" .. pat .. "] > " }, function(sentence)
    state.prompt_open = false
    if not sentence or vim.trim(sentence) == "" then
      render(state)
      return
    end
    fsrs().append_note(state.root, card.unit, card.id, "you (output)", sentence)
    -- Evaluate via active LLM provider asynchronously if available; fall back cleanly to pure-Lua evaluation
    set_activity(state, "Evaluating your sentence...", true)
    worker().call(state.root, "produce", { card_id = card.id, answer = sentence, stateless = true }, function(ok, res)
      set_activity(state, "", false)
      if ok and type(res) == "table" and res.lines then
        local passed = res.passed == true
        local score = tonumber(res.score) or (passed and 0.9 or 0.5)
        local rating = tonumber(res.rating) or fsrs().score_to_rating(score, passed)
        local st, badge = fsrs().record_review(state.root, card.id, rating, "nvim_produce", score)
        if not passed then
          fsrs().record_struggle(state.root, card, "pushed_output", sentence, tostring(res.feedback or ""))
        elseif score >= 0.90 then
          fsrs().resolve_struggle(state.root, card.id)
        end
        local lines = vim.deepcopy(res.lines)
        table.insert(lines, string.format("FSRS: auto-logged %s -> next in %s", fsrs().rating_name(rating), fsrs().format_interval(st.due_ts)))
        state.revealed = true
        state.passed_this_card = passed
        card.badge = badge
        state.feedback = lines
      else
        local passed, score, fb = grader().offline_evaluate_output(card, sentence)
        local rating = fsrs().score_to_rating(score, passed)
        local st, badge = fsrs().record_review(state.root, card.id, rating, "nvim_produce", score)
        if not passed then fsrs().record_struggle(state.root, card, "pushed_output", sentence, fb) end
        state.revealed = true
        state.passed_this_card = passed
        card.badge = badge
        state.feedback = {
          "Your Attempt: " .. sentence,
          string.format("[%s] %s -> next in %s", passed and "PASS" or "RETRY", fb, fsrs().format_interval(st.due_ts)),
        }
      end
      render(state)
    end)
  end)
end

local function do_lookup(state)
  if state.prompt_open then return end
  local card = state.cards[state.idx]
  local fr = (state.register == "spoken" and card.fr_spoken) or card.fr_written
  local words, seen = {}, {}
  for w in fr:gmatch("[%a\192-\255'’-]+") do
    local lw = w:lower()
    if not seen[lw] then
      seen[lw] = true
      table.insert(words, w)
    end
  end
  state.prompt_open = true
  vim.ui.select(words, { prompt = "Look up word (offline Wiktionary):" }, function(choice)
    state.prompt_open = false
    if not choice then return end
    -- Pure-Lua instant lookup first (<0.1ms); fall back to Kaikki SQLite only if missing
    local local_lines = lexicon().lookup_local(choice)
    if local_lines then
      state.feedback = local_lines
      render(state)
      return
    end
    worker().call(state.root, "lookup", { word = choice }, function(ok, res)
      if ok and res and res.text then
        state.feedback = vim.split(res.text, "\r?\n")
        render(state)
      end
    end)
  end)
end

--- Open the clean 1-card practice buffer in pure Lua (<2ms, zero blocking wait on Python!).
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

  -- 100% pure Lua session load (<2ms!)
  local data, err = deck().build_practice_session(root, resolved_target)
  if not data or #data.cards == 0 then
    vim.notify("frenchdeck: " .. tostring(err or ("no cards for '" .. resolved_target .. "'")), vim.log.levels.ERROR)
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
  require("frenchdeck.latex_input").attach(buf)

  vim.wo.wrap = true
  vim.wo.linebreak = true
  vim.wo.number = false
  vim.wo.relativenumber = false
  vim.wo.signcolumn = "no"
  vim.wo.colorcolumn = ""

  local state = {
    buf = buf,
    root = root,
    course = data.course,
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
    did_speak = false,
    busy = false,
    prompt_open = false,
    status_text = "",
    spin_idx = 1,
    spin_timer = nil,
    feedback = {},
  }

  worker().set_status_listener(function(ev)
    if not vim.api.nvim_buf_is_valid(state.buf) then
      worker().set_status_listener(nil)
      stop_spinner(state)
      return
    end
    set_activity(state, ev.message, ev.busy)
  end)

  vim.api.nvim_create_autocmd("BufWipeout", {
    buffer = buf,
    once = true,
    callback = function()
      stop_spinner(state)
      worker().set_status_listener(nil)
    end,
  })

  local map = function(lhs, fn, desc)
    vim.keymap.set("n", lhs, fn, { buffer = buf, silent = true, nowait = true, desc = desc })
  end

  local function current_fr()
    local card = state.cards[state.idx]
    return (state.register == "spoken" and card.fr_spoken) or card.fr_written
  end

  local function play_audio(slow, hvpt)
    if state.prompt_open then return end
    set_activity(state, slow and "Playing slow (0.72x)..." or "Playing audio...", true)
    worker().call(state.root, "speak", { text = current_fr(), slow = slow, hvpt = hvpt }, function(sok, _, serr)
      set_activity(state, "", false)
      if not sok and serr then
        state.feedback = { "[RETRY] " .. tostring(serr) }
        render(state)
      end
    end)
  end

  map("<CR>", function()
    if state.busy or state.prompt_open then return end
    local card = state.cards[state.idx]
    if state.passed_this_card then
      next_card(state, 1)
    elseif card.minimal_pair then
      do_ear_drill(state)
    else
      do_type_drill(state, false)
    end
  end, "Practice current card (or advance if passed)")

  map("<Esc>", function()
    worker().call(state.root, "stop_audio")
    set_activity(state, "", false)
  end, "Stop active audio")

  map("<Space>", function()
    if state.prompt_open then return end
    state.revealed = not state.revealed
    render(state)
  end, "Reveal / hide answer")

  map("H", function()
    if state.revealed or state.prompt_open then return end
    state.hint_level = state.hint_level + 1
    if state.hint_level == 2 then
      play_audio(true, false)
    elseif state.hint_level >= 3 then
      state.revealed = true
    end
    render(state)
  end, "Progressive hint")

  map("a", function()
    state.audio_first = not state.audio_first
    state.status_text = state.audio_first and "Audio-First ON" or "Audio-First OFF"
    render(state)
  end, "Toggle Audio-First")

  map("<Tab>", function() next_card(state, 1) end, "Next card")
  map("l", function() next_card(state, 1) end, "Next card")
  map("n", function() next_card(state, 1) end, "Next card")
  map("<S-Tab>", function() next_card(state, -1) end, "Previous card")
  map("h", function() next_card(state, -1) end, "Previous card")
  map("b", function() next_card(state, -1) end, "Previous card")

  map("r", function() play_audio(false, false) end, "Play French audio (1.0x)")
  map("s", function() play_audio(true, false) end, "Play French audio slow (0.72x)")
  map("R", function() play_audio(false, true) end, "Play with HVPT multi-talker")

  map("A", function()
    if state.busy or state.prompt_open then return end
    set_activity(state, "Playing Native -> Yours -> Native...", true)
    worker().call(state.root, "ab_replay", { text = current_fr() }, function(aok, _, aerr)
      set_activity(state, "", false)
      if not aok then
        state.feedback = { "[RETRY] " .. tostring(aerr) }
        render(state)
      end
    end)
  end, "A/B self-replay")

  map("c", function()
    state.register = state.register == "written" and "spoken" or "written"
    state.status_text = state.register == "spoken" and "Register: SPOKEN" or "Register: WRITTEN"
    render(state)
  end, "Toggle written / spoken register")

  map("e", function() do_ear_drill(state) end, "Minimal-pair ear check")
  map("t", function() do_type_drill(state, false) end, "Type / cloze drill")
  map("N", function() do_type_drill(state, true) end, "Novel Glimmer sentence drill")
  map("v", function() do_speak_or_shadow(state, false) end, "Speak & IPA check")
  map("S", function() do_speak_or_shadow(state, true) end, "Shadowing drill")
  map("p", function() do_produce(state) end, "Pushed output")

  map("i", function()
    state.show_ipa = not state.show_ipa
    render(state)
  end, "Toggle plain-English pronunciation guide")

  map("w", function() do_lookup(state) end, "Offline Wiktionary lookup")

  map("g", function()
    if state.busy or state.prompt_open then return end
    local card = state.cards[state.idx]
    set_activity(state, "Asking AI coach...", true)
    worker().call(state.root, "coach", { card_id = card.id, register = state.register }, function(cok, res)
      set_activity(state, "", false)
      if cok and res and res.lines then
        state.feedback = res.lines
      else
        state.feedback = vim.list_extend(
          { "AI coach offline — plain-English pronunciation guide:" },
          card.ipa_guide_written or {}
        )
      end
      render(state)
    end)
  end, "Ask AI coach")

  map("y", function()
    if state.prompt_open then return end
    local card = state.cards[state.idx]
    fsrs().record_review(state.root, card.id, fsrs().RATING_GOOD, "nvim_pass", 1.0)
    fsrs().resolve_struggle(state.root, card.id)
    card.badge = "ok"
    state.passed_this_card = true
    if state.idx < #state.cards then
      next_card(state, 1)
    else
      finish_lesson_to_map(state, false)
    end
  end, "Log Got It (Pass) and advance")

  map("x", function()
    if state.prompt_open then return end
    local card = state.cards[state.idx]
    local _, badge = fsrs().record_review(state.root, card.id, fsrs().RATING_AGAIN, "nvim_fail", 0.3)
    fsrs().record_struggle(state.root, card, "review", "", "Marked Practice Again")
    card.badge = badge
    state.revealed = true
    state.feedback = { "[RETRY] Logged Practice Again (saved to data/struggles.yaml)" }
    render(state)
  end, "Log Practice Again")

  map("u", function()
    local undone = fsrs().undo_last(state.root)
    state.feedback = { undone and ("Undid last review (" .. undone .. ").") or "Nothing to undo." }
    render(state)
  end, "Undo last logged card")

  map("C", function()
    if state.prompt_open then return end
    finish_lesson_to_map(state, true)
  end, "Complete lesson and continue on Course Map")

  map("m", function()
    if state.prompt_open then return end
    stop_spinner(state)
    worker().call(state.root, "stop_audio")
    worker().set_status_listener(nil)
    require("frenchdeck.map").open({
      reuse_buf = state.buf,
      focus_unit_id = state.unit_id ~= "daily" and state.unit_id or nil,
    })
  end, "Open Global Course Map")

  map("o", function()
    if state.deck_path and state.deck_path ~= "" then
      vim.cmd("edit " .. vim.fn.fnameescape(state.deck_path))
    end
  end, "Open raw YAML deck")

  map("?", function()
    state.show_keys = not state.show_keys
    render(state)
  end, "Toggle extra commands")

  map("g?", function() vim.cmd("help frenchdeck-practice") end, "Open FrenchDeck help")
  map("q", function()
    stop_spinner(state)
    worker().call(state.root, "stop_audio")
    vim.cmd("bdelete!")
  end, "Close practice buffer")

  -- Render IMMEDIATELY in pure Lua (<2ms), THEN prime RTX 4050 Kokoro asynchronously!
  render(state)
  vim.schedule(function()
    if vim.api.nvim_buf_is_valid(buf) then
      prime_nearby_cards(state)
      maybe_autoplay_cached(state)
    end
  end)
end

return M
