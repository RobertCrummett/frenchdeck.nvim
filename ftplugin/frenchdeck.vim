" Buffer-local settings for French learning YAML decks (frenchdeck.nvim).
if exists("b:did_ftplugin")
  finish
endif
let b:did_ftplugin = 1

setlocal wrap
setlocal linebreak
setlocal colorcolumn=

lua << EOF
local ok, fd = pcall(require, "frenchdeck")
if ok then
  if fd.config.readonly then
    vim.bo.readonly = true
  end
  if fd.config.auto_study_mode then
    fd.toggle_study_mode(0, true, true)
  end
end
EOF

let b:undo_ftplugin = "setlocal ro< wrap< lbr< cc<"
