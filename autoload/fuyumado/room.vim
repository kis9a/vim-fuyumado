vim9script noclear
# Room: a swarm of points over the whole window.
#
# Points appear one by one anywhere there is no text, drift on a slow,
# swirling flow (ember points rise), and now and then gather, each with its
# own delay, into a loose picture: see picture.vim.  The picture holds for a
# while, a few of its points glimmering, then comes apart from one side and the
# points flow again.  The next picture is a different set, in a different place.
#
#   flow -> gather -> hold -> release -> flow -> ...

# Sourced again, it would forget what is on the screen.
if exists('*fuyumado#room#Update')
  finish
endif

import autoload 'fuyumado.vim' as core
import autoload 'fuyumado/util.vim'
import autoload 'fuyumado/config.vim'
import autoload 'fuyumado/color.vim'
import autoload 'fuyumado/screen.vim'
import autoload 'fuyumado/picture.vim'
import autoload 'fuyumado/snow.vim' as snowfall

const DRIFT = ['#3a4566', '#4a5677', '#5b6789']
# soft colors that some of the drifting points have: pine, berry, gold, sky,
# violet, sea.  A picture is gathered from points that already have a little
# color, so that it does not seem to come from nowhere.
const TINTS = ['#4f8a66', '#b5655a', '#c9a25e', '#5d7fb8', '#8a6fb0', '#5c9aa0']
const TINTED = 0.55
# seconds in which the window fills with points after :Fuyumado: a few at
# first, then more and more
const OPENING = 20.0
# how far ahead of the delays of the picture points appear for it (of the
# gathering, 0 .. 1)
const AHEAD = 0.25
const PHASES = ['flow', 'gather', 'hold', 'release']
const SIDES = ['left', 'right', 'top', 'bottom']
const FREE = 60                     # points that belong to no picture
const MAX_SLOTS = 500
const FOREVER = 1.0e9

var parts: list<dict<any>> = []     # the points
var motifs: list<dict<any>> = []    # the picture being gathered or held
var slots: list<dict<any>> = []     # its target points
var phase = 'flow'
var phase_t = 0.0
var phase_len = 22.0
var cycle = 0
var opened = false                   # a picture has been made since :Fuyumado
var awake = 0.0                      # seconds since :Fuyumado, on its own clock
var release_from = 'left'
var closing = false
var fire = 1.0
var logs = 3
var log_timer = 0.0
var last_now = -1.0
var cells: list<list<any>> = []
var dims = [0, 0]                   # of the window the points are in
var loosened = -1.0                 # when the picture was loosened last
var from_snow = 0
var came = [0, 0.0]                 # (for tests) points called, how far in all

export def Init(name: string, ctx: dict<any>)
  Reset()
  picture.Forget()
  fire = 1.0
  logs = 3
  log_timer = 0.0
  last_now = -1.0
  cells = []
  dims = [ctx.rows, ctx.cols]
  loosened = -1.0
  from_snow = 0
  came = [0, 0.0]
enddef

# No points, no picture.
def Reset()
  parts = []
  motifs = []
  slots = []
  phase = 'flow'
  phase_t = 0.0
  phase_len = 22.0
  cycle = 0
  opened = false
  awake = 0.0
  release_from = 'left'
  closing = false
enddef

# ---------------------------------------------------------------- points

# A point.  target is the slot it belongs to, {} when it is free.  mix goes
# from 0 (a drifting point: col, g, b) to 1 (a point of the picture).  rest is
# true when it has come to its place.
def NewPart(x: float, y: float, kind: string): dict<any>
  var col = kind == 'snow' ? util.Pick(picture.PALE[0 : 1])
    : kind == 'ember' ? picture.AMBER : util.Rnd() < TINTED ? util.Pick(TINTS) : util.Pick(DRIFT)
  var x2 = util.Rnd()
  return {x: x, y: y, vx: 0.0, vy: 0.0, kind: kind, col: col, tint: col, shine: 0.0, dot: '',
    mix: 0.0, cool: 0.2, b: 0.35 + util.Rnd() * 0.45, cb: 0.0, age: 0.0,
    life: 25.0 + util.Rnd() * 45.0, target: {}, ph: util.Rnd() * 6.283, rest: false,
    r: 0, c: 0, g: x2 < 0.55 ? '·' : x2 < 0.88 ? '∙' : '•'}
