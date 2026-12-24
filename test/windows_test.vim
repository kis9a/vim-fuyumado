execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')
execute 'set rtp+=' . fnameescape(expand('<sfile>:p:h'))

" Windows of any size and kind.
func s:Main() abort
  call Code()
  let before = Snapshot()
  call Fresh('sizes', {'tempo': 30})
  Fuyumado
  for [h, w] in [[1, 1], [1, 20], [2, 2], [3, 8], [4, 9], [5, 6], [6, 30], [20, 1], [20, 5], [20, 7], [20, 14]]
    silent! only
    execute 'new | vnew | edit ' . fnameescape(g:tmp . '/inn.go')
    execute 'resize ' . h . ' | vertical resize ' . w
    redraw
    call Frames(15)
    let j = Judge()
    let info = getwininfo(win_getid())[0]
    let outside = filter(Points(), {_, p -> p[0] < info.winrow || p[0] >= info.winrow + info.height || p[1] < info.wincol + info.textoff || p[1] >= info.wincol + info.width})
    call Check(printf('%dx%d: no errors', w, h), Errors() == 0, Info().last_error)
    call Check(printf('%dx%d: nothing on text, between words or outside', w, h), empty(j[1]) && empty(j[2]) && empty(outside), [j, outside])
    for items in [['tree'], ['fire'], ['light'], ['stars']]
      let g:fuyumado_room_items = items
      if info.height > 2 && info.width - info.textoff > 7
        for p in ['flow', 'gather', 'hold']
          call fuyumado#room#SetPhase(p, Info().ctx)
          call Frames(5)
        endfor
      endif
    endfor
    call Check(printf('%dx%d: no errors with any picture', w, h), Errors() == 0, Info().last_error)
  endfor
  silent! only
  redraw
  call Frames(30)
  call Check('in a whole window again, points', len(Points()) > 5)
  FuyumadoStop!
  call CheckRestored('sizes', before)

  " started in a window too small to draw in
  new
  resize 1
  call Fresh('small')
  Fuyumado
  call Frames(5)
  call Check('started in a window of one row: nothing drawn', Info().running && empty(Points()) && Errors() == 0, Info().last_error)
  only
  redraw
  call Frames(5)
  call Check('then, with more room, points', len(Points()) > 5 && Errors() == 0)
  FuyumadoStop!

  " a window resized at every frame
  call Fresh('resize', {'tempo': 30})
  Fuyumado
  for i in range(60)
    let &columns = 30 + (i * 37) % 90
    let &lines = 8 + (i * 13) % 30
    redraw
    call Frames(1)
  endfor
  set columns=100 lines=30
  redraw
  call Frames(2)
  let j = Judge()
  call Check('resized at every frame', Errors() == 0 && empty(j[1]) && empty(j[2]) && j[0] > 0, [Info().last_error, j])
  FuyumadoStop!

  " a terminal: the buffer does not say what is on the screen
  if has('terminal')
    call Fresh('terminal', {'tempo': 30})
    Fuyumado
    call Frames(5)
    let buf = term_start('cat', {'curwin': 1})
    call Frames(5)
    let j = Judge()
    call Check('in a terminal window: nothing on text', empty(j[1]) && Errors() == 0, j)
    call job_stop(term_getjob(buf), 'kill')
    call Frames(2)
    FuyumadoStop!
    execute 'bwipeout! ' . buf
  endif

  " a terminal in a popup window: Vim allows nothing there
  if has('terminal')
    call Code()
    let before = Snapshot()
    call Fresh('popupwin', {'tempo': 30})
    Fuyumado
    call Frames(5)
    let was = Points()
    let buf = term_start('cat', {'hidden': 1})
    let id = popup_create(buf, {'minwidth': 20, 'minheight': 5})
    call Frames(8)
    call Check('in a popup window: what was drawn stays', Points() == was && Errors() == 0, Info().last_error)
    call Check('it is a popup window', win_gettype() ==# 'popup')
    silent FuyumadoStop!
    call Check('stopped in it', !Info().running)
    call job_stop(term_getjob(buf), 'kill')
    sleep 200m
    silent! call popup_close(id)
    sleep 1500m
    call Check('it has gone', win_gettype() ==# '')
    call CheckRestored('stopped in a popup window', before)
  endif
endfunc
call Main(function('s:Main'))
