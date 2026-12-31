-- Pure-Lua FSRS-4.5 scheduler, portable progress.json store, and editable struggles.yaml manager.
local M = {}

local W = {
  0.4, 0.6, 2.4, 5.8,
  4.93, 0.94, 0.86, 0.01,
  1.49, 0.14, 0.94, 2.18,
  0.05, 0.34, 1.26, 0.29,
  2.61,
}
local DECAY = -0.5
local FACTOR = 19.0 / 81.0
local RETENTION = 0.9
local RATING_NAMES = { "Again", "Hard", "Good", "Easy" }

M.RATING_AGAIN = 1
M.RATING_HARD = 2
M.RATING_GOOD = 3
M.RATING_EASY = 4

local function clamp_d(d)
  return math.min(10.0, math.max(1.0, d))
end

local function init_d(rating)
  return clamp_d(W[5] - math.exp(W[6] * (rating - 1)) + 1.0)
end

local function next_interval(stability)
  local ivl = (stability / FACTOR) * (RETENTION ^ (1.0 / DECAY) - 1.0)
  return math.min(3650, math.max(1, math.floor(ivl + 0.5)))
end

function M.score_to_rating(score, passed)
  if not passed or score < 0.72 then return M.RATING_AGAIN end
  if score >= 0.98 then return M.RATING_EASY end
  if score >= 0.88 then return M.RATING_GOOD end
  return M.RATING_HARD
end

function M.rating_name(rating)
  return RATING_NAMES[rating] or "Good"
end

function M.format_interval(due_ts, now)
  now = now or os.time()
  local secs = math.max(0, (due_ts or now) - now)
  if secs < 3600 then
    return tostring(math.max(1, math.floor(secs / 60 + 0.5))) .. "m"
  end
  return tostring(math.max(1, math.floor(secs / 86400 + 0.5))) .. "d"
end

--- Compute next FSRS-4.5 card state in pure Lua.
function M.schedule(prev, rating, now)
  now = now or os.time()
  if not prev or (prev.reps or 0) == 0 or not prev.last_ts then
    local s = math.max(0.1, W[rating])
    local d = init_d(rating)
    local due, state
    if rating == 1 then
      due, state = now + 60, "learning"
    elseif rating == 2 then
      due, state = now + 600, "learning"
    else
      due, state = now + next_interval(s) * 86400, "review"
    end
    return {
      stability = s,
      difficulty = d,
      reps = 1,
      lapses = rating == 1 and 1 or 0,
      state = state,
      due_ts = due,
      last_ts = now,
    }
  end

  local elapsed = math.max(0.0, (now - prev.last_ts) / 86400.0)
  local r = (1.0 + FACTOR * (elapsed / math.max(0.1, prev.stability))) ^ DECAY
  local d_next = clamp_d(W[8] * init_d(3) + (1.0 - W[8]) * (prev.difficulty - W[7] * (rating - 3)))

  if rating == 1 then
    local s_next = math.max(
      0.1,
      W[12] * (d_next ^ -W[13]) * (((prev.stability + 1.0) ^ W[14]) - 1.0) * math.exp(W[15] * (1.0 - r))
    )
    return {
      stability = s_next,
      difficulty = d_next,
      reps = prev.reps + 1,
      lapses = (prev.lapses or 0) + 1,
      state = "relearning",
      due_ts = now + 300,
      last_ts = now,
    }
  end

  local hard_pen = rating == 2 and W[16] or 1.0
  local easy_bon = rating == 4 and W[17] or 1.0
  local s_next = prev.stability * (
    math.exp(W[9]) * (11.0 - d_next) * (prev.stability ^ -W[10])
      * (math.exp(W[11] * (1.0 - r)) - 1.0) * hard_pen * easy_bon
    + 1.0
  )
  return {
    stability = s_next,
    difficulty = d_next,
    reps = prev.reps + 1,
    lapses = prev.lapses or 0,
    state = "review",
    due_ts = now + next_interval(s_next) * 86400,
    last_ts = now,
  }
end

--- Resolve active course `data_dir` (defaults to `<root>/data` for primary course & unit tests).
local function data_dir_for(root)
  local ok, cmod = pcall(require, "frenchdeck.course")
  if ok and cmod then
    local spec = cmod.active(root)
    if spec and spec.data_dir then
      return spec.data_dir
    end
  end
  return root .. "/data"
end

local function progress_path(root)
  return data_dir_for(root) .. "/progress.json"
end

