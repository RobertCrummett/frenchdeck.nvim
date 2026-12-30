" Fallback filetype detection for read-only French learning YAML decks.
augroup FrenchDeckFtDetect
  autocmd!
  autocmd BufRead,BufNewFile decks/*/*.yaml,*/decks/*/*.yaml,*\decks\*\*.yaml if &filetype !=# 'frenchdeck' | setlocal filetype=frenchdeck | endif
augroup END