enddef

# How many points a picture may have in this window: so many that it stays
# dense, in a large one too.
def Most(ctx: dict<any>): number
  return max([150, min([MAX_SLOTS, ctx.rows * ctx.cols / 10])])
enddef

def Full(): bool
  return len(parts) >= len(slots) + FREE
enddef

def Spawn(ctx: dict<any>)
  if !Full()
    var p = picture.OpenCell(ctx, 0, ctx.rows)
    # the snowfall is its own layer; here only drift and a few embers
    var kind = util.Rnd() < 0.85 ? 'drift' : 'ember'
    add(parts, NewPart(p[1] + util.Rnd() - 0.5, p[0] + util.Rnd() - 0.5, kind))
  endif
enddef

def Bind(p: dict<any>, sl: dict<any>)
  p.target = sl
  p.life = FOREVER
  p.rest = false
  sl.part = picture.BOUND
enddef

# Let a point go: it keeps the color it had in the picture for a while.
# {out} is the way out of the picture.
def Unbind(p: dict<any>, out: list<float>, cool: float)
  if !empty(p.target)
    var sl = p.target
    p.tint = sl.col
    # (one of fine points would look like a letter on its way)
    p.dot = picture.IsPoint(sl.g) ? sl.g : '•'
    p.shine = sl.b
    sl.part = picture.GONE
    p.target = {}
  endif
  p.rest = false
  p.cool = cool
  p.life = p.age + 6.0 + util.Rnd() * 14.0
  p.vx += out[0] * (0.15 + 0.2 * util.Rnd()) + (util.Rnd() - 0.5) * 0.2
  p.vy += out[1] * (0.06 + 0.08 * util.Rnd()) + (util.Rnd() - 0.5) * 0.14
enddef

# Seconds in which the color of a point that is let go fades: 4 to 8.
def Cool(): float
  return 1.0 / util.Between(4.0, 8.0)
enddef

# From the middle of its picture to a point of it.
def Outward(p: dict<any>): list<float>
  if empty(p.target)
    return [0.0, 0.0]
  endif
  var box = motifs[p.target.m].box
  var dx = p.x - box[1] - box[3] / 2.0
  var dy = (p.y - box[0] - box[2] / 2.0) * 2.0
  var d = util.Max(0.5, sqrt(dx * dx + dy * dy))
  return [dx / d, dy / d]
enddef

# ---------------------------------------------------------------- phases

def NextPhase(ctx: dict<any>)
  phase_t = 0.0
  if phase == 'flow'
    # the first picture of each :Fuyumado has the tree, though the count goes on
    # (a tree or a fire stands on the snow that lies there)
    ctx.ground = core.IsActive('snow') ? snowfall.Surface() : []
    [motifs, slots] = picture.Compose(ctx, !opened, Most(ctx))
    opened = true
    phase = 'gather'
    phase_len = 25.0
  elseif phase == 'gather'
    phase = 'hold'
    var hold: float = config.Get('room_hold_sec')
    phase_len = hold > 0.0 ? hold : 20.0 + util.Rnd() * 30.0
  elseif phase == 'hold'
    phase = 'release'
    phase_len = 12.0
    release_from = util.Pick(SIDES)
  else
    for p in parts
      if !empty(p.target)
        Unbind(p, Outward(p), Cool())
      endif
    endfor
    slots = []
    motifs = []
    phase = 'flow'
    phase_len = 12.0 + util.Rnd() * 10.0
    cycle += 1
  endif
enddef

