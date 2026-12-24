" Whatever Vim shows, no point hides it, and none lies between two words.
" The judge is Vim's own screen, not the plugin's idea of it.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')
execute 'set rtp+=' . fnameescape(expand('<sfile>:p:h'))

func s:Lines() abort
  return ['package inn', '', 'type Room struct {', "\tNumber int // a number",
        \ "\tGuest  string   ", '}', '', "func Open(n int) []Room {  \t ",
        \ "\trooms := make([]Room, n)", '    ', "\t\t", "\tfor i := range rooms {",
        \ "\t\trooms[i].Number = i + 1", '漢字 と かな', "\t全角の  文字", "\t}", 'a b']
endfunc

func s:Long(n) abort
  return repeat('word and more, ', a:n)
endfunc

" One way of showing {lines}: judged with a point in every open cell, and with
" the real layers.  {air}: there must be points.
func s:Case(name, lines, setup, ...) abort
  let air = a:0 ? a:1 : 1
  silent! only!
  enew!
  set nu nowrap
  call setline(1, a:lines)
  normal! gg
  execute a:setup
  redraw
  let [n, on, gap, errs] = [0, [], [], 0]
  for layers in g:has_clock ? [['flood'], ['snow', 'room']] : [['snow', 'room']]
    call Fresh('screen', {'layers': layers, 'tempo': 30, 'snow_density': 8, 'idle_sec': 0})
    Fuyumado
    for k in range(3)
      call Frames(layers == ['flood'] ? 1 : 12)
      let j = Judge()
      let n += j[0]
      let on += j[1]
      let gap += j[2]
    endfor
    let errs += Errors()
    FuyumadoStop!
  endfor
  call Check(a:name . ': never on text', empty(on), [n, len(on), on[:3]])
  call Check(a:name . ': never between words', empty(gap), [n, len(gap), gap[:3]])
  call Check(a:name . ': there are points', !air || n > 0)
  call Check(a:name . ': no errors', errs == 0)
  silent! only!
  set nonu nornu nowrap nolist lcs& ts=8 vts= sbr= nobri briopt= nolbr cole=0 norl
  set sidescroll=1 display& cpo& fdc=0 scl=auto nodiff fillchars& nosms noet ve=
  silent! call prop_type_delete('testvirt')
endfunc

func s:Virt(where) abort
  call prop_type_add('testvirt', {'highlight': 'ErrorMsg'})
  if a:where ==# 'inline'
    call prop_add(5, 2, {'type': 'testvirt', 'text': 'inlay: '})
    call prop_add(6, 1, {'type': 'testvirt', 'text': 'a long text in a short line '})
  else
    call prop_add(5, 0, {'type': 'testvirt', 'text': ' an error is here', 'text_align': a:where})
    call prop_add(7, 0, {'type': 'testvirt', 'text': ' here too', 'text_align': a:where, 'text_padding_left': 6})
  endif
endfunc

func s:Diff() abort
  set diff
  vnew
  call setline(1, ['one', 'two'] + s:Lines()[0:4] + s:Lines()[10:])
  set diff
  wincmd p
  set foldmethod=manual
  normal! zE
endfunc

