vim9script noclear
# Draws the cells of the layers: one popup a row, with the gaps masked out.
# A cell is drawn only where Vim shows nothing: see screen.vim.

# Sourced again, it would forget what is on the screen.
if exists('*fuyumado#overlay#Draw')
  finish
endif

const ZINDEX = 40
# cells of this depth and more are never put off
const FRONT = 70

var refill = false   # all was taken away: the next frame shows all again
var popups: dict<number> = {}       # row -> popup
var hidden: dict<bool> = {}         # row -> is its popup hidden?
var now: list<dict<list<any>>> = [] # for each row what it shows: col -> cell
var stale: dict<bool> = {}          # rows to draw again whatever they show
var nudge = -1                      # the popup of Nudge()
var nudged = false
var masks: dict<list<list<number>>> = {}   # row -> the mask of its popup
var waiting: dict<number> = {}      # changed cells put off -> for how many frames
var place: list<number> = []        # [screen row, column, width] of the window
var test_cap = 0
var turn = 0
var prop_types: dict<string> = {}   # group -> text property type
var made: list<string> = []         # the types that are ours to delete

# A cell's character must be one cell wide: with 'ambiwidth' double (or
# setcellwidths()) most points are not.
def OneWide(ch: string): string
  if strdisplaywidth(ch) == 1 && strchars(ch) == 1
    return ch
  endif
  return strwidth('∙') == 1 ? '∙' : '.'
enddef

def PropType(group: string): string
  if !has_key(prop_types, group)
    var hl = hlexists(group) ? group : 'FuyumadoOverlay'
    var name = 'fuyumado_ov_' .. hl
    if empty(prop_type_get(name))
      prop_type_add(name, {highlight: hl, combine: true, priority: 10})
      add(made, name)
    endif
    prop_types[group] = name
  endif
  return prop_types[group]
enddef

# Popups that somebody closed are made again; the cells other popups cover
# are left alone.  Returns the rectangles [top, left, bottom, right].
def OtherPopups(): list<list<number>>
  var out: list<list<number>> = []
  var ours: dict<bool> = {}
  var alive: dict<bool> = {}
  for id in values(popups)
    ours[id] = true
  endfor
  for id in popup_list()
    alive[id] = true
    if !has_key(ours, id) && id != nudge
      var p = popup_getpos(id)
      if !empty(p) && p.visible == 1
        add(out, [p.line, p.col, p.line + p.height - 1, p.col + p.width - 1])
      endif
    endif
  endfor
  if !has_key(alive, nudge)
    nudge = -1
  endif
  for [r, id] in items(popups)
    if !has_key(alive, id)
      remove(popups, r)
      masks[r] = []
      stale[r] = true
    endif
  endfor
  return out
enddef

# What other popups cover, for each row of the window: [first, last] columns
# of the window.  (Most rows have none: a cell is looked at only where there
# is some.)
def ByRow(rects: list<list<number>>, rows: number): list<list<list<number>>>
  var out: list<list<list<number>>> = mapnew(range(rows), (_, _) => [])
  for q in rects
    # (a popup well above or below the window: range() would fail on it)
    var r0 = max([q[0], place[0]])
    var r1 = min([q[2], place[0] + rows - 1])
    if r0 > r1
      continue
    endif
    for line in range(r0, r1)
      add(out[line - place[0]], [q[1] - place[1], q[3] - place[1]])
    endfor
  endfor
  return out
enddef

def Covered(cover: list<list<number>>, c: number): bool
  for q in cover
    if c >= q[0] && c <= q[1]
      return true
    endif
  endfor
  return false
enddef

# Draw {cells}, a list of [row, col, char, group, depth].  Of the cells in one
# place the deepest wins.  At most {cap} cells of the screen change; the others
# wait, the longest waiting first.  What has to go (a point on text that came)
# goes at once.  Returns how many cells changed.
export def Draw(ctx: dict<any>, cells: list<list<any>>, cap: number): number
  var others = OtherPopups()
  var left: number = ctx.wincol + ctx.textoff
  var here = [ctx.winrow, left, ctx.cols]
  while len(now) < ctx.rows
    add(now, {})
  endwhile
  # (what was shown at another place, taken away)
  refill = refill || (here != place && Showing())
  for r in range(len(now))
    if r >= ctx.rows
      # of a taller window
      HideRow(r)
    elseif here != place
      now[r] = {}
      stale[r] = true
    endif
  endfor
  place = here
  var cover = ByRow(others, ctx.rows)
  var want = Wanted(ctx, cells, cover)
  var changes = Changes(ctx, want, cover)
  var most = test_cap > 0 ? test_cap : cap
  # all of it was taken away (another buffer, window or place): it comes
  # back at once, not a few points a frame
  if refill
    most = max([most, len(changes)])
    refill = false
  endif
  if len(changes) > most
    changes = Choose(changes, most)
  else
    waiting = {}
  endif
  var dirty: dict<bool> = {}
  for ch in changes
    var r: number = ch[1]
    if empty(ch[3])
      remove(now[r], ch[2])
    else
      now[r][ch[2]] = ch[3]
    endif
    dirty[r] = true
  endfor
  for r in keys(extend(dirty, stale))
    if str2nr(r) < ctx.rows
      DrawRow(str2nr(r))
      if has_key(stale, r)
        remove(stale, r)
      endif
    endif
  endfor
  if nudged
    Nudge()
  endif
  return len(changes)
