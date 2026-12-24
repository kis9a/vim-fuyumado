vim9script noclear
# Where a point may be drawn in the current window: not on text, not between
# two words, and not on anything else Vim shows there.
#
# Each row of the window has a span [from, till): the cells the text of that
# row covers, and one cell of air after it.  A row starts as all covered, and
# is opened only when it is certain what Vim shows on it.  Lines with virtual
# text, the rows of a wrapped line but its first indent and its last end,
# folds, diff fillers and right-to-left windows stay covered.

# Sourced again, it would forget what is on the screen.
if exists('*fuyumado#screen#Look')
  finish
endif

const FULL = 1000000
# smaller windows get no points
const MIN_ROWS = 3
const MIN_COLS = 8

var last_key = ''
var spans: list<list<number>> = []
var last_cols = 0
var version = 0

export def Restart()
  last_key = ''
enddef

# The window as a layer sees it, {usable: false} when nothing can be drawn,
# {locked: true} as well when Vim does not even let us hide what is drawn.
export def Look(): dict<any>
  var winid = win_getid()
  var type = win_gettype()
  if type == 'popup' || type == 'autocmd' || mode() == 't'
    return {usable: false, locked: type == 'popup', winid: winid}
  endif
  var info = getwininfo(winid)[0]
  var rows = info.height
  var cols = info.width - info.textoff
  if rows < MIN_ROWS || cols < MIN_COLS
    return {usable: false, locked: false, winid: winid}
  endif
  var view = winsaveview()
  var lines = VisibleLines(info.topline, rows)
  var virt = VirtualText(lines)
  var key = Key(info, view, lines, virt)
  if key != last_key
    last_key = key
    var new = Spans(info, view, rows, cols, lines, virt)
    if new != spans || cols != last_cols
      spans = new
      last_cols = cols
      version += 1
    endif
  endif
  var crow = winline() - 1
  return {usable: true, locked: false, winid: winid, bufnr: bufnr(), rows: rows, cols: cols,
    textoff: info.textoff, winrow: info.winrow + get(info, 'winbar', 0),
    wincol: info.wincol, spans: spans, geom: string(version),
    crow: crow, ccol: wincol() - 1 - info.textoff, excl: [crow - 1, crow, crow + 1]}
enddef

# True when cell (r, c) is open air: in the indent or past the end of the text,
# with a cell between.
export def Open(ctx: dict<any>, r: number, c: number): bool
  if r < 0 || r >= ctx.rows || c < 0 || c >= ctx.cols
    return false
  endif
  var sp: list<number> = ctx.spans[r]
  return c < sp[0] - 1 || c >= sp[1]
enddef

# How many cells of row {r} from {c0} till before {c1} are open.
export def CountOpen(ctx: dict<any>, r: number, c0: number, c1: number): number
  var sp: list<number> = ctx.spans[r]
  return max([0, min([c1, sp[0] - 1]) - c0]) + max([0, c1 - max([c0, sp[1]])])
enddef

# ---------------------------------------------------------------- what is shown

# The lines that can be in the window: [first, last], a closed fold as one.
def VisibleLines(topline: number, rows: number): list<list<number>>
  var out: list<list<number>> = []
  var last = line('$')
  var lnum = topline
  while lnum <= last && len(out) < rows
    var fold = &foldenable ? foldclosedend(lnum) : -1
    add(out, [lnum, fold > 0 ? fold : lnum])
    lnum = out[-1][1] + 1
  endwhile
  return out
enddef

# The lines that have virtual text.
def VirtualText(lines: list<list<number>>): dict<bool>
  var out: dict<bool> = {}
  if empty(lines) || empty(prop_type_list()) && empty(prop_type_list({bufnr: bufnr()}))
    return out
  endif
  for p in prop_list(lines[0][0], {end_lnum: lines[-1][1]})
    if has_key(p, 'text') || get(p, 'id', 0) < 0
      out[p.lnum] = true
    endif
  endfor
  return out
enddef

# Changes whenever the spans may have changed.
def Key(info: dict<any>, view: dict<any>, lines: list<list<number>>, virt: dict<bool>): string
  return string([info.winid, info.bufnr, b:changedtick, info.height, info.width,
    info.textoff, view.topline, view.topfill, view.leftcol, get(view, 'skipcol', 0),
    &wrap, &tabstop, &vartabstop, &list, &listchars, &showbreak, &breakindent,
    &breakindentopt, &linebreak, &conceallevel, &rightleft, &display, &ambiwidth,
    &numberwidth, lines, sort(keys(virt)), line('w$'),
    &diff ? reltimefloat(reltime()) : 0.0])
enddef

