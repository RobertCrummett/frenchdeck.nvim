-- frenchdeck.nvim: lightweight, Neovim-native French study controls, auto-graded drills, and progress logging.
local M = {}

local NS = vim.api.nvim_create_namespace("frenchdeck_badges")

M.config = {
  -- Optional explicit path to the python executable running `python -m learn`.
  python = nil,
  -- Optional explicit path to the repo containing the `learn` package.
  repo_root = nil,
  -- Open decks read-only by default to prevent accidental edits while studying.
  readonly = true,
  -- Enable study mode (Tab/S-Tab + study keymaps) automatically on frenchdeck buffers.
  auto_study_mode = true,
  -- Show subtle inline progress badges ([new] / [due] / [ok 4d]) on each `- id:` line.
  show_badges = true,
  -- Auto-play cached French audio when landing on a card in :FrenchPractice (zero GPU wake).
  audio_first = true,
}

function M.setup(opts)
  M.config = vim.tbl_deep_extend("force", M.config, opts or {})
end

--- Walk upward from the current buffer (or cwd) to locate the folder containing `learn/`.
---@param bufnr integer|nil
---@return string|nil
function M.find_repo_root(bufnr)
  if M.config.repo_root and vim.uv.fs_stat(M.config.repo_root) then
    return vim.fs.normalize(M.config.repo_root)
  end
  bufnr = bufnr or 0
  local file = vim.api.nvim_buf_get_name(bufnr)
  local start = (file ~= "" and not file:match("^[A-Za-z]+://") and vim.fs.dirname(file)) or vim.fn.getcwd()
  local found = vim.fs.find("learn", { path = start, upward = true, type = "directory" })[1]
  if found then
    return vim.fs.normalize(vim.fs.dirname(found))
  end
  local cwd_found = vim.fs.find("learn", { path = vim.fn.getcwd(), upward = true, type = "directory" })[1]
  if cwd_found then
    return vim.fs.normalize(vim.fs.dirname(cwd_found))
  end
  return nil
end

--- Resolve the Python interpreter for `python -m learn`.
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

--- Run `python -m learn <args...>` synchronously and return stdout, stderr, code.
---@param root string
---@param args string[]
---@return string stdout, string stderr, integer code
local function run_learn(root, args)
  local cmd = { M.find_python(root), "-m", "learn" }
  vim.list_extend(cmd, args)
  local res = vim.system(cmd, { cwd = root, text = true }):wait()
  return (res.stdout or ""):gsub("%s+$", ""), (res.stderr or ""):gsub("%s+$", ""), res.code or 0
end

--- Extract the YAML block lines belonging to the card under the cursor.
---@return integer start_line, integer end_line, table<string, string> fields
function M.current_card()
  local total = vim.api.nvim_buf_line_count(0)
  local cur = vim.api.nvim_win_get_cursor(0)[1]

  local start_line = cur
  while start_line > 1 do
    local line = vim.api.nvim_buf_get_lines(0, start_line - 1, start_line, false)[1]
    if line:match("^%-%s+id:") then
      break
    end
    start_line = start_line - 1
  end

  local end_line = cur
  while end_line < total do
    local next_line = vim.api.nvim_buf_get_lines(0, end_line, end_line + 1, false)[1]
    if next_line:match("^%-%s+id:") then
      break
    end
    end_line = end_line + 1
  end

  local lines = vim.api.nvim_buf_get_lines(0, start_line - 1, end_line, false)
  local fields = {}
  for _, line in ipairs(lines) do
    -- Only capture top-level card fields (0-2 spaces indent), avoiding nested variants/source overrides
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

--- Jump to the next or previous card (`- id:`) cleanly and center it.
---@param direction 1|-1
function M.jump_card(direction)
  local flags = direction == 1 and "W" or "bW"
  local found = vim.fn.search("^- id:", flags)
  if found > 0 then
    vim.cmd("normal! zz")
  else
    local edge = direction == 1 and "last" or "first"
    vim.notify("frenchdeck: already at the " .. edge .. " card", vim.log.levels.INFO)
  end
end