# Each target point calls a point to it after its own delay: one that drifts
# not too far away, or a new one that appears some way off.
def Assign(ctx: dict<any>)
  var due = phase == 'hold' ? 1.0 : phase_t / phase_len / 0.85
  var wait = filter(copy(slots), (_, sl) => sl.part == picture.WAITING && due >= sl.delay)
  if empty(wait)
    return
  endif
  var free = filter(copy(parts), (_, p) => empty(p.target) && p.age > 1.0 && p.age < p.life)
  for sl in wait
    var p = FromSnow(sl)
    if empty(p) && !empty(free)
      p = remove(free, Nearest(free, sl))
    elseif empty(p) && !Full()
      # (only when there are not enough: then from some way off)
      p = NewPart(0.0, 0.0, 'drift')
      [p.y, p.x] = Far(ctx, sl)
      add(parts, p)
    endif
    if !empty(p)
      came[0] += 1
      came[1] += sqrt(pow(p.x - sl.x, 2) + pow((p.y - sl.y) * 2.2, 2))
      Bind(p, sl)
    endif
  endfor
enddef

# Of a few of the points, the nearest one.
def Nearest(free: list<dict<any>>, sl: dict<any>): number
  var best = 0
  var bd = 1.0e9
  for i in range(min([5, len(free)]))
    var j = util.RndN(len(free))
    var d = abs(free[j].x - sl.x) + abs(free[j].y - sl.y) * 2.2
    if d < bd
      bd = d
      best = j
    endif
  endfor
  return best
enddef

# An open place 10 to 30 cells away from a slot.
def Far(ctx: dict<any>, sl: dict<any>): list<float>
  for i in range(8)
    var a = util.Rnd() * 6.283
    var d = util.Between(10.0, 30.0)
    var y = sl.y + sin(a) * d * 0.5
    var x = sl.x + cos(a) * d
    if screen.Open(ctx, float2nr(round(y)), float2nr(round(x)))
      return [y, x]
    endif
  endfor
  return [sl.y, sl.x]
enddef

# The flakes a light shines on are made of the snow that is falling: a
# flake is pulled out of the snowfall.
def FromSnow(sl: dict<any>): dict<any>
  if sl.kind != 'haze' || Full()
      || util.Rnd() >= 0.8 || !core.IsActive('snow')
    return {}
  endif
  var flake = snowfall.Take(sl.x, sl.y)
  if empty(flake)
    return {}
  endif
  var p = NewPart(flake[0], flake[1], 'snow')
  p.col = picture.PALE[flake[2]]
  p.g = ['·', '∙', '•'][flake[2]]
  p.b = 0.5 + 0.2 * flake[2]
  p.cb = 1.0
  p.vy = 0.1
  add(parts, p)
  from_snow += 1
  return p
enddef

# The picture comes apart from one side to the other, along a ragged edge.
def Release()
  var f = phase_t / phase_len
  for p in parts
    if empty(p.target)
      continue
    endif
    var sl = p.target
    var box = motifs[sl.m].box
    var fx = (sl.x - box[1]) / util.Max(1.0, box[3] + 0.0)
    var fy = (sl.y - box[0]) / util.Max(1.0, box[2] + 0.0)
    var across = release_from == 'left' || release_from == 'right'
    var u = release_from == 'left' ? fx : release_from == 'right' ? 1.0 - fx
      : release_from == 'top' ? fy : 1.0 - fy
    u += 0.22 * sin(p.ph * 5.0) + 0.08 * sin((across ? fy : fx) * 6.0 + p.ph * 0.2)
    if u < f * 1.5 - 0.25
      Unbind(p, Outward(p), Cool())
    endif
  endfor
enddef

# The closing: everything scatters and fades.  Each point remembers what it
# was, for when the closing is turned back.
def Close()
  if !closing
    closing = true
    for p in parts
      p.was = {target: p.target, life: p.life}
    endfor
  endif
  for p in parts
    if !empty(p.target)
      Unbind(p, Outward(p), 0.35)
      # not all at the same time
      p.life = p.age + util.Rnd() * 1.2
    elseif p.life > p.age + 1.5
      p.life = p.age + util.Rnd() * 1.2
    endif
  endfor
enddef

def Reopen()
  closing = false
  for p in parts
    if has_key(p, 'was')
      if !empty(p.was.target)
        Bind(p, p.was.target)
      else
        p.life = util.Max(p.was.life, p.age + 5.0)
      endif
      remove(p, 'was')
    endif
  endfor
  # points that are gone already: their places wait for others
  for sl in slots
    if sl.part == picture.GONE && phase != 'release'
      sl.part = picture.WAITING
    endif
  endfor
enddef

