# frenchdeck.nvim

Lightweight, Neovim-native plugin for studying offline-first, read-only French YAML decks (`decks/<level>/*.yaml`).

Open any deck in your regular Neovim (or run `:FrenchUnits`) and tab through cards with colorscheme-native syntax highlighting, inline FSRS progress badges, auto-graded typing/speaking drills, offline Wiktionary lookup, and plain-English IPA pronunciation guidance.

## Features

- **Simple, colorscheme-native highlighting:** Links strictly to standard Neovim groups (`hi def link`), so it looks clean in any theme.
- **No manual 1–4 self-rating required:**
  - `<leader>ft` (`:FrenchDeckDrill`) — Type/cloze drill that auto-grades & logs your FSRS interval.
  - `<leader>fv` (`:FrenchDeckSpeakCheck`) — Speak aloud for local Wav2Vec2 IPA check & auto-logged FSRS progress.
  - `<leader>fy` / `<leader>fx` — Quick "Got it" / "Practice again" when reading or listening.
  - `<leader>fc` — Complete the whole deck/unit and unlock the next CEFR tier.
  - `<leader>fu` — Undo last logged review.
- **Editable, portable struggle history (`data/struggles.yaml`):** Missed drills, weak phonemes, and `<leader>fx` retries are automatically logged to plain-text YAML (preserving your personal notes) and fed into Glimmer coaching. Open anytime with `<leader>fh` / `:FrenchStruggles`.
- **Inline progress badges:** Subtle `[new]`, `[due]`, `[ok 4d]` virtual text right on each `- id:` line.
- **Natural card flipping & audio:** `<Tab>` / `<S-Tab>` (and `]]` / `[[`), `<leader>fr` / `<leader>fs` (`1.0x` / `0.72x` French TTS), `<leader>fi` (plain-English IPA), `<leader>fw` (offline Wiktionary), `<leader>fg` (Glimmer coach), `<leader>fn` (sidecar notes).
- **Self-searchable Neovim docs:** `:help frenchdeck`, `:help frenchdeck-progress`, `:help frenchdeck-ipa`.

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
