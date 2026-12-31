-- frenchdeck.nvim: pure-Lua Neovim French study plugin tailored to local RTX 4050 + Muse Glimmer 30B.
local M = {}

local NS = vim.api.nvim_create_namespace("frenchdeck_badges")

M.config = {
  -- Tailored defaults for your local architecture (auto-detects C:/Users/rncru/french/.venv)
  python = nil,
  repo_root = nil,
  readonly = true,
  auto_study_mode = true,
  show_badges = true,
  audio_first = true,
  latex_accents = true,
}

function M.setup(opts)
  M.config = vim.tbl_deep_extend("force", M.config, opts or {})
end

--- Locate the french repo root containing `decks/` and `learn/` (normalized forward slashes).
---@param bufnr integer|nil
---@return string|nil
function M.find_repo_root(bufnr)
  if M.config.repo_root and vim.uv.fs_stat(M.config.repo_root) then
    return vim.fs.normalize(M.config.repo_root)
  end
  bufnr = bufnr or 0
  local file = vim.api.nvim_buf_get_name(bufnr)
  local start = (file ~= "" and not file:match("^[A-Za-z]+://") and vim.fs.dirname(file)) or vim.fn.getcwd()
  local found = vim.fs.find("decks", { path = start, upward = true, type = "directory" })[1]
  if found then
    return vim.fs.normalize(vim.fs.dirname(found))
  end
  local cwd_found = vim.fs.find("decks", { path = vim.fn.getcwd(), upward = true, type = "directory" })[1]
  if cwd_found then
    return vim.fs.normalize(vim.fs.dirname(cwd_found))
  end
  return nil
end

--- Resolve the local Python interpreter used ONLY for external ML/audio/LLM models.
---@param root string|nil
---@return string
function M.find_python(root)
  if M.config.python then
    return M.config.python
  end
  if root then
    local win_py = root .. "/.venv/Scripts/python.exe"
    if vim.uv.fs_stat(win_py) then
      return win_py
    end
    local unix_py = root .. "/.venv/bin/python"
    if vim.uv.fs_stat(unix_py) then
      return unix_py
    end
  end
  return vim.fn.has("win32") == 1 and "python" or "python3"
end

--- Extract top-level YAML fields for the card under the cursor (used on raw YAML buffers).
function M.current_card()
  local total = vim.api.nvim_buf_line_count(0)
  local cur = vim.api.nvim_win_get_cursor(0)[1]
  local start_line = cur
  while start_line > 1 do
    local line = vim.api.nvim_buf_get_lines(0, start_line - 1, start_line, false)[1]
    if line:match("^%-%s+id:") then break end
    start_line = start_line - 1
  end
  local end_line = cur
  while end_line < total do
    local nxt = vim.api.nvim_buf_get_lines(0, end_line, end_line + 1, false)[1]
    if nxt:match("^%-%s+id:") then break end
    end_line = end_line + 1
  end
  local lines = vim.api.nvim_buf_get_lines(0, start_line - 1, end_line, false)
  local fields = {}
  for _, line in ipairs(lines) do
    local k, v = line:match("^%-?%s?%s?([%w_]+):%s*(.+)$")
    if k and v and fields[k] == nil then
      v = v:gsub('^"(.*)"$', "%1"):gsub("^'(.*)'$", "%1"):gsub("%s+$", "")
      if v ~= "null" and v ~= "" then
        fields[k] = v
      end
    end
  end
  return start_line, end_line, fields
end

function M.jump_card(direction)
  local found = vim.fn.search("^- id:", direction == 1 and "W" or "bW")
  if found > 0 then
    vim.cmd("normal! zz")
  else
    vim.notify("frenchdeck: already at the " .. (direction == 1 and "last" or "first") .. " card", vim.log.levels.INFO)
  end
end

