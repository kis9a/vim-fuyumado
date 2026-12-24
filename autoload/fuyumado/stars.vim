vim9script noclear
# Stars: a shooting star, now and then.
#
# It only comes while the hands rest, every 10 to 30 seconds of rest (at
# random).  The first comes a few seconds after :Fuyumado, as soon as the
# hands have left the keys for two seconds: a big one, long and slow, warm
# white, at a gentle slant, where the sky is most open.  It crosses the upper part of the
# window on a slant in about a second: a bright head, close behind it a wedge of
# light, and then a tail that breaks up into single points, which go out one
# after the other.  It flares up before its end.  Each one has its own length,
# direction (down to the right or to the left), angle (shallow, middle or
# steep), color (white, bluish white or pale gold) and brightness; one in six
# is a big one, and its trail stays a little longer.  Mostly one comes alone;
# now and then two or three come almost at once, the same way and nearly the
# same angle, apart from each other.  Every three to six minutes of rest a
# shower comes instead: four to six from one point of the sky, fanning out
# downward, one after the other.
#
# And always some faint stars in the upper part of the sky, each slowly
# brighter and dimmer; now and then one of them flares bluish white.
#
# The way of the star is worked out beforehand as a list of cells, each with
# the moment the head gets there.  A frame draws every cell the head has
# passed, so nothing is skipped however late a frame is.
#
# Points only.  It is never drawn where there is text, nor on the cursor line
# or the lines next to it: there it passes behind.

# Sourced again, it would forget what is on the screen.
if exists('*fuyumado#stars#Update')
  finish
endif

import autoload 'fuyumado.vim' as core
import autoload 'fuyumado/util.vim'
import autoload 'fuyumado/config.vim'
import autoload 'fuyumado/color.vim'
import autoload 'fuyumado/screen.vim'

# a cell is about this many times as tall as it is wide
const ASPECT = 2.2
# seconds from the start in which none comes
const QUIET = 3.0
# the first: so many seconds after the start, and once the hands have been
# still for so long
const FIRST = [3.0, 6.0]
const STILL = 2.0
# seconds the last point of the tail stays after the head has passed
const TAIL = 1.6
const BIG_TAIL = 2.2
# the dots of a braille character: [row][column]
const BITS = [[0x01, 0x08], [0x02, 0x10], [0x04, 0x20], [0x40, 0x80]]
# the colors, and how often each comes (a white one is warm, so that its
# head is not taken for a flake); as it dims each goes colder
const COLORS = [['#fff2cc', 0.5], ['#dde7ff', 0.3], ['#f6dc9a', 0.2]]
const COLD = '#8ea4cc'
# the angles as the eye sees them, below the horizontal, and how often each
# comes: shallow, middle, steep (at most a row a column, so that the way
# has no gaps)
const ANGLES = [[0.18, 0.34, 0.25], [0.38, 0.75, 0.5], [0.82, 1.02, 0.25]]

var flying: list<dict<any>> = []
var cells: list<list<any>> = []
var started = -1.0      # when the layer first ran
var last = -1.0         # when it last ran
var wait = -1.0         # seconds of rest until the next one
var shower_wait = -1.0  # seconds of rest until the next shower
var queue: list<dict<any>> = []    # the others of a group: {at, style}
var dims = [0, 0]
var count = 0
var times: list<float> = []    # when the last few came, for tests
var showers = 0
var shower_stars = 0     # the stars of the showers
var welcomed = false     # the first has come
var recent: list<list<list<number>>> = []   # the ways of the last two
# the faint stars: {r, c, base, ph, per, born, flare}
var sky: list<dict<any>> = []
var sky_cells: list<list<any>> = []
# seconds of rest between two showers
const SHOWER_SEC = [180.0, 360.0]
const STAR_COLOR = '#aab6d6'
const FLARE_COLOR = '#e6eeff'

# How long until the next one: g:fuyumado_meteor_interval, [least, most].
def NextWait(): float
  var iv = config.Get('meteor_interval')
  return util.Between(iv[0], iv[1])
enddef

export def Init(name: string, ctx: dict<any>)
  flying = []
  cells = []
  started = -1.0
  last = -1.0
  wait = util.Between(FIRST[0] - STILL, FIRST[1] - STILL)
  welcomed = false
  recent = []
  shower_wait = util.Between(SHOWER_SEC[0], SHOWER_SEC[1])
  queue = []
  dims = [ctx.rows, ctx.cols]
  count = 0
  times = []
  showers = 0
  shower_stars = 0
  sky = []
  sky_cells = []
