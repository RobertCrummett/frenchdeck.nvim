# frenchdeck.nvim

100% pure-Lua Neovim plugin for studying offline-first, read-only French YAML decks (`decks/<level>/*.yaml`), tailored to interface cleanly with local RTX 4050 audio/IPA models (Kokoro-82M, Faster-Whisper, Wav2Vec2-IPA) and optional Muse Glimmer 30B coaching.

All deck parsing, FSRS-4.5 scheduling (`data/progress.json`), editable struggle history (`data/struggles.yaml`), accent-tolerant typing/cloze grading, plain-English IPA explanations, starter lexicon, and offline micro-stories run natively in **pure Lua (<2ms, zero Python wait)**. The background Python worker is called **only asynchronously** for external audio, speech/IPA, and LLM models.

## Quick Start

Open Neovim in your course repo and launch the **Global Course Map** or a **1-card-at-a-time practice buffer** (zero YAML clutter):

```vim
:CourseMap             " Global Course Map & Navigation Hub (:FrenchMap)
:FrenchPractice        " Interleaved daily session (:CoursePractice)
:FrenchPractice a1     " Practice your active A1 lesson
:FrenchStory a1        " Graded i+1 micro-story with audio & comprehension Qs
:CourseSwitch          " Switch language or dialect pack (e.g. fr-paris vs fr-ca)
:FrenchAudioPack       " Export hands-free WAV drill track for walking/commuting
```

When you finish the last card of a lesson and press `<Enter>` (or press `C` to complete a lesson), `frenchdeck.nvim` transitions straight to the **Course Map** with a completion banner and places your cursor directly on the **next unlocked lesson** so pressing `<Enter>` starts Lesson 2 immediately. Press `m` anytime during practice to view the Course Map.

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
- **LaTeX-style French accents (`lmap`):** Automatically enabled in practice, story, deck, note, and struggle buffers (toggle with `<C-^>` or `:FrenchAccents`).
- **Self-searchable Neovim docs:** `:help frenchdeck`, `:help frenchdeck-accents`, `:help frenchdeck-digraphs`, `:help frenchdeck-progress`, `:help frenchdeck-ipa`.

## Typing French Accents (`lmap` & Neovim Digraphs)

Every LaTeX `lmap` sequence expands immediately mid-word in both Insert mode and `:FrenchPractice` prompts, shown alongside its built-in Neovim `<C-k>` digraph equivalent (`:h digraphs`):

| Accent / Character | LaTeX (`lmap`) | Neovim Digraph (`<C-k>...`) | Example (`lmap`) |
|---|---|---|---|
| Acute: `é` `É` | `\'e` `\'E` | `<C-k>e'` `<C-k>E'` | `caf\'e` → `café` |
| Grave: `à` `è` `ù` (+ caps) | `` \`a `` `` \`e `` `` \`u `` | `<C-k>a!` `<C-k>e!` `<C-k>u!` | `` tr\`es bien `` → `très bien` |
| Circumflex: `â` `ê` `î` `ô` `û` (+ caps) | `\^a` `\^e` `\^i` `\^o` `\^u` | `<C-k>a>` `<C-k>e>` `<C-k>i>` `<C-k>o>` `<C-k>u>` | `\^etre` → `être` |
| Diaeresis: `ë` `ï` `ü` `ÿ` (+ caps) | `\"e` `\"i` `\"u` `\"y` | `<C-k>e:` `<C-k>i:` `<C-k>u:` `<C-k>y:` | `No\"el` → `Noël` |
| Cedilla: `ç` `Ç` | `\cc`, `\,c`, or `\c{c}` | `<C-k>c,` `<C-k>C,` | `Comment \cca va ?` → `Comment ça va ?` |
| Ligatures: `œ` `Œ` `æ` `Æ` | `\oe` `\OE` `\ae` `\AE` | `<C-k>oe` `<C-k>OE` `<C-k>ae` `<C-k>AE` | `c\oeur` → `cœur` |
| Guillemets: `«` `»` | `\<<` `\>>` | `<C-k><<` `<C-k>>>` | `\<<oui\>>` → `«oui»` |

*(Capital digraphs use the uppercase letter, e.g. `<C-k>E!`, `<C-k>A>`, `<C-k>I:`. Type `\\` for a literal backslash.)*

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
