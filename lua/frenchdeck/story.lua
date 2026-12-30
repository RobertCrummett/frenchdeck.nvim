-- Distraction-free i+1 French Micro-Story buffer for Neovim (:FrenchStory).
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

local function wrap_lines(text, indent, width)
  width = width or 74
  local out = {}
  local cur = indent
  for w in (text or ""):gmatch("%S+") do
    if #cur + #w + 1 > width and cur ~= indent then
      table.insert(out, cur)
      cur = indent .. w
    else
      cur = (cur == indent) and (cur .. w) or (cur .. " " .. w)
    end
  end
  if cur ~= indent then
    table.insert(out, cur)
  end
  return out
end

local function render(state)
  if not vim.api.nvim_buf_is_valid(state.buf) then
    return
  end
  local s = state.story
  local lines = {}
  local rule = "  " .. string.rep("─", 70)
  local tag = s.generated and " [GLIMMER FRESH]" or " [OFFLINE]"

  table.insert(lines, "")
  table.insert(lines, string.format("  [%s-STORY] %s%s", s.cefr or "A1", s.title or "", tag))
  table.insert(lines, rule)
  table.insert(lines, "")
  table.insert(lines, "  TASK: Read & listen ([r] 1.0x / [s] 0.72x), then press <Enter> for comprehension Qs")
  table.insert(lines, "")

  for i, para in ipairs(s.fr_paragraphs or {}) do
    for _, l in ipairs(wrap_lines(para, "  ", 74)) do
      table.insert(lines, l)
    end
    if state.show_en and s.en_paragraphs and s.en_paragraphs[i] then
      for _, l in ipairs(wrap_lines("-> " .. s.en_paragraphs[i], "     ", 74)) do
        table.insert(lines, l)
      end
    end
    table.insert(lines, "")
  end

  if state.show_en and s.vocab_notes and #s.vocab_notes > 0 then
    table.insert(lines, "  Note:")
    for _, vn in ipairs(s.vocab_notes) do
      for _, l in ipairs(wrap_lines("- " .. vn, "    ", 74)) do
        table.insert(lines, l)
      end
    end
    table.insert(lines, "")
  end

  if s.questions and #s.questions > 0 then
    table.insert(lines, rule)
    for i, q in ipairs(s.questions) do
      local status = state.q_status[i] and (" [" .. state.q_status[i] .. "]") or ""
      table.insert(lines, string.format("  Question: %d) %s%s", i, q.question, status))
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
  table.insert(lines, "  [Enter] Answer Qs   [r/s] Listen 1x/0.72x   [Space] Translation   [w] Lookup   [N] Fresh Story   [q] Quit")
  table.insert(lines, "")

  vim.bo[state.buf].modifiable = true
  vim.api.nvim_buf_set_lines(state.buf, 0, -1, false, lines)
  vim.bo[state.buf].modifiable = false
end