enddef

# ---------------------------------------------------------------- the way

# One of a list of [..., how often], at random.
def Weighted(xs: list<list<any>>): list<any>
  var p = util.Rnd()
  for x in xs
    p -= x[-1]
    if p < 0.0
      return x
    endif
  endfor
  return xs[-1]
enddef

# How one looks: {left: whether it goes to the left, angle, col}.
def Style(): dict<any>
  var a = Weighted(ANGLES)
  return {left: util.Rnd() < 0.5, angle: util.Between(a[0], a[1]), col: Weighted(COLORS)[0]}
enddef

# Another of the same group: the same way, nearly the same angle.
def Like(st: dict<any>): dict<any>
  return {left: st.left, angle: util.Min(1.02, util.Max(0.16, st.angle + util.Between(-0.07, 0.07))),
    col: util.Rnd() < 0.7 ? st.col : Weighted(COLORS)[0]}
enddef

# One way across the upper part of the window.  Returns points [row, col,
# where in the half of the cell it comes to first: 0 at the top .. 3 at the bottom,
# and in the other half], one a column, so that each touches the one before.
def Way(ctx: dict<any>, st: dict<any>): list<list<number>>
  var low = util.Max(3.0, ctx.rows * 0.5)            # it ends above this
  var y0 = util.Between(0.0, util.Max(0.5, ctx.rows * 0.12))
  var slope = tan(st.angle) / ASPECT    # rows a column
  var share = get(st, 'welcome', false) ? util.Between(0.45, 0.6) : util.Between(0.25, 0.5)
  var across = util.Min(ctx.cols * share, (low - y0) / slope)
  var n = max([4, float2nr(across)])
  var left: bool = st.left
  var room = util.Max(0.0, ctx.cols - n - 1.0)
  var x0 = left ? util.Between(0.0, room) + n : util.Between(0.0, room)
  return Path(ctx, y0, x0, left, slope, n)
enddef

# {n} points from ({y0}, {x0}), a column each, {slope} rows a column.
def Path(ctx: dict<any>, y0: float, x0: float, left: bool, slope: float, n: number): list<list<number>>
  var out: list<list<number>> = []
  for i in range(n)
    var y = y0 + slope * i
    var r = float2nr(floor(y))
    var c = float2nr(x0) + (left ? -i : i)
    if r >= ctx.rows || r < 0 || c < 0 || c >= ctx.cols
      break
    endif
    add(out, [r, c, float2nr(floor((y - r) * 4.0)), min([3, float2nr(floor((y + slope * 0.5 - r) * 4.0))])])
  endfor
  return out
enddef

def Seen(ctx: dict<any>, p: list<number>): bool
  return index(ctx.excl, p[0]) < 0 && screen.Open(ctx, p[0], p[1])
enddef

# Of a few ways, the one with the most open sky, and away from the others
# that are there.
def Launch(ctx: dict<any>, now: float, st: dict<any>, given: list<list<number>> = [])
  if len(given) >= 4
    Fly(now, given, st)
    return
  endif
  # (near the ones flying, and the ways of the last two: not the same place
  # again and again)
  var near: dict<bool> = {}
  for way in mapnew(flying, (_, m) => m.way) + recent
    for p in way
      for dr in range(-2, 2)
        for dc in range(-4, 4)
          near[(p[0] + dr) * 4096 + p[1] + dc] = true
        endfor
      endfor
    endfor
  endfor
  var best: list<list<number>> = []
  var most = -1.0
  # Looking costs time (in a big window about 0.4 ms a way), and the frame
  # that looks must not hold the snow still: a way all open is taken at once.
  # (A count, not a clock: with the same seed, the same ways.)
  for i in range(get(st, 'welcome', false) ? 10 : 12)
    if most >= 1.0
      break
    endif
    var way = Way(ctx, st)
    var open = 0
    var close = 0
    for p in way
      open += Seen(ctx, p) ? 1 : 0
      close += has_key(near, p[0] * 4096 + p[1]) ? 1 : 0
    endfor
    var score = len(way) == 0 ? 0.0 : (open - 2.0 * close) / len(way) + util.Rnd() * 0.1
    if score > most
      most = score
      best = way
    endif
  endfor
  if empty(best)
    return
  endif
  Fly(now, best, st)
