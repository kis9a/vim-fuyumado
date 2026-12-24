vim9script noclear
# Snow: it is always falling, over the whole window, from the first moment.
#
# Sparse points come down from the top, slowly and swaying a little.  Three
# depths: far flakes are small, dim and slow; near ones are bigger, brighter
# and a little faster.  At the start there are only a few, and more come in
# over the first half minute.  While you type it is thinner and calmer; when
# your hands rest a little more falls.  The room layer may take a flake as
# material for a picture (the glow of a light): see Take().
#
# Some of the snow lies at the bottom of the window as a low, uneven bank of
# points: white along its surface, sparse and calm below.  It grows while your
# hands rest (a row in 30 seconds at first), hardly at all while you type,
# levels out with its neighbours, and settles as it nears its full height.
#
# While your hands rest the wind comes in gusts, every 18 to 36 seconds, for
# two to four seconds: it lifts points off the surface of the bank and carries
# them downwind, where they land again, and the falling flakes slant with it.
# What it takes from one place it gives to another, and over the minutes the
# crests of the bank wander downwind (g:fuyumado_snow_wind).
#
# While your hands rest, a falling flake now and then catches the light for a
# moment, and here and there a point on the surface of the bank glints and
# goes out again (g:fuyumado_twinkle).
#
# While your hands rest, now and then a near flake is seen as a crystal for a
# moment (*), and is a flake again; it falls on as it did
# (g:fuyumado_snow_crystals).
#
# Flakes are never drawn on a character of code.

# Sourced again, it would forget what is on the screen.
if exists('*fuyumado#snow#Update')
  finish
endif

import autoload 'fuyumado.vim' as core
import autoload 'fuyumado/util.vim'
import autoload 'fuyumado/config.vim'
import autoload 'fuyumado/color.vim'
import autoload 'fuyumado/screen.vim'
import autoload 'fuyumado/room.vim' as roomlayer

const MAX = 360
# share of the window cells that are falling flakes, by state
const PCT = {typing: 0.018, back: 0.018, idle: 0.03, away: 0.024}
const SPEED = {typing: 0.8, back: 0.8, idle: 1.0, away: 0.7}
# far, middle, near
const VY = [0.06, 0.1, 0.15]
const AMP = [0.5, 0.9, 1.3]
# (a far one is so small that it can be anywhere in its cell: see Small())
const GLYPHS = [['·'], ['∙', '·', '∙'], ['•', '∙', '•']]
const RAMP_SEC = 30.0
# the share of the flakes that hesitate as they fall: see Hesitate()
const HESITANT = 0.05
# the bank at the bottom
const DRIFT_MAX = 4.0
# seconds of rest in which it grows by one row, and how high it gets on average
const ROW_SEC = 30.0
const FULL = 2.9
const GRAIN = 0.3
# how dense the dots are, by how deep they lie: loose at the very top
const DENSE = [0.55, 0.6, 0.46, 0.34, 0.26, 0.2]
const MAX_BANKS = 8
const LAND = {typing: 0.04, back: 0.08, idle: 1.0, away: 0.8}
const DRIFT_SHADES = 4
# braille dot bits by [dot row from the top][dot col]
const BITS = [[0x01, 0x08], [0x02, 0x10], [0x04, 0x20], [0x40, 0x80]]
# how one flake's worth is shared with the columns next to it (sums to 1)
const SPREAD = [0.06, 0.12, 0.2, 0.24, 0.2, 0.12, 0.06]

var flakes: list<dict<any>> = []
var cells: list<list<any>> = []
var start = -1.0
var taken = 0
var born = [0, 0, 0]
var born_vy = [0.0, 0.0, 0.0]
var drift: list<float> = []
var drift_cells: list<list<any>> = []
var banks: dict<list<float>> = {}    # of windows of other widths
var drift_key = ''
var columns: list<list<list<any>>> = []   # of each column its cells
var column_keys: list<number> = []
var due = 0.0                        # what the flakes may add to the bank now
var last = -1.0
var shape: list<float> = []          # where the wind piles the snow higher
var grounds: list<list<number>> = []  # where a picture stands: see Cap()
var lights: list<dict<any>> = []      # what shines on the snow: see Lit()
var caps: list<float> = []           # Cap() and Wind() of each column, made
var winds: list<float> = []          # again when the shape or the grounds change
# points of the bank that glint: {r, c, g, at, till}
var glints: list<dict<any>> = []
var glint_cells: list<list<any>> = []
var glint_last = -1.0
var flashes = 0                      # (for tests) how many flakes caught the light
# a second, while the hands rest: flakes that catch the light, points of the bank
# the wind: seconds of rest between gusts, how long one lasts, how far the
# crests go in a second of a full gust (columns), points in the air at most
const GUST_EVERY = [18.0, 36.0]
const GUST_LEN = [2.0, 4.0]
const SHIFT = 0.7
const SPRAY_MAX = 120
const SPRAY_RATE = 120.0
const SPRAY_AMOUNT = 0.03
# the waves of the shape of the bank (see Wind())
const WAVES = [0.07, 0.19, 0.43]
const TWO_PI = 6.283185307179586
var gust = 0.0                       # how strong the wind is now, 0 .. 1
var gust_at = -1.0
var gust_len = 0.0
var gust_wait = 0.0                  # seconds of rest until the next
var wind_dir = 1                     # 1: to the right, -1: to the left
var gust_ph = 0.0                    # where its strong and weak bands lie
var spray: list<dict<any>> = []      # points in the air: {x, y, vx, vy, amt}
var spray_cells: list<list<any>> = []
var wind_last = -1.0
var gusts = 0                        # (for tests)
var carried = 0.0                    # what landed again
var taken_up = 0.0                   # what was lifted
var shifted = 0.0                    # how far the crests have gone, in columns
# a near flake seen as a crystal: how many a second in a window of 30 x 100
# (more in a bigger one, up to three times), how long, and its shape (ASCII:
# many fonts draw ✻ ✼ ✽ ❅ ❆ wider than a cell, and the terminal cuts them)
const CRYSTAL_RATE = 0.25
const CRYSTAL_SEC = [0.6, 0.9]
const CRYSTAL = '*'
var crystals = 0                     # (for tests) how many were seen
const FLASH_RATE = 0.8
const GLINT_RATE = 1.6
const GLINT_MAX = 4

