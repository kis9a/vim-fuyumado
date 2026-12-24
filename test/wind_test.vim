execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')

" The wind over the bank: gusts while the hands rest, points carried
" downwind, and crests that wander.
func s:Main() abort
  enew
  call setline(1, repeat(['  let wind = blow(snow, from_the_left) " a line of text'], 6))
  call Fresh('wind', {'layers': ['snow'], 'tempo': 5})
  Fuyumado
  " a bank first
  call Frames(400)
  let d0 = fuyumado#snow#Debug()
  call Check('there is a bank to blow', d0.drift_sum > 20.0, [d0.drift_sum, Info().errors, Info().last_error])
  let g0 = d0.gusts
  let [seen, on_text, most, high] = [0, 0, 0, 0]
  for i in range(1500)
    call Frames(1)
    let sd = fuyumado#snow#Debug()
    let most = max([most, sd.spray])
    for c in sd.spray_cells
      let seen += 1
      if !fuyumado#screen#Open(Info().ctx, c[0], c[1])
        let on_text += 1
      endif
      " no higher than half the bank (the column of a trail is next to it)
      let h = 0.0
      for k in [c[1] - 1, c[1], c[1] + 1]
        let h = get(sd.drift, k, 0.0) > h ? get(sd.drift, k, 0.0) : h
      endfor
      if c[0] < float2nr(floor(Info().ctx.rows - h * 1.5)) - 1
        let high += 1
      endif
    endfor
  endfor
  let d1 = fuyumado#snow#Debug()
  let n = d1.gusts - g0
  " 1500 frames of 0.12 s at tempo 5: 900 s of rest, a gust in 18 - 36 s
  call Note(printf('gusts: %d, points in the air at most: %d, lifted %.1f, landed %.1f, crests moved %.1f columns',
        \ n, most, d1.taken_up, d1.carried, d1.shifted))
  call Check('gusts come while the hands rest, every 18 - 36 s', n >= 16 && n <= 50, n)
  call Check('they lift points that fly', seen > 50 && most <= 120, [seen, most])
  call Check('never on text', on_text == 0, on_text)
  call Check('it skims low, no higher than half the bank', high == 0, high)
  call Check('what is lifted lands again, mostly', d1.carried >= d1.taken_up * 0.7 && d1.taken_up > 1.0, [d1.taken_up, d1.carried])
  call Check('the crests wander downwind', d1.shifted > 3.0, d1.shifted)
  let moved = 0.0
  for c in range(len(d0.drift))
    let moved += abs(d1.drift[c] - d0.drift[c])
  endfor
  call Check('and the bank changes its shape', moved > 5.0, moved)
  call Check('it does not grow higher than it can', d1.drift_max <= 4.0 + 0.001, d1.drift_max)
  call Check('the shape is a phase in 0 .. 2 pi',
        \ empty(filter(copy(d1.shape), 'v:val < 0.0 || v:val > 6.2832')), d1.shape)
  FuyumadoStop!

  " while typing, no wind
  call Fresh('wind-typing', {'layers': ['snow'], 'tempo': 5, 'idle_sec': 100000})
  Fuyumado
  call Frames(1200)
  call Check('no gust while typing', fuyumado#snow#Debug().gusts == 0 && fuyumado#snow#Debug().spray == 0)
  FuyumadoStop!

  " off
  call Fresh('wind-off', {'layers': ['snow'], 'tempo': 5, 'snow_wind': 0})
  Fuyumado
  call Frames(1200)
  call Check('g:fuyumado_snow_wind = 0 turns it off', fuyumado#snow#Debug().gusts == 0 && fuyumado#snow#Debug().shifted == 0.0)
  FuyumadoStop!
endfunc
call Main(function('s:Main'))
