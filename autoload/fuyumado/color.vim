vim9script noclear
# Colors: mixing, contrast, our own highlight groups, and the night that the
# colorscheme's groups move toward and back from.

# Sourced again, it would forget what is on the screen.
if exists('*fuyumado#color#Mix')
  finish
endif

import autoload 'fuyumado/util.vim'
import autoload 'fuyumado/config.vim'

# ---------------------------------------------------------------- arithmetic

def Rgb(hex: string): list<number>
  return [str2nr(hex[1 : 2], 16), str2nr(hex[3 : 4], 16), str2nr(hex[5 : 6], 16)]
enddef

# t = 0 gives a, t = 1 gives b
export def Mix(a: string, b: string, t: float): string
  if len(a) != 7 || len(b) != 7 || a[0] != '#' || b[0] != '#'
    return b
  endif
  var x = Rgb(a)
  var y = Rgb(b)
  return printf('#%02x%02x%02x',
    float2nr(round(x[0] + (y[0] - x[0]) * t)),
    float2nr(round(x[1] + (y[1] - x[1]) * t)),
    float2nr(round(x[2] + (y[2] - x[2]) * t)))
enddef

# '#rrggbb' for a color name or '#rrggbb', '' when there is no such color.
export def ToHex(name: string): string
  if util.IsHex(name)
    return name
  endif
  var key = tolower(name)
  if key == '' || key[0] == '#' || key == 'none'
    return ''
  endif
  var hex = get(v:colornames, key, '')
  return util.IsHex(hex) ? hex : DefaultName(key)
enddef

# Vim's own color names, read rather than sourced: sourcing a script resets
# the column the cursor wants to be in.
var names: dict<string> = {}

def DefaultName(key: string): string
  if empty(names)
    for file in globpath(&runtimepath, 'colors/lists/default.vim', 0, 1)
      for line in readfile(file)
        var m = matchlist(line, "'\([^']\+\)'\s*:\s*'\(#\x\{6}\)'")
        if !empty(m)
          names[m[1]] = m[2]
        endif
      endfor
    endfor
    names[''] = ''
  endif
  return get(names, key, '')
enddef

# Relative luminance and contrast, as in WCAG 2.
def Luminance(hex: string): float
  var lin: list<float> = []
  for v in Rgb(hex)
    var c = v / 255.0
    add(lin, c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4))
  endfor
  return 0.2126 * lin[0] + 0.7152 * lin[1] + 0.0722 * lin[2]
enddef

def Ratio(a: float, b: float): float
  return (util.Max(a, b) + 0.05) / (util.Min(a, b) + 0.05)
enddef

export def Contrast(a: string, b: string): float
  return Ratio(Luminance(a), Luminance(b))
enddef

# The nearest color of the 256 a terminal has.
def Cterm(hex: string): number
  var c = Rgb(hex)
  var lv = [0, 95, 135, 175, 215, 255]
  var idx: list<number> = []
  for v in c
    var best = 0
    for i in range(6)
      if abs(lv[i] - v) < abs(lv[best] - v)
        best = i
      endif
    endfor
    add(idx, best)
  endfor
  var cube = 16 + idx[0] * 36 + idx[1] * 6 + idx[2]
  var gray = float2nr(round(((c[0] + c[1] + c[2]) / 3.0 - 8) / 10.0))
  gray = max([0, min([23, gray])])
  var gv = 8 + gray * 10
  var dc = abs(lv[idx[0]] - c[0]) + abs(lv[idx[1]] - c[1]) + abs(lv[idx[2]] - c[2])
  var dg = abs(gv - c[0]) + abs(gv - c[1]) + abs(gv - c[2])
  return dg < dc ? 232 + gray : cube
enddef

# ---------------------------------------------------------------- our groups

const POOL = 512

var own: dict<bool> = {}
var pool: dict<string> = {}
var shades: dict<string> = {}
var shades_bg = ''
var generation = 0

# Define a highlight group of ours: {fg} on the background under it.
export def Hl(name: string, fg: string)
  hlset([{name: name, force: true, guifg: fg, ctermfg: string(Cterm(fg))}])
  own[name] = true
enddef

export def HlOn(name: string, fg: string, bg: string)
  hlset([{name: name, force: true, guifg: fg, guibg: bg, ctermfg: string(Cterm(fg)), ctermbg: string(Cterm(bg))}])
  own[name] = true
enddef

# A group that shows {fg}, made when needed.  The names are used again when
# there get to be too many: see Trim().
export def Group(fg: string): string
  if !has_key(pool, fg)
    var name = 'FuyumadoP' .. len(pool)
    Hl(name, fg)
    pool[fg] = name
  endif
  return pool[fg]
