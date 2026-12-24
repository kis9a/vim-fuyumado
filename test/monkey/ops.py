"""The operations of one seed.  Nothing but random.Random(seed) decides."""
import json
import random

ESC, CR, BS, TAB = '\x1b', '\r', '\x08', '\t'
CTRL = lambda c: chr(ord(c.upper()) & 0x1f)
NORMAL = CTRL('\\') + CTRL('n')

FILES = {
    'inn.go': 'package inn\n\ntype Room struct {\n\tNumber int\n\tGuest  string\n}\n\nfunc Open(n int) []Room {\n'
              '\trooms := make([]Room, n)\n\tfor i := range rooms {\n\t\trooms[i].Number = i + 1\n\t}\n\treturn rooms\n}\n'
              + ''.join('\nfunc F%d(a, b int) int { // word  gap   here\n\treturn a   +   b * %d\n}\n' % (i, i) for i in range(40)),
    'ja.txt': '冬の窓　全角の空白　あり\n\tタブ\tと　全角　mixed ascii と 混在\nがぎぐ 結合文字 é ä ố text\n'
              '絵文字 🎄 ☃️ 👨‍👩‍👧 🇯🇵 end\n' + '長い行 wide ' * 60 + '\nｱｲｳ half ﾊﾝｶｸ\n' + 'あ い う え お\n' * 30,
    'tabs.c': ''.join('\t' * (i % 5) + 'int\tv%d\t=\t%d;\t/* c */\n' % (i, i) for i in range(60)),
    'long.txt': 'word ' * 1200 + '\n' + 'x' * 5000 + '\n' + 'a b  c   d    e ' * 100 + '\nshort\n' * 20,
    'empty.txt': '',
    'ctrl.txt': 'a\x01b\x02c  tail\nnul\x7fdel  tail\nzero​width  tail\nnb sp  tail\nambi ±×÷α§ tail\n' * 10,
    'badutf.txt': 'bad utf8 \udcff\udcfe  tail here\nplain  ascii\n' * 8,
    'doc.md': '# Title\n\nSome **bold** text with a [link](http://example.invalid) here.\n\n- a\n  - b\n\n```go\nfunc x() {}\n```\n' * 12,
}
OPTS = [
    'wrap!', 'list!', 'number!', 'relativenumber!', 'foldenable!', 'linebreak!', 'breakindent!', 'cursorline!',
    'cursorcolumn!', 'hlsearch!', 'incsearch!', 'spell!', 'rightleft!', 'expandtab!', 'showcmd!', 'ruler!',
    'conceallevel=0', 'conceallevel=2', 'signcolumn=yes', 'signcolumn=no', 'cmdheight=1', 'cmdheight=3',
    'laststatus=0', 'laststatus=2', 'showtabline=2', 'showtabline=1', 'scrolloff=5', 'scrolloff=0', 'sidescroll=1',
    'tabstop=3', 'tabstop=8', 'vartabstop=4,10,2', 'vartabstop=', 'showbreak=>>\\ ', 'showbreak=', 'foldcolumn=3',
    'foldcolumn=0', 'foldmethod=indent', 'foldmethod=manual', 'listchars=eol:$,tab:>-,space:.', 'listchars=eol:$',
    'listchars=tab:>-,trail:-', 'display=uhex', 'display=lastline', 'virtualedit=all', 'virtualedit=',
    'colorcolumn=10,40', 'colorcolumn=', 'smoothscroll!', 'wildmenu!', 'lazyredraw!', 'splitbelow!', 'startofline!',
    'numberwidth=8', 'winminheight=0', 'equalalways!', 'ambiwidth=single', 'nowrapscan', 'textwidth=20', 'textwidth=0',
    'fillchars+=eob:\\ ', 'statusline=%f', 'statusline=',
]
SCHEMES = ['default', 'zaibatsu', 'blue', 'morning', 'peachpuff', 'desert', 'habamax', 'quiet', 'retrobox', 'wildcharm']
WORDS = ['abc', 'winter night', '冬の窓', 'é', '🎄', 'a\tb', '  ', 'for (;;) {', '}', '"x"', 'ｱｲｳ', 'foo bar  baz', '(', '1234567890' * 6]
MOVES = ['h', 'j', 'k', 'l', 'w', 'b', 'e', '0', '$', '^', 'gg', 'G', '}', '{', '%', 'zt', 'zb', 'zz', CTRL('d'), CTRL('u'),
         CTRL('f'), CTRL('b'), CTRL('e'), CTRL('y'), 'fa', 'ta', ';', ',', '*', '#', 'n', 'N', 'H', 'M', 'L', 'ma', "'a",
         '``', 'mZ', CTRL('o'), 'zl', 'zh', 'zL', 'zH', '10j', '20k', 'gj', 'gk', 'gm', 'ge', '3w', 'zs', 'ze']