--- Show lines in a clean, dismissible bottom preview split (`q` or `<Esc>` to close).
---@param title string
---@param lines string[]
local function show_scratch(title, lines)
  if not lines or #lines == 0 or (#lines == 1 and lines[1] == "") then
    lines = { "(no output)" }
  end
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
  vim.keymap.set("n", "q", "<Cmd>close<CR>", { buffer = buf, silent = true, desc = "Close frenchdeck popup" })
  vim.keymap.set("n", "<Esc>", "<Cmd>close<CR>", { buffer = buf, silent = true, desc = "Close frenchdeck popup" })
end

--- Refresh subtle inline progress badges (`[new]`, `[due]`, `[ok 4d]`) on `- id:` lines.
---@param bufnr integer|nil
function M.refresh_badges(bufnr)
  if not M.config.show_badges then
    return
  end
  if not bufnr or bufnr == 0 then
    bufnr = vim.api.nvim_get_current_buf()
  end
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return
  end
  local root = M.find_repo_root(bufnr)
  if not root then
    return
  end

  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local unit_ids = {}
  local id_lines = {}
  for idx, line in ipairs(lines) do
    local cid = line:match("^%-%s+id:%s*([^%s#]+)")
    if cid then
      id_lines[cid] = idx - 1
    else
      local u = line:match("^%s*unit:%s*([^%s#]+)")
      if u then
        unit_ids[u] = true
      end
    end
  end
  local uniq_units = vim.tbl_keys(unit_ids)
  if #uniq_units == 0 then
    return
  end

  vim.api.nvim_buf_clear_namespace(bufnr, NS, 0, -1)
  for _, unit_id in ipairs(uniq_units) do
    local cmd = { M.find_python(root), "-m", "learn", "--card-status", unit_id }
    vim.system(cmd, { cwd = root, text = true }, function(res)
      vim.schedule(function()
        if (res.code or 1) ~= 0 or not res.stdout or res.stdout == "" then
          return
        end
        if not vim.api.nvim_buf_is_valid(bufnr) then
          return
        end
        local ok, data = pcall(vim.json.decode, res.stdout)
        if not ok or type(data) ~= "table" or type(data.cards) ~= "table" then
          return
        end
        for cid, lnum in pairs(id_lines) do
          local info = data.cards[cid]
          if info and info.badge then
            vim.api.nvim_buf_set_extmark(bufnr, NS, lnum, 0, {
              virt_text = { { "  [" .. info.badge .. "]", "Comment" } },
              virt_text_pos = "eol",
            })
          end
        end
      end)
    end)
  end
end

--- Speak French text: prefers current line if fr_written/fr_spoken, else current card.
---@param slow boolean
function M.speak(slow)
  local root = M.find_repo_root(0)
  if not root then
    vim.notify("frenchdeck: could not find repo root with `learn/` package", vim.log.levels.WARN)
    return
  end

  local line = vim.api.nvim_get_current_line()
  local key, val = line:match("^%s*([%w_]+):%s*(.+)$")
  local text = nil
  if key == "fr_written" or key == "fr_spoken" then
    val = val:gsub('^"(.*)"$', "%1"):gsub("^'(.*)'$", "%1"):gsub("%s+$", "")
    if val ~= "null" and val ~= "" then
      text = val
    end
  end
  if not text then
    local _, _, fields = M.current_card()
    text = fields.fr_spoken or fields.fr_written
  end
  if not text then
    vim.notify("frenchdeck: no French phrase found on this card", vim.log.levels.WARN)
    return
  end

  local cmd = { M.find_python(root), "-m", "learn", "--speak", text }
  if slow then
    table.insert(cmd, "--slow")
  end
  vim.fn.jobstart(cmd, {
    cwd = root,
    on_stderr = function(_, data)
      local msg = table.concat(data or {}, "\n"):gsub("^%s+", ""):gsub("%s+$", "")
      if msg ~= "" then
        vim.schedule(function()
          vim.notify("frenchdeck audio: " .. msg, vim.log.levels.WARN)
        end)
      end
    end,
  })
  vim.notify((slow and "Speaking (0.72x): " or "Speaking (1.0x): ") .. text, vim.log.levels.INFO)
end

