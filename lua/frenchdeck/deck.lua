-- Pure-Lua YAML deck & curriculum parser + variable-practice & interleaved session engine.
local M = {}

local function unquote(val)
  if not val then
    return nil
  end
  val = val:gsub("^%s+", ""):gsub("%s+$", "")
  if val == "" or val == "null" or val == "~" then
    return nil
  end
  if val:sub(1, 1) == '"' and val:sub(-1) == '"' then
    return val:sub(2, -2):gsub('\\"', '"'):gsub("\\\\", "\\")
  end
  if val:sub(1, 1) == "'" and val:sub(-1) == "'" then
    return val:sub(2, -2):gsub("''", "'")
  end
  return val
end

local function parse_inline_list(raw)
  local inner = raw:match("^%[(.*)%]$")
  if not inner then
    return {}
  end
  local out = {}
  for item in inner:gmatch("[^,]+") do
    local v = unquote(item)
    if v then
      table.insert(out, v)
    end
  end
  return out
end

--- Parse a read-only deck YAML file (`decks/<level>/*.yaml`) in pure Lua (<1ms).
---@param path string
---@param default_unit string|nil
---@param default_cefr string|nil
---@return table[]
function M.load_deck(path, default_unit, default_cefr)
  local ok, lines = pcall(vim.fn.readfile, path)
  if not ok or type(lines) ~= "table" then
    return {}
  end

  local cards = {}
  local cur = nil
  local section = nil -- "source" | "minimal_pair" | "variants" | nil
  local cur_var = nil

  for _, raw in ipairs(lines) do
    local line = raw:gsub("\r$", "")
    if not line:match("^%s*$") and not line:match("^%s*#") then
      -- New top-level card: `- id: ...`
      local cid = line:match("^%-%s+id:%s*(.+)$")
      if cid then
        cur = {
          id = unquote(cid),
          unit = default_unit or "",
          cefr = default_cefr or "A1",
          type = "phrase",
          variants = {},
          source = {},
        }
        table.insert(cards, cur)
        section = nil
        cur_var = nil
      elseif cur then
        local indent = #(line:match("^(%s*)") or "")
        if indent == 2 then
          local k, v = line:match("^  ([%w_]+):%s*(.*)$")
          if k then
            if k == "source" or k == "minimal_pair" or k == "variants" then
              section = k
              cur_var = nil
              if k == "minimal_pair" and not cur.minimal_pair then
                cur.minimal_pair = {}
              end
            else
              section = nil
              cur_var = nil
              cur[k] = unquote(v)
            end
          end
        elseif indent >= 4 and section == "source" then
          local k, v = line:match("^%s+([%w_]+):%s*(.*)$")
          if k then
            cur.source[k] = unquote(v)
          end
        elseif indent >= 4 and section == "minimal_pair" then
          local k, v = line:match("^%s+([%w_]+):%s*(.*)$")
          if k then
            cur.minimal_pair[k] = unquote(v)
          end
        elseif indent >= 4 and section == "variants" then
          local vk, vv = line:match("^%s+%-%s+([%w_]+):%s*(.*)$")
          if vk then
            cur_var = { [vk] = unquote(vv) }
            table.insert(cur.variants, cur_var)
          elseif cur_var then
            local k, v = line:match("^%s+([%w_]+):%s*(.*)$")
            if k then
              cur_var[k] = unquote(v)
            end
          end
        end
      end
    end
  end

  return cards
end

--- Parse `decks/curriculum.yaml` and load all units in pure Lua.
---@param root string
---@return table[] units
function M.load_curriculum(root)
  local manifest = root .. "/decks/curriculum.yaml"
  local ok, lines = pcall(vim.fn.readfile, manifest)
  if not ok or type(lines) ~= "table" then
    return {}
  end

  local units = {}
  local cur = nil
  for _, raw in ipairs(lines) do
    local line = raw:gsub("\r$", "")
    if not line:match("^%s*$") and not line:match("^%s*#") then
      local uid = line:match("^%s+%-%s+id:%s*(.+)$")
      if uid then
        cur = {
          id = unquote(uid),
          cefr = "A1",
          title = "",
          description = "",
          deck_file = "",
          prerequisites = {},
          cards = {},
        }
        table.insert(units, cur)
      elseif cur then
        local k, v = line:match("^%s+([%w_]+):%s*(.*)$")
        if k == "prerequisites" then
          cur.prerequisites = parse_inline_list(v)
        elseif k then
          cur[k] = unquote(v) or ""
        end
      end
    end
  end

  for _, u in ipairs(units) do
    u.deck_path = vim.fs.normalize(root .. "/decks/" .. u.deck_file)
    u.cards = M.load_deck(u.deck_path, u.id, u.cefr)
  end
  return units
