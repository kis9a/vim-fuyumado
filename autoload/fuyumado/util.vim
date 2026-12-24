vim9script noclear
# Small things every script needs: the clock, the random numbers, float
# arithmetic and checks on values read from outside.

# Sourced again, it would forget what is on the screen.
if exists('*fuyumado#util#Now')
  finish
endif

# ---------------------------------------------------------------- the clock

var t0: list<any> = reltime()
# a clock of the test's own; negative: the real one
var test_time = -1.0
var test_base = 0.0
var test_seed = -1

export def Now(): float
  return test_time >= 0.0 ? test_time - test_base : reltimefloat(reltime(t0))
enddef

export def Elapsed(start: list<any>): float
  return reltimefloat(reltime(start)) * 1000.0
enddef

# Called at :Fuyumado: time runs from here, with fresh random numbers.
export def Restart()
  t0 = reltime()
  test_base = test_time
  rng = test_seed >= 0 ? srand(test_seed) : srand()
  log = []
enddef

# For tests: a fixed clock (seconds, negative for the real one) and a seed.
export def TestClock(t: float)
  test_time = t
enddef

export def TestSeed(n: number)
  test_seed = n
enddef

# ---------------------------------------------------------------- random

var rng: list<number> = srand()

export def Rnd(): float
  return rand(rng) / 4294967296.0
enddef

# 0 .. n - 1
export def RndN(n: number): number
  return n < 2 ? 0 : rand(rng) % n
enddef

export def Pick(xs: list<string>): string
  return xs[rand(rng) % len(xs)]
enddef

export def Between(a: float, b: float): float
  return a + (b - a) * Rnd()
enddef

# ---------------------------------------------------------------- floats
# (the builtin max() and min() take floats only since 9.1.1684)

export def Max(a: float, b: float): float
  return a > b ? a : b
enddef

export def Min(a: float, b: float): float
  return a < b ? a : b
enddef

export def Clamp(x: float): float
  return x < 0.0 ? 0.0 : x > 1.0 ? 1.0 : x
enddef

export def Smooth(x: float): float
  var t = x < 0.0 ? 0.0 : x > 1.0 ? 1.0 : x
  return t * t * (3.0 - 2.0 * t)
enddef

export def Q(x: float, n: number): float
  return round(x * n) / n
enddef

# ---------------------------------------------------------------- checks

export def IsNum(v: any, lo: float, hi: float): bool
  var t = type(v)
  if t == v:t_float
    var f: float = v
    return !isnan(f) && f >= lo && f <= hi
  endif
  return t == v:t_number && v >= lo && v <= hi
enddef

export def IsInt(v: any, lo: number, hi: number): bool
  return type(v) == v:t_number && v >= lo && v <= hi
enddef

export def IsOneOf(v: any, names: list<string>): bool
  return type(v) == v:t_string && index(names, v) >= 0
enddef

export def IsHex(v: any): bool
  return type(v) == v:t_string && v =~ '^#\x\{6}$'
enddef

# ---------------------------------------------------------------- messages

# A message that does not fit on the command line, or a second one, makes Vim
# wait for a key: in a timer, or in the middle of typing.  So one a command or
# a frame is shown, and it is cut.  :FuyumadoStats has them all.
const MAX_LOG = 20

var shown = false
var log: list<string> = []

export def BeginMessages()
  shown = false
enddef

# (Not in a very narrow window, where there is no room for any, nor in Insert
# mode, where it may break the undo sequence.)
def MayShow(): bool
  if shown || v:echospace < 12 || mode() !~ '^[nc]'
    return false
  endif
  shown = true
  return true
enddef

def Cut(msg: string): string
  return printf('%.' .. (v:echospace - 1) .. 'S', 'fuyumado: ' .. tr(msg, "\n\t", '  '))
enddef

export def Say(msg: string)
  if MayShow()
    echo Cut(msg)
  endif
enddef

export def Warn(msg: string)
  add(log, msg)
  if len(log) > MAX_LOG
    remove(log, 0)
  endif
  if MayShow()
    echohl WarningMsg
    echomsg Cut(msg)
    echohl None
  endif
enddef

export def Log(): list<string>
  return copy(log)
enddef