function M.load_progress(root)
  local p = progress_path(root)
  if not vim.uv.fs_stat(p) then
    return { cards = {}, daily = {}, testouts = {}, history = {}, weak_phonemes = {} }
  end
  local ok, raw = pcall(vim.fn.readfile, p)
  if not ok then
    return { cards = {}, daily = {}, testouts = {}, history = {}, weak_phonemes = {} }
  end
  local jok, data = pcall(vim.json.decode, table.concat(raw, "\n"))
  if not jok or type(data) ~= "table" then
    return { cards = {}, daily = {}, testouts = {}, history = {}, weak_phonemes = {} }
  end
  data.cards = data.cards or {}
  data.daily = data.daily or {}
  data.testouts = data.testouts or {}
  data.history = data.history or {}
  data.weak_phonemes = data.weak_phonemes or {}
  return data
end

function M.save_progress(root, data)
  vim.fn.mkdir(data_dir_for(root), "p")
  local encoded = vim.json.encode(data)
  vim.fn.writefile({ encoded }, progress_path(root))
end

function M.badge_for(st, now)
  if not st or (st.reps or 0) == 0 then
    return "new"
  end
  now = now or os.time()
  if (st.due_ts or 0) <= now then
    return "due"
  end
  return "ok " .. M.format_interval(st.due_ts, now)
end

function M.record_review(root, card_id, rating, mode, score)
  local data = M.load_progress(root)
  local now = os.time()
  local day = os.date("%Y-%m-%d", now)
  local prev = data.cards[card_id]
  local nxt = M.schedule(prev, rating, now)
  local xp = ({ 2, 5, 10, 12 })[rating] or 5

  -- Push undo snapshot (capped at last 50 reviews)
  table.insert(data.history, {
    card_id = card_id,
    day = day,
    xp = xp,
    prev = prev,
  })
  if #data.history > 50 then
    table.remove(data.history, 1)
  end

  data.cards[card_id] = nxt
  local dstat = data.daily[day] or { xp = 0, reviews = 0 }
  dstat.xp = (dstat.xp or 0) + xp
  dstat.reviews = (dstat.reviews or 0) + 1
  data.daily[day] = dstat

  M.save_progress(root, data)
  return nxt, M.badge_for(nxt, now)
end

function M.undo_last(root)
  local data = M.load_progress(root)
  local last = table.remove(data.history)
  if not last then
    return nil
  end
  data.cards[last.card_id] = last.prev
  local dstat = data.daily[last.day]
  if dstat then
    dstat.xp = math.max(0, (dstat.xp or 0) - (last.xp or 0))
    dstat.reviews = math.max(0, (dstat.reviews or 0) - 1)
  end
  M.save_progress(root, data)
  return last.card_id
end

function M.complete_unit(root, unit)
  local data = M.load_progress(root)
  local now = os.time()
  data.testouts[unit.id] = os.date("%Y-%m-%d", now)
  for _, c in ipairs(unit.cards or {}) do
    if not data.cards[c.id] then
      data.cards[c.id] = M.schedule(nil, M.RATING_EASY, now)
    end
  end
  M.save_progress(root, data)
end

function M.unit_mastery(unit, progress)
  local total = #(unit.cards or {})
  if total == 0 then return 0, 0, 100.0 end
  if progress.testouts[unit.id] then return total, total, 100.0 end
  local practiced = 0
  for _, c in ipairs(unit.cards) do
    local st = progress.cards[c.id]
    if st and (st.reps or 0) >= 1 and st.state ~= "relearning" then
      practiced = practiced + 1
    end
  end
  return practiced, total, math.floor((1000 * practiced / total) + 0.5) / 10
end

function M.due_count(unit, progress)
  local now = os.time()
  local due = 0
  for _, c in ipairs(unit.cards or {}) do
    local st = progress.cards[c.id]
    if not st or (st.due_ts or 0) <= now then
      due = due + 1
    end
  end
  return due
end

function M.is_unit_unlocked(unit, units_by_id, progress)
  if not unit.prerequisites or #unit.prerequisites == 0 or progress.testouts[unit.id] then
    return true
  end
  for _, pre_id in ipairs(unit.prerequisites) do
    local pre = units_by_id[pre_id]
    if pre then
      local _, _, pct = M.unit_mastery(pre, progress)
      if pct < 60.0 then
        return false
      end
    end
  end
  return true
end

function M.stats_lines(root)
  local data = M.load_progress(root)
  local learned = 0
  for _ in pairs(data.cards) do learned = learned + 1 end
  local total_xp = 0
  local days = {}
  for d, s in pairs(data.daily) do
    total_xp = total_xp + (s.xp or 0)
    if (s.reviews or 0) > 0 then
      table.insert(days, d)
    end
  end
  table.sort(days, function(a, b) return a > b end)

  local today = os.date("%Y-%m-%d")
  local tstat = data.daily[today] or { xp = 0, reviews = 0 }
  local streak = 0
  local check_ts = os.time()
  if #days > 0 and days[1] == os.date("%Y-%m-%d", check_ts - 86400) then
    check_ts = check_ts - 86400
  end
  local day_set = {}
  for _, d in ipairs(days) do day_set[d] = true end
  while day_set[os.date("%Y-%m-%d", check_ts)] do
    streak = streak + 1
    check_ts = check_ts - 86400
  end

  local lines = {
    string.format(
      "Streak: %dd | Today: %d XP (%d reviews) | Total XP: %d | Learned cards: %d",
      streak, tstat.xp or 0, tstat.reviews or 0, total_xp, learned
    ),
  }
  local struggles = M.load_struggles(root)
  local active_n = 0
  for _, it in ipairs(struggles.items or {}) do
    if it.status == "active" then active_n = active_n + 1 end
  end
  table.insert(lines, string.format("Active struggles in data/struggles.yaml: %d", active_n))
  return lines
