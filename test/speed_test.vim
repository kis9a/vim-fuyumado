execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')

" The picture moves as fast whatever the frames are: what a layer moves on in
" a frame goes by the time since it moved last.

" Where each flake is: u -> y.
func s:Ys() abort
  let out = {}
  for [u, y] in fuyumado#snow#Debug().ys
    let out[string(u)] = y
  endfor
  return out
endfunc

" How far the flakes that are there at both times have fallen, the median.
func s:Fell(a, b) abort
  let d = []
  for [k, y] in items(a:a)
    if has_key(a:b, k)
      call add(d, a:b[k] - y)
    endif
  endfor
  call sort(d, 'f')
  return empty(d) ? 0.0 : d[len(d) / 2]
endfunc

" How far the snow falls in {sec} seconds of frames {ms} apart.
func s:Fall(ms, sec) abort
  call Fresh('speed' . a:ms, {'layers': ['snow'], 'interval_ms': a:ms, 'idle_sec': 1.0, 'away_sec': 1.0e6})
  call Seed(5)
  Fuyumado
  call Frames(float2nr(20000 / a:ms), a:ms / 1000.0)
  let y0 = s:Ys()
  call Frames(float2nr(a:sec * 1000 / a:ms), a:ms / 1000.0)
  let fell = s:Fell(y0, s:Ys())
  FuyumadoStop!
  return fell
endfunc

func s:Main() abort
  let a = s:Fall(120, 2.0)
  let b = s:Fall(240, 2.0)
  let c = s:Fall(60, 2.0)
  call Note(printf('the snow falls in 2 s: %.2f rows at 120 ms, %.2f at 240 ms, %.2f at 60 ms', a, b, c))
  call Check('as fast with frames 240 ms apart', a > 0.5 && abs(b - a) / a < 0.15, [a, b])
  call Check('as fast with frames 60 ms apart', abs(c - a) / a < 0.15, [a, c])

  " a frame that comes late moves on by more
  call Fresh('late', {'layers': ['snow'], 'idle_sec': 1.0, 'away_sec': 1.0e6})
  call Seed(5)
  Fuyumado
  call Frames(100)
  let y0 = s:Ys()
  call Frames(1, 0.36)
  let y1 = s:Ys()
  call Frames(1, 0.12)
  let late = s:Fell(y0, y1)
  let one = s:Fell(y1, s:Ys())
  call Note(printf('a frame 360 ms late: %.3f rows, one of 120 ms: %.3f', late, one))
  call Check('a late frame: as far as three', one > 0.0 && abs(late / one - 3.0) < 0.4, [late, one])
  FuyumadoStop!
endfunc

call Main(function('s:Main'))
