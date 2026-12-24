execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')
execute 'set rtp+=' . fnameescape(expand('<sfile>:p:h'))

" The time of one frame.  The limits are the plugin's promises; on a slow
" machine, $FUYUMADO_SLOW times as much.
let s:slow = empty($FUYUMADO_SLOW) ? 1 : str2nr($FUYUMADO_SLOW)

func s:Best(n) abort
  let best = 1.0e9
  for i in range(a:n)
    call setline(1, getline(1) . 'x')
    redraw
    let t = reltime()
    call Frames(1)
    let ms = reltimefloat(reltime(t)) * 1000
    let best = ms < best ? ms : best
  endfor
  return best
endfunc

func s:Memory() abort
  return str2nr(trim(system('ps -o rss= -p ' . getpid())))
endfunc

func s:Main() abort
  for [what, text] in [['ascii', repeat('let x = 1; ', 90909)], ['wide', repeat('全角', 50000)], ['one word', repeat('x', 1000000)], ['blanks', repeat(' ', 1000000)]]
    for wrap in [0, 1]
      enew!
      call setline(1, [text, 'next', ''])
      let &wrap = wrap
      call Fresh('long', {'layers': ['snow']})
      redraw
      Fuyumado
      call Frames(2)
      let ms = s:Best(5)
      call Check(printf('a line of %d characters, %s, wrap %d: under 30 ms after an edit', strchars(text), what, wrap), ms < 30.0 * s:slow, ms)
      let j = Judge()
      call Check(printf('%s, wrap %d: no point on it', what, wrap), empty(j[1]) && empty(j[2]), j)
      FuyumadoStop!
    endfor
  endfor

  " the budget: the layers left are skipped, and keep what they drew last
  call Code()
  call Fresh('budget', {'frame_budget_ms': 0.0, 'tempo': 30})
  Fuyumado
  call Frames(30)
  let st = Info().stats
  call Check('over the budget, layers take turns', st.thinned > 20 && min(map(values(st.layers), 'v:val.n')) >= 8
        \ && max(map(values(st.layers), 'v:val.skipped')) > 5, st)
  call Check('and keep what they drew', len(Points()) > 5)
  FuyumadoStop!

  " memory: Vim does not free the mask of a popup that gets another
  if executable('ps') && !has('win32')
    call Fresh('memory', {'tempo': 1})
    Fuyumado
    call Frames(300)
    let kb = s:Memory()
    call Frames(2500)
    let grown = s:Memory() - kb
    call Check('2500 frames: less than 6 MB more', grown < 6000, grown)
    FuyumadoStop!
  endif

  call Fresh('usual', {'tempo': 1, 'frame_budget_ms': 12})
  Fuyumado
  call Frames(300)
  let st = Info().stats
  call Check('on average 10 ms at the most', st.total / st.frames < 10.0 * s:slow, st.total / st.frames)
endfunc
call Main(function('s:Main'))