EDITS = ['x', 'X', 'dd', 'yy', 'p', 'P', 'J', 'D', '~', '.', 'u', CTRL('r'), 'yiw', 'diw', '>>', '<<', 'guiw', 'gUiw', 'xp',
         'ddp', 'dG', 'dgg', 'yyp', '5dd', '"ayy', '"ap', '"Ayy', 'rz', 'r\r', 'cwnew' + ESC, 'ohi' + ESC, 'Otop' + ESC,
         'A end' + ESC, 'Istart ' + ESC, 'R12' + ESC, '5ix' + ESC, CTRL('a'), CTRL('x'), 'gqq', '==', 'U', '3J', 'ylp',
         'zf2j', 'zo', 'zc', 'zR', 'zM', 'zd', 'za', 'u', 'u', CTRL('r'), 'U', 'g-', 'g+']
PLUGIN_CMDS = ['Fuyumado', 'Fuyumado', 'Fuyumado', 'FuyumadoStop', 'FuyumadoStop', 'FuyumadoStop!', 'Fuyumado|FuyumadoStop',
               'Fuyumado|FuyumadoStop|Fuyumado', 'FuyumadoStop!|Fuyumado', 'Fuyumado|FuyumadoStop!', 'Fuyumado|Fuyumado',
               'FuyumadoStop|FuyumadoStop', 'FuyumadoStop|FuyumadoStop!', 'Fuyumado|FuyumadoStop|FuyumadoStop|Fuyumado|FuyumadoStop!|Fuyumado',
               'silent FuyumadoStats']
BADVALS = ['"x"', '-1', '0', '[]', '{}', '1.0e9', 'v:null', '99999999', '""', '[1,2]', 'v:true', '"#zzzzzz"', '-1.0e9',
           '["a","b","c"]', '0.0/0.0', '[-1,"x"]', 'function("tr")']
CFG = ['layers', 'meteor', 'meteor_interval', 'snow_density', 'snow_speed', 'snow_colors', 'snow_drift_bg', 'room_items',
       'tempo', 'room_hold_sec', 'idle_sec', 'away_sec', 'back_sec', 'intro', 'outro', 'intro_scale', 'interval_ms',
       'frame_budget_ms', 'night_bg', 'room_log_sec']


def state_text(kind):
    room = {'version': 4, 'ornaments': 0, 'logs': 3, 'dims': [22, 80], 'phase': 'hold', 'phase_t': 1.0, 'phase_len': 50.0,
            'cycle': 1, 'release_from': 'left', 'motifs': [{'kind': 'tree', 'box': [0, 0, 10, 10]}],
            'slots': [[5, 5, '#ffffff', '*', 1, 'bulb', 0, 0.1, 0]], 'parts': [[5, 5, 'drift', '#ffffff', '*', 1, 0, 1]]}
    d = {'version': 1, 'saved_at': 4102444800, 'layers': {'snow': {'version': 7, 'drift': [1.0] * 80, 'shape': [1, 2, 3],
         'at': 4102444800}, 'room': room, 'stars': {}}}
    if kind == 'empty':
        return ''
    if kind == 'garbage':
        return '\x00\xff{{{"layers": '
    if kind == 'list':
        return '[1,2,3]'
    if kind == 'layers_list':
        return '{"layers": [1]}'
    if kind == 'layers_str':
        return '{"layers": {"snow": "x", "room": 3, "stars": null}}'
    if kind == 'future':
        return json.dumps(d)
    if kind == 'othersize':
        room['dims'] = [5, 7]
        return json.dumps(d)
    if kind == 'badslots':
        room['slots'] = [[5, 5, '#ffffff', '*', 1, 'bulb', 99, 0.1, 99]]
        room['parts'] = [[5, 5, 'drift', '#ffffff', '*', 1, 7, 1]]
        return json.dumps(d)
    if kind == 'badphase':
        room['phase'], room['phase_len'] = 'nosuch', 0
        return json.dumps(d)
    if kind == 'badtypes':
        room['phase'], room['release_from'], room['slots'], room['cycle'] = 3, {}, 'x', 'y'
        return json.dumps(d)
    if kind == 'badshape':
        d['layers']['snow']['shape'] = ['a', 'b', 'c']
        d['layers']['snow']['at'] = 'x'
        d['layers']['snow']['drift'] = [1, 'x', None]
        return json.dumps(d)
    if kind == 'emptycolor':
        room['parts'] = [[5, 5, 'drift', '', '', 1, -1, 1], [6, 6, 'drift', 'nocolor', 'あ', 1, -1, 1], [7, 7, 'x', 'red\nx', '\n', 1, -1, 1]]
        return json.dumps(d)
    if kind == 'version_str':
        room['version'] = 'x'
        return json.dumps(d)
    return json.dumps(d)


