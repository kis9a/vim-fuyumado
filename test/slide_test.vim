execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')

" Now and then some snow slides off a branch of the tree: a few flakes close
" together, on the tree, that come apart as they fall.  Not without a tree.
func s:Main() abort
  enew
  call Fresh('slide', {'layers': ['snow', 'room'], 'tempo': 5, 'room_items': ['fire'], 'room_hold_sec': 100000}, 1)
  Fuyumado
  call UntilPhase('hold')
  call Frames(5)
  let wait = fuyumado#snow#Debug().slide_wait
  call Check('it waits 3 to 10 minutes', wait > 100.0 && wait <= 600.0, wait)
  call fuyumado#snow#Slide({}, 0.0, v:true)
  call Check('no tree, no snow slides', fuyumado#snow#Debug().slides == 0)
  FuyumadoStop!

  let done = 0
  for seed in range(1, 4)
    call Fresh('slide', {'layers': ['snow', 'room'], 'tempo': 5, 'room_items': ['tree'], 'room_hold_sec': 100000}, seed)
    Fuyumado
    call UntilPhase('hold')
    call Frames(20)
    let box = fuyumado#room#Debug().boxes[0]
    let before = fuyumado#snow#Debug().ys
    call fuyumado#snow#Slide({}, 0.0, v:true)
    let sd = fuyumado#snow#Debug()
    let new = sd.ys[len(before) :]
    call Check('a few flakes', sd.slides == 1 && len(new) >= 5 && len(new) <= 8, [sd.slides, len(new)])
    let ys = map(copy(new), 'v:val[1]')
    let inside = filter(copy(ys), 'v:val >= box[0] - 1 && v:val <= box[0] + box[2]')
    call Check('on the tree', len(inside) == len(ys), [ys, box])
    call Check('close together', max(map(copy(ys), 'float2nr(v:val * 10)')) - min(map(copy(ys), 'float2nr(v:val * 10)')) <= 7, ys)
    call Frames(30)
    let later = fuyumado#snow#Debug().ys
    " (each fell further, or has come down on the snow)
    let still = 0
    for [u, y] in new
      for [u2, y2] in later
        let still += u2 == u && y2 <= y + 0.3
      endfor
    endfor
    call Check('they fall', still == 0, [still, new, later[-8 :]])
    let done += 1
    FuyumadoStop!
  endfor
  call Check('ran', done == 4, done)
  call Check('no errors', empty(Errors()), Errors())
endfunc
call Main(function('s:Main'))
