" Colorscheme-adaptive highlighting for the 1-card frenchdeck practice & story buffers.
" Links strictly to standard Neovim highlight groups so it works in any theme.
if exists("b:current_syntax")
  finish
endif

syntax match fcHeader      /^\s*\[[A-Z0-9-]\+\].*$/
syntax match fcRule        /^\s*─\+$/
syntax match fcTask        /^\s*TASK:.*$/
syntax match fcLabel       /^\s*\(Prompt\|Cloze\|Hint\|Pattern\|French\|Spoken\|Written\|IPA\|Source\|Note\|Pronunciation Guide\|Coach\|Feedback\|Your Attempt\|Native pitch\|Your pitch\|Target\|Heard\|Result\|Focus\|Prosody\|FSRS\|Shadowed\|Question\):/
syntax match fcFrenchLine  /^\s*French:\s*\zs.*$/
syntax match fcSpokenLine  /^\s*Spoken:\s*\zs.*$/
syntax match fcHintLine    /^\s*Hint:\s*\zs.*$/
syntax match fcPatternLine /^\s*Pattern:\s*\zs.*$/
syntax match fcIpaLine     /^\s*IPA:\s*\zs.*$/
syntax match fcPitchLine   /^\s*\(Native pitch\|Your pitch\):\s*\zs.*$/
syntax match fcChoice      /^\s*([AB])\s.*$/
syntax match fcPass        /^\s*\[PASS\].*$/
syntax match fcRetry       /^\s*\[RETRY\].*$/
syntax match fcFooter      /^\s*\[Enter\].*$/
syntax match fcKeyLegend   /^\s*\[[a-zA-Z?/ -]\+\]\s.*$/
syntax match fcGuideItem   /^\s*\/[^/]\+\/\s*->.*$/

hi def link fcHeader      Title
hi def link fcRule        Comment
hi def link fcTask        Statement
hi def link fcLabel       Label
hi def link fcFrenchLine  String
hi def link fcSpokenLine  Special
hi def link fcHintLine    Underlined
hi def link fcPatternLine Identifier
hi def link fcIpaLine     Number
hi def link fcPitchLine   Special
hi def link fcChoice      Identifier
hi def link fcPass        DiagnosticOk
hi def link fcRetry       DiagnosticWarn
hi def link fcFooter      Comment
hi def link fcKeyLegend   Comment
hi def link fcGuideItem   Comment

let b:current_syntax = "frenchcard"
