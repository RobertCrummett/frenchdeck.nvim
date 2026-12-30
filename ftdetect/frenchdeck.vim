" Fallback filetype detection for read-only French learning YAML decks & daily sessions.
augroup FrenchDeckFtDetect
  autocmd!
  autocmd BufRead,BufNewFile decks/*/*.yaml,*/decks/*/*.yaml,*\decks\*\*.yaml,data/daily_session.yaml,*/data/daily_session.yaml,*\data\daily_session.yaml if &filetype !=# 'frenchdeck' | setlocal filetype=frenchdeck | endif
augroup END