# ---------------------------------------------------------------- motion

def Flow(x: float, y: float, t: float): list<float>
  var a = 3.1416 * (sin(x * 0.085 + t * 0.07) * cos(y * 0.19 - t * 0.05)
    + 0.6 * sin((x + y) * 0.045 + t * 0.03))
  return [cos(a), sin(a) * 0.5]
enddef

# Toward its place in the picture, and to rest there.
def Pull(p: dict<any>, f: list<float>, dt: float, t: float)
  var sl = p.target
  var dx = sl.x - p.x
  var dy = sl.y - p.y
  var d = sqrt(dx * dx + dy * dy)
  var pull = d > 3.0 ? 0.012 : 0.04
  var stray = d > 2.0 ? 0.012 : 0.0
  p.vx = p.vx * 0.9 + dx * pull + f[0] * stray
  p.vy = p.vy * 0.9 + dy * pull + f[1] * stray
  p.mix = util.Min(1.0, p.mix + dt * (d < 4.0 ? 0.5 : 0.12))
  if d < 0.6 && p.mix >= 1.0 && p.cb > 0.97
    p.rest = true
    p.over = ''
    p.x = sl.x
    p.y = sl.y
    p.vx = 0.0
    p.vy = 0.0
    p.cb = 1.0
  endif
enddef

def Wander(p: dict<any>, f: list<float>, dt: float)
  var sink = p.kind == 'snow' ? 0.006 : p.kind == 'ember' ? -0.005 : 0.0
  p.vx = p.vx * 0.96 + f[0] * 0.006
  p.vy = p.vy * 0.96 + f[1] * 0.006 + sink
  p.mix = util.Max(0.0, p.mix - dt * p.cool)
enddef

# Move one point; false when it is gone.
def MovePart(p: dict<any>, ctx: dict<any>, dt: float, t: float, quiet: bool): bool
  p.age += dt
  var free = empty(p.target)
  if free
    Wander(p, Flow(p.x, p.y, t), dt)
  else
    Pull(p, Flow(p.x, p.y, t), dt, t)
  endif
  var sp = sqrt(p.vx * p.vx + p.vy * p.vy)
  var cap = free ? 0.3 : 0.6
  if sp > cap
    p.vx *= cap / sp
    p.vy *= cap / sp
  endif
  # (a free point drifts as far in a long frame as in two short ones)
  var s = free ? get(ctx, 'step', 1.0) : 1.0
  p.x += p.vx * s
  p.y += p.vy * s
  # fade in when born, fade out at the end of its life
  var want = p.age > p.life ? 0.0 : quiet && free ? 0.55 : 1.0
  # (slowly in, so that a point is not there all at once)
  p.cb += (want - p.cb) * util.Min(1.0, dt * (ctx.stopping ? 1.4 : want > p.cb ? 0.4 : 0.8))
  var outside = p.y < -2.0 || p.y > ctx.rows + 1.0 || p.x < -2.0 || p.x > ctx.cols + 1.0
  return !(p.age > p.life && p.cb < 0.03) && !(free && outside)
enddef

# ---------------------------------------------------------------- frame

def FireTarget(st: string): float
  return st == 'idle' ? 0.8 : st == 'away' ? 0.3 + 0.3 * logs / 3.0 : 1.0
enddef

# The picture gathers while the hands rest; typing slows it down.
def Rate(st: string): float
  return st == 'typing' ? 0.35 : st == 'back' ? 0.5 : st == 'away' ? 0.7 : 1.0
enddef

def FreeTarget(st: string): number
  return st == 'typing' || st == 'back' ? 20 : st == 'away' ? 45 : 60
enddef

def UpdateFire(st: string, dt: float)
  var target = FireTarget(st)
  fire += (target - fire) * util.Min(1.0, dt * (target > fire ? 1.6 : 0.3))
  if st == 'away'
    log_timer += dt
    if log_timer >= config.Get('room_log_sec') && logs > 0
      logs -= 1
      log_timer = 0.0
    endif
  endif
enddef

def UpdatePhase(ctx: dict<any>, dt: float)
  phase_t += dt * Rate(ctx.state)
  if phase_t >= phase_len
    NextPhase(ctx)
  endif
  if phase == 'gather' || phase == 'hold'
    Assign(ctx)
  elseif phase == 'release'
    Release()
  endif
