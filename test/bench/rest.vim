" One Vim of rest.py: the plugin at rest with a held picture, the timer
" running by itself.  The options come from $REST_OPTS (a Vim dict).
" Writes 'live' when the window to measure begins and 'end' when it is over,
" each with the plugin's frame counts.

set nocompatible hidden noswapfile nomore shortmess=aoOtTIFcs laststatus=2 encoding=utf-8
set termguicolors background=dark number noruler noshowcmd
silent! colorscheme habamax
syntax off

let s:warm = str2float($REST_WARM)
let s:sec = str2float($REST_SEC)
silent! call test_srand_seed(str2nr($BENCH_SEED))

func! s:Write(name) abort
  let i = fuyumado#Info()
  let out = {'frames': i.stats.frames, 'total': i.stats.total, 'state': i.state,
        \ 'timer_ms': get(i, 'timer_ms', -1), 'phase': fuyumado#room#Debug().phase,
        \ 'flakes': fuyumado#snow#Debug().flakes, 'bg': get(hlget('Normal')[0], 'guibg', ''),
        \ 'clock': reltimefloat(reltime()), 'errors': i.errors, 'last_error': i.last_error,
        \ 'steps': s:steps}
  call writefile([json_encode(out)], $BENCH_OUT . '/' . a:name . '.tmp')
  call rename($BENCH_OUT . '/' . a:name . '.tmp', $BENCH_OUT . '/' . a:name)
endfunc

" How often the background of the night has changed.
let s:steps = 0
let s:last_bg = ''
func! s:Look(...) abort
  let bg = get(hlget('Normal')[0], 'guibg', '')
  let s:steps += bg !=# s:last_bg
  let s:last_bg = bg
endfunc

func! s:Begin(...) abort
  execute 'set rtp^=' . fnameescape($BENCH_PLUGIN)
  execute 'source' fnameescape($BENCH_PLUGIN . '/plugin/fuyumado.vim')
  Fuyumado
  call timer_start(2000, {-> fuyumado#room#SetPhase('hold', fuyumado#Info().ctx)})
  call timer_start(float2nr(s:warm * 1000), {-> s:Write('live')})
  call timer_start(100, function('s:Look'), {'repeat': -1})
  call timer_start(float2nr((s:warm + s:sec) * 1000), {-> s:Write('end')})
endfunc

call setline(1, map(range(300), {_, i -> i % 7 == 0 ? '' : repeat("\t", i % 4) . 'line ' . i . ' of(the, text) { return ' . repeat('x', i * 13 % 40) . ' }'}))
let g:fuyumado_state_dir = $BENCH_OUT . '/state'
let g:fuyumado_idle_sec = 0
let g:fuyumado_away_sec = 100000
let g:fuyumado_room_hold_sec = 100000
for [s:k, s:v] in items(eval(empty($REST_OPTS) ? '{}' : $REST_OPTS))
  let g:fuyumado_{s:k} = s:v
endfor
autocmd VimEnter * call timer_start(50, function('s:Begin'))
