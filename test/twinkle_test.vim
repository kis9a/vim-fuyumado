" g:fuyumado_twinkle: faint stars that twinkle, flakes that catch the light,
" glints on the snow at the bottom.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')

func s:Main() abort
  call Code()
  call Fresh('twinkle', {'twinkle': 1, 'layers': ['stars', 'snow'], 'meteor': 0})
  Fuyumado
  call Frames(100)

  " the faint stars
  let rows = &lines
  let [most, least, hls, flared, high, deep, glinted, flashed, onbank] = [0, 100, {}, 0, 0, 0, 0, 0, 0]
  for i in range(1500)
    call Frames(1)
    let d = fuyumado#stars#Debug()
    let most = max([most, len(d.sky)])
    if i > 300
      let least = min([least, len(d.sky)])
    endif
    for c in d.sky_cells
      let hls[c[3]] = 1
      let high = max([high, c[0]])
      let deep += c[4] != 4
    endfor
    let flared += !empty(filter(copy(d.sky), 'v:val.flare >= 0.0'))
    let s = fuyumado#snow#Debug()
    let flashed += s.flashing > 0
    let glinted += !empty(s.glints)
    if !empty(s.glints)
      let cells = fuyumado#snow#Cells('snow', {})
      for g in s.glints
        let onbank += !empty(filter(copy(cells), {_, v -> v[0] == g[0] && v[1] == g[1] && v[3] =~# '^FuyumadoDrift'}))
      endfor
    endif
  endfor
  let info = Info()
  call Note(printf('stars %d to %d, %d shades; flaring in %d frames; flakes flashing in %d, glints in %d of 1500 frames', least, most, len(hls), flared, flashed, glinted))
  call Check('8 to 20 faint stars', least >= 8 && most <= 20, [least, most])
  call Check('they twinkle: many shades', len(hls) >= 5, len(hls))
  call Check('now and then one flares', flared > 0, flared)
  call Check('in the upper part of the sky', high < rows * 0.5, high)
  call Check('behind everything', deep == 0, deep)
  call Check('flakes catch the light', flashed > 20, flashed)
  call Check('the bank glints', glinted > 50, glinted)
  call Check('the glints sit on the bank', onbank > 50, onbank)
  call Check('no errors', Errors() == 0, Info().last_error)

  " while you type: no glints
  let g:fuyumado_idle_sec = 30
  let [flashed, glinted] = [0, 0]
  for i in range(100)
    call fuyumado#Activity()
    call Frames(1)
    let s = fuyumado#snow#Debug()
    let flashed += s.flashing > 0
    let glinted += !empty(s.glints)
  endfor
  call Check('none while you type', flashed == 0 && glinted == 0, [flashed, glinted])
  FuyumadoStop!

  " text over the sky: the stars go
  call Fresh('twinkle-text', {'twinkle': 1, 'layers': ['stars'], 'meteor': 0})
  let saved = getline(1, '$')
  %delete _
  call setline(1, repeat([repeat('x', 200)], 100))
  normal! gg
  setlocal nowrap
  Fuyumado
  call Frames(300)
  call Check('never on text', empty(fuyumado#stars#Debug().sky_cells), fuyumado#stars#Debug().sky_cells[0 : 2])
  FuyumadoStop!
  %delete _
  call setline(1, saved)
  setlocal wrap

  " off
  call Fresh('twinkle-off', {'layers': ['stars', 'snow'], 'meteor': 0})
  Fuyumado
  let any = 0
  for i in range(600)
    call Frames(1)
    let any += !empty(fuyumado#stars#Debug().sky) || fuyumado#snow#Debug().flashing > 0 || !empty(fuyumado#snow#Debug().glints)
  endfor
  call Check('0 turns it all off', any == 0, any)
  call Check('off: no errors', Errors() == 0, Info().last_error)
  FuyumadoStop!
endfunc

call Main(function('s:Main'))
