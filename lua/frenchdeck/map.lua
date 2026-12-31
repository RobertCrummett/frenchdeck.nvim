-- Global Course Map & Navigation Hub (:FrenchMap / :CourseMap).
-- Displays overall course mastery, streak/XP, CEFR progression tree, and launches the next lesson
-- with a single <Enter> press. Lesson completion transitions directly here with cursor on next unit.
local M = {}

local function fd() return require("frenchdeck") end
local function course() return require("frenchdeck.course") end
local function deck() return require("frenchdeck.deck") end
local function fsrs() return require("frenchdeck.fsrs") end

local CEFR_TITLES = {
  A1 = "A1 · Foundations & Ear Training",
  A2 = "A2 · Past Tenses & Everyday Flow",
  B1 = "B1 · Hypotheses, Nuance & Classic Voices",
  B2 = "B2 · Subjunctive, Argot & Public Argument",
  C1 = "C1 · Literary Prose & Rhetoric",
  C2 = "C2 · Eloquence & Native Mastery",
}

local function progress_bar(pct, width)
  width = width or 20
  local filled = math.min(width, math.max(0, math.floor((pct / 100.0) * width + 0.5)))
  return "[" .. string.rep("█", filled) .. string.rep("░", width - filled) .. "]"
end

local function pad_right(s, width)
  local len = vim.fn.strdisplaywidth(s)
  if len >= width then
    return s
  end
  return s .. string.rep(" ", width - len)
end

--- Compute the recommended next unlocked, incomplete unit ID in curriculum order.
---@param units table[]
---@param units_by_id table<string, table>
---@param progress table
---@param after_unit_id string|nil
---@return string|nil next_unit_id
function M.find_next_unit_id(units, units_by_id, progress, after_unit_id)
  local start_idx = 1
  if after_unit_id then
    for i, u in ipairs(units) do
      if u.id == after_unit_id then
        start_idx = i + 1
        break
      end
    end
  end

  -- First pass: first unlocked incomplete unit after `after_unit_id`
  for i = start_idx, #units do
    local u = units[i]
    if fsrs().is_unit_unlocked(u, units_by_id, progress) then
      local _, _, pct = fsrs().unit_mastery(u, progress)
      if pct < 100.0 then
        return u.id
      end
    end
  end

  -- Second pass: any unlocked incomplete unit from the start
  for _, u in ipairs(units) do
    if fsrs().is_unit_unlocked(u, units_by_id, progress) then
      local _, _, pct = fsrs().unit_mastery(u, progress)
      if pct < 100.0 then
        return u.id
      end
    end
  end

  return units[1] and units[1].id or nil
end