enddef

# Nearly the same color, one of not so many: colors that nobody can tell apart
# need no group of their own, and nothing is drawn when one becomes the other.
def Rough(hex: string): string
  var c = Rgb(hex)
  return printf('#%02x%02x%02x', min([255, (c[0] + 4) / 8 * 8]), min([255, (c[1] + 4) / 8 * 8]), min([255, (c[2] + 4) / 8 * 8]))
enddef

# The group for {fg} at brightness {q} (0 .. 1) over the background {bg}.
export def Shade(fg: string, q: float, bg: string): string
  if bg != shades_bg
    shades = {}
    shades_bg = bg
  endif
  var key = fg .. q
  if !has_key(shades, key)
    shades[key] = Group(Rough(Mix(bg, fg, q)))
  endif
  return shades[key]
enddef

# At the start of a frame: with too many groups, begin again from the first
# name.  True when it did: every layer must draw this frame.
export def Trim(): bool
  if len(pool) < POOL
    return false
  endif
  Forget()
  return true
enddef

export def Forget()
  pool = {}
  shades = {}
  generation += 1
enddef

# Changes when the names of the groups begin to mean other colors.
export def Generation(): number
  return generation
enddef

# True when somebody has cleared our groups: a :highlight clear has no event.
export def Lost(): bool
  var g = hlget('FuyumadoOverlay')
  return empty(g) || get(g[0], 'cleared', false)
enddef

export def ClearOwn()
  for name in keys(own)
    execute 'highlight clear ' .. name
  endfor
  own = {}
  pool = {}
  shades = {}
enddef

# ---------------------------------------------------------------- the night

const STEPS = 64
# Text must keep this contrast.  Colors are lifted to a little more, so that
# the backgrounds of the cursor line and the like have room below it.
const READABLE = 4.5
const LIFT = 5.5

var night = ''                     # where the background goes, '' for no night
var level = -1
var still = ''                     # the background of Normal without the drift

# The night is not one color: it goes from one of night_colors to the next
# (as shifts from the first of them, on night_bg), slowly and all the time,
# each way taking 15 to 25 seconds (night_shift_sec).  The colors are dark
# and a little less dark in turn, never far apart.  Each step makes the
# terminal draw the whole screen again, so they are not too many (one in
# two seconds), and while you type, are away or a message is on the command line it
# waits (its clock, too, so that it does not jump).
const DRIFT_EVERY = 2.0
var drift = [0, 0, 0]
var leg = 0                        # which way it is on: from color leg to leg + 1
var leg_at = 0.0
var leg_len = -1.0
var drift_at = -1.0e9
var drift_clock = 0.0
var drift_last = -1.0
# group -> {orig: what hlget() gave, plan: {guibg: [from, to], ...},
#           wrote: {guibg: the value it should have now, ...}}
var managed: dict<dict<any>> = {}
# groups that had the colors Vim has by default
var defaults: dict<bool> = {}

# Can this Vim show the night at all?
def TrueColor(): bool
  return has('gui_running') || (exists('+termguicolors') && &termguicolors)
enddef

# True when the night is on: the background is the dark one of night_bg.
export def NightOn(): bool
  return night != ''
enddef

# {fg} as it is, or darker until it can be told from a light {bg}.
export def Visible(fg: string, bg: string): string
  for i in range(11)
    var c = Mix(fg, '#2a3550', i / 10.0)
    if Contrast(c, bg) >= 2.5
      return c
    endif
  endfor
  return '#2a3550'
enddef

# The background of the window now, without the drift of the night: the
# points are mixed with this one, so that they need not change at each step.
export def Bg(): string
  var n = hlget('Normal', true)
  var hex = empty(n) ? '' : ToHex(get(n[0], 'guibg', ''))
  if still != '' && has_key(managed, 'Normal') && has_key(managed.Normal.wrote, 'guibg')
      && hex ==? managed.Normal.wrote.guibg
    return still
  endif
  return hex != '' ? hex : '#000000'
enddef

# How long way {k} takes: between the least and the most, the same for the
# same way (so that it does not depend on what else is random).
def LegLen(iv: list<float>, k: number): float
  var h = sin(k * 12.9898 + 4.1414) * 43758.5453
  return util.Max(0.5, iv[0] + (iv[1] - iv[0]) * (h - floor(h)))
enddef