def Spans(info: dict<any>, view: dict<any>, rows: number, cols: number, lines: list<list<number>>, virt: dict<bool>): list<list<number>>
  var out: list<list<number>> = mapnew(range(rows), (_, _) => [0, FULL])
  if &rightleft
    return out
  endif
  var top = info.winrow + get(info, 'winbar', 0)
  # the row the next line starts on; -1 when only Vim knows
  var row = get(view, 'skipcol', 0) > 0 ? -1 : view.topfill
  for [lnum, till] in lines
    if &diff && lnum > view.topline && row >= 0
      row += diff_filler(lnum)
    endif
    if row < 0 && lnum > view.topline
      row = screenpos(info.winid, lnum, 1).row - top
      if row < 0
        return out
      endif
    endif
    if row >= rows
      return out
    elseif till > lnum || foldclosed(lnum) > 0
      row = row < 0 ? -1 : row + 1
    elseif has_key(virt, lnum)
      row = -1
    else
      row = LineSpans(out, info, view.leftcol, row, lnum, rows, cols)
      if row == FULL
        return out
      endif
    endif
  endfor
  # past the end of the buffer; the first cell shows a '~'
  if row < 0 || empty(lines) || lines[-1][1] < line('$')
    return out
  endif
  if &diff
    row += diff_filler(line('$') + 1)
  endif
  while row < rows
    out[row] = [0, 1]
    row += 1
  endwhile
  return out
enddef

# Open the rows of line {lnum}, whose first row is {row}.  Returns the row
# after it, -1 when that is not certain, FULL when the window is full.
def LineSpans(out: list<list<number>>, info: dict<any>, leftcol: number, row: number, lnum: number, rows: number, cols: number): number
  var bytes = col([lnum, '$']) - 1
  var across = &wrap ? cols : leftcol + cols
  # far longer than the window can show: no need to look at all of it
  if bytes > 16 * across * (&wrap ? rows : 1)
    if &wrap
      return FULL
    endif
    if row >= 0
      out[row] = [Indent(lnum, strpart(getline(lnum), 0, 16 * across), leftcol), FULL]
      return row + 1
    endif
    return -1
  endif
  var text = getline(lnum)
  # 'list' shows the white space too, and a '$'; concealing may show a
  # character in its place
  var shown = &list || &conceallevel > 0 ? text : trim(text, " \t", 2)
  var width = bytes == 0 ? 0 : virtcol([lnum, bytes])
  var textend = shown == '' ? 0 : len(shown) == bytes ? width : virtcol([lnum, len(shown)])
  var eol = &list ? 1 : 0
  if !&wrap || (row >= 0 && width + eol <= cols)
    if row < 0
      return -1
    endif
    var left = &wrap ? 0 : leftcol
    var till = textend + eol - left
    # (a '<' in the first cell when scrolled)
    out[row] = [shown == '' ? 0 : Indent(lnum, text, left),
      till > 0 ? till + 1 : &list && left > 0 ? 1 : 0]
    return row + 1
  endif
  return WrappedSpans(out, info, row, lnum, rows, text, shown, bytes)
enddef

# The first cell of the text of a line: the indent before it is open.
def Indent(lnum: number, text: string, leftcol: number): number
  # 'list' may show the indent, and concealing may move the text into it
  if &list || &conceallevel > 0
    return 0
  endif
  var n = len(matchstr(text, '^[ \t]*'))
  return n == 0 ? 0 : max([0, virtcol([lnum, n]) - leftcol])
enddef

# A line of more than one row, or one that starts above the window: only Vim
# knows where its rows break.
def WrappedSpans(out: list<list<number>>, info: dict<any>, row: number, lnum: number, rows: number, text: string, shown: string, bytes: number): number
  var top = info.winrow + get(info, 'winbar', 0)
  var first = screenpos(info.winid, lnum, 1).row - top
  var last = screenpos(info.winid, lnum, max([1, bytes])).row - top
  if last < 0 || (row >= 0 && first != row)
    return FULL
  endif
  if last >= rows
    return FULL
  endif
  var indent = shown == '' ? 0 : Indent(lnum, text, 0)
  if shown != ''
    var pos = screenpos(info.winid, lnum, len(shown))
    # (the first row of a line that starts above the window may show '<<<')
    if pos.row - top == last && (first >= 0 || last > 0)
      var till = pos.endcol - info.wincol - info.textoff + 2
      out[last] = [first == last ? indent : 0, till + (&list ? 1 : 0)]
    endif
    if first >= 0 && first < last && indent < info.width - info.textoff
      out[first] = [indent, FULL]
    endif
  elseif first == last && !&list
    out[last] = [0, 0]
  endif
  # the '$' of 'list' may take a row of its own
  return &list ? -1 : last + 1
enddef
