#!/usr/bin/env python3
"""A monkey test for vim-fuyumado.  Needs python3, tmux and Vim 9 only.

  monkey.py run   --plugin DIR --out DIR [--from 1 --to 200] [--jobs 6] [--ops 130]
  monkey.py seed  --plugin DIR --out DIR SEED [-v]      one seed, step by step
  monkey.py null  ...                                   two Vims without the plugin (noise of the test itself)
  monkey.py shrink --plugin DIR --out DIR SEED SIGNATURE
  monkey.py replay --plugin DIR --out DIR FILE.json     run a shrunk list of operations

Two Vims run in a tmux server of their own (tmux -L): one with the plugin and
one without.  Both get the same operations and have to stay the same.
"""
import argparse
import collections
import json
import multiprocessing
import os
import re
import select
import signal
import socket
import stat
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import ops as opsmod  # noqa: E402

SOCK = 'fymk%d' % os.getpid()
HANG = 15.0


def tmux(*a, check=False, inp=None):
    return subprocess.run(['tmux', '-L', SOCK, '-f', '/dev/null'] + list(a), capture_output=True, input=inp, check=check)


class Hang(Exception):
    pass


class Crash(Exception):
    pass


class Vim:
    def __init__(self, role, rundir, plugin, head, env):
        self.role, self.dir = role, os.path.join(rundir, role[0])
        os.makedirs(os.path.join(self.dir, 'work'))
        os.makedirs(os.path.join(self.dir, 'state'))
        for name, text in opsmod.FILES.items():
            with open(os.path.join(self.dir, 'work', name), 'wb') as f:
                f.write(text.encode('utf-8', 'surrogateescape'))
        self.buf, self.n, self.sent = b'', 0, 0
        self.sess = '%s%s' % (os.path.basename(rundir).replace('.', '_'), role[0])
        cwd = os.getcwd()
        os.chdir(self.dir)
        try:
            self.srv = socket.socket(socket.AF_UNIX)
            self.srv.bind('s')
            self.srv.listen(1)
        finally:
            os.chdir(cwd)
        e = {'MK_ROLE': role, 'MK_SOCK': '../s', 'MK_PLUGIN': plugin, 'MK_STATE': os.path.join(self.dir, 'state'),
             'MK_SEED': str(head['seed']), 'HOME': self.dir, 'LANG': 'en_US.UTF-8', 'LC_ALL': 'en_US.UTF-8', 'SHELL': '/bin/sh'}
        e.update(env)
        cmd = ['new-session', '-d', '-s', self.sess, '-x', str(head['size'][0]), '-y', str(head['size'][1]),
               '-c', os.path.join(self.dir, 'work')]
        for k, v in e.items():
            cmd += ['-e', '%s=%s' % (k, v)]
        vim = env.get('MK_VIM', 'vim')
        cmd += ["exec %s -Nu '%s/inner.vim' -i NONE -n '%s'" % (vim, HERE, head['file'])]
        tmux(*cmd, check=True)
        r, _, _ = select.select([self.srv], [], [], 20)
        if not r:
            raise Hang('start: ' + self.screen()[-400:])
        self.c, _ = self.srv.accept()
        hello = self.read(20)
        self.pid = hello[1][1]

    def alive(self):
        try:
            os.kill(self.pid, 0)
            return True
        except OSError:
            return False

    def read(self, timeout):
        end = time.time() + timeout
        while True:
            if b'\n' in self.buf:
                line, self.buf = self.buf.split(b'\n', 1)
                return json.loads(line.decode('utf-8', 'replace'))
            left = end - time.time()
            if left <= 0:
                raise Hang('no answer')
            r, _, _ = select.select([self.c], [], [], min(left, 1.0))
            if r:
                d = self.c.recv(1 << 20)
                if not d:
                    raise Crash('channel closed')
                self.buf += d

    def send(self, fn, *args):
        self.n += 1
        try:
            self.c.sendall((json.dumps(['call', fn, list(args), -self.n]) + '\n').encode())
        except OSError:
            raise Crash('write failed')
        return self.n

    def wait(self, n, timeout=HANG):
        while True:
            try:
                m = self.read(timeout)
            except (Hang, Crash):
                # it may just have gone
                time.sleep(0.2)
                if not self.alive():
                    raise Crash('%s: Vim has gone: %s' % (self.role, self.screen()[-300:].strip()))
                raise
            if m[0] == -n:
                return m[1]

    def call(self, fn, *args, timeout=HANG):
        return self.wait(self.send('g:' + fn, *args), timeout)

    def settle(self, limit=HANG):
        end, n, t0 = time.time() + limit, 0, time.time()
        while True:
            a = self.call('MkAck')
            if a == 'ERROR':
                a = [0, '?']
            if a[0]:
                return a[1]
            n += 1
            if a[1].startswith('r') and n > 3:      # hit-enter and the like
                self.keys('\r')
                time.sleep(0.03)
                self.keys('\x1f')
            elif time.time() - t0 > 2.0 and n > 60:
                self.keys('\x1f')
                t0 = time.time()
            if time.time() > end:
                raise Hang('%s: keys are not taken, mode %s, screen: %s' % (self.role, a[1], self.screen()[-300:]))
            time.sleep(0.004 if n < 20 else 0.03)

    def keys(self, s):
        b = s.encode('utf-8', 'surrogateescape')
        for i in range(0, len(b), 400):
            tmux('send-keys', '-t', self.sess, '-H', *['%02x' % x for x in b[i:i + 400]])

    def screen(self):
        return tmux('capture-pane', '-p', '-t', self.sess).stdout.decode('utf-8', 'replace')

    def close(self):
        try:
            os.kill(self.pid, signal.SIGKILL)
        except (OSError, AttributeError):
            pass
        tmux('kill-session', '-t', self.sess)
        for s in (getattr(self, 'c', None), self.srv):
            if s:
                s.close()


