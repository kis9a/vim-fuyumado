#!/usr/bin/env python3
"""Points over text, one condition at a time: file x option x layer.  matrix.py --plugin DIR --out DIR"""
import argparse, json, multiprocessing, os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import monkey
COND = [
    ('plain', 'inn.go', []), ('tabs', 'tabs.c', []), ('wrapped', 'long.txt', []), ('nowrap', 'long.txt', ['set nowrap', 'normal! 60zl']),
    ('ja (wide, combining, emoji)', 'ja.txt', []), ('ja nowrap', 'ja.txt', ['set nowrap']), ('control and zero width chars', 'ctrl.txt', []), ('bad utf-8', 'badutf.txt', []),
    ('number', 'inn.go', ['set number relativenumber']), ('list (tab: ^I)', 'tabs.c', ['set list listchars=eol:$']),
    ('list (tab:>-)', 'tabs.c', ['set list listchars=tab:>-,eol:$']), ('list space/trail', 'inn.go', ['set list listchars=tab:>-,space:.,trail:-']),
    ('vartabstop', 'tabs.c', ['set vartabstop=4,10,2']), ('linebreak', 'long.txt', ['set linebreak']), ('breakindent', 'tabs.c', ['set breakindent', 'vertical resize 30', 'vsplit']),
    ('showbreak', 'long.txt', ['set showbreak=>>\\ ']), ('smoothscroll', 'long.txt', ['set smoothscroll', 'execute "normal! 3\\<C-e>"']),
    ('conceal', 'doc.md', ['set conceallevel=2 concealcursor=nvi']), ('rightleft', 'inn.go', ['set rightleft']), ('diff filler', 'inn.go', ['vert diffsplit tabs.c']),
    ('folds closed before', 'inn.go', ['set foldmethod=indent']), ('foldcolumn', 'inn.go', ['set foldcolumn=4 signcolumn=yes']),
    ('virtual text', 'inn.go', ['call prop_type_add("vt", {})', 'call prop_add(3, 6, {"type": "vt", "text": "<inlay hint>"})', 'call prop_add(8, 0, {"type": "vt", "text": "after the end", "text_align": "right"})', 'call prop_add(1, 0, {"type": "vt", "text": "above", "text_align": "above"})', 'call prop_add(10, 0, {"type": "vt", "text": "below", "text_align": "below"})']),
    ('winbar/statusline 2 windows', 'inn.go', ['split', 'vsplit']), ('display=uhex', 'ctrl.txt', ['set display=uhex']), ('ambiwidth double', 'ctrl.txt', ['set ambiwidth=double']),
    ('help', 'inn.go', ['help motion.txt', 'normal! 40j']), ('quickfix', 'inn.go', ['vimgrep /return/j *.go', 'copen']), ('terminal window', 'inn.go', ['split', 'terminal ++curwin cat']),
    ('lastline @@@', 'long.txt', ['resize 10', 'split', 'set display=']), ('1 row', 'inn.go', ['split', 'resize 1']),
    ('very long line, cursor inside', 'long.txt', ['resize 3', 'split', 'normal! 2G2000|']),
    # changed while it runs
    ('LIVE fold', 'inn.go', [], ['normal! gg', 'execute "normal! zf10j"']), ('LIVE unfold', 'inn.go', ['set foldmethod=indent'], ['normal! zR']),
    ('LIVE list', 'tabs.c', [], ['set list listchars=tab:>-,eol:$']), ('LIVE list ^I', 'tabs.c', [], ['set list listchars=eol:$']), ('LIVE number', 'inn.go', [], ['set number']),
    ('LIVE linebreak', 'long.txt', [], ['set linebreak']), ('LIVE conceal', 'doc.md', [], ['set conceallevel=2 concealcursor=nvi']),
    ('LIVE foldenable', 'inn.go', ['set foldmethod=indent'], ['set nofoldenable']), ('LIVE vartabstop', 'tabs.c', [], ['set vartabstop=4,10,2']),
    ('LIVE tabpage', 'inn.go', [], ['tabnew inn.go']), ('LIVE split', 'inn.go', [], ['split']), ('LIVE scroll', 'inn.go', [], ['execute "normal! 20\\<C-e>"']),
    ('LIVE showtabline', 'inn.go', [], ['set showtabline=2']), ('LIVE winbar resize', 'inn.go', [], ['vsplit', 'wincmd x', 'vertical resize 20']),
]


