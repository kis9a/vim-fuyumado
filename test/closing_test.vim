execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')

func s:Main() abort
  call Code()
  call Fresh('closing', {'layers': ['room', 'snow'], 'intro': 1, 'outro': 1, 'tempo': 5})
  let before = Snapshot()
  Fuyumado
  call Frames(60)
  call Check('opening: points come out of the dark', fuyumado#room#Debug().parts > 3, fuyumado#room#Debug())
  FuyumadoStop
  call Check('it does not end at once', Info().running && Info().stopping)
  call Frames(26)
  call Check('the snow has stopped', empty(fuyumado#snow#Cells('snow', {})), len(fuyumado#snow#Cells('snow', {})))
  call Frames(12)
  call CheckRestored('closing', before)
  call Check('and no snow is left', empty(fuyumado#snow#Cells('snow', {})))
  Fuyumado
  call Check('opening again: from nothing', fuyumado#room#Debug().parts == 0, fuyumado#room#Debug())
  FuyumadoStop!

  " typing in the middle of the opening, then stopping in the middle of it
  call Fresh('interrupt', {'intro': 1, 'outro': 1})
  let before = Snapshot()
  Fuyumado
  call Frames(5)
  call fuyumado#Activity()
  call setline(1, 'package inn // typed during the opening')
  call Frames(3)
  call Check('typing during the opening is fine', Errors() == 0 && Info().running)
  FuyumadoStop
  call Frames(5)
  " start again while it is closing: it turns back
  Fuyumado
  call Frames(8)
  call Check(':Fuyumado during the closing turns it back', Info().running && !Info().stopping, Info().outro)
  FuyumadoStop
  call Frames(40)
  silent! undo
  call CheckRestored('stopped in the middle', before)

  " the closing needs the timer: without it, the end is at once
  call Fresh('notimer', {'outro': 1})
  let before = Snapshot()
  Fuyumado
  call Frames(3)
  call timer_stopall()
  FuyumadoStop
  call CheckRestored('the timer was stopped by somebody', before)
  Fuyumado
  call Frames(3)
  call timer_stopall()
  silent Fuyumado
  call Check(':Fuyumado starts a stopped timer again', !empty(timer_info(Info().timer)))

  " a closing that does not go on
  call Fresh('stuck', {'outro': 1})
  let before = Snapshot()
  Fuyumado
  call Frames(3)
  FuyumadoStop
  call timer_pause(Info().timer, 1)
  FuyumadoStop
  call CheckRestored('the timer was paused', before)

  " frames far apart: the closing takes no longer
  call Fresh('slow', {'outro': 1})
  Fuyumado
  call Frames(3)
  FuyumadoStop
  call Frames(2, 5.0)
  call Check('two frames, five seconds apart, end it', !Info().running, Info().outro)

  " a second :FuyumadoStop! ends it from anywhere
  call Fresh('twice', {'outro': 1})
  Fuyumado
  call Frames(3)
  FuyumadoStop
  FuyumadoStop!
  FuyumadoStop!
  FuyumadoStop
  call CheckRestored('stopped again and again', before)
endfunc
call Main(function('s:Main'))
