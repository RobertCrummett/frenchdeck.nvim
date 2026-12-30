" Simple, colorscheme-adaptive syntax highlighting for French YAML decks.
" Uses only standard Neovim highlight groups so it looks natural in any theme.
if exists("b:current_syntax")
  finish
endif

syntax match fdComment /^\s*#.*$/

" Card boundary (- id: ...)
syntax match fdCardMarker /^-\s\+id:/ nextgroup=fdCardId skipwhite
syntax match fdCardId /.*$/ contained

" Metadata
syntax match fdMetaKey /^\s*\(unit\|cefr\|type\):/ nextgroup=fdMetaVal skipwhite
syntax match fdMetaVal /.*$/ contained

" English gloss
syntax match fdEnKey /^\s*en:/ nextgroup=fdEnVal skipwhite
syntax match fdEnVal /.*$/ contained

" Written standard French
syntax match fdFrWrittenKey /^\s*fr_written:/ nextgroup=fdFrWrittenVal skipwhite
syntax match fdFrWrittenVal /.*$/ contained

" Spoken colloquial French
syntax match fdFrSpokenKey /^\s*fr_spoken:/ nextgroup=fdFrSpokenVal skipwhite
syntax match fdFrSpokenVal /.*$/ contained
syntax match fdNullVal /\<null\>/ contained containedin=fdFrSpokenVal

" Scientific IPA pronunciation
syntax match fdIpaKey /^\s*ipa_\(written\|spoken\):/ nextgroup=fdIpaVal skipwhite
syntax match fdIpaVal /.*$/ contained

" Cloze target
syntax match fdClozeKey /^\s*cloze_answer:/ nextgroup=fdClozeVal skipwhite
syntax match fdClozeVal /.*$/ contained

" Usage & cultural notes
syntax match fdNoteKey /^\s*notes:/ nextgroup=fdNoteVal skipwhite
syntax match fdNoteVal /.*$/ contained

" Historical / cultural source block
syntax match fdSourceKey /^\s*\(source\|kind\|title\|author\|year\):/ nextgroup=fdSourceVal skipwhite
syntax match fdSourceVal /.*$/ contained

" Link exclusively to standard highlight groups for universal colorscheme harmony
hi def link fdComment       Comment
hi def link fdCardMarker    Title
hi def link fdCardId        Identifier
hi def link fdMetaKey       Label
hi def link fdMetaVal       Constant

hi def link fdEnKey         Keyword
hi def link fdEnVal         Normal

hi def link fdFrWrittenKey  Type
hi def link fdFrWrittenVal  String

hi def link fdFrSpokenKey   PreProc
hi def link fdFrSpokenVal   Special
hi def link fdNullVal       Comment

hi def link fdIpaKey        Label
hi def link fdIpaVal        Number

hi def link fdClozeKey      Label
hi def link fdClozeVal      Underlined

hi def link fdNoteKey       Comment
hi def link fdNoteVal       Comment

hi def link fdSourceKey     Statement
hi def link fdSourceVal     Function

let b:current_syntax = "frenchdeck"
