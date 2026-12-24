" Shared by the tests.  Each test file sources this first and calls Finish()
" last.  Time is the test's own: Frames() moves it on.

let g:root = empty($FUYUMADO_ROOT) ? expand('<sfile>:p:h:h') : $FUYUMADO_ROOT
let g:tmp = $FUYUMADO_TMP
execute 'set rtp^=' . fnameescape(g:root)
set hidden noswapfile termguicolors columns=100 lines=30
runtime plugin/fuyumado.vim

let s:out = []
let s:failed = 0
let s:now = 1000.0
" (the checks also run on older versions, to see them fail: no clock there)
let g:has_clock = filereadable(g:root . '/autoload/fuyumado/util.vim')

func! Check(name, ok, ...) abort
  let s:failed += !a:ok
  call add(s:out, (a:ok ? 'ok   ' : 'FAIL ') . a:name . (a:0 && !a:ok ? '  (' . string(a:1) . ')' : ''))
endfunc

func! Note(text) abort
  call add(s:out, 'note ' . a:text)
endfunc

func! Finish() abort
  call writefile(s:out + ['end'], g:tmp . '/out')
  execute s:failed ? 'cquit' : 'qall!'
endfunc

" Run {F}'s checks and quit.  Vim is still starting: there is no main loop, so
" events such as TextChanged are sent by the tests.
func! Main(F) abort
  call Run(a:F)
  call Finish()
endfunc

" An exception is a failure, too.
func! Run(F) abort
  try
    call a:F()
  catch
    call Check('no exception', 0, v:exception . ' at ' . v:throwpoint)
  endtry
  silent! FuyumadoStop!
endfunc

" {n} frames, {sec} seconds apart (what a frame takes by default).
func! Frames(n, ...) abort
  let sec = a:0 ? a:1 : 0.12
  for i in range(a:n)
    let s:now += sec
    if g:has_clock
      call fuyumado#util#TestClock(s:now)
    else
      execute 'sleep ' . (empty($FUYUMADO_OLD_MS) ? 5 : $FUYUMADO_OLD_MS) . 'm'
    endif
    call fuyumado#Tick()
  endfor
endfunc

func! Seed(n) abort
  if g:has_clock
    call fuyumado#util#TestClock(s:now)
    call fuyumado#util#TestSeed(a:n)
  endif
endfunc

" Stopped, and the options as a test wants them: {name} is the state's.
func! Fresh(name, ...) abort
  silent! FuyumadoStop!
  for k in filter(keys(g:), 'v:val =~# "^fuyumado_"')
    execute 'unlet g:' . k
  endfor
  let g:fuyumado_interval_ms = 5000
  let g:fuyumado_frame_budget_ms = 100000
  let g:fuyumado_intro = 0
  let g:fuyumado_outro = 0
  let g:fuyumado_idle_sec = 0
  " the night stays the same color (test/drift_test.vim lets it wander)
  let g:fuyumado_night_shift_sec = 0
  " no faint stars, no glints (test/twinkle_test.vim has them)
  let g:fuyumado_twinkle = 0
  for [k, v] in items(a:0 ? a:1 : {})
    let g:fuyumado_{k} = v
  endfor
  call Seed(a:0 > 1 ? a:2 : 1)
endfunc

func! Info() abort
  return extend({'last_error': '', 'ctx': {'rows': winheight(0), 'cols': winwidth(0) - 4}}, fuyumado#Info())
endfunc

func! Errors() abort
  return Info().errors
endfunc

" What :FuyumadoStop must put back.
func! Snapshot() abort
  return {
        \ 'hl': string(filter(hlget(), 'v:val.name !~# "^Fuyumado"')),
        \ 'own': filter(hlget(), 'v:val.name =~# "^Fuyumado" && !get(v:val, "cleared", 0)'),
        \ 'popups': popup_list(),
        \ 'types': prop_type_list(),
        \ 'props': prop_list(1, {'end_lnum': -1}),
        \ 'timers': len(timer_info()),
        \ 'augroup': exists('#fuyumado'),
        \ }
endfunc

func! CheckRestored(label, before) abort
  let after = Snapshot()
  for k in sort(keys(after))
    call Check(a:label . ': ' . k . ' as before', after[k] ==# a:before[k], k ==# 'hl' ? HlDiff(a:before.hl, after.hl) : after[k])
  endfor
  call Check(a:label . ': not running', !Info().running)
endfunc

func! HlDiff(a, b) abort
  let [a, b] = [{}, {}]
  for [d, text] in [[a, a:a], [b, a:b]]
    for g in eval(text)
      let d[g.name] = g
    endfor
  endfor
  return filter(b, 'v:val != get(a, v:key, {})')
endfunc

" The points on the screen: [[line, col, char], ...].
func! Points() abort
  let pts = []
  for id in popup_list()
    let p = popup_getpos(id)
    if empty(p) || !p.visible || index(Info().popups, id) < 0
      continue
    endif
    let mask = get(popup_getoptions(id), 'mask', [])
    let i = 0
    for ch in split(getbufline(winbufnr(id), 1)[0], '\zs')
      let i += 1
      if empty(filter(copy(mask), 'i >= v:val[0] && i <= v:val[1]')) && ch !=# ' '
        call add(pts, [p.line, p.col + i - 1, ch])
      endif
    endfor
  endfor
  return pts
endfunc

" The screen without the points.
func! Under() abort
  let ids = filter(Info().popups, 'get(popup_getpos(v:val), "visible", 0)')
  for id in ids
    call popup_hide(id)
  endfor
  redraw!
  let rows = map(range(1, &lines), {_, r -> map(range(1, &columns), {_, c -> screenstring(r, c)})})
  for id in ids
    call popup_show(id)
  endfor
  redraw!
  return rows
endfunc

" Points that hide something Vim shows, or lie between two words.  Returns
" [how many points, those on text, those in gaps].
func! Judge() abort
  redraw!
  let pts = Points()
  let screen = Under()
  let wi = getwininfo(win_getid())[0]
  let x0 = wi.wincol + wi.textoff - 1
  let x1 = wi.wincol + wi.width - 2
  let [on, gap] = [[], []]
  for [l, c, ch] in pts
    let row = screen[l - 1]
    if row[c - 1] !=# ' ' && row[c - 1] !=# ''
      call add(on, [l, c, ch, row[c - 1]])
    elseif row[c - 1] ==# '' && c > 1
      " the second half of a wide character, or a cell never drawn
      if strdisplaywidth(row[c - 2]) > 1
        call add(on, [l, c, ch, row[c - 2]])
      endif
    elseif c - 2 >= x0 && join(row[x0 : c - 2], '') =~# '\S' && c <= x1 && join(row[c : x1], '') =~# '\S'
      call add(gap, [l, c, ch])
    endif
  endfor
  return [len(pts), on, gap]
endfunc

" A small Go file to draw on.
func! Code() abort
  let file = g:tmp . '/inn.go'
  call writefile(['package inn', '', 'type Room struct {', "\tNumber int",
        \ "\tGuest  string", '}', '', 'func Open(n int) []Room {',
        \ "\trooms := make([]Room, n)", "\tfor i := range rooms {",
        \ "\t\trooms[i].Number = i + 1", "\t}", "\treturn rooms", '}'], file)
  execute 'edit! ' . fnameescape(file)
  set number
  syntax on
  normal! gg
endfunc

" Until the room is in {phase}.
func! UntilPhase(phase) abort
  let n = 0
  while fuyumado#room#Debug().phase !=# a:phase && n < 1500
    call Frames(1)
    let n += 1
  endwhile
  return n < 1500
endfunc
