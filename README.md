# frenchdeck.nvim

Lightweight, non-intrusive Neovim plugin for studying offline-first, read-only French YAML decks (`decks/<level>/*.yaml`).

Open any deck in your regular Neovim—no specialized IDE layout, no forced colorscheme—and tab straight through cards with colorscheme-native highlighting, local French TTS playback, offline Wiktionary lookup, and plain-English IPA pronunciation help.

## Features

- **Simple, colorscheme-adaptive syntax highlighting:** Uses only standard Neovim highlight groups (`hi def link`), so it looks clean in any theme.
- **Natural card flipping:** `<Tab>` / `<S-Tab>` (and `]]` / `[[`) jump cleanly between cards (`- id:`), toggleable via `:FrenchStudy`.
- **Offline audio & lookup hooks:**
  - `<leader>fr` / `<leader>fs` — Speak the current French phrase (`1.0x` / `0.72x` slow)
  - `<leader>fi` — Explain scientific IPA in plain American English
  - `<leader>fw` — Offline French Wiktionary lookup for the word under the cursor
  - `<leader>fn` — Open sidecar Markdown notes (`data/notes/<unit>.md`)
  - `<leader>ft` — Launch the interactive FSRS drill TUI (`python -m learn`)
- **Self-searchable Vim help documentation:** Run `:help frenchdeck` or `:help frenchdeck-ipa` directly inside Neovim.

## Installation

### Neovim 0.12+ (`vim.pack`)

```lua
vim.pack.add({
  "https://github.com/RobertCrummett/frenchdeck.nvim",
})
```

### `lazy.nvim`

```lua
{ "RobertCrummett/frenchdeck.nvim" }
```

## Documentation

Inside Neovim:

```vim
:help frenchdeck
:help frenchdeck-mappings
:help frenchdeck-ipa
```
