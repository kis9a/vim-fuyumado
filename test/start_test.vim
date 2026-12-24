execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')
execute 'set rtp+=' . fnameescape(expand('<sfile>:p:h'))

" What the plugin says where it cannot run.
func s:Main() abort
  call Code()
  call Check('the commands', exists(':Fuyumado') == 2 && exists(':FuyumadoStop') == 2 && exists(':FuyumadoStats') == 2)
  call Fresh('start')
  Fuyumado
  call Check('already running', execute('Fuyumado') =~# 'already running')
  FuyumadoStop!
  call Check('no frames yet', execute('FuyumadoStats') =~# 'frames')
  call writefile(readfile(g:root . '/doc/fuyumado.txt'), g:tmp . '/fuyumado.txt')
  let msg = ''
  try
    execute 'helptags ' . fnameescape(g:tmp)
  catch
    let msg = v:exception
  endtry
  call Check('helptags', msg ==# '' && filereadable(g:tmp . '/tags'), msg)
  if !g:has_clock
    return
  endif
  let tags = filter(map(readfile(g:tmp . '/tags'), 'matchstr(v:val, "^g:fuyumado_\\S*")'), 'v:val !=# ""')
  let missing = filter(map(copy(fuyumado#config#Names()), '"g:fuyumado_" . v:val'), 'index(tags, v:val) < 0')
  let extra = filter(copy(tags), {_, t -> index(fuyumado#config#Names(), t[len('g:fuyumado_'):]) < 0})
  call Check('every option is in the help, and no other', empty(missing) && empty(extra), [missing, extra])

  if executable('nvim')
    let cmd = ['nvim', '--headless', '-u', 'NONE', '-i', 'NONE', '--cmd', 'set rtp^=' . fnameescape(g:root),
          \ '-c', 'runtime plugin/fuyumado.vim', '-c', 'Fuyumado', '-c', 'FuyumadoStop!', '-c', 'qa!']
    let out = system(join(map(cmd, 'shellescape(v:val)'), ' ') . ' 2>&1 </dev/null')
    call Check('Neovim: says so, without an error', v:shell_error == 0 && out =~# 'does not run in Neovim' && out !~# 'E\d\+:', out)
  else
    call Note('nvim is not here: not checked')
  endif
endfunc
call Main(function('s:Main'))