STATES = ['empty', 'garbage', 'list', 'layers_list', 'layers_str', 'future', 'othersize', 'badslots', 'badphase', 'badtypes',
          'badshape', 'emptycolor', 'version_str', 'readonly_dir', 'readonly_file', 'dir_is_file', 'restore_dir']


def generate(seed, n=130, hostile=None):
    R = random.Random(seed)
    if hostile is None:
        hostile = seed % 5 == 0
    # sourcing the autoload scripts again while it runs is a kind of its own
    resource = seed % 5 == 1
    c = R.choice
    ops = []

    def typed(k):
        ops.append(['keys', c(['feed', 'feed', 'feed', 'pty']), k])

    def ex(s):
        if R.random() < 0.5:
            ops.append(['ex', s])
        else:
            ops.append(['keys', 'feed', NORMAL + ':' + s + CR])

    # the start: how big, which file, how fast
    cfg = {'interval_ms': c([20, 40, 120]), 'tempo': c([1.0, 10, 200]), 'idle_sec': c([0, 0.2, 30]), 'away_sec': c([1, 300]),
           'back_sec': c([0.1, 3]), 'intro_scale': c([0.02, 0.1, 0.1, 1.0]), 'room_hold_sec': c([0, 1]),
           'meteor_interval': c([[60, 120], [0.1, 0.2]]), 'snow_density': c([1.0, 1.0, 3.0]), 'snow_drift_bg': c([0, 0, 1])}
    if R.random() < 0.2:
        cfg['layers'] = c([['sky', 'stars', 'snow', 'lights', 'frost', 'footprints', 'room'], ['snow'], ['room'], ['sky', 'frost']])
    head = {'seed': seed, 'hostile': hostile, 'kind': 'hostile' if hostile else 'source' if resource else 'plain', 'size': c([[80, 24], [80, 24], [120, 40], [200, 50], [40, 10]]),
            'cfg': cfg, 'file': c(list(FILES)), 'tgc': c([0, 1, 1])}

    def act():
        x = R.random()
        if x < 0.20:
            s = c(PLUGIN_CMDS)
            ops.append([c(['ex', 'ex', 'typed']), s])
            if ops[-1][0] == 'typed':
                ops[-1] = ['keys', c(['feed', 'pty']), NORMAL + ':' + s + CR]
        elif x < 0.30:
            for _ in range(R.randint(1, 4)):
                typed(c(MOVES))
        elif x < 0.42:
            typed(c(EDITS))
        elif x < 0.48:
            typed(c('iaoIAO') + c(WORDS) + c(['', CR, TAB, ' ']) + c(WORDS) + ESC)
        elif x < 0.50:
            ops.append(['paste', c(WORDS) + ' ' + '\n'.join(c(WORDS) for _ in range(R.randint(5, 300)))])
        elif x < 0.52:
            ex(c(['%d', '%d', '$d', '1,3d', '%s/a/b/ge', 'g/x/d', '%norm Ax', 'sort', 'undo 0', '%>', 'retab', '1m$', '%j', 'redo', 'earlier 5', 'later 3']))
        elif x < 0.57:
            ops.append(['ex', c(['edit!', 'edit', 'confirm! edit', 'buffer']) and 'edit ' + c(list(FILES))] if R.random() < 0.8 else ['ex', c(['enew', 'edit!', 'bnext', 'bprev', 'buffer #', 'bwipe!', 'bdelete!', 'file renamed.txt'])])
        elif x < 0.63:
            ex(c(['split', 'vsplit', 'tabnew', 'close', 'only', 'tabclose', 'tabonly', 'new', 'vnew', 'wincmd w', 'wincmd W', 'wincmd p',
                  'wincmd J', 'wincmd H', 'wincmd r', 'wincmd T', 'tabnext', 'tabprev', '5wincmd _', 'resize 1', 'resize', 'vertical resize 3',
                  'vertical resize 1', 'wincmd =', 'botright 3split', 'topleft 10vsplit', 'wincmd |', 'wincmd _', 'wincmd o']))
        elif x < 0.68:
            ops.append(['resize', c([[80, 24], [1, 1], [12, 2], [20, 5], [300, 60], [320, 20], [40, 100], [80, 3], [13, 40], [100, 30], [200, 50]])])
        elif x < 0.72:
            ex(c(['colorscheme ' + c(SCHEMES), 'set background=dark', 'set background=light', 'set termguicolors!', 'syntax off',
                  'syntax on', 'highlight clear', 'highlight Normal guifg=#111111 guibg=#eeeeee ctermbg=7', 'highlight Comment guifg=#00ff00',
                  'syntax enable', 'syntax reset']))
        elif x < 0.80:
            ex('set ' + c(OPTS))
        elif x < 0.83:
            typed(c(['v', 'V', CTRL('v'), 'vjj', 'Vjj', CTRL('v') + 'jl', 'viw', 'ggVG', 'gv', 'gh']))
            if R.random() < 0.7:
                typed(c(['y', 'd', ESC, '>', 'o', 'U', 'J', 'x', 'rq', 'cX' + ESC]))
        elif x < 0.85:
            typed(c(['iabc', 'a', 'A x', 'i' + CTRL('n'), 'i' + CTRL('p'), 'o' + CTRL('x') + CTRL('l'), 'ire' + CTRL('n') + CTRL('n'), 'i' + CTRL('r') + '"', 'i' + CTRL('v') + '065', 'i' + CTRL('k') + 'a:']))
            if R.random() < 0.6:
                typed(c([ESC, CTRL('n'), CTRL('e'), 'xyz', CR, CTRL('w'), CTRL('u'), CTRL('o') + 'j']))
        elif x < 0.88:
            typed(c([':', ':set', '/ret', '?a', ':s/a/b', '/\\v(', ':e ' + TAB, ':h fol' + TAB, '/ro' + CR, '?re' + CR, ':echo 1' + CR, '/nosuchword' + CR, ':nosuchcmd' + CR, '=' , '"ap']).replace('=', 'i' + CTRL('r') + '=1+1'))
            if R.random() < 0.6:
                typed(c([ESC, CR, BS, 'x', CTRL('u'), CTRL('g'), CTRL('r') + CTRL('w')]))
        elif x < 0.90:
            typed(c(['qa', 'q', 'qb', '@a', '@@', '2@a', 'qaddq', 'qbixy' + ESC + 'jq']))
        elif x < 0.915:
            ex(c(['terminal cat', 'vertical terminal cat', 'terminal ++curwin cat']))
        elif x < 0.93:
            ex(c(['vimgrep /return/j *.go | copen', 'copen', 'cclose', 'cnext', 'lopen', 'cexpr ["a:1:x","b:2:y"]', 'lvimgrep /a/j %', 'cfirst', 'colder']))
        elif x < 0.94:
            ex(c(['help motion.txt', 'help folding', 'helpclose', 'help options', 'Explore', 'messages', 'marks', 'registers a', 'changes'][0:4] + ['view inn.go']))
        elif x < 0.95:
            ex(c(['diffthis', 'windo diffthis', 'diffoff!', 'vert diffsplit tabs.c', 'diffupdate', 'windo diffoff']))
        elif x < 0.96:
            typed(c(['q:', 'q/', 'q:kk', 'q:' + CR, ':echo' + CTRL('f'), 'q:iset' + ESC]))
            if R.random() < 0.5:
                typed(c([':if getcmdwintype() != ""|quit|endif' + CR, CR, 'k', 'ix' + ESC]))
        elif x < 0.966:
            ops.append(['big', c([10000, 100000])])
        elif x < 0.975:
            ops.append(['ex', c(['write', 'write', 'silent! write!', 'wall', 'update'])])
        elif x < 0.98:
            ops.append(['source', 'plugin/fuyumado.vim' if not resource else c(['plugin/fuyumado.vim', 'autoload/fuyumado.vim', 'autoload/fuyumado/snow.vim', 'autoload/fuyumado/room.vim', 'autoload/fuyumado/stars.vim'])])
        elif x < 0.99:
            ops.append(['notify', c([1, 5, 50])])
        else:
            ops.append(['wait', c([30, 150, 400])])
        if hostile and R.random() < 0.12:
            if R.random() < 0.55:
                k = c(CFG)
                ops.append(['ex', 'let g:fuyumado_%s = %s' % (k, c(BADVALS))] if R.random() < 0.75 else ['ex', 'unlet! g:fuyumado_' + k])
                # a whole turn with it
                ops.append(['ex', c(['FuyumadoStop!|Fuyumado', 'Fuyumado', 'FuyumadoStop|Fuyumado'])])
            else:
                ops.append(['state', c(STATES)])
                ops.append(['ex', c(['FuyumadoStop!|Fuyumado', 'Fuyumado', 'FuyumadoStop!'])])

    ops.append(['ex', 'Fuyumado'])
    ck = 0
    while len(ops) < n:
        act()
        if R.random() < 0.25:
            ops.append(['wait', c([0, 20, 60, 150])])
        if R.random() < 0.10:
            ops.append(['look', c([0, 1, 1])])
        if len(ops) // 30 > ck:
            ck = len(ops) // 30
            ops.append(['check', c(['stop!', 'stop', 'stop!'])])
            ops.append(['ex', 'Fuyumado'])
    ops.append(['look', 1])
    ops.append(['hold'])
    ops.append(['check', 'stop!'])
    return head, ops
