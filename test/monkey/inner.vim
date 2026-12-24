" Loaded in both Vims under test (with and without the plugin).  Talks to
" monkey.py over a channel.  Env: MK_ROLE (plugin|control), MK_SOCK,
" MK_PLUGIN (root of the plugin), MK_STATE, MK_SEED.
set nocompatible
let g:mk = {'ack': 0, 'role': $MK_ROLE}
let g:mk_tick_max = 0.0
set noswapfile nobackup nowritebackup viminfo= nomore shortmess+=I hidden clipboard=
set noundofile history=200 ttimeout ttimeoutlen=20 timeoutlen=300 mouse= novisualbell belloff=all
set t_RV= t_u7= t_RB= t_RF= t_RS= t_SH= t_RK=
set encoding=utf-8
call test_srand_seed(str2nr($MK_SEED))
for s:m in ['n', 'x', 's', 'i', 'c', 't', 'o']
  execute s:m .. 'noremap <C-_> <Cmd>let g:mk.ack = 1<CR>'
endfor
if $MK_ROLE ==# 'plugin'
  execute 'set rtp^=' .. fnameescape($MK_PLUGIN)
  let g:fuyumado_state_dir = $MK_STATE
else
  " the control: the same commands, doing nothing
  command! -bar Fuyumado let g:mk_dummy = 1
  command! -bar -bang FuyumadoStop let g:mk_dummy = 1
  command! -bar FuyumadoStats let g:mk_dummy = 1
  let g:loaded_fuyumado = 1
endif
filetype plugin indent on
syntax on

function! MkNotify(n) abort
  if g:mk.role ==# 'plugin'
    for i in range(a:n)
      call fuyumado#Activity()
    endfor
  endif
endfunction

" Vim stops accepting autoload functions that do not exist: ask politely.
function! MkInfo() abort
  if g:mk.role !=# 'plugin' || !exists('*fuyumado#Info')
    return {}
  endif
  let i = fuyumado#Info()
  return {'running': i.running, 'stopping': i.stopping, 'errors': i.errors,
        \ 'popups': len(i.popups), 'types': len(i.prop_types),
        \ 'frames': get(i.stats, 'frames', 0), 'total': get(i.stats, 'total', 0.0),
        \ 'max': get(i.stats, 'max', 0.0), 'thinned': get(i.stats, 'thinned', 0),
        \ 'layers': get(i.stats, 'layers', {}),
        \ 'timer': i.timer != -1 && !empty(timer_info(i.timer)) ? timer_info(i.timer)[0].callback != v:null : 0}
endfunction

function! MkAck0() abort
  let g:mk.ack = 0
  return 1
endfunction

function! MkAck() abort
  return [g:mk.ack, mode(1)]
endfunction

function! MkFeed(keys) abort
  let g:mk.ack = 0
  call feedkeys(a:keys .. "\<C-_>", 't')
  return 1
endfunction

function! MkFeedCmd(cmd) abort
  let g:mk.ack = 0
  call feedkeys("\<Cmd>" .. a:cmd .. "\<CR>\<C-_>", 't')
  return 1
endfunction

