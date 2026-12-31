-- Distraction-free, lightning-fast i+1 French Micro-Story buffer (:FrenchStory).
local M = {}

local _SPINNER = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }

local function fd() return require("frenchdeck") end
local function lexicon() return require("frenchdeck.lexicon") end
local function stories_data() return require("frenchdeck.stories_data") end
local function worker() return require("frenchdeck.worker") end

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

render = function(state)
  if not vim.api.nvim_buf_is_valid(state.buf) then
    stop_spinner(state)
    return
  end
  local s = state.story
  local lines = {}
  local rule = "  " .. string.rep("─", 70)
  local live = ""
  if state.busy and state.status_text ~= "" then
    live = "   " .. _SPINNER[state.spin_idx or 1] .. " " .. state.status_text
  elseif state.status_text ~= "" then
    live = "   • " .. state.status_text
  end

  table.insert(lines, "")
  table.insert(lines, string.format("  [%s-STORY] %s%s", s.cefr or "A1", s.title or "", live))
  table.insert(lines, rule)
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
  if state.busy then
    table.insert(lines, "  Working...  [Esc] Stop audio   [q] Quit")
  else
    table.insert(lines, "  [Enter] Answer Qs   [r/s] Listen   [Space] Translation   [?] More")
  end
  if state.show_keys then
    table.insert(lines, "  [w] Lookup word under cursor   [N] Fresh Glimmer story   [q] Quit")
  end
  table.insert(lines, "")

  vim.bo[state.buf].modifiable = true
  vim.api.nvim_buf_set_lines(state.buf, 0, -1, false, lines)
  vim.bo[state.buf].modifiable = false
end

function M.open(target, fresh)
  local root = fd().find_repo_root(0)
  if not root then
    vim.notify("frenchdeck: open Neovim inside your french repo first", vim.log.levels.WARN)
    return
  end
  local tgt = (target and target ~= "" and target) or "A1"
  -- Instant 0ms pure-Lua offline story load (press [N] anytime for fresh Glimmer story)
  local story = stories_data().get_offline(tgt)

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
  require("frenchdeck.latex_input").attach(buf)

  local state = {
    buf = buf,
    root = root,
    target = tgt,
    story = story,
    show_en = false,
    show_keys = false,
    busy = false,
    prompt_open = false,
    status_text = "",
    spin_idx = 1,
    spin_timer = nil,
    q_idx = 1,
    q_status = {},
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

  local function full_french()
    return table.concat(state.story.fr_paragraphs or {}, " ")
  end

  map("r", function()
    if state.prompt_open then return end
    set_activity(state, "Playing story...", true)
    worker().call(state.root, "speak", { text = full_french(), slow = false }, function(sok, _, serr)
      set_activity(state, "", false)
      if not sok and serr then
        state.feedback = { "[RETRY] " .. tostring(serr) }
        render(state)
      end
    end)
  end, "Read story aloud (1.0x)")

  map("s", function()
    if state.prompt_open then return end
    set_activity(state, "Playing story slowly (0.72x)...", true)
    worker().call(state.root, "speak", { text = full_french(), slow = true }, function(sok, _, serr)
      set_activity(state, "", false)
      if not sok and serr then
        state.feedback = { "[RETRY] " .. tostring(serr) }
        render(state)
      end
    end)
  end, "Read story aloud slowly (0.72x)")

  map("<Esc>", function()
    worker().call(state.root, "stop_audio")
    set_activity(state, "", false)
  end, "Stop audio")

  map("<Space>", function()
    if state.prompt_open then return end
    state.show_en = not state.show_en
    render(state)
  end, "Toggle translation")

  map("<CR>", function()
    if state.prompt_open then return end
    local qs = state.story.questions or {}
    if #qs == 0 then return end
    if state.q_idx > #qs then state.q_idx = 1 end
    local q = qs[state.q_idx]
    state.prompt_open = true
    vim.ui.input({ prompt = string.format("Q%d: %s > ", state.q_idx, q.question) }, function(ans)
      state.prompt_open = false
      if not ans or ans:gsub("%s+", "") == "" then
        render(state)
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
      local local_lines = lexicon().lookup_local(word)
      if local_lines then
        state.feedback = local_lines
        render(state)
        return
      end
      worker().call(state.root, "lookup", { word = word }, function(lok, res)
        if lok and res and res.text then
          state.feedback = vim.split(res.text, "\r?\n")
          render(state)
        end
      end)
    end
  end, "Offline Wiktionary lookup")

  map("N", function()
    if state.busy or state.prompt_open then return end
    set_activity(state, "Generating fresh micro-story...", true)
    worker().call(state.root, "story", { target = state.target, fresh = true }, function(sok, st2, serr)
      set_activity(state, "", false)
      if sok and type(st2) == "table" then
        state.story = st2
        state.q_idx = 1
        state.q_status = {}
        state.show_en = false
        state.feedback = st2.generated and { "[PASS] Fresh micro-story ready!" } or { "AI coach offline — showing prebuilt offline story." }
      else
        state.feedback = { "[RETRY] " .. tostring(serr) }
      end
      render(state)
    end)
  end, "Fresh AI micro-story")

  map("m", function()
    stop_spinner(state)
    worker().call(state.root, "stop_audio")
    worker().set_status_listener(nil)
    require("frenchdeck.map").open({ reuse_buf = state.buf })
  end, "Open Global Course Map")

  map("?", function()
    state.show_keys = not state.show_keys
    render(state)
  end, "Toggle extra commands")

  map("q", function()
    stop_spinner(state)
    worker().call(state.root, "stop_audio")
    vim.cmd("bdelete!")
  end, "Close story buffer")

  render(state)
  vim.schedule(function()
    if vim.api.nvim_buf_is_valid(buf) then
      worker().call(state.root, "prime", { texts = { full_french() } })
    end
  end)
end

return M