export def Init(name: string, ctx: dict<any>)
  flakes = []
  lights = []
  cells = []
  start = -1.0
  taken = 0
  born = [0, 0, 0]
  born_vy = [0.0, 0.0, 0.0]
  drift = []
  banks = {}
  drift_cells = []
  drift_key = ''
  due = 0.0
  last = -1.0
  glints = []
  glint_cells = []
  glint_last = -1.0
  flashes = 0
  shape = [util.Rnd() * 6.28, util.Rnd() * 6.28, util.Rnd() * 6.28]
  caps = []
  gust = 0.0
  gust_at = -1.0
  gust_wait = util.Between(GUST_EVERY[0], GUST_EVERY[1])
  slide_wait = util.Between(SLIDE_EVERY[0], SLIDE_EVERY[1])
  slides = 0
  crystals = 0
  wind_dir = util.Rnd() < 0.5 ? 1 : -1
  spray = []
  spray_cells = []
  wind_last = -1.0
  gusts = 0
  carried = 0.0
  taken_up = 0.0
  shifted = 0.0
  DefineColors()
enddef

def DefineColors()
  # Without the night (no true color, or night_bg ''), on a light background
  # the colors of the snow are made darker, until they can be seen.
  var light = !color.NightOn() && &background == 'light'
  var bg = color.Bg()
  if light && color.Contrast(bg, '#ffffff') > 4.0
    # (Normal has no background of its own: 'background' says it is light)
    bg = '#ffffff'
  endif
  var Seen = (fg: string): string => light ? color.Visible(fg, bg) : fg
  var c = config.Get('snow_colors')
  for i in range(3)
    color.Hl('FuyumadoSnow' .. i, Seen(c[i]))
  endfor
  var d = config.Get('snow_drift_colors')
  for i in range(DRIFT_SHADES)
    color.Hl('FuyumadoDrift' .. i, Seen(d[i]))
  endfor
  # near a fire or a light the snow is amber, near the moon silver
  for [name, tint] in items(TINTS)
    for lv in [1, 2]
      var t = LIT_MIX[lv - 1]
      for i in range(3)
        color.Hl('FuyumadoSnow' .. i .. name .. lv, Seen(color.Mix(c[i], tint, t)))
      endfor
      for i in range(DRIFT_SHADES)
        color.Hl('FuyumadoDrift' .. i .. name .. lv, Seen(color.Mix(d[i], tint, t)))
      endfor
    endfor
  endfor
  color.Hl('FuyumadoGlint', Seen('#ffffff'))
  color.Hl('FuyumadoCrystal', Seen('#dce8ff'))
  color.Hl('FuyumadoGlintSoft', Seen('#c9d6ee'))
  drift_key = ''
enddef

const TINTS = {Warm: '#eaa66a', Moon: '#e8eef8'}
# Now and then some snow slides off a branch of the tree: every 3 to 10
# minutes while a tree stands and the hands rest, a few flakes at once.
const SLIDE_EVERY = [180.0, 600.0]
const SLIDE_FLAKES = [5, 8]
var slide_wait = 0.0
var slides = 0                       # (for tests)
const LIT_MIX = [0.3, 0.55]

# How the snow at (y, x) is lit: '' (not at all), or the name of a light and
# 1 or 2, as the end of the name of its group.
def Lit(y: float, x: float): string
  for L in lights
    var dy = (y - L.y) / L.ry
    var dx = (x - L.x) / L.rx
    var d = dx * dx + dy * dy
    if d < 1.0
      var t = (1.0 - sqrt(d)) * L.k
      return t > 0.45 ? L.kind .. '2' : t > 0.12 ? L.kind .. '1' : ''
    endif
  endfor
  return ''
enddef

