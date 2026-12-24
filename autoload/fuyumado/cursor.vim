vim9script noclear
# The cursor of the terminal.  Vim hides it before it draws and shows it after,
# so with a frame every 120 ms it blinks.  The ways out:
#
#   mark   While the keys rest in Normal mode the cursor is hidden once, and a
#          cell that looks like it stays in its place: nothing blinks or jumps.
#          The next key brings the real one back.  In between the cursor is
#          not hidden for a frame: a frame is small enough for one write, so
#          it is not seen on its way (see CAP in fuyumado.vim).
#   sync   the terminal shows a frame when all of it is there (DEC mode 2026).
#          A terminal that does not know it shows the cursor jump to the
#          points for an instant.
#   still  the cursor is never hidden: it may jump for an instant.
#   hide   as Vim does it.

# Sourced again, it would forget what to put back.
if exists('*fuyumado#cursor#Begin')
  finish
endif

import autoload 'fuyumado/util.vim'
import autoload 'fuyumado/config.vim'
import autoload 'fuyumado/color.vim'

const CODES = {sync: ["\<Esc>[?2026h", "\<Esc>[?2026l"], still: ['', ''], mark: ['', '']}
# the cursor is hidden after this many seconds without a key
const REST = 0.6
const HIDE = "\<Esc>[?25l"
const ZINDEX = 41

# the codes that were there, and ours: [t_vi, t_ve, t_te]
var was: list<string> = []
var ours: list<string> = []
var way = 'hide'

var mark = -1                  # the popup
var marked: list<any> = []     # what it stands for, [] when there is no mark
var hidden = false             # is the real cursor hidden?
var last_key = 0.0
var focus = true

# Does this terminal show a synchronized update at once?  In tmux it does not
# (3.7b): the pane's output goes out as it comes.
def Synced(): bool
  if $TMUX != '' || $STY != ''
    return false
  endif
  return $TERM =~ 'kitty\|ghostty\|alacritty\|foot\|contour\|wezterm'
    || index(['iTerm.app', 'WezTerm', 'ghostty', 'contour'], $TERM_PROGRAM) >= 0
enddef

def Way(): string
  var w: string = config.Get('cursor')
  if w == 'auto'
    w = Synced() ? 'sync' : 'mark'
  endif
  # without this event the key that brings the cursor back is not noticed
  return w == 'mark' && !exists('##KeyInputPre') ? 'hide' : w
enddef

def Codes(): list<string>
  return [&t_vi, &t_ve, &t_te]
enddef

# (To set them would change the column the cursor wants to be in.)
def Set(codes: list<string>)
  var want = winsaveview().curswant
  &t_vi = codes[0]
  &t_ve = codes[1]
  if &t_te != codes[2]
    &t_te = codes[2]
  endif
  winrestview({curswant: want})
enddef

export def Begin()
  way = Way()
  if has('gui_running') || !empty(was) || !has_key(CODES, way)
    return
  endif
  if &t_vi == '' && &t_ve == ''
    return
  endif
  was = Codes()
  ours = CODES[way] + [was[2]]
  if way == 'mark'
    # whatever way Vim ends, the cursor is there again
    ours[2] = was[2] .. was[1]
    last_key = util.Now()
    focus = true
  endif
  # it may be hidden at this moment
  echoraw(was[1])
  Set(ours)
enddef

# Put back what is still ours.  Throws when Vim does not let us close the mark
# now: in a terminal in a popup window.
export def End()
  if !empty(was)
    Unmark()
    if ours[1] != ''
      echoraw(ours[1])
    endif
    if Codes()[0 : 1] == ours[0 : 1]
      Set([was[0], was[1], &t_te == ours[2] ? was[2] : &t_te])
    endif
    echoraw(was[1])
    was = []
    ours = []
  endif
  if mark != -1
    popup_close(mark)
    mark = -1
  endif
enddef

export def Closed(): bool
  return mark == -1
enddef

# ---------------------------------------------------------------- the mark

