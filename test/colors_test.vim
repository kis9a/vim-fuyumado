execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')
execute 'set rtp+=' . fnameescape(expand('<sfile>:p:h'))

func s:Lum(hex) abort
  let v = map([1, 3, 5], {_, i -> str2nr(a:hex[i : i + 1], 16) / 255.0})
  call map(v, {_, c -> c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)})
  return 0.2126 * v[0] + 0.7152 * v[1] + 0.0722 * v[2]
endfunc

func s:Ratio(a, b) abort
  let [a, b] = [s:Lum(a:a) + 0.05, s:Lum(a:b) + 0.05]
  return a > b ? a / b : b / a
endfunc

func s:Hex(name) abort
  return a:name =~# '^#' ? a:name : get(v:colornames, tolower(a:name), '')
endfunc

func s:Set(scheme, bg) abort
  let &background = a:bg
  if a:scheme ==# ''
    hi clear
    syntax reset
  else
    execute 'colorscheme ' . a:scheme
  endif
endfunc

func s:Main() abort
  call Code()
  runtime colors/lists/default.vim
  " (groups that a colorscheme has made stay, as cleared ones)
  for scheme in ['retrobox', 'habamax', 'morning', 'zaibatsu']
    execute 'colorscheme ' . scheme
  endfor

  " another colorscheme while it runs: after the stop it is as it was loaded
  for [from, to] in [['retrobox', 'zaibatsu'], ['zaibatsu', ''], ['', 'retrobox'], ['habamax', 'morning'], ['morning', 'zaibatsu']]
    call s:Set(to, 'dark')
    let pure = Snapshot()
    call s:Set(from, 'dark')
    call Fresh('scheme')
    Fuyumado
    call Frames(5)
    call s:Set(to, 'dark')
    doautocmd ColorScheme
    call Check(printf('%s -> %s: night', from, to), get(hlget('Normal')[0], 'guibg', '') ==? '#0b1026', hlget('Normal'))
    call Frames(5)
    FuyumadoStop!
    call CheckRestored(printf('%s -> %s', from, to), pure)
  endfor

  " no background of its own
  for how in ['hi Normal guibg=NONE guifg=#123456', 'hi Normal guibg=NONE guifg=NONE ctermfg=NONE ctermbg=NONE', 'hi! link Normal Special', 'hi Normal guibg=White guifg=Black']
    call s:Set('retrobox', 'dark')
    execute how
    let pure = Snapshot()
    call Fresh('transparent', {'intro': 1})
    Fuyumado
    call Frames(30)
    FuyumadoStop!
    call CheckRestored(how, pure)
  endfor
  hi! link Normal NONE

  " an event with no change is not a new colorscheme
  call s:Set('retrobox', 'dark')
  let pure = Snapshot()
  call Fresh('again')
  Fuyumado
  call Frames(2)
  doautocmd ColorScheme
  doautocmd ColorScheme
  FuyumadoStop!
  call CheckRestored('ColorScheme for nothing', pure)

  " cleared without an event
  hi clear
  syntax reset
  let pure = Snapshot()
  call s:Set('retrobox', 'dark')
  call Fresh('hiclear')
  Fuyumado
  call Frames(3)
  hi clear
  syntax reset
  call Frames(2)
  call Check(':highlight clear: the points have their colors again', !empty(filter(hlget(), 'v:val.name =~# "^FuyumadoP" && has_key(v:val, "guifg")'))
        \ && get(hlget('Normal')[0], 'guibg', '') ==? '#0b1026')
  FuyumadoStop!
  call CheckRestored(':highlight clear', pure)

  " the default colors follow 'background', while it runs and after
  for [from, to] in [['light', 'dark'], ['dark', 'light']]
    call s:Set('', to)
    let pure = Snapshot()
    call s:Set('', from)
    let first = Snapshot()
    call Fresh('bgchange')
    Fuyumado
    call Frames(3)
    let &background = to
    doautocmd OptionSet background
    call Frames(3)
    FuyumadoStop!
    call CheckRestored(from . ' -> ' . to . ' while it runs', pure)
    let &background = from
    call CheckRestored('and back after it', first)
    hi LineNr guifg=#777777
    hi link LineNrAbove Special
    let mine = Snapshot()
    Fuyumado
    call Frames(3)
    FuyumadoStop!
    call CheckRestored('changed default colors', mine)
  endfor

  " syntax off while it runs
  for bg in ['light', 'dark']
    call s:Set('', bg)
    syntax on
    call Fresh('syntaxoff')
    syntax off
    let pure = Snapshot()
    syntax on
    Fuyumado
    call Frames(3)
    syntax off
    call Frames(3)
    FuyumadoStop!
    call CheckRestored('syntax off, ' . bg, pure)
    syntax on
  endfor

  " what the user changes meanwhile stays
  call s:Set('retrobox', 'dark')
  let was = hlget('Normal')[0]
  call Fresh('user')
  Fuyumado
  call Frames(2)
  hi Normal guifg=#123456
  hi LineNr guifg=#654321
  hi EndOfBuffer guibg=#222222
  FuyumadoStop!
  let now = hlget('Normal')[0]
  call Check('a changed guifg stays', get(now, 'guifg', '') ==# '#123456', now)
  call Check('and the background goes back', get(now, 'guibg', '') ==# was.guibg, now)
  call Check('a changed group that was not ours stays', get(hlget('LineNr')[0], 'guifg', '') ==# '#654321')
  call Check('a changed guibg stays', get(hlget('EndOfBuffer')[0], 'guibg', '') ==# '#222222')
  call Fresh('user2', {'outro': 1})
  call s:Set('retrobox', 'dark')
  Fuyumado
  call Frames(2)
  hi Normal guibg=#333333
  FuyumadoStop
  call Frames(50)
  call Check('a changed background of Normal stays', !Info().running && get(hlget('Normal')[0], 'guibg', '') ==# '#333333', hlget('Normal'))

  " light colorschemes: what is on the night can be read there
  for scheme in ['', 'morning', 'peachpuff', 'shine', 'quiet', 'lunaperche', 'retrobox', 'zellner', 'delek']
    let label = scheme ==# '' ? 'default light' : scheme
    call s:Set(scheme, 'light')
    call Fresh('light', {'intro': 1})
    let before = Snapshot()
    Fuyumado
    " (past the night's coming in: 16 s)
    call Frames(150)
    let normal = hlget('Normal')[0]
    let night = get(normal, 'guibg', '')
    call Check(label . ': night', night ==? '#0b1026', normal)
    call Check(label . ': Normal can be read', s:Ratio(s:Hex(get(normal, 'guifg', '#000000')), night) >= 4.5, normal)
    let bad = []
    for g in hlget()
      let was = filter(eval(before.hl), {_, o -> o.name ==# g.name})
      if empty(was) || get(was[0], 'guifg', 'x') ==? get(was[0], 'guibg', 'y') || has_key(g, 'linksto') || g.name =~# '^Fuyumado\|EndOfBuffer\|Cursor$' || get(g, 'cleared', 0)
        continue
      endif
      let [fg, bg] = [s:Hex(get(g, 'guifg', '')), s:Hex(get(g, 'guibg', ''))]
      if fg !=# '' && (bg ==# '' || bg ==? night) && s:Ratio(fg, night) < 4.5
        call add(bad, [g.name, fg, printf('%.1f', s:Ratio(fg, night))])
      elseif get(g, 'guifg', '') ==# '' && bg !=# '' && s:Ratio(s:Hex(get(normal, 'guifg', '#000000')), bg) < 4.5
        call add(bad, [g.name, '', bg])
      endif
    endfor
    call Check(label . ': so can everything else', empty(bad), bad)
    FuyumadoStop!
    call CheckRestored(label, before)
  endfor

  " a dark colorscheme keeps its text colors
  for scheme in ['zaibatsu', 'habamax', 'retrobox']
    call s:Set(scheme, 'dark')
    let fg = map(copy(hlget()), {_, g -> [g.name, get(g, 'guifg', '')]})
    let bg = get(hlget('Normal')[0], 'guibg', '')
    call Fresh('dark')
    Fuyumado
    call Frames(2)
    let now = map(copy(hlget()), {_, g -> [g.name, get(g, 'guifg', '')]})
    let changed = filter(copy(fg), {_, p -> p[0] !~# '^Fuyumado' && p[1] !=? bg && index(now, p) < 0})
    call Check(scheme . ': text colors are as they were', empty(changed), changed)
    FuyumadoStop!
  endfor

  " our groups do not grow without end
  call s:Set('zaibatsu', 'dark')
  call Fresh('groups', {'tempo': 60, 'intro': 1})
  Fuyumado
  let most = 0
  for i in range(60)
    call Frames(25)
    let most = max([most, len(Info().prop_types)])
  endfor
  call Check('at most some hundred groups', most < 560 && Errors() == 0, [most, Errors()])
endfunc
call Main(function('s:Main'))
