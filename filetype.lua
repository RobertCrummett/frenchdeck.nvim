-- Native Neovim filetype detection for read-only French learning YAML decks & daily sessions.
vim.filetype.add({
  pattern = {
    [".*/decks/[^/]+/[^/]+%.yaml"] = "frenchdeck",
    ["decks/[^/]+/[^/]+%.yaml"] = "frenchdeck",
    [".*/data/daily_session%.yaml"] = "frenchdeck",
    ["data/daily_session%.yaml"] = "frenchdeck",
  },
})