def norm_msg(m):
    m = re.sub(r'/\S*/(?=\w)', '', m)
    m = re.sub(r'\d+', 'N', m)
    return m


ERR = re.compile(r'^E\d+:|Error (detected|while|occurred|invoking)|^fuyumado|^Vim\(|^line\s+\d+:')


def flat(d, pre=''):
    out = {}
    if isinstance(d, dict):
        for k, v in d.items():
            out.update(flat(v, pre + '.' + str(k) if pre else str(k)))
    elif isinstance(d, list) and d and isinstance(d[0], (dict,)):
        for i, v in enumerate(d):
            out.update(flat(v, '%s[%d]' % (pre, i)))
        out[pre + '.len'] = len(d)
    else:
        out[pre] = d
    return out


class Run:
    def __init__(self, seed, args, head=None, ops=None, tag='', stop_at=None):
        self.seed, self.args = seed, args
        if ops is None:
            head, ops = opsmod.generate(seed, args.ops)
        self.head, self.ops = head, ops
        self.fails = collections.OrderedDict()     # signature -> detail
        self.notes = collections.Counter()
        self.perf = []
        self.done = 0
        self.stop_at = stop_at
        self.tag = tag
        self.msgs_seen = 0
        self.errs_seen = 0
        self.looks = 0
        self.checks = 0
        self.mem = []

    def fail(self, sig, detail):
        if sig not in self.fails:
            self.fails[sig] = {'op': self.i, 'ops_len': len(self.ops), 'near': self.ops[max(0, self.i - 3):self.i + 1], 'detail': detail}
            if self.args.v:
                print('  FAIL', sig, json.dumps(detail, ensure_ascii=False)[:600])

    def both(self, fn, *a, timeout=HANG):
        ns = [(v, v.send('g:' + fn, *a)) for v in self.vims]
        return [v.wait(n, timeout) for v, n in ns]

    def start(self):
        for k in range(1000):
            rd = os.path.join(self.args.out, 'runs', '%s%d-%d-%d' % (self.tag, self.seed, os.getpid(), k))
            if not os.path.exists(rd):
                break
        os.makedirs(rd)
        self.rd = rd
        env = {'MK_VIM': self.args.vim}
        self.vims = []
        for role, part in (('plugin', 'p'), ('control', 'c')):
            r = 'control' if self.args.null else role
            v = Vim.__new__(Vim)
            self.vims.append(v)
            e = dict(env)
            Vim.__init__(v, role, rd, os.path.abspath(self.args.plugin), self.head, dict(e, MK_ROLE=r))
        init = ['let g:fuyumado_%s = %s' % (k, json.dumps(v)) for k, v in self.head['cfg'].items()]
        if self.head['tgc']:
            init.append('set termguicolors')
        for cmd in init:
            self.both('MkFeedCmd', cmd)
            [v.settle() for v in self.vims]

    def do(self, op):
        k = op[0]
        if k == 'wait':
            time.sleep(op[1] / 1000.0)
        elif k == 'keys' and op[1] == 'feed':
            self.both('MkFeed', op[2])
            self.modes = [v.settle() for v in self.vims]
        elif k == 'keys':
            self.both('MkAck0')
            for v in self.vims:
                v.keys(op[2])
                v.keys('\x1f')
            self.modes = [v.settle() for v in self.vims]
        elif k == 'ex':
            self.both('MkFeedCmd', op[1])
            self.modes = [v.settle() for v in self.vims]
        elif k == 'paste':
            self.both('MkFeed', '\x1c\x0eo' if False else '\x1c\x0e')
            [v.settle() for v in self.vims]
            self.both('MkAck0')
            for v in self.vims:
                v.keys('i')
                tmux('load-buffer', '-b', v.sess, '-', inp=op[1].encode())
                tmux('paste-buffer', '-d', '-p', '-b', v.sess, '-t', v.sess)
                v.keys('\x1b')
            time.sleep(0.05)
            for v in self.vims:
                v.keys('\x1f')
            [v.settle() for v in self.vims]
        elif k == 'big':
            self.both('MkFeedCmd', 'enew! | call setline(1, map(range(1, %d), "repeat(\\" \\", v:val %% 9) .. \\"line  \\" .. v:val .. \\"  text here\\""))' % op[1])
            [v.settle() for v in self.vims]
        elif k == 'resize':
            for v in self.vims:
                tmux('resize-window', '-t', v.sess, '-x', str(op[1][0]), '-y', str(op[1][1]))
            time.sleep(0.06)
            self.both('MkAck0')
            for v in self.vims:
                v.keys('\x1f')
            [v.settle() for v in self.vims]
            want = None
            for _ in range(40):
                q = self.both('MkQuick')
                if q[0] != 'ERROR' and q[1] != 'ERROR' and q[0]['size'][2:] == q[1]['size'][2:] and want == q[0]['size']:
                    break
                want = q[0]['size'] if q[0] != 'ERROR' else None
                time.sleep(0.03)
        elif k == 'source':
            if not self.args.null:
                for v, cmd in ((self.vims[0], 'source ' + os.path.join(os.path.abspath(self.args.plugin), op[1])), (self.vims[1], 'let g:mk_dummy = 1')):
                    v.call('MkFeedCmd', cmd)
                    v.settle()
        elif k == 'notify':
            self.both('MkNotify', op[1])
        elif k == 'state':
            self.state(op[1])
        elif k == 'look':
            self.look(op[1])
        elif k == 'hold':
            self.hold()
        elif k == 'check':
            self.check(op[1])

    def state(self, kind):
        d = os.path.join(self.vims[0].dir, 'state')
        f = os.path.join(d, 'state.json')
        try:
            if kind == 'restore_dir':
                if os.path.isdir(d):
                    os.chmod(d, 0o700)
                else:
                    os.rename(d, d + '.old%d' % time.time_ns())
                    os.makedirs(d)
                if os.path.exists(f):
                    os.chmod(f, 0o600)
                return
            if kind == 'dir_is_file':
                if os.path.isdir(d):
                    os.chmod(d, 0o700)
                    os.rename(d, d + '.old%d' % time.time_ns())
                    open(d, 'w').close()
                return
            if not os.path.isdir(d):
                return
            if kind == 'readonly_dir':
                os.chmod(d, 0o500)
                return
            os.chmod(d, 0o700)
            if kind == 'readonly_file':
                open(f, 'a').close()
                os.chmod(f, 0o400)
                return
            if os.path.exists(f):
                os.chmod(f, 0o600)
            with open(f, 'wb') as h:
                h.write(opsmod.state_text(kind).encode('utf-8', 'surrogateescape'))
        except OSError:
            pass

    def look(self, tick):
        o = self.vims[0].call('MkOverlap', tick)
        if not isinstance(o, dict) or not o:
            return
        self.looks += 1
        # 0: as it is, up to one frame after the last change of the text
        pre = 'draw' if tick else 'stale'
        for k in ('text', 'gap', 'decor', 'outside'):
            if o[k + '_n']:
                cx = o['ctx']
                why = []
                if cx['thinned_now']:
                    why.append('thinned')
                if cx['tick_error']:
                    why.append('tick_error')
                for name in ('list', 'lbr', 'bri', 'rl', 'sms', 'diff'):
                    if cx[name]:
                        why.append(name)
                if cx['vts']:
                    why.append('vts')
                if cx['sbr']:
                    why.append('sbr')
                if cx['cole']:
                    why.append('cole')
                if cx['bufname'] in ('ja.txt', 'ctrl.txt', 'badutf.txt') or cx['ft'] == 'help':
                    why.append(os.path.basename(cx['bufname']) if cx['ft'] != 'help' else 'help')
                sig = '%s:%s%s' % (pre, k, '(' + '+'.join(why) + ')' if why and tick else '')
                self.notes[pre + ':' + k] += 1
                self.fail(sig, {kk: o[kk] for kk in (k, k + '_n', k + '_row', 'ctx', 'size')})
        if not (o['text_n'] or o['gap_n']):
            self.notes[pre + ':clean'] += 1

    def hold(self):
        v = self.vims[0]
        g = v.call('MkHold', 1)
        if not isinstance(g, list) or not g:
            return
        time.sleep(0.15)
        s = v.screen().split('\n')
        v.call('MkHold', 0)
        bad = []
        for r, want in enumerate(g):
            got = s[r] if r < len(s) else ''
            if any(ord(x) >= 0x1f000 or ord(x) in (0xfe0f, 0x200d, 0x200b) or 0x300 <= ord(x) < 0x370 for x in want) or len(g) < 6 or r >= len(g) - 3:
                continue
            if want.rstrip() != got.rstrip():
                bad.append([r, want.rstrip()[:200], got.rstrip()[:200]])
        self.notes['hold'] += 1
        if bad:
            self.notes['hold:differs'] += 1
            self.hold_diff = bad[:3]

    def messages(self):
        a, b = [v.call('MkMessages') for v in self.vims]
        if a == 'ERROR' or b == 'ERROR':
            return
        have = collections.Counter(norm_msg(x) for x in b[0] if ERR.search(x))
        new = []
        for x in a[0]:
            if ERR.search(x):
                m = norm_msg(x)
                if have[m] > 0:
                    have[m] -= 1
                else:
                    new.append(x)
        real = [x for x in new if not re.match(r'fuyumado: (unknown layer)', x)]
        if real:
            full = [x for x in a[0]][-40:]
            # the first error of a run of lines names it
            first = next((x for x in real if re.search(r'E\d+', x)), real[0])
            where = next((x for x in full if 'function' in x or 'fuyumado#' in x or 'callback' in x), '')
            # the innermost function
            fn = re.findall(r'((?:<SNR>\w+_|fuyumado#)[\w#]+)(?:\[(\d+)\])?', ' '.join(full))
            self.fail('message:' + norm_msg(first)[:110], {'new': real[:8], 'where': where[-400:], 'fn': fn[-3:], 'tail': full[-12:]})
        if norm_msg(a[1]) != norm_msg(b[1]) and not self.diverged:
            self.fail('errmsg:' + norm_msg(a[1])[:100], {'plugin': a[1], 'control': b[1]})
        if a[2] > 0:
            self.fail('swallowed-errors', {'Info().errors': a[2]})

    diverged = False

    def quick(self):
        q = self.both('MkQuick')
        if q[0] == 'ERROR' or q[1] == 'ERROR':
            return
        bad = [k for k in q[0] if q[0][k] != q[1][k]]
        if bad and not self.diverged:
            # a slow key or a resize on its way: look again
            for _ in range(10):
                time.sleep(0.05)
                q = self.both('MkQuick')
                bad = [k for k in q[0] if q[0][k] != q[1][k]] if 'ERROR' not in q else []
                if not bad:
                    return
            self.diverged = True
            self.fail('diverged:' + ','.join(sorted(bad)), {k: [q[0][k], q[1][k]] for k in bad})

    def check(self, how):
        self.checks += 1
        self.both('MkCalm')
        [v.settle() for v in self.vims]
        self.quick()
        i = self.vims[0].call('MkInfo')
        if isinstance(i, dict) and i.get('running') and i.get('frames'):
            self.perf.append([self.seed, i['frames'], i['total'], i['max'], i['thinned']])
        if isinstance(i, dict) and i.get('running') and not i.get('timer'):
            self.fail('running-without-timer', i)
        self.both('MkFeedCmd', 'FuyumadoStop!' if how == 'stop!' else 'FuyumadoStop')
        [v.settle() for v in self.vims]
        if how == 'stop':
            end = time.time() + 12
            while time.time() < end:
                i = self.vims[0].call('MkInfo')
                if not isinstance(i, dict) or not i.get('running'):
                    break
                time.sleep(0.05)
            else:
                self.fail('stop-never-ends', {'info': i})
                self.both('MkFeedCmd', 'FuyumadoStop!')
                [v.settle() for v in self.vims]
        self.messages()
        i = self.vims[0].call('MkInfo')
        if isinstance(i, dict) and i.get('running'):
            self.fail('still-running-after-stop', i)
            # put the state back so that the rest can be seen
            self.state('restore_dir')
            self.both('MkFeedCmd', 'FuyumadoStop!')
            [v.settle() for v in self.vims]
        s = self.both('MkSnap')
        if 'ERROR' in s:
            self.notes['snap-error'] += 1
            return
        a, b = [flat(json.loads(json.dumps(x).replace(v.dir, '<DIR>'))) for x, v in zip(s, self.vims)]
        for side in (a, b):
            for k in [k for k in side if k.startswith('info') or k.startswith('errmsg')]:
                del side[k]
        diffs = {}
        for k in set(a) | set(b):
            if a.get(k) != b.get(k):
                diffs[k] = [a.get(k), b.get(k)]
        groups = collections.defaultdict(dict)
        for k, v in diffs.items():
            if k.startswith('hl.'):
                g = 'hl'
            elif k.startswith('opt_'):
                g = 'option:' + k.split('.', 1)[1]
            else:
                g = re.sub(r'\[\d+\]', '', k)
            groups[g][k] = v
        for g, v in groups.items():
            if self.diverged and g.split('.')[0] in ('bufs', 'tabs', 'regs', 'view', 'search', 'hist', 'curtab', 'gmarks', 'qf', 'mode', 'rec') or g.startswith('option') and self.diverged:
                continue
            self.fail('left:' + g, dict(list(v.items())[:6], **{'_count': len(v)}))
        info = s[0].get('info') or {}
        for k in ('popups', 'listeners', 'types'):
            if info.get(k):
                self.fail('left:info.' + k, info)

    def run(self):
        self.i = -1
        t0 = time.time()
        try:
            self.start()
            for self.i, op in enumerate(self.ops):
                if self.args.v:
                    print(self.i, json.dumps(op, ensure_ascii=False)[:150])
                try:
                    self.do(op)
                except Hang as e:
                    # which of the two?
                    for v in self.vims:
                        try:
                            v.call('MkAck', timeout=5)
                        except (Hang, Crash):
                            pass
                    raise
                self.done += 1
                if op[0] not in ('wait', 'look', 'hold', 'check'):
                    self.quick()
                if self.stop_at and self.stop_at in self.fails:
                    break
        except Hang as e:
            self.fail('hang', {'why': str(e), 'screens': [v.screen()[-800:] for v in self.vims if hasattr(v, 'sess')]})
        except Crash as e:
            self.fail('crash', {'why': str(e)})
        finally:
            for v in self.vims:
                try:
                    v.close()
                except Exception:
                    pass
        return {'seed': self.seed, 'hostile': self.head['hostile'], 'kind': self.head.get('kind'), 'ops': self.done, 'total': len(self.ops), 'fails': self.fails,
                'notes': self.notes, 'perf': self.perf, 'looks': self.looks, 'checks': self.checks, 'sec': round(time.time() - t0, 1),
                'hold_diff': getattr(self, 'hold_diff', None), 'head': self.head}