def NewFlake(x: float, y: float): dict<any>
  var p = util.Rnd()
  var size = p < 0.38 ? 0 : p < 0.68 ? 1 : 2
  var g = GLYPHS[size]
  var vy = VY[size] * (0.8 + 0.4 * util.Rnd())
  born[size] += 1
  born_vy[size] += vy
  return {x: x, y: y, size: size, g: g[util.RndN(len(g))],
    vy: vy, ph: util.Rnd() * 6.283, u: util.Rnd(),
    dph: 0.07 + 0.1 * util.Rnd(), amp: AMP[size] * (0.7 + 0.6 * util.Rnd())}
enddef

# 1, going to 0 as the closing goes on.  The snow does not wait for any
# opening: it starts at once, with a few flakes.
def Ending(ctx: dict<any>): float
  var p = core.Progress(ctx, 'snow')[1]
  return 1.0 - util.Smooth(p)
enddef

# About one flake in twenty hesitates: now and then it nearly stops, or rises
# a little, then falls on.  1.0 for the others.  (From its own phase, so the
# same flake does it the same way.)
def Hesitate(f: dict<any>): float
  if f.u >= HESITANT
    return 1.0
  endif
  var w = sin(f.ph * 0.31 + f.u * 97.0) + 0.5 * sin(f.ph * 0.73 + f.u * 41.0)
  return w < -0.9 ? -0.25 : w < -0.4 ? 0.15 : 1.0 + 0.25 * util.Max(0.0, w - 0.6)
enddef

def Col(f: dict<any>): number
  return float2nr(round(f.x + f.amp * sin(f.ph)))
enddef

# How many flakes now: most of them from the start, a little more over the
# first half minute.
def Target(ctx: dict<any>): number
  var t = (ctx.now - start) * config.Get('tempo')
  var ramp = util.Min(1.0, 0.7 + 0.3 * t / RAMP_SEC)
  var n = ctx.rows * ctx.cols * PCT[ctx.state] * config.Get('snow_density')
  n *= ramp * Ending(ctx)
  # while a picture is gathered, a quarter less, so it stands out
  if core.IsActive('room') && roomlayer.Gathered()
    n *= 0.75
  endif
  return float2nr(round(util.Min(MAX + 0.0, n)))
enddef

export def Update(name: string, ctx: dict<any>)
  # how many frames of interval_ms this one stands for (more while at rest)
  var step: float = get(ctx, 'step', 1.0)
  var n_step = max([1, float2nr(round(step))])
  if start < 0.0
    start = ctx.now
    # it is already snowing: the flakes are spread over the whole window
    # from the first frame, not waiting to fall in from the top
    for i in range(Target(ctx))
      add(flakes, NewFlake(util.Rnd() * ctx.cols, util.Rnd() * ctx.rows))
    endfor
  endif
  var target = Target(ctx)
  var spd = SPEED[ctx.state] * config.Get('snow_speed')
  # new flakes come in at the top, a few at a time
  for i in range(max([0, min([3 * n_step, target - len(flakes)])]))
    add(flakes, NewFlake(util.Rnd() * ctx.cols, -0.5 - util.Rnd() * n_step))
  endfor
  EnsureDrift(ctx.cols)
  var gr = core.IsActive('room') ? roomlayer.Grounds() : []
  if gr != grounds
    grounds = gr
    caps = []
  endif
  lights = core.IsActive('room') ? roomlayer.Lights(ctx.rows) : []
  var T = config.Get('tempo')
  Grow(ctx, T)
  var gdt = Blow(ctx, T)
  Slide(ctx, gdt)
  for f in flakes
    if gust > 0.0
      # the flakes slant with the wind
      f.x += wind_dir * gust * 2.0 * gdt * (0.6 + 0.2 * f.size)
    endif
    var fall = util.Min(0.9, f.vy * spd * Hesitate(f))
    if step == 1.0
      f.ph += f.dph
      f.y += fall
    else
      f.ph += f.dph * step
      f.y += fall * step
    endif
    # a flake that reaches the bank sinks into it; while the hands rest,
    # most of them add to it
    var c = max([0, min([ctx.cols - 1, Col(f)])])
    if f.y >= ctx.rows - drift[c] - 0.2
      if due > 0.0 && screen.Open(ctx, ctx.rows - 1, c)
        due -= Pile(c, util.Min(due, 0.8))
      endif
      f.dead = true
    endif
  endfor
  filter(flakes, (_, f) => !get(f, 'dead', false) && f.y < ctx.rows + 0.5)
  Level(ctx, T)
  # when there should be fewer, some melt away: slowly, or all at once
  # when the snow stops
  var extra = len(flakes) - target
  if extra > 2 && (ctx.frame % 4 == 0 || target == 0)
    for i in range(target == 0 ? max([1, extra / 6]) : min([extra - 2, n_step]))
      remove(flakes, util.RndN(len(flakes)))
    endfor
  endif
  BuildCells(ctx)
  BuildDrift(ctx)
  BuildSpray(ctx)
  Glint(ctx)
enddef

