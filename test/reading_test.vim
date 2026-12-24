execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')

" Scrolling is reading: the hands rest.
func s:Main() abort
  call Code()
  call append('$', map(range(300), '"\t// line " . v:val'))
  normal! gg
  call Fresh('reading', {'idle_sec': 1.0, 'back_sec': 2.0})
  Fuyumado
  call Frames(20)
  call Check('at rest', Info().state ==# 'idle', Info().state)
  for k in ["\<C-d>", "\<C-f>", "\<C-e>\<C-e>\<C-e>", "\<C-b>", 'G', 'gg']
    execute 'normal! ' . k
    doautocmd <nomodeline> CursorMoved
    call Frames(1)
    call Check('scrolling with ' . strtrans(k) . ' is reading', Info().state ==# 'idle', Info().state)
  endfor
  " a move that does not scroll is not
  normal! 3j
  doautocmd <nomodeline> CursorMoved
  call Frames(1)
  call Check('a move within the window is activity', Info().state !=# 'idle', Info().state)
  call Frames(40)
  " nor is what changes the text and scrolls
  call Check('resting again', Info().state ==# 'idle', Info().state)
  normal! ggdd
  execute "normal! \<C-d>"
  doautocmd <nomodeline> CursorMoved
  call Frames(1)
  call Check('a change and a scroll is activity', Info().state !=# 'idle', Info().state)
  call Frames(40)
  " another window that shows another top line is not reading
  split
  doautocmd <nomodeline> CursorMoved
  call Frames(1)
  call Check('going to another window is activity', Info().state !=# 'idle', Info().state)
  close
  call Check('no errors', Errors() == 0)
  FuyumadoStop!
endfunc
call Main(function('s:Main'))