end

--- Select the rotated everyday variant on repeat reviews to defeat rote quote memorization.
---@param card table
---@param reps integer
---@return table item, boolean is_variant
function M.select_practice_item(card, reps)
  local base = {
    en = card.en,
    fr_written = card.fr_written,
    fr_spoken = card.fr_spoken,
    ipa_written = card.ipa_written,
    ipa_spoken = card.ipa_spoken,
    cloze_answer = card.cloze_answer,
  }
  local vars = card.variants or {}
  if reps == 0 or #vars == 0 then
    return base, false
  end
  local pool = { base }
  for _, v in ipairs(vars) do
    table.insert(pool, v)
  end
  local chosen = pool[(reps % #pool) + 1]
  return chosen, (chosen.fr_written ~= card.fr_written)
end

--- Convert a card + FSRS state into the view object consumed by `practice.lua`.
function M.to_practice_card(card, st, badge)
  local ipa = require("frenchdeck.grader")
  local reps = st and st.reps or 0
  local item, is_variant = M.select_practice_item(card, reps)
  local cloze = item.cloze_answer
  local masked = ""
  if cloze and cloze ~= "" and item.fr_written and item.fr_written:find(cloze, 1, true) then
    masked = item.fr_written:gsub(vim.pesc(cloze), "_____", 1)
  end

  local src_parts = {}
  if card.source then
    if card.source.title then table.insert(src_parts, card.source.title) end
    if card.source.author then table.insert(src_parts, card.source.author) end
    if card.source.year then table.insert(src_parts, tostring(card.source.year)) end
  end

  return {
    id = card.id,
    unit = card.unit,
    cefr = card.cefr,
    type = card.type,
    en = item.en,
    fr_written = item.fr_written,
    fr_spoken = item.fr_spoken,
    ipa_written = item.ipa_written or "",
    ipa_spoken = item.ipa_spoken or "",
    cloze_answer = cloze,
    masked = masked,
    pattern = card.pattern or "",
    is_variant = is_variant,
    anchor_fr = card.fr_written,
    notes = card.notes or "",
    ipa_guide_written = ipa.explain_ipa(item.ipa_written or ""),
    ipa_guide_spoken = ipa.explain_ipa(item.ipa_spoken or item.ipa_written or ""),
    source_kind = (card.source and card.source.kind) or "conversation",
    source_label = table.concat(src_parts, " — "),
    minimal_pair = card.minimal_pair,
    badge = badge or "new",
  }
end

--- Build a pure-Lua practice session for "daily", "a1".."c2", or a specific unit_id (<2ms!).
---@param root string
---@param target string|nil
---@return table|nil session, string|nil err
function M.build_practice_session(root, target)
  local fsrs = require("frenchdeck.fsrs")
  local units = M.load_curriculum(root)
  if #units == 0 then
    return nil, "No decks found under " .. root .. "/decks/curriculum.yaml"
  end

  local units_by_id, cards_by_id = {}, {}
  for _, u in ipairs(units) do
    units_by_id[u.id] = u
    for _, c in ipairs(u.cards) do
      cards_by_id[c.id] = c
    end
  end

  local progress = fsrs.load_progress(root)
  local struggles = fsrs.load_struggles(root)
  local tgt = vim.trim(target or "daily")
  local low = tgt:lower()

  local chosen_cards = {}
  local unit_id, cefr, title, deck_path = "", "MIX", "", ""

  if low == "daily" then
    -- Interleaved daily session: active struggles + due FSRS reviews + minimal pairs + round-robin new cards
    local seen = {}
    local max_cards, new_limit = 16, 6
    local function add(c)
      if not c or seen[c.id] or #chosen_cards >= max_cards then
        return false
      end
      seen[c.id] = true
      table.insert(chosen_cards, c)
      return true
    end

    for _, it in ipairs(struggles.items or {}) do
      if it.status == "active" and #chosen_cards < 4 then
        add(cards_by_id[it.card_id])
      end
    end

    local now = os.time()
    for _, u in ipairs(units) do
      if fsrs.is_unit_unlocked(u, units_by_id, progress) then
        for _, c in ipairs(u.cards) do
          local st = progress.cards[c.id]
          if st and (st.due_ts or 0) <= now and #chosen_cards < max_cards - new_limit then
            add(c)
          end
        end
      end
    end

    -- Include up to 2 minimal pairs
    local mp_added = 0
    for _, u in ipairs(units) do
      if fsrs.is_unit_unlocked(u, units_by_id, progress) then
        for _, c in ipairs(u.cards) do
          if c.minimal_pair and mp_added < 2 and add(c) then
            mp_added = mp_added + 1
          end
        end
      end
    end

    -- Round-robin new cards across unlocked units (interleaving!)
    local buckets = {}
    for _, u in ipairs(units) do
      if fsrs.is_unit_unlocked(u, units_by_id, progress) then
        local b = {}
        for _, c in ipairs(u.cards) do
          if not seen[c.id] and not progress.cards[c.id] then
            table.insert(b, c)
          end
        end
        if #b > 0 then
          table.insert(buckets, b)
        end
      end
    end
    local new_added = 0
    while new_added < new_limit and #chosen_cards < max_cards and #buckets > 0 do
      local next_b = {}
      for _, b in ipairs(buckets) do
        if new_added < new_limit and #chosen_cards < max_cards then
          local c = table.remove(b, 1)
          if add(c) then
            new_added = new_added + 1
          end
        end
        if #b > 0 then
          table.insert(next_b, b)
        end
      end
      buckets = next_b
    end

    -- Deterministic daily shuffle + de-cluster adjacent same-unit cards
    math.randomseed(tonumber(os.date("%Y%m%d")) or os.time())
    for i = #chosen_cards, 2, -1 do
      local j = math.random(i)
      chosen_cards[i], chosen_cards[j] = chosen_cards[j], chosen_cards[i]
    end
    for i = 2, #chosen_cards do
      if chosen_cards[i].unit == chosen_cards[i - 1].unit then
        for j = i + 1, #chosen_cards do
          if chosen_cards[j].unit ~= chosen_cards[i - 1].unit then
            chosen_cards[i], chosen_cards[j] = chosen_cards[j], chosen_cards[i]
            break
          end
        end
      end
    end

    unit_id, cefr, title = "daily", "DAILY", "Interleaved Daily Session"
    deck_path = root .. "/decks/curriculum.yaml"
  elseif units_by_id[tgt] then
    local u = units_by_id[tgt]
    chosen_cards = u.cards
    unit_id, cefr, title, deck_path = u.id, u.cefr, u.title, u.deck_path
  elseif low:match("^[abc][12]$") then
    local band = low:upper()
    local chosen_u = nil
    for _, u in ipairs(units) do
      if u.cefr:upper() == band then
        if not chosen_u then
          chosen_u = u
        end
        if fsrs.due_count(u, progress) > 0 then
          chosen_u = u
          break
        end
      end
    end
    if not chosen_u then
      return nil, "No units found for CEFR level " .. band
    end
    chosen_cards = chosen_u.cards
    unit_id, cefr, title, deck_path = chosen_u.id, chosen_u.cefr, chosen_u.title, chosen_u.deck_path
  else
    return nil, "Unknown target '" .. tgt .. "'. Use 'daily', a1..c2, or a unit id."
  end

  local view_cards = {}
  for _, c in ipairs(chosen_cards) do
    local st = progress.cards[c.id]
    table.insert(view_cards, M.to_practice_card(c, st, fsrs.badge_for(st)))
  end

  return {
    unit_id = unit_id,
    cefr = cefr,
    title = title,
    deck_path = deck_path,
    cards = view_cards,
  }, nil
end

return M