--- Auto-graded Duolingo-style typing/cloze drill with automatic variant rotation (or Glimmer novel).
---@param mode "cloze"|"written"|"spoken"|nil
---@param novel boolean|nil
function M.drill_type(mode, novel)
  local root = M.find_repo_root(0)
  if not root then
    vim.notify("frenchdeck: could not find repo root", vim.log.levels.WARN)
    return
  end
  local _, _, fields = M.current_card()
  if not fields.id then
    vim.notify("frenchdeck: move cursor inside a card first", vim.log.levels.WARN)
    return
  end

  local p_args = { "--drill-prompt", fields.id }
  if novel then
    table.insert(p_args, "--novel")
    vim.notify("Generating fresh sentence for pattern...", vim.log.levels.INFO)
  end
  local pout, perr, pcode = run_learn(root, p_args)
  if pcode ~= 0 then
    vim.notify("frenchdeck: " .. (perr ~= "" and perr or pout), vim.log.levels.ERROR)
    return
  end
  local ok, info = pcall(vim.json.decode, pout)
  if not ok or type(info) ~= "table" then
    vim.notify("frenchdeck: could not parse drill prompt", vim.log.levels.ERROR)
    return
  end

  local drill_mode = mode or info.mode or "written"
  local tag = info.source == "glimmer_novel" and "[NOVEL] " or (info.source == "variant" and "[VARIANT] " or "")
  local expected = info.expected
  local prompt
  if drill_mode == "cloze" and info.masked and info.masked ~= "" then
    prompt = tag .. "Cloze (" .. (info.en or "") .. ") | " .. info.masked .. " > "
  else
    expected = (drill_mode == "spoken" and info.fr_spoken) or info.fr_written or info.expected
    prompt = tag .. "Type French (" .. (info.en or fields.id) .. ") > "
  end

  vim.ui.input({ prompt = prompt }, function(answer)
    if not answer or answer:gsub("%s+", "") == "" then
      return
    end
    local out, err, code = run_learn(root, {
      "--drill-type",
      fields.id,
      "--drill-mode",
      drill_mode,
      "--expected",
      expected or "",
      "--answer",
      answer,
    })
    if code ~= 0 then
      vim.notify("frenchdeck: " .. (err ~= "" and err or out), vim.log.levels.ERROR)
      return
    end
    local passed = out:match("^%[PASS%]") ~= nil
    vim.notify(out, passed and vim.log.levels.INFO or vim.log.levels.WARN)
    M.refresh_badges(0)
    if passed then
      M.jump_card(1)
    end
  end)
end

--- Launch distraction-free 1-card-at-a-time Duolingo-style practice buffer.
---@param target string|nil  "daily" | "a1".."c2" | "<unit_id>"
function M.practice(target)
  require("frenchdeck.practice").open(target)
end

--- Open today's interleaved daily session directly in the clean 1-card practice view.
function M.open_daily()
  require("frenchdeck.practice").open("daily")
end

--- Open a distraction-free i+1 French micro-story buffer.
---@param target string|nil  "a1".."c1" | "<unit_id>"
---@param fresh boolean|nil
function M.story(target, fresh)
  require("frenchdeck.story").open(target, fresh)
end

--- Export today's due cards + struggles to a hands-free offline WAV drill track.
function M.build_audio_pack()
  local root = M.find_repo_root(0)
  if not root then
    vim.notify("frenchdeck: open Neovim inside your french repo first", vim.log.levels.WARN)
    return
  end
  vim.notify("Building hands-free Audio Walk WAV...", vim.log.levels.INFO)
  require("frenchdeck.worker").call(root, "audio_pack", { max_cards = 12 }, function(ok, res, err)
    if ok and res then
      vim.notify(res.message or "Audio walk built.", vim.log.levels.INFO)
    else
      vim.notify("frenchdeck: " .. tostring(err or "Audio pack failed"), vim.log.levels.WARN)
    end
  end)
end

--- Blind minimal-pair ear discrimination drill (<leader>fe).
function M.drill_ear()
  local root = M.find_repo_root(0)
  if not root then
    return
  end
  local _, _, fields = M.current_card()
  if not fields.id then
    vim.notify("frenchdeck: move cursor inside a minimal-pair card first", vim.log.levels.WARN)
    return
  end
  vim.notify("Playing blind minimal-pair clip...", vim.log.levels.INFO)
  local cmd = { M.find_python(root), "-m", "learn", "--drill-ear", fields.id, "--ear-play" }
  vim.system(cmd, { cwd = root, text = true }, function(res)
    vim.schedule(function()
      if (res.code or 1) ~= 0 then
        vim.notify("frenchdeck: " .. (res.stderr or res.stdout or "No minimal_pair on this card"):gsub("%s+$", ""), vim.log.levels.WARN)
        return
      end
      local ok, info = pcall(vim.json.decode, res.stdout or "")
      if not ok or not info.target then
        return
      end
      local choices = {
        { key = "a", label = "(A) " .. info.a_label },
        { key = "b", label = "(B) " .. info.b_label },
      }
      vim.ui.select(choices, {
        prompt = "Which did you hear? [" .. (info.contrast or "minimal pair") .. "]:",
        format_item = function(item) return item.label end,
      }, function(pick)
        if not pick then
          return
        end
        local gout = run_learn(root, { "--drill-ear", fields.id, "--ear-target", info.target, "--answer", pick.key })
        local passed = gout:match("^%[PASS%]") ~= nil
        vim.notify(gout, passed and vim.log.levels.INFO or vim.log.levels.WARN)
        M.refresh_badges(0)
      end)
    end)
  end)
