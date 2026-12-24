execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')

" While the hands rest, now and then a near flake is seen as a crystal for a
" moment, and falls on as it did.  Not while typing; off with
" g:fuyumado_snow_crystals = 0.
func s:Main() abort
  enew
  call setline(1, repeat(['  let crystal = glimpse(flake) " a line of text'], 6))
  call Fresh('crystal', {'layers': ['snow'], 'tempo': 5})
  Fuyumado
  call Frames(20)
  let [seen, on_text, most] = [0, 0, 0]
  let shapes = {}
  for i in range(1500)
    call Frames(1)
    let sd = fuyumado#snow#Debug()
    let most = max([most, len(sd.crystal_cells)])
    for c in sd.crystal_cells
      let seen += 1
      let shapes[c[2]] = 1
      if !fuyumado#screen#Open(Info().ctx, c[0], c[1])
        let on_text += 1
      endif
    endfor
  endfor
  let n = fuyumado#snow#Debug().crystals
  " 1500 frames of 0.12 s: 180 s, one in about 4 s
  call Note(printf('crystals: %d, cells seen: %d, at most at once: %d', n, seen, most))
  call Check('now and then, about one in four seconds', n >= 20 && n <= 90, n)
  call Check('only for a moment', seen > 0 && seen <= n * 9, [seen, n])
  call Check('one or two at once', most <= 2, most)
  call Check('only ASCII, one cell in any font', keys(shapes) == ['*'], keys(shapes))
  call Check('never on text', on_text == 0, on_text)
  FuyumadoStop!

  " while typing, none
  call Fresh('crystal-typing', {'layers': ['snow'], 'tempo': 5, 'idle_sec': 100000})
  Fuyumado
  call Frames(600)
  call Check('not while typing', fuyumado#snow#Debug().crystals == 0)
  FuyumadoStop!

  " off
  call Fresh('crystal-off', {'layers': ['snow'], 'tempo': 5, 'snow_crystals': 0})
  Fuyumado
  call Frames(600)
  call Check('g:fuyumado_snow_crystals = 0 turns it off', fuyumado#snow#Debug().crystals == 0)
  FuyumadoStop!
  call Check('no errors', empty(Errors()), Errors())
endfunc
call Main(function('s:Main'))
