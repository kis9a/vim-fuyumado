execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')

" What the first review found.

func s:Bg() abort
  return get(hlget('Normal')[0], 'guibg', '')
endfunc

func s:Main() abort
  " while you type, the bank is not drawn on your line or the lines next to it
  enew!
  call setline(1, repeat(['x'], &lines - 4))
  call Fresh('review-bank', {'layers': ['snow'], 'tempo': 5})
  Fuyumado
  call Frames(400)
  call Check('there is a bank', fuyumado#snow#Debug().drift_sum > 20.0, fuyumado#snow#Debug().drift_sum)
  let g:fuyumado_idle_sec = 100000
  normal! G
  call fuyumado#Activity()
  call Frames(2)
  let ctx = Info().ctx
  let near = filter(copy(fuyumado#snow#Cells('snow', ctx)), {_, c -> abs(c[0] - ctx.crow) <= 1})
  call Check('typing: no point of the bank by the cursor', index(['typing', 'back'], ctx.state) >= 0 && empty(near), [ctx.state, ctx.crow, len(near)])
  FuyumadoStop!

  " night_colors: 0 or [] keeps the night still, two colors are enough
  call Fresh('review-colors')
  let g:fuyumado_night_colors = 0
  call Check('night_colors 0 is taken', fuyumado#config#Get('night_colors') == [], fuyumado#config#Get('night_colors'))
  let g:fuyumado_night_colors = ['#0b1026', '#141c44']
  call Check('two colors are taken', len(fuyumado#config#Get('night_colors')) == 2, fuyumado#config#Get('night_colors'))

  " a message on the command line: the night waits till you do something
  call Code()
  set termguicolors
  colorscheme default
  set background=dark
  call Fresh('review-said', {'night_shift_sec': [2, 2]})
  Fuyumado
  call Frames(40, 0.125)
  let v:statusmsg = '"inn.go" written'
  call Frames(2, 0.125)
  let held = s:Bg()
  call Frames(40, 0.125)
  call Check('a message: the night waits', s:Bg() ==# held, [held, s:Bg()])
  call fuyumado#Activity()
  call Frames(40, 0.125)
  call Check('a key: it goes on', s:Bg() !=# held, [held, s:Bg()])
  FuyumadoStop!

  " no night on a light background: the snow can still be seen
  set notermguicolors
  set background=light
  highlight Normal guibg=#ffffff guifg=#000000
  call Fresh('review-light', {'layers': ['snow']})
  Fuyumado
  call Frames(2)
  let fg = get(hlget('FuyumadoSnow1')[0], 'guifg', '')
  call Check('the snow is darker on light', fuyumado#color#Contrast(fg, '#ffffff') >= 2.5, fg)
  FuyumadoStop!
  set background=dark
endfunc

call Main(function('s:Main'))
