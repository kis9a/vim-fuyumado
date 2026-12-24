vim9script noclear
# fuyumado core: start and stop, one timer, the work state, events and layers.

# Sourced again, it would forget what is on the screen.
if exists('*fuyumado#Start')
  finish
endif

import autoload 'fuyumado/util.vim'
import autoload 'fuyumado/config.vim'
import autoload 'fuyumado/color.vim'
import autoload 'fuyumado/screen.vim'
import autoload 'fuyumado/overlay.vim'
import autoload 'fuyumado/cursor.vim'

# The opening and the closing: each part fades in (or out) over [from, to]
# seconds.
const INTRO = {night: [0.0, 16.0]}
const OUTRO = {swarm: [0.0, 3.0], snow: [0.6, 2.8], night: [2.4, 4.2]}
const OUTRO_LEN = 4.3

# How many cells of the screen may change in one frame: what Vim sends for them
# should fit into one write (about 2 KB).  In a window of more than BIG cells a
# little more.
const CAP = {typing: 20, back: 20, idle: 40, away: 40, closing: 90}
# ms from a hide (another buffer, window or tab page) to the frame that shows
# all again
const SOON_MS = 15
# while nothing can be drawn, ms between the looks
const UNDRAWABLE_MS = 1000
const BIG = 4200
# The layers move by a frame of this many seconds (the interval_ms they are
# made for), and at most by MAX_STEP of them at once.
const STEP_SEC = 0.12
const MAX_STEP = 4.0

# a layer that fails this many frames in a row is dropped
const MAX_FAILS = 5

var registry: dict<dict<any>> = {
  stars: {module: 'fuyumado#stars', depth: 10},
  snow: {module: 'fuyumado#snow', depth: 20},
  room: {module: 'fuyumado#room', depth: 60},
}

var running = false
# One timer, and it fires once: each frame sets it for the next one, as far
# ahead as the picture needs (see Schedule()).  Events bring it forward.
var timer = -1
var timer_ms = 0                        # the interval the frames come at now
var timer_kind = 'frame'                # or 'between': see Between()
var fast = false                        # something fast is on the screen
var hurried: list<string> = []          # the layers that asked for one
var moved_at: dict<float> = {}          # layer -> the clock when it moved last
var drawable = true                     # the last frame could draw
var said = false                        # a message is on the command line
var last_heard: list<string> = []       # the messages, to see a new one
var active: list<string> = []
var last_ctx: dict<any> = {}
var cells: dict<list<list<any>>> = {}   # layer -> what it drew last
var fails: dict<number> = {}            # layer -> frames failed in a row
var core_fails = 0
var errors = 0
var last_error = ''
var stats: dict<any> = {}
var frame = 0
var rr = 0                              # the layer that goes first
var last_tick = -1.0

# the work state
var state = 'typing'
var last_activity = 0.0
var back_until = 0.0
var view: list<number> = []             # [window, buffer, top line, changedtick]

# the closing
var stopping = false
var outro_t = 0.0      # seconds into it; runs back when restarted
var outro_dir = 0
var stop_at = 0.0      # when :FuyumadoStop was given

# While the terminal is behind others (FocusLost) nothing moves: the timer is
# paused, and the clock of the picture stands still, so that it goes on from
# where it was.  The work state goes by the real clock.
var paused = false
var paused_at = 0.0
var paused_sec = 0.0   # the time the picture stood still, in all

# ---------------------------------------------------------------- for layers

export def Opt(name: string, default: any = 0): any
  return config.Get(name, default)
enddef

export def IsActive(name: string): bool
  return running && index(active, name) >= 0
enddef

export def Open(ctx: dict<any>, r: number, c: number): bool
  return screen.Open(ctx, r, c)
enddef

export def Mix(a: string, b: string, t: float): string
  return color.Mix(a, b, t)
enddef

export def Bg(): string
  return color.Bg()
enddef

export def Hl(name: string, fg: string)
  color.Hl(name, fg)
enddef

export def Group(fg: string): string
  return color.Group(fg)
enddef

