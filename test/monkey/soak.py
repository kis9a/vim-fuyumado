#!/usr/bin/env python3
"""Long run: memory and frame time.  soak.py --plugin DIR --out DIR --sec 600 --size 80x24 [--tempo 1] [--events 1]"""
import argparse, json, os, re, subprocess, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import monkey
import ops
p = argparse.ArgumentParser()
p.add_argument('--plugin', required=True); p.add_argument('--out', required=True)
p.add_argument('--sec', type=int, default=600); p.add_argument('--size', default='80x24')
p.add_argument('--tempo', type=float, default=1.0); p.add_argument('--events', type=int, default=0)
p.add_argument('--file', default='inn.go'); p.add_argument('--control', type=int, default=0)
p.add_argument('--idle', type=float, default=5); p.add_argument('--every', type=float, default=20)
p.add_argument('--cfg', default='{}'); p.add_argument('--restart', type=int, default=0)
a = p.parse_args()
w, h = map(int, a.size.split('x'))
monkey.SOCK = 'fysk%d' % os.getpid()
monkey.tmux('new-session', '-d', '-s', 'keep', 'exec sleep 86400')
for o in (['-g', 'status', 'off'], ['-g', 'default-terminal', 'screen-256color'], ['-g', 'window-size', 'manual'], ['-ga', 'terminal-overrides', ',*:Tc'], ['-s', 'set-clipboard', 'off']):
    monkey.tmux('set-option', *o)
rd = os.path.join(os.path.abspath(a.out), 'soak-%d' % os.getpid()); os.makedirs(rd)
v = monkey.Vim('control' if a.control else 'plugin', rd, os.path.abspath(a.plugin), {'seed': 1, 'size': [w, h], 'file': a.file}, {})
cfg = {'tempo': a.tempo, 'idle_sec': a.idle, 'away_sec': 300}
cfg.update(json.loads(a.cfg))
for c in ['let g:fuyumado_%s = %s' % (k, json.dumps(x)) for k, x in cfg.items()] + ['set termguicolors', 'colorscheme habamax', 'Fuyumado']:
    v.call('g:MkFeedCmd', c) if False else v.call('MkFeedCmd', c); v.settle()
t0 = time.time(); out = []; i = 0
while True:
    fp = subprocess.run(['footprint', '-p', str(v.pid)], capture_output=True, text=True).stdout
    m = re.search(r'phys_footprint: (\d+) KB|Footprint: (\d+(?:\.\d+)?) ([KMG])B', fp)
    foot = (int(float(m.group(2)) * {'K': 1, 'M': 1024, 'G': 1 << 20}[m.group(3)]) if m.group(2) else int(m.group(1))) if m else 0
    rss = int(subprocess.run(['ps', '-o', 'rss=', '-p', str(v.pid)], capture_output=True, text=True).stdout or 0)
    cpu = subprocess.run(['ps', '-o', 'time=', '-p', str(v.pid)], capture_output=True, text=True).stdout.strip()
    inf = v.call('MkInfo'); mem = v.call('MkMem')
    out.append([round(time.time() - t0), foot, rss, cpu, mem, inf.get('frames'), round(inf['total'] / max(1, inf['frames']), 2) if inf else 0, inf.get('max'), inf.get('thinned'), inf.get('errors')])
    print(out[-1], flush=True)
    if time.time() - t0 > a.sec: break
    end = time.time() + a.every
    while time.time() < end:
        if a.events:
            i += 1
            for c in (['normal! j'], ['normal! Aabc def'], ['normal! dd'], ['call MkNotify(1)'], ['write'], ['colorscheme %s' % ops.SCHEMES[i % 10]], ['undo'], ['edit! %s' % list(ops.FILES)[i % 5]])[i % 8]:
                v.call('MkFeedCmd', c); v.settle()
        if a.restart:
            for c in ('FuyumadoStop!', 'Fuyumado'):
                v.call('MkFeedCmd', c); v.settle()
        time.sleep(0.2 if a.events or a.restart else 1)
print(json.dumps(inf))
if not a.control:
    v.call('MkFeedCmd', 'FuyumadoStop!'); v.settle(); time.sleep(1)
    print('after stop', int(subprocess.run(['ps', '-o', 'rss=', '-p', str(v.pid)], capture_output=True, text=True).stdout), v.call('MkMem'))
v.close(); monkey.tmux('kill-server')
