#!/usr/bin/env python3
"""Does the monkey see a broken plugin?  mutants.py --plugin DIR --out DIR --seeds 2,3,4
Breaks copies of the plugin one way each, and runs the same seeds on each."""
import argparse, json, os, shutil, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
C = 'autoload/fuyumado.vim'
OVERLAY = 'autoload/fuyumado/overlay.vim'
TICK = "  var ms = util.Elapsed(start)\n  stats.frames += 1\n"
SCREEN = 'autoload/fuyumado/screen.vim'
SPAN = "      till > 0 ? till + 1 : &list && left > 0 ? 1 : 0]\n"
REMOVE = "    autocmd! fuyumado\n    augroup! fuyumado\n"
MUT = {
    # name: (file, old, new, a piece of the signature that has to show up)
    'popup-not-closed': (OVERLAY, "    popup_close(id)\n", "    popup_hide(id)\n", 'left:popups'),
    'prop-type-left': (OVERLAY, "      prop_type_delete(name)\n", "\n", 'left:proptypes'),
    'timer-left': (C, "      timer_stop(timer)\n      timer = -1\n", "      timer = -1\n", 'left:timers'),
    'autocmd-left': (C, REMOVE, "\n", 'left:autocmds'),
    'augroup-left': (C, REMOVE, "    autocmd! fuyumado\n", 'left:augroups'),
    'colors-left': (C, "  Try('colors', color.EndNight)\n", "\n", 'left:hl'),
    'open-everywhere': (SCREEN, SPAN, "      0]\n", 'draw:'),
    'span-too-short': (SCREEN, SPAN, "      max([0, till - 6])]\n", 'draw:'),
    'option-touched': (C, TICK, "  &sidescrolloff = 3\n" + TICK, 'left:option'),
    'register-touched': (C, TICK, "  setreg('k', 'x')\n" + TICK, 'left:regs.k'),
    'search-touched': (C, TICK, "  @/ = 'fuyu'\n" + TICK, 'left:search'),
    'cursor-moved': (C, TICK, "  if frame == 12 | setpos('.', [0, line('$'), 1, 0]) | endif\n" + TICK, 'diverged'),
    'buffer-changed': (C, TICK, "  if frame == 12 && &modifiable | append(line('$'), 'x') | endif\n" + TICK, 'diverged'),
    'undo-touched': (C, TICK, "  if frame % 9 == 3 && &modifiable && mode() == 'n' && !&readonly | var ul = getline(1) | setline(1, ul .. 'x') | setline(1, ul) | endif\n" + TICK, 'diverged'),
    'mark-touched': (C, TICK, "  if frame == 3 | setpos(\"'k\", [0, 1, 1, 0]) | endif\n" + TICK, 'left:bufs.marks'),
    'var-left': (C, TICK, "  b:winter = 1\n  g:winter = 1\n" + TICK, 'left:gvars'),
    'error': (C, TICK, "  if frame == 20 | throw 'E99999: snow' | endif\n" + TICK, 'message'),
    'hang': (C, TICK, "  if frame == 15\n    while true\n      sleep 100m\n    endwhile\n  endif\n" + TICK, 'hang'),
    'crash': (C, TICK, "  if frame == 15 | system('kill -9 ' .. getpid()) | endif\n" + TICK, 'crash'),
    'never-stops': (C, "  outro_t += dt * outro_dir\n", "\n", 'stop-never-ends'),
}


def main():
    p = argparse.ArgumentParser()
    p.add_argument('--plugin', required=True); p.add_argument('--out', required=True)
    p.add_argument('--seeds', required=True); p.add_argument('--jobs', default='6'); p.add_argument('--only', default='')
    a = p.parse_args()
    out = os.path.abspath(a.out); os.makedirs(out, exist_ok=True)

    def run(name, plugin):
        subprocess.run([sys.executable, os.path.join(HERE, 'monkey.py'), 'run', '--plugin', plugin, '--out', out, '--seeds', a.seeds,
                        '--jobs', a.jobs, '--name', name], stdout=subprocess.DEVNULL)
        with open(os.path.join(out, name + '.json')) as f:
            return {(r['seed'], s) for r in json.load(f) for s in r['fails']}
    base = run('base', os.path.abspath(a.plugin)) | run('base', os.path.abspath(a.plugin))
    print('base:', sorted({s for _, s in base}), flush=True)
    missed = 0
    for name, (path, old, new, want) in MUT.items():
        if a.only and a.only != name:
            continue
        d = os.path.join(out, 'plugin-' + name)
        if not os.path.exists(d):
            shutil.copytree(a.plugin, d, ignore=shutil.ignore_patterns('.git'))
            f = os.path.join(d, path)
            s = open(f).read()
            assert old in s, name
            open(f, 'w').write(s.replace(old, new, 1))
        got = run(name, d) - base
        hit = sorted(x for x, s in got if want in s)
        missed += not hit
        print('%-18s %s  want %-22s in %d of %d seeds; also %s' % (name, 'SEEN  ' if hit else 'MISSED', want, len(set(hit)), len(a.seeds.split(',')),
              sorted({s for _, s in got if want not in s})[:4]), flush=True)
    sys.exit(missed > 0)


if __name__ == '__main__':
    main()
