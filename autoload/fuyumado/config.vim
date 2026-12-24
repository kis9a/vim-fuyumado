vim9script noclear
# The options, g:fuyumado_{name}: their defaults, and what they may be.  A
# value that does not fit is replaced by the default (or the nearest limit),
# with one warning.

# Sourced again, it would forget what is on the screen.
if exists('*fuyumado#config#Get')
  finish
endif

import autoload 'fuyumado/util.vim'
import autoload 'fuyumado/color.vim'

const SPEC: dict<dict<any>> = {
  layers: {kind: 'names', default: ['stars', 'snow', 'room']},
  tempo: {kind: 'float', default: 1.0, min: 0.01, max: 1000.0},
  interval_ms: {kind: 'int', default: 120, min: 20, max: 5000},
  rest_ms: {kind: 'int', default: 240, min: 0, max: 5000},
  frame_budget_ms: {kind: 'float', default: 12.0, min: 0.0, max: 100000.0},
  night_bg: {kind: 'color', default: '#0b1026'},
  night_colors: {kind: 'colors', least: 2, none: true, default: ['#0b1026', '#0f0f33', '#170e2d', '#071520', '#1b0d29', '#0a122b']},
  night_shift_sec: {kind: 'range', default: [15.0, 25.0], min: 0.0, max: 1.0e6},
  intro: {kind: 'bool', default: true},
  outro: {kind: 'bool', default: true},
  intro_scale: {kind: 'float', default: 1.0, min: 0.0, max: 10.0},
  idle_sec: {kind: 'float', default: 30.0, min: 0.0, max: 1.0e9},
  away_sec: {kind: 'float', default: 300.0, min: 0.0, max: 1.0e9},
  back_sec: {kind: 'float', default: 3.0, min: 0.0, max: 1.0e9},
  pause_unfocused: {kind: 'bool', default: true},
  cursor: {kind: 'one', default: 'auto', of: ['auto', 'sync', 'still', 'hide', 'mark']},
  meteor: {kind: 'bool', default: true},
  twinkle: {kind: 'bool', default: true},
  meteor_interval: {kind: 'range', default: [10.0, 30.0], min: 0.1, max: 1.0e9},
  snow_density: {kind: 'float', default: 1.0, min: 0.0, max: 100.0},
  snow_speed: {kind: 'float', default: 1.0, min: 0.0, max: 100.0},
  snow_wind: {kind: 'bool', default: true},
  snow_crystals: {kind: 'bool', default: true},
  snow_colors: {kind: 'colors', default: ['#66749a', '#94a3c0', '#a9b5cc']},
  snow_drift_colors: {kind: 'colors', default: ['#dde5f2', '#6f7ca0', '#3f4c72', '#2c3758']},
  room_items: {kind: 'names', default: ['tree', 'fire', 'light', 'stars']},
  room_hold_sec: {kind: 'float', default: 0.0, min: 0.0, max: 1.0e9},
  room_log_sec: {kind: 'float', default: 120.0, min: 0.0, max: 1.0e9},
}

var warned: dict<bool> = {}

# Called at :Fuyumado, so that a wrong option is reported again.
export def Restart()
  warned = {}
enddef

def Complain(name: string, used: any)
  if !has_key(warned, name)
    warned[name] = true
    util.Warn(printf('g:fuyumado_%s is not usable, using %s', name, string(used)))
  endif
enddef

# The value of option {name}.  Layers of other plugins may have options that
# are not in the table: those come back as they are, or {default}.
export def Get(name: string, default: any = 0): any
  if !has_key(SPEC, name)
    return get(g:, 'fuyumado_' .. name, default)
  endif
  var spec = SPEC[name]
  var key = 'fuyumado_' .. name
  if !has_key(g:, key)
    return spec.kind == 'names' ? copy(spec.default) : spec.default
  endif
  var [ok, v] = Read(spec, g:[key])
  if !ok
    Complain(name, v)
  endif
  return v
enddef

# [whether the value was fine, the value to use]
def Read(spec: dict<any>, v: any): list<any>
  var t = type(v)
  var kind = spec.kind
  if kind == 'float' || kind == 'int'
    return ReadNumber(spec, v)
  elseif kind == 'bool'
    return t == v:t_bool || t == v:t_number ? [true, !!v] : [false, spec.default]
  elseif kind == 'names'
    if t == v:t_list && empty(filter(copy(v), (_, s) => type(s) != v:t_string))
      return [true, copy(v)]
    endif
    return [false, copy(spec.default)]
  elseif kind == 'one'
    return util.IsOneOf(v, spec.of) ? [true, v] : [false, spec.default]
  elseif kind == 'color'
    var hex = t != v:t_string ? '' : v == '' ? '' : color.ToHex(v)
    return t == v:t_string && (v == '' || hex != '') ? [true, hex] : [false, spec.default]
  elseif kind == 'colors'
    # (0 or [] for none, where that is allowed)
    if get(spec, 'none', false) && ((t == v:t_number && v == 0) || (t == v:t_list && empty(v)))
      return [true, []]
    endif
    if t == v:t_list && len(v) >= get(spec, 'least', len(spec.default))
      var hexes = mapnew(v, (_, s) => type(s) == v:t_string ? color.ToHex(s) : '')
      if index(hexes, '') < 0
        return [true, hexes]
      endif
    endif
    return [false, spec.default]
  elseif kind == 'range'
    # one number: always the same
    if (t == v:t_number || t == v:t_float) && util.IsNum(v, 0.0, spec.max)
      var one = util.Max(spec.min, 0.0 + v)
      return [true, [one, one]]
    endif
    if t == v:t_list && len(v) == 2 && util.IsNum(v[0], 0.0, spec.max) && util.IsNum(v[1], 0.0, spec.max)
      var lo = util.Max(spec.min, 0.0 + v[0])
      return [true, [lo, util.Max(lo, 0.0 + v[1])]]
    endif
  endif
  return [false, spec.default]
enddef

def ReadNumber(spec: dict<any>, v: any): list<any>
  var t = type(v)
  if t == v:t_bool
    return ReadNumber(spec, v ? 1 : 0)
  elseif t != v:t_number && t != v:t_float || t == v:t_float && isnan(v)
    return [false, spec.default]
  endif
  var ok = v >= spec.min && v <= spec.max
  var x: any = v < spec.min ? spec.min : v > spec.max ? spec.max : v
  if spec.kind == 'float'
    return [ok, 0.0 + x]
  endif
  return [ok, type(x) == v:t_float ? float2nr(x) : x]
enddef

# For tests.
export def Names(): list<string>
  return sort(keys(SPEC))
enddef