def Part(span: list<float>, t: float): float
  return util.Clamp((t - span[0]) / util.Max(0.001, span[1] - span[0]))
enddef

# [opening, closing] progress of part {name}, each 0 .. 1 and linear.
export def Progress(ctx: dict<any>, name: string): list<float>
  var scale = config.Get('intro_scale')
  var pin = 1.0
  if scale > 0.0 && config.Get('intro')
    if has_key(INTRO, name)
      pin = Part(INTRO[name], get(ctx, 't', 1000.0) / scale)
    endif
  endif
  var pout = 0.0
  if has_key(OUTRO, name) && outro_t > 0.0
    pout = Part(OUTRO[name], outro_t / util.Max(0.001, scale))
  endif
  return [pin, pout]
enddef

# How far part {name} has come in (0 .. 1), smooth at both ends.
export def Fade(ctx: dict<any>, name: string): float
  var p = Progress(ctx, name)
  return util.Smooth(p[0]) * (1.0 - util.Smooth(p[1]))
enddef

# ---------------------------------------------------------------- layers

# Add or replace a layer.  {module} is an autoload prefix: see
# |fuyumado-layer-api|.
export def Register(name: string, module: string, depth: number)
  registry[name] = {module: module, depth: depth}
enddef

export def Layers(): list<string>
  return sort(keys(registry), (a, b) => registry[a].depth - registry[b].depth)
enddef

def Call(name: string, fn: string, args: list<any>): any
  return call(registry[name].module .. '#' .. fn, [name] + args)
enddef

# The functions a layer may leave out.
def CallIf(name: string, fn: string, args: list<any>, default: any = 0): any
  return exists('*' .. registry[name].module .. '#' .. fn) ? Call(name, fn, args) : default
enddef

def Fail(where: string)
  errors += 1
  last_error = where .. ': ' .. v:exception .. ' ' .. v:throwpoint
  if errors == 1
    util.Warn(last_error)
  endif
enddef

# One layer failed: the others go on.  A layer that keeps failing is dropped.
def LayerFailed(name: string)
  Fail(name)
  fails[name] = get(fails, name, 0) + 1
  cells[name] = []
  if fails[name] >= MAX_FAILS
    Drop(name)
    util.Warn('layer ' .. name .. ' keeps failing and is turned off')
  endif
enddef

def Drop(name: string)
  filter(active, (_, n) => n != name)
  if has_key(cells, name)
    remove(cells, name)
  endif
  try
    CallIf(name, 'Clear', [])
  catch
  endtry
enddef

def Dispatch(event: string, info: dict<any>)
  info.event = event
  info.state = state
  info.ctx = last_ctx
  for name in copy(active)
    try
      CallIf(name, 'Event', [event, info])
    catch
      Fail(name)
    endtry
  endfor
enddef

# The layers of g:fuyumado_layers, from the back to the front.
def ChooseLayers(): list<string>
  var out: list<string> = []
  for name in config.Get('layers')
    if !has_key(registry, name)
      util.Warn('unknown layer ' .. name)
    elseif index(out, name) < 0
      add(out, name)
    endif
  endfor
  return sort(out, (a, b) => registry[a].depth - registry[b].depth)
enddef

# Each :Fuyumado begins from nothing: nothing is saved.
def InitLayers()
  for name in copy(active)
    try
      Call(name, 'Init', [last_ctx])
    catch
      Fail(name)
      Drop(name)
    endtry
  endfor
enddef

# ---------------------------------------------------------------- work state

def SetState(new: string)
  if new == state
    return
  endif
  var prev = state
  state = new
  # the hands are back: frames as often as ever, at once
  if (new == 'typing' || new == 'back') && timer_ms != config.Get('interval_ms')
    timer_ms = config.Get('interval_ms')
    Sooner(timer_ms)
  endif
  Dispatch('StateChanged', {prev: prev})
enddef

export def Activity()
  if !running
    return
  endif
  # (a key, though the terminal did not say it is in front again)
  Unpause()
  var now = util.Now()
  last_activity = now
  said = false
  if state == 'idle' || state == 'away'
    back_until = now + config.Get('back_sec')
    SetState('back')
  endif
