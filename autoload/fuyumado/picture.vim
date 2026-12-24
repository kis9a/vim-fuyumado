vim9script noclear
# The pictures the swarm gathers into: what they are, where they go, and the
# target points (slots) they are made of.

# Sourced again, it would forget what is on the screen.
if exists('*fuyumado#picture#Compose')
  finish
endif

import autoload 'fuyumado/util.vim'
import autoload 'fuyumado/config.vim'
import autoload 'fuyumado/screen.vim'

export const KINDS = ['tree', 'fire', 'light', 'stars']
# (old names of some of them)
const OLD = {hearth: 'fire', window: 'light'}
# a slot waits for its point, has it, or has let it go
export const WAITING = -1
export const BOUND = 0
export const GONE = -2

# five families: navy, pale blue, amber, deep red, green
export const PALE = ['#7a8aae', '#98a7c4', '#b7c2d7']
export const AMBER = '#e0954e'
export const EMBER = '#b84a34'
const GREEN = ['#3a6e55', '#4e8f67', '#68ad7d', '#8acb9b']
const BULBS = ['#ffc878', '#e8664c', '#ffe08a']
const GOLD = '#ffe2a0'
const FLAME = ['#b84a34', '#d8713f', '#f0a557', '#ffd793']
const WOOD = ['#5f4230', '#7a5238']
const SPARK = ['#f0a557', '#ffc878', '#ffe2a0']
const GLOW = ['#6e4a3a', '#a4683e', '#d59650', '#f5c27a', '#ffe1a8']
const MOON = ['#b8b4a6', '#d8d2bd', '#efe7cf', '#fff6df']
const SNOW = ['#7486ad', '#a3b1cd', '#cfd9ea', '#eef2f9']
const NIGHT = ['#8b9ac0', '#c7d2e8']

# a cell is about this many times as tall as it is wide
const ASPECT = 2.2
# the dots of a braille character: [row][column]
const BRAILLE = [['⠁', '⠈'], ['⠂', '⠐'], ['⠄', '⠠'], ['⡀', '⢀']]
const BITS = [[0x01, 0x08], [0x02, 0x10], [0x04, 0x20], [0x40, 0x80]]
const GLYPHS = ['·', '∙', '•']

# One point, not a cell of fine ones.
export def IsPoint(g: string): bool
  return index(GLYPHS, g) >= 0 || len(filter(copy(BRAILLE), (_, v) => index(v, g) >= 0)) > 0
enddef

# a picture needs a place that is at least this empty
const ROOM = 0.7
# columns at both sides that stay free
const MARGIN = 2
# rows at the bottom left to the snow
const GROUND = 2

var slots: list<dict<any>> = []      # of the picture being made
var recent: list<list<list<number>>> = []   # the boxes of the last two pictures
var moon_box: list<number> = []      # of the picture being made, [] when none

# ---------------------------------------------------------------- places

# A random open cell; after a few tries, any cell on the right.
export def OpenCell(ctx: dict<any>, top: number, bottom: number): list<number>
  for i in range(12)
    var r = top + util.RndN(bottom - top)
    var c = util.RndN(ctx.cols)
    if screen.Open(ctx, r, c)
      return [r, c]
    endif
  endfor
  return [top + util.RndN(bottom - top), ctx.cols - 1 - util.RndN(ctx.cols / 4)]
enddef

# How empty (no text) a box is, 0 .. 1.
def Emptiness(ctx: dict<any>, top: number, left: number, h: number, w: number): float
  var r0 = max([0, top])
  var r1 = min([ctx.rows, top + h])
  var c0 = max([0, left])
  var c1 = min([ctx.cols, left + w])
  if r1 <= r0 || c1 <= c0
    return 0.0
  endif
  var open = 0
  for r in range(r0, r1 - 1)
    open += screen.CountOpen(ctx, r, c0, c1)
  endfor
  return (open + 0.0) / ((r1 - r0) * (c1 - c0))
enddef

# Starting again: no last pictures.
export def Forget()
  recent = []
enddef

# How much of {box} the boxes of the last two pictures cover, 0 .. 1.
def Shared(box: list<number>): float
  var most = 0.0
  for b in flattennew(recent, 1)
    var h = min([box[0] + box[2], b[0] + b[2]]) - max([box[0], b[0]])
    var w = min([box[1] + box[3], b[1] + b[3]]) - max([box[1], b[1]])
    if h > 0 && w > 0
      most = util.Max(most, (h * w + 0.0) / (box[2] * box[3]))
    endif
  endfor
  return most
