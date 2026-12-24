" fuyumado.vim - a winter window for a Vim left open on a December night
if exists('g:loaded_fuyumado')
  finish
endif
let g:loaded_fuyumado = 1

" Why it cannot run here, or ''.
function! s:Missing() abort
  if has('nvim')
    return 'this plugin is for Vim and does not run in Neovim'
  elseif v:version < 901 || !has('vim9script')
    return 'needs Vim 9.1 or later'
  endif
  let l:lacks = filter(['timers', 'popupwin', 'textprop', 'float', 'reltime'], '!has(v:val)')
  return empty(l:lacks) ? '' : 'needs Vim with +' . join(l:lacks, ' +')
endfunction

let s:missing = s:Missing()
if s:missing !=# ''
  let s:say = 'echo ' . string('fuyumado: ' . s:missing)
  execute 'command! -bar       Fuyumado     ' s:say
  execute 'command! -bar -bang FuyumadoStop ' s:say
  execute 'command! -bar       FuyumadoStats' s:say
  if has('nvim')
    echomsg 'fuyumado: ' . s:missing
  endif
  finish
endif

command! -bar       Fuyumado      call fuyumado#Start()
command! -bar -bang FuyumadoStop  call fuyumado#Stop(<bang>0)
command! -bar       FuyumadoStats call fuyumado#Stats()