end

--- Shadowing loop: plays 0.72x slow -> 1.0x native -> records & scores IPA + prosody (<leader>fS).
function M.drill_shadow()
  local root = M.find_repo_root(0)
  if not root then
    return
  end
  local _, _, fields = M.current_card()
  if not fields.id then
    vim.notify("frenchdeck: move cursor inside a card first", vim.log.levels.WARN)
    return
  end
  local line = vim.api.nvim_get_current_line()
  local reg = line:match("^%s*fr_spoken:") and "spoken" or "written"
  vim.notify("Shadowing: listen slow (0.72x), listen native (1.0x), then repeat aloud!", vim.log.levels.INFO)
  local cmd = { M.find_python(root), "-m", "learn", "--shadow", fields.id, "--register", reg }
  vim.system(cmd, { cwd = root, text = true }, function(res)
    vim.schedule(function()
      if (res.code or 1) ~= 0 then
        vim.notify("frenchdeck: " .. (res.stderr or res.stdout or "Shadowing failed"):gsub("%s+$", ""), vim.log.levels.WARN)
        return
      end
      local lines = vim.split((res.stdout or ""):gsub("%s+$", ""), "\r?\n")
      show_scratch("Shadowing: " .. fields.id, lines)
      M.refresh_badges(0)
    end)
  end)
end

