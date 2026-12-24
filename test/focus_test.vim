execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')

" While the terminal is behind others nothing moves, and then it goes on.

func s:Timer() abort
  let t = timer_info(Info().timer)
  return empty(t) ? {} : t[0]
endfunc

func s:Bg() abort
  return get(get(hlget('Normal', 1), 0, {}), 'guibg', '')
endfunc

" The points after {n} frames, with the terminal behind others for {away}
" seconds before the last of them (none: never).
func s:Run(n, away) abort
  call Fresh('focus-run' . a:away, {'away_sec': 1.0e6, 'night_shift_sec': [15, 25]})
  Fuyumado
  call Frames(a:n - 1)
  if a:away > 0
    call fuyumado#Focus(0)
    call Frames(10, a:away / 10.0)
    call fuyumado#Focus(1)
  endif
  call Frames(1)
  redraw
  let out = [sort(Points()), Info().clock, s:Bg()]
  FuyumadoStop!
  return out
endfunc

func s:Main() abort
  call Code()
  let before = Snapshot()

  call Fresh('focus')
  Fuyumado
  call Frames(5)
  let clock = Info().clock
  let frames = Info().stats.frames
  doautocmd <nomodeline> FocusLost
  call Check('FocusLost pauses', Info().paused)
  call Check('the timer is paused', get(s:Timer(), 'paused', 0) == 1, s:Timer())
  call Frames(10, 60.0)
  call Check('no frames while paused', Info().stats.frames == frames, Info().stats.frames - frames)
  call Check('the clock of the picture stands still', Info().clock == clock, [clock, Info().clock])
  doautocmd <nomodeline> FocusGained
  call Check('FocusGained goes on', !Info().paused && get(s:Timer(), 'paused', 1) == 0, s:Timer())
  call Frames(1)
  call Check('the time away is not time of the picture', abs(Info().clock - clock - 0.12) < 0.001, Info().clock - clock)
  call Check('frames again', Info().stats.frames == frames + 1)
  " the work state goes by the real clock
  call Check('away by the real clock', Info().state ==# 'away', Info().state)

  " a key, though the terminal did not say so
  call fuyumado#Focus(0)
  call Frames(3)
  call fuyumado#Activity()
  call Check('a key goes on', !Info().paused)
  call fuyumado#Focus(0)
  doautocmd <nomodeline> CursorMoved
  call Check('a move goes on', !Info().paused)

  " the same picture as without the pause
  let a = s:Run(60, 0)
  let b = s:Run(60, 900)
  call Check('the picture goes on from where it was', a[0] ==# b[0] && !empty(a[0]), filter(copy(a[0]), 'index(b[0], v:val) < 0'))
  call Check('as if no time had passed', abs(a[1] - b[1]) < 0.001, [a[1], b[1]])
  call Check('the night has drifted as far', a[2] ==? b[2], [a[2], b[2]])
  " a drift that is seen: 20 minutes of it
  let a = s:Run(10000, 0)
  let b = s:Run(10000, 900)
  call Check('the drift goes on from where it was', a[2] ==? b[2] && a[2] !=? '#0b1026', [a[2], b[2]])

  " the night does not move while paused, and goes on from there
  call Fresh('focus-night', {'intro': 1, 'night_shift_sec': 0})
  Fuyumado
  call Frames(8)
  let bg = s:Bg()
  call fuyumado#Focus(0)
  call Frames(10, 5.0)
  call Check('the night stands still', s:Bg() ==# bg, [bg, s:Bg()])
  call fuyumado#Focus(1)
  call Frames(1)
  call Check('and does not jump to its end', s:Bg() !=# '#0b1026', s:Bg())
  call Frames(150)
  call Check('and goes on', s:Bg() ==# '#0b1026', s:Bg())
  FuyumadoStop!

  " 0: as before
  call Fresh('focus-off', {'pause_unfocused': 0})
  Fuyumado
  call Frames(3)
  let clock = Info().clock
  doautocmd <nomodeline> FocusLost
  call Check('0: not paused', !Info().paused && get(s:Timer(), 'paused', 1) == 0)
  call Frames(2, 10.0)
  call Check('0: the picture moves on', abs(Info().clock - clock - 20.0) < 0.001, Info().clock - clock)
  doautocmd <nomodeline> FocusGained
  FuyumadoStop!

  " no focus events: the clock of the picture is the real one
  call Fresh('focus-none')
  Fuyumado
  call Frames(20)
  call Check('without focus events nothing changes', abs(Info().clock - fuyumado#util#Now()) < 0.001)
  FuyumadoStop!

  " a wrong value: the default
  call Fresh('focus-wrong', {'pause_unfocused': 'x'})
  silent Fuyumado
  call Frames(2)
  silent call fuyumado#Focus(0)
  call Check('a wrong value: the default', Info().paused)
  call fuyumado#Focus(1)
  FuyumadoStop!

  " the closing is not paused
  call Fresh('focus-closing', {'outro': 1})
  Fuyumado
  call Frames(5)
  FuyumadoStop
  call fuyumado#Focus(0)
  call Check('the closing is not paused', !Info().paused && Info().stopping)
  call Frames(60)
  call Check('and comes to its end', !Info().running)
  call fuyumado#Focus(1)

  " stopped while paused, or started again
  call Fresh('focus-stop')
  Fuyumado
  call Frames(5)
  call fuyumado#Focus(0)
  silent Fuyumado
  call Check(':Fuyumado goes on', !Info().paused && get(s:Timer(), 'paused', 1) == 0)
  call fuyumado#Focus(0)
  FuyumadoStop
  call Check(':FuyumadoStop while paused stops', !Info().running)
  call fuyumado#Focus(1)
  call CheckRestored('stopped while paused', before)
  call Check('no errors', Errors() == 0, Info().last_error)
endfunc
call Main(function('s:Main'))