# Some snow slides off a branch: a few flakes close together, that come apart
# as they fall.  {dt}: seconds since the last frame, times the tempo.
export def Slide(ctx: dict<any>, dt: float, now_too = false)
  if !now_too
    if (ctx.state != 'idle' && ctx.state != 'away') || ctx.stopping
      return
    endif
    slide_wait -= dt
    if slide_wait > 0.0
      return
    endif
  endif
  var at = core.IsActive('room') ? roomlayer.Branch() : []
  if empty(at)
    return
  endif
  slide_wait = util.Between(SLIDE_EVERY[0], SLIDE_EVERY[1])
  var n = SLIDE_FLAKES[0] + util.RndN(SLIDE_FLAKES[1] - SLIDE_FLAKES[0] + 1)
  for i in range(n)
    if len(flakes) >= MAX + 10
      break
    endif
    var f = NewFlake(at[1] + util.Between(-0.8, 0.8), at[0] + util.Between(-0.2, 0.4))
    # a clump of a little bigger ones, at first not swaying much
    f.size = util.Rnd() < 0.5 ? 1 : 2
    f.g = GLYPHS[f.size][0]
    f.amp *= 0.4
    f.u = util.Between(HESITANT, 1.0)
    add(flakes, f)
  endfor
  slides += 1
enddef

# ---------------------------------------------------------------- wind

# The gusts, and the points they carry.  Returns the seconds since the last
# frame.
def Blow(ctx: dict<any>, T: float): float
  var now: float = ctx.now
  var dt = wind_last < 0.0 ? 0.0 : util.Max(0.0, util.Min(0.5, now - wind_last)) * T
  wind_last = now
  var on = config.Get('snow_wind') && (ctx.state == 'idle' || ctx.state == 'away')
    && !ctx.stopping && !empty(drift)
  if gust_at < 0.0
    gust = 0.0
    if on
      gust_wait -= dt
      if gust_wait <= 0.0
        gust_at = now
        gust_len = util.Between(GUST_LEN[0], GUST_LEN[1])
        gust_wait = util.Between(GUST_EVERY[0], GUST_EVERY[1])
        # mostly from the same side
        wind_dir = util.Rnd() < 0.8 ? wind_dir : -wind_dir
        gust_ph = util.Rnd() * 6.283
        gusts += 1
      endif
    endif
  else
    var f = (now - gust_at) / util.Max(0.1, gust_len)
    if f >= 1.0 || !on
      gust_at = -1.0
      gust = 0.0
    else
      gust = pow(sin(f * 3.1416), 1.5)
    endif
  endif
  if gust > 0.0
    # the crests go downwind
    var d = wind_dir * SHIFT * gust * dt
    for i in range(3)
      # (a phase: kept in 0 .. 2 pi, which is what can be saved)
      shape[i] -= WAVES[i] * d
      shape[i] -= floor(shape[i] / TWO_PI) * TWO_PI
    endfor
    shifted += abs(d)
    caps = []
    # points are lifted off the surface
    var n = float2nr(SPRAY_RATE * gust * dt + util.Rnd())
    for i in range(n)
      if len(spray) >= SPRAY_MAX
        break
      endif
      var c = util.RndN(len(drift))
      var here = Local(c, now, len(drift))
      if drift[c] < 0.4 || !Free(ctx, ctx.rows - 1, c) || util.Rnd() > here
        continue
      endif
      drift[c] -= SPRAY_AMOUNT
      taken_up += SPRAY_AMOUNT
      # it skims low over the surface, no higher than half the bank.  It
      # comes out of the surface: slowly at first, dim, then the wind takes it
      var tvx = wind_dir * util.Between(2.0, 4.0) * (0.3 + 1.2 * here)
      add(spray, {x: c + util.Rnd(), y: ctx.rows - drift[c] + 0.15,
        vx: tvx * 0.1, tvx: tvx, vy: -0.2, age: 0.0,
        lift: util.Between(0.8, 1.5), amt: SPRAY_AMOUNT})
    endfor
  endif
  # those in the air fly on, sink and land
  var keep: list<dict<any>> = []
  for p in spray
    p.age += dt
    if p.age < 0.35
      p.vy -= p.lift * dt / 0.35
    endif
    p.vx += (p.tvx - p.vx) * util.Min(1.0, dt * 3.0)
    p.tvx *= pow(0.5, dt)
    p.x += p.vx * dt
    p.y += p.vy * dt
    p.vy += 1.4 * dt
    var c = float2nr(floor(p.x))
    if c < 0 || c >= len(drift)
      continue
    endif
    # no higher than half the bank there
    var top = ctx.rows - drift[c] * 1.5
    if p.y < top
      p.y = top
      p.vy = util.Max(p.vy, 0.0)
    endif
    if p.age > 0.4 && p.vy > 0.0 && p.y >= ctx.rows - drift[c] - 0.1
      carried += Land(c, p.amt)
      continue
    endif
    add(keep, p)
  endfor
  spray = keep
  if !empty(spray)
    core.Hurry('snow')
  endif
  return dt
enddef

