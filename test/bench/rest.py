#!/usr/bin/env python3
"""g:fuyumado_rest_ms, off (0) and on (the default, 240): Vim at rest with a
held picture, the plugin's own timer running.  Per run: CPU %, bytes a second
to the terminal, frames a second and ms of the plugin's work in a frame.

  python3 test/bench/rest.py [--reps 3] [--sizes 140x40,200x50] [--sec 10]
"""
import argparse
import json
import os
import shutil
import statistics
import sys
import tempfile
import threading
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bench  # noqa: E402

HERE = bench.HERE
TRIALS = {
    'rest': ({'rest_ms': 0}, {}),
}


def wait(path, term, limit):
    end = time.time() + limit
    while time.time() < end:
        if os.path.exists(path):
            with open(path) as f:
                return json.load(f)
        if term.gone:
            break
        time.sleep(0.01)
    raise RuntimeError('Vim did not get to %s: %r' % (os.path.basename(path), term.tail[-600:]))


def run_once(args, plugin, size, opts, where):
    os.makedirs(where)
    env = {'BENCH_PLUGIN': plugin, 'BENCH_OUT': where, 'BENCH_SEED': '7', 'REST_OPTS': json.dumps(opts),
           'REST_WARM': str(args.warm), 'REST_SEC': str(args.sec),
           'TERM': 'xterm-256color', 'LC_ALL': 'en_US.UTF-8', 'HOME': where, 'COLORTERM': 'truecolor'}
    cmd = ['/bin/sh', '-c', 'sleep 0.1; exec "$0" -Nu "$1" -i NONE -n', args.vim, os.path.join(HERE, 'rest.vim')]
    term = bench.Terminal(cmd, env, size[0], size[1])
    try:
        a = wait(os.path.join(where, 'live'), term, args.warm + 30)
        c0, t0 = bench.cpu_seconds(term.pid), term.listen()
        b = wait(os.path.join(where, 'end'), term, args.sec + 30)
        sent = term.sent(t0)
        cpu = (bench.cpu_seconds(term.pid) - c0) / (time.perf_counter() - t0) * 100
    finally:
        term.close()
    frames = b['frames'] - a['frames']
    sec = b['clock'] - a['clock']
    return {'cpu': cpu, 'Bps': sent[0], 'fps': frames / sec, 'ms': (b['total'] - a['total']) / max(1, frames),
            'state': b['state'], 'phase': b['phase'], 'timer_ms': b['timer_ms'], 'errors': b['errors'],
            'steps': (b['steps'] - a['steps']) * 60.0 / sec, 'flakes': b['flakes'], 'last_error': b['last_error']}


def size_runs(args, size, plugin, tmp, out, errors):
    name = '%dx%d' % size
    res = {t: {'off': [], 'on': []} for t in args.trials}
    try:
        for i in range(args.reps):
            for t in args.trials:
                for k in (('off', 'on') if i % 2 == 0 else ('on', 'off')):
                    opts = TRIALS[t][0 if k == 'off' else 1]
                    res[t][k].append(run_once(args, plugin, size, opts, os.path.join(tmp, '%s-%s-%s-%d' % (name, t, k, i))))
                    print('.', end='', file=sys.stderr, flush=True)
        out[name] = res
    except Exception as e:
        errors.append('%s: %s' % (name, e))


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--vim', default='vim')
    p.add_argument('--reps', type=int, default=3)
    p.add_argument('--sizes', default='140x40,200x50')
    p.add_argument('--warm', type=float, default=12.0, help='seconds before measuring (the picture gathers)')
    p.add_argument('--sec', type=float, default=20.0, help='seconds measured')
    p.add_argument('--trials', default=','.join(TRIALS))
    p.add_argument('--json')
    args = p.parse_args()
    args.trials = args.trials.split(',')
    sizes = [tuple(int(x) for x in s.split('x')) for s in args.sizes.split(',')]
    tmp = tempfile.mkdtemp(prefix='fuyumado-rest.')
    try:
        plugin = bench.extract('.', os.path.join(tmp, 'plugin'))
        out, errors = {}, []
        threads = [threading.Thread(target=size_runs, args=(args, s, plugin, tmp, out, errors)) for s in sizes]
        for t in threads:
            t.start()
        for t in threads:
            t.join()
        print(file=sys.stderr)
        if errors:
            sys.exit('failed:\n' + '\n'.join(errors))
        print('| size | trial | | CPU % | B/s | frames/s | ms/frame | state, phase, timer | night steps/min |')
        print('|---|---|---|---|---|---|---|---|---|')
        for s in sizes:
            name = '%dx%d' % s
            for t in args.trials:
                for k in ('off', 'on'):
                    rs = out[name][t][k]
                    med = {m: statistics.median(r[m] for r in rs) for m in ('cpu', 'Bps', 'fps', 'ms')}
                    runs = {m: '/'.join(('%.0f' if m == 'Bps' else '%.1f' if m in ('cpu', 'fps') else '%.2f') % r[m] for r in rs)
                            for m in med}
                    print('| %s | %s | %s | %.1f (%s) | %.0f (%s) | %.1f (%s) | %.2f (%s) | %s | %s |' % (
                        name, t, k, med['cpu'], runs['cpu'], med['Bps'], runs['Bps'], med['fps'], runs['fps'], med['ms'], runs['ms'],
                        ', '.join(sorted({'%s %s %s' % (r['state'], r['phase'], r['timer_ms']) for r in rs})),
                        '/'.join('%.0f' % r['steps'] for r in rs)))
                    for r in rs:
                        if r['errors']:
                            print('  errors:', r['last_error'], file=sys.stderr)
        if args.json:
            with open(args.json, 'w') as f:
                json.dump(out, f, indent=1)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == '__main__':
    main()
