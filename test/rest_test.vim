" g:fuyumado_rest_ms: while the picture is held and the hands rest, frames
" come further apart; anything else brings interval_ms back at once.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')

" The room's picture is held, the hands rest.
func s:Held(opts) abort
  call Fresh('rest', extend({'interval_ms': 120, 'room_hold_sec': 100000, 'meteor': 0}, a:opts))
  Fuyumado
  call Frames(5)
  call fuyumado#room#SetPhase('hold', Info().ctx)
  call Frames(16)
endfunc

func s:Main() abort
  call Code()

  call s:Held({})
  call Check('by default 240 ms while held', Info().timer_ms == 240 && fuyumado#room#Holding(), Info().timer_ms)
  " (less what the frame took: the frames come every 240 ms)
  let ms = get(get(timer_info(Info().timer), 0, {}), 'time', 0)
  call Check('the timer runs at it', ms > 160 && ms <= 240, timer_info(Info().timer))
  let g:fuyumado_idle_sec = 30
  call fuyumado#Activity()
  call Check('120 again as soon as the hands are back', Info().timer_ms == 120, Info().timer_ms)
  call Frames(3)
  call Check('and while typing', Info().timer_ms == 120 && Info().state !~# 'idle\|away', [Info().timer_ms, Info().state])
  let g:fuyumado_idle_sec = 0
  call Frames(16)
  call Check('240 again at rest', Info().timer_ms == 240, Info().timer_ms)
  call fuyumado#room#SetPhase('release', Info().ctx)
  call Frames(1)
  call Check('120 when the picture falls apart', Info().timer_ms == 120, Info().timer_ms)
  call Check('no errors', Errors() == 0, Info().last_error)
  FuyumadoStop!
  call Check('the timer is gone', Info().timer_ms == 0 && empty(timer_info(Info().timer)), Info().timer_ms)

  " 0: always interval_ms
  call s:Held({'rest_ms': 0})
  call Check('rest_ms 0: 120 while held', Info().timer_ms == 120, Info().timer_ms)
  FuyumadoStop!

  " a shooting star gets every frame, and the one in between
  call s:Held({'meteor': 1, 'meteor_interval': [0.1, 0.2]})
  let flying = 0
  let slow = 0
  let rested = 0
  for i in range(600)
    call Frames(1, Info().timer_ms / 1000.0)
    if !empty(fuyumado#stars#Debug().flying)
      let flying += 1
      let slow += Info().timer_ms != 120
    elseif Info().timer_ms == 240
      let rested += 1
    endif
  endfor
  call Note(printf('%d frames with a star, %d at rest', flying, rested))
  call Check('stars were seen', flying > 20, flying)
  call Check('with a star on the screen, 120 ms', slow == 0, slow)
  call Check('and 240 again without one', rested > 20, rested)
  call Check('meteors: no errors', Errors() == 0, Info().last_error)
  FuyumadoStop!

endfunc

call Main(function('s:Main'))
