execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')
execute 'set rtp+=' . fnameescape(expand('<sfile>:p:h'))

" Whatever fails, the others go on, nothing stays on the screen, and
" :FuyumadoStop works.
func s:Stops(label, before) abort
  for cmd in ['FuyumadoStop', 'FuyumadoStop!']
    let msg = ''
    try
      silent execute cmd
    catch
      let msg = v:exception
    endtry
    call Check(a:label . ': :' . cmd . ' does not fail', msg ==# '', msg)
  endfor
  call CheckRestored(a:label, a:before)
endfunc

func s:Main() abort
  call Code()
  call fuyumado#Register('bad', 'bad', 30)
  let before = Snapshot()
  for where in ['Init', 'Update', 'Cells', 'Event', 'Clear']
    call Fresh('bad', {'layers': ['bad', 'snow']})
    let g:bad_in = where
    silent Fuyumado
    silent call Frames(3)
    call Check('bad ' . where . ': it runs', Info().running)
    let n = len(fuyumado#snow#Cells('snow', {}))
    silent call Frames(20)
    " (an event for the layers: the state changes)
    silent call fuyumado#Activity()
    call Check('bad ' . where . ': the others go on', n > 0 && len(Points()) > 5 && Info().stats.layers.snow.n > 15)
    if index(['Update', 'Cells', 'Init'], where) >= 0
      call Check('bad ' . where . ': a layer that keeps failing is dropped', Info().active == ['snow'], Info().active)
    endif
    call s:Stops('bad ' . where, before)
  endfor
  unlet g:bad_in

  " cells that are none
  for cells in [[[1]], [['x', 1, 'a', 'Error']], [1], [[1, 1, 'ZZZZ', 'Error']], [[1, 60, '', 'Error']], [[5, 70, '•', 'NoSuchGroup']], [[1, 1, 1, 1]]]
    call Fresh('cells', {'layers': ['bad', 'snow']})
    let g:bad_cells = cells
    silent Fuyumado
    silent call Frames(8)
    redraw
    let wide = filter(Points(), 'strwidth(v:val[2]) != 1')
    call Check('cells ' . string(cells) . ': the snow goes on', len(Points()) > 5 && empty(wide), [len(Points()), wide])
    call s:Stops('cells ' . string(cells), before)
  endfor
  unlet g:bad_cells

  " a module that is not there
  call fuyumado#Register('missing', 'nosuchmodule', 5)
  call Fresh('missing', {'layers': ['missing', 'snow']})
  silent Fuyumado
  silent call Frames(5)
  call Check('a missing module: the snow falls', Info().running && Info().active == ['snow'], Info().active)
  call s:Stops('a missing module', before)

  " options that go wrong while it runs, and the text scrolls
  call setline(1, repeat(getline(1, '$'), 5))
  call Fresh('midway', {'tempo': 30, 'snow_density': 4})
  Fuyumado
  call Frames(20)
  let g:fuyumado_snow_speed = 'x'
  let g:fuyumado_tempo = []
  normal! 7Gzt
  redraw
  silent call Frames(10)
  let j = Judge()
  call Check('a wrong option midway: no old points on text', empty(j[1]) && empty(j[2]), j)
  call Check('a wrong option midway: it goes on', Info().running && Errors() == 0)
  call s:Stops('a wrong option midway', before)

  " the groups and the autocommands are gone
  call Fresh('cleared')
  Fuyumado
  call Frames(3)
  autocmd! fuyumado
  augroup! fuyumado
  call s:Stops('the augroup was deleted', before)

  " a property type is taken away
  call Fresh('proptype')
  Fuyumado
  call Frames(3)
  for t in prop_type_list()
    call prop_type_delete(t)
  endfor
  silent call Frames(10)
  redraw
  call Check('property types deleted: it goes on or stops', !Info().running || len(Points()) > 0, Info())
  call s:Stops('property types deleted', before)

  " the scripts are sourced again
  for f in glob(g:root . '/autoload/**/*.vim', 0, 1) + [g:root . '/plugin/fuyumado.vim']
    call Fresh('resource')
    Fuyumado
    call Frames(3)
    execute 'source' fnameescape(f)
    call Frames(3)
    call Check(fnamemodify(f, ':t') . ' sourced again: it goes on', Info().running && Errors() == 0 && len(Points()) > 5, Info().last_error)
    call s:Stops(fnamemodify(f, ':t') . ' sourced again', before)
  endfor

  " messages in a frame: one, and it fits
  call Fresh('message', {'layers': ['bad', 'snow']})
  let g:bad_in = 'Update'
  let columns = &columns
  set columns=60
  Fuyumado
  let msg = execute('call Frames(1)')
  let all = filter(split(msg, "\n"), 'v:val !=# ""')
  call Check('one message a frame, short enough', len(all) == 1 && strdisplaywidth(all[0]) <= v:echospace, all)
  let [g:fuyumado_snow_speed, g:fuyumado_tempo] = ['x', 'y']
  let all = filter(split(execute('call Frames(1)'), "\n"), 'v:val !=# ""')
  call Check('also when two things are wrong', len(all) == 1 && strdisplaywidth(all[0]) <= v:echospace, all)
  let &columns = columns
  unlet g:bad_in
  call s:Stops('messages', before)

  " options of a modeline are set in the sandbox
  call Fresh('modeline', {'tempo': 30})
  Fuyumado
  call Frames(10)
  call writefile(["\tcode", 'vim: set list ts=3 nowrap:'], g:tmp . '/modeline.txt')
  set modeline
  execute 'edit ' . fnameescape(g:tmp . '/modeline.txt')
  call Frames(3)
  let j = Judge()
  call Check('a modeline: no errors', &ts == 3 && Errors() == 0 && empty(j[1]) && j[0] > 0, [Info().last_error, j])
  set ts=8 nolist
  bwipeout
  call s:Stops('a modeline', before)

  " stopping what does not run
  call s:Stops('stopped twice', before)
endfunc
call Main(function('s:Main'))