def one(a):
    (name, file, pre, live), layer, args = a
    head = {'seed': 7, 'hostile': False, 'kind': 'matrix', 'size': [100, 30], 'file': file, 'tgc': 1,
            'cfg': {'layers': layer, 'snow_density': 3.0 if layer == ['snow'] else 1.0, 'tempo': 30, 'idle_sec': 0.1, 'interval_ms': 20, 'frame_budget_ms': 1000, 'intro': 0,
                    'meteor_interval': [0.1, 0.2]}}
    ops = [['ex', c] for c in pre] + [['ex', 'Fuyumado'], ['wait', args.wait]] + [['ex', c] for c in live] + [['wait', 300]]
    r = monkey.Run(7, args, head, ops, tag='mx')
    n = {'text': 0, 'gap': 0, 'decor': 0, 'outside': 0}
    ex = {}
    looks = 0
    r.i = 0
    try:
        r.start()
        r.vims[1].close()
        r.vims = r.vims[:1]
        for op in ops:
            r.do(op)
        for k in range(args.looks):
            time.sleep(0.15)
            o = r.vims[0].call('MkOverlap', 1)
            if isinstance(o, dict) and o:
                looks += 1
                for x in n:
                    n[x] += o[x + '_n']
                    if o[x + '_n'] and x not in ex:
                        c = o[x][0]
                        ex[x] = [o[x + '_row'][0][max(0, c[1] - 20):c[1] + 20], o[x + '_row'][1][max(0, c[1] - 20):c[1] + 20]]
        m = r.vims[0].call('MkMessages')
        err = [x for x in m[0] if x.startswith(('E', 'fuyumado'))][:1]
    except (monkey.Hang, monkey.Crash) as e:
        err = [repr(e)[:80]]
    finally:
        for v in r.vims:
            v.close()
    return name, '+'.join(layer), looks, n, ex, err


if __name__ == '__main__':
    p = argparse.ArgumentParser()
    p.add_argument('--plugin', required=True); p.add_argument('--out', required=True); p.add_argument('--jobs', type=int, default=5); p.add_argument('--only', default=''); p.add_argument('--wait', type=int, default=1500); p.add_argument('--looks', type=int, default=12); p.add_argument('--layers', default='snow,room,stars')
    args = p.parse_args()
    args.out = os.path.abspath(args.out); args.v = False; args.null = False; args.vim = 'vim'; args.ops = 0
    os.makedirs(os.path.join(args.out, 'runs'), exist_ok=True)
    monkey.SOCK = 'fymx%d' % os.getpid()
    monkey.tmux('new-session', '-d', '-s', 'keep', 'exec sleep 86400')
    for o in (['-g', 'status', 'off'], ['-g', 'default-terminal', 'screen-256color'], ['-g', 'window-size', 'manual'], ['-ga', 'terminal-overrides', ',*:Tc'], ['-s', 'set-clipboard', 'off']):
        monkey.tmux('set-option', *o)
    todo = [((c + ([],))[:4], l, args) for c in COND if args.only in c[0] for l in [[x] for x in args.layers.split(',')]]
    res = []
    with multiprocessing.Pool(args.jobs, maxtasksperchild=1) as pool:
        for x in pool.imap(one, todo):
            res.append(x)
            print('%-30s %-6s looks %2d  text %4d gap %4d decor %4d outside %3d %s %s' % (x[0], x[1], x[2], x[3]['text'], x[3]['gap'], x[3]['decor'], x[3]['outside'], x[5], json.dumps(x[4].get('text') or x[4].get('outside') or '', ensure_ascii=False)), flush=True)
    json.dump(res, open(os.path.join(args.out, 'matrix.json'), 'w'), ensure_ascii=False, indent=1)
    monkey.tmux('kill-server')