enddef

# New points appear here and there.  After :Fuyumado the window fills slowly,
# in about twenty seconds, though your hands have only just left the keys.
# While a picture gathers, more appear all over the window, ahead of the
# points of the picture that will call them: the picture is made of points
# that come from everywhere, not of points born at their places.
def Refill(ctx: dict<any>, tempo: float)
  var free = 0
  for p in parts
    free += empty(p.target) ? 1 : 0
  endfor
  var want = FreeTarget(ctx.state)
  var ramp = 1.0
  if !opened && phase == 'flow'
    want = max([want, FreeTarget('away')])
    ramp = 0.05 + 0.95 * util.Smooth(util.Clamp(awake / OPENING))
  endif
  var n = 1
  if phase == 'gather'
    var due = phase_t / phase_len / 0.85 + AHEAD
    want += len(filter(copy(slots), (_, sl) => sl.part == picture.WAITING && due >= sl.delay))
    n = 4
  endif
  for i in range(n)
    if free < float2nr(want * ramp) && util.Rnd() < 0.5 * tempo
      Spawn(ctx)
      free += 1
    endif
  endfor
enddef

export def Update(name: string, ctx: dict<any>)
  var t: float = ctx.now
  var dt = last_now < 0.0 ? 0.0 : util.Max(0.0, util.Min(0.5, t - last_now))
  last_now = t
  var tempo: float = config.Get('tempo')
  dims = [ctx.rows, ctx.cols]
  UpdateFire(ctx.state, dt)
  if ctx.stopping
    Close()
  else
    if closing
      Reopen()
    endif
    awake += dt * tempo
    UpdatePhase(ctx, dt * tempo)
    Refill(ctx, tempo)
  endif
  var quiet = ctx.state == 'typing' || ctx.state == 'back'
  filter(parts, (_, p) => p.rest || MovePart(p, ctx, dt * tempo, t, quiet))
  Render(ctx, t, quiet)
enddef

# How bright a point of the picture is now, 1.0 for as it is.  In a few steps
# and slowly, so that few cells change from frame to frame: most points stay
# the same, a third of them glimmer a little.
def Wave(p: dict<any>, kind: string, st: string, t: float): float
  if kind == 'warm'
    var w = sin(t * (0.6 + p.ph * 0.15) + p.ph * 4.0) + 0.5 * sin(t * 1.7 + p.ph * 9.0)
    return (0.5 + 0.5 * fire) * (0.84 + 0.16 * round(w * 0.9))
  elseif kind == 'bulb'
    var period = st == 'idle' ? 11.0 : 5.5
    return 0.76 + 0.24 * util.Q(sin(6.2832 * t / period + p.ph), 2)
  elseif kind == 'spark'
    # now there, now nearly gone
    return (0.5 + 0.5 * fire) * (0.6 + 0.4 * util.Q(sin(t * (0.9 + p.ph * 0.2) + p.ph * 7.0), 1))
  elseif kind == 'star'
    return 0.85 + 0.15 * util.Q(sin(t * 0.6 + p.ph), 1)
  elseif kind == 'glow'
    return p.ph < 1.2 ? 0.88 + 0.12 * util.Q(sin(t * 0.4 + p.ph * 5.0), 1) : 1.0
  elseif p.ph < 2.0 && kind != 'wood'
    return 0.86 + 0.14 * util.Q(sin(t * (0.4 + p.ph * 0.15) + p.ph * 9.0), 1)
  endif
  return 1.0
enddef

# Does Wave() never change for this point?
def Still(p: dict<any>): bool
  var kind: string = p.target.kind
  return kind == 'wood' || (kind == 'glow' ? p.ph >= 1.2 : p.ph >= 2.0 && index(['tree', 'moon', 'haze'], kind) >= 0)
enddef

