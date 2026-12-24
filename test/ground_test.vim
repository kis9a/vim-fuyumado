execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')

" A tree stands on the snow: its foot a row into it, on a crest or in a
" hollow, and the snow does not bury it while it stands.
func s:Main() abort
  let [ok, buried, n, well] = [0, 0, 0, 0]
  for seed in range(1, 6)
    enew
    call Fresh('ground', {'layers': ['snow', 'room'], 'tempo': 5, 'room_hold_sec': 100000, 'room_items': ['tree']}, seed)
    Fuyumado
    " a high bank first, then a new picture on it
    call UntilPhase('hold')
    call Frames(500)
    call fuyumado#room#SetPhase('release', Info().ctx)
    call UntilPhase('hold')
    call Frames(300)
    let rd = fuyumado#room#Debug()
    let sd = fuyumado#snow#Debug()
    let rows = Info().ctx.rows
    if empty(rd.grounds)
      continue
    endif
    let n += 1
    let [c0, c1, g] = rd.grounds[0]
    let box = rd.boxes[0]
    " the lowest row of the tree is just above the snow it stands on
    let bottom = box[0] + box[2] - 1
    if bottom >= rows - g - 2 && bottom <= rows - g + 1
      let ok += 1
    endif
    let mid = (c0 + c1) / 2
    let foot = 0.0
    for c in range(mid - 1, mid + 1)
      let foot = get(sd.drift, c, 0.0) > foot ? get(sd.drift, c, 0.0) : foot
    endfor
    " (it stands on the snow there, rounded to a row)
    if foot > g + 0.2
      let buried += 1
    endif
    " nowhere under it higher than where it stands: its lowest branches
    " are not buried
    let edge = (get(sd.drift, c0, 0.0) + get(sd.drift, c1, 0.0)) / 2.0
    let over = 0
    for c in range(c0, c1)
      let over += get(sd.drift, c, 0.0) > g + 0.05
    endfor
    let well += over == 0
    let worst = max(map(range(c0, c1), {_, c -> float2nr(get(sd.drift, c, 0.0) * 100)}))
    call Note(printf('seed %d: stands on %d rows, box %s, cols %d-%d, snow at its foot %.2f, at the edges %.2f, highest under it %.2f',
          \ seed, g, string(box), c0, c1, foot, edge, worst / 100.0))
    FuyumadoStop!
  endfor
  call Check('a tree was placed on the snow', n >= 4, n)
  call Check('its foot is on the snow, a row into it', ok == n, [ok, n])
  call Check('the snow at its foot does not pile higher', buried == 0, buried)
  call Check('under all of it the snow is no higher than where it stands', well == n, [well, n])
endfunc
call Main(function('s:Main'))