# How strong the gust is at column {c}, 0 .. 1: it comes in from the side
# it blows from and sweeps across, and it is not as strong everywhere: bands
# of stronger and weaker wind, which go along with it.
def Local(c: number, now: float, cols: number): float
  if gust_at < 0.0
    return 0.0
  endif
  var t = now - gust_at
  var from = wind_dir > 0 ? c : cols - 1 - c
  # the front: across the window in the first half of the gust
  var front = t / util.Max(0.1, gust_len * 0.5) * cols
  var come = util.Clamp((front - from) / 12.0)
  var band = 0.5 + 0.3 * sin(c * 0.09 - wind_dir * t * 1.3 + gust_ph)
    + 0.2 * sin(c * 0.23 + gust_ph * 2.0)
  return gust * come * util.Clamp(band * band * 1.6)
enddef

# Snow that the wind brings: it lands, a little to each side, where there is
# room for it.
def Land(c: number, amount: float): float
  var added = 0.0
  for d in range(-1, 1)
    var n = c + d
    if n < 0 || n >= len(drift)
      continue
    endif
    var more = amount * [0.25, 0.5, 0.25][d + 1]
    var was = drift[n]
    # (no higher than it may lie: not round the foot of a tree)
    if was < Cap(n)
      drift[n] = util.Min(Cap(n), was + more)
      added += drift[n] - was
    endif
  endfor
  return added
enddef

def BuildSpray(ctx: dict<any>)
  spray_cells = []
  if Ending(ctx) < 0.6
    return
  endif
  var quiet = ctx.state == 'typing' || ctx.state == 'back'
  # each grain two fine dots, one over the other; those in one cell share
  # it, a fast one leaves a dot behind it.  Dim as it leaves the surface,
  # brighter as it rises.
  var dots: dict<number> = {}
  var ages: dict<float> = {}
  for p in spray
    var pts = [[p.x, p.y, 2]]
    if abs(p.vx) > 2.5
      add(pts, [p.x - (p.vx > 0.0 ? 0.5 : -0.5), p.y, 1])
    endif
    for [x, y, n] in pts
      var r = float2nr(floor(y))
      var c = float2nr(floor(x))
      if r < 0 || r >= ctx.rows || c < 0 || c >= ctx.cols || !screen.Open(ctx, r, c)
          || (quiet && abs(r - ctx.crow) <= 1)
        continue
      endif
      var k = r * 4096 + c
      var row = min([3, float2nr((y - r) * 4.0)])
      var col = min([1, float2nr((x - c) * 2.0)])
      var bits = BITS[row][col]
      if n == 2
        bits = or(bits, BITS[row < 3 ? row + 1 : row - 1][col])
      endif
      dots[k] = or(get(dots, k, 0), bits)
      ages[k] = util.Max(get(ages, k, 0.0), p.age)
    endfor
  endfor
  for [k, bits] in items(dots)
    var key = str2nr(k)
    var a = ages[k]
    var hl = a < 0.2 ? 'FuyumadoDrift2' : a < 0.5 ? 'FuyumadoDrift1' : 'FuyumadoSnow2'
    add(spray_cells, [key / 4096, key % 4096, nr2char(0x2800 + bits), hl, 70])
  endfor
enddef

# ---------------------------------------------------------------- glints

# A flake that catches the light, and points of the bank that glint.
def Glint(ctx: dict<any>)
  var now: float = ctx.now
  var dt = glint_last < 0.0 ? 0.0 : util.Max(0.0, util.Min(1.0, now - glint_last))
  glint_last = now
  var on = config.Get('twinkle') && (ctx.state == 'idle' || ctx.state == 'away') && !ctx.stopping
  if on && !empty(flakes) && util.Rnd() < dt * FLASH_RATE
    var f = flakes[util.RndN(len(flakes))]
    if f.size > 0 && f.y >= 0.0
      f.flash = now + util.Between(0.2, 0.3)
      flashes += 1
    endif
  endif
  # a near flake seen as a crystal for a moment
  var rate = CRYSTAL_RATE * util.Min(3.0, util.Max(1.0, ctx.rows * ctx.cols / 3000.0))
  if config.Get('snow_crystals') && (ctx.state == 'idle' || ctx.state == 'away') && !ctx.stopping
      && !empty(flakes) && util.Rnd() < dt * rate
    # (of a few picked at random, a near one that is not one already)
    for k in range(8)
      var f = flakes[util.RndN(len(flakes))]
      if f.size == 2 && f.y >= 0.0 && get(f, 'crystal', 0.0) <= now
        f.crystal = now + util.Between(CRYSTAL_SEC[0], CRYSTAL_SEC[1])
        crystals += 1
        break
      endif
    endfor
  endif
  if on && len(glints) < GLINT_MAX && !empty(columns) && util.Rnd() < dt * GLINT_RATE
    var c = util.RndN(len(columns))
    if !empty(columns[c])
      # the highest cell of the column: the surface
      var top = columns[c][-1]
      add(glints, {r: top[0], c: top[1], g: top[2], at: now, till: now + util.Between(0.35, 0.7)})
    endif
  endif
  glint_cells = []
  var keep: list<dict<any>> = []
  for gl in glints
    # (gone when the bank there has changed)
    if now >= gl.till || !on || gl.c >= len(columns)
        || empty(filter(copy(columns[gl.c]), (_, v) => v[0] == gl.r && v[2] == gl.g))
      continue
    endif
    add(keep, gl)
    # bright at once, then going out
    var hl = now - gl.at < (gl.till - gl.at) * 0.5 ? 'FuyumadoGlint' : 'FuyumadoGlintSoft'
    add(glint_cells, [gl.r, gl.c, gl.g, hl, 66])
  endfor
  glints = keep
