execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')
execute 'set rtp+=' . fnameescape(expand('<sfile>:p:h'))

func s:Sum(xs) abort
  return empty(a:xs) ? 0.0 : eval(join(a:xs, '+')) * 1.0
endfunc

func s:Dots(cell) abort
  return count(printf('%b', char2nr(a:cell[2]) - 0x2800), '1')
endfunc

func s:Main() abort
  call Code()
  " at the real speed
  call Fresh('snow', {'layers': ['snow'], 'tempo': 1})
  Fuyumado
  call Frames(1)
  let early = fuyumado#snow#Debug().flakes
  let rows0 = map(copy(fuyumado#snow#Cells('snow', {})), 'v:val[0]')
  call Check('it is already snowing at the first frame', early >= 20, early)
  call Check('spread over the whole window, not waiting at the top', !empty(filter(copy(rows0), 'v:val >= 10')), rows0)
  call Frames(300)
  let sd = fuyumado#snow#Debug()
  let sc = copy(fuyumado#snow#Cells('snow', {}))
  call Check('then a little more', sd.flakes > early && sd.flakes <= 360, [sd.flakes, early])
  call Check('over the whole window, not one side',
        \ !empty(filter(copy(sc), 'v:val[1] < 30')) && !empty(filter(copy(sc), 'v:val[1] >= 40')))
  call Check('from the top down', !empty(filter(copy(sc), 'v:val[0] < 8')) && !empty(filter(copy(sc), 'v:val[0] >= 12')))
  call Check('near flakes are bigger and faster than far ones',
        \ sd.born[0] > 0 && sd.born[2] > 0 && sd.born_speeds[2] > sd.born_speeds[1] && sd.born_speeds[1] > sd.born_speeds[0]
        \ && len(sd.glyphs) >= 2, sd)
  let idle = sd.flakes

  " the bank: a row in 30 seconds of rest, then slower, to two and more
  enew
  call Fresh('grow', {'layers': ['snow'], 'tempo': 1})
  Fuyumado
  call Frames(1)
  let grown = []
  for i in range(10)
    call Frames(125)
    let d = fuyumado#snow#Debug()
    call add(grown, d.drift_sum / len(d.drift))
  endfor
  call Note('drift, rows on average every 15 s of rest: ' . join(map(copy(grown), 'printf("%.2f", v:val)')))
  call Check('drift: a row in 30 seconds', grown[1] > 0.85 && grown[1] < 1.15 && grown[0] > 0.35 && grown[0] < 0.65, grown)
  call Check('drift: two rows and more', grown[9] >= 2.0, grown)
  call Code()
  call Fresh('bank', {'layers': ['snow'], 'tempo': 1})
  Fuyumado
  call Frames(1)

  " its shape
  let g:fuyumado_tempo = 4
  call Frames(700)
  let sd = fuyumado#snow#Debug()
  let rows = winheight(0)
  let bank = filter(copy(fuyumado#snow#Cells('snow', {})), 'v:val[4] == 65')
  call Check('drift: snow piles up at the bottom while idle', sd.drift_max > 0.3 && !empty(bank), sd.drift_max)
  call Check('drift: no higher than four rows', sd.drift_max <= 4.0 && empty(filter(copy(bank), {_, c -> c[0] < rows - 5})), sd.drift_max)
  call Check('drift: low in places, high in others (1.8 - 4 rows)', sd.drift_max - sd.drift_min >= 1.2, [sd.drift_min, sd.drift_max])
  let steps = filter(range(len(sd.drift) - 1), {_, i -> abs(sd.drift[i] - sd.drift[i + 1]) >= 1.0})
  call Check('drift: no cliffs between neighbours', empty(steps), steps)
  call Check('drift: crests and hollows, not flat', sd.drift_max - sd.drift_min > 0.8, [sd.drift_max, sd.drift_min])
  call Check('drift: made of braille dots only', empty(filter(copy(bank), 'v:val[2] !~# "^[⠁-⣿]$"')))
  let high = filter(copy(bank), {_, c -> c[0] == rows - 2})
  let low = filter(copy(bank), {_, c -> c[0] == rows - 1})
  call Check('drift: it grows into a second row', len(high) >= 5, len(high))
  let open = len(filter(range(len(sd.drift)), {_, c -> fuyumado#Open(Info().ctx, rows - 1, c)}))
  call Check('drift: no large holes in it', len(low) > 0.6 * open, [len(low), open])
  let shade = {}
  for c in bank
    let shade[c[0] . ',' . c[1]] = str2nr(c[3][-1:])
  endfor
  let upside = filter(copy(bank), {_, c -> get(shade, (c[0] - 1) . ',' . c[1], 0) > str2nr(c[3][-1:]) + 1})
  call Check('drift: the white is on the surface, not below', empty(upside), upside[:3])
  let deep = filter(copy(bank), 'v:val[3] =~ "[23]$"')
  let mean = s:Sum(map(copy(deep), 's:Dots(v:val)')) * 1.0 / len(deep)
  " (sparse and dark below the surface: one or two dots in a cell)
  call Check('drift: below it is sparse, not hollow nor a grid of full cells', mean >= 1.0 && mean <= 2.0 && len(deep) > 10, [mean, len(deep)])
  call Check('drift: not one repeated glyph', len(uniq(sort(map(copy(bank), 'v:val[2]')))) >= 5)

  " a window of another width: it has a bank of its own
  let shape = sd.drift
  vsplit
  vertical resize 16
  call Frames(1)
  only
  redraw
  call Frames(1)
  let back = fuyumado#snow#Debug().drift
  call Check('drift: another width does not squash it', len(uniq(sort(map(copy(back), 'printf("%.2f", v:val)')))) > 40
        \ && len(back) == len(shape), len(uniq(sort(map(copy(back), 'printf("%.2f", v:val)')))))

  " typing: thinner, and not on the line being typed
  let g:fuyumado_tempo = 1
  let before = fuyumado#snow#Debug().drift_sum
  let g:fuyumado_idle_sec = 3000
  call cursor(5, 1)
  call fuyumado#Activity()
  call Frames(300)
  let crow = winline() - 1
  let sc = copy(fuyumado#snow#Cells('snow', {}))
  call Check('thinner while typing', fuyumado#snow#Debug().flakes < idle, [fuyumado#snow#Debug().flakes, idle])
  call Check('none on the typing line and the lines next to it',
        \ empty(filter(copy(sc), {_, c -> abs(c[0] - crow) <= 1 && c[4] == 20})))
  let after = fuyumado#snow#Debug().drift_sum
  call Check('drift: it hardly grows while typing', after <= before * 1.1 + 1.0, [after, before])
  let kept = fuyumado#snow#Debug().drift_sum
  FuyumadoStop

  " opened again: nothing is saved, the bank begins from nothing
  Fuyumado
  call Frames(2)
  let sd = fuyumado#snow#Debug()
  call Check('drift: opened again, it begins from nothing', sd.drift_sum < kept * 0.05, [sd.drift_sum, kept])
  FuyumadoStop!
  call Fresh('snow-new', {'layers': ['snow']})
  Fuyumado
  call Frames(2)
  call Check('drift: the first time, it starts from nothing', fuyumado#snow#Debug().drift_sum < kept * 0.1)
  FuyumadoStop
endfunc

call Main(function('s:Main'))
