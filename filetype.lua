-- Native Neovim filetype detection for read-only French learning YAML decks.
vim.filetype.add({
  pattern = {
    [".*/decks/[^/]+/[^/]+%.yaml"] = "frenchdeck",
    ["decks/[^/]+/[^/]+%.yaml"] = "frenchdeck",
  },
})