" A cheap look at what the user sees of the editing state, after each op.
function! MkQuick() abort
  let n = line('$')
  if &buftype ==# 'terminal'
    return {'mode': mode(1), 'win': [tabpagenr(), tabpagenr('$'), winnr(), winnr('$')], 'bt': &buftype,
          \ 'size': [winheight(0), winwidth(0), &lines, &columns]}
  endif
  return {'mode': mode(1), 'pos': getcurpos()[1:], 'tick': b:changedtick, 'lines': n,
        \ 'sha': n <= 3000 ? sha256(join(getline(1, '$'), "\n")) : '', 'cmdline': getcmdline(),
        \ 'cmdpos': getcmdpos(),
        \ 'rec': reg_recording(), 'win': [tabpagenr(), tabpagenr('$'), winnr(), winnr('$')],
        \ 'size': [winheight(0), winwidth(0), &lines, &columns], 'mod': &modified,
        \ 'pum': pumvisible(), 'bt': &buftype, 'cw': getcmdwintype(), 'bg': &background,
        \ 'vis': mode() =~# "[vV\<C-v>]" ? getpos('v')[1:2] : []}
endfunction

function! MkMessages() abort
  return [split(execute('messages'), "\n"), v:errmsg, get(MkInfo(), 'errors', 0)]
endfunction

let s:skipopt = ['channel', 'guifont', 'printdevice', 'term', 'window', 'ttytype', 'runtimepath', 'maxmem', 'maxmemtot']
function! s:Opts(scope) abort
  let d = {}
  for o in getcompletion('', 'option')
    if o =~# '^\%(no\|inv\)\|^t_\|^all$\|^termcap$' && !exists('+' .. o) || index(s:skipopt, o) >= 0
      continue
    endif
    if !exists('&' .. o)
      continue
    endif
    try
      let d[o] = string(eval('&' .. a:scope .. ':' .. o))
    catch
    endtry
  endfor
  return d
endfunction

function! s:Rank() abort
  let r = {}
  let i = 0
  for b in getbufinfo()
    if getbufvar(b.bufnr, '&buftype') ==# 'popup'
      continue
    endif
    let i += 1
    let r[b.bufnr] = i
  endfor
  return r
endfunction

function! s:Layout(l, ids) abort
  if a:l[0] ==# 'leaf'
    return ['leaf', index(a:ids, a:l[1])]
  endif
  return [a:l[0], map(copy(a:l[1]), 's:Layout(v:val, a:ids)')]
endfunction

" Everything that has to be the same with and without the plugin.
function! MkSnap() abort
  let rank = s:Rank()
  let s = {}
  let s.mode = mode(1)
  let s.opt_global = s:Opts('g')
  let s.opt_local = s:Opts('l')
  let s.hl = {}
  for h in hlget()
    if get(h, 'cleared', 0)
      continue
    endif
    let c = copy(h)
    call remove(c, 'id')
    let s.hl[h.name] = string(c)
  endfor
  let s.popups = len(popup_list())
  let s.timers = len(timer_info())
  let s.augroups = sort(getcompletion('', 'augroup'))
  let s.autocmds = sort(map(autocmd_get(), 'v:val.group .. "|" .. v:val.event .. "|" .. v:val.pattern .. "|" .. v:val.cmd'))
  let s.proptypes = sort(prop_type_list())
  let s.bufs = []
  for b in getbufinfo()
    let n = b.bufnr
    if !has_key(rank, n)
      continue
    endif
    let bt = getbufvar(n, '&buftype')
    let e = {'name': fnamemodify(b.name, ':t'), 'bt': bt, 'listed': b.listed, 'loaded': b.loaded,
          \ 'n': rank[n]}
    if bt !=# 'terminal' && b.loaded
      let e.modified = b.changed
      let e.tick = b.changedtick
      let e.lines = b.linecount
      let e.sha = sha256(join(getbufline(n, 1, '$'), "\n"))
      let ut = undotree(n)
      let e.undo = [ut.seq_last, ut.seq_cur, ut.save_last, ut.save_cur, len(ut.entries)]
      let e.marks = string(map(getmarklist(n), '[v:val.mark, v:val.pos[1:]]'))
      let e.props = len(prop_list(1, {'bufnr': n, 'end_lnum': -1}))
      let e.types = len(prop_type_list({'bufnr': n}))
      let e.signs = len(sign_getplaced(n, {'group': '*'})[0].signs)
      let e.bvars = join(sort(filter(keys(getbufvar(n, '')), 'v:val !=# "changedtick"')), ',')
      let cl = getchangelist(n)
      let e.changelist = empty(cl) ? '' : string(cl)
    endif
    call add(s.bufs, e)
  endfor
  let s.gmarks = string(map(filter(getmarklist(), 'v:val.mark =~# "[A-Z]"'), '[v:val.mark, v:val.pos[1:], fnamemodify(v:val.file, ":t")]'))
  let s.regs = {}
  for r in split('0123456789abcdefghijklmnopqrstuvwxyz"-.:/', '\zs') + ['%', '#']
    let s.regs[r] = string([getreg(r, 1, 1), getregtype(r)])
  endfor
  let s.search = [@/, v:hlsearch, v:searchforward, string(getcharsearch())]
  let s.hist = {}
  for h in [':', '/', '=', '@']
    let s.hist[h] = join(map(range(-5, -1), 'histget(h, v:val)'), "\n")
  endfor
  let s.tabs = []
  for t in range(1, tabpagenr('$'))
    let ids = map(filter(getwininfo(), 'v:val.tabnr == t'), 'v:val.winid')
    let e = {'layout': string(s:Layout(winlayout(t), ids)), 'cur': tabpagewinnr(t), 'wins': []}
    for id in ids
      let i = getwininfo(id)[0]
      let jl = getjumplist(id)
      call add(e.wins, {'buf': get(rank, i.bufnr, -1), 'h': i.height, 'w': i.width, 'textoff': i.textoff,
            \ 'top': i.topline, 'cur': string(getcurpos(id)[1:]),
            \ 'jumps': string([map(jl[0], '[get(rank, v:val.bufnr, -1), v:val.lnum, v:val.col]'), jl[1]]),
            \ 'opts': s:WinOpts(id)})
    endfor
    call add(s.tabs, e)
  endfor
  let s.view = string(winsaveview())
  let s.curtab = tabpagenr()
  let s.qf = [len(getqflist()), getqflist({'title': 1}).title, getqflist({'nr': '$'}).nr]
  let s.cmds = join(sort(getcompletion('', 'command')), ' ')
  let s.gvars = join(sort(filter(keys(g:), 'v:val !~# "^\\%(mk\\|fuyumado\\|loaded_fuyumado\\)"')), ',')
  let s.maps = len(maplist())
  let s.rec = reg_recording()
  let s.errmsg = v:errmsg
  let s.colors = get(g:, 'colors_name', '')
  let s.info = MkInfo()
  return s
endfunction

function! s:WinOpts(id) abort
  let d = {}
  for o in ['wrap', 'list', 'number', 'relativenumber', 'foldenable', 'foldmethod', 'foldlevel', 'foldcolumn',
        \ 'conceallevel', 'signcolumn', 'cursorline', 'diff', 'spell', 'scrollbind', 'linebreak',
        \ 'breakindent', 'showbreak', 'winhighlight', 'wincolor', 'colorcolumn', 'rightleft', 'smoothscroll', 'virtualedit']
    let d[o] = string(gettabwinvar(0, win_id2win(a:id) == 0 ? 0 : win_id2win(a:id), '&' .. o))
  endfor
  return string(d)
endfunction

function! s:Grab() abort
  let g = []
  for r in range(1, &lines)
    call add(g, map(range(1, &columns), 'screenstring(r, v:val)'))
  endfor
  return g
endfunction

" What the plugin draws over: the screen with its popups against the screen
" without them, taken at once.  tick: run one frame first (0: as it is).
function! MkOverlap(tick) abort
  if g:mk.role !=# 'plugin' || !exists('*fuyumado#Info') || mode() !~# "^[niRvV\<C-v>]" || pumvisible()
    return {}
  endif
  if &lines * &columns > 20000
    return {}
  endif
  let i = fuyumado#Info()
  if !i.running || &buftype ==# 'terminal' || getcmdwintype() != ''
    return {}
  endif
  if a:tick
    redraw
    let before = [i.errors, get(i.stats, 'thinned', 0)]
    call fuyumado#Tick()
    let i = fuyumado#Info()
    let g:mk.tick = [i.errors > before[0], get(i.stats, 'thinned', 0) > before[1]]
    if !i.running
      return {}
    endif
  endif
  redraw
  redrawstatus!
  let A = s:Grab()
  let shown = filter(copy(i.popups), '!empty(popup_getpos(v:val)) && popup_getpos(v:val).visible')
  for p in shown
    call popup_hide(p)
  endfor
  redraw
  redrawstatus!
  let B = s:Grab()
  for p in shown
    call popup_show(p)
  endfor
  redraw
  let w = getwininfo(win_getid())[0]
  let r0 = w.winrow + get(w, 'winbar', 0)
  let r1 = r0 + w.height - 1
  let c0 = w.wincol + w.textoff
  let c1 = w.wincol + w.width - 1
  let diff = {'n': 0, 'text': [], 'gap': [], 'decor': [], 'outside': [], 'cursor': [], 'near': [],
        \ 'text_n': 0, 'gap_n': 0, 'decor_n': 0, 'outside_n': 0, 'ctx': {},
        \ 'popups': len(shown), 'size': [&lines, &columns, w.height, w.width, w.textoff]}
  " cells that show a character of the buffer
  let text = {}
  let dirty = {}
  for r in range(1, &lines)
    if A[r - 1] !=# B[r - 1]
      let dirty[r] = 1
    endif
  endfor
  if empty(dirty)
    return diff
  endif
  let lnum = line('w0')
  while lnum <= line('w$')
    if foldclosed(lnum) > 0
      let lnum = foldclosedend(lnum) + 1
      continue
    endif
    let b = 1
    for ch in split(getline(lnum)[:4000], '\zs')
      if ch !~# '^\s$'
        let p = screenpos(win_getid(), lnum, b)
        if p.row > 0 && p.col > 0
          for c in range(p.col, max([p.col, p.endcol]))
            let text[p.row .. ',' .. c] = 1
          endfor
        elseif p.row == 0 && b > 1 && !&wrap
          if virtcol([lnum, b]) > c1 + winsaveview().leftcol + 50
            break
          endif
        endif
      endif
      let b += len(ch)
    endfor
    let lnum += 1
  endwhile
  let cr = r0 + winline() - 1
  for rk in keys(dirty)
    let r = str2nr(rk)
    let cols = filter(range(c0, c1), 'has_key(text, r .. "," .. v:val)')
    for c in range(1, &columns)
      if A[r - 1][c - 1] ==# B[r - 1][c - 1]
        continue
      endif
      let diff.n += 1
      let what = [r, c, A[r - 1][c - 1], B[r - 1][c - 1]]
      if r < r0 || r > r1 || c < c0 || c > c1
        " the message line goes with a redraw; only the plugin's own points count
        if r <= &lines - &cmdheight && what[2] =~# '^[·∙•●°˙⠀-⣿]$' && what[3] !~# '^[·∙•●°˙⠀-⣿]$'
          call add(diff.outside, what)
        endif
      elseif has_key(text, r .. ',' .. c)
        call add(diff.text, what)
      elseif B[r - 1][c - 1] ==# '~' && c == c0 && cols == [] && r > r0
        " the ~ after the end of the buffer
        let diff.eob = get(diff, 'eob', 0) + 1
      elseif B[r - 1][c - 1] !=# ' '
        call add(diff.decor, what)
      elseif !empty(cols) && c > cols[0] && c < cols[-1]
        call add(diff.gap, what)
      endif
    endfor
  endfor
  for k in ['text', 'gap', 'decor', 'outside']
    let diff[k .. '_n'] = len(diff[k])
    if !empty(diff[k])
      let r = diff[k][0][0]
      let diff[k .. '_row'] = [join(A[r - 1], ''), join(B[r - 1], '')]
    endif
    let diff[k] = diff[k][:3]
  endfor
  let diff.ctx = {'layers': i.active, 'tick_error': a:tick ? g:mk.tick[0] : 0, 'thinned_now': a:tick ? g:mk.tick[1] : 0, 'cols_of_text': w.width - w.textoff, 'wrap': &wrap, 'list': &list, 'lbr': &linebreak, 'bri': &breakindent, 'sbr': &showbreak,
        \ 'cole': &conceallevel, 'ts': &tabstop, 'vts': &vartabstop, 'diff': &diff, 'fold': &foldenable, 'rl': &rightleft,
        \ 'sms': exists('+smoothscroll') ? &smoothscroll : 0, 'bt': &buftype, 'ft': &filetype, 'nu': &number,
        \ 'left': winsaveview().leftcol, 'skip': winsaveview().skipcol, 'thinned': get(i.stats, 'thinned', 0),
        \ 'mode': mode(), 'stopping': i.stopping, 'dy': &display, 'bufname': bufname(), 'ambw': &ambiwidth}
  return diff
endfunction

" The real terminal: hold the timer still and say what Vim thinks is there.
function! MkHold(on) abort
  if g:mk.role !=# 'plugin' || !exists('*fuyumado#Info')
    return []
  endif
  call timer_pause(fuyumado#Info().timer, a:on)
  if !a:on
    return []
  endif
  redraw
  return map(s:Grab(), 'join(v:val, "")')
endfunction

" Leave every mode and half-done thing behind.
function! MkCalm() abort
  let g:mk.ack = 0
  call feedkeys("\<C-\>\<C-n>" .. (getcmdwintype() != '' ? ":if getcmdwintype() != ''|quit|endif\<CR>" : '') .. "\<C-_>", 't')
  return 1
endfunction

function! MkMem() abort
  return [len(hlget()), len(popup_list()), len(prop_type_list()), len(getcompletion('', 'highlight'))]
endfunction

function! s:Connect(timer) abort
  let g:mk_ch = ch_open('unix:' .. $MK_SOCK, {'mode': 'json'})
  call ch_sendexpr(g:mk_ch, ['hello', getpid()])
endfunction
autocmd VimEnter * ++once call s:Connect(0)
