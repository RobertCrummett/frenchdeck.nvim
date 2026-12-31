-- Course & Dialect Pack discovery and active-course switcher for the general language framework.
-- Supports single-course repos (`decks/curriculum.yaml`) and multi-course / multi-dialect repos
-- (`courses/<course_id>/curriculum.yaml`, e.g. Parisian `fr-paris` + Canadian `fr-ca`).
local M = {}

local _cache = {}

local function unquote(val)
  if not val then return nil end
  val = val:gsub("^%s+", ""):gsub("%s+$", "")
  if val == "" or val == "null" or val == "~" then return nil end
  if (val:sub(1, 1) == '"' and val:sub(-1) == '"') or (val:sub(1, 1) == "'" and val:sub(-1) == "'") then
    return val:sub(2, -2)
  end
  return val
end

--- Parse the `course:` header from a `curriculum.yaml` manifest.
---@param manifest_path string
---@param root string
---@param is_default boolean
---@return table spec
function M.parse_manifest(manifest_path, root, is_default)
  local decks_dir = vim.fs.normalize(vim.fs.dirname(manifest_path))
  local raw = {}
  local ok, lines = pcall(vim.fn.readfile, manifest_path)
  if ok and type(lines) == "table" then
    local in_course = false
    for _, rline in ipairs(lines) do
      local line = rline:gsub("\r$", "")
      if not line:match("^%s*$") and not line:match("^%s*#") then
        if line:match("^course:%s*$") then
          in_course = true
        elseif line:match("^[%w_]+:") then
          in_course = false
        elseif in_course then
          local k, v = line:match("^%s+([%w_]+):%s*(.*)$")
          if k then
            raw[k] = unquote(v)
          end
        end
      end
    end
  end

  local fallback_id = is_default and "fr-paris" or vim.fs.basename(decks_dir)
  local cid = raw.id or fallback_id
  local lang = (raw.language or "fr"):lower()
  local locale = raw.locale or (lang == "fr" and "fr-FR" or (lang .. "-" .. lang:upper()))
  local target_label = raw.target_label or (lang == "fr" and "French" or lang:upper())
  local data_dir = is_default and (root .. "/data") or (root .. "/data/courses/" .. cid)

  return {
    id = cid,
    name = raw.name or target_label,
    language = lang,
    locale = locale,
    native_language = (raw.native_language or "en"):lower(),
    target_label = target_label,
    written_label = raw.written_label or "Written",
    spoken_label = raw.spoken_label or "Spoken",
    tts_voice = raw.tts_voice or "ff_siwis",
    espeak_lang = raw.espeak_lang or locale:lower(),
    keymap = raw.keymap or (lang .. "_latex"),
    decks_dir = decks_dir,
    data_dir = vim.fs.normalize(data_dir),
    manifest_path = vim.fs.normalize(manifest_path),
    is_default = is_default,
  }
end

--- Discover all installed course/dialect packs in `root`.
---@param root string
---@return table[] courses
function M.discover(root)
  root = vim.fs.normalize(root)
  local out, seen = {}, {}

  local def_manifest = root .. "/decks/curriculum.yaml"
  if vim.uv.fs_stat(def_manifest) then
    local spec = M.parse_manifest(def_manifest, root, true)
    table.insert(out, spec)
    seen[spec.id] = true
  end

  local courses_dir = root .. "/courses"
  if vim.uv.fs_stat(courses_dir) then
    local entries = {}
    for name, typ in vim.fs.dir(courses_dir) do
      if typ == "directory" then
        table.insert(entries, name)
      end
    end
    table.sort(entries)
    for _, name in ipairs(entries) do
      local m = courses_dir .. "/" .. name .. "/curriculum.yaml"
      if vim.uv.fs_stat(m) then
        local spec = M.parse_manifest(m, root, #out == 0)
        if not seen[spec.id] then
          table.insert(out, spec)
          seen[spec.id] = true
        end
      end
    end
  end

  if #out == 0 then
    table.insert(out, {
      id = "default",
      name = "Parisian / Metropolitan French",
      language = "fr",
      locale = "fr-FR",
      native_language = "en",
      target_label = "French",
      written_label = "Written",
      spoken_label = "Spoken",
      keymap = "fr_latex",
      decks_dir = root .. "/decks",
      data_dir = root .. "/data",
      manifest_path = def_manifest,
      is_default = true,
    })
  end
  return out
end

--- Resolve the currently active CourseSpec for `root`.
---@param root string
---@return table spec
function M.active(root)
  root = vim.fs.normalize(root)
  if _cache[root] then
    return _cache[root]
  end
  local courses = M.discover(root)
  local marker = root .. "/data/active_course.txt"
  local wanted = nil
  if vim.uv.fs_stat(marker) then
    local ok, lines = pcall(vim.fn.readfile, marker)
    if ok and lines and lines[1] then
      wanted = vim.trim(lines[1])
    end
  end
  if wanted and wanted ~= "" then
    for _, c in ipairs(courses) do
      if c.id:lower() == wanted:lower() then
        _cache[root] = c
        return c
      end
    end
  end
  _cache[root] = courses[1]
  return courses[1]
end

--- Set the active course for `root` and persist choice in `data/active_course.txt`.
---@param root string
---@param course_id string
---@return table|nil spec
function M.set_active(root, course_id)
  root = vim.fs.normalize(root)
  local courses = M.discover(root)
  for _, c in ipairs(courses) do
    if c.id:lower() == (course_id or ""):lower() then
      _cache[root] = c
      vim.fn.mkdir(root .. "/data", "p")
      local marker = root .. "/data/active_course.txt"
      if c.is_default then
        pcall(vim.fn.delete, marker)
      else
        vim.fn.writefile({ c.id }, marker)
      end
      pcall(function()
        require("frenchdeck.worker").call(root, "switch_course", { course_id = c.id })
      end)
      return c
    end
  end
  return nil
end

--- Open an interactive picker to switch between installed language/dialect courses.
function M.pick_course(root, on_picked)
  local courses = M.discover(root)
  local cur = M.active(root)
  if #courses <= 1 then
    vim.notify(
      string.format("Active course: %s (%s). Add packs under courses/<id>/curriculum.yaml (e.g. fr-ca) to switch dialects.", cur.name, cur.locale),
      vim.log.levels.INFO
    )
    return
  end
  vim.ui.select(courses, {
    prompt = "Switch Language / Dialect Course:",
    format_item = function(c)
      local mark = (c.id == cur.id) and "● " or "○ "
      return string.format("%s%s  [%s · %s]", mark, c.name, c.id, c.locale)
    end,
  }, function(choice)
    if not choice then return end
    local updated = M.set_active(root, choice.id)
    if updated then
      vim.notify("Switched course to: " .. updated.name .. " (" .. updated.locale .. ")", vim.log.levels.INFO)
      if on_picked then on_picked(updated) end
    end
  end)
end

return M