# The color, brightness and character of a point.
def Dressed(p: dict<any>, st: string, t: float): list<any>
  if !empty(p.target)
    var sl = p.target
    var wave = Wave(p, sl.kind, st, t)
    if p.rest
      return [sl.col, sl.b * wave, sl.g]
    endif
    # (what was let go and is called again has a color already)
    var col = p.mix >= 0.99 ? sl.col : color.Mix(p.col, sl.col, util.Q(p.mix, 4))
    return [col, (p.b * (1.0 - p.mix) + sl.b * p.mix * wave) * p.cb, p.g]
  elseif p.mix > 0.1
    return [color.Mix(p.col, p.tint, util.Q(util.Min(1.0, p.mix * 1.3), 4)),
      (p.b * (1.0 - p.mix) + p.shine * p.mix) * p.cb, p.mix > 0.6 ? p.dot : p.g]
  endif
  return [p.col, p.b * p.cb, p.g]
enddef

# A point goes to the next cell only when it is well inside it: it does not
# hop to and fro between two.
const EDGE = 0.65

def Settle(p: dict<any>)
  if abs(p.y - p.r) > EDGE
    p.r = float2nr(round(p.y))
  endif
  if abs(p.x - p.c) > EDGE
    p.c = float2nr(round(p.x))
  endif
enddef

def Render(ctx: dict<any>, t: float, quiet: bool)
  var out: list<list<any>> = []
  var nb = color.Bg()
  # (the names of the groups mean other colors after a Forget())
  var over = nb .. color.Generation()
  var fade = core.Fade(ctx, 'swarm')
  var seen: dict<number> = {}
  for p in parts
    # most of a picture stays as it is
    if p.rest && has_key(p, 'cell') && p.over == over && fade >= 1.0
      var cell: list<any> = p.cell
      if screen.Open(ctx, cell[0], cell[1]) && !(quiet && abs(cell[0] - ctx.crow) <= 1)
        seen[cell[0] * 1024 + cell[1]] = 300
        add(out, cell)
      endif
      continue
    endif
    if p.rest
      p.r = float2nr(round(p.y))
      p.c = float2nr(round(p.x))
    else
      Settle(p)
    endif
    var r: number = p.r
    var c: number = p.c
    # (while you type, none on your line or the lines next to it)
    if !screen.Open(ctx, r, c) || (quiet && abs(r - ctx.crow) <= 1)
      continue
    endif
    var [col, b0, g] = Dressed(p, ctx.state, t)
    var b = util.Clamp(b0 * fade)
    if b < 0.05
      continue
    endif
    # of the points in one cell, the brightest; a picture before what drifts
    var key = r * 1024 + c
    var bi = float2nr(b * 100) + (p.rest ? 200 : 0)
    if get(seen, key, -1) >= bi
      continue
    endif
    seen[key] = bi
    # (a picture stands in front of the snow that lies there)
    var cell = [r, c, g, color.Shade(col, util.Q(b, p.rest ? 8 : 5), nb), empty(p.target) ? 40 : 68]
    add(out, cell)
    if p.rest && fade >= 1.0 && Still(p)
      p.cell = cell
      p.over = over
    endif
  endfor
  cells = out
enddef

export def Cells(name: string, ctx: dict<any>): list<list<any>>
  return cells
enddef

# ---------------------------------------------------------------- events

export def Event(name: string, event: string, info: dict<any>)
  if event == 'StateChanged' && info.state == 'back'
    ComeBack()
  endif
enddef

# Coming back builds up the fire and loosens the picture a little.
def ComeBack()
  if logs < 3
    logs = 3
    log_timer = 0.0
  endif
  # (not again and again: nothing would be left of it)
  if loosened >= 0.0 && util.Now() - loosened < 15.0
    return
  endif
  loosened = util.Now()
  for p in parts
    if !empty(p.target) && util.Rnd() < 0.3
      Unbind(p, Outward(p), Cool())
    endif
  endfor
enddef

export def Clear(name: string)
  Reset()
  cells = []
enddef