enddef

# The cursor has moved in Normal mode.  Where the text has scrolled and is the
# same, you are reading: that is no activity, the picture stays as it is.
export def Moved()
  Unpause()
  var was = view
  view = [win_getid(), bufnr(), line('w0'), b:changedtick]
  if len(was) == 4 && was[0 : 1] == view[0 : 1] && was[3] == view[3] && was[2] != view[2]
    return
  endif
  Activity()
enddef

def UpdateState(now: float)
  var since = now - last_activity
  # back lasts a few seconds, unless the hands rest again
  if state == 'back' && now < back_until && since < config.Get('idle_sec')
    return
  endif
  SetState(since >= config.Get('away_sec') ? 'away'
    : since >= config.Get('idle_sec') ? 'idle' : 'typing')
enddef

# ---------------------------------------------------------------- a frame

# The clock of the picture: it stands still while paused.
def Clock(): float
  return (paused ? paused_at : util.Now()) - paused_sec
enddef

def Context(): dict<any>
  var ctx = screen.Look()
  var now = Clock()
  # still: seconds since the last key or move
  extend(ctx, {state: state, now: now, t: now, frame: frame, stopping: stopping,
    still: util.Max(0.0, util.Now() - last_activity),
    step: 1.0})
  return ctx
enddef

export def Tick()
  if !running || paused
    return
  endif
  util.BeginMessages()
  var start = reltime()
  var now = Clock()
  var dt = last_tick < 0.0 ? 0.0 : util.Max(0.0, now - last_tick)
  last_tick = now
  if stopping && StepClosing(dt)
    Teardown()
    return
  endif
  hurried = []
  fast = false
  try
    Frame(start, util.Now())
    core_fails = 0
  catch
    CoreFailed()
    if !running
      return
    endif
  endtry
  var ms = util.Elapsed(start)
  stats.frames += 1
  stats.total += ms
  stats.max = util.Max(stats.max, ms)
  frame += 1
  Schedule(start)
enddef

# When the next frame comes.  While the picture is held, the hands rest and
# nothing fast is on the screen, only every rest_ms; while nothing can be drawn
# (a terminal window, a window too small) once a second, and the events that
# change that (another window, buffer or size: see Hide()) bring it at once.
# Anything else brings interval_ms back.  A layer with something fast on the
# screen gets a frame of its own in between (see Hurry()).  The time from
# {start} (of this frame) is taken off: the frames come at the interval, not at
# the interval and what a frame takes.
def Schedule(start: list<any>)
  if !running || paused
    return
  endif
  var base: number = config.Get('interval_ms')
  var rest: number = config.Get('rest_ms')
  var want = base
  if rest > base && !stopping && !fast && (state == 'idle' || state == 'away')
      && IsActive('room') && registry.room.module == 'fuyumado#room' && fuyumado#room#Holding()
    want = rest
  elseif !drawable && !stopping
    want = max([base, rest, UNDRAWABLE_MS])
  endif
  timer_ms = want
  var took = float2nr(util.Elapsed(start))
  if !empty(hurried)
    Arm(max([1, base / 2 - took]), 'between')
  else
    Arm(max([1, want - took]))
  endif
enddef

def Arm(ms: number, kind: string = 'frame')
  if timer != -1
    timer_stop(timer)
  endif
  timer_kind = kind
  timer = timer_start(ms, (_) => Fire())
enddef

# The next frame in {ms}, unless it comes sooner anyway.
def Sooner(ms: number)
  if !running || paused || timer == -1
    return
  endif
  var t = timer_info(timer)
  if empty(t) || t[0].remaining > ms
    Arm(ms)
  endif
enddef

def Fire()
  timer = -1
  try
    if timer_kind == 'between'
      var start = reltime()
      Between()
      # the frame after it, as if there had been none
      if running && !paused && timer == -1
        var base: number = config.Get('interval_ms')
        Arm(max([1, base - base / 2 - float2nr(util.Elapsed(start))]))
      endif
    else
      Tick()
    endif
  finally
    # (whatever went wrong, the frames go on, and fail at most MAX_FAILS
    # times: without a timer they would stop without a word)
    if running && !paused && timer == -1
      Arm(config.Get('interval_ms'))
    endif
  endtry
