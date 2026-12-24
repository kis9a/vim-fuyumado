#!/usr/bin/env python3
"""Compares the weight of two versions of vim-fuyumado.

Each version runs in a Vim of its own in a terminal (a pty), in turns, several
times; a Vim without the plugin is the base.  A difference is called one only
when it is larger than the runs of the same version differ among themselves.
Nothing here is an absolute limit: machines differ.
"""
import argparse
import fcntl
import json
import os
import pty
import select
import shutil
import signal
import statistics
import struct
import subprocess
import sys
import tempfile
import termios
import threading
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
SCENES = ['start', 'drift', 'gather', 'hold', 'bank', 'meteor', 'edit']
# what Vim sends to the terminal, at rest and while keys are typed
SENT = {'sent': 'B/s', 'largest frame': 'B', 'cursor hidden or shown': '/s'}
SMALLEST = {'ms': 0.15, '%': 0.5, 'KB': 400, 'B/s': 300, 'B': 300, '/s': 0.5}    # less than this is never a difference


def git(*a):
    return subprocess.run(['git', '-C', ROOT] + list(a), capture_output=True, text=True)


def extract(version, where):
    """Puts a version of the plugin into a new directory."""
    os.makedirs(where)
    if version == '.':
        for d in ('plugin', 'autoload'):
            shutil.copytree(os.path.join(ROOT, d), os.path.join(where, d))
    elif os.path.isdir(os.path.join(version, 'autoload')):
        for d in ('plugin', 'autoload'):
            shutil.copytree(os.path.join(version, d), os.path.join(where, d))
    else:
        data = subprocess.run(['git', '-C', ROOT, 'archive', version, 'plugin', 'autoload'], capture_output=True)
        if data.returncode:
            sys.exit('no such version: %s\n%s' % (version, data.stderr.decode()))
        subprocess.run(['tar', '-x', '-C', where], input=data.stdout, check=True)
    return where


def cpu_seconds(pid):
    try:
        with open('/proc/%d/stat' % pid) as f:
            v = f.read().rsplit(')', 1)[1].split()
        return (int(v[11]) + int(v[12])) / os.sysconf('SC_CLK_TCK')
    except OSError:
        pass
    text = subprocess.run(['ps', '-o', 'time=', '-p', str(pid)], capture_output=True, text=True).stdout.strip()
    sec = 0.0
    for part in text.replace('-', ':').split(':'):
        sec = sec * 60 + float(part)
    return sec


class Terminal:
    """A Vim in a pty; a thread reads all it writes."""

    def __init__(self, cmd, env, cols, rows):
        self.pid, self.fd = pty.fork()
        if self.pid == 0:
            os.environ.update(env)
            os.execvp(cmd[0], cmd)
        fcntl.ioctl(self.fd, termios.TIOCSWINSZ, struct.pack('HHHH', rows, cols, 0, 0))
        os.kill(self.pid, signal.SIGWINCH)
        self.lock, self.want, self.seen, self.tail = threading.Lock(), None, None, b''
        self.gone = False
        self.record = None
        threading.Thread(target=self.reader, daemon=True).start()

    def reader(self):
        while True:
            try:
                data = os.read(self.fd, 65536)
            except OSError:
                data = b''
            if not data:
                self.gone = True
                return
            with self.lock:
                self.tail = (self.tail + data)[-4000:]
                if self.record is not None:
                    self.record.append((time.perf_counter(), data))
                if self.want and self.seen is None and self.want in data:
                    self.seen = time.perf_counter()

    def write(self, data):
        os.write(self.fd, data)

    def sent(self, start):
        """What Vim sent since start(): [bytes a second, bytes of the largest frame, hides and shows of the cursor a second]."""
        with self.lock:
            data, self.record = self.record, None
        sec = time.perf_counter() - start
        frames, last = [], 0.0
        for t, b in data:
            # (frames are a tenth of a second apart)
            if t - last > 0.02:
                frames.append(0)
            frames[-1] += len(b)
            last = t
        text = b''.join(b for _, b in data)
        return [len(text) / sec, max(frames or [0]), (text.count(b'\x1b[?25l') + text.count(b'\x1b[?25h')) / sec]

    def listen(self):
        with self.lock:
            self.record = []
        return time.perf_counter()

    def latency(self, ch):
        """ms from a key to its character on the screen."""
        with self.lock:
            self.want, self.seen = ch, None
        t = time.perf_counter()
        self.write(ch)
        while time.perf_counter() - t < 3.0:
            with self.lock:
                if self.seen is not None:
                    return (self.seen - t) * 1000
            time.sleep(0.0002)
        return None

    def close(self):
        try:
            os.kill(self.pid, signal.SIGKILL)
        except OSError:
            pass
        try:
            os.waitpid(self.pid, 0)
        except OSError:
            pass
        os.close(self.fd)