enddef

def Fly(now: float, best: list<list<number>>, st: dict<any>)
  var welcome = get(st, 'welcome', false)
  var big = welcome || util.Rnd() < 0.17
  # (how long each point of the tail stays, and how it looks)
  var dust = mapnew(best, (_, _) => util.Rnd())
  recent = recent[-1 :] + [best]
  add(flying, {at: now, dur: welcome ? util.Between(1.3, 1.7) : util.Between(0.8, 1.4), way: best, dust: dust, big: big,
    b: big ? 1.0 : util.Between(0.75, 1.0), cut: -1.0, col: st.col, shower: get(st, 'shower', false),
    welcome: welcome})
  shower_stars += get(st, 'shower', false) ? 1 : 0
  count += 1
  times = times[-9 :] + [now]
enddef

# ---------------------------------------------------------------- a frame

export def Update(name: string, ctx: dict<any>)
  var now: float = ctx.now
  var dt = last < 0.0 ? 0.0 : util.Max(0.0, util.Min(2.0, now - last))
  last = now
  if started < 0.0
    started = now
  endif
  if dims != [ctx.rows, ctx.cols]
    dims = [ctx.rows, ctx.cols]
    flying = []
  endif
  if !config.Get('meteor')
    flying = []
    queue = []
  elseif (ctx.state != 'idle' && ctx.state != 'away' && !(Opening() && get(ctx, 'still', 0.0) >= STILL))
      || ctx.stopping
    # typing again: the head goes out where it is, the tail fades
    queue = []
    for m in flying
      if m.cut < 0.0
        m.cut = now
      endif
    endfor
  else
    wait -= dt
    shower_wait -= dt
    if !empty(queue) && now >= queue[0].at
      var q = remove(queue, 0)
      Launch(ctx, now, q.style, get(q, 'way', []))
    elseif now - started >= QUIET && empty(flying) && empty(queue)
      Next(ctx, now)
    endif
  endif
  filter(flying, (_, m) => now < m.at + m.dur + Tail(m) && (m.cut < 0.0 || now < m.cut + Tail(m)))
  welcomed = welcomed || count > 0
  if !empty(flying)
    core.Hurry(name)
  endif
  Draw(ctx, now)
  Sky(ctx, now, dt)
enddef

# Before the first has come, or while it is on its way: the keys only have
# to be left for a moment.
def Opening(): bool
  return !welcomed || !empty(filter(copy(flying), (_, m) => m.welcome))
enddef

def Tail(m: dict<any>): float
  return m.big ? BIG_TAIL : TAIL
enddef

# Is it time for the next one?
def Next(ctx: dict<any>, now: float)
  if wait <= 0.0 && !welcomed
    wait = NextWait()
    Launch(ctx, now, {left: util.Rnd() < 0.5, angle: util.Between(0.3, 0.5), col: COLORS[0][0], welcome: true})
  elseif wait <= 0.0
    wait = NextWait()
    if shower_wait <= 0.0
      shower_wait = util.Between(SHOWER_SEC[0], SHOWER_SEC[1])
      Shower(ctx, now)
    else
      Group(ctx, now)
    endif
  endif
enddef

# Four to six from one point high in the sky, fanning out downward to both
# sides, one after the other in a second and a half.  Each starts a little
# away from the point, so that they do not run into each other there.  Of a
# few points, the one whose fan is least behind text.
def Shower(ctx: dict<any>, now: float)
  var k = 4 + util.RndN(3)
  var best: list<list<list<number>>> = []
  var best_score = -1.0
  for i in range(10)
    var r0 = util.Between(0.5, util.Max(1.0, ctx.rows * 0.18))
    var c0 = util.Between(ctx.cols * 0.15, ctx.cols * 0.85)
    var ways = Fan(ctx, r0, c0, k)
    var total = 0
    var seen = 0
    for way in ways
      total += len(way)
      seen += len(filter(copy(way), (_, q) => Seen(ctx, q)))
    endfor
    var score = total == 0 ? 0.0 : (seen + 0.0) / total + util.Rnd() * 0.05
    if score > best_score
      [best, best_score] = [ways, score]
    endif
  endfor
  var st = Style()
  var at = now
  for way in best
    add(queue, {at: at, style: extend(Like(st), {shower: true}), way: way})
    at += util.Between(0.12, 0.4)
  endfor
  sort(queue, (a, b) => a.at < b.at ? -1 : a.at > b.at ? 1 : 0)
  showers += 1
