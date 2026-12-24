execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')
execute 'set rtp+=' . fnameescape(expand('<sfile>:p:h'))

func s:Main() abort
  call Code()
  call Fresh('room', {'layers': ['room'], 'tempo': 5, 'room_hold_sec': 100000})
  Fuyumado
  call Frames(1)
  call Check('dark at first, no points yet', fuyumado#room#Debug().parts <= 1)
  call Frames(25)
  let rd = fuyumado#room#Debug()
  call Check('points appear here and there and drift', rd.parts > 3 && rd.bound == 0 && rd.phase ==# 'flow', rd)
  call Check('many of them have a soft color', rd.tinted * 3 >= rd.parts, rd)
  call UntilPhase('gather')
  call Frames(40)
  let rc = copy(fuyumado#room#Cells('room', {}))
  call Check('points are dots, nothing that could be code',
        \ empty(filter(copy(rc), 'v:val[2] !~# "^[·∙•●°⠁-⣿]$"')), uniq(sort(map(copy(rc), 'v:val[2]'))))
  call UntilPhase('hold')
  call Frames(40)
  let rd = fuyumado#room#Debug()
  call Check('they gather into a picture', rd.phase ==# 'hold' && rd.bound > 20 && rd.settled > 10, rd)
  call Note(printf('a point comes %.1f cells on the average', rd.came))
  call Check('the points come from far, not from where they belong', rd.came > 15.0, rd.came)
  call Check('the picture is made of the items, with the tree first', index(rd.motifs, 'tree') >= 0 &&
        \ empty(filter(copy(rd.motifs), 'index(["tree", "fire", "light", "stars"], v:val) < 0')), rd.motifs)
  let pictures = [string(rd.motifs) . string(rd.boxes)]
  let ctx = Info().ctx
  let g:fuyumado_room_hold_sec = 20
  call fuyumado#room#SetPhase('release', ctx)
  call Check('it comes apart', UntilPhase('flow'))
  let rd = fuyumado#room#Debug()
  call Check('and the points flow again', rd.bound == 0 && rd.cycle == 1, rd)
  for k in range(3)
    call UntilPhase('hold')
    let rd = fuyumado#room#Debug()
    call add(pictures, string(rd.motifs) . string(rd.boxes))
    call UntilPhase('flow')
  endfor
  call Check('the next pictures differ', len(uniq(sort(copy(pictures)))) > 1, pictures)
  call Check('no errors over several cycles', Errors() == 0)
  " started again, the first picture has the tree again (and the count begins anew)
  let cyc0 = fuyumado#room#Debug().cycle
  let seen = 0
  for k in range(4)
    FuyumadoStop!
    Fuyumado
    call UntilPhase('hold')
    let rd = fuyumado#room#Debug()
    let seen += index(rd.motifs, 'tree') >= 0
  endfor
  call Check('each :Fuyumado begins with the tree', seen == 4 && cyc0 > 0, [seen, cyc0])

  for items in [['tree'], ['stars'], [], ['fire'], ['light'], ['hearth'], ['window'], ['nosuch']]
    call Fresh('items' . join(items, ''), {'layers': ['room'], 'tempo': 5, 'room_items': items, 'room_hold_sec': 20})
    Fuyumado
    call Frames(1)
    call Check('items ' . string(items) . ': held', UntilPhase('hold'))
    call Frames(30)
    call Check('items ' . string(items) . ': only those', fuyumado#room#Debug().motifs ==
          \ (items == ['nosuch'] ? [] : items == ['hearth'] ? ['fire'] : items == ['window'] ? ['light'] : items), fuyumado#room#Debug().motifs)
    call Check('items ' . string(items) . ': no errors', Errors() == 0, Info())
  endfor

  " states and events
  call Fresh('state', {'layers': ['room'], 'tempo': 5, 'idle_sec': 1000})
  Fuyumado
  call Frames(1)
  let t0 = fuyumado#room#Debug().phase_t
  call Frames(10)
  let typing = fuyumado#room#Debug().phase_t - t0
  let g:fuyumado_idle_sec = 0
  call Frames(1)
  let t0 = fuyumado#room#Debug().phase_t
  call Frames(10)
  let idle = fuyumado#room#Debug().phase_t - t0
  call Check('it gathers while the hands rest, slowly while typing', idle > typing * 1.5, [idle, typing])
  call UntilPhase('hold')
  call Frames(20)
  let before = fuyumado#room#Debug().bound
  let g:fuyumado_idle_sec = 30
  call fuyumado#Activity()
  let after = fuyumado#room#Debug().bound
  call Check('coming back loosens the picture a little', after < before && after > 0, [after, before])
  let [g:fuyumado_idle_sec, g:fuyumado_away_sec, g:fuyumado_back_sec, g:fuyumado_room_log_sec] = [0, 0, 0, 0]
  call Frames(3)
  call Check('the fire burns down while away', Info().state ==# 'away' && fuyumado#room#Debug().logs < 3, Info().state)
  FuyumadoStop!
  unlet g:fuyumado_away_sec g:fuyumado_room_log_sec g:fuyumado_back_sec
  let g:fuyumado_idle_sec = 30
  " nothing is saved: each :Fuyumado begins from nothing
  Fuyumado
  call Frames(1)
  let rd = fuyumado#room#Debug()
  call Check('a restart begins from nothing', rd.phase ==# 'flow' && rd.bound == 0
        \ && rd.logs == 3 && rd.parts <= 3, rd)
  FuyumadoStop!

  " a stop with its closing: the picture is kept
  call Fresh('outro', {'layers': ['room'], 'tempo': 5, 'room_hold_sec': 100000, 'outro': 1})
  Fuyumado
  call Frames(1)
  call UntilPhase('hold')
  call Frames(30)
  let held = fuyumado#room#Debug()
  FuyumadoStop
  call Frames(50)
  call Check('closed', !Info().running)
  Fuyumado
  call Frames(3)
  call Check('after a stop with its closing it begins from nothing', fuyumado#room#Debug().bound == 0, fuyumado#room#Debug())
  call UntilPhase('hold')
  call Frames(30)
  let held = fuyumado#room#Debug()
  " turned back in the middle of the closing
  FuyumadoStop
  call Frames(10)
  call Check('the closing scatters it', fuyumado#room#Debug().bound == 0)
  Fuyumado
  call Frames(40)
  let rd = fuyumado#room#Debug()
  call Check('turned back, the picture comes together again', rd.bound > held.bound * 9 / 10, [rd.bound, held.bound])
  FuyumadoStop!

  " right after :Fuyumado the hands still count as typing, yet the window
  " fills with points, slowly: a few at first, then more and more
  call Fresh('room-opening', {'layers': ['room'], 'idle_sec': 1000})
  Fuyumado
  call Frames(25)
  let early = fuyumado#room#Debug().parts
  call Frames(50)
  let mid = fuyumado#room#Debug().parts
  call Frames(130)
  let rd = fuyumado#room#Debug()
  call Check('the window fills slowly', early >= 1 && early <= 8 && mid > early && mid < 30
        \ && rd.parts >= 35 && rd.phase ==# 'flow', [early, mid, rd.parts])
  " stopped and begun again, it fills slowly again
  FuyumadoStop!
  Fuyumado
  call Frames(6)
  call Check('begun again, the window fills slowly again', fuyumado#room#Debug().parts <= 3 && Info().errors == 0,
        \ [fuyumado#room#Debug().parts, Info().last_error])
endfunc
call Main(function('s:Main'))
