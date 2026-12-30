-- frenchdeck.nvim: lightweight, non-intrusive French deck study controls for Neovim.
local M = {}

M.config = {
  -- Optional explicit path to the python executable running `python -m learn`.
  -- When nil, frenchdeck automatically discovers `<repo>/.venv/Scripts/python.exe`
  -- (or `<repo>/.venv/bin/python`) walking upward from the current deck file.
  python = nil,
  -- Optional explicit path to the repo containing the `learn` package.
  repo_root = nil,
  -- Open decks read-only by default to prevent accidental edits while studying.
  readonly = true,
  -- Start with study mode enabled automatically on frenchdeck buffers.
  auto_study_mode = true,
}

function M.setup(opts)
  M.config = vim.tbl_deep_extend("force", M.config, opts or {})
end

--- Walk upward from the current buffer to locate the folder containing `learn/__main__.py`.
---@param bufnr integer|nil
---@return string|nil
function M.find_repo_root(bufnr)
  if M.config.repo_root and vim.uv.fs_stat(M.config.repo_root) then
    return M.config.repo_root
  end
  bufnr = bufnr or 0
  local file = vim.api.nvim_buf_get_name(bufnr)
  local start = (file ~= "" and vim.fs.dirname(file)) or vim.fn.getcwd()
  local found = vim.fs.find("learn", { path = start, upward = true, type = "directory" })[1]
  if found then
    return vim.fs.dirname(found)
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
    local k, v = line:match("^%-?%s*([%w_]+):%s*(.+)$")
    if k and v then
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

--- Show lines in a clean, dismissible bottom preview split (`q` to close).
---@param title string
---@param lines string[]
local function show_scratch(title, lines)
  if not lines or #lines == 0 then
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
  vim.api.nvim_buf_set_name(buf, title)
  vim.keymap.set("n", "q", "<Cmd>close<CR>", { buffer = buf, silent = true, desc = "Close frenchdeck popup" })
  vim.keymap.set("n", "<Esc>", "<Cmd>close<CR>", { buffer = buf, silent = true, desc = "Close frenchdeck popup" })
end

--- Extract French text to speak: prefers current line if fr_written/fr_spoken, else current card.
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
  local cmd = { M.find_python(root), "-m", "learn", "--lookup", word }
  local res = vim.system(cmd, { cwd = root, text = true }):wait()
  local out = vim.split((res.stdout or ""):gsub("%s+$", ""), "\r?\n")
  show_scratch("Wiktionary: " .. word, out)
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
  local cmd = { M.find_python(root), "-m", "learn", "--explain-ipa", ipa }
  local res = vim.system(cmd, { cwd = root, text = true }):wait()
  local out = vim.split((res.stdout or ""):gsub("%s+$", ""), "\r?\n")
  show_scratch("IPA Guide", out)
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

--- Launch the interactive `python -m learn` TUI for the current unit (WezTerm split or Neovim terminal).
function M.launch_tui()
  local root = M.find_repo_root(0)
  if not root then
    vim.notify("frenchdeck: could not find repo root with `learn/` package", vim.log.levels.WARN)
    return
  end
  local _, _, fields = M.current_card()
  local cmd = { M.find_python(root), "-m", "learn" }
  if fields.unit then
    table.insert(cmd, "--unit")
    table.insert(cmd, fields.unit)
  end
  if vim.env.WEZTERM_PANE then
    local wez = { "wezterm", "cli", "split-pane", "--right", "--cwd", root, "--" }
    vim.list_extend(wez, cmd)
    vim.system(wez)
  else
    vim.cmd("botright split")
    vim.fn.jobstart(cmd, { cwd = root, term = true })
    vim.cmd("startinsert")
  end
end

--- Enable or toggle lightweight study mode (Tab / S-Tab card flipping + study keymaps) on the current buffer.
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
    vim.keymap.set("n", "<leader>fr", function() M.speak(false) end, opts("FrenchDeck: speak French (1.0x)"))
    vim.keymap.set("n", "<leader>fs", function() M.speak(true) end, opts("FrenchDeck: speak French slow (0.72x)"))
    vim.keymap.set("n", "<leader>fw", function() M.lookup() end, opts("FrenchDeck: offline Wiktionary lookup"))
    vim.keymap.set("n", "<leader>fi", function() M.explain_ipa() end, opts("FrenchDeck: plain-English IPA guide"))
    vim.keymap.set("n", "<leader>fn", function() M.open_notes() end, opts("FrenchDeck: open unit sidecar notes"))
    vim.keymap.set("n", "<leader>ft", function() M.launch_tui() end, opts("FrenchDeck: launch interactive TUI"))
    if not silent then
      vim.notify("frenchdeck: study mode ON (<Tab>/<S-Tab> flip, <leader>fr speak, :h frenchdeck)", vim.log.levels.INFO)
    end
  else
    for _, lhs in ipairs({ "<Tab>", "<S-Tab>", "]]", "[[", "<leader>fr", "<leader>fs", "<leader>fw", "<leader>fi", "<leader>fn", "<leader>ft" }) do
      pcall(vim.keymap.del, "n", lhs, { buffer = bufnr })
    end
    if not silent then
      vim.notify("frenchdeck: study mode OFF (standard Neovim keys restored)", vim.log.levels.INFO)
    end
  end
end

return M