end

--- Portable, human-editable YAML struggle history (`data/struggles.yaml`) in pure Lua.
local function struggles_path(root)
  return data_dir_for(root) .. "/struggles.yaml"
end

local function yaml_esc(s)
  return '"' .. tostring(s or ""):gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("\n", " ") .. '"'
end

function M.load_struggles(root)
  local p = struggles_path(root)
  if not vim.uv.fs_stat(p) then
    return { phonemes = {}, items = {} }
  end
  local ok, lines = pcall(vim.fn.readfile, p)
  if not ok then
    return { phonemes = {}, items = {} }
  end
  local out = { phonemes = {}, items = {} }
  local sec, cur, list_key = nil, nil, nil
  for _, raw in ipairs(lines) do
    local line = raw:gsub("\r$", "")
    if line:match("^phonemes:") then
      sec, cur, list_key = "phonemes", nil, nil
    elseif line:match("^items:") then
      sec, cur, list_key = "items", nil, nil
    elseif sec and line:match("^  %-%s+[%w_]+:") then
      local k, v = line:match("^  %-%s+([%w_]+):%s*(.*)$")
      v = v:gsub('^"(.*)"$', "%1"):gsub("^'(.*)'$", "%1")
      cur = { [k] = tonumber(v) or v }
      list_key = nil
      table.insert(out[sec], cur)
    elseif cur and list_key and line:match("^      %-%s+") then
      local item_val = line:match("^      %-%s+(.*)$") or ""
      item_val = item_val:gsub('^"(.*)"$', "%1"):gsub("^'(.*)'$", "%1")
      table.insert(cur[list_key], item_val)
    elseif cur and line:match("^    [%w_]+:") then
      local k, v = line:match("^    ([%w_]+):%s*(.*)$")
      if v == "" then
        cur[k] = {}
        list_key = k
      elseif v:match("^%[.*%]$") then
        local arr = {}
        for tok in v:sub(2, -2):gmatch("[^,]+") do
          local clean = vim.trim(tok):gsub('^"(.*)"$', "%1"):gsub("^'(.*)'$", "%1")
          if clean ~= "" then table.insert(arr, clean) end
        end
        cur[k] = arr
        list_key = nil
      else
        v = v:gsub('^"(.*)"$', "%1"):gsub("^'(.*)'$", "%1")
        cur[k] = (k == "misses") and (tonumber(v) or 1) or v
        list_key = nil
      end
    end
  end
  return out
end

function M.save_struggles(root, data)
  vim.fn.mkdir(data_dir_for(root), "p")
  local lines = {
    "# Editable French Struggle History (portable plain-text; edit freely in Neovim or copy to another machine)",
    "# Automated drills append/update entries here while preserving any `note:` you write.",
    "# Set `status: resolved` or delete entries whenever you feel solid on them.",
    "phonemes:",
  }
  for _, ph in ipairs(data.phonemes or {}) do
    table.insert(lines, "  - phoneme: " .. yaml_esc(ph.phoneme))
    table.insert(lines, "    tip: " .. yaml_esc(ph.tip or ""))
    table.insert(lines, "    misses: " .. tostring(ph.misses or 1))
    table.insert(lines, "    status: " .. tostring(ph.status or "active"))
    table.insert(lines, "    last_seen: " .. yaml_esc(ph.last_seen or os.date("%Y-%m-%d")))
    if type(ph.examples) == "table" and #ph.examples > 0 then
      table.insert(lines, "    examples:")
      for _, ex in ipairs(ph.examples) do
        table.insert(lines, "      - " .. yaml_esc(ex))
      end
    end
    table.insert(lines, "    note: " .. yaml_esc(ph.note or ""))
  end
  table.insert(lines, "items:")
  for _, it in ipairs(data.items or {}) do
    table.insert(lines, "  - card_id: " .. yaml_esc(it.card_id))
    table.insert(lines, "    unit: " .. yaml_esc(it.unit or ""))
    table.insert(lines, "    cefr: " .. yaml_esc(it.cefr or "A1"))
    table.insert(lines, "    fr: " .. yaml_esc(it.fr or ""))
    table.insert(lines, "    en: " .. yaml_esc(it.en or ""))
    table.insert(lines, "    kind: " .. yaml_esc(it.kind or "review"))
    table.insert(lines, "    misses: " .. tostring(it.misses or 1))
    table.insert(lines, "    status: " .. tostring(it.status or "active"))
    table.insert(lines, "    last_seen: " .. yaml_esc(it.last_seen or os.date("%Y-%m-%d")))
    table.insert(lines, "    last_attempt: " .. yaml_esc(it.last_attempt or ""))
    table.insert(lines, "    details: " .. yaml_esc(it.details or ""))
    table.insert(lines, "    note: " .. yaml_esc(it.note or ""))
  end
  vim.fn.writefile(lines, struggles_path(root))
  return struggles_path(root)
