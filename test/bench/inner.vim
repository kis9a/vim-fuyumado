" What one Vim of the benchmark does.  It only uses the commands and the
" options of the plugin, and Vim's own list of timers, so that it runs with
" any version.
"
" The plugin's timer is paused and its callback called by hand, so that every
" frame can be timed: the callback alone, and with the :redraw after it.

set nocompatible hidden noswapfile nomore shortmess=aoOtTIFcs laststatus=2 encoding=utf-8
set termguicolors background=dark number noruler noshowcmd
silent! colorscheme habamax
syntax off

let s:plugin = $BENCH_PLUGIN
let s:quick = $BENCH_QUICK ==# '1'
let s:out = {'scenes': {}, 'load': 0.0, 'start': 0.0, 'rss': []}
let s:timer = -1
let s:known = []
" A version whose timer fires once sets a new one in each frame: its frames
" are fuyumado#Tick(), and what it sets is paused after each.
let s:once = 0
silent! call test_srand_seed(str2nr($BENCH_SEED))

func! s:Ms(t) abort
  return reltimefloat(reltime(a:t)) * 1000
endfunc

" KB.  (On macOS ps does not count what has been compressed.)
func! s:Rss() abort
  if executable('footprint')
    let m = matchlist(system('footprint -p ' . getpid()), 'Footprint: \([0-9.]\+\) \([KMG]\)B')
    if !empty(m)
      return float2nr(str2float(m[1]) * {'K': 1, 'M': 1024, 'G': 1048576}[m[2]])
    endif
  endif
  return str2nr(trim(system('ps -o rss= -p ' . getpid())))
endfunc

" The plugin's timers.
func! s:Ours() abort
  return filter(timer_info(), 'index(s:known, v:val.id) < 0')
endfunc

" (paused: 1 to hold them, 0 to let them run)
func! s:Hold(paused) abort
  for t in s:Ours()
    call timer_pause(t.id, a:paused)
  endfor
endfunc

func! s:Call() abort
  if s:once
    call fuyumado#Tick()
    call s:Hold(1)
  else
    call s:Callback(s:timer)
  endif
endfunc

" One frame: [the callback, the callback and the redraw] in ms.
func! s:Frame() abort
  let t = reltime()
  if s:timer != -1
    call s:Call()
  endif
  let a = s:Ms(t)
  redraw
  return [a, s:Ms(t)]
endfunc

func! s:Scene(name, n, gap, ...) abort
  let [cb, all] = [[], []]
  for i in range(a:n)
    if a:0
      call call(a:1, [i])
    endif
    let [x, y] = s:Frame()
    call add(cb, x)
    call add(all, y)
    execute 'sleep ' . a:gap . 'm'
  endfor
  let s:out.scenes[a:name] = {'callback': cb, 'frame': all}
endfunc

" Frames that are not timed, for {sec} seconds of the plugin's phases.
func! s:Pass(sec) abort
  if s:timer == -1
    return
  endif
  let done = 0.0
  let t = reltime()
  while done < a:sec
    call s:Call()
    redraw
    sleep 4m
    let done += reltimefloat(reltime(t)) * g:fuyumado_tempo
    let t = reltime()
  endwhile
endfunc

func! s:Edit(i) abort
  call setline(1 + a:i % 20, "\tvalue" . a:i . ' := compute(' . a:i . ') // edited')
endfunc

func! Bench(...) abort
  let s:known = map(timer_info(), 'v:val.id')
  let t = reltime()
  if s:plugin !=# ''
    execute 'set rtp^=' . fnameescape(s:plugin)
    execute 'source' fnameescape(s:plugin . '/plugin/fuyumado.vim')
    let s:out.load = s:Ms(t)
    let t = reltime()
    Fuyumado
    let s:out.start = s:Ms(t)
    let new = s:Ours()
    let s:timer = new[0].id
    let s:Callback = new[0].callback
    let s:once = new[0].repeat != -1
    call s:Hold(1)
  endif
  let s:begin = reltime()
  let n = s:quick ? 25 : 60
  call s:Scene('start', n, 15)
  let g:fuyumado_tempo = 60
  call s:Pass(16)
  let g:fuyumado_tempo = 1
  call s:Scene('drift', n, 4)
  " 22 s of drifting, then 28 s of gathering, then the picture is held
  let g:fuyumado_tempo = 60
  call s:Pass(14)
  let g:fuyumado_tempo = 1
  call s:Scene('gather', n, 4)
  let g:fuyumado_tempo = 30
  call s:Pass(45)
  let g:fuyumado_tempo = 1
  call s:Scene('hold', n, 4)
  call add(s:out.rss, s:Rss())
  call s:Scene('edit', n, 4, 's:Edit')
  let g:fuyumado_tempo = 10
  call s:Pass(s:quick ? 10 : 25)
  let g:fuyumado_tempo = 1
  call s:Scene('bank', n, 4)
  for i in range(s:quick ? 60 : 250)
    call s:Frame()
  endfor
  call add(s:out.rss, s:Rss())
  if s:timer != -1
    call s:Hold(0)
  endif
  call s:Write('live')
endfunc

" A shooting star needs 20 seconds since the start.
func! BenchMeteor() abort
  stopinsert
  if s:timer != -1
    call s:Hold(1)
  endif
  if !s:quick
    let left = 21.0 - reltimefloat(reltime(s:begin))
    if left >= 0.001
      execute 'sleep ' . float2nr(left * 1000) . 'm'
    endif
    let g:fuyumado_meteor_interval = [0.1, 0.1]
    call s:Scene('meteor', 40, 25)
  endif
  call s:Write('end')
  if s:plugin !=# ''
    silent! FuyumadoStop!
  endif
  qall!
endfunc

func! s:Write(name) abort
  call writefile([json_encode(s:out)], $BENCH_OUT . '/' . a:name . '.tmp')
  call rename($BENCH_OUT . '/' . a:name . '.tmp', $BENCH_OUT . '/' . a:name)
endfunc

call setline(1, map(range(300), {_, i -> i % 7 == 0 ? '' : repeat("\t", i % 4) . 'line ' . i . ' of(the, text) { return ' . repeat('x', i * 13 % 40) . ' }'}))
let g:fuyumado_state_dir = $BENCH_OUT . '/state'
let g:fuyumado_idle_sec = 0
let g:fuyumado_away_sec = 100000
let g:fuyumado_tempo = 1
let g:fuyumado_room_hold_sec = 100000
" all of the work, however long it takes
let g:fuyumado_frame_budget_ms = 100000
autocmd VimEnter * call timer_start(50, 'Bench')
