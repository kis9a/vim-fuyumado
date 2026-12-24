execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')
execute 'set rtp+=' . fnameescape(expand('<sfile>:p:h'))

func s:Main() abort
  call Code()
  call Fresh('one', {'layers': ['snow']})
  Fuyumado
  call Frames(30)
  call Check('only snow is active', Info().active == ['snow'], Info().active)
  call Check('snow falls', fuyumado#snow#Debug().flakes > 0)
  call Check('no room when it is off', fuyumado#room#Debug().parts == 0)

  call Fresh('some', {'layers': ['room', 'nosuch', 'snow', 'stars', 'snow']})
  silent Fuyumado
  call Frames(5)
  call Check('back to front, each once, unknown names skipped',
        \ Info().active == ['stars', 'snow', 'room'], Info().active)
  call Check('they run without errors', Errors() == 0, Errors())

  call Fresh('default')
  Fuyumado
  call Check('the default layers', Info().active == ['stars', 'snow', 'room'])
  call Check('all names', fuyumado#Layers() == ['stars', 'snow', 'room'], fuyumado#Layers())

  " a layer of somebody else needs only Init, Update and Cells
  call fuyumado#Register('flood', 'flood', 30)
  call Fresh('theirs', {'layers': ['flood', 'snow']})
  Fuyumado
  call Frames(1)
  let n = len(Points())
  call Frames(1)
  let more = len(Points())
  call Check('only so many cells change in a frame, and then more', n > 10 && n < 100 && more > n + 10 && more < n + 100, [n, more])
  call Frames(100)
  call Check('a layer with the required functions only', Errors() == 0 && Info().active == ['snow', 'flood']
        \ && len(Points()) > 500, [Errors(), len(Points())])

  call Fresh('stats')
  Fuyumado
  call Frames(5)
  let msg = execute('FuyumadoStats')
  call Check('stats: average and maximum per frame', msg =~# 'avg [0-9.]\+ ms, max [0-9.]\+ ms', msg)
endfunc
call Main(function('s:Main'))