enddef

# A layer that has something fast on the screen asks, in its Update(), for a
# frame of its own between this one and the next (only while the cursor is not
# seen to blink by it), and keeps the frames at interval_ms (see Schedule()).
export def Hurry(name: string)
  fast = true
  # (Between() does nothing while you type)
  if !stopping && cursor.Quiet() && (state == 'idle' || state == 'away')
    add(hurried, name)
  endif
enddef

# Only the layers that asked are new, the others stay as they are.
def Between()
  if !running || stopping || paused || (state != 'idle' && state != 'away')
    return
  endif
  util.BeginMessages()
  var names = filter(copy(hurried), (_, v) => IsActive(v))
  hurried = []
  try
    var ctx = Context()
    if !ctx.usable || ctx.geom != get(last_ctx, 'geom', '')
      return
    endif
    # (this frame and the next one share the time of one: see UpdateLayer())
    for name in names
      UpdateLayer(name, ctx)
    endfor
    hurried = []
    Compose(ctx)
    cursor.Frame(ctx)
  catch
    CoreFailed()
  endtry
enddef

# True when the closing has come to its end.
def StepClosing(dt: float): bool
  outro_t += dt * outro_dir
  if outro_dir > 0
    return outro_t >= OUTRO_LEN * config.Get('intro_scale')
  elseif outro_t <= 0.0
    outro_t = 0.0
    outro_dir = 0
    stopping = false
  endif
  return false
enddef

# A message (":w" telling it is written, an error, a warning) has come since
# the last key: it stays on the command line till you do something.
def Said(): bool
  var heard = [v:statusmsg, v:errmsg, v:warningmsg]
  if heard != last_heard
    last_heard = heard
    said = true
  endif
  return said
enddef

def Frame(start: list<any>, now: float)
  UpdateState(now)
  if color.Lost()
    OnColorScheme()
  endif
  var ctx = Context()
  # The night waits while you type, while you are away, while nothing can be
  # drawn (a terminal window, a window too small) and while a message is on
  # the command line: each of its steps draws the whole screen again, and
  # that would wipe the message.
  color.NightLevel(Fade(ctx, 'night'), ctx.now, ctx.state != 'idle' || !ctx.usable || Said())
  drawable = ctx.usable
  if !ctx.usable
    if !ctx.locked
      overlay.HideAll()
    endif
    cursor.Frame(ctx)
    return
  endif
  last_ctx = ctx
  var budget = color.Trim() ? 1.0e9 : config.Get('frame_budget_ms')
  # The budget is for the layers: a step of the night (which sets all the
  # colors again) must not keep the snow from moving.
  var layers_start = reltime()
  var order = copy(active)
  var n = len(order)
  for k in range(n)
    if k > 0 && util.Elapsed(layers_start) > budget
      # over the budget: the rest keep what they drew last
      for j in range(k, n - 1)
        stats.layers[order[(rr + j) % n]].skipped += 1
      endfor
      stats.thinned += 1
      break
    endif
    UpdateLayer(order[(rr + k) % n], ctx)
  endfor
  rr = n > 0 ? (rr + 1) % n : 0
  # No :redraw here: Vim redraws the popups after the callback, and an
  # explicit :redraw would wipe the message line.
  Compose(ctx)
  cursor.Frame(ctx)
enddef