enddef

# Take away what may not stay where it is: the text has changed.  What comes
# instead comes with the next frame.
export def Clip(ctx: dict<any>)
  if place != [ctx.winrow, ctx.wincol + ctx.textoff, ctx.cols]
    HideAll()
    return
  endif
  for r in range(len(now))
    if r >= ctx.rows
      HideRow(r)
      continue
    endif
    var sp: list<number> = ctx.spans[r]
    var before = len(now[r])
    if before > 0
      filter(now[r], (_, v) => !((v[1] >= sp[0] && v[1] < sp[1]) || (r == ctx.crow && v[1] == ctx.ccol)))
      if len(now[r]) < before
        DrawRow(r)
      endif
    endif
  endfor
  if nudged
    Nudge()
  endif
enddef

# For each row the cells that should be there: col -> cell.
def Wanted(ctx: dict<any>, cells: list<list<any>>, cover: list<list<list<number>>>): list<dict<list<any>>>
  var glyphs: dict<string> = {}
  var nrows: number = ctx.rows
  var ncols: number = ctx.cols
  var want: list<dict<list<any>>> = mapnew(range(nrows), (_, _) => ({}))
  var spans: list<list<number>> = ctx.spans
  for cell in cells
    var r: number = cell[0]
    var c: number = cell[1]
    if r < 0 || r >= nrows || c < 0 || c >= ncols
      continue
    endif
    # (screen.Open(), written out: it is the busiest line of all)
    var sp: list<number> = spans[r]
    if (c >= sp[0] && c < sp[1]) || (r == ctx.crow && c == ctx.ccol)
        || (!empty(cover[r]) && Covered(cover[r], c))
      continue
    endif
    var row: dict<list<any>> = want[r]
    if !has_key(row, c) || row[c][4] <= cell[4]
      var ch: string = cell[2]
      if !has_key(glyphs, ch)
        glyphs[ch] = OneWide(ch)
      endif
      row[c] = glyphs[ch] == ch ? cell : [r, c, glyphs[ch], cell[3], cell[4]]
    endif
  endfor
  return want
enddef

# The difference to what is shown: [urgency, row, col, cell], cell [] where one
# goes.  0: must go now.  1: the front (a shooting star).  2: a point comes,
# goes or changes its character.  3: only its color changes.
def Changes(ctx: dict<any>, want: list<dict<list<any>>>, cover: list<list<list<number>>>): list<list<any>>
  var out: list<list<any>> = []
  var spans: list<list<number>> = ctx.spans
  for r in range(ctx.rows)
    var w = want[r]
    var n = now[r]
    var sp = spans[r]
    for [c, v] in items(w)
      if !has_key(n, c)
        add(out, [v[4] >= FRONT ? 1 : 2, r, c, v])
      elseif n[c] is v
        continue
      elseif n[c][2] != v[2]
        add(out, [v[4] >= FRONT ? 1 : 2, r, c, v])
      elseif n[c][3] != v[3]
        add(out, [v[4] >= FRONT ? 1 : 3, r, c, v])
      endif
    endfor
    for [c, v] in items(n)
      if !has_key(w, c)
        var k: number = v[1]
        var must = k >= ctx.cols || (k >= sp[0] && k < sp[1]) || (r == ctx.crow && k == ctx.ccol)
          || (!empty(cover[r]) && Covered(cover[r], k))
        add(out, [must ? 0 : v[4] >= FRONT ? 1 : 2, r, c, []])
      endif
    endfor
  endfor
  return out
enddef

# The {cap} changes to make now, and all that must be made.
def Choose(changes: list<list<any>>, cap: number): list<list<any>>
  var was = waiting
  waiting = {}
  # by how soon they are wanted, the soonest first
  var chosen: list<list<any>> = []
  var steps: list<list<list<any>>> = mapnew(range(12), (_, _) => [])
  for ch in changes
    if ch[0] <= 1
      add(chosen, ch)
    else
      # (what goes before what comes: it would be seen twice)
      var k = ch[1] * 4096 + str2nr(ch[2])
      var step = ch[0] * 4 - 2 - (empty(ch[3]) ? 1 : 0) - get(was, k, 0)
      add(steps[step < 0 ? 0 : step], ch)
    endif
  endfor
  # What is in front (a shooting star) does not take all of the cap: what is
  # behind it (the falling snow) keeps two thirds, or it would stand still
  # while the star flies.
  var floor = len(chosen) + cap * 2 / 3
  for step in steps
    var room = max([cap, floor]) - len(chosen)
    if room >= len(step)
      chosen += step
      continue
    endif
    # from a place that moves on, so that no row always comes last
    var from = len(step) > 0 ? turn % len(step) : 0
    var list = from > 0 ? step[from :] + step[: from - 1] : step
    if room > 0
      chosen += remove(list, 0, room - 1)
    endif
    for ch in list
      var k = ch[1] * 4096 + str2nr(ch[2])
      waiting[k] = get(was, k, 0) + 1
    endfor
  endfor
  turn += 37
  return chosen