enddef

def Overlap(a: list<number>, b: list<number>): bool
  return a[0] < b[0] + b[2] && b[0] < a[0] + a[2] && a[1] < b[1] + b[3] && b[1] < a[1] + a[3]
enddef

# Find a place for a box of h x w where the window is emptiest, avoiding
# boxes already taken.  {top}: the rows its top may be in, [first, last].
# [] when there is no room.
def Place(ctx: dict<any>, h: number, w: number, taken: list<list<number>>, top: list<number>): list<number>
  if h > ctx.rows || w + 2 * MARGIN > ctx.cols
    return []
  endif
  var best: list<number> = []
  var score = ROOM
  for i in range(30)
    var box = [top[0] + util.RndN(top[1] - top[0] + 1), MARGIN + util.RndN(max([1, ctx.cols - w + 1 - 2 * MARGIN])), h, w]
    if !empty(filter(copy(taken), (_, t) => Overlap(box, t)))
      continue
    endif
    var s = Emptiness(ctx, box[0], box[1], h, w)
    # (rather not where the last two were)
    var v = s * 2.0 - 0.6 * Shared(box) + util.Rnd() * 0.06
    if s >= ROOM && v > score
      score = v
      best = box
    endif
  endfor
  return best
enddef

# ---------------------------------------------------------------- drawing

# The character that shows a point at (y, x): a big one sits in the middle of
# its cell, a small one can sit anywhere in it.
export def Dot(y: float, x: float, size: number): string
  var fy = y + 0.5 - floor(y + 0.5)
  var fx = x + 0.5 - floor(x + 0.5)
  if size == 2 && fy > 0.2 && fy < 0.8
    return '•'
  elseif size == 1 && fy > 0.35 && fy < 0.65
    return '∙'
  endif
  return BRAILLE[float2nr(fy * 4.0) % 4][fx < 0.5 ? 0 : 1]
enddef

def AddSlot(ctx: dict<any>, y: float, x: float, col: string, g: string, b: float, kind: string, m: number)
  if screen.Open(ctx, float2nr(round(y)), float2nr(round(x)))
    add(slots, {x: x, y: y, col: col, g: g, b: b, kind: kind, m: m,
      delay: util.Rnd(), part: WAITING})
  endif
enddef

# Points all over the box, never in rows: no two nearer than {gap} cells (as
# the eye sees it).  F(y, x) is how dense it is there, 0 .. 1.  {used} are the
# cells that are taken, and will be.  Returns [[y, x], ...].
def Scatter(box: list<number>, gap: float, used: dict<list<float>>, F: func(float, float): float): list<list<float>>
  var out: list<list<float>> = []
  var dr = float2nr(ceil(gap / ASPECT))
  var dc = float2nr(ceil(gap))
  for i in range(float2nr(box[2] * box[3] * 4.0 / util.Max(0.6, gap)))
    var y = box[0] - 0.5 + util.Rnd() * box[2]
    var x = box[1] - 0.5 + util.Rnd() * box[3]
    if util.Rnd() >= F(y, x)
      continue
    endif
    var r = float2nr(round(y))
    var c = float2nr(round(x))
    var near = false
    for rr in range(r - dr, r + dr)
      for cc in range(c - dc, c + dc)
        var k = rr * 1024 + cc
        if has_key(used, k)
          var q = used[k]
          var dy = (q[0] - y) * ASPECT
          var dx = q[1] - x
          if dy * dy + dx * dx < gap * gap || (rr == r && cc == c)
            near = true
            break
          endif
        endif
      endfor
      if near
        break
      endif
    endfor
    if !near
      used[r * 1024 + c] = [y, x]
      add(out, [y, x])
    endif
  endfor
  return out
enddef

def Size(big: float, middle: float): number
  var p = util.Rnd()
  return p < big ? 2 : p < big + middle ? 1 : 0
enddef

# How far out the branches reach, s from the top (0) to the bottom (1): tiers,
# each wider toward its lower edge.
def Branches(s: float): list<float>
  var tiers = 4.0
  var p = s * tiers - floor(s * tiers)
  return [(0.1 + 0.9 * s) * (0.7 + 0.36 * p), p]
enddef