# The shift of the night after {t} seconds, from night_bg.  {t} only grows.
def Drift(t: float): list<number>
  var iv: list<float> = config.Get('night_shift_sec')
  var colors: list<string> = config.Get('night_colors')
  if iv[1] <= 0.0 || len(colors) < 2
    return [0, 0, 0]
  endif
  if leg_len < 0.0
    leg_len = LegLen(iv, leg)
  endif
  while t >= leg_at + leg_len
    leg += 1
    leg_at += leg_len
    leg_len = LegLen(iv, leg)
  endwhile
  var base = Rgb(colors[0])
  var from = Rgb(colors[leg % len(colors)])
  var to = Rgb(colors[(leg + 1) % len(colors)])
  # the whole time on the way, a little slower at both ends
  var f = util.Clamp((t - leg_at) / leg_len)
  f = f * f * (3.0 - 2.0 * f)
  return mapnew([0, 1, 2], (_, i) => float2nr(round(from[i] + (to[i] - from[i]) * f)) - base[i])
enddef

def Shift(hex: string, d: list<number>): string
  var c = Rgb(hex)
  return printf('#%02x%02x%02x', max([0, min([255, c[0] + d[0]])]), max([0, min([255, c[1] + d[1]])]), max([0, min([255, c[2] + d[2]])]))
enddef

# Move {hex} toward light (on a dark night) until it can be read there.
def Lifted(hex: string): string
  if Contrast(hex, night) >= LIFT
    return hex
  endif
  var dark = Luminance(night) <= 0.18
  var to = dark ? '#e6eaf2' : '#101420'
  if Contrast(to, night) < LIFT
    to = dark ? '#ffffff' : '#000000'
  endif
  for i in range(1, 20)
    var c = Mix(hex, to, i / 20.0)
    if Contrast(c, night) >= LIFT
      return c
    endif
  endfor
  return to
enddef

# A background that has no text color of its own (the cursor line): as much
# of it as leaves lifted text readable.
def Tinted(hex: string): string
  var ln = Luminance(night) + 0.05
  var text = Luminance(night) <= 0.18 ? ln * LIFT - 0.05 : ln / LIFT - 0.05
  for i in range(20, 1, -1)
    var c = Mix(night, hex, i / 20.0)
    if Ratio(Luminance(c), text) >= READABLE
      return c
    endif
  endfor
  return night
enddef

# What to change in group {g}: {guibg: [from, to], guifg: [from, to]}.
# {base} is the background of Normal ('' for none), {flip} is true when the
# night turns a light background dark (or a dark one light).
def Plan(g: dict<any>, base: string, from: string, flip: bool): dict<list<string>>
  var plan: dict<list<string>> = {}
  var bg = get(g, 'guibg', '')
  var fg = get(g, 'guifg', '')
  var normal = g.name == 'Normal'
  var on_night = normal || bg == '' || (base != '' && ToHex(bg) ==? base)
  if normal || (bg != '' && on_night)
    plan.guibg = [from, night]
  elseif flip && fg == '' && ToHex(bg) != ''
    var tint = Tinted(ToHex(bg))
    if tint !=? ToHex(bg)
      plan.guibg = [ToHex(bg), tint]
    endif
  endif
  if fg != '' && base != '' && ToHex(fg) ==? base
    # hidden text stays hidden; a text color over its own background too
    # goes along, unless that would make it unreadable
    if !flip || on_night
      plan.guifg = [from, night]
    endif
  elseif flip && on_night && (fg != '' || normal)
    var hex = fg != '' ? ToHex(fg) : Luminance(from) > 0.18 ? '#000000' : '#ffffff'
    if hex != '' && Lifted(hex) != hex
      plan.guifg = [hex, Lifted(hex)]
    endif
  endif
  return plan
enddef

# Work out which groups the night changes, and how.  Nothing is changed yet.
export def PrepareNight()
  managed = {}
  defaults = {}
  level = -1
  night = config.Get('night_bg')
  var normal = hlget('Normal')
  if night == '' || !TrueColor() || empty(normal) || has_key(normal[0], 'linksto')
    night = ''
    return
  endif
  var base = ToHex(get(normal[0], 'guibg', ''))
  var from = base != '' ? base : &background == 'light' ? '#ffffff' : '#000000'
  var flip = (Luminance(from) > 0.18) != (Luminance(night) > 0.18)
  if flip && OnDefaults()
    defaults = ClearToDefaults({})
  endif
  for g in hlget()
    var is_normal = g.name == 'Normal'
    if has_key(g, 'linksto') || g.name =~ '^Fuyumado'
        || (get(g, 'cleared', false) && !is_normal)
        || (base == '' && !flip && !is_normal)
      continue
    endif
    var plan = Plan(g, base, from, flip)
    if !empty(plan)
      var wrote: dict<string> = {}
      for attr in keys(plan)
        wrote[attr] = get(g, attr, '')
      endfor
      managed[g.name] = {orig: deepcopy(g), plan: plan, wrote: wrote}
    endif
  endfor
