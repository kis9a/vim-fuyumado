execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')

" What the review of the looks found: the picture keeps off the cursor while
" you type, no hollow rings or big bulbs, a quiet bank, a fire not buried.
func s:Main() abort
  " a tree, then you type on a line through it
  enew!
  call setline(1, repeat(['x'], &lines - 4))
  call Fresh('art-tree', {'layers': ['snow', 'room'], 'tempo': 5, 'room_hold_sec': 100000, 'room_items': ['tree']})
  Fuyumado
  call Check('the tree is held', UntilPhase('hold'), [fuyumado#room#Debug().phase, Info().errors, Info().last_error])
  call Frames(100)
  let box = fuyumado#room#Debug().boxes[0]
  let cells = fuyumado#room#Cells('room', Info().ctx)
  let big = filter(copy(cells), 'v:val[2] ==# "●"')
  " (many fonts draw ● wider than a cell, and the terminal cuts it in half)
  call Check('no ●, not even the star on the top', empty(big), len(big))
  let row = box[0] + box[2] / 2
  let ctx = Info().ctx
  call Check('the tree has points on the line it will be typed on',
        \ !empty(filter(copy(cells), {_, c -> abs(c[0] - row) <= 1})), [row, box])
  let g:fuyumado_idle_sec = 100000
  execute 'normal! ' . (row + 1) . 'G'
  call fuyumado#Activity()
  call Frames(2)
  let ctx = Info().ctx
  let near = filter(copy(fuyumado#room#Cells('room', ctx)), {_, c -> abs(c[0] - ctx.crow) <= 1})
  call Check('typing: no point of the picture by the cursor', ctx.crow == row && empty(near), [ctx.state, ctx.crow, row, near[:3]])
  call Check('but the rest of it stays', len(fuyumado#room#Cells('room', ctx)) > len(cells) / 2, len(fuyumado#room#Cells('room', ctx)))
  FuyumadoStop!

  " no hollow rings among the flakes, in the air or in the swarm
  enew!
  call Fresh('art-flakes', {'layers': ['snow', 'room'], 'tempo': 5})
  Fuyumado
  let seen = {}
  for i in range(60)
    call Frames(5)
    for c in fuyumado#snow#Cells('snow', Info().ctx) + fuyumado#room#Cells('room', Info().ctx)
      let seen[c[2]] = 1
    endfor
  endfor
  call Check('no "°"', !has_key(seen, '°'), keys(seen))
  FuyumadoStop!

  " a fire: the snow under it is a row lower than it stood on
  enew!
  call Fresh('art-fire', {'layers': ['snow', 'room'], 'tempo': 5, 'room_hold_sec': 100000, 'room_items': ['fire']})
  Fuyumado
  call UntilPhase('hold')
  call Frames(300)
  let rd = fuyumado#room#Debug()
  let sd = fuyumado#snow#Debug()
  let i = index(rd.motifs, 'fire')
  if i >= 0 && !empty(rd.grounds)
    let [c0, c1, g] = rd.grounds[0]
    let mid = (c0 + c1) / 2
    let foot = reduce(range(mid - 1, mid + 1), {a, c -> get(sd.drift, c, 0.0) > a ? get(sd.drift, c, 0.0) : a}, 0.0)
    let bottom = rd.boxes[i][0] + rd.boxes[i][2] - 1
    call Check('under the fire the snow has melted below where it stands',
          \ foot <= g + 0.2 && bottom < Info().ctx.rows - g - 1, [foot, g, bottom, Info().ctx.rows])
  else
    call Check('a fire stands on the snow', 0, rd)
  endif
  FuyumadoStop!

  " about one flake in twenty hesitates: nearly stops, or rises a little
  enew!
  call Fresh('art-hesitate', {'layers': ['snow'], 'tempo': 5})
  Fuyumado
  let [all, hes, slowed, rising] = [0, 0, 0, 0]
  for i in range(200)
    call Frames(1)
    let sd = fuyumado#snow#Debug()
    let [all, hes, slowed, rising] = [all + sd.flakes, hes + sd.hesitant, slowed + sd.slowed, rising + sd.rising]
  endfor
  call Note(printf('hesitate: %.1f%% of the flakes, %.1f%% slowed, %.1f%% rising', 100.0 * hes / all, 100.0 * slowed / all, 100.0 * rising / all))
  call Check('about one flake in twenty hesitates', hes * 1.0 / all > 0.025 && hes * 1.0 / all < 0.08, [hes, all])
  call Check('some of them nearly stop, a few rise', slowed > 0 && rising > 0 && slowed < hes, [slowed, rising, hes])
  FuyumadoStop!

  " shooting stars, on a clock of the test's own
  call Fresh('art-stars', {'layers': ['stars'], 'meteor_interval': [2, 4]})
  Fuyumado
  let mc = {'rows': 24, 'cols': 100, 'spans': repeat([[0, 0]], 24),
        \ 'excl': [20, 21, 22], 'state': 'idle', 'stopping': v:false, 'now': 0.0, 't': 0.0, 'frame': 0}
  call fuyumado#stars#Init('stars', mc)
  let ways = []
  let seen_at = {}
  let by_back = {}
  for i in range(6000)
    let mc.now += 0.1
    call fuyumado#stars#Update('stars', mc)
    let fl = fuyumado#stars#Debug().flying
    for m in fl
      if !has_key(seen_at, string(m.at))
        let seen_at[string(m.at)] = 1
        call add(ways, m.way)
      endif
    endfor
    " the brightness by how far behind the head, with one star alone in flight
    if len(fl) == 1 && mc.now < fl[0].at + fl[0].dur * 0.8 && mc.now > fl[0].at + fl[0].dur * 0.4
      let idx = {}
      for k in range(len(fl[0].way))
        let idx[fl[0].way[k][0] * 1000 + fl[0].way[k][1]] = k
      endfor
      let cs = fuyumado#stars#Cells('stars', mc)
      let ks = filter(map(copy(cs), {_, c -> get(idx, c[0] * 1000 + c[1], -1)}), 'v:val >= 0')
      if !empty(ks)
        let head = max(ks)
        for c in cs
          let k = get(idx, c[0] * 1000 + c[1], -1)
          if k >= 0 && head - k <= 8
            let fg = get(hlget(c[3])[0], 'guifg', '#000000')
            let by_back[head - k] = get(by_back, head - k, []) + [fuyumado#color#Contrast(fg, '#0b1026')]
          endif
        endfor
      endif
    endif
  endfor
  let Mean = {xs -> empty(xs) ? 0.0 : eval(join(xs, '+')) / len(xs)}
  let m = map(range(9), {_, b -> Mean(get(by_back, b, []))})
  call Note('tail by how far behind the head: ' . join(map(copy(m), 'printf("%.1f", v:val)'), ' '))
  call Check('the two behind the head are bright, then a step down to the tail',
        \ m[1] > 0.0 && m[2] > m[3] * 1.3 && Mean(m[1:2]) > Mean(m[3:8]) * 1.4, m)
  " one after the other not on the same way
  let shared = []
  for k in range(1, len(ways) - 1)
    let near = {}
    for p in ways[k - 1]
      for dr in range(-2, 2)
        for dc in range(-4, 4)
          let near[(p[0] + dr) * 4096 + p[1] + dc] = 1
        endfor
      endfor
    endfor
    call add(shared, len(filter(copy(ways[k]), {_, p -> has_key(near, p[0] * 4096 + p[1])})) * 1.0 / max([1, len(ways[k])]))
  endfor
  call Note(printf('%d stars, near the way of the one before: %.2f of a way on average', len(ways), Mean(shared)))
  call Check('a star does not take the way of the one before', len(ways) > 50 && Mean(shared) < 0.15, [len(ways), Mean(shared)])
  FuyumadoStop!

  " a picture rather not where the last two were
  enew!
  call Fresh('art-place', {'layers': ['room'], 'room_items': ['tree']})
  Fuyumado
  call Frames(2)
  let boxes = []
  for i in range(40)
    let mo = fuyumado#picture#Compose(Info().ctx, v:false, 300)[0]
    call add(boxes, mo[0].box)
  endfor
  let shares = []
  for k in range(1, len(boxes) - 1)
    let [a, b] = [boxes[k], boxes[k - 1]]
    let h = min([a[0] + a[2], b[0] + b[2]]) - max([a[0], b[0]])
    let w = min([a[1] + a[3], b[1] + b[3]]) - max([a[1], b[1]])
    call add(shares, h > 0 && w > 0 ? h * w * 1.0 / (a[2] * a[3]) : 0.0)
  endfor
  call Note(printf('a picture on the place of the one before: %.2f of it on average', Mean(shares)))
  call Check('a picture is not where the one before was', Mean(shares) < 0.3, shares)
  FuyumadoStop!
endfunc
call Main(function('s:Main'))