# For the snow: a point on a branch of the tree that stands there, where some
# snow may slide off: [y, x], or [] when no tree stands.  One of the wider
# half of a tier, rather than near the trunk, and not of the lowest.
export def Branch(): list<float>
  if phase != 'hold'
    return []
  endif
  # (not from the lowest branches: there it is in the snow at once)
  var on = filter(copy(slots), (_, sl) => sl.kind == 'tree' && sl.part >= 0
    && sl.y < motifs[sl.m].box[0] + motifs[sl.m].box[2] * 0.75)
  if empty(on)
    return []
  endif
  var best: dict<any> = {}
  var far = -1.0
  for i in range(3)
    var sl = on[util.RndN(len(on))]
    var box = motifs[sl.m].box
    var d = abs(sl.x - (box[1] + (box[3] - 1) / 2.0))
    if d > far
      far = d
      best = sl
    endif
  endfor
  return [best.y, best.x]
enddef

# For the snow: the lights of the picture and how strongly they shine on the
# snow round them, growing as it gathers, going as it comes apart:
# [{y, x, ry, rx, kind, k}, ...], kind 'Warm' (a fire, a light) or 'Moon'.
# The moon lights the flakes round it, and a little the snow under it.
export def Lights(rows: number): list<dict<any>>
  var k = phase == 'gather' ? util.Smooth(phase_t / phase_len / 0.85)
    : phase == 'hold' ? 1.0
    : phase == 'release' ? 1.0 - util.Smooth(phase_t / phase_len / 0.6) : 0.0
  k = util.Q(k, 4)
  if k <= 0.0
    return []
  endif
  var out: list<dict<any>> = []
  for m in motifs
    var [t, l, h, w] = m.box
    if m.kind == 'fire'
      add(out, {y: t + h - 1.5, x: l + (w - 1) / 2.0, ry: 5.0, rx: w * 0.5 + 5.0, kind: 'Warm', k: k})
    elseif m.kind == 'light'
      add(out, {y: t + (h - 1) / 2.0, x: l + (w - 1) / 2.0, ry: h * 0.6 + 2.5, rx: w * 0.6 + 5.0, kind: 'Warm', k: k * 0.85})
    elseif m.kind == 'stars' && has_key(m, 'moon')
      var [mt, ml, mh, mw] = m.moon
      var x = ml + (mw - 1) / 2.0
      add(out, {y: mt + (mh - 1) / 2.0, x: x, ry: mh * 0.8, rx: mw * 0.85, kind: 'Moon', k: k})
      add(out, {y: rows + 0.0, x: x, ry: 4.0, rx: mw * 0.8, kind: 'Moon', k: k * 0.6})
    endif
  endfor
  return out
enddef

# For the snow: where a tree or a fire stands, and how high the snow may lie
# at its foot: [[first column, last column, height], ...].
export def Grounds(): list<list<number>>
  if phase != 'gather' && phase != 'hold'
    return []
  endif
  var out: list<list<number>> = []
  for m in motifs
    var g = get(m, 'ground', -1)
    if type(g) == v:t_number && g > 0
      # under a fire the snow melts a little: a row lower than it stood
      add(out, [m.box[1], m.box[1] + m.box[3] - 1, m.kind == 'fire' ? g - 1 : g])
    endif
  endfor
  return out
enddef

# For the snow: a picture is gathered or held.
export def Gathered(): bool
  return phase == 'gather' || phase == 'hold'
enddef

# The picture stands as it is (the core may draw it less often then).
export def Holding(): bool
  return phase == 'hold'
enddef

# For tests.
export def Debug(): dict<any>
  var bound = filter(copy(parts), (_, p) => !empty(p.target))
  return {parts: len(parts), bound: len(bound),
    settled: len(filter(copy(bound), (_, p) => p.mix > 0.9)), rest: len(filter(copy(bound), (_, p) => p.rest)), slots: len(slots),
    phase: phase, phase_t: phase_t, phase_len: phase_len, cycle: cycle,
    motifs: mapnew(motifs, (_, m) => m.kind), boxes: mapnew(motifs, (_, m) => m.box),
    logs: logs, fire: fire, cells: len(cells),
    grounds: Grounds(), from_snow: from_snow, came: came[0] > 0 ? came[1] / came[0] : 0.0, tinted: len(filter(copy(parts), (_, v) => index(TINTS, v.col) >= 0))}
enddef

# For tests: move on to a phase.
export def SetPhase(name: string, ctx: dict<any>)
  var n = 0
  while phase != name && n < 8
    NextPhase(ctx)
    n += 1
  endwhile
enddef
