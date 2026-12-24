execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')
execute 'set rtp+=' . fnameescape(expand('<sfile>:p:h'))

func s:Main() abort
  call Code()
  call Fresh('popups', {'tempo': 30})
  Fuyumado
  call Frames(20)
  redraw
  call Check('points', len(Points()) > 10)
  " another plugin closes every popup
  call popup_clear(1)
  call Frames(2)
  redraw
  call Check('after popup_clear() they come back', len(Points()) > 10 && Errors() == 0, [len(Points()), Errors()])
  for id in Info().popups[:3]
    call popup_close(id)
  endfor
  call popup_clear()
  call Frames(2)
  call Check('after popup_close(), too', len(Points()) > 10 && Errors() == 0)

  " popups of others are never drawn over
  for z in [10, 20, 39, 50, 100]
    let id = popup_create(repeat(['            '], 12), {'line': 8, 'col': 30, 'zindex': z, 'minwidth': 40})
    call Frames(3)
    redraw
    let p = popup_getpos(id)
    let over = filter(Points(), {_, q -> q[0] >= p.line && q[0] < p.line + p.height && q[1] >= p.col && q[1] < p.col + p.width})
    call Check('a popup with zindex ' . z . ' is not covered', empty(over), over)
    call popup_close(id)
  endfor

  " a popup far above the window it runs in (a split at the bottom)
  FuyumadoStop!
  only
  new
  wincmd j
  resize 8
  call Fresh('popups-far', {'tempo': 30})
  let e0 = Errors()
  let id = popup_create('a note at the top', {'line': 1, 'col': 5, 'zindex': 300})
  Fuyumado
  call Frames(10)
  call Check('a popup far above the window does not fail it', Info().running && Errors() == e0 && Info().errors == 0,
        \ [Info().errors, Info().last_error])
  call popup_close(id)
  FuyumadoStop!
  only

  " a cell that moves as far as another moves back is drawn again
  FuyumadoStop!
  call fuyumado#Register('given', 'bad', 30)
  call Fresh('given', {'layers': ['given']})
  let g:bad_cells = [[20, 10, '•', 'Special', 1], [20, 30, '•', 'Special', 1]]
  Fuyumado
  call Frames(1)
  let g:bad_cells = [[20, 11, '•', 'Special', 1], [20, 29, '•', 'Special', 1]]
  call Frames(1)
  let x = map(filter(Points(), 'v:val[0] == 21'), 'v:val[1] - 5')
  call Check('two cells that move toward each other are drawn again', x == [11, 29], x)

  " a text property type of somebody else is not ours to delete
  FuyumadoStop!
  call prop_type_add('fuyumado_ov_FuyumadoSnow0', {'highlight': 'Error'})
  call Fresh('types')
  Fuyumado
  call Frames(5)
  FuyumadoStop!
  call Check('a text property type that was there stays', prop_type_list() == ['fuyumado_ov_FuyumadoSnow0'], prop_type_list())
  call prop_type_delete('fuyumado_ov_FuyumadoSnow0')
endfunc
call Main(function('s:Main'))