# ctx.step: how many frames of STEP_SEC the layer moves on, by the time since
# it moved last.  The picture moves as fast whatever the frames are: slower
# frames (a slow machine, a longer interval_ms, the rest of rest_ms), a frame in
# between or one that was skipped.
def UpdateLayer(name: string, ctx: dict<any>)
  var start = reltime()
  var was = get(moved_at, name, -1.0)
  moved_at[name] = ctx.now
  var lctx = was < 0.0 ? ctx
    : extend(copy(ctx), {step: util.Max(0.0, util.Min(MAX_STEP, (ctx.now - was) / STEP_SEC))})
  try
    Call(name, 'Update', [lctx])
    cells[name] = Checked(name, Call(name, 'Cells', [lctx]))
    fails[name] = 0
  catch
    LayerFailed(name)
  endtry
  var ms = util.Elapsed(start)
  var s = stats.layers[name]
  s.n += 1
  s.total += ms
  s.max = util.Max(s.max, ms)
enddef

# The cells of a layer, each with its depth.
def Checked(name: string, raw: list<list<any>>): list<list<any>>
  var depth: number = registry[name].depth
  # (ours are fine, and many)
  if registry[name].module =~ '^fuyumado#'
    return raw
  endif
  var out: list<list<any>> = []
  for cell in raw
    if type(cell[0]) != v:t_number || type(cell[1]) != v:t_number
        || type(cell[2]) != v:t_string || type(cell[3]) != v:t_string
      throw 'not a cell: ' .. string(cell)
    endif
    add(out, len(cell) > 4 ? cell : cell + [depth])
  endfor
  return out
enddef

def Compose(ctx: dict<any>)
  var all: list<list<any>> = []
  for name in active
    all += get(cells, name, [])
  endfor
  var cap: number = CAP[stopping ? 'closing' : state]
  overlay.Draw(ctx, all, cap + max([0, min([cap / 2, cap * (ctx.rows * ctx.cols - BIG) / 12000])]))
enddef

# Something other than a layer failed.  Nothing old may stay on the screen;
# if it goes on, stop.
def CoreFailed()
  Fail('frame')
  core_fails += 1
  try
    cursor.Awake()
    overlay.HideAll()
  catch
  endtry
  if core_fails >= MAX_FAILS
    util.Warn('stopped: ' .. last_error)
    Teardown()
  endif
enddef

# The text or the window has changed: what was drawn must not stay on top of
# text until the next frame.
export def Refresh()
  if !running || empty(last_ctx) || win_gettype() == 'autocmd'
    return
  endif
  try
    var ctx = Context()
    if ctx.locked
      return
    elseif !ctx.usable
      overlay.HideAll()
      return
    endif
    var moved = ctx.winid != last_ctx.winid || ctx.winrow != last_ctx.winrow
      || ctx.wincol != last_ctx.wincol || ctx.textoff != last_ctx.textoff
    if moved || (ctx.geom != last_ctx.geom && !overlay.Fits(ctx))
      last_ctx = ctx
      overlay.Clip(ctx)
    endif
  catch
    CoreFailed()
  endtry
enddef

# Another window, buffer or tab page is on its way in, or an option changes
# (as it does for the command-line window): the cursor may not be where it will
# be, and to look would fix the column it wants to be in.  So only take the
# points away, till the next frame.
export def Hide()
  if running && win_gettype() != 'autocmd' && win_gettype() != 'popup'
    try
      overlay.HideAll()
      Soon()
    catch
      CoreFailed()
    endtry
  endif
enddef

# While nothing could be drawn: something has changed that may let it, look
# again at once.
export def Wake()
  if running && !drawable
    Soon()
  endif
enddef

# After a hide the next frame comes soon, as soon as Vim waits for a key
# again (the cursor is where it will be then), not a whole interval later.
def Soon()
  if !stopping
    Sooner(SOON_MS)
  endif
enddef

# ---------------------------------------------------------------- events

export def OnColorScheme()
  if !running
    return
  endif
  try
    # what the new colorscheme has set is not ours: only the rest goes back
    color.EndNight()
    color.PrepareNight()
    color.NightLevel(Fade({t: Clock()}, 'night'), Clock())
    color.Forget()
    DefineColors()
    overlay.Forget()
  catch
    CoreFailed()
  endtry
enddef

def DefineColors()
  color.Hl('FuyumadoOverlay', '#e8eef7')
  for name in copy(active)
    try
      CallIf(name, 'Event', ['Colors', {event: 'Colors', state: state, ctx: last_ctx}])
    catch
      Fail(name)
    endtry
  endfor
