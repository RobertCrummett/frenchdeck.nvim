-- Pure-Lua buffer-local setup for read-only French YAML decks (Neovim only).
if vim.b.did_ftplugin then
  return
end
vim.b.did_ftplugin = 1

vim.opt_local.wrap = true
vim.opt_local.linebreak = true
vim.opt_local.colorcolumn = ""

local ok, fd = pcall(require, "frenchdeck")
if ok then
  if fd.config.readonly then
    vim.bo.readonly = true
  end
  if fd.config.auto_study_mode then
    fd.toggle_study_mode(0, true, true)
  end
end

vim.b.undo_ftplugin = "setlocal ro< wrap< lbr< cc<"
