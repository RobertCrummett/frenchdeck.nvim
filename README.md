# frenchdeck.nvim

Lightweight, Neovim-native plugin for studying offline-first, read-only French YAML decks (`decks/<level>/*.yaml`).

Open any deck in your regular Neovim (or run `:FrenchUnits`) and tab through cards with colorscheme-native syntax highlighting, inline FSRS progress badges, auto-graded typing/speaking drills, offline Wiktionary lookup, and plain-English IPA pronunciation guidance.

## Quick Start

Open Neovim in your French repo and launch a clean, **1-card-at-a-time Duolingo-style practice buffer** (zero YAML clutter):

```vim
:FrenchPractice        " Interleaved daily session (recommended)
:FrenchPractice a1     " Practice your active A1 lesson
:FrenchStory a1        " Graded i+1 micro-story with audio & comprehension Qs
:FrenchAudioPack       " Export hands-free WAV drill track for walking/commuting
:FrenchUnits           " Pick any A1 -> C2 lesson
```

Inside the practice buffer: `<Enter>` runs the card's exercise, `H` gives progressive hints, `<Space>` reveals, `<Tab>`/`<S-Tab>` flips cards, `r`/`s`/`R` plays French audio (`1.0x`/`0.72x`/HVPT multi-voice), `v`/`S` checks speech/shadowing with visual pitch contours, `A` plays A/B self-replay (Native → Yours → Native), `p` writes your own sentence, `i` explains IPA in plain English, `w` looks up words offline, `?` toggles the full key legend, and `q` quits.

## Features

- **Simple, colorscheme-native highlighting:** Links strictly to standard Neovim groups (`hi def link`), so it looks clean in any theme.
- **Evidence-based SLA built in (defeats rote quote memorization):**
  - `:FrenchDaily` — Generates & opens an **interleaved daily session** shuffling struggles, due FSRS reviews, minimal pairs, and rotated variants across all unlocked units.
  - `<leader>ft` / `<leader>fT` — **Variable practice** type/cloze drills (rotates through everyday `variants:` offline, or synthesizes a brand-new sentence via Glimmer when online).
  - `<leader>fe` (`:FrenchEar`) — Blind **minimal-pair ear training** (`/y/` vs `/u/`, nasals, liaisons, tenses).
  - `<leader>fS` (`:FrenchShadow`) — **Shadowing loop** (`0.72x` slow → `1.0x` native → record & IPA/prosody check).
  - `<leader>fp` (`:FrenchProduce`) — **Pushed output** (write your own original French sentence for the card's `pattern:`; critiqued by Glimmer when online).
  - `<leader>fv` (`:FrenchDeckSpeakCheck`) — Speak aloud for local Wav2Vec2 IPA check & auto-logged FSRS progress.
  - `<leader>fy` / `<leader>fx` / `<leader>fc` / `<leader>fu` — Quick Pass, Practice Again, Complete Deck, and Undo.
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