enddef

# The options that decide what is where in a window.
const LAYOUT = ['wrap', 'list', 'listchars', 'number', 'relativenumber', 'numberwidth',
  'tabstop', 'vartabstop', 'showbreak', 'breakindent', 'breakindentopt', 'linebreak',
  'conceallevel', 'concealcursor', 'rightleft', 'display', 'ambiwidth', 'diff', 'foldenable',
  'foldlevel', 'foldmethod', 'foldcolumn', 'signcolumn', 'showtabline', 'laststatus', 'smoothscroll']

export def OnOption()
  # in a modeline nothing is allowed; the next frame will do
  if v:option_command == 'modeline'
    return
  endif
  var name = expand('<amatch>')
  if name == 'termguicolors' || name == 'background'
    util.BeginMessages()
    OnColorScheme()
  elseif index(LAYOUT, name) >= 0
    Hide()
  endif
enddef

def AddAutocmds()
  RemoveAutocmds()
  augroup fuyumado
    autocmd VimLeavePre * call fuyumado#Stop(1)
    autocmd CursorMovedI,CmdlineChanged,CmdlineEnter,InsertEnter * call fuyumado#Activity()
    autocmd CursorMoved * call fuyumado#Moved()
    autocmd CursorMoved,CmdlineEnter,ModeChanged,WinEnter,BufEnter,TabEnter,TextChanged,VimResized,WinScrolled,VimSuspend,VimResume * call fuyumado#cursor#Awake()
    autocmd FocusLost * call fuyumado#Focus(0)
    autocmd FocusGained * call fuyumado#Focus(1)
    autocmd TextChanged,TextChangedI,TextChangedP * call fuyumado#Activity() | call fuyumado#Refresh()
    autocmd WinScrolled,VimResized * call fuyumado#Refresh()
    autocmd VimResized,WinScrolled * call fuyumado#Wake()
    autocmd WinEnter,BufWinEnter,BufEnter,TabEnter * call fuyumado#Hide()
    autocmd ColorScheme * call fuyumado#OnColorScheme()
    autocmd OptionSet * call fuyumado#OnOption()
  augroup END
enddef

def RemoveAutocmds()
  if exists('#fuyumado')
    autocmd! fuyumado
    augroup! fuyumado
  endif
enddef

# ---------------------------------------------------------------- focus

# The terminal tells when it goes behind others and comes to the front again;
# one that does not tell never pauses.
export def Focus(has: bool)
  if has
    Unpause()
  elseif running && !stopping && !paused && config.Get('pause_unfocused')
    paused = true
    paused_at = util.Now()
    if timer != -1
      timer_pause(timer, 1)
    endif
    hurried = []
  endif
  cursor.Focus(has)
enddef

def Unpause()
  if !paused
    return
  endif
  paused = false
  paused_sec += util.Max(0.0, util.Now() - paused_at)
  if running && timer != -1
    timer_pause(timer, 0)
  endif
enddef

# ---------------------------------------------------------------- start / stop

def TimerAlive(): bool
  var t = timer == -1 ? [] : timer_info(timer)
  return !empty(t) && !t[0].paused
enddef

def StartTimer()
  timer_ms = config.Get('interval_ms')
  Arm(timer_ms)
enddef

export def Start()
  util.BeginMessages()
  if running
    Unpause()
    if !TimerAlive()
      StartTimer()
    endif
    if stopping
      # the closing runs back, the picture comes in again
      outro_dir = -1
    else
      util.Say('already running')
    endif
    return
  endif
  if &encoding != 'utf-8'
    util.Warn("'encoding' must be utf-8")
    return
  endif
  try
    Reset()
    running = true
    active = ChooseLayers()
    for name in active
      stats.layers[name] = {n: 0, total: 0.0, max: 0.0, skipped: 0}
    endfor
    color.PrepareNight()
    last_ctx = Context()
    if !last_ctx.usable
      # a window too small to draw in: the layers begin with a common size
      extend(last_ctx, {rows: 24, cols: 80, spans: repeat([[0, 0]], 24), geom: '',
        winrow: 0, wincol: 0, crow: -9, ccol: 0, excl: [], bufnr: bufnr()})
    endif
    InitLayers()
    DefineColors()
    color.NightLevel(Fade(last_ctx, 'night'), Clock())
    AddAutocmds()
    view = [win_getid(), bufnr(), line('w0'), b:changedtick]
    cursor.Begin()
    StartTimer()
  catch
    util.Warn('cannot start: ' .. v:exception .. ' ' .. v:throwpoint)
    Teardown()
  endtry