func s:Main() abort
  " every cell at once, not some of them a frame
  silent! call fuyumado#overlay#TestCap(100000)
  call fuyumado#Register('flood', 'flood', 30)
  let L = s:Lines()
  let W = [s:Long(12), "\t" . s:Long(12), 'x'] + L
  call s:Case('plain', L, '')
  call s:Case('plain, wrap', W, 'set wrap')
  call s:Case('no number', L, 'set nonu')
  call s:Case('scrolled', L + repeat(L, 5), 'normal! 10Gzt')
  call s:Case('scrolled sideways', W, 'normal! 1G40lzs')
  call s:Case('a fold', L + repeat(L, 5), '4,9fold')
  call s:Case('many folds', L + repeat(L, 5), '4,9fold | 11,12fold | 14fold | 20,50fold')
  call s:Case('all folded', L, '1,$fold')
  call s:Case('folds, wrap', W + repeat(L, 5), 'set wrap | 2fold | 7,9fold')
  call s:Case('foldcolumn and signs', L, 'set fdc=3 scl=yes | 4,9fold')
  call s:Case('list', L, 'set list')
  call s:Case('list, everything', L, 'set list lcs=eol:$,tab:>-,trail:~,space:_,lead:.,nbsp:+,extends:>,precedes:<')
  call s:Case('list, scrolled sideways', W, 'set list lcs=eol:$,tab:>-,extends:>,precedes:< | normal! 1G40lzs')
  call s:Case('list, wrap', W, 'set wrap list lcs=eol:$,tab:>-,trail:~')
  call s:Case('list, wrap, a full row', [repeat('x', 96), 'y', repeat('x', 95), 'z'] + L, 'set wrap list')
  call s:Case('full rows, wrap', [repeat('x', 96), 'y', repeat('x', 192), repeat(' ', 130), 'z'] + L, 'set wrap')
  call s:Case('full rows at the end, wrap', L + [repeat('x', 192), 'z' . repeat(' ', 130)], 'set wrap')
  call s:Case('vartabstop', L, 'set vts=3,9,2')
  call s:Case('tabstop', L, 'set ts=3')
  call s:Case('linebreak', W, 'set wrap lbr')
  call s:Case('showbreak', W, 'set wrap sbr=>>>>>>')
  call s:Case('showbreak with n in cpo', W, 'set wrap cpo+=n sbr=+++')
  call s:Case('n in cpo', W, 'set wrap cpo+=n')
  call s:Case('breakindent', W, 'set wrap bri briopt=shift:6,sbr sbr=..')
  call s:Case('smoothscroll', [s:Long(80)] + L, "set wrap sms | call winrestview({'topline': 1, 'skipcol': 288, 'lnum': 1, 'col': 400})")
  call s:Case('a long last line, wrap', L + [s:Long(200)], 'set wrap display=')
  call s:Case('a long last line, lastline', repeat(L, 2)[:-9] + [s:Long(40)], 'set wrap display=lastline')
  call s:Case('a long last line, truncate', repeat(L, 2)[:-9] + [s:Long(40)], 'set wrap display=truncate')
  for where in ['after', 'right', 'below', 'above', 'inline']
    call s:Case('virtual text ' . where, L, "call s:Virt('" . where . "')")
    call s:Case('virtual text ' . where . ', wrap', L + W, "set wrap | call s:Virt('" . where . "')")
  endfor
  call s:Case('diff', L, 'call s:Diff()')
  call s:Case('diff, wrap', W, 'call s:Diff() | set wrap')
  call s:Case('rightleft', L, 'set rl', 0)
  call s:Case('control characters', map(copy(L), '"\x01\x1b" . v:val . "\x02\x7f"'), '')
  call s:Case('control characters, wrap', map(copy(W), '"\x01\x1b" . v:val . "\x02\x7f"'), 'set wrap')
  call s:Case('control characters, uhex', map(copy(L), '"\x01\x1b" . v:val . "\x02\x7f"'), 'set display=uhex')
  call s:Case('combining characters', map(copy(L), '"é́" . v:val . "á"'), '')
  call s:Case('emoji and zero width', map(copy(L), '"\U1f469‍\U1f4bb" . v:val . "​\U1f600"'), '')
  call s:Case('emoji and zero width, wrap', map(copy(W), '"\U1f469‍\U1f4bb" . v:val . "​\U1f600"'), 'set wrap')
  call s:Case('conceal', L, 'set cole=2 cocu=nvic | syn match T /\t\+\|Room\|n/ conceal')
  call s:Case('conceal with a character', L, 'set cole=1 cocu=nvic | syn match T /\t\+\|Room/ conceal cchar=X')
  call s:Case('wide characters', ['漢字' . repeat('全角', 60), repeat('全', 48), 'x' . repeat('全', 48)] + L, 'set wrap')
  call s:Case('wide characters, scrolled sideways', ['漢字' . repeat('全角', 60)] + L, 'normal! 1G31lzs')
  call s:Case('virtualedit', L, 'set ve=all')
  call s:Case('split', L, 'vsplit | vertical resize 30')
  call s:Case('split, wrap', W, 'vsplit | vertical resize 30 | set wrap')
  call s:Case('statuslines and tabs', L, 'set stal=2 ls=2 | split')
  set stal& ls&
  call s:Case('an empty buffer', [''], '')
  call s:Case('help', [''], 'help | resize 20')
  call s:Case('quickfix', L, "call setqflist([{'text': 'one two', 'lnum': 1}]) | copen")
  call s:Case('a menu bar of the window', L, 'nnoremenu WinBar.Step :<CR>')
  silent! unmenu WinBar

  " setcellwidths() and 'ambiwidth' double: a point is one cell wide
  for how in ['set ambiwidth=double', 'call setcellwidths([[0x2022, 0x2022, 2], [0xb7, 0xb7, 2]])']
    call s:Case(how, L, how)
    execute how
    enew!
    call Fresh('wide', {'snow_density': 8, 'tempo': 30})
    Fuyumado
    call Frames(20)
    redraw
    let wide = filter(Points(), 'strwidth(v:val[2]) != 1')
    let cut = filter(copy(Info().popups), {_, id -> strwidth(get(getbufline(winbufnr(id), 1), 0, '')) > popup_getpos(id).width && popup_getpos(id).visible})
    call Check(how . ': every point is one cell wide', empty(wide) && empty(cut) && len(Points()) > 10, [wide, cut])
    FuyumadoStop!
    set ambiwidth=single
    call setcellwidths([])
  endfor

  " the text changes between two frames
  call Code()
  call setline(1, repeat(getline(1, '$'), 9))
  for act in ['normal! 7Gzt', 'call append(0, ["x", "y", s:Long(3)])', '%s/^/        long /', '3,8fold']
    call Fresh('between', {'tempo': 30, 'snow_density': 8})
    Fuyumado
    call Frames(20)
    redraw
    execute act
    silent! doautocmd <nomodeline> WinScrolled
    silent! doautocmd <nomodeline> TextChanged
    let j = Judge()
    call Check('between frames, ' . act, empty(j[1]) && empty(j[2]), [j[0], len(j[1]), j[1][:2], j[2][:2]])
    FuyumadoStop!
  endfor
endfunc
call Main(function('s:Main'))