def Tree(ctx: dict<any>, box: list<number>, m: number)
  var h = box[2] - 3.0
  var w = box[3] / 2.0
  var ac = box[1] + w
  var top = box[0] + 1.0
  var used: dict<list<float>> = {}
  var Reach = (y: float): float => w * Branches(util.Clamp((y - top) / h))[0]
  # the bulbs first: they need air around them
  var bulbs = Scatter([box[0] + 2, box[1], box[2] - 5, box[3]], 4.6, used,
    (y: float, x: float): float => abs(x - ac) < Reach(y) * 0.9 ? 0.9 : 0.0)
  var i = 0
  for [y, x] in bulbs
    # (all of one size)
    AddSlot(ctx, y, x, BULBS[i % 3], '•', 1.0, 'bulb', m)
    i += 1
  endfor
  # a big tree: its points a little further apart and bigger, so that there
  # are not many more of them, and it is still seen
  var big = util.Max(1.0, h / 31.0)
  var green = Scatter([box[0] + 1, box[1], box[2] - 3, box[3]], 1.25 * sqrt(big), used,
    (y: float, x: float): float => util.Clamp((Reach(y) - abs(x - ac)) * 0.7 + 0.25))
  # big points sit in the middle of their row: never two side by side
  var wide: dict<bool> = {}
  for [y, x] in green
    var e = abs(x - ac) / util.Max(0.5, Reach(y))
    var p = Branches(util.Clamp((y - top) / h))[1]
    # light on the middle and on the lower edge of each tier
    var l = 0.55 * p + 0.6 * (1.0 - e) + util.Rnd() * 0.5 - 0.15
    var shade = max([0, min([3, float2nr(l * 3.2)])])
    var at = float2nr(round(y)) * 1024 + float2nr(round(x))
    var size = Size(util.Min(0.4, 0.27 * big), util.Min(0.42, 0.33 * big))
    if size > 0 && !empty(filter(range(at - 3, at + 3), (_, k) => has_key(wide, k)))
      size = 0
    elseif size > 0
      wide[at] = true
    endif
    AddSlot(ctx, y, x, GREEN[shade], Dot(y, x, size), 0.86 + util.Rnd() * 0.14, 'tree', m)
  endfor
  # the trunk, down into the snow
  for q in Scatter([box[0] + box[2] - 2, float2nr(ac) - 1, 4, 3], 0.9, used, (_, _) => 1.0)
    AddSlot(ctx, q[0], q[1], util.Pick(WOOD), Dot(q[0], q[1], 1), 0.9, 'wood', m)
  endfor
  Star(ctx, top - 1.0, ac, m)
enddef

# The star on the top: a bright point and the shine around it.
def Star(ctx: dict<any>, y: float, x: float, m: number)
  var cy = round(y)
  var cx = round(x)
  # (not ●: many fonts draw it wider than a cell, and the terminal cuts it)
  AddSlot(ctx, cy, cx, GOLD, '•', 1.0, 'star', m)
  for [dy, dx, g] in [[0.0, -2.0, '·'], [0.0, 2.0, '·'], [-1.0, 0.0, '⡀'], [1.0, 0.0, '⠁']]
    AddSlot(ctx, cy + dy, cx + dx, GOLD, g, 0.75, 'star', m)
  endfor
enddef

def Ball(cy: float, cx: float, r: float, y: float, x: float): float
  var dx = (x - cx) / (r * ASPECT)
  var dy = (y - cy) / r
  return sqrt(dx * dx + dy * dy)
enddef

# What is held together loosely: points of all sizes, and dust between
# them.  F(y, x) is how dense it is there, Shade(y, x) how bright, 0 .. 1.
def Loose(ctx: dict<any>, box: list<number>, used: dict<list<float>>, kind: string, m: number, cols: list<string>,
    F: func(float, float): float, Shade: func(float, float): float)
  var Color = (y: float, x: float): string =>
    cols[max([0, min([len(cols) - 1, float2nr((Shade(y, x) + util.Rnd() * 0.3 - 0.15) * len(cols))])])]
  for [y, x] in Scatter(box, 1.25, used, F)
    AddSlot(ctx, y, x, Color(y, x), Dot(y, x, Size(0.2, 0.45)), 0.8 + util.Rnd() * 0.2, kind, m)
  endfor
  for r in range(box[0], box[0] + box[2] - 1)
    for c in range(box[1], box[1] + box[3] - 1)
      if !has_key(used, r * 1024 + c) && util.Rnd() < F(r + 0.0, c + 0.0)
        # one to four of the eight, anywhere
        var bits = 0
        for k in range(1 + util.RndN(4))
          bits = or(bits, BITS[util.RndN(4)][util.RndN(2)])
        endfor
        AddSlot(ctx, r + 0.0, c + 0.0, Color(r + 0.0, c + 0.0), nr2char(0x2800 + bits), 0.65 + util.Rnd() * 0.3, kind, m)
      endif
    endfor
  endfor