local function render(state)
  if not vim.api.nvim_buf_is_valid(state.buf) then
    return
  end

  local spec = course().active(state.root)
  local units = deck().load_curriculum(state.root, spec)
  local progress = fsrs().load_progress(state.root)
  local struggles = fsrs().load_struggles(state.root)

  local units_by_id = {}
  local total_cards, practiced_cards, completed_units, total_due = 0, 0, 0, 0
  for _, u in ipairs(units) do
    units_by_id[u.id] = u
  end

  for _, u in ipairs(units) do
    local prac, tot, pct = fsrs().unit_mastery(u, progress)
    total_cards = total_cards + tot
    practiced_cards = practiced_cards + prac
    if pct >= 100.0 then
      completed_units = completed_units + 1
    end
    if fsrs().is_unit_unlocked(u, units_by_id, progress) then
      for _, c in ipairs(u.cards or {}) do
        local st = progress.cards[c.id]
        if st and (st.due_ts or 0) <= os.time() then
          total_due = total_due + 1
        end
      end
    end
  end

  local active_struggles = 0
  for _, it in ipairs(struggles.items or {}) do
    if it.status == "active" then active_struggles = active_struggles + 1 end
  end

  local overall_pct = total_cards > 0 and (100.0 * practiced_cards / total_cards) or 0.0
  local summary_line = fsrs().stats_lines(state.root)[1] or ""
  local next_uid = M.find_next_unit_id(units, units_by_id, progress, state.completed_unit_id)

  local lines = {}
  local row_actions = {} -- line_nr (1-indexed) -> { kind = "daily"|"unit", unit = u, unlocked = bool, prereq_title = str }
  local actionable_rows = {}
  local target_cursor_row = nil
  local rule = "  " .. string.rep("─", 74)

  table.insert(lines, "")
  table.insert(lines, string.format("  [COURSE] %s (%s)", spec.name, spec.locale))
  table.insert(lines, "  " .. summary_line)
  table.insert(lines, string.format(
    "  Overall: %s %4.0f%%   (%d/%d lessons · %d/%d cards · %d struggles)",
    progress_bar(overall_pct, 20),
    overall_pct,
    completed_units,
    #units,
    practiced_cards,
    total_cards,
    active_struggles
  ))
  table.insert(lines, rule)

  if state.banner and state.banner ~= "" then
    table.insert(lines, "")
    table.insert(lines, "  " .. state.banner)
  end

  table.insert(lines, "")
  local daily_detail = (total_due > 0 or active_struggles > 0)
      and string.format("(%d due · %d struggles + interleaved new)", total_due, active_struggles)
      or "(interleaved review + new cards across unlocked lessons)"
  table.insert(lines, "  ★ [Daily] Interleaved Daily Session   " .. daily_detail)
  local daily_row = #lines
  row_actions[daily_row] = { kind = "daily" }
  table.insert(actionable_rows, daily_row)

  local cur_cefr = nil
  for _, u in ipairs(units) do
    if u.cefr ~= cur_cefr then
      cur_cefr = u.cefr
      table.insert(lines, "")
      local sec_title = CEFR_TITLES[cur_cefr] or cur_cefr
      local pad_dashes = math.max(4, 70 - vim.fn.strdisplaywidth(sec_title))
      table.insert(lines, string.format("  ── %s %s", sec_title, string.rep("─", pad_dashes)))
    end

    local unlocked = fsrs().is_unit_unlocked(u, units_by_id, progress)
    local prac, tot, pct = fsrs().unit_mastery(u, progress)
    local due = fsrs().due_count(u, progress)
    local is_next = (u.id == next_uid)

    local pointer = is_next and "▶" or " "
    local icon, badge, meta
    if not unlocked then
      icon = "·"
      badge = "[LOCK]"
      local missing = {}
      for _, pid in ipairs(u.prerequisites or {}) do
        local pu = units_by_id[pid]
        if pu then
          local _, _, ppct = fsrs().unit_mastery(pu, progress)
          if ppct < 60.0 then
            table.insert(missing, pu.title)
          end
        end
      end
      local need = missing[1] or (u.prerequisites and u.prerequisites[1]) or "prior unit"
      if #need > 28 then need = need:sub(1, 25) .. "..." end
      meta = "(needs 60% in: " .. need .. ")"
    elseif pct >= 100.0 then
      icon = "✓"
      badge = "[100%]"
      meta = due > 0 and string.format("(%d/%d cards · %d due)", prac, tot, due) or string.format("(%d/%d cards · done)", prac, tot)
    elseif prac > 0 then
      icon = "◐"
      badge = string.format("[%3.0f%%]", pct)
      meta = string.format("(%d/%d cards · in progress)", prac, tot)
    else
      icon = "○"
      badge = "[  0%]"
      meta = is_next and string.format("(next up · %d cards)", tot) or string.format("(ready · %d cards)", tot)
    end

    local title_col = pad_right(u.title, 44)
    if vim.fn.strdisplaywidth(u.title) > 44 then
      title_col = u.title:sub(1, 41) .. "... "
    end

    table.insert(lines, string.format("  %s %s %s  %s %s", pointer, icon, badge, title_col, meta))
    local r = #lines
    row_actions[r] = {
      kind = "unit",
      unit = u,
      unlocked = unlocked,
    }
    table.insert(actionable_rows, r)

    if state.focus_unit_id and u.id == state.focus_unit_id then
      target_cursor_row = r
    elseif not target_cursor_row and is_next then
      target_cursor_row = r
    end
  end

  if state.feedback and #state.feedback > 0 then
    table.insert(lines, "")
    for _, fl in ipairs(state.feedback) do
      table.insert(lines, "  " .. fl)
    end
  end

  table.insert(lines, "")
  table.insert(lines, rule)
  table.insert(lines, "  [Enter] Start Lesson   [d] Daily Mix   [s] Story   [C] Complete Unit   [?] More   [q] Quit")
  if state.show_keys then
    table.insert(lines, "  [Tab/S-Tab] Next/Prev Lesson   [P] Switch Course/Dialect   [h] Struggles   [o] Raw YAML")
  end
  table.insert(lines, "")

  state.row_actions = row_actions
  state.actionable_rows = actionable_rows
  state.units = units
  state.units_by_id = units_by_id

  vim.bo[state.buf].modifiable = true
  vim.api.nvim_buf_set_lines(state.buf, 0, -1, false, lines)
  vim.bo[state.buf].modifiable = false

  if state.need_initial_cursor then
    state.need_initial_cursor = false
    local dest = target_cursor_row or daily_row
    if dest and vim.api.nvim_win_get_buf(0) == state.buf then
      pcall(vim.api.nvim_win_set_cursor, 0, { dest, 2 })
    end
  end
end

local function nearest_unit_action(state)
  local row = vim.api.nvim_win_get_cursor(0)[1]
  return state.row_actions and state.row_actions[row] or nil
end

