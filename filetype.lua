-- Native Neovim filetype detection for read-only language course YAML decks & daily sessions.
vim.filetype.add({
  pattern = {
    [".*/decks/[^/]+/[^/]+%.yaml"] = "frenchdeck",
    ["decks/[^/]+/[^/]+%.yaml"] = "frenchdeck",
    [".*/courses/[^/]+/[^/]+/[^/]+%.yaml"] = "frenchdeck",
    ["courses/[^/]+/[^/]+/[^/]+%.yaml"] = "frenchdeck",
    [".*/data/daily_session%.yaml"] = "frenchdeck",
    ["data/daily_session%.yaml"] = "frenchdeck",
    [".*/data/courses/[^/]+/daily_session%.yaml"] = "frenchdeck",
  },
})