enddef

# A fire in the open: a body of flame that flickers, the embers it stands in,
# and sparks above it.  Nothing else: no bricks, no logs, no outline.
def Fire(ctx: dict<any>, box: list<number>, m: number)
  var [t, l, h, w] = [box[0], box[1], box[2], box[3]]
  var cx = l + (w - 1) / 2.0
  var bot = t + h - 1.0
  var used: dict<list<float>> = {}
  var half = w * 0.36
  var tall = h * 0.62
  var ph = util.Rnd() * 6.28
  # how high the fire reaches: one body, with a few uneven tips
  var Top = (x: float): float => {
    var d = (x - cx) / half
    return abs(d) >= 1.0 ? 0.0 : tall * pow(1.0 - d * d, 0.9) * (0.78 + 0.14 * sin(d * 7.0 + ph) + 0.12 * sin(d * 13.0 + ph * 2.3))
  }
  var Heat = (y: float, x: float): float => {
    var up = (bot - 0.6 - y) / util.Max(0.8, Top(x))
    return util.Clamp(1.0 - up) * 0.7 + util.Clamp(1.0 - abs(x - cx) / half) * 0.45 + 0.12
  }
  Loose(ctx, [t, float2nr(cx - half), h - 1, float2nr(half * 2.0) + 2], used, 'warm', m, FLAME,
    (y: float, x: float): float => {
      var up = (bot - 0.4 - y) / util.Max(0.1, Top(x))
      return up < 0.0 || abs(x - cx) > half || up > 1.0 ? 0.0 : util.Clamp((1.08 - up) * 1.5) * 0.9
    }, Heat)
  # the embers it stands in
  for [y, x] in Scatter([float2nr(bot) - 1, l, 3, w], 1.5, used, (y: float, x: float): float =>
      util.Clamp(1.2 - abs(x - cx) / (half * 1.2)) * (y > bot - 1.2 ? 0.8 : 0.0))
    AddSlot(ctx, y, x, util.Pick([EMBER, '#8a4a34', '#d8713f', '#6f4434']), Dot(y, x, Size(0.4, 0.4)), 0.75 + util.Rnd() * 0.25, 'warm', m)
  endfor
  # the sparks: single small points, thinner the higher, drifting a little
  # to one side
  var lean = util.Between(-0.25, 0.25)
  for [y, x] in Scatter([t, l, h - 2, w], 2.2, used, (y: float, x: float): float => {
      var above = (bot - 0.4 - y) - Top(x)
      var off = abs(x - cx - lean * (bot - y)) / (half * (0.5 + 0.6 * (bot - y) / h))
      return above < 0.5 || off > 1.0 ? 0.0 : 0.55 * util.Clamp(1.0 - off) * util.Clamp(1.2 - (bot - y) / h)
    })
    AddSlot(ctx, y, x, util.Pick(SPARK), Dot(y, x, Size(0.0, 0.35)), 0.7 + util.Rnd() * 0.3, 'spark', m)
  endfor
enddef

# A light in the night, seen through the snow: a warm glow that is brightest
# in its middle and fades out without an edge.  No window, no frame.
def Light(ctx: dict<any>, box: list<number>, m: number)
  var [t, l, h, w] = [box[0], box[1], box[2], box[3]]
  var used: dict<list<float>> = {}
  var cy = t + (h - 1) / 2.0
  var cx = l + (w - 1) / 2.0
  var r = h / 2.0
  # a little wider than round, as a light in the haze is
  var D = (y: float, x: float): float => Ball(cy, cx, r, y, cx + (x - cx) * 0.85)
  Loose(ctx, [t, l, h, w], used, 'glow', m, GLOW,
    (y: float, x: float): float => util.Clamp(1.25 - 1.3 * D(y, x)) * 0.95,
    (y: float, x: float): float => util.Clamp(1.05 - D(y, x)))
enddef

def SkyHeight(ctx: dict<any>): number
  return max([2, ctx.rows * 4 / 10])
enddef

# The Plough, and single stars; a moon where there is room for it.
const PLOUGH = [[0.0, 0.0], [0.16, 0.2], [0.34, 0.36], [0.5, 0.52], [0.98, 0.62], [0.86, 1.0], [0.36, 0.9]]

