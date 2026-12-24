execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')

" What the pictures are made of: the fire, the light and the moon.
func s:Picture(items) abort
  let g:fuyumado_room_items = a:items
  let [motifs, slots] = fuyumado#picture#Compose(Info().ctx, v:false, 500)
  return [map(copy(motifs), 'v:val.kind'), slots]
endfunc

" (min() and max() of floats are newer than Vim 9.1)
func s:Min(xs) abort
  return sort(copy(a:xs), 'f')[0]
endfunc

func s:Max(xs) abort
  return sort(copy(a:xs), 'f')[-1]
endfunc

func s:Kinds(slots) abort
  return uniq(sort(map(copy(a:slots), 'v:val.kind')))
endfunc

func s:Main() abort
  call Code()
  call Fresh('look', {'layers': ['room']})
  Fuyumado
  call Frames(2)
  enew
  call Frames(2)

  " a fire in the open: flames, embers and sparks, nothing around it
  let sparks = 0
  let above = 0
  for i in range(10)
    let [motifs, slots] = s:Picture(['fire'])
    call Check('fire: it is a fire', motifs == ['fire'], motifs)
    call Check('fire: only flames and sparks, no arch', empty(filter(s:Kinds(slots), 'index(["warm", "spark"], v:val) < 0')), s:Kinds(slots))
    let flame = filter(copy(slots), 'v:val.kind ==# "warm"')
    let sp = filter(copy(slots), 'v:val.kind ==# "spark"')
    let sparks += len(sp)
    let top = s:Min(map(copy(flame), 'v:val.y'))
    let above += len(filter(copy(sp), 'v:val.y < top + 2'))
    call Check('fire: sparks are single fine points', empty(filter(copy(sp), 'index(["•", "●"], v:val.g) >= 0')))
  endfor
  call Check('fire: there are sparks, mostly above the flames', sparks >= 10 && above * 2 > sparks, [sparks, above])

  " a light: a glow without a frame, brightest in its middle
  for i in range(10)
    let [motifs, slots] = s:Picture(['light'])
    call Check('light: it is a light', motifs == ['light'], motifs)
    call Check('light: only the glow', empty(filter(s:Kinds(slots), 'v:val !=# "glow"')), s:Kinds(slots))
    let glow = filter(copy(slots), 'v:val.kind ==# "glow"')
    let cy = (s:Min(map(copy(glow), 'v:val.y')) + s:Max(map(copy(glow), 'v:val.y'))) / 2.0
    let cx = (s:Min(map(copy(glow), 'v:val.x')) + s:Max(map(copy(glow), 'v:val.x'))) / 2.0
    let inner = filter(copy(glow), 'abs(v:val.y - cy) < 2 && abs(v:val.x - cx) < 5')
    let outer = filter(copy(glow), 'abs(v:val.y - cy) >= 3 || abs(v:val.x - cx) >= 8')
    let Bright = {s -> eval(join(map(copy(s), 'eval("0x" . v:val.col[1:2]) + eval("0x" . v:val.col[3:4])'), '+')) / max([1, len(s)])}
    call Check('light: brighter in its middle', !empty(inner) && !empty(outer) && Bright(inner) > Bright(outer) + 30,
          \ [len(inner), len(outer)])
    call Check('light: low, not in the sky', cy >= Info().ctx.rows * 0.45, [cy, Info().ctx.rows])
  endfor

  " the moon: round, not a crescent
  let found = 0
  for i in range(20)
    let [motifs, slots] = s:Picture(['stars'])
    let moon = filter(copy(slots), 'v:val.kind ==# "moon" && v:val.b > 0.0')
    if len(moon) < 20
      continue
    endif
    let found += 1
    let cy = (s:Min(map(copy(moon), 'v:val.y')) + s:Max(map(copy(moon), 'v:val.y'))) / 2.0
    let cx = (s:Min(map(copy(moon), 'v:val.x')) + s:Max(map(copy(moon), 'v:val.x'))) / 2.0
    let left = len(filter(copy(moon), 'v:val.x < cx - 0.5'))
    let right = len(filter(copy(moon), 'v:val.x > cx + 0.5'))
    let middle = len(filter(copy(moon), 'abs(v:val.x - cx) < 3 && abs(v:val.y - cy) < 1.5'))
    call Check('moon: as much on the left as on the right', left * 2 > right && right * 2 > left, [left, right])
    call Check('moon: full in its middle', middle >= 4, middle)
  endfor
  call Check('moon: it was there', found >= 5, found)
  call Check('no errors', Errors() == 0, Errors())
endfunc
call Main(function('s:Main'))
