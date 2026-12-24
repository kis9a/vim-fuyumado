execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')

" A fire, a light or the moon lights the snow round it: amber near a fire or
" a light, silver near the moon; away from them the snow is as it was, and
" when the picture has gone, so has the light.
func s:Lit(cells, name) abort
  return filter(copy(a:cells), 'v:val[3] =~# "' . a:name . '[12]$"')
endfunc

func s:Main() abort
  enew
  for [item, name] in [['fire', 'Warm'], ['light', 'Warm'], ['stars', 'Moon']]
    let found = 0
    let some = 0
    for seed in range(1, 4)
      call Fresh('lit', {'layers': ['snow', 'room'], 'tempo': 5, 'room_items': [item], 'room_hold_sec': 100000}, seed)
      Fuyumado
      call UntilPhase('hold')
      call Frames(150)
      let lights = fuyumado#snow#Debug().lights
      if empty(lights)
        FuyumadoStop!
        continue
      endif
      let found += 1
      call Check(item . ': its light is ' . name, empty(filter(copy(lights), 'v:val.kind !=# name')), lights)
      let cells = fuyumado#snow#Cells('snow', Info().ctx)
      let lit = s:Lit(cells, name)
      call Note(item . ' lit ' . len(lit) . ' of ' . len(cells) . ' ' . string(lights))
      let some += len(lit) > 0
      call Check(item . ': most of the snow is not', len(lit) * 3 < len(cells), [len(lit), len(cells)])
      " every lit cell is near a light
      let far = 0
      for c in lit
        let near = 0
        for L in lights
          let dy = (c[0] + 0.5 - L.y) / L.ry
          let dx = (c[1] - L.x) / L.rx
          let near = near || dx * dx + dy * dy < 1.2
        endfor
        let far += !near
      endfor
      call Check(item . ': lit only near its light', far == 0, far)
      FuyumadoStop!
    endfor
    call Check(item . ': found its light', found >= 2, found)
    " (a light stands in the air: whether a flake is near it is luck)
    call Check(item . ': it lit some snow', item ==# 'light' ? some >= 1 : some * 4 >= found * 3, [some, found])
  endfor
  " when the picture comes apart, its light goes too
  call Fresh('lit', {'layers': ['snow', 'room'], 'tempo': 5, 'room_items': ['fire'], 'room_hold_sec': 3}, 1)
  Fuyumado
  call UntilPhase('hold')
  call Frames(2)
  call Check('a fire lights the snow', !empty(fuyumado#snow#Debug().lights))
  call UntilPhase('flow')
  call Frames(5)
  call Check('the light goes with the picture', empty(fuyumado#snow#Debug().lights), fuyumado#snow#Debug().lights)
  call Check('no errors', empty(Errors()), Errors())
endfunc
call Main(function('s:Main'))