--- Pushed output (Swain's Output Hypothesis): invent your own French sentence for this card's pattern (<leader>fp).
function M.drill_produce()
  local root = M.find_repo_root(0)
  if not root then
    return
  end
  local _, _, fields = M.current_card()
  if not fields.id then
    vim.notify("frenchdeck: move cursor inside a card first", vim.log.levels.WARN)
    return
  end
  local pat = fields.pattern or fields.notes or fields.fr_written or fields.id
  vim.ui.input({ prompt = "Invent YOUR French sentence [" .. pat .. "] > " }, function(sentence)
    if not sentence or sentence:gsub("%s+", "") == "" then
      return
    end
    vim.notify("Evaluating your original sentence...", vim.log.levels.INFO)
    local cmd = { M.find_python(root), "-m", "learn", "--produce", fields.id, "--answer", sentence }
    vim.system(cmd, { cwd = root, text = true }, function(res)
      vim.schedule(function()
        local out = (res.stdout or res.stderr or ""):gsub("%s+$", "")
        show_scratch("Pushed Output: " .. fields.id, vim.split(out, "\r?\n"))
        M.refresh_badges(0)
      end)
    end)
  end)
end

--- Auto-graded speaking & raw IPA pronunciation check (RTX 4050 local GPU) with automatic FSRS logging.
function M.drill_speak()
  local root = M.find_repo_root(0)
  if not root then
    vim.notify("frenchdeck: could not find repo root", vim.log.levels.WARN)
    return
  end
  local _, _, fields = M.current_card()
  if not fields.id then
    vim.notify("frenchdeck: move cursor inside a card first", vim.log.levels.WARN)
    return
  end
  local line = vim.api.nvim_get_current_line()
  local reg = line:match("^%s*fr_spoken:") and "spoken" or "written"
  local target = (reg == "spoken" and fields.fr_spoken) or fields.fr_written or ""
  vim.notify("Listening... speak aloud: " .. target, vim.log.levels.INFO)

  local cmd = { M.find_python(root), "-m", "learn", "--drill-speak", fields.id, "--register", reg }
  vim.system(cmd, { cwd = root, text = true }, function(res)
    vim.schedule(function()
      if (res.code or 1) ~= 0 then
        local msg = (res.stderr or res.stdout or "Speaking check failed"):gsub("%s+$", "")
        vim.notify("frenchdeck: " .. msg, vim.log.levels.WARN)
        return
      end
      local lines = vim.split((res.stdout or ""):gsub("%s+$", ""), "\r?\n")
      show_scratch("Speech Check: " .. fields.id, lines)
      M.refresh_badges(0)
    end)
  end)
end

--- Log a simple Pass ("Got it") or Again ("Practice again") without manual 1-4 friction.
---@param passed boolean
function M.log_card(passed)
  local root = M.find_repo_root(0)
  if not root then
    vim.notify("frenchdeck: could not find repo root", vim.log.levels.WARN)
    return
  end
  local _, _, fields = M.current_card()
  if not fields.id then
    vim.notify("frenchdeck: move cursor inside a card first", vim.log.levels.WARN)
    return
  end
  local flag = passed and "--pass-card" or "--fail-card"
  local out, err, code = run_learn(root, { flag, fields.id })
  if code ~= 0 then
    vim.notify("frenchdeck: " .. (err ~= "" and err or out), vim.log.levels.ERROR)
    return
  end
  vim.notify(out, vim.log.levels.INFO)
  M.refresh_badges(0)
  if passed then
    M.jump_card(1)
  end
end

--- Undo the most recently logged review in SQLite.
function M.undo_last()
  local root = M.find_repo_root(0)
  if not root then
    return
  end
  local out = run_learn(root, { "--undo" })
  vim.notify(out, vim.log.levels.INFO)
  M.refresh_badges(0)
end

--- Mark the entire current deck/unit complete and unlock dependent CEFR units.
function M.complete_deck()
  local root = M.find_repo_root(0)
  if not root then
    return
  end
  local _, _, fields = M.current_card()
  local unit_id = fields.unit
  if not unit_id then
    vim.notify("frenchdeck: could not determine unit id in this file", vim.log.levels.WARN)
    return
  end
  local out, err, code = run_learn(root, { "--complete-unit", unit_id })
  if code ~= 0 then
    vim.notify("frenchdeck: " .. (err ~= "" and err or out), vim.log.levels.ERROR)
    return
  end
  vim.notify(out, vim.log.levels.INFO)
  M.refresh_badges(0)
end

--- Open a native Neovim picker (`vim.ui.select`) to launch any CEFR lesson in 1-card practice view.
---@param raw_yaml boolean|nil  when true, opens the underlying read-only YAML deck instead
function M.pick_unit(raw_yaml)
  local root = M.find_repo_root(0)
  if not root then
    vim.notify("frenchdeck: open Neovim inside your french repo to list units", vim.log.levels.WARN)
    return
  end
  local ok, res, err = require("frenchdeck.worker").call_sync(root, "units", {}, 5000)
  if not ok or type(res) ~= "table" or type(res.units) ~= "table" then
    vim.notify("frenchdeck: " .. tostring(err or "failed to load curriculum units"), vim.log.levels.ERROR)
    return
  end
  vim.ui.select(res.units, {
    prompt = raw_yaml and "Open Raw French YAML Deck:" or "Start French Lesson (1-card practice view):",
    format_item = function(u)
      local state = u.unlocked and string.format("%3.0f%%", u.pct or 0) or "LOCK"
      return string.format("[%s] %s  %s (%d/%d due)", u.cefr, state, u.title, u.due or 0, u.total or 0)
    end,
  }, function(choice)
    if not choice then
      return
    end
    if raw_yaml and choice.deck_path then
      vim.cmd("edit " .. vim.fn.fnameescape(choice.deck_path))
    elseif choice.id then
      require("frenchdeck.practice").open(choice.id)
    end
  end)
end

--- Display streak, XP, learned cards, and top weak phonemes in a dismissible split.
function M.show_stats()
  local root = M.find_repo_root(0)
  if not root then
    vim.notify("frenchdeck: could not find repo root", vim.log.levels.WARN)
    return
  end
  local ok, res, err = require("frenchdeck.worker").call_sync(root, "stats", {}, 5000)
  if not ok or type(res) ~= "table" then
    vim.notify("frenchdeck: " .. tostring(err or "stats error"), vim.log.levels.ERROR)
    return
  end
  show_scratch("French Progress Stats", res.lines or {})
end

--- Ask Glimmer LLM for plain-English pronunciation/usage coaching (falls back to offline IPA guide).
---@param question string|nil
function M.coach(question)
  local root = M.find_repo_root(0)
  if not root then
    return
  end
  local _, _, fields = M.current_card()
  if not fields.id then
    vim.notify("frenchdeck: move cursor inside a card first", vim.log.levels.WARN)
    return
  end
  local args = { "--coach", fields.id }
  if question and question ~= "" then
    table.insert(args, "--question")
    table.insert(args, question)
  end
  vim.notify("Asking coach...", vim.log.levels.INFO)
  local cmd = { M.find_python(root), "-m", "learn" }
  vim.list_extend(cmd, args)
  vim.system(cmd, { cwd = root, text = true }, function(res)
    vim.schedule(function()
      local out = (res.stdout or res.stderr or ""):gsub("%s+$", "")
      show_scratch("Coach: " .. fields.id, vim.split(out, "\r?\n"))
    end)
  end)
end

--- Offline-first Wiktionary lookup for the word under the cursor (or supplied argument).
---@param word string|nil
function M.lookup(word)
  local root = M.find_repo_root(0)
  if not root then
    vim.notify("frenchdeck: could not find repo root with `learn/` package", vim.log.levels.WARN)
    return
  end
  word = (word and word ~= "" and word) or vim.fn.expand("<cword>")
  if not word or word == "" then
    vim.notify("frenchdeck: place cursor on a French word first", vim.log.levels.WARN)
    return
  end
  local out = run_learn(root, { "--lookup", word })
  show_scratch("Wiktionary: " .. word, vim.split(out, "\r?\n"))
end

--- Explain the current card's scientific IPA notation in plain American English.
function M.explain_ipa()
  local root = M.find_repo_root(0)
  if not root then
    vim.notify("frenchdeck: could not find repo root with `learn/` package", vim.log.levels.WARN)
    return
  end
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
  local out = run_learn(root, { "--explain-ipa", ipa })
  show_scratch("IPA Guide", vim.split(out, "\r?\n"))
end

--- Open the editable, portable struggle history (`data/struggles.yaml`) in a split.
function M.open_struggles()
  local root = M.find_repo_root(0)
  if not root then
    vim.notify("frenchdeck: could not find repo root", vim.log.levels.WARN)
    return
  end
  run_learn(root, { "--struggles" })
  local path = root .. "/data/struggles.yaml"
  vim.cmd("botright 14split " .. vim.fn.fnameescape(path))
end

--- Log a manual struggle note on the current card into `data/struggles.yaml`.
function M.log_struggle_note()
  local root = M.find_repo_root(0)
  if not root then
    return
  end
  local _, _, fields = M.current_card()
  if not fields.id then
    vim.notify("frenchdeck: move cursor inside a card first", vim.log.levels.WARN)
    return
  end
  vim.ui.input({ prompt = "Struggle note for " .. fields.id .. " > " }, function(note)
    if not note then
      return
    end
    local out, err, code = run_learn(root, { "--log-struggle", fields.id, "--note", note })
    if code ~= 0 then
      vim.notify("frenchdeck: " .. (err ~= "" and err or out), vim.log.levels.ERROR)
      return
    end
    vim.notify(out, vim.log.levels.INFO)
  end)
end

--- Open the sidecar Markdown notes file for the current deck's unit in a split.
function M.open_notes()
  local root = M.find_repo_root(0)
  if not root then
    vim.notify("frenchdeck: could not find repo root", vim.log.levels.WARN)
    return
  end
  local _, _, fields = M.current_card()
  local unit_id = fields.unit or vim.fn.expand("%:t:r")
  local notes_dir = root .. "/data/notes"
  vim.fn.mkdir(notes_dir, "p")
  local note_file = notes_dir .. "/" .. unit_id .. ".md"
  vim.cmd("botright 10split " .. vim.fn.fnameescape(note_file))
end

--- Enable or toggle lightweight study mode on the current buffer.
---@param bufnr integer|nil
---@param enable boolean|nil
---@param silent boolean|nil
function M.toggle_study_mode(bufnr, enable, silent)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  local active = vim.b[bufnr].frenchdeck_study == true
  local target = enable
  if target == nil then
    target = not active
  end
  if active == target then
    return
  end
  vim.b[bufnr].frenchdeck_study = target

  local opts = function(desc)
    return { buffer = bufnr, silent = true, desc = desc }
  end

  if target then
    vim.keymap.set("n", "<Tab>", function() M.jump_card(1) end, opts("FrenchDeck: next card"))
    vim.keymap.set("n", "<S-Tab>", function() M.jump_card(-1) end, opts("FrenchDeck: previous card"))
    vim.keymap.set("n", "]]", function() M.jump_card(1) end, opts("FrenchDeck: next card"))
    vim.keymap.set("n", "[[", function() M.jump_card(-1) end, opts("FrenchDeck: previous card"))
    -- Audio & reference
    vim.keymap.set("n", "<leader>fr", function() M.speak(false) end, opts("FrenchDeck: speak French (1.0x)"))
    vim.keymap.set("n", "<leader>fs", function() M.speak(true) end, opts("FrenchDeck: speak French slow (0.72x)"))
    vim.keymap.set("n", "<leader>fi", function() M.explain_ipa() end, opts("FrenchDeck: plain-English IPA guide"))
    vim.keymap.set("n", "<leader>fw", function() M.lookup() end, opts("FrenchDeck: offline Wiktionary lookup"))
    vim.keymap.set("n", "<leader>fg", function() M.coach() end, opts("FrenchDeck: ask Glimmer coach"))
    vim.keymap.set("n", "<leader>fn", function() M.open_notes() end, opts("FrenchDeck: open unit sidecar notes"))
    vim.keymap.set("n", "<leader>fh", function() M.open_struggles() end, opts("FrenchDeck: open editable struggle history"))
    vim.keymap.set("n", "<leader>fl", function() M.practice() end, opts("FrenchDeck: open clean 1-card practice view"))
    -- Auto-graded active drills (variable practice, ear training, shadowing, pushed output) & logging
    vim.keymap.set("n", "<leader>ft", function() M.drill_type(nil, false) end, opts("FrenchDeck: type/cloze drill (rotated variant)"))
    vim.keymap.set("n", "<leader>fT", function() M.drill_type(nil, true) end, opts("FrenchDeck: Glimmer novel sentence drill"))
    vim.keymap.set("n", "<leader>fe", function() M.drill_ear() end, opts("FrenchDeck: blind minimal-pair ear check"))
    vim.keymap.set("n", "<leader>fv", function() M.drill_speak() end, opts("FrenchDeck: speak + IPA pronunciation check"))
    vim.keymap.set("n", "<leader>fS", function() M.drill_shadow() end, opts("FrenchDeck: shadow (0.72x -> 1.0x -> record)"))
    vim.keymap.set("n", "<leader>fp", function() M.drill_produce() end, opts("FrenchDeck: pushed output (write your own sentence)"))
    vim.keymap.set("n", "<leader>fy", function() M.log_card(true) end, opts("FrenchDeck: log card Got It (Pass)"))
    vim.keymap.set("n", "<leader>fx", function() M.log_card(false) end, opts("FrenchDeck: log card Practice Again"))
    vim.keymap.set("n", "<leader>fc", function() M.complete_deck() end, opts("FrenchDeck: mark deck complete"))
    vim.keymap.set("n", "<leader>fu", function() M.undo_last() end, opts("FrenchDeck: undo last logged card"))
    M.refresh_badges(bufnr)
    if not silent then
      vim.notify("frenchdeck: study mode ON (<Tab>/<S-Tab> flip, <leader>ft drill, <leader>fv speak, :h frenchdeck)", vim.log.levels.INFO)
    end
  else
    for _, lhs in ipairs({
      "<Tab>", "<S-Tab>", "]]", "[[",
      "<leader>fr", "<leader>fs", "<leader>fi", "<leader>fw", "<leader>fg", "<leader>fn", "<leader>fh", "<leader>fl",
      "<leader>ft", "<leader>fT", "<leader>fe", "<leader>fv", "<leader>fS", "<leader>fp",
      "<leader>fy", "<leader>fx", "<leader>fc", "<leader>fu",
    }) do
      pcall(vim.keymap.del, "n", lhs, { buffer = bufnr })
    end
    vim.api.nvim_buf_clear_namespace(bufnr, NS, 0, -1)
    if not silent then
      vim.notify("frenchdeck: study mode OFF (standard Neovim keys restored)", vim.log.levels.INFO)
    end
  end
end

return M
