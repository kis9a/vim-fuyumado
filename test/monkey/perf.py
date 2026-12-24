#!/usr/bin/env python3
"""Frame time (:FuyumadoStats) one case at a time.  perf.py --plugin DIR --out DIR [--sec 30]"""
import argparse, json, os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import monkey
p = argparse.ArgumentParser(); p.add_argument('--plugin', required=True); p.add_argument('--out', required=True); p.add_argument('--sec', type=float, default=30); p.add_argument('--only', default='')
a = p.parse_args(); a.out = os.path.abspath(a.out); a.v = a.null = False; a.vim = 'vim'; a.ops = 0
os.makedirs(os.path.join(a.out, 'runs'), exist_ok=True)
monkey.SOCK = 'fypf%d' % os.getpid()
monkey.tmux('new-session', '-d', '-s', 'keep', 'exec sleep 86400')
for o in (['-g', 'status', 'off'], ['-g', 'default-terminal', 'screen-256color'], ['-g', 'window-size', 'manual'], ['-ga', 'terminal-overrides', ',*:Tc'], ['-s', 'set-clipboard', 'off']):
    monkey.tmux('set-option', *o)
BIG1 = 'enew! | call setline(1, repeat("ab cd  ", %d))'
CASES = [('80x24', [80, 24], [], 0), ('120x40', [120, 40], [], 0), ('200x50', [200, 50], [], 0), ('300x60', [300, 60], [], 0), ('320x100', [320, 100], [], 0),
         ('200x50 scrolling', [200, 50], [], 1), ('200x50 typing', [200, 50], [], 2), ('200x50 100k lines, scrolling', [200, 50], ['enew! | call setline(1, map(range(100000), "repeat(\\"word  \\", 12)"))'], 1),
         ('80x24 line of 70 KB, typing', [80, 24], [BIG1 % 10000], 2), ('80x24 line of 700 KB, typing', [80, 24], [BIG1 % 100000], 2),
         ('80x24 nowrap, line of 700 KB, typing', [80, 24], ['set nowrap', BIG1 % 100000], 2),
         ('200x50 colorscheme every second', [200, 50], [], 3), ('200x50 all layers', [200, 50], ['let g:fuyumado_layers = ["sky","stars","snow","lights","frost","footprints","room"]'], 0)]
for name, size, pre, what in CASES:
    if a.only not in name:
        continue
    for role in ('plugin', 'control') if what == 2 else ('plugin',):
        r = monkey.Run(1, a, {'seed': 1, 'size': size, 'file': 'inn.go', 'tgc': 1, 'cfg': {'idle_sec': 3}, 'hostile': 0}, [], tag='pf'); r.i = 0
        r.start(); v = r.vims[0 if role == 'plugin' else 1]; r.vims[1 if role == 'plugin' else 0].close(); r.vims = [v]
        for c in pre + ['colorscheme habamax', 'Fuyumado']:
            v.call('MkFeedCmd', c); v.settle(60)
        end = time.time() + a.sec; i = 0; lag = []
        while time.time() < end:
            i += 1
            if what == 1:
                v.call('MkFeed', '\x05' if i % 40 < 20 else '\x19'); v.settle(60)
            elif what == 2:
                t = time.time(); v.call('MkFeed', 'ix\x1b', timeout=60); v.settle(60); lag.append(time.time() - t)
            elif what == 3:
                v.call('MkFeedCmd', 'colorscheme ' + ['blue', 'habamax', 'morning'][i % 3]); v.settle(60); time.sleep(0.9)
            time.sleep(0.1)
        i = v.call('MkInfo', timeout=60)
        if role == 'plugin':
            L = {k: (round(x['total'] / max(1, x['n']), 2), round(x['max'], 1), x['skipped']) for k, x in i['layers'].items()}
            print('%-40s frames %4d  avg %6.2f ms  max %7.2f ms  thinned %d  errors %d %s %s' % (name, i['frames'], i['total'] / i['frames'], i['max'], i['thinned'], i['errors'], L,
                  'key avg %.0f max %.0f ms' % (1000 * sum(lag) / len(lag), 1000 * max(lag)) if lag else ''), flush=True)
        else:
            print('%-40s key avg %.0f max %.0f ms (without the plugin)' % (name, 1000 * sum(lag) / len(lag), 1000 * max(lag)), flush=True)
        for x in r.vims:
            x.close()
monkey.tmux('kill-server')
