execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')
execute 'set rtp+=' . fnameescape(expand('<sfile>:p:h'))

func s:Rgb(hex) abort
  return map([1, 3, 5], {_, i -> str2nr(a:hex[i : i + 1], 16)})
endfunc

func s:Bg() abort
  return get(hlget('Normal')[0], 'guibg', '')
endfunc

" The night through {secs} seconds, a sample every two (as often as it steps).
func s:Watch(secs) abort
  let seen = []
  for i in range(a:secs / 2)
    call Frames(16, 0.125)
    call add(seen, s:Bg())
  endfor
  return seen
endfunc

func s:Main() abort
  call Code()
  colorscheme zaibatsu
  let pure = Snapshot()
  let night = s:Rgb('#0b1026')

  call Fresh('drift')
  unlet g:fuyumado_night_shift_sec
  Fuyumado
  call Frames(30)
  let first = s:Bg()
  let near = s:Rgb(first)
  call Check('at first the night itself, or nearly', max(map(copy(near), {i, v -> abs(v - night[i])})) <= 6, first)
  let seen = s:Watch(240)
  let kinds = uniq(sort(copy(seen)))
  let palette = ['#0b1026', '#0f0f33', '#170e2d', '#071520', '#1b0d29', '#0a122b']
  let reached = filter(copy(palette), {_, c -> index(seen, c) >= 0})
  call Check('it goes through the colors', len(reached) >= 5, reached)
  call Check('and through the colors between', len(kinds) > 60, len(kinds))
  " slowly: in a step no channel moves by more than a little
  let big = 0
  for i in range(1, len(seen) - 1)
    let [a, b] = [s:Rgb(seen[i - 1]), s:Rgb(seen[i])]
    let big = max([big, abs(a[0] - b[0]), abs(a[1] - b[1]), abs(a[2] - b[2])])
  endfor
  call Check('slowly, a little at a time', big <= 4, big)
  " and all the time
  let same = 0
  for i in range(1, len(seen) - 1)
    let same += seen[i] ==# seen[i - 1]
  endfor
  call Check('all the time', same < len(seen) / 3, same)
  " never out of the colors it goes through
  let lo = [255, 255, 255]
  let hi = [0, 0, 0]
  for c in palette
    let v = s:Rgb(c)
    let lo = map(lo, {i, x -> min([x, v[i]])})
    let hi = map(hi, {i, x -> max([x, v[i]])})
  endfor
  let out = filter(copy(seen), {_, c -> len(filter(s:Rgb(c), {i, x -> x < lo[i] || x > hi[i]})) > 0})
  call Check('never out of its colors', empty(out), out[0 : 3])
  call Note(printf('drift: %d colors in 240 s, a step moves at most %d, %d steps the same', len(kinds), big, same))

  " while you type it waits
  let g:fuyumado_idle_sec = 30
  call fuyumado#Activity()
  call Frames(2)
  let before = s:Bg()
  let typed = []
  for i in range(40)
    call fuyumado#Activity()
    call Frames(8, 0.125)
    call add(typed, s:Bg())
  endfor
  call Check('it waits while you type', uniq(sort(copy(typed))) ==? [before], [before, uniq(sort(copy(typed)))])
  call Check('and it was typing', fuyumado#Info().state ==# 'typing', fuyumado#Info().state)
  call Check('the points are mixed with the night itself', fuyumado#Bg() ==? '#0b1026', fuyumado#Bg())
  call Check('no errors', Errors() == 0, Errors())
  FuyumadoStop!
  call CheckRestored('after the drift', pure)

  call Fresh('still')
  let g:fuyumado_night_shift_sec = 0
  Fuyumado
  let seen = s:Watch(60)
  call Check('0 keeps it still', uniq(sort(copy(seen))) ==? ['#0b1026'], uniq(sort(copy(seen))))
  FuyumadoStop!
  call CheckRestored('after the still night', pure)
endfunc

call Main(function('s:Main'))
