execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')
execute 'set rtp+=' . fnameescape(expand('<sfile>:p:h'))

func s:Main() abort
  call Code()
  let before = Snapshot()
  call Fresh('tabs', {'tempo': 30})
  Fuyumado
  call Frames(20)
  let first = Info().popups
  tabnew
  call Check('a new tab page: it snows there', !empty(first))
  call Frames(5)
  redraw
  call Check('and points are drawn', len(Points()) > 5, len(Points()))
  FuyumadoStop!
  call Check('stopped in another tab page: nothing here', empty(popup_list()))
  tabfirst
  redraw
  call Check('and nothing in the first one', empty(popup_list()), popup_list())
  call CheckRestored('tabs', before)

  " switching and closing
  call Fresh('tabs2', {'tempo': 30})
  Fuyumado
  for act in ['tabnext', 'tabnew', 'split', 'vsplit', 'wincmd w', 'tabprevious', 'wincmd w', 'only', 'tabclose!', 'tabonly', 'new', 'close', 'bwipeout!']
    silent! execute act
    doautocmd <nomodeline> WinEnter
    let j = Judge()
    call Check(act . ': at once, no point on text', empty(j[1]) && empty(j[2]), j)
    call Frames(5)
    let j = Judge()
    call Check(act . ': points, none on text', j[0] > 0 && empty(j[1]) && empty(j[2]), [j[0], j[1][:2], j[2][:2]])
  endfor
  call Check('no errors', Errors() == 0, Info().last_error)
  FuyumadoStop!
  call Check('nothing left', empty(popup_list()) && empty(prop_type_list()))
endfunc
call Main(function('s:Main'))
