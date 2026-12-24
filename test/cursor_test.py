#!/usr/bin/env python3
"""The cursor, counted in a pty: cursor_test.py VIM DIR"""
import fcntl
import json
import os
import pty
import re
import select
import signal
import struct
import subprocess
import sys
import termios
import time

ROOT = os.environ.get('FUYUMADO_ROOT') or os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VIM, TMP = sys.argv[1], sys.argv[2]
failed = 0


def check(name, ok, *detail):
    global failed
    failed += not ok
    print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else '  ' + repr(detail)))


class Terminal:
    def __init__(self, opts='', env=None):
        self.pid, self.fd = pty.fork()
        if self.pid == 0:
            os.environ.update(dict({'TERM': 'xterm-256color', 'LC_ALL': 'en_US.UTF-8'}, **(env or {})))
            for k in ('TMUX', 'STY'):
                os.environ.pop(k, None)
            if 'TERM_PROGRAM' not in (env or {}):
                os.environ.pop('TERM_PROGRAM', None)
            os.execvp(VIM, [VIM, '-Nu', 'NONE', '-i', 'NONE', '-n', '--cmd',
                            'set rtp^=%s tgc nomore t_RV= t_u7= encoding=utf-8 ttimeout ttimeoutlen=20 | let g:fuyumado_state_dir="%s" | %s' % (ROOT, TMP + '/state', opts or 'let x = 1'),
                            '-c', 'runtime plugin/fuyumado.vim', '-c', 'call setline(1, ["func main() {", "  let x = 1", "}"])'])
        fcntl.ioctl(self.fd, termios.TIOCSWINSZ, struct.pack('HHHH', 35, 120, 0, 0))
        self.seen = b''
        self.read(1.5)

    def read(self, sec):
        out, end = b'', time.time() + sec
        while time.time() < end:
            if select.select([self.fd], [], [], 0.05)[0]:
                try:
                    out += os.read(self.fd, 65536)
                except OSError:
                    break
        self.seen += out
        return out

    def keys(self, text, sec=0.5):
        os.write(self.fd, text.encode())
        return self.read(sec)

    def visible(self):
        """Is the cursor shown, and no update open, at the end of all this?"""
        # (not in the middle of a frame)
        for i in range(50):
            if not self.read(0.05):
                break
        hide, show = self.seen.rfind(b'\x1b[?25l'), self.seen.rfind(b'\x1b[?25h')
        a, b = self.seen.rfind(b'\x1b[?2026h'), self.seen.rfind(b'\x1b[?2026l')
        return hide <= show and a <= b

    def shown(self):
        return self.seen.rfind(b'\x1b[?25l') <= self.seen.rfind(b'\x1b[?25h')

    def codes(self):
        path = TMP + '/codes'
        if os.path.exists(path):
            os.remove(path)
        self.keys(':call writefile([json_encode([&t_vi, &t_ve, &t_te])], "%s")\r' % path)
        with open(path) as f:
            return json.load(f)

    def close(self):
        os.kill(self.pid, signal.SIGKILL)
        os.waitpid(self.pid, 0)
        os.close(self.fd)


def count(data, code):
    return len(re.findall(code, data))


def main():
    if len(sys.argv) > 3:
        one(int(sys.argv[3]))
        sys.exit(failed > 0)
    # each way in a process of its own, at the same time
    jobs = []
    for i in range(len(WAYS)):
        os.makedirs('%s/%d' % (TMP, i))
        jobs.append(subprocess.Popen([sys.executable, os.path.abspath(__file__), VIM, '%s/%d' % (TMP, i), str(i)], stdout=subprocess.PIPE, text=True))
    bad = 0
    for j in jobs:
        print(j.communicate()[0], end='')
        bad += j.returncode != 0
    sys.exit(bad > 0)


WAYS = [('default', '', {}, 'mark'), ('mark in iTerm2', 'let g:fuyumado_cursor = "mark"', {'TERM_PROGRAM': 'iTerm.app'}, 'mark'), ('default in iTerm2', '', {'TERM_PROGRAM': 'iTerm.app'}, 'sync'),
        ('sync', 'let g:fuyumado_cursor = "sync"', {}, 'sync'), ('still', 'let g:fuyumado_cursor = "still"', {}, 'still'),
        ('hide', 'let g:fuyumado_cursor = "hide"', {'TERM_PROGRAM': 'iTerm.app'}, 'hide')]