enddef

# The group as it is now, with what is no longer ours taken out of {m}: an
# attribute somebody changed after us is theirs.
def Current(name: string, m: dict<any>): dict<any>
  var now = get(hlget(name), 0, {})
  for attr in keys(m.plan)
    if has_key(now, 'linksto') || get(now, attr, '') !=? m.wrote[attr]
      remove(m.plan, attr)
    endif
  endfor
  return now
enddef

# 0.0: the colors of the colorscheme.  1.0: night.  {now}: the clock, for
# the drift of the night (none without it); {hold}: the drift waits.
export def NightLevel(f: float, now: float = -1.0, hold: bool = false)
  var lv = float2nr(round(f * STEPS))
  if night == ''
    return
  endif
  if now >= 0.0
    if drift_last >= 0.0 && !hold
      drift_clock += util.Max(0.0, now - drift_last) * config.Get('tempo')
    endif
    drift_last = now
  endif
  var wander = drift
  if !hold && (lv != level || now - drift_at >= DRIFT_EVERY)
    wander = Drift(drift_clock)
  endif
  if lv == level && wander == drift
    return
  endif
  if wander != drift
    drift_at = now
  endif
  drift = wander
  var level_was = level
  level = lv
  var changes: list<dict<any>> = []
  for [name, m] in items(managed)
    Current(name, m)
    if empty(m.plan)
      continue
    endif
    var d: dict<any> = {name: name, force: true}
    for [attr, way] in items(m.plan)
      # backgrounds, and what is hidden on them, go along with the drift
      var to = attr == 'guibg' || way[1] ==? night ? Shift(way[1], wander) : way[1]
      var value = lv == 0 ? get(m.orig, attr, '') : Mix(way[0], to, (lv + 0.0) / STEPS)
      if name == 'Normal' && attr == 'guibg'
        still = lv == 0 ? '' : Mix(way[0], way[1], (lv + 0.0) / STEPS)
      endif
      m.wrote[attr] = value
      d[attr] = value == '' ? 'NONE' : value
    endfor
    add(changes, d)
  endfor
  if lv > 0 && level_was > 0 && &t_cl != ''
    # a step of the night or its drift: Vim would clear the screen first,
    # and for a moment it would be empty.  Without the code for that, it draws over
    # what is there.
    var cl = &t_cl
    &t_cl = ''
    try
      hlset(changes)
      redraw
    finally
      &t_cl = cl
    endtry
  else
    hlset(changes)
  endif
enddef

# Put back what is still as we left it.
export def EndNight()
  for [name, m] in items(managed)
    try
      RestoreGroup(name, m)
    catch
      util.Warn('cannot restore ' .. name .. ': ' .. v:exception)
    endtry
  endfor
  still = ''
  drift = [0, 0, 0]
  leg = 0
  leg_at = 0.0
  leg_len = -1.0
  drift_clock = 0.0
  drift_last = -1.0
  drift_at = -1.0e9
  if !empty(defaults) && OnDefaults()
    ClearToDefaults(filter(defaults, (name, _) => has_key(managed, name) && !empty(managed[name].plan)))
  endif
  defaults = {}
  managed = {}
  night = ''
  level = -1
enddef

# Only what we wrote: setting the terminal colors of Normal, too, would make
# Vim guess 'background' again.
def RestoreGroup(name: string, m: dict<any>)
  Current(name, m)
  if !empty(m.plan)
    var d: dict<any> = {name: name, force: true}
    for attr in keys(m.plan)
      d[attr] = get(m.orig, attr, 'NONE')
    endfor
    hlset([d])
  endif
enddef

# No colorscheme: Vim's own colors, which follow 'background'.
def OnDefaults(): bool
  var normal = get(hlget('Normal'), 0, {})
  return !exists('g:colors_name') && !has_key(normal, 'ctermbg') && !has_key(normal, 'ctermfg')
enddef

# Vim's own colors do not follow 'background' any more once a group was set,
# even to the same colors.  So begin from :highlight clear, and put back what
# was not like that, but the groups in {leave}.  Returns those that were.
def ClearToDefaults(leave: dict<bool>): dict<bool>
  var was = hlget()
  highlight clear
  var now: dict<dict<any>> = {}
  for g in hlget()
    now[g.name] = g
  endfor
  var same: dict<bool> = {}
  for g in was
    if get(now, g.name, {}) == g
      same[g.name] = true
    elseif !has_key(leave, g.name) || get(now[g.name], 'cleared', false)
      execute 'highlight clear ' .. g.name
      if !get(g, 'cleared', false)
        hlset([extend(copy(g), {force: true})])
      endif
    endif
  endfor
  return same
enddef