def one(a):
    seed, args = a
    try:
        return Run(seed, args).run()
    except Exception as e:
        import traceback
        return {'seed': seed, 'fails': {'harness': {'detail': traceback.format_exc()}}, 'ops': 0, 'notes': {}, 'perf': [], 'looks': 0,
                'checks': 0, 'sec': 0, 'hold_diff': None, 'hostile': False, 'total': 0}


def shrink(seed, sig, args, head=None, ops=None, budget=70):
    if ops is None:
        head, ops = opsmod.generate(seed, args.ops)

    def fails(cand, tries=2):
        for _ in range(tries):
            r = Run(seed, args, head, cand, tag='sh', stop_at=sig).run()
            if sig in r['fails']:
                return r['fails'][sig]
        return None
    end = lambda o: o if any(x[0] == 'check' for x in o) or not sig.startswith(('left', 'message', 'errmsg', 'swallowed')) else o + [['check', 'stop!']]
    f = fails(ops, 3)
    if not f:
        return None, None, 0
    ops = ops[:f['op'] + 1]
    used, n = 0, 2
    best = f
    while len(ops) >= 2 and used < budget:
        size = max(1, len(ops) // n)
        cut = False
        for s in range(0, len(ops), size):
            cand = ops[:s] + ops[s + size:]
            if not cand:
                continue
            used += 1
            r = fails(end(cand))
            if r:
                ops, best, cut = end(cand)[:r['op'] + 1], r, True
                n = max(2, n - 1)
                break
            if used >= budget:
                break
        if not cut:
            if size == 1:
                break
            n = min(len(ops), n * 2)
    # the head as well
    for k in list(head['cfg']):
        if used >= budget + 15:
            break
        h = dict(head, cfg={a: b for a, b in head['cfg'].items() if a != k})
        used += 1
        old, head = head, h
        r = fails(ops)
        if r:
            best = r
        else:
            head = old
    return head, ops, dict(best, used=used)


def shrink_one(a):
    seed, sig, path, args = a
    try:
        head, ops, best = shrink(seed, sig, args)
    except Exception as e:
        return '%s: %r' % (sig, e)
    with open(path, 'w') as f:
        json.dump({'sig': sig, 'seed': seed, 'head': head, 'ops': ops, 'fail': best}, f, ensure_ascii=False, indent=1)
    return '%s seed %d -> %s' % (sig, seed, 'not again' if ops is None else json.dumps(ops, ensure_ascii=False)[:500])


def main():
    p = argparse.ArgumentParser()
    p.add_argument('mode', choices=['run', 'shrinkall', 'seed', 'null', 'shrink', 'replay', 'show'])
    p.add_argument('rest', nargs='*')
    p.add_argument('--plugin', default=os.path.join(HERE, '..', '..'))
    p.add_argument('--out', required=True)
    p.add_argument('--from', dest='a', type=int, default=1)
    p.add_argument('--to', dest='b', type=int, default=200)
    p.add_argument('--seeds', default='')
    p.add_argument('--jobs', type=int, default=6)
    p.add_argument('--ops', type=int, default=130)
    p.add_argument('--vim', default='vim')
    p.add_argument('--name', default='result')
    p.add_argument('-v', action='store_true')
    args = p.parse_args()
    args.null = args.mode == 'null'
    args.out = os.path.abspath(args.out)
    os.makedirs(os.path.join(args.out, 'runs'), exist_ok=True)
    tmux('new-session', '-d', '-s', 'keep', 'exec sleep 86400', check=True)
    for o in (['-g', 'status', 'off'], ['-g', 'default-terminal', 'screen-256color'], ['-g', 'escape-time', '0'], ['-g', 'window-size', 'manual'],
              ['-g', 'history-limit', '0'], ['-ga', 'terminal-overrides', ',*:Tc'], ['-s', 'set-clipboard', 'off']):
        tmux('set-option', *o)
    try:
        if args.mode in ('run', 'null'):
            seeds = [int(x) for x in args.seeds.split(',')] if args.seeds else list(range(args.a, args.b + 1))
            out, t0 = [], time.time()
            with multiprocessing.Pool(args.jobs, maxtasksperchild=4) as pool:
                for r in pool.imap_unordered(one, [(s, args) for s in seeds]):
                    out.append(r)
                    print(r['seed'], 'ops', r['ops'], '%ss' % r['sec'], 'FAIL ' + ' | '.join(r['fails']) if r['fails'] else 'ok', flush=True)
            out.sort(key=lambda r: r['seed'])
            with open(os.path.join(args.out, args.name + '.json'), 'w') as f:
                json.dump(out, f, ensure_ascii=False, indent=1)
            sigs = collections.defaultdict(list)
            for r in out:
                for s in r['fails']:
                    sigs[s].append(r['seed'])
            print('seeds %d ops %d looks %d checks %d in %.0fs' % (len(out), sum(r['ops'] for r in out), sum(r['looks'] for r in out),
                  sum(r['checks'] for r in out), time.time() - t0))
            for s, v in sorted(sigs.items(), key=lambda x: -len(x[1])):
                print('%4d  %s  %s' % (len(v), s, v[:6]))
            nt = collections.Counter()
            for r in out:
                nt.update(r['notes'])
            print(dict(nt))
        elif args.mode == 'seed':
            args.v = True
            r = Run(int(args.rest[0]), args).run()
            print(json.dumps({k: v for k, v in r.items() if k != 'head'}, ensure_ascii=False, indent=1)[:6000])
        elif args.mode == 'shrink':
            head, ops, best = shrink(int(args.rest[0]), args.rest[1], args)
            print(json.dumps({'head': head, 'ops': ops, 'fail': best, 'sig': args.rest[1]}, ensure_ascii=False))
        elif args.mode == 'shrinkall':
            # one minimal list of operations for each signature of a result
            with open(os.path.join(args.out, args.name + '.json')) as f:
                res = json.load(f)
            best = {}
            for r in res:
                for s, d in r['fails'].items():
                    if s.startswith(('stale', 'harness')) or s.count('+') > 0:
                        continue
                    k = (r['kind'] != 'plain', d.get('op', 999))
                    if s not in best or k < best[s][0]:
                        best[s] = (k, r['seed'])
            os.makedirs(os.path.join(args.out, 'min'), exist_ok=True)
            todo = []
            for s, (k, seed) in sorted(best.items()):
                f = os.path.join(args.out, 'min', re.sub(r'[^\w.+-]+', '_', s)[:90] + '.json')
                if not os.path.exists(f) and (not args.rest or re.search(args.rest[0], s)):
                    todo.append((seed, s, f, args))
            with multiprocessing.Pool(args.jobs, maxtasksperchild=1) as pool:
                for x in pool.imap_unordered(shrink_one, todo):
                    print(x, flush=True)
        elif args.mode == 'replay':
            with open(args.rest[0]) as f:
                d = json.load(f)
            r = Run(d['head']['seed'], args, d['head'], d['ops'], tag='rp').run()
            print(json.dumps(r['fails'], ensure_ascii=False, indent=1))
        elif args.mode == 'show':
            print(json.dumps(opsmod.generate(int(args.rest[0]), args.ops), ensure_ascii=False))
    finally:
        tmux('kill-server')


if __name__ == '__main__':
    main()
