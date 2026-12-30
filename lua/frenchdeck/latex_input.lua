-- Pure-Lua buffer-local LaTeX-style French accent & ligature input using Neovim `lmap`.
-- Works mid-word in both Insert mode and `vim.ui.input()` prompts (`iminsert = 1`).
-- Toggle on/off anytime with `<C-^>` in Insert/Command-line mode or `:FrenchAccents`.
local M = {}

-- Every LHS starts with `\` and NO sequence is a prefix of any other sequence,
-- so every accent or ligature expands instantaneously (0ms timeoutlen lag).
M.MAPPINGS = {
  -- Acute (accent aigu)
  { [[\'e]], "é" },
  { [[\'E]], "É" },

  -- Grave (accent grave)
  { [[\`a]], "à" },
  { [[\`A]], "À" },
  { [[\`e]], "è" },
  { [[\`E]], "È" },
  { [[\`u]], "ù" },
  { [[\`U]], "Ù" },

  -- Circumflex (accent circonflexe)
  { [[\^a]], "â" },
  { [[\^A]], "Â" },
  { [[\^e]], "ê" },
  { [[\^E]], "Ê" },
  { [[\^i]], "î" },
  { [[\^I]], "Î" },
  { [[\^o]], "ô" },
  { [[\^O]], "Ô" },
  { [[\^u]], "û" },
  { [[\^U]], "Û" },

  -- Diaeresis (tréma)
  { [[\"e]], "ë" },
  { [[\"E]], "Ë" },
  { [[\"i]], "ï" },
  { [[\"I]], "Ï" },
  { [[\"u]], "ü" },
  { [[\"U]], "Ü" },
  { [[\"y]], "ÿ" },
  { [[\"Y]], "Ÿ" },

  -- Cedilla (cédille): supports fast `\cc`, `\,c`, and full LaTeX `\c{c}`
  { [[\cc]], "ç" },
  { [[\cC]], "Ç" },
  { [[\c{c}]], "ç" },
  { [[\c{C}]], "Ç" },
  { [[\,c]], "ç" },
  { [[\,C]], "Ç" },

  -- Ligatures
  { [[\oe]], "œ" },
  { [[\OE]], "Œ" },
  { [[\ae]], "æ" },
  { [[\AE]], "Æ" },

  -- French guillemets & literal backslash escape
  { [[\<<]], "«" },
  { [[\>>]], "»" },
  { [[\\]], [[\]] },
}

--- Attach buffer-local LaTeX French `lmap` mappings and enable `iminsert = 1`.
---@param bufnr integer|nil
---@param enable boolean|nil  nil = respect config.latex_accents (default true)
function M.attach(bufnr, enable)
  bufnr = (not bufnr or bufnr == 0) and vim.api.nvim_get_current_buf() or bufnr
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return
  end

  if enable == nil then
    local ok, fd = pcall(require, "frenchdeck")
    if ok and fd.config and fd.config.latex_accents == false then
      return
    end
  elseif enable == false then
    M.detach(bufnr)
    return
  end

  if not vim.b[bufnr].frenchdeck_latex_lmap then
    for _, pair in ipairs(M.MAPPINGS) do
      vim.keymap.set("l", pair[1], pair[2], {
        buffer = bufnr,
        silent = true,
        nowait = true,
        desc = "French LaTeX accent: " .. pair[2],
      })
    end
    vim.b[bufnr].frenchdeck_latex_lmap = true
  end

  vim.bo[bufnr].iminsert = 1
  vim.bo[bufnr].imsearch = -1
end

--- Disable and remove buffer-local LaTeX French `lmap` mappings.
---@param bufnr integer|nil
function M.detach(bufnr)
  bufnr = (not bufnr or bufnr == 0) and vim.api.nvim_get_current_buf() or bufnr
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return
  end
  if vim.b[bufnr].frenchdeck_latex_lmap then
    for _, pair in ipairs(M.MAPPINGS) do
      pcall(vim.keymap.del, "l", pair[1], { buffer = bufnr })
    end
    vim.b[bufnr].frenchdeck_latex_lmap = false
  end
  vim.bo[bufnr].iminsert = 0
end

--- Toggle LaTeX French `lmap` accents on the given buffer.
---@param bufnr integer|nil
---@return boolean active
function M.toggle(bufnr)
  bufnr = (not bufnr or bufnr == 0) and vim.api.nvim_get_current_buf() or bufnr
  if vim.b[bufnr].frenchdeck_latex_lmap and vim.bo[bufnr].iminsert == 1 then
    vim.bo[bufnr].iminsert = 0
    return false
  end
  M.attach(bufnr, true)
  return true
end

return M
