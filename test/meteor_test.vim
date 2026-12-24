execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')

" Shooting stars, on a clock of the test's own: hours pass in a moment.
function! s:Sky(seconds, step) abort
  let n = float2nr(a:seconds / a:step)
  for i in range(n)
    let s:mc.now += a:step
    call fuyumado#stars#Update('stars', s:mc)
  endfor
endfunction

" The first comes soon after :Fuyumado, once the keys have been left for a
" moment, before the hands count as resting.
func s:Opening() abort
  let s:welcome = []
  let s:cut = 0
  call Fresh('meteor-opening', {'layers': ['stars']})
  call fuyumado#stars#Init('stars', s:mc)
  let s:mc.now = 0.0
  let s:mc.state = 'typing'
  let s:mc.still = 0.5
  call s:Sky(20.0, 0.25)
  call Check('not while the keys are being pressed', fuyumado#stars#Debug().count == 0)
  call fuyumado#stars#Init('stars', s:mc)
  let s:mc.now = 0.0
  let firsts = []
  for i in range(30)
    call fuyumado#stars#Init('stars', s:mc)
    let s:mc.now = 0.0
    let s:mc.still = 0.0
    let at = -1.0
    while s:mc.now < 15.0
      let s:mc.still += 0.25
      call s:Sky(0.25, 0.25)
      let fl = fuyumado#stars#Debug().flying
      if at < 0.0 && fuyumado#stars#Debug().count > 0
        let at = s:mc.now
        call add(s:welcome, fl[0])
      endif
      let s:cut += len(filter(copy(fl), 'v:val.cut >= 0.0'))
    endwhile
    call add(firsts, at)
  endfor
  call Check('it flies all its way, though the hands do not count as resting yet', s:cut == 0, s:cut)
  call Check('the first is a big one, long and slow', empty(filter(copy(s:welcome),
        \ '!v:val.big || len(v:val.way) < 35 || v:val.dur < 1.3')), map(copy(s:welcome), '[v:val.big, len(v:val.way), v:val.dur]'))
  let sorted = sort(copy(firsts), 'f')
  call Check('the first comes 3 to 6 seconds after the start', sorted[0] >= 3.0 && sorted[-1] <= 6.5, firsts)
  let n = fuyumado#stars#Debug().count
  call s:Sky(120.0, 0.5)
  call Check('and only one, until the hands rest', fuyumado#stars#Debug().count == n, fuyumado#stars#Debug().count)
  unlet s:mc.still
endfunc

func s:Main() abort
  call Code()
  call Fresh('meteor', {'layers': ['stars']})
  Fuyumado
  let s:mc = {'rows': 24, 'cols': 100, 'spans': repeat([[0, 0]], 24),
        \ 'excl': [20, 21, 22], 'state': 'idle', 'stopping': v:false, 'now': 0.0, 't': 0.0, 'frame': 0}
  call s:Sky(2.5, 0.5)
  call Check('none in the first 3 seconds', fuyumado#stars#Debug().count == 0)
  call s:Sky(4.0, 0.5)
  call Check('then the first', fuyumado#stars#Debug().count >= 1)
  call s:Sky(10.0, 0.5)
  let s:mc.state = 'typing'
  let n0 = fuyumado#stars#Debug().count
  call s:Sky(3600.0, 2.0)
  call Check('none in an hour of typing', fuyumado#stars#Debug().count == n0, fuyumado#stars#Debug().count)
  call Check('and no shower: only rest counts toward one', fuyumado#stars#Debug().showers == 0, fuyumado#stars#Debug().showers)
  let s:mc.state = 'idle'
  let before = fuyumado#stars#Debug().count
  call s:Sky(36000.0, 0.5)
  let per = 36000.0 / (fuyumado#stars#Debug().count - before)
  call Check('one in about 10 - 30 seconds of rest, some of them in groups', per > 12.0 && per < 19.0, printf('%.1f s', per))

  " follow many of them, at the plugin's frame time
  let g:fuyumado_meteor_interval = [2, 2]
  let [durs, lens, lefts, slopes, bright, gaps, glyphs, deep, far, tails] = [[], [], [], [], [], 0, {}, 0, 0, []]
  let [cols, steep, shallow] = [{}, 0, 0]
  let seen = 0
  let newest = -1
  for i in range(6000)
    call s:Sky(0.12, 0.12)
    let md = fuyumado#stars#Debug()
    for c in fuyumado#stars#Cells('stars', {})
      let glyphs[c[2]] = 1
      let deep = max([deep, c[0]])
      if index(s:mc.excl, c[0]) >= 0
        let far += 1
      endif
    endfor
    if md.count > seen && !empty(md.flying)
      let seen = md.count
      let m = md.flying[-1]
      let w = m.way
      call add(durs, m.dur)
      call add(lens, len(w))
      call add(lefts, w[-1][1] < w[0][1])
      let sl = (w[-1][0] - w[0][0]) * 1.0 / len(w)
      call add(slopes, printf('%.2f', sl))
      let steep += sl > 0.45
      let shallow += sl < 0.15 && len(w) > 12
      let cols[m.col] = get(cols, m.col, 0) + 1
      call add(bright, printf('%.2f', m.b))
      for k in range(1, len(w) - 1)
        if abs(w[k][0] - w[k - 1][0]) > 1 || abs(w[k][1] - w[k - 1][1]) > 1
          let gaps += 1
        endif
      endfor
      if min(map(copy(w), 'v:val[1]')) < 0 || max(map(copy(w), 'v:val[1]')) >= 100
        let gaps += 1
      endif
    endif
  endfor
  call Check('enough of them to judge', len(durs) > 50, len(durs))
  call Check('each takes 0.8 - 1.4 s', min(map(copy(durs), 'float2nr(v:val * 1000)')) >= 800
        \ && max(map(copy(durs), 'float2nr(v:val * 1000)')) <= 1400)
  call Check('no gaps on its way, all inside the window', gaps == 0, gaps)
  call Check('in the upper part of the window', deep <= 12, deep)
  call Check('lengths, angles, directions and brightness differ',
        \ len(uniq(sort(copy(lens)))) > 5 && len(uniq(sort(copy(slopes)))) > 5 && len(uniq(sort(copy(lefts)))) == 2
        \ && len(uniq(sort(copy(bright)))) > 5)
  call Check('shallow ones and steep ones', steep * 20 > len(durs) && shallow * 20 > len(durs), [steep, shallow, len(durs)])
  call Check('white, bluish white and pale gold, white the most', len(cols) == 3 && get(cols, '#fff2cc', 0) == max(values(cols)), cols)
  call Check('one big point, the rest fine ones, never more than four to a cell',
        \ empty(filter(keys(glyphs), {_, v -> index(['•', '∙', '·'], v) < 0 && (v !~# '^[⠁-⣿]$' || count(printf('%b', char2nr(v) - 0x2800), '1') > 4)})) && has_key(glyphs, '•') && len(glyphs) > 8, string(keys(glyphs)))
  call Check('not on the cursor line or the lines next to it', far == 0)

  " the tail: whole behind the head, gone some time after it has passed
  " (one alone in the sky: the cells of another could lie on its way)
  while len(fuyumado#stars#Debug().flying) != 1
    call s:Sky(0.12, 0.12)
  endwhile
  let m = fuyumado#stars#Debug().flying[-1]
  let s:mc.now = m.at + m.dur * 0.7 - 0.01
  call s:Sky(0.01, 0.01)
  let ahead = filter(copy(fuyumado#stars#Cells('stars', {})), {_, c -> index(map(copy(m.way[float2nr(len(m.way) * 0.75) :]), 'v:val[0 : 1]'), c[0 : 1]) >= 0})
  let drawn = map(copy(fuyumado#stars#Cells('stars', {})), 'v:val[0 : 1]')
  let missing = filter(copy(m.way[float2nr(len(m.way) * 0.55) : float2nr(len(m.way) * 0.65)]), 'index(drawn, v:val[0 : 1]) < 0')
  let seg = m.way[float2nr(len(m.way) * 0.55) : float2nr(len(m.way) * 0.65)]
  let runs = filter(range(1, len(seg) - 1), {_, k -> index(missing, seg[k]) >= 0 && index(missing, seg[k - 1]) >= 0})
  call Check('nothing ahead of the head, behind it only single points missing', empty(ahead) && empty(runs), string([ahead, missing]))
  let s:mc.now = m.at + m.dur + (m.big ? 2.2 : 1.6)
  call s:Sky(0.01, 0.01)
  call Check('gone at the end of its time', empty(fuyumado#stars#Cells('stars', {})) || fuyumado#stars#Debug().count > seen)

  " typing in the middle: the head goes no further
  while empty(fuyumado#stars#Debug().flying)
    call s:Sky(0.12, 0.12)
  endwhile
  let m = fuyumado#stars#Debug().flying[-1]
  let n0 = fuyumado#stars#Debug().count
  let s:mc.state = 'typing'
  call s:Sky(0.12, 0.12)
  let head = len(fuyumado#stars#Cells('stars', {}))
  call s:Sky(2.4, 0.12)
  call Check('typing puts it out', empty(fuyumado#stars#Debug().flying) && fuyumado#stars#Debug().count == n0)

  " text: it passes behind
  let s:mc.state = 'idle'
  let s:mc.spans = repeat([[0, 100]], 24)
  let shown = 0
  for i in range(200)
    call s:Sky(0.12, 0.12)
    let shown += len(fuyumado#stars#Cells('stars', {}))
  endfor
  call Check('never on a character of code', shown == 0 && fuyumado#stars#Debug().count > n0)

  " groups, now and then: almost at once, the same way
  let s:mc.spans = repeat([[0, 0]], 24)
  let g:fuyumado_meteor_interval = [20, 20]
  call s:Sky(21.0, 0.12)
  let n0 = fuyumado#stars#Debug().count
  let s0 = fuyumado#stars#Debug()
  call s:Sky(40000.0, 0.25)
  let s1 = fuyumado#stars#Debug()
  let showers = s1.showers - s0.showers
  let all = s1.count - n0 - (s1.shower_stars - s0.shower_stars)
  call Check('mostly one, now and then two or three', all > (2000 - showers) * 1.18 && all < (2000 - showers) * 1.34, [all, showers])
  call Check('a shower every 3 to 6 minutes of rest', showers > 40000 / 380 && showers < 40000 / 180, showers)
  let g:fuyumado_meteor_interval = [1, 1]
  let [groups, threes, apart, other] = [0, 0, 0, 0]
  for i in range(6000)
    call s:Sky(0.06, 0.06)
    let fl = fuyumado#stars#Debug().flying
    if len(fl) >= 2 && empty(filter(copy(fl), 'v:val.shower'))
      let groups += 1
      let most = 0
      while len(fl) > 0
        let most = max([most, len(fl)])
        for m in filter(fl[1 :], '!v:val.shower')
          let apart = m.at - fl[0].at > apart ? m.at - fl[0].at : apart
          let other += (m.way[-1][1] < m.way[0][1]) != (fl[0].way[-1][1] < fl[0].way[0][1])
        endfor
        call s:Sky(0.06, 0.06)
        let fl = fuyumado#stars#Debug().flying
      endwhile
      let threes += most >= 3
    endif
  endfor
  call Check('a group goes the same way, almost at once', groups > 10 && threes > 0 && other == 0 && apart < 1.0, [groups, threes, other, apart])
  call Note(printf('groups: %d of three: %d', groups, threes))

  " a shower starts where its fan is not behind the text
  let s:mc.spans = repeat([[0, 60]], 12) + repeat([[0, 0]], 12)
  let g:fuyumado_meteor_interval = [2, 2]
  let s:mc.state = 'idle'
  call fuyumado#stars#Init('stars', s:mc)
  let s:mc.now = 0.0
  let [seen, all, n] = [0, 0, 0]
  let done = {}
  while s:mc.now < 3000.0 && n < 8
    call s:Sky(0.12, 0.12)
    for m in filter(copy(fuyumado#stars#Debug().flying), 'v:val.shower')
      let key = string(m.way[0]) . m.at
      if !has_key(done, key)
        let done[key] = 1
        let n += 1
        for q in m.way
          let all += 1
          let seen += q[0] >= 12 || q[1] >= 60
        endfor
      endif
    endfor
  endwhile
  call Check('a shower is mostly seen, beside the text', n >= 8 && seen > all * 0.6, [n, seen, all, fuyumado#stars#Debug().showers, s:mc.state])
  let s:mc.spans = repeat([[0, 0]], 24)

  " off
  let g:fuyumado_meteor = 0
  let n0 = fuyumado#stars#Debug().count
  call s:Sky(2000.0, 0.5)
  call Check('g:fuyumado_meteor = 0 turns it off', fuyumado#stars#Debug().count == n0
        \ && empty(fuyumado#stars#Cells('stars', {})))
  unlet g:fuyumado_meteor g:fuyumado_meteor_interval
  FuyumadoStop

  " :FuyumadoStop leaves nothing of it
  " five minutes of rest from the start, with everything as it is by default
  call Fresh('meteor-default', {'idle_sec': 30.0, 'away_sec': 300.0, 'intro': 1})
  unlet g:fuyumado_idle_sec g:fuyumado_away_sec
  let t0 = s:mc.now
  Fuyumado
  let n = 0
  let at = []
  for i in range(2500)
    call Frames(1)
    if fuyumado#stars#Debug().count > n
      let n = fuyumado#stars#Debug().count
      call add(at, i * 0.12)
    endif
  endfor
  let gaps = map(range(1, len(at) - 1), {_, i -> printf('%.1f', at[i] - at[i - 1])})
  call Note('five minutes of rest: ' . n . ' stars, at ' . join(map(copy(at), 'printf("%.0f", v:val)')) . ', gaps ' . join(gaps))
  call Check('five minutes of rest: ten to thirty stars, the first 3 to 7 seconds after the start', n >= 10 && n <= 30 && at[0] >= 3.0 && at[0] <= 7.0, at)
  FuyumadoStop!

  " frames in between, while one is there
  for [way, more] in [['still', 1], ['hide', 0]]
    call Fresh('meteor-between-' . way, {'layers': ['stars'], 'cursor': way, 'meteor_interval': [0.1, 0.1],
          \ 'idle_sec': 1.0, 'away_sec': 1000.0, 'interval_ms': 200})
    Fuyumado
    call Frames(300)
    while empty(fuyumado#stars#Debug().flying)
      call Frames(1)
    endwhile
    let st = fuyumado#Info().stats
    let before = st.layers.stars.n - st.frames
    sleep 600m
    let st = fuyumado#Info().stats
    let got = st.layers.stars.n - st.frames - before
    call Check(way . ': frames in between ' . (more ? 'come' : 'do not come where the cursor would blink by them'), more ? got > 0 : got == 0, got)
    FuyumadoStop!
  endfor

  call Fresh('meteor-stop', {'layers': ['stars'], 'meteor_interval': [0.1, 0.1]})
  let before = Snapshot()
  Fuyumado
  let s:mc.now = 0.0
  call s:Sky(25.0, 0.12)
  while empty(fuyumado#stars#Cells('stars', {}))
    call s:Sky(0.12, 0.12)
  endwhile
  FuyumadoStop
  call Check(':FuyumadoStop leaves no cell', empty(fuyumado#stars#Cells('stars', {})))
  call CheckRestored('meteor', before)
  call s:Opening()
endfunc
call Main(function('s:Main'))