def one(i):
    plain = Terminal()
    before = plain.codes()
    idle = plain.read(2)
    check('without points nothing is drawn', count(idle, rb'\x1b\[\?25l') == 0)
    plain.close()
    for name, opts, env, way in WAYS[i:i + 1]:
        t = Terminal(opts, env)
        t.keys(':Fuyumado\r', 2)
        data = t.read(4)
        if way == 'mark':
            marked(name, t, data)
            stopped(name, t, before, True)
            leave(name, opts, env)
            continue
        n = [count(data, x) for x in (rb'\x1b\[\?25l', rb'\x1b\[\?25h', rb'\x1b\[\?2026h', rb'\x1b\[\?2026l')]
        print('note %s: hide %.1f/s, show %.1f/s, synchronized %.1f/s' % (name, n[0] / 4, n[1] / 4, n[2] / 4))
        if way == 'hide':
            check(name + ': as Vim does it', n[0] > 8 and n[2] == 0, n)
        else:
            check(name + ': never hidden', n[0] == 0 and n[1] == 0, n)
            check(name + ': updates are closed', (n[2] > 8 and abs(n[2] - n[3]) <= 1) if way == 'sync' else n[2] == 0, n)
        for what, keys in (('insert and back', 'ihello\x1b'), ('the command line', ':echo 1\r'), ('a shell command', ':!true\r\r'),
                           ('a terminal', ':terminal ++close true\r'), ('another buffer', ':enew!\r'), ('the scripts again', ':runtime! autoload/fuyumado/cursor.vim\r')):
            t.keys(keys, 0.9)
            check('%s: the cursor shows after %s' % (name, what), t.visible())
        stopped(name, t, before, False)
        leave(name, opts, env)


def marked(name, t, data):
    """The way with the mark: hidden while the keys rest, and shown for a key."""
    n = [count(data, x) for x in (rb'\x1b\[\?25l', rb'\x1b\[\?25h', rb'\x1b\[\?2026h')]
    print('note %s: hide %.1f/s, show %.1f/s at rest, %.0f bytes/s' % (name, n[0] / 4, n[1] / 4, len(data) / 4))
    check(name + ': at rest it is not hidden and shown again and again', n[0] <= 1 and n[1] <= 1 and n[2] == 0, n)
    check(name + ': at rest it is hidden', not t.shown())
    for what, key, stays, back in (
            ('a motion', 'j', False, ''), ('an operator', 'd', True, '\x1b'), ('a count', '3', True, '\x1b'), ('f', 'f', True, '\x1b'),
            ('Insert mode', 'i', True, '\x1b'), ('Replace mode', 'R', True, '\x1b'), ('Visual mode', 'v', True, '\x1b'),
            ('the command line', ':', True, '\x1b'), ('a search', '/', True, '\x1b'), ('the hit-enter prompt', ':echo "a\\nb\\nc"\r', True, '\r'),
            ('getchar()', ':call getchar()\r', True, 'x'), ('input()', ':call input("?")\r', True, '\r'),
            ('a window', ':new\r', False, ''), ('another window', '\x17w', False, ''), ('a terminal', ':terminal\r', True, 'exit\r'),
            ('a shell command', ':!true\r', True, '\r')):
        t.keys('', 1.2)
        check('%s: hidden before %s' % (name, what), not t.shown())
        t.keys(key, 0.35)
        check('%s: shown at once for %s' % (name, what), t.shown())
        t.keys('', 1.2)
        check('%s: %s, with %s' % (name, 'stays' if stays else 'hidden again', what), t.shown() == stays)
        if back:
            t.keys(back, 0.3)
            check('%s: shown after %s' % (name, what), t.shown())
    t.keys(':only!\r:enew!\r', 0.3)
    t.keys('', 1.2)
    # the focus goes to another pane, and comes back
    t.keys('\x1b[O', 1.2)
    check(name + ': shown without the focus', t.shown())
    t.keys('\x1b[I', 1.2)
    check(name + ': hidden again with the focus', not t.shown())


def stopped(name, t, before, mark):
    for cmd in (':FuyumadoStop!\r', ':Fuyumado\r', ':FuyumadoStop!\r'):
        t.keys(cmd, 1.0)
    check(name + ': the codes are back after the stop', t.codes() == before, t.codes(), before)
    check(name + ': the cursor shows after the stop', t.visible())
    t.keys(':Fuyumado\r', 0.8)
    t.keys(':set t_vi=x t_ve=y\r', 1.2)
    t.keys(':FuyumadoStop!\r')
    check(name + ': what the user sets meanwhile stays', t.codes()[:2] == ['x', 'y'], t.codes())
    t.close()


def leave(name, opts, env):
    """Leaving Vim in the middle."""
    for what, end in (('after :qa!', lambda t: t.keys(':qa!\r', 1.0)), ('after SIGTERM', lambda t: (os.kill(t.pid, signal.SIGTERM), t.read(1.0)))):
        t = Terminal(opts, env)
        t.keys(':Fuyumado\r', 2.0)
        end(t)
        check('%s: the cursor shows %s' % (name, what), t.shown(), t.seen[-200:])
        os.close(t.fd)
        os.waitpid(t.pid, 0)


main()