def wait_file(path, term, limit):
    end = time.time() + limit
    while time.time() < end:
        if os.path.exists(path):
            with open(path) as f:
                return json.load(f)
        if term.gone:
            break
        time.sleep(0.02)
    raise RuntimeError('Vim did not get to %s: %r' % (os.path.basename(path), term.tail[-600:]))


def run_once(vim, plugin, size, seed, quick, where):
    """One Vim from start to end: {metric: value}."""
    os.makedirs(where)
    env = {'BENCH_PLUGIN': plugin or '', 'BENCH_OUT': where, 'BENCH_SEED': str(seed), 'BENCH_QUICK': '1' if quick else '0',
           'TERM': 'xterm-256color', 'LC_ALL': 'en_US.UTF-8', 'HOME': where, 'COLORTERM': 'truecolor'}
    cols, rows = size
    # Vim is started when the terminal has its size
    cmd = ['/bin/sh', '-c', 'sleep 0.1; exec "$0" -Nu "$1" -i NONE -n', vim, os.path.join(HERE, 'inner.vim')]
    term = Terminal(cmd, env, cols, rows)
    try:
        r = wait_file(os.path.join(where, 'live'), term, 120)
        # the timer runs by itself now
        sec = 2.0 if quick else 5.0
        time.sleep(1.0)
        c0, t0 = cpu_seconds(term.pid), term.listen()
        time.sleep(sec)
        rest = term.sent(t0)
        cpu = (cpu_seconds(term.pid) - c0) / (time.perf_counter() - t0) * 100
        # keys, at uneven times so that they meet the frames at every place
        term.write(b'Go')
        time.sleep(0.3)
        lat = []
        t0 = term.listen()
        for i in range(12 if quick else 40):
            ms = term.latency(b'QZJXKVWY'[i % 8:i % 8 + 1])
            if ms is not None:
                lat.append(ms)
            time.sleep(0.03 + (i * 37 % 60) / 1000)
        typing = term.sent(t0)
        term.write(b'\x1b')
        time.sleep(0.2)
        term.write(b':call BenchMeteor()\r')
        r = wait_file(os.path.join(where, 'end'), term, 60)
    finally:
        term.close()
    out = {}
    for s, v in r['scenes'].items():
        for what, xs in v.items():
            xs = sorted(xs)
            out['%s %s median' % (s, what)] = statistics.median(xs)
            out['%s %s p95' % (s, what)] = xs[int(len(xs) * 0.95) - 1]
            out['%s %s max' % (s, what)] = xs[-1]
    out['cpu'] = cpu
    for what, v in (('rest', rest), ('typing', typing)):
        for name, x in zip(SENT, v):
            out['%s %s' % (what, name)] = x
    if lat:
        out['key median'] = statistics.median(lat)
        out['key p95'] = sorted(lat)[int(len(lat) * 0.95) - 1]
    out['memory'] = r['rss'][1] - r['rss'][0]
    out['load'] = r['load']
    out['first :Fuyumado'] = r['start']
    return out


def unit(metric):
    for name, u in SENT.items():
        if metric.endswith(' ' + name):
            return u
    return '%' if metric == 'cpu' else 'KB' if metric == 'memory' else 'ms'


def judge(metric, a, b):
    """[old, new, difference, spread, verdict] of one metric."""
    ma, mb = statistics.median(a), statistics.median(b)
    diff = mb - ma
    spread = max(max(a) - min(a), max(b) - min(b))
    apart = min(b) > max(a) or max(b) < min(a)
    if metric.endswith('max'):
        verdict = ''                 # one frame: too much chance
    elif apart and abs(diff) > spread and abs(diff) > SMALLEST[unit(metric)] and abs(diff) > 0.05 * abs(ma):
        verdict = 'heavier' if diff > 0 else 'lighter'
    else:
        verdict = 'no difference'
    return {'old': ma, 'new': mb, 'diff': diff, 'percent': diff / ma * 100 if ma else None, 'spread': spread, 'verdict': verdict,
            'old_runs': a, 'new_runs': b}


def bench_size(args, size, dirs, tmp, results, errors):
    name = '%dx%d' % size
    runs = {'base': [], 'old': [], 'new': []}
    try:
        for i in range(args.reps):
            order = ['old', 'new'] if i % 2 == 0 else ['new', 'old']
            if i < (1 if args.quick else 2):
                order = ['base'] + order
            for who in order:
                runs[who].append(run_once(args.vim, dirs[who], size, 7, args.quick, os.path.join(tmp, '%s-%s-%d' % (name, who, i))))
                print('.', end='', file=sys.stderr, flush=True)
        results[name] = runs
    except Exception as e:
        errors.append('%s: %s' % (name, e))