enddef

# ---------------------------------------------------------------- the bank

def Resample(from: list<float>, cols: number): list<float>
  var out: list<float> = []
  for c in range(cols)
    out->add(empty(from) ? 0.0 : 0.0 + from[c * len(from) / cols])
  endfor
  return out
enddef

# The bank starts empty.  A window of another width has a bank of its own.
def EnsureDrift(cols: number)
  if len(drift) == cols
    return
  endif
  if !empty(drift)
    banks[len(drift)] = drift
  endif
  if has_key(banks, cols)
    drift = remove(banks, cols)
  else
    drift = Resample(drift, cols)
  endif
  if len(banks) > MAX_BANKS
    banks = {}
  endif
enddef

# The wind piles the snow up unevenly: how high column c may grow, and how much
# of the snow that lands there stays.
def Wind(c: number): float
  Known()
  return c >= 0 && c < len(winds) ? winds[c] : WindOf(c)
enddef

def Cap(c: number): float
  Known()
  return c >= 0 && c < len(caps) ? caps[c] : CapOf(c)
enddef

# (Cap() and Wind() are asked for many times a frame, of every column)
def Known()
  if len(caps) != len(drift)
    winds = mapnew(drift, (c, _) => WindOf(c))
    caps = mapnew(drift, (c, _) => CapOf(c))
  endif
enddef

def WindOf(c: number): float
  if len(shape) < 3
    return 0.5
  endif
  var n = 0.5 + 0.32 * sin(c * WAVES[0] + shape[0]) + 0.22 * sin(c * WAVES[1] + shape[1])
    + 0.1 * sin(c * WAVES[2] + shape[2])
  return util.Clamp(n)
enddef

def CapOf(c: number): float
  var cap = 1.8 + (DRIFT_MAX - 1.8) * WindOf(c)
  # where a tree or a fire stands no higher than it stood on, all under it:
  # its lowest branches stay above the snow
  for g in grounds
    if c >= g[0] && c <= g[1]
      return util.Min(cap, g[2] + 0.0)
    endif
  endfor
  return cap
enddef

# For the room layer: how high the snow lies in each column.
export def Surface(): list<float>
  return copy(drift)
enddef

# Snow lies only past the end of a line: in an indent it looks like a part of it.
def Free(ctx: dict<any>, r: number, c: number): bool
  return r >= 0 && c >= ctx.spans[r][1]
enddef

# The bank grows by a row in ROW_SEC, however many flakes there are, and slower
# near its full height: what the flakes that land do not bring, fine snow does.
def Grow(ctx: dict<any>, T: float)
  var dt = last < 0.0 ? 0.0 : util.Max(0.0, util.Min(0.5, ctx.now - last))
  last = ctx.now
  # only what is not behind text counts
  var sp: list<number> = ctx.spans[-1]
  var open = filter(copy(drift), (c, _) => c >= sp[1])
  var n = len(open)
  if n == 0
    return
  endif
  var sum = reduce(open, (a, v) => a + v)
  var slow = util.Clamp((FULL - sum / n) / 0.6)
  due += dt * T * LAND[ctx.state] * n / ROW_SEC * slow
  for i in range(max([0, min([40, float2nr(due / GRAIN) - 1])]))
    var c = util.RndN(len(drift))
    if Free(ctx, ctx.rows - 1, c)
      due -= Pile(c, GRAIN)
    endif
  endfor
  due = util.Min(due, n * 0.1)
enddef

# Add {amount} around column {c}: shared with its neighbours, so that a single
# flake never makes a spike; where the wind blows it, more stays.  Returns how
# much was added.
def Pile(c: number, amount: float): float
  var added = 0.0
  for d in range(-3, 3)
    var n = c + d
    if n < 0 || n >= len(drift)
      continue
    endif
    var was = drift[n]
    var more = amount * SPREAD[d + 3] * (0.5 + 1.0 * Wind(n)) * util.Min(1.0, util.Max(0.0, Cap(n) - was) * 2.0)
    # where it lies higher than it may (under a tree, or where a crest has
    # moved on), a flake takes a little off, not all at once
    drift[n] = was > Cap(n) ? util.Max(Cap(n), was - 0.03) : util.Min(Cap(n), was + more)
    added += drift[n] - was
  endfor
  return util.Max(added, amount * 0.1)
enddef