def Stars(ctx: dict<any>, taken: list<list<number>>, m: number)
  var sky = SkyHeight(ctx)
  # not right above or beside something else
  var round = mapnew(taken, (_, b) => [b[0] - 3, b[1] - 4, b[2] + 6, b[3] + 8])
  var mh = min([sky, 9])
  var moon = Place(ctx, mh, 19, round, [min([1, max([0, sky - mh])]), max([0, sky - mh])])
  moon_box = moon
  if !empty(moon)
    add(round, [moon[0] - 1, moon[1] - 4, moon[2] + 2, moon[3] + 8])
    Moon(ctx, moon, m)
  endif
  var h = max([3, sky * 6 / 10])
  var w = max([14, min([34, ctx.cols / 4])])
  var plough = Place(ctx, h, w, round, [0, max([0, sky - h])])
  if !empty(plough)
    for [y, x] in PLOUGH
      AddSlot(ctx, round(plough[0] + y * (h - 1)), round(plough[1] + x * (w - 1)), GOLD, '•', 1.0, 'star', m)
    endfor
  endif
  for i in range(16)
    var p = OpenCell(ctx, 0, sky)
    if !empty(plough) && Overlap([p[0], p[1], 1, 1], plough)
      continue
    endif
    var y = p[0] + util.Rnd() - 0.5
    var x = p[1] + util.Rnd() - 0.5
    AddSlot(ctx, y, x, util.Rnd() < 0.25 ? GOLD : util.Pick(NIGHT), Dot(y, x, Size(0.25, 0.4)), 0.7 + util.Rnd() * 0.3, 'star', m)
  endfor
enddef

# A full moon behind a thin haze: a round of pale points, densest and
# brightest in its middle, with no sharp rim, and a faint ring of light
# around it.
def Moon(ctx: dict<any>, box: list<number>, m: number)
  var r = box[2] / 2.0 - 1.4
  var cy = box[0] + (box[2] - 1) / 2.0
  var cx = box[1] + (box[3] - 1) / 2.0
  var used: dict<list<float>> = {}
  Loose(ctx, box, used, 'moon', m, MOON,
    (y: float, x: float): float => {
      var d = Ball(cy, cx, r, y, x)
      return d < 1.0 ? util.Clamp((1.12 - d) * 4.0) : d < 1.45 ? 0.12 * util.Clamp((1.45 - d) * 3.0) : 0.0
    },
    (y: float, x: float): float => util.Clamp(1.1 - 0.7 * Ball(cy, cx, r, y, x)))
enddef

# ---------------------------------------------------------------- a picture

# g:fuyumado_room_items; the old names are taken, too.
def Items(): list<string>
  return mapnew(config.Get('room_items'), (_, v) => get(OLD, v, v))
enddef

# The items in any order, the sky never as the first when there is another.
def Choose(items: list<string>, first: bool): list<string>
  var pool = filter(copy(KINDS), (_, v) => index(items, v) >= 0)
  var i = len(pool) - 1
  while i > 0
    var j = util.RndN(i + 1)
    var tmp = pool[i]
    pool[i] = pool[j]
    pool[j] = tmp
    i -= 1
  endwhile
  # the first picture always has the tree: it is the easiest to read
  if first && index(pool, 'tree') > 0
    remove(pool, index(pool, 'tree'))
    insert(pool, 'tree')
  elseif len(pool) > 1 && pool[0] == 'stars'
    add(pool, remove(pool, 0))
  endif
  return pool
enddef

# The height and width of each kind in this window, {f} times the full size.
def BoxOf(ctx: dict<any>, kind: string, f: float): list<number>
  var rows = ctx.rows - GROUND + 0.0
  if kind == 'tree'
    # in a tall window a little more than half of it, not lost in a corner
    var h = util.Min(rows - 1.0, util.Max(9.0, util.Max(util.Min(34.0, rows * 0.8), util.Min(50.0, rows * 0.6)))) * f
    return [float2nr(h), float2nr(h * 1.45)]
  elseif kind == 'fire'
    var h = util.Min(rows - 1.0, util.Max(9.0, util.Min(17.0, rows * 0.45))) * f
    return [float2nr(h), float2nr(h * 1.5)]
  endif
  var h = util.Min(rows - 1.0, util.Max(8.0, util.Min(13.0, rows * 0.32))) * f
  return [float2nr(h), float2nr(h * 2.2)]
