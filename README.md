# frenchdeck.nvim

100% pure-Lua Neovim plugin for studying offline-first, read-only French YAML decks (`decks/<level>/*.yaml`), tailored to interface cleanly with local RTX 4050 audio/IPA models (Kokoro-82M, Faster-Whisper, Wav2Vec2-IPA) and optional Muse Glimmer 30B coaching.

All deck parsing, FSRS-4.5 scheduling (`data/progress.json`), editable struggle history (`data/struggles.yaml`), accent-tolerant typing/cloze grading, plain-English IPA explanations, starter lexicon, and offline micro-stories run natively in **pure Lua (<2ms, zero Python wait)**. The background Python worker is called **only asynchronously** for external audio, speech/IPA, and LLM models.

## Quick Start

Open Neovim in your French repo and launch a clean, **1-card-at-a-time Duolingo-style practice buffer** (zero YAML clutter):

```vim
:FrenchPractice        " Interleaved daily session (recommended)
:FrenchPractice a1     " Practice your active A1 lesson
:FrenchStory a1        " Graded i+1 micro-story with audio & comprehension Qs
:FrenchAudioPack       " Export hands-free WAV drill track for walking/commuting
:FrenchUnits           " Pick any A1 -> C2 lesson
```

Inside the practice buffer: a persistent background worker keeps Kokoro TTS, SQLite, and decks hot in memory and pre-caches upcoming cards for instant audio playback. Only the 3–4 context-relevant keys appear in the footer (press `?` for all commands, `<Esc>` to stop audio, `<Enter>` for the current card's exercise, `<Tab>`/`<S-Tab>` to flip cards, `q` to quit).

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