# Even out a little with the neighbours (not so much that the crests and
# hollows go), and settle near the full height.
def Level(ctx: dict<any>, T: float)
  if ctx.frame % 2 != 0 || empty(drift)
    return
  endif
  var n = len(drift)
  var out = copy(drift)
  for c in range(n)
    var l = drift[max([0, c - 1])]
    var r = drift[min([n - 1, c + 1])]
    var h = drift[c] + 0.06 * (l + r - 2.0 * drift[c])
    if h > Cap(c) * 0.95 && h <= Cap(c)
      h -= 0.004 * T
    endif
    # (higher neighbours do not lift it over what it may be: round a tree;
    # nor higher still where it already is too high, at the edge of one)
    h = util.Min(h, util.Max(Cap(c), drift[c]))
    out[c] = util.Max(0.0, util.Min(DRIFT_MAX, h))
  endfor
  # where the crest has moved on, what is too high is carried downwind
  for c in range(n)
    var over = out[c] - Cap(c)
    if over > 0.0
      var e = over * 0.1 + 0.002
      e = util.Min(e, over)
      out[c] -= e
      var to = c + wind_dir
      if to >= 0 && to < n
        out[to] = util.Min(DRIFT_MAX, out[to] + e)
      endif
    endif
  endfor
  drift = out
enddef

# 0 .. 1, always the same for the same place.
def Hash(a: number, b: number, d: number): float
  return (abs(xor(xor(a * 73856093, b * 19349663), d * 83492791)) % 1000) / 1000.0
enddef

# The bank in points.  Only the columns that have changed are made again.
def BuildDrift(ctx: dict<any>)
  var fade = util.Q(Ending(ctx), 10)
  # while you type, not on your line or the lines next to it
  var quiet = ctx.state == 'typing' || ctx.state == 'back'
  var key = string(ctx.spans[-5 :]) .. printf('|%.1f|%d|%d', fade, ctx.rows, quiet ? ctx.crow : -9) .. string(lights)
  if key != drift_key || len(columns) != len(drift)
    drift_key = key
    columns = mapnew(drift, (_, _) => [])
    column_keys = mapnew(drift, (_, _) => -1)
  endif
  var changed = false
  var q = mapnew(drift, (_, h) => float2nr(round(h * 8.0)))
  var n = len(q)
  for c in range(n)
    var k = q[c] * 4096 + q[c > 0 ? c - 1 : 0] * 64 + q[c + 1 < n ? c + 1 : c]
    if k != column_keys[c]
      column_keys[c] = k
      columns[c] = Column(ctx, c, fade)
      changed = true
    endif
  endfor
  if changed
    drift_cells = flattennew(columns, 1)
  endif
enddef

def Column(ctx: dict<any>, c: number, fade: float): list<list<any>>
  var out: list<list<any>> = []
  var quiet = ctx.state == 'typing' || ctx.state == 'back'
  var gone = float2nr((1.0 - fade) * 2.9)
  var tops = Tops(c)
  for k in range(5)
    if tops[0] <= k * 4 && tops[1] <= k * 4
      break
    endif
    var r = ctx.rows - 1 - k
    var g = Free(ctx, r, c) && !(quiet && abs(r - ctx.crow) <= 1) ? DriftGlyph(c, k, tops, fade) : ''
    if g != ''
      # white along the surface, calmer the deeper
      var deep = drift[c] - k - 1.0 + 0.3 * sin(c * 0.31 + k * 1.7) + 0.2 * sin(c * 0.83)
      var lv = deep < 0.1 ? 0 : deep < 0.75 ? 1 : deep < 1.5 ? 2 : 3
      add(out, [r, c, g, 'FuyumadoDrift' .. min([3, lv + gone]) .. Lit(r + 0.5, c + 0.0), 65])
    endif
  endfor
  return out
enddef

# How many dots high the bank is in the two halves of column {c}: smooth from
# column to column, with grains here and there.
def Tops(c: number): list<number>
  var h: float = drift[c]
  if h < 0.01
    return [0, 0]
  endif
  var l = c > 0 ? drift[c - 1] : h
  var r = c + 1 < len(drift) ? drift[c + 1] : h
  return [float2nr(floor((h * 0.75 + l * 0.25) * 4.0 + Hash(c, 0, 5) * 1.8 - 0.4)),
    float2nr(floor((h * 0.75 + r * 0.25) * 4.0 + Hash(c, 1, 5) * 1.8 - 0.4))]
enddef

# Each cell is a braille character.  Dots are dense right under the surface and
# a little sparser below, at no regular distance.  '' when there is none.
def DriftGlyph(c: number, k: number, tops: list<number>, fade: float): string
  # at the closing, the dots go here and there first
  var share = fade
  # a thin layer is of single grains
  var edge = util.Min(0.6, 0.4 + tops[0] * 0.1)
  var dots: list<list<any>> = []
  var surface = false
  for dc in range(2)
    for dr in range(4)
      var j = k * 4 + 3 - dr
      var deep = tops[dc] - 1 - j
      var h = Hash(c, j, dc + 2)
      if deep >= 0 && h < (deep == 0 ? edge : deep < len(DENSE) ? DENSE[deep] : 0.16) * share
        add(dots, [Hash(c, j, dc + 7), BITS[dr][dc]])
        surface = surface || deep == 0
      endif
    endfor
  endfor
  # a cell with many dots is a little square: never more than two, and only
  # one in the lowest row of a deep bank; which ones differs from cell to cell
  sort(dots, (a, b) => a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0)
  var bits = 0
  for d in dots[: surface || k > 0 ? 1 : 0]
    bits = or(bits, d[1])
  endfor
  return bits == 0 ? '' : nr2char(0x2800 + bits)
