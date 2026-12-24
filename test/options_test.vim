execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')
execute 'set rtp+=' . fnameescape(expand('<sfile>:p:h'))

" An option of a wrong type or an extreme value: the default or the limit.
func s:Main() abort
  call Code()
  let before = Snapshot()
  let wrong = ['x', '', [], {}, v:null, v:none, v:true, -1, 0, 1.0e308, -1.0e308, 1 / 0.0, -1 / 0.0, 0.0 / 0.0, 99999999999, ['a', 'b'],
        \ [1, 2, 3], [0, 0], [5, 1], ['#ffffff'], '#fff', '#zzzzzz', 'NoSuchColor', ['snow', 1], [[]]]
  let names = ['layers', 'tempo', 'interval_ms', 'frame_budget_ms', 'night_bg', 'intro', 'outro', 'intro_scale', 'idle_sec',
        \ 'away_sec', 'back_sec', 'cursor', 'meteor', 'meteor_interval', 'snow_density', 'snow_speed',
        \ 'snow_colors', 'snow_drift_colors', 'room_items', 'room_hold_sec', 'room_log_sec', 'rest_ms', 'snow_wind', 'snow_crystals']
  for name in names
    for v in wrong
      call Fresh('opt', {'intro': 1})
      let $HOME = g:tmp
      let g:fuyumado_{name} = v
      let label = name . ' = ' . string(v)
      let msg = ''
      try
        silent Fuyumado
        silent call Frames(6, 0.5)
        let ok = Info().running && Info().errors == 0
        let why = Info().last_error
        silent! FuyumadoStop
        silent! FuyumadoStop!
      catch
        let ok = 0
        let why = v:exception
      endtry
      " (only what fails is worth a line)
      if !ok || Info().running || Snapshot() != before
        call Check(label, 0, [ok, why, Info().running])
      endif
    endfor
    call Check(name . ': survives everything', 1)
  endfor

  " what comes of some of them
  call Fresh('warn')
  let g:fuyumado_layers = 'snow'
  let msg = execute('Fuyumado')
  call Check('layers = "snow": the default, with a warning', Info().active == ['stars', 'snow', 'room'] && msg =~# 'fuyumado_layers', msg)
  call Fresh('interval', {'interval_ms': 0})
  Fuyumado
  call Check('interval_ms = 0: the least', timer_info(Info().timer)[0].time >= 20, timer_info(Info().timer))
  call Fresh('named', {'snow_colors': ['red', 'Grey50', '#123456'], 'night_bg': 'Navy'})
  silent Fuyumado
  call Check('color names', get(hlget('FuyumadoSnow0')[0], 'guifg', '') ==? '#ff0000' && get(hlget('Normal')[0], 'guibg', '') ==? '#000080',
        \ [hlget('FuyumadoSnow0'), hlget('Normal')])
  call Fresh('nonight', {'night_bg': ''})
  Fuyumado
  call Frames(2)
  call Check('night_bg = "": the colors stay', Snapshot().hl ==# before.hl)

  " 'encoding'
  call Fresh('enc')
  set encoding=latin1
  let msg = execute('Fuyumado')
  set encoding=utf-8
  call Check('not utf-8: says so and does not run', msg =~# 'utf-8' && !Info().running, msg)
endfunc
call Main(function('s:Main'))