enddef

# The ways of a fan of {k} from the point (r0, c0).
def Fan(ctx: dict<any>, r0: float, c0: float, k: number): list<list<list<number>>>
  var ways: list<list<list<number>>> = []
  for j in range(k)
    var left = j % 2 == 1
    # spread over the fan, from nearly level to steep, on each side
    var side = j / 2
    var per_side = left ? k / 2 : (k + 1) / 2
    var angle = 0.12 + (side + util.Between(0.2, 0.8)) / per_side * 0.85
    var slope = tan(angle) / ASPECT
    var off = util.Between(1.5, 4.0)
    # it ends in the upper half, as the others do
    var low = util.Max(3.0, ctx.rows * 0.5)
    var n = min([float2nr((low - r0) / slope - off), max([5, float2nr(ctx.cols * util.Between(0.1, 0.22))])])
    var x0 = left ? c0 - off : c0 + off
    var way = Path(ctx, r0 + slope * off, x0, left, slope, n)
    if len(way) >= 4
      add(ways, way)
    endif
  endfor
  return ways
enddef

# One, and now and then (one time in five) one or two more of the same kind,
# a moment after it.
def Group(ctx: dict<any>, now: float)
  var st = Style()
  Launch(ctx, now, st)
  var p = util.Rnd()
  var more = p < 0.06 ? 2 : p < 0.2 ? 1 : 0
  var at = now
  for k in range(more)
    at += util.Between(0.1, 0.45)
    add(queue, {at: at, style: Like(st)})
  endfor
enddef

# Its color while bright, colder as it dims.
def Hl(col: string, b: float, nb: string): string
  var q = util.Q(b, 10)
  return color.Shade(color.Mix(COLD, col, q), q, nb)
enddef

def Draw(ctx: dict<any>, now: float)
  cells = []
  if empty(flying)
    return
  endif
  var nb = color.Bg()
  var fade = 1.0 - util.Clamp(core.Progress(ctx, 'swarm')[1] * 2.0)
  for m in flying
    DrawOne(ctx, m, now, fade, nb)
  endfor
enddef

def DrawOne(ctx: dict<any>, m: dict<any>, now: float, fade: float, nb: string)
  var n = len(m.way)
  # the furthest point the head has reached
  var till = m.cut >= 0.0 ? util.Min(now, m.cut) : now
  var head = min([n - 1, float2nr(floor((till - m.at) / m.dur * n))])
  var alive = now < m.at + m.dur && m.cut < 0.0
  # the big point sits in the middle of its cell: where the way does not go
  # through the middle it waits, so that it never leaves the line of its tail
  var k = head
  while k > 0 && head - k < 3 && (m.way[k][2] == 0 || m.way[k][2] == 3)
    k -= 1
  endwhile
  head = alive ? k : head
  for i in range(head + 1)
    var f = (i + 0.0) / n
    var passed = m.at + m.dur * f
    if passed > till
      break
    endif
    # some go out soon, some late: the tail gets holes and comes apart
    var stay = Tail(m) * (0.35 + 0.65 * m.dust[i])
    var age = (now - passed) / stay
    if age >= 1.0
      continue
    endif
    var back = head - i
    # it kindles at the start, flares up at two thirds of its way and burns out
    var flare = exp(-pow((f - 0.68) / 0.12, 2.0)) * 0.35
    var b = m.b * pow(1.0 - age, 1.1) * (0.75 + flare) * util.Clamp(0.25 + f * 4.0) * util.Clamp(0.25 + (1.0 - f) * 4.0)
    # three steps: the head, the two right behind it, and the tail, which is
    # darker (and so colder: see Hl())
    if alive && back == 0
      b = util.Max(b, 1.0)
    elseif alive && back <= 2
      b = util.Max(b, 0.82)
    else
      b *= 0.6
    endif
    var p = m.way[i]
    # here and there a point of the tail is missing, not as a dotted line:
    # more of them the further back, dense by the head and sparse at the end
    if back > 3 && m.dust[i] > util.Max(0.6, 0.94 - 0.02 * back)
      continue
    endif
    if b * fade >= 0.06 && Seen(ctx, p)
      # in front of everything: a picture must not hide it
      add(cells, [p[0], p[1], Glyph(m, i, alive ? back : 99, age), Hl(m.col, util.Clamp(b * fade), nb), 80])
    endif
  endfor
enddef