enddef

# The popup of row {r} always covers the whole row: only its text and its mask
# change.  (To move or hide one makes Vim go over the whole screen again.)
def DrawRow(r: number)
  var row = now[r]
  if empty(row) && !has_key(popups, r)
    return
  endif
  var cols = sort(mapnew(values(row), (_, v) => v[1]), 'n')
  var text = ''
  var mask: list<list<number>> = []
  var props: list<dict<any>> = []
  var group = ''
  var next = 0
  for c in cols
    if c > next
      # a gap, where the text under the popup shows
      add(mask, [next + 1, c, 1, 1])
      text ..= repeat(' ', c - next)
      group = ''
    endif
    var v = row[c]
    if v[3] == group
      props[-1].length += len(v[2])
    else
      group = v[3]
      add(props, {col: len(text) + 1, length: len(v[2]), type: PropType(group)})
    endif
    text ..= v[2]
    next = c + 1
  endfor
  var width = place[2]
  if next < width
    add(mask, [next + 1, width, 1, 1])
    text ..= repeat(' ', width - next)
  endif
  var id = Popup(r)
  if has_key(stale, r)
    popup_move(id, {line: place[0] + r, col: place[1], minwidth: width, maxwidth: width})
  endif
  popup_settext(id, [{text: text, props: props}])
  SetMask(r, id, mask)
  if has_key(hidden, r)
    remove(hidden, r)
    popup_show(id)
  endif
enddef

# Vim never frees a mask that is replaced (9.1.754 and 9.2.750 do not), but it
# keeps the list it was given: so it always gets the same one.
def SetMask(r: number, id: number, mask: list<list<number>>)
  if !has_key(masks, r)
    masks[r] = []
  elseif masks[r] == mask
    return
  endif
  var kept = masks[r]
  if !empty(kept)
    remove(kept, 0, -1)
  endif
  extend(kept, mask)
  popup_setoptions(id, {mask: kept})
  nudged = true
enddef

# Vim looks at the new masks only when a popup has moved: so one, with nothing
# in it, does.
def Nudge()
  nudged = false
  if nudge == -1
    nudge = popup_create(' ', {line: 1, col: 1, zindex: ZINDEX, tabpage: -1, maxwidth: 1, maxheight: 1,
      wrap: false, fixed: true, scrollbar: 0, posinvert: false, mask: [[1, 1, 1, 1]]})
  else
    var line = popup_getoptions(nudge).line
    popup_move(nudge, {line: line == 1 ? 2 : 1})
  endif
enddef

def Popup(r: number): number
  if !has_key(popups, r)
    # on all tab pages, so that it can be closed from any of them
    popups[r] = popup_create('', {line: place[0] + r, col: place[1], zindex: ZINDEX, tabpage: -1,
      minwidth: place[2], maxwidth: place[2], highlight: 'FuyumadoOverlay', wrap: false,
      fixed: true, scrollbar: 0, posinvert: false, hidden: true})
    hidden[r] = true
  endif
  return popups[r]
enddef

def HideRow(r: number)
  now[r] = {}
  stale[r] = true
  if has_key(popups, r) && !has_key(hidden, r)
    hidden[r] = true
    popup_hide(popups[r])
  endif
enddef

# Is every point that is on the screen still where nothing is covered?
export def Fits(ctx: dict<any>): bool
  var spans: list<list<number>> = ctx.spans
  for r in range(len(now))
    if empty(now[r])
      continue
    elseif r >= ctx.rows
      return false
    endif
    var sp = spans[r]
    for v in values(now[r])
      var c: number = v[1]
      if c >= sp[0] && c < sp[1]
        return false
      endif
    endfor
  endfor
  return true
enddef

export def HideAll()
  refill = refill || Showing()
  for r in range(len(now))
    HideRow(r)
  endfor
enddef

def Showing(): bool
  return !empty(filter(copy(now), (_, v) => !empty(v)))
enddef

# Draw every row again, e.g. after the colors have changed.
export def Forget()
  for r in range(len(now))
    stale[r] = true
  endfor
enddef

# Throws when Vim does not allow it: in a terminal in a popup window.  What is
# left can be closed later.
export def Close()
  if nudge != -1
    popup_close(nudge)
    nudge = -1
  endif
  for [r, id] in items(popups)
    popup_close(id)
    remove(popups, r)
  endfor
  hidden = {}
  now = []
  refill = false
  stale = {}
  waiting = {}
  place = []
  masks = {}
  for name in made
    if !empty(prop_type_get(name))
      prop_type_delete(name)
    endif
  endfor
  made = []
  prop_types = {}
enddef

export def Closed(): bool
  return empty(popups) && nudge == -1
enddef

# For tests.
export def Info(): dict<any>
  return {popups: values(popups), prop_types: copy(made)}
enddef

# For tests: how many cells may change in a frame, 0 for what is asked for.
export def TestCap(n: number)
  test_cap = n
enddef
