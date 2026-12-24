execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')

" After another buffer comes in (or one is opened), the points come back at
" once, not a few at a time.
func s:Main() abort
  enew!
  call setline(1, repeat(['  let a = 1'], 10))
  let a = bufnr()
  enew!
  call setline(1, repeat(['  let b = 2'], 10))
  let b = bufnr()
  call Fresh('switch', {'layers': ['snow', 'room', 'stars'], 'tempo': 5})
  Fuyumado
  call Frames(400)
  let n0 = len(Points())
  call Check('there are many points', n0 > 100, n0)
  for [how, Go] in [['a buffer', {-> execute('buffer ' . a)}], ['back', {-> execute('buffer ' . b)}],
        \ ['an edited file', {-> execute('edit ' . fnameescape(g:tmp . '/other.vim'))}]]
    " hands on the keys: the fewest changes a frame
    let g:fuyumado_idle_sec = 100000
    call Go()
    call fuyumado#Activity()
    call Frames(1)
    let n1 = len(Points())
    call Note(printf('%s: %d points before, %d in the first frame after', how, n0, n1))
    call Check(how . ': they come back in the first frame', n1 >= n0 * 0.7, [n0, n1])
    call Frames(1)
    let n0 = len(Points())
  endfor
  " and the frame that shows them comes soon, not a whole interval later
  " (the tests have an interval of 5 s)
  let f0 = Info().stats.frames
  execute 'buffer ' . a
  doautocmd <nomodeline> BufEnter
  let t0 = reltime()
  while Info().stats.frames == f0 && reltimefloat(reltime(t0)) < 2.0
    sleep 5m
  endwhile
  let waited = reltimefloat(reltime(t0)) * 1000.0
  call Note(printf('the frame came %.0f ms after the hide', waited))
  call Check('a frame soon after the hide', Info().stats.frames > f0 && waited < 1000.0, [waited, Info().stats.frames - f0])
  call Check('the timer goes on as before', !empty(timer_info(Info().timer)) && !timer_info(Info().timer)[0].paused, timer_info(Info().timer))
  FuyumadoStop!
endfunc
call Main(function('s:Main'))