enddef

def Reset()
  util.Restart()
  said = false
  last_heard = [v:statusmsg, v:errmsg, v:warningmsg]
  config.Restart()
  screen.Restart()
  stats = {frames: 0, total: 0.0, max: 0.0, thinned: 0, layers: {}}
  cells = {}
  moved_at = {}
  fails = {}
  core_fails = 0
  errors = 0
  last_error = ''
  frame = 0
  rr = 0
  last_tick = -1.0
  state = 'typing'
  last_activity = 0.0
  view = []
  stopping = false
  outro_t = 0.0
  outro_dir = 0
  paused = false
  paused_at = 0.0
  paused_sec = 0.0
enddef

# Stop with a short closing, then put everything back.  Stop(1), or
# :FuyumadoStop!, at once.
export def Stop(now: bool = false)
  util.BeginMessages()
  var len = OUTRO_LEN * config.Get('intro_scale')
  # nothing would end the closing without the timer
  if now || !running || len <= 0.0 || !config.Get('outro') || !TimerAlive()
      || (stopping && outro_dir > 0 && util.Now() - stop_at > 2.0 * len + 5.0)
    Teardown()
    return
  endif
  if !stopping
    stopping = true
    outro_t = util.Max(outro_t, 0.001)
  endif
  if outro_dir <= 0
    stop_at = util.Now()
  endif
  outro_dir = 1
enddef

# Whatever happens on the way, every step is tried.
def Teardown()
  running = false
  stopping = false
  paused = false
  outro_t = 0.0
  outro_dir = 0
  Try('timer', () => {
    if timer != -1
      timer_stop(timer)
      timer = -1
    endif
    timer_ms = 0
  })
  Try('cursor', cursor.End)
  Try('autocmds', RemoveAutocmds)
  Try('popups', overlay.Close)
  if !overlay.Closed() || !cursor.Closed()
    # Vim does not let us now: try again
    timer_start(1000, (_) => {
      if !running
        Teardown()
      endif
    })
  endif
  for name in copy(active)
    Try(name, () => CallIf(name, 'Clear', []))
  endfor
  Try('colors', color.EndNight)
  Try('groups', color.ClearOwn)
  cells = {}
  last_ctx = {}
enddef

def Try(what: string, F: func)
  try
    F()
  catch
    util.Warn(what .. ': ' .. v:exception)
  endtry
enddef

export def Stats()
  if empty(stats) || stats.frames == 0
    util.Say('no frames yet')
    return
  endif
  echo printf('fuyumado: %s, %d frames, avg %.2f ms, max %.2f ms, budget %.1f ms, thinned %d, errors %d',
    running ? state : 'stopped', stats.frames, stats.total / stats.frames,
    stats.max, config.Get('frame_budget_ms'), stats.thinned, errors)
  for [name, s] in items(stats.layers)
    echo printf('  %-6s avg %.2f ms, max %.2f ms, skipped %d', name,
      s.n > 0 ? s.total / s.n : 0.0, s.max, s.skipped)
  endfor
  for msg in util.Log()
    echo '  ' .. msg
  endfor
enddef

# For tests.
export def Info(): dict<any>
  return extend(overlay.Info(), {running: running, state: state, active: copy(active),
    timer: timer, timer_ms: timer_ms, stats: deepcopy(stats), errors: errors, last_error: last_error,
    stopping: stopping, outro: outro_t, ctx: last_ctx,
    paused: paused, clock: Clock()})
enddef