# A cell of the trail.  Only the head is a big point: big points sit in the
# middle of their cell, and a row of them comes out as stairs.  Behind it fine
# ones, which can sit at any height: two to a cell at first, then one, where the
# way goes through it.
def Glyph(m: dict<any>, i: number, back: number, age: float): string
  if back == 0
    # (at the end it gets small before it goes)
    var left_over = len(m.way) - 1 - i
    if left_over <= 2
      return '·'
    endif
    return left_over > 3 ? '•' : '∙'
  endif
  var way: list<list<number>> = m.way
  var y: number = way[i][2]
  var left = way[0][1] > way[-1][1]
  var j = m.dust[i] < 0.5 ? 0 : 1
  # a point of the trail sinks a little before it goes out
  var sunk = min([3, y + (age > 0.6 ? 1 : 0)])
  var bits = BITS[sunk][j]
  if back <= (m.big ? 16 : 9) && age < 0.45
    # (the side it goes to is the lower one)
    bits = or(BITS[y][left ? 1 : 0], BITS[way[i][3]][left ? 0 : 1])
    if m.big && back <= 6
      bits = or(bits, BITS[max([0, y - 1])][1 - j])
    endif
  endif
  return nr2char(0x2800 + bits)
enddef

export def Cells(name: string, ctx: dict<any>): list<list<any>>
  return sky_cells + cells
enddef

# ---------------------------------------------------------------- faint stars

# A place for a faint star: open sky in the upper part, not next to another.
def SkyPlace(ctx: dict<any>): list<number>
  var top = max([2, float2nr(ctx.rows * 0.45)])
  for i in range(8)
    var r = util.RndN(top)
    var c = util.RndN(max([1, ctx.cols]))
    var near = false
    for st in sky
      near = near || (abs(st.r - r) <= 1 && abs(st.c - c) <= 3)
    endfor
    if !near && Seen(ctx, [r, c])
      return [r, c]
    endif
  endfor
  return []
enddef

def Sky(ctx: dict<any>, now: float, dt: float)
  sky_cells = []
  if !config.Get('twinkle')
    sky = []
    return
  endif
  var want = max([8, min([20, ctx.rows * ctx.cols / 220])])
  # one more now and then, so that they do not all come in at once
  if len(sky) < want && util.Rnd() < 0.3
    var at = SkyPlace(ctx)
    if !empty(at)
      add(sky, {r: at[0], c: at[1], base: util.Between(0.25, 0.6), ph: util.Rnd() * 6.283,
        per: util.Between(3.0, 8.0), born: now, flare: -1.0})
    endif
  endif
  # now and then one flares up
  if !empty(sky) && util.Rnd() < dt * 0.12
    sky[util.RndN(len(sky))].flare = now
  endif
  var nb = color.Bg()
  var fade = 1.0 - util.Clamp(core.Progress(ctx, 'swarm')[1] * 2.0)
  var keep: list<dict<any>> = []
  for st in sky
    # text over it, or the window got smaller: it goes, another comes elsewhere
    if st.r >= ctx.rows || st.c >= ctx.cols || !Seen(ctx, [st.r, st.c])
      continue
    endif
    add(keep, st)
    var b = st.base * (0.6 + 0.4 * sin(st.ph + 6.283 * now / st.per))
    b *= util.Clamp((now - st.born) / 2.0)
    var col = STAR_COLOR
    var g = '·'
    if st.flare >= 0.0
      var age = now - st.flare
      if age < 0.7
        var f = sin(3.14159 * age / 0.7)
        b = util.Max(b, f)
        col = FLARE_COLOR
        g = f > 0.5 ? '∙' : '·'
      else
        st.flare = -1.0
      endif
    endif
    b = util.Clamp(b * fade)
    if b >= 0.08
      # behind everything else
      add(sky_cells, [st.r, st.c, g, color.Shade(col, util.Q(b, 10), nb), 4])
    endif
  endfor
  sky = keep
enddef

export def Clear(name: string)
  flying = []
  cells = []
  sky = []
  sky_cells = []
  queue = []
enddef

# For tests.
export def Debug(): dict<any>
  return {flying: deepcopy(flying), count: count, shower_wait: shower_wait, wait: wait,
    queue: len(queue), cells: len(cells), times: copy(times), showers: showers, shower_stars: shower_stars,
    sky: deepcopy(sky), sky_cells: deepcopy(sky_cells)}
enddef