--- Open a distraction-free i+1 micro-story buffer.
---@param target string|nil  "a1".."c1" | "<unit_id>"
---@param fresh boolean|nil  request fresh Glimmer generation when online
function M.open(target, fresh)
  local root = fd().find_repo_root(0)
  if not root then
    vim.notify("frenchdeck: open Neovim inside your french repo first", vim.log.levels.WARN)
    return
  end
  local tgt = (target and target ~= "" and target) or "A1"
  local args = { "--story-json", tgt }
  if fresh then
    table.insert(args, "--fresh")
  end
  local out, err, code = run_learn(root, args)
  if code ~= 0 then
    vim.notify("frenchdeck: " .. (err ~= "" and err or out), vim.log.levels.ERROR)
    return
  end
  local ok, story = pcall(vim.json.decode, out)
  if not ok or type(story) ~= "table" then
    vim.notify("frenchdeck: could not load story", vim.log.levels.ERROR)
    return
  end

  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_set_current_buf(buf)
  vim.bo[buf].buftype = "nofile"
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].swapfile = false
  vim.bo[buf].filetype = "frenchcard"
  pcall(vim.api.nvim_buf_set_name, buf, "FrenchStory://" .. (story.id or tgt))

  vim.wo.wrap = true
  vim.wo.linebreak = true
  vim.wo.number = false
  vim.wo.relativenumber = false
  vim.wo.signcolumn = "no"
  vim.wo.colorcolumn = ""

  local state = {
    buf = buf,
    root = root,
    target = tgt,
    story = story,
    show_en = false,
    q_idx = 1,
    q_status = {},
    feedback = {},
  }

  local map = function(lhs, fn, desc)
    vim.keymap.set("n", lhs, fn, { buffer = buf, silent = true, nowait = true, desc = desc })
  end

  local function full_french()
    return table.concat(state.story.fr_paragraphs or {}, " ")
  end

  map("r", function()
    state.feedback = { "Reading story aloud (1.0x)..." }
    render(state)
    run_learn_async(state.root, { "--speak", full_french() }, function(_, e, c)
      state.feedback = (c ~= 0 and e ~= "") and { "[RETRY] " .. e } or { "Finished reading story." }
      render(state)
    end)
  end, "Read story aloud (1.0x)")

  map("s", function()
    state.feedback = { "Reading story aloud slowly (0.72x)..." }
    render(state)
    run_learn_async(state.root, { "--speak", full_french(), "--slow" }, function(_, e, c)
      state.feedback = (c ~= 0 and e ~= "") and { "[RETRY] " .. e } or { "Finished slow reading." }
      render(state)
    end)
  end, "Read story aloud slowly (0.72x)")

  map("<Space>", function()
    state.show_en = not state.show_en
    render(state)
  end, "Toggle English translation & vocab notes")

  map("<CR>", function()
    local qs = state.story.questions or {}
    if #qs == 0 then
      return
    end
    if state.q_idx > #qs then
      state.q_idx = 1
    end
    local q = qs[state.q_idx]
    vim.ui.input({ prompt = string.format("Q%d: %s > ", state.q_idx, q.question) }, function(ans)
      if not ans or ans:gsub("%s+", "") == "" then
        return
      end
      local key = (q.answer_key or ""):lower()
      local ok_ans = key ~= "" and ans:lower():find(key, 1, true) ~= nil
      if ok_ans then
        state.q_status[state.q_idx] = "PASS"
        state.feedback = { "[PASS] Correct! Key detail: " .. q.answer_key }
        state.q_idx = state.q_idx + 1
      else
        state.q_status[state.q_idx] = "RETRY"
        state.feedback = { "[RETRY] Hint: " .. (q.hint or ("look for '" .. q.answer_key .. "'")) }
      end
      render(state)
    end)
  end, "Answer comprehension question")

  map("w", function()
    local word = vim.fn.expand("<cword>")
    if word and word ~= "" then
      local o = run_learn(state.root, { "--lookup", word })
      state.feedback = vim.split(o, "\r?\n")
      render(state)
    end
  end, "Offline Wiktionary lookup for word under cursor")

  map("N", function()
    state.feedback = { "Asking Glimmer for a fresh personalized i+1 micro-story..." }
    render(state)
    run_learn_async(state.root, { "--story-json", state.target, "--fresh" }, function(o, e, c)
      if c == 0 then
        local ok2, st2 = pcall(vim.json.decode, o)
        if ok2 and type(st2) == "table" then
          state.story = st2
          state.q_idx = 1
          state.q_status = {}
          state.show_en = false
          state.feedback = st2.generated and { "[PASS] Fresh Glimmer story loaded!" }
            or { "Glimmer offline — showing curated offline story." }
          render(state)
          return
        end
      end
      state.feedback = { "[RETRY] " .. (e ~= "" and e or "Could not generate fresh story.") }
      render(state)
    end)
  end, "Generate fresh Glimmer micro-story")

  map("q", function() vim.cmd("bdelete!") end, "Close story buffer")

  render(state)
end

return M