enddef

# A picture of one thing, and a smaller one beside it: each where the window is
# emptiest, the ground under their feet.  Where there is no room there is none.
# Returns the motifs and the slots, at most {most}.
export def Compose(ctx: dict<any>, first: bool, most: number): list<list<dict<any>>>
  var motifs: list<dict<any>> = []
  slots = []
  var taken: list<list<number>> = []
  var sky = false
  for k in Choose(Items(), first)
    if len(motifs) >= 2
      break
    elseif k == 'stars'
      sky = true
      add(motifs, {kind: 'stars', box: [0, 0, SkyHeight(ctx), ctx.cols]})
      continue
    endif
    var box = Room(ctx, k, taken, empty(motifs))
    if !empty(box)
      var ground = -1
      if k == 'tree' || k == 'fire'
        [box, ground] = OnTheSnow(ctx, box)
      endif
      add(taken, box)
      add(motifs, {kind: k, box: box, ground: ground})
      Draw(ctx, k, box, len(motifs) - 1)
    endif
  endfor
  if sky
    var i = index(mapnew(motifs, (_, v) => v.kind), 'stars')
    Stars(ctx, taken, i)
    if !empty(moon_box)
      motifs[i].moon = moon_box
    endif
  endif
  # (where these are, the next ones rather are not)
  recent = recent[-1 :] + [mapnew(filter(copy(motifs), (_, v) => v.kind != 'stars'), (_, v) => v.box)]
  Thin(most)
  var out = [motifs, slots]
  slots = []
  return out
enddef

# A tree or a fire stands on the snow that lies under it: its foot one row
# into it, whether that is a crest or a hollow.  ctx.ground is the height of
# the snow in each column.  Returns the box, moved up or down, and how high
# the snow is there (-1 when there is none to stand on); while it stands the
# snow does not pile higher there (see snow.vim).
def OnTheSnow(ctx: dict<any>, box: list<number>): list<any>
  var heights: list<float> = get(ctx, 'ground', [])
  if empty(heights)
    return [box, -1]
  endif
  # (at its foot: the middle of the box, where the trunk is)
  var mid = box[1] + box[3] / 2
  var h = 0.0
  var n = 0
  # (the heights may be of a narrower window, just widened: then none)
  var c0 = max([0, mid - 2])
  var c1 = min([len(heights) - 1, mid + 2])
  for c in c0 <= c1 ? range(c0, c1) : []
    h += heights[c]
    n += 1
  endfor
  h = n > 0 ? h / n : 0.0
  var s = max([1, min([4, float2nr(round(h))])])
  var moved = [box[0] - (s - GROUND), box[1], box[2], box[3]]
  if moved[0] >= 0 && moved[0] + moved[2] <= ctx.rows + 1
      && Emptiness(ctx, moved[0], moved[1], moved[2], moved[3]) >= ROOM
    return [moved, s]
  endif
  return [box, GROUND]
enddef

# A place for it, if not in the full size then in a smaller one.
def Room(ctx: dict<any>, kind: string, taken: list<list<number>>, main: bool): list<number>
  for f in main ? [1.0, 0.8, 0.62] : [0.78, 0.62]
    var sz = BoxOf(ctx, kind, f)
    if sz[0] < 5
      break
    endif
    # (the lowest rows are for the snow that lies there)
    var low = max([0, ctx.rows - GROUND - sz[0]])
    # (a light is low as well, as high as the tree or lower, not in the sky)
    var box = Place(ctx, sz[0], sz[1], taken, kind == 'light' ? [low * 6 / 10, low] : [low, low])
    if !empty(box)
      return box
    endif
  endfor
  return []
enddef

def Draw(ctx: dict<any>, kind: string, box: list<number>, m: number)
  if kind == 'tree'
    Tree(ctx, box, m)
  elseif kind == 'fire'
    Fire(ctx, box, m)
  else
    Light(ctx, box, m)
  endif
enddef

# Too many: the plain ones go, here and there.
def Thin(most: number)
  var plain = filter(range(len(slots)), (_, i) => index(['tree', 'glow', 'warm', 'wood'], slots[i].kind) >= 0)
  var out: dict<bool> = {}
  while len(slots) - len(out) > most && !empty(plain)
    out[remove(plain, util.RndN(len(plain)))] = true
  endwhile
  filter(slots, (i, _) => !has_key(out, i))
  while len(slots) > most
    remove(slots, util.RndN(len(slots)))
  endwhile
enddef