local function show_scratch(title, lines)
  if not lines or #lines == 0 then lines = { "(no output)" } end
  local height = math.min(math.max(#lines + 1, 5), 14)
  vim.cmd("botright " .. height .. "new")
  local buf = vim.api.nvim_get_current_buf()
  vim.bo[buf].buftype = "nofile"
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].swapfile = false
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  pcall(vim.api.nvim_buf_set_name, buf, title)
  vim.keymap.set("n", "q", "<Cmd>close<CR>", { buffer = buf, silent = true })
  vim.keymap.set("n", "<Esc>", "<Cmd>close<CR>", { buffer = buf, silent = true })
end

--- Pure-Lua instant inline badges on raw YAML decks (<0.5ms!).
function M.refresh_badges(bufnr)
  if not M.config.show_badges then return end
  if not bufnr or bufnr == 0 then bufnr = vim.api.nvim_get_current_buf() end
  if not vim.api.nvim_buf_is_valid(bufnr) then return end
  local root = M.find_repo_root(bufnr)
  if not root then return end

  local fsrs = require("frenchdeck.fsrs")
  local progress = fsrs.load_progress(root)
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  vim.api.nvim_buf_clear_namespace(bufnr, NS, 0, -1)
  for idx, line in ipairs(lines) do
    local cid = line:match("^%-%s+id:%s*([^%s#]+)")
    if cid then
      local badge = fsrs.badge_for(progress.cards[cid])
      vim.api.nvim_buf_set_extmark(bufnr, NS, idx - 1, 0, {
        virt_text = { { "  [" .. badge .. "]", "Comment" } },
        virt_text_pos = "eol",
      })
    end
  end
end

function M.practice(target)
  require("frenchdeck.practice").open(target)
end

function M.map()
  require("frenchdeck.map").open()
end

function M.switch_course(course_id)
  local root = M.find_repo_root(0)
  if not root then
    vim.notify("frenchdeck: open Neovim inside your language course repo first", vim.log.levels.WARN)
    return
  end
  local course = require("frenchdeck.course")
  if course_id and course_id ~= "" then
    local spec = course.set_active(root, course_id)
    if spec then
      vim.notify("Switched course to: " .. spec.name .. " (" .. spec.locale .. ")", vim.log.levels.INFO)
      require("frenchdeck.map").open()
    else
      vim.notify("Course '" .. course_id .. "' not found", vim.log.levels.WARN)
    end
  else
    course.pick_course(root, function()
      require("frenchdeck.map").open()
    end)
  end
end

function M.open_daily()
  require("frenchdeck.practice").open("daily")
end

function M.story(target, fresh)
  require("frenchdeck.story").open(target, fresh)
end

--- Pure-Lua unit picker (<2ms!).
function M.pick_unit(raw_yaml)
  local root = M.find_repo_root(0)
  if not root then
    vim.notify("frenchdeck: open Neovim inside your french repo first", vim.log.levels.WARN)
    return
  end
  local deck = require("frenchdeck.deck")
  local fsrs = require("frenchdeck.fsrs")
  local units = deck.load_curriculum(root)
  local by_id = {}
  for _, u in ipairs(units) do by_id[u.id] = u end
  local progress = fsrs.load_progress(root)

  vim.ui.select(units, {
    prompt = raw_yaml and "Open Raw French YAML Deck:" or "Start French Lesson (1-card practice view):",
    format_item = function(u)
      local unlocked = fsrs.is_unit_unlocked(u, by_id, progress)
      local _, total, pct = fsrs.unit_mastery(u, progress)
      local due = fsrs.due_count(u, progress)
      local state = unlocked and string.format("%3.0f%%", pct) or "LOCK"
      return string.format("[%s] %s  %s (%d/%d due)", u.cefr, state, u.title, due, total)
    end,
  }, function(choice)
    if not choice then return end
    if raw_yaml and choice.deck_path then
      vim.cmd("edit " .. vim.fn.fnameescape(choice.deck_path))
    elseif choice.id then
      require("frenchdeck.practice").open(choice.id)
    end
  end)
end

--- Pure-Lua stats display (<0.5ms!).
function M.show_stats()
  local root = M.find_repo_root(0)
  if not root then return end
  show_scratch("French Progress Stats", require("frenchdeck.fsrs").stats_lines(root))
end

function M.toggle_accents(bufnr)
  local active = require("frenchdeck.latex_input").toggle(bufnr or 0)
  vim.notify("frenchdeck: LaTeX French accents " .. (active and "ON (\\cc -> ç, \\'e -> é, \\oe -> œ)" or "OFF"), vim.log.levels.INFO)
end

--- Pure-Lua editable struggle history opener.
function M.open_struggles()
  local root = M.find_repo_root(0)
  if not root then return end
  local fsrs = require("frenchdeck.fsrs")
  local path = root .. "/data/struggles.yaml"
  if not vim.uv.fs_stat(path) then
    fsrs.save_struggles(root, { phonemes = {}, items = {} })
  end
  vim.cmd("botright 14split " .. vim.fn.fnameescape(path))
  require("frenchdeck.latex_input").attach(0)
end

function M.log_struggle_note()
  local root = M.find_repo_root(0)
  if not root then return end
  local _, _, fields = M.current_card()
  if not fields.id then
    vim.notify("frenchdeck: move cursor inside a card first", vim.log.levels.WARN)
    return
  end
  vim.ui.input({ prompt = "Struggle note for " .. fields.id .. " > " }, function(note)
    if not note then return end
    require("frenchdeck.fsrs").record_struggle(root, fields, "manual", "", "", note)
    vim.notify("Saved struggle note for " .. fields.id .. " in data/struggles.yaml", vim.log.levels.INFO)
  end)
end

function M.open_notes()
  local root = M.find_repo_root(0)
  if not root then return end
  local _, _, fields = M.current_card()
  local unit_id = fields.unit or vim.fn.expand("%:t:r")
  vim.fn.mkdir(root .. "/data/notes", "p")
  vim.cmd("botright 10split " .. vim.fn.fnameescape(root .. "/data/notes/" .. unit_id .. ".md"))
  require("frenchdeck.latex_input").attach(0)
end

--- Pure-Lua IPA explainer (<0.1ms!).
function M.explain_ipa()
  local line = vim.api.nvim_get_current_line()
  local key, val = line:match("^%s*([%w_]+):%s*(.+)$")
  local ipa = nil
  if key == "ipa_written" or key == "ipa_spoken" then
    ipa = val:gsub('^"(.*)"$', "%1"):gsub("^'(.*)'$", "%1"):gsub("%s+$", "")
  end
  if not ipa or ipa == "" or ipa == "null" then
    local _, _, fields = M.current_card()
    ipa = fields.ipa_written or fields.ipa_spoken
  end
  if not ipa or ipa == "" then
    vim.notify("frenchdeck: no IPA field found on this card", vim.log.levels.INFO)
    return
  end
  local lines = require("frenchdeck.grader").explain_ipa(ipa)
  table.insert(lines, 1, "Plain-English Pronunciation Guide for /" .. ipa .. "/:")
  show_scratch("IPA Guide", lines)
end

--- Pure-Lua Wiktionary lookup first, async Kaikki SQLite fallback if missing.
function M.lookup(word)
  word = (word and word ~= "" and word) or vim.fn.expand("<cword>")
  if not word or word == "" then return end
  local local_lines = require("frenchdeck.lexicon").lookup_local(word)
  if local_lines then
    show_scratch("Wiktionary: " .. word, local_lines)
    return
  end
  local root = M.find_repo_root(0)
  if not root then return end
  require("frenchdeck.worker").call(root, "lookup", { word = word }, function(ok, res)
    if ok and res and res.text then
      show_scratch("Wiktionary: " .. word, vim.split(res.text, "\r?\n"))
    end
  end)
end

--- External model bridge calls (RTX 4050 Kokoro TTS / Whisper+IPA / Muse Glimmer 30B).
function M.speak(slow)
  local root = M.find_repo_root(0)
  if not root then return end
  local line = vim.api.nvim_get_current_line()
  local key, val = line:match("^%s*([%w_]+):%s*(.+)$")
  local text = nil
  if key == "fr_written" or key == "fr_spoken" then
    val = val:gsub('^"(.*)"$', "%1"):gsub("^'(.*)'$", "%1"):gsub("%s+$", "")
    if val ~= "null" and val ~= "" then text = val end
  end
  if not text then
    local _, _, fields = M.current_card()
    text = fields.fr_spoken or fields.fr_written
  end
  if not text then return end
  require("frenchdeck.worker").call(root, "speak", { text = text, slow = slow == true })
end

function M.coach(question)
  local root = M.find_repo_root(0)
  if not root then return end
  local _, _, fields = M.current_card()
  if not fields.id then return end
  vim.notify("Asking AI coach...", vim.log.levels.INFO)
  require("frenchdeck.worker").call(root, "coach", { card_id = fields.id, question = question or "" }, function(ok, res, err)
    show_scratch("Coach: " .. fields.id, (ok and res and res.lines) or { tostring(err or "AI coach offline") })
  end)
end

function M.build_audio_pack()
  local root = M.find_repo_root(0)
  if not root then return end
  vim.notify("Building hands-free Audio Walk WAV...", vim.log.levels.INFO)
  require("frenchdeck.worker").call(root, "audio_pack", { max_cards = 12 }, function(ok, res, err)
    vim.notify((ok and res and res.message) or tostring(err or "Audio pack failed"), ok and vim.log.levels.INFO or vim.log.levels.WARN)
  end)
end

function M.log_card(passed)
  local root = M.find_repo_root(0)
  if not root then return end
  local _, _, fields = M.current_card()
  if not fields.id then return end
  local fsrs = require("frenchdeck.fsrs")
  local st = fsrs.record_review(root, fields.id, passed and fsrs.RATING_GOOD or fsrs.RATING_AGAIN, passed and "nvim_pass" or "nvim_fail", passed and 1.0 or 0.3)
  if passed then
    fsrs.resolve_struggle(root, fields.id)
    vim.notify("Logged PASS (" .. fields.id .. ") -> next in " .. fsrs.format_interval(st.due_ts), vim.log.levels.INFO)
    M.jump_card(1)
  else
    fsrs.record_struggle(root, fields, "review", "", "Marked Practice Again")
    vim.notify("Logged AGAIN (" .. fields.id .. ") -> saved to data/struggles.yaml", vim.log.levels.INFO)
  end
  M.refresh_badges(0)
end

function M.undo_last()
  local root = M.find_repo_root(0)
  if not root then return end
  local undone = require("frenchdeck.fsrs").undo_last(root)
  vim.notify(undone and ("Undid last review (" .. undone .. ").") or "Nothing to undo.", vim.log.levels.INFO)
  M.refresh_badges(0)
end

function M.complete_deck()
  local root = M.find_repo_root(0)
  if not root then return end
  local _, _, fields = M.current_card()
  if not fields.unit then return end
  local units = require("frenchdeck.deck").load_curriculum(root)
  for _, u in ipairs(units) do
    if u.id == fields.unit then
      require("frenchdeck.fsrs").complete_unit(root, u)
      vim.notify("Completed [" .. u.cefr .. "] " .. u.title .. "!", vim.log.levels.INFO)
      M.refresh_badges(0)
      return
    end
  end
end

function M.drill_type() M.practice() end
function M.drill_speak() M.practice() end
function M.drill_ear() M.practice() end
function M.drill_shadow() M.practice() end
function M.drill_produce() M.practice() end

--- Toggle lightweight study keymaps on raw YAML deck buffers.
function M.toggle_study_mode(bufnr, enable, silent)
  if not bufnr or bufnr == 0 then bufnr = vim.api.nvim_get_current_buf() end
  local active = vim.b[bufnr].frenchdeck_study == true
  local target = enable == nil and (not active) or enable
  if active == target then return end
  vim.b[bufnr].frenchdeck_study = target

  local opts = function(desc) return { buffer = bufnr, silent = true, desc = desc } end
  if target then
    vim.keymap.set("n", "<Tab>", function() M.jump_card(1) end, opts("FrenchDeck: next card"))
    vim.keymap.set("n", "<S-Tab>", function() M.jump_card(-1) end, opts("FrenchDeck: previous card"))
    vim.keymap.set("n", "]]", function() M.jump_card(1) end, opts("FrenchDeck: next card"))
    vim.keymap.set("n", "[[", function() M.jump_card(-1) end, opts("FrenchDeck: previous card"))
    vim.keymap.set("n", "<leader>fl", function() M.practice() end, opts("FrenchDeck: open 1-card practice view"))
    vim.keymap.set("n", "<leader>fr", function() M.speak(false) end, opts("FrenchDeck: speak French (1.0x)"))
    vim.keymap.set("n", "<leader>fs", function() M.speak(true) end, opts("FrenchDeck: speak French slow (0.72x)"))
    vim.keymap.set("n", "<leader>fi", function() M.explain_ipa() end, opts("FrenchDeck: plain-English IPA guide"))
    vim.keymap.set("n", "<leader>fw", function() M.lookup() end, opts("FrenchDeck: offline Wiktionary lookup"))
    vim.keymap.set("n", "<leader>fg", function() M.coach() end, opts("FrenchDeck: ask Glimmer coach"))
    vim.keymap.set("n", "<leader>fn", function() M.open_notes() end, opts("FrenchDeck: open sidecar notes"))
    vim.keymap.set("n", "<leader>fh", function() M.open_struggles() end, opts("FrenchDeck: open struggle history"))
    vim.keymap.set("n", "<leader>fy", function() M.log_card(true) end, opts("FrenchDeck: log Pass"))
    vim.keymap.set("n", "<leader>fx", function() M.log_card(false) end, opts("FrenchDeck: log Again"))
    vim.keymap.set("n", "<leader>fc", function() M.complete_deck() end, opts("FrenchDeck: complete deck"))
    vim.keymap.set("n", "<leader>fu", function() M.undo_last() end, opts("FrenchDeck: undo review"))
    require("frenchdeck.latex_input").attach(bufnr)
    M.refresh_badges(bufnr)
    if not silent then vim.notify("frenchdeck: study mode ON", vim.log.levels.INFO) end
  else
    for _, lhs in ipairs({
      "<Tab>", "<S-Tab>", "]]", "[[", "<leader>fl", "<leader>fr", "<leader>fs",
      "<leader>fi", "<leader>fw", "<leader>fg", "<leader>fn", "<leader>fh",
      "<leader>fy", "<leader>fx", "<leader>fc", "<leader>fu",
    }) do
      pcall(vim.keymap.del, "n", lhs, { buffer = bufnr })
    end
    require("frenchdeck.latex_input").detach(bufnr)
    vim.api.nvim_buf_clear_namespace(bufnr, NS, 0, -1)
    if not silent then vim.notify("frenchdeck: study mode OFF", vim.log.levels.INFO) end
  end
end

return M