enddef

# A small point at (y, x) inside its cell: in its upper or in its lower half.
def Small(y: float, x: float): string
  return nr2char(0x2800 + BITS[y - floor(y) < 0.5 ? 0 : 2][x + 0.5 - floor(x + 0.5) < 0.5 ? 0 : 1])
enddef

def BuildCells(ctx: dict<any>)
  var out: list<list<any>> = []
  var quiet = ctx.state == 'typing' || ctx.state == 'back'
  var fade = Ending(ctx)
  for f in flakes
    var r = float2nr(floor(f.y))
    var c = Col(f)
    # not in the gap between two words, where a flake reads like a typo
    if r < 0 || r >= ctx.rows || c < 0 || c >= ctx.cols || !screen.Open(ctx, r, c)
      continue
    endif
    if quiet && abs(r - ctx.crow) <= 1
      continue
    endif
    # inside the bank it cannot be seen
    if c < len(drift) && f.y > ctx.rows - drift[c]
      continue
    endif
    # the closing thins them out and dims them before they go
    if f.u > fade * 1.05
      continue
    endif
    var size = fade < 0.5 ? max([0, f.size - 1]) : f.size
    var hl = get(f, 'flash', 0.0) > ctx.now && !quiet ? 'FuyumadoGlint'
      : 'FuyumadoSnow' .. size .. (empty(lights) ? '' : Lit(f.y, f.x))
    var g = f.size == 0 ? Small(f.y, f.x + f.amp * sin(f.ph)) : f.g
    if get(f, 'crystal', 0.0) > ctx.now && !quiet && size == 2
      [g, hl] = [CRYSTAL, 'FuyumadoCrystal']
    endif
    add(out, [r, c, g, hl, 20])
  endfor
  cells = out
enddef

# For the room layer: take a falling flake as material for a picture.
# Returns [x, y, size], or [] when there is none.  The nearest of a few
# picked at random, so flakes come from all over.
export def Take(x: float, y: float): list<any>
  if empty(flakes)
    return []
  endif
  var best = -1
  var bd = 1.0e9
  for i in range(min([6, len(flakes)]))
    var j = util.RndN(len(flakes))
    var f = flakes[j]
    var d = (f.x - x) * (f.x - x) + (f.y - y) * (f.y - y) * 4.0
    if f.y >= 0.0 && d < bd
      bd = d
      best = j
    endif
  endfor
  if best < 0
    return []
  endif
  var f = remove(flakes, best)
  taken += 1
  return [Col(f) + 0.0, f.y, f.size]
enddef

export def Cells(name: string, ctx: dict<any>): list<list<any>>
  return cells + drift_cells + spray_cells + glint_cells
enddef

export def Event(name: string, event: string, info: dict<any>)
  if event == 'Colors'
    DefineColors()
  endif
enddef

export def Clear(name: string)
  flakes = []
  cells = []
  drift = []
  banks = {}
  drift_cells = []
  drift_key = ''
  start = -1.0
  glints = []
  glint_cells = []
  spray = []
  spray_cells = []
enddef

# For tests.
export def Debug(): dict<any>
  var sizes = [0, 0, 0]
  var speeds = [0.0, 0.0, 0.0]
  for f in flakes
    sizes[f.size] += 1
    speeds[f.size] += f.vy
  endfor
  return {flakes: len(flakes), cells: len(cells), taken: taken, sizes: sizes,
    ys: mapnew(flakes, (_, f) => [f.u, f.y]),
    speeds: mapnew(range(3), (i, _) => sizes[i] > 0 ? speeds[i] / sizes[i] : 0.0),
    born: copy(born), born_speeds: mapnew(range(3), (i, _) => born[i] > 0 ? born_vy[i] / born[i] : 0.0),
    glyphs: uniq(sort(mapnew(flakes, (_, f) => f.g))),
    hesitant: len(filter(copy(flakes), (_, f) => f.u < HESITANT)),
    slowed: len(filter(copy(flakes), (_, f) => Hesitate(f) < 0.5)),
    rising: len(filter(copy(flakes), (_, f) => Hesitate(f) < 0.0)),
    drift: copy(drift), drift_cells: len(drift_cells),
    drift_max: reduce(drift, (a, v) => util.Max(a, v), 0.0),
    drift_min: reduce(drift, (a, v) => util.Min(a, v), DRIFT_MAX),
    drift_sum: reduce(drift, (a, v) => a + v, 0.0),
    flashes: flashes, glints: deepcopy(glint_cells),
    flashing: len(filter(copy(cells), (_, v) => v[3] == 'FuyumadoGlint')),
    gusts: gusts, gust: gust, wind_dir: wind_dir, spray: len(spray), spray_cells: deepcopy(spray_cells),
    carried: carried, taken_up: taken_up, shifted: shifted, shape: copy(shape), lights: deepcopy(lights), slides: slides, slide_wait: slide_wait,
    crystals: crystals, crystal_cells: filter(deepcopy(cells), (_, v) => v[2] == CRYSTAL)}
enddef