# A key was pressed, or something else happens that needs the real cursor.
export def Awake()
  last_key = util.Now()
  Unmark()
enddef

export def Focus(has: bool)
  focus = has
  Awake()
enddef

# Only while there is a mark: a KeyInputPre autocommand, whatever it does,
# changes when the keys get to the job of a terminal window (9.2.750).
def Listen(on: bool)
  if exists('#fuyumado')
    autocmd! fuyumado KeyInputPre
    if on
      autocmd fuyumado KeyInputPre * call fuyumado#cursor#Awake()
    endif
  endif
enddef

def Unmark()
  if empty(marked)
    return
  endif
  marked = []
  Listen(false)
  if hidden
    hidden = false
    echoraw(was[1])
  endif
  try
    popup_hide(mark)
  catch
    # (it is closed, or in a terminal in a popup window)
  endtry
enddef

# Is the cursor not seen to go and come when a frame is drawn now?
export def Quiet(): bool
  return way == 'mark' ? hidden : way != 'hide'
enddef

# At the end of a frame.
export def Frame(ctx: dict<any>)
  if way != 'mark' || empty(was)
    return
  endif
  if Codes()[0 : 1] != ours[0 : 1]
    # somebody else has set them: leave it all alone
    Unmark()
    way = 'hide'
    return
  endif
  if !Resting(ctx)
    Awake()
    return
  elseif util.Now() - last_key < REST
    Unmark()
    return
  endif
  var key = Key(ctx)
  if marked == key && !empty(popup_getpos(mark))
    # the mark is on the screen by now
    if !hidden
      hidden = true
      echoraw(HIDE)
    endif
    return
  endif
  Unmark()
  Put(ctx)
  marked = key
  Listen(true)
enddef

def Resting(ctx: dict<any>): bool
  return ctx.usable && focus && mode(1) == 'n' && state('moasS') == '' && !pumvisible()
enddef

# When this changes, so may what is shown at the cursor.
def Key(ctx: dict<any>): list<any>
  return [ctx.winid, ctx.bufnr, ctx.geom, ctx.winrow + ctx.crow, ctx.wincol + ctx.textoff + ctx.ccol,
    getbufvar(ctx.bufnr, 'changedtick'), &columns, &lines, &list, &conceallevel]
enddef

# A cell with the character the cursor is on.
def Put(ctx: dict<any>)
  Colors()
  var line = ctx.winrow + ctx.crow
  var col = ctx.wincol + ctx.textoff + ctx.ccol
  var ch = screenstring(line, col)
  if ch == '' || strdisplaywidth(ch) < 1 || ch =~ '[[:cntrl:]]'
    ch = ' '
  endif
  var width = strdisplaywidth(ch)
  if mark == -1 || empty(popup_getpos(mark))
    mark = popup_create('', {zindex: ZINDEX, tabpage: -1, highlight: 'FuyumadoCursor',
      wrap: false, fixed: true, scrollbar: 0, posinvert: false, hidden: true})
  endif
  popup_move(mark, {line: line, col: col, minwidth: width, maxwidth: width})
  popup_settext(mark, ch)
  popup_show(mark)
enddef

# As the Cursor group, or else the colors of the text the other way round.
def Colors()
  var g = get(hlget('Cursor', true), 0, {})
  var n = get(hlget('Normal', true), 0, {})
  var bg = color.ToHex(get(g, 'guibg', ''))
  var fg = color.ToHex(get(g, 'guifg', ''))
  var nfg = color.ToHex(get(n, 'guifg', ''))
  # (a black cursor is not seen at night)
  if bg == '' || color.Contrast(bg, color.Bg()) < 3.0
    bg = nfg != '' && color.Contrast(nfg, color.Bg()) >= 3.0 ? nfg : '#d7dce8'
    fg = ''
  endif
  if fg == '' || fg ==? bg
    fg = color.Bg()
  endif
  color.HlOn('FuyumadoCursor', fg, bg)
enddef