end

function M.record_struggle(root, card, kind, attempt, details, note, weak_phonemes)
  local data = M.load_struggles(root)
  local today = os.date("%Y-%m-%d")
  local found = nil
  for _, it in ipairs(data.items) do
    if it.card_id == card.id then
      found = it
      break
    end
  end
  if not found then
    table.insert(data.items, 1, {
      card_id = card.id,
      unit = card.unit or "",
      cefr = card.cefr or "A1",
      fr = card.fr_written or "",
      en = card.en or "",
      kind = kind or "review",
      misses = 1,
      status = "active",
      last_seen = today,
      last_attempt = attempt or "",
      details = details or "",
      note = note or "",
    })
  else
    found.misses = (tonumber(found.misses) or 0) + 1
    found.status = "active"
    found.kind = kind or found.kind
    found.last_seen = today
    if attempt and attempt ~= "" then found.last_attempt = attempt end
    if details and details ~= "" then found.details = details end
    if note and note ~= "" then
      found.note = (found.note and found.note ~= "") and (found.note .. "; " .. note) or note
    end
  end

  if type(weak_phonemes) == "table" and #weak_phonemes > 0 then
    local prog = M.load_progress(root)
    local prog_changed = false
    for _, raw_ph in ipairs(weak_phonemes) do
      local ph = vim.trim(tostring(raw_ph or ""))
      if ph ~= "" then
        prog.weak_phonemes[ph] = (tonumber(prog.weak_phonemes[ph]) or 0) + 1
        prog_changed = true
        local p_entry = nil
        for _, x in ipairs(data.phonemes) do
          if x.phoneme == ph then p_entry = x; break end
        end
        if not p_entry then
          table.insert(data.phonemes, {
            phoneme = ph,
            tip = "",
            misses = 1,
            status = "active",
            last_seen = today,
            examples = { card.id },
            note = "",
          })
        else
          p_entry.misses = (tonumber(p_entry.misses) or 0) + 1
          p_entry.status = "active"
          p_entry.last_seen = today
          p_entry.examples = type(p_entry.examples) == "table" and p_entry.examples or {}
          local has_ex = false
          for _, ex in ipairs(p_entry.examples) do
            if ex == card.id then has_ex = true; break end
          end
          if not has_ex then
            table.insert(p_entry.examples, card.id)
            while #p_entry.examples > 6 do table.remove(p_entry.examples, 1) end
          end
        end
      end
    end
    if prog_changed then M.save_progress(root, prog) end
  end

  M.save_struggles(root, data)
end

function M.resolve_struggle(root, card_id)
  if not vim.uv.fs_stat(struggles_path(root)) then return false end
  local data = M.load_struggles(root)
  local changed = false
  for _, it in ipairs(data.items) do
    if it.card_id == card_id and it.status == "active" then
      it.status = "resolved"
      it.last_seen = os.date("%Y-%m-%d")
      changed = true
      break
    end
  end
  if changed then M.save_struggles(root, data) end
  return changed
end

function M.append_note(root, unit_id, card_id, author, body)
  local notes_dir = data_dir_for(root) .. "/notes"
  vim.fn.mkdir(notes_dir, "p")
  local p = notes_dir .. "/" .. (unit_id:gsub("[^%w%._%-]+", "_")) .. ".md"
  local lines = vim.uv.fs_stat(p) and vim.fn.readfile(p) or { "# Notes: " .. unit_id, "" }
  local entry = string.format("- **%s** (%s): %s", author, os.date("%Y-%m-%d %H:%M"), body)
  local marker = "## [" .. card_id .. "]"
  local insert_idx = nil
  for i, l in ipairs(lines) do
    if l == marker then
      insert_idx = i + 1
      while insert_idx <= #lines and not lines[insert_idx]:match("^## %[") do
        insert_idx = insert_idx + 1
      end
      break
    end
  end
  if insert_idx then
    table.insert(lines, insert_idx, entry)
  else
    table.insert(lines, marker)
    table.insert(lines, entry)
  end
  vim.fn.writefile(lines, p)
end

return M