local function jump_actionable(state, delta)
  local rows = state.actionable_rows or {}
  if #rows == 0 then return end
  local cur = vim.api.nvim_win_get_cursor(0)[1]
  if delta > 0 then
    for _, r in ipairs(rows) do
      if r > cur then
        vim.api.nvim_win_set_cursor(0, { r, 2 })
        return
      end
    end
    vim.api.nvim_win_set_cursor(0, { rows[1], 2 })
  else
    for i = #rows, 1, -1 do
      if rows[i] < cur then
        vim.api.nvim_win_set_cursor(0, { rows[i], 2 })
        return
      end
    end
    vim.api.nvim_win_set_cursor(0, { rows[#rows], 2 })
  end
end

--- Open the Global Course Map & Navigation Dashboard.
---@param opts table|nil  { banner?: string, focus_unit_id?: string, completed_unit_id?: string, reuse_buf?: integer }
function M.open(opts)
  opts = opts or {}
  local root = fd().find_repo_root(0)
  if not root then
    vim.notify("frenchdeck: open Neovim inside your language course repo first", vim.log.levels.WARN)
    return
  end

  local buf = (opts.reuse_buf and vim.api.nvim_buf_is_valid(opts.reuse_buf))
      and opts.reuse_buf
      or vim.api.nvim_create_buf(false, true)
  vim.api.nvim_set_current_buf(buf)
  vim.bo[buf].buftype = "nofile"
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].swapfile = false
  vim.bo[buf].filetype = "frenchcard"
  local spec = course().active(root)
  pcall(vim.api.nvim_buf_set_name, buf, "CourseMap://" .. spec.id)

  vim.wo.wrap = false
  vim.wo.number = false
  vim.wo.relativenumber = false
  vim.wo.signcolumn = "no"
  vim.wo.colorcolumn = ""
  vim.wo.cursorline = true

  local state = {
    buf = buf,
    root = root,
    banner = opts.banner or "",
    focus_unit_id = opts.focus_unit_id,
    completed_unit_id = opts.completed_unit_id,
    need_initial_cursor = true,
    show_keys = false,
    feedback = {},
    row_actions = {},
    actionable_rows = {},
  }

  local map = function(lhs, fn, desc)
    vim.keymap.set("n", lhs, fn, { buffer = buf, silent = true, nowait = true, desc = desc })
  end

  map("<Tab>", function() jump_actionable(state, 1) end, "Next lesson")
  map("]]", function() jump_actionable(state, 1) end, "Next lesson")
  map("<S-Tab>", function() jump_actionable(state, -1) end, "Previous lesson")
  map("[[", function() jump_actionable(state, -1) end, "Previous lesson")

  map("<CR>", function()
    local act = nearest_unit_action(state)
    if not act then
      jump_actionable(state, 1)
      return
    end
    if act.kind == "daily" then
      require("frenchdeck.practice").open("daily")
      return
    end
    if act.kind == "unit" and act.unit then
      if not act.unlocked then
        state.feedback = {
          "[RETRY] '" .. act.unit.title .. "' is locked — reach 60% in its prerequisite first (or press [C] on the prerequisite to test out).",
        }
        render(state)
        return
      end
      require("frenchdeck.practice").open(act.unit.id)
    end
  end, "Start selected lesson")

  map("d", function()
    require("frenchdeck.practice").open("daily")
  end, "Start Interleaved Daily Session")

  map("s", function()
    local act = nearest_unit_action(state)
    local lvl = (act and act.unit and act.unit.cefr) or "A1"
    if lvl == "C2" then lvl = "C1" end
    require("frenchdeck.story").open(lvl, false)
  end, "Open graded Micro-Story for this CEFR level")

  map("C", function()
    local act = nearest_unit_action(state)
    if not act or act.kind ~= "unit" or not act.unit then return end
    fsrs().complete_unit(state.root, act.unit)
    local progress = fsrs().load_progress(state.root)
    local nxt = M.find_next_unit_id(state.units or {}, state.units_by_id or {}, progress, act.unit.id)
    state.banner = string.format("[PASS] Completed [%s] %s — next lesson ready below!", act.unit.cefr, act.unit.title)
    state.completed_unit_id = act.unit.id
    state.focus_unit_id = nxt
    state.need_initial_cursor = true
    state.feedback = {}
    render(state)
  end, "Mark unit complete (test-out) and move to next")

  map("P", function()
    course().pick_course(state.root, function()
      state.banner = ""
      state.focus_unit_id = nil
      state.need_initial_cursor = true
      render(state)
    end)
  end, "Switch language / dialect course")

  map("o", function()
    local act = nearest_unit_action(state)
    if act and act.unit and act.unit.deck_path then
      vim.cmd("edit " .. vim.fn.fnameescape(act.unit.deck_path))
    end
  end, "Open raw YAML deck")

  map("h", function() fd().open_struggles() end, "Open editable struggle history")
  map("?", function()
    state.show_keys = not state.show_keys
    render(state)
  end, "Toggle extra commands")
  map("g?", function() vim.cmd("help frenchdeck-map") end, "Open Course Map help")
  map("q", function() vim.cmd("bdelete!") end, "Close Course Map")

  render(state)
end

return M