def metrics(quick):
    out = []
    for s in SCENES:
        if s == 'meteor' and quick:
            continue
        for what in ('callback', 'frame'):
            for q in ('median', 'p95', 'max'):
                out.append('%s %s %s' % (s, what, q))
    return out + ['%s %s' % (what, name) for what in ('rest', 'typing') for name in SENT] + ['cpu', 'key median', 'key p95', 'memory', 'load', 'first :Fuyumado']


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('old', nargs='?', help='version to compare with (default: the latest tag, or HEAD~1)')
    p.add_argument('new', nargs='?', default='.', help='version to look at (default: the working tree, ".")')
    p.add_argument('--quick', action='store_true', help='fewer and shorter runs, in less than a minute')
    p.add_argument('--vim', default='vim')
    p.add_argument('--reps', type=int, default=0, help='runs of each version (default 5, quick 3)')
    p.add_argument('--sizes', default='', help='e.g. 80x24,200x50')
    p.add_argument('--json', help='write all the numbers to this file')
    p.add_argument('--fail-over', type=float, help='exit with 1 when something is heavier by more than this, in percent')
    p.add_argument('--verbose', action='store_true', help='the base and every metric, also where there is no difference')
    args = p.parse_args()
    args.reps = args.reps or (3 if args.quick else 5)
    if not args.old:
        tag = git('describe', '--tags', '--abbrev=0').stdout.strip()
        args.old = tag or 'HEAD~1'
    sizes = args.sizes or ('80x24,200x50' if args.quick else '80x24,200x50,300x60')
    sizes = [tuple(int(x) for x in s.split('x')) for s in sizes.split(',')]
    tmp = tempfile.mkdtemp(prefix='fuyumado-bench.')
    try:
        dirs = {'base': None, 'old': extract(args.old, os.path.join(tmp, 'old')), 'new': extract(args.new, os.path.join(tmp, 'new'))}
        vim_version = subprocess.run([args.vim, '--version'], capture_output=True, text=True).stdout.split('\n')
        patches = [x for x in vim_version if 'patches' in x]
        t0 = time.time()
        results, errors = {}, []
        threads = [threading.Thread(target=bench_size, args=(args, s, dirs, tmp, results, errors)) for s in sizes]
        for t in threads:
            t.start()
        for t in threads:
            t.join()
        print(file=sys.stderr)
        if errors:
            sys.exit('failed:\n' + '\n'.join(errors))
        print('old %s, new %s, %d runs each, %s %s, %.0f s' % (args.old, args.new, args.reps, vim_version[0].split('(')[0].strip(),
              patches[0].strip() if patches else '', time.time() - t0))
        print('callback: the work of the plugin; frame: with the redraw of Vim after it')
        report, heavy = {}, []
        for s in sizes:
            name = '%dx%d' % s
            runs = results[name]
            report[name] = {}
            print('\n%-32s %9s %9s %9s %9s %8s %8s' % (name, 'no plugin', 'old', 'new', 'diff', '%', 'spread'))
            for m in metrics(args.quick):
                a, b, z = ([r[m] for r in runs[k] if m in r] for k in ('old', 'new', 'base'))
                if not a or not b:
                    continue
                j = judge(m, a, b)
                j['base'] = statistics.median(z) if z else None
                report[name][m] = j
                print('%-32s %9.2f %9.2f %9.2f %+9.2f %8s %8.2f  %s' % (m + ' ' + unit(m), j['base'] or 0.0, j['old'], j['new'], j['diff'],
                      '%+.0f%%' % j['percent'] if j['percent'] is not None else '', j['spread'], j['verdict']))
                if j['verdict'] == 'heavier':
                    heavy.append((name, m, j['percent']))
        count = {v: sum(1 for r in report.values() for j in r.values() if j['verdict'] == v) for v in ('heavier', 'lighter', 'no difference')}
        print('\nheavier %(heavier)d, lighter %(lighter)d, no difference %(no difference)d' % count)
        for name, m, pc in heavy:
            print('  heavier: %s %s %+.0f%%' % (name, m, pc))
        if args.json:
            with open(args.json, 'w') as f:
                json.dump({'old': args.old, 'new': args.new, 'reps': args.reps, 'quick': args.quick, 'vim': vim_version[0], 'sizes': report}, f, indent=1)
        if args.fail_over is not None and any(pc is not None and pc > args.fail_over for _, _, pc in heavy):
            sys.exit(1)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == '__main__':
    main()
