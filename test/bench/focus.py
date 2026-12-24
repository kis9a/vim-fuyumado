#!/usr/bin/env python3
"""What the plugin costs while the terminal is in front, and while it is behind
others (g:fuyumado_pause_unfocused).

  python3 test/bench/focus.py [--reps 3] [--sizes 140x40,200x50] [--sec 12] [version ...]

A version is anything git knows, "." for the working tree, or "none" for a
Vim without the plugin; the default is "main . none".  Each Vim runs in a pty
of its own with TERM=xterm-256color, so that it asks for focus reports
(t_fe); the terminal's reports, ESC [ O (lost) and ESC [ I (gained), are
written to it as a terminal would.  For each part the CPU of Vim (% of one
core) and the bytes it sends to the terminal a second are printed, and as JSON
with --json.  The versions take turns, so that what else runs on the machine
falls on all of them.
"""
import argparse
import json
import os
import statistics
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from bench import Terminal, cpu_seconds, extract  # noqa: E402

VIMRC = r'''
set nocompatible hidden noswapfile nomore shortmess=aoOtTIFcs laststatus=2 encoding=utf-8
set termguicolors background=dark number noruler noshowcmd t_RV= t_u7=
silent! colorscheme habamax
syntax on
let g:fuyumado_state_dir = $BENCH_OUT . '/state'
let g:fuyumado_idle_sec = 2
let g:fuyumado_away_sec = 100000
" (what the plugin says of itself, a second after each report: no key is typed)
autocmd FocusLost * call writefile(['lost'], $BENCH_OUT . '/focus', 'a') | call timer_start(1000, {-> BenchStatus('lost')})
autocmd FocusGained * call writefile(['gained'], $BENCH_OUT . '/focus', 'a') | call timer_start(1000, {-> BenchStatus('gained')})
func! BenchStatus(name) abort
  let i = exists('*fuyumado#Info') ? fuyumado#Info() : {}
  call writefile([json_encode({'running': get(i, 'running', 0), 'paused': get(i, 'paused', -1),
        \ 'frames': get(get(i, 'stats', {}), 'frames', 0)})], $BENCH_OUT . '/status-' . a:name)
endfunc
call setline(1, map(range(300), {_, i -> i % 7 == 0 ? '' : repeat("\t", i % 4) . 'line ' . i . ' of(the, text) { return ' . repeat('x', i * 13 % 40) . ' }'}))
if $BENCH_PLUGIN !=# ''
  execute 'set rtp^=' . fnameescape($BENCH_PLUGIN)
  execute 'source' fnameescape($BENCH_PLUGIN . '/plugin/fuyumado.vim')
  autocmd VimEnter * Fuyumado
endif
'''

PARTS = ['focused', 'unfocused', 'again']


def measure(term, sec):
    c0, t0 = cpu_seconds(term.pid), term.listen()
    time.sleep(sec)
    sent = term.sent(t0)
    cpu = (cpu_seconds(term.pid) - c0) / (time.perf_counter() - t0) * 100
    return {'cpu': cpu, 'Bps': sent[0]}


def status(where, name):
    path = os.path.join(where, 'status-' + name)
    if not os.path.exists(path):
        return {}
    with open(path) as f:
        return json.load(f)


def focus_events(where):
    path = os.path.join(where, 'focus')
    if not os.path.exists(path):
        return []
    with open(path) as f:
        return f.read().split()


def run_once(vim, plugin, size, where, args):
    os.makedirs(where)
    vimrc = os.path.join(where, 'vimrc')
    with open(vimrc, 'w') as f:
        f.write(VIMRC)
    env = {'BENCH_PLUGIN': plugin, 'BENCH_OUT': where, 'TERM': 'xterm-256color', 'LC_ALL': 'en_US.UTF-8',
           'HOME': where, 'COLORTERM': 'truecolor'}
    cols, rows = size
    cmd = ['/bin/sh', '-c', 'sleep 0.1; exec "$0" -Nu "$1" -i NONE -n', vim, vimrc]
    term = Terminal(cmd, env, cols, rows)
    out = {}
    try:
        # the opening, and the hands at rest
        time.sleep(args.warmup)
        # (a terminal says it has the focus when it is asked)
        term.write(b'\x1b[I')
        time.sleep(1.2)
        out['focused'] = measure(term, args.sec)
        term.write(b'\x1b[O')
        time.sleep(0.5)
        out['unfocused'] = measure(term, args.sec)
        out['status unfocused'] = status(where, 'lost')
        term.write(b'\x1b[I')
        time.sleep(1.2)
        out['again'] = measure(term, args.again)
        out['status again'] = status(where, 'gained')
        out['events'] = focus_events(where)
        term.write(b'\x1b:qa!\r')
        time.sleep(0.3)
    finally:
        term.close()
    return out


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('versions', nargs='*', default=['main', '.', 'none'])
    p.add_argument('--vim', default='vim')
    p.add_argument('--reps', type=int, default=3)
    p.add_argument('--sizes', default='140x40,200x50')
    p.add_argument('--sec', type=float, default=12.0, help='seconds of each of focused and unfocused')
    p.add_argument('--again', type=float, default=5.0, help='seconds after the focus comes back')
    p.add_argument('--warmup', type=float, default=8.0)
    p.add_argument('--json', help='write all the runs here')
    args = p.parse_args()
    sizes = [tuple(int(x) for x in s.split('x')) for s in args.sizes.split(',')]
    tmp = tempfile.mkdtemp(prefix='fuyumado-focus-')
    dirs = {}
    for i, v in enumerate(args.versions):
        dirs[v] = '' if v == 'none' else extract(v, os.path.join(tmp, 'v%d' % i))
    runs = []
    n = 0
    for rep in range(args.reps):
        for size in sizes:
            for v in args.versions:
                n += 1
                r = run_once(args.vim, dirs[v], size, os.path.join(tmp, 'run%d' % n), args)
                r.update({'version': v, 'size': '%dx%d' % size, 'rep': rep})
                runs.append(r)
                print('%-6s %-7s rep %d  focused %5.1f%% %7.0f B/s  unfocused %5.1f%% %7.0f B/s  again %5.1f%% %7.0f B/s  events %s  paused %s/%s'
                      % (v, r['size'], rep + 1, r['focused']['cpu'], r['focused']['Bps'], r['unfocused']['cpu'],
                         r['unfocused']['Bps'], r['again']['cpu'], r['again']['Bps'], ','.join(r['events']),
                         r['status unfocused'].get('paused'), r['status again'].get('paused')), flush=True)
    print()
    print('| version | size | part | CPU % (median, min-max) | B/s (median, min-max) |')
    print('|---|---|---|---|---|')
    for size in sizes:
        s = '%dx%d' % size
        for v in args.versions:
            rs = [r for r in runs if r['version'] == v and r['size'] == s]
            for part in PARTS:
                cpu = sorted(r[part]['cpu'] for r in rs)
                bps = sorted(r[part]['Bps'] for r in rs)
                print('| %s | %s | %s | %.1f (%.1f-%.1f) | %.0f (%.0f-%.0f) |' % (
                    v, s, part, statistics.median(cpu), cpu[0], cpu[-1], statistics.median(bps), bps[0], bps[-1]))
    if args.json:
        with open(args.json, 'w') as f:
            json.dump(runs, f, indent=1)


if __name__ == '__main__':
    main()
