#!/usr/bin/env python3
"""Runs Atlas X in a copy of Roblox that is only a program: no game, no account, no network.

    run.py start                          one test (tests/start.luau), printed in full
    run.py play --pre 'MINUTES = 1'       Lua run first; the globals are named in the tests
    run.py start --dist                   the bundle a release made now would be, not the files in src/
    run.py start --pre 'BETA = true'      the test build
    run.py --all                          the whole round, four at a time, ok or FAIL per test
    run.py look --pictures DIR            also writes the screens as JSON for draw.js
    run.py lumber                           the Lumber Tycoon script (tests/lumber.luau)

Needs the Luau command line (github.com/luau-lang/luau, releases): $LUAU, or `luau` on the PATH.
What passes here still has to be looked at in the game: map, server and looks are stand-ins.
"""
import argparse, concurrent.futures, functools, json, os, re, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), os.path.normpath(os.path.join(HERE, *['..'] * 3))]
import atlasx_build  # noqa: E402
import build as other_games  # noqa: E402  (Research/build.py)

SOURCE = os.path.normpath(os.path.join(HERE, *['..'] * 4, 'Games', 'BSS'))
RAW = 'https://raw.githubusercontent.com/totemoflol/ToT-Nexus/'
MOCK = ['classes', 'fonts', 'values', 'engine', 'physics', 'services']


def read(path):
    with open(path, encoding='utf-8') as file:
        return file.read()


def quote(text):
    level = 0
    while ']' + '=' * level + ']' in text or text.endswith(']' + '=' * level):
        level += 1
    return '[' + '=' * level + '[\n' + text + ']' + '=' * level + ']'


def previous_build():
    """The bundle Main.lua falls back to, from the git history."""
    commit, path = re.search(
        r'PREVIOUS_BUILD = "' + re.escape(RAW) + r'([0-9a-f]+)/([^"]+)"', read(os.path.join(SOURCE, 'Main.lua'))).groups()
    text = subprocess.run(['git', 'show', commit + ':' + path], cwd=HERE,
                          capture_output=True, text=True, check=True).stdout
    return RAW + commit + '/' + path, text


@functools.lru_cache(None)
def candidates():
    return atlasx_build.candidates(SOURCE)


@functools.lru_cache(None)
def other_candidates():
    """The same for the scripts of the other games: { path in the repository: text }."""
    return {path: text for game in other_games.GAMES for path, text in other_games.candidate(game)[0].items()}


@functools.lru_cache(None)
def published():
    """What players have now: the builds and version files on GitHub's main branch, as last fetched."""
    found = {}
    for path in atlasx_build.NORMAL_FILES + atlasx_build.TEST_FILES:
        done = subprocess.run(['git', 'show', 'origin/main:Games/BSS/' + path], cwd=HERE, capture_output=True, text=True)
        if done.returncode == 0:
            found[path] = done.stdout
    return found


def run(test, pre='', dist=False, source=SOURCE, pictures=None):
    luau = os.environ.get('LUAU') or shutil.which('luau')
    if not luau:
        sys.exit('Luau was not found: set LUAU to the program (github.com/luau-lang/luau, releases)')
    dist = dist or test in ('broken', 'upgrade')
    files = {}
    for folder, _, names in os.walk(source):
        for name in names:
            path = os.path.relpath(os.path.join(folder, name), source).replace(os.sep, '/')
            if name.endswith('.lua') and (dist or not path.startswith(('dist/', 'Test/'))):
                files[RAW + 'main/Games/BSS/' + path] = read(os.path.join(source, path))
    if dist and os.path.abspath(source) == SOURCE:
        for path, text in candidates().items():
            files[RAW + 'main/Games/BSS/' + path] = text
    top = os.path.join(HERE, *['..'] * 4)
    for path in ('Loader.lua', 'Loader/Catalog.lua', 'Loader/Interface.lua', 'Loader/Whitelist.lua'):
        files[RAW + 'main/' + path] = read(os.path.join(top, *path.split('/')))
    files.update({RAW + 'main/' + path: text for path, text in other_candidates().items()})
    if test == 'broken':
        url, text = previous_build()
        files[url] = text
    if test == 'upgrade':
        files.update({'new:' + path: text for path, text in candidates().items()})
        files.update({RAW + 'main/Games/BSS/' + path: text for path, text in published().items()})
    parts = ['DIST = true' if dist else '', pre]
    parts += [read(os.path.join(HERE, 'mock', name + '.luau')) for name in MOCK]
    parts += ['do'] + ['SIM.http[%s] = %s' % (json.dumps(k), quote(v)) for k, v in sorted(files.items())] + ['end']
    parts += [read(os.path.join(HERE, name + '.luau')) for name in ('world', 'lib', 'picture')]
    parts.append(read(os.path.join(HERE, 'tests', test + '.luau')))
    with tempfile.TemporaryDirectory() as folder:
        with open(os.path.join(folder, 'program.luau'), 'w', encoding='utf-8') as file:
            file.write('\n'.join(parts))
        done = subprocess.run([os.path.abspath(luau), '-O1', 'program.luau'], cwd=folder, capture_output=True,
                              text=True, timeout=900)
    lines = []
    for line in done.stdout.splitlines():
        if line.startswith('@@SNAP '):
            _, name, body = line.split(' ', 2)
            if pictures:
                os.makedirs(pictures, exist_ok=True)
                with open(os.path.join(pictures, name + '.json'), 'w', encoding='utf-8') as file:
                    file.write(body)
        else:
            lines.append(line)
    if done.returncode:
        lines.append('FAIL\tthe program stopped: ' + done.stderr[-3000:])
    return lines


def passed(lines):
    return any(re.fullmatch(r'errors\s+0', line) for line in lines) and not any(l.startswith('FAIL') for l in lines)


def configs(pre='', dist=False, source=SOURCE, pictures=None):
    """Settings written by one start are the same after the next."""
    wrote = run('config_write', pre, dist, source)
    saved = [line for line in wrote if line.startswith('@@CONFIG ')]
    if not saved or not passed(wrote):
        return wrote + ['FAIL\tno settings were saved']
    data = json.loads(saved[0][9:])
    files = '{' + ', '.join('[%s] = %s' % (json.dumps(k), quote(v)) for k, v in data['files'].items()
                            if isinstance(v, str)) + '}'
    folders = sorted({k[:i] for k in data['files'] for i, letter in enumerate(k) if letter == '/'})
    folders = '{' + ', '.join('[%s] = true' % json.dumps(name) for name in folders) + '}'
    before = 'FILESYS = %s\nFOLDERS = %s\nWANTED = %s\n' % (files, folders, quote(json.dumps(data['values'])))
    return run('config_read', before + pre, dist, source)


def whole_round():
    jobs = [('start', '', False), ('start', '', True), ('controls', '', False), ('controls', '', True),
            ('unload', '', False), ('unload', '', True), ('configs', '', False),
            ('start', 'BETA = true', True), ('unload', 'BETA = true', True), ('controls', 'BETA = true', False),
            ('beta', 'BETA = true', True), ('experimental', '', True), ('experimental', 'BETA = true', True), ('atlas', '', False), ('atlas', '', True), ('accounts', '', False),
            ('loader', 'WANT = "normal"', True), ('loader', 'SIM_ID, WANT = 4862936905, "beta"', True),
            ('loader', 'SIM_ID, WANT, BROKEN_TEST = 4862936905, "normal", true', True)]
    jobs += [('cloneobby', 'STYLE = "%s"' % style, False) for style in ('Tween', 'Walk')]
    jobs += [('roster', '', False), ('roster', 'BETA = true', False)]
    jobs += [('setup', 'SETUP, ' + given, False) for given in (
        'ANSWER = true, "start"', 'ANSWER = true, "myself"', 'ANSWER = true, "beside"', 'AGAIN = true, true', 'ATLAS = true, true')]
    jobs += [('button', given, False) for given in (
        'VIEWX, VIEWY = 1920, 1080', 'VIEWX, VIEWY, OLD = 890, 500, true', 'VIEWX, VIEWY = 1180, 820',
        'TOUCH, VIEWX, VIEWY = true, 844, 390', 'TOUCH, VIEWX, VIEWY = true, 667, 375', 'TOUCH, VIEWX, VIEWY = true, 390, 844')]
    jobs += [('panels', 'PART, PARTS = %d, 4' % part, False) for part in range(4)]
    jobs += [('settings', '', False), ('settings', 'BETA = true', False)]
    jobs += [('switches', 'PART, PARTS = %d, 4' % part, False) for part in range(4)]
    farm = 'autofarm.enabled=true;autofarm.field1=Sunflower Field'
    jobs += [('play', 'SET = "%s"' % setting, False) for setting in (
        farm, farm + ';vars.movement=Walk',
        'autofarm.enabled=true;autofarm.field1=Pineapple Patch;combat.avoidmobs=true',
        farm + ';toys.enabled=true;autoquest.enabled=true;questfarming.enabled=true;planters.enabled=true;'
        'combat.bugtypes.Ladybug=true;combat.bugtypes.Rhino Beetle=true;autofarm.farmbadges=true')]
    jobs += [('scenes', 'SCENE = "%s"' % name, False) for name in re.findall(
        r'^function SCENES\.(\w+)', read(os.path.join(HERE, 'tests', 'scenes.luau')), re.M)]
    jobs += [('scenes', 'SCENE = "stuckmob" BETA = true', False)]  # experimental features: the test build
    jobs += [('touch', 'TOUCH, VIEWX, VIEWY = true, %d, %d' % size, True)
             for size in ((844, 390), (667, 375), (800, 450), (1180, 820))]
    jobs += [('broken', 'BREAK_AT = %s' % json.dumps(at) + more, True) for at, more in (
        ('BUNDLED_MODULES["Loading/Bootstrap"] = function(...)', ''),
        ('BUNDLED_MODULES["Loading/Bootstrap"] = function(...)', ' NO_PREVIOUS = true'),
        ('BUNDLED_MODULES["Loading/Bootstrap"] = function(...)', ' BETA = true'))]
    jobs += [('update', 'CASE = "%s"' % case, True) for case in (
        'same', 'new', 'new" BETA = "yes', 'quiet', 'busy', 'busy" FOREVER = "yes', 'typing', 'broken',
        'broken" BREAKS = "compile', 'older', 'off', 'shared', 'gone', 'offline', 'refused', 'nobuild',
        'other', 'other" BETA = "yes')]
    jobs += [('cloneobby', 'UPDATE = true', False), ('idlepotato', '', False)]
    jobs += [('giftopener', case, False) for case in (  # Lumber Tycoon's Gift Opener against each kind of server it may meet
        'MODEL = "parallel"', 'MODEL = "cooldown"', 'MODEL = "cooldown" GAP = 0.5 FEED = 0.7 GIFTS = 12', 'MODEL = "cooldown" SHARED = true',
        'MODEL = "cooldown" REACH = 9 CONSUME = true FAR = 16 RANGE = 15', 'MODEL = "cooldown" WHITE = 3', 'MODEL = "parallel" REACH = 9', 'MODEL = "parallel" REACH = 9 BUTTON = "near"')]
    jobs += [('shopping', case, False) for case in ('', 'OPEN = true', 'MANY = true', 'MANY, REFILL, HUNDREDS = true, 0.8, 300', 'MANY, REFILL, HUNDREDS, BIG = true, 0.8, 60, true', 'PACE = 0.4', 'TRUCK = true', 'MENDS = true', 'UNBOX = true', 'UNBOX, TRUCK = true, true', 'UNBOX, TRUCK, HOLES = true, true, true', 'PLACE = true', 'PLACE, OPEN = true, true', 'PLACE, TOUCH, VIEWX, VIEWY = true, true, 844, 390',
                                                 'TOUCH, VIEWX, VIEWY = true, 844, 390')]
    jobs += [('organiser', '', False), ('organiser', 'TOUCH, VIEWX, VIEWY = true, 844, 390', False),
             ('organiser', 'HAUL = true', False), ('organiser', 'HAUL, AUTO = true, true', False), ('organiser', 'HAUL, AUTO, STOPIT = true, true, true', False), ('organiser', 'LAG = 0.35', False),
             ('woodfarm', '', False), ('woodfarm', 'TOUCH, VIEWX, VIEWY = true, 844, 390', False), ('woodfarm', 'FOOT = true', False), ('woodfarm', 'QUICK = true', False)]
    jobs += [('woodcutter', '', False), ('woodcutter', 'TOUCH, VIEWX, VIEWY = true, 844, 390', False)]
    jobs += [('vehicle', '', False), ('vehicle', 'TOUCH, VIEWX, VIEWY = true, 844, 390', False)]
    jobs += [('lumber', '', False), ('lumber', 'BLIND = true', False),
             ('lumber', 'TOUCH, VIEWX, VIEWY = true, 844, 390', False)]
    jobs += [('upgrade', '', True), ('upgrade', 'BETA = true', True)]
    old = atlasx_build.stale(SOURCE, ('src/Manifest.lua',) + atlasx_build.TEST_FILES)
    good = not old
    print('%-5sthe test build is made from these sources %s' % ('FAIL' if old else 'ok', ' '.join(old)), flush=True)
    for game in other_games.GAMES: # built only when that game is to change, so this is no mistake
        if other_games.built(game) != other_games.candidate(game)[0]:
            print('     (%s: tested as it would be built now, its players have an earlier one)' % game, flush=True)
    with concurrent.futures.ThreadPoolExecutor(4) as pool:
        work = [(job, pool.submit(configs, *job[1:]) if job[0] == 'configs' else pool.submit(run, *job))
                for job in jobs]
        for (test, pre, dist), result in work:
            lines = result.result()
            ok = passed(lines)
            good = good and ok
            print('%-5s%s%s  %s' % ('ok' if ok else 'FAIL', test, ' (bundle)' if dist else '', pre[:90]), flush=True)
            if not ok:
                bad = [l for l in lines if l.startswith(('FAIL', 'ERR', 'differs'))]
                print('\n'.join('       ' + l[:300] for l in bad[:8]), flush=True)
    return good


def main():
    options = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    options.add_argument('test', nargs='?')
    options.add_argument('--all', action='store_true')
    options.add_argument('--pre', default='')
    options.add_argument('--dist', action='store_true')
    options.add_argument('--source', default=SOURCE)
    options.add_argument('--pictures')
    given = options.parse_args()
    if given.all:
        sys.exit(0 if whole_round() else 1)
    if not given.test:
        options.error('name a test, or --all')
    lines = (configs if given.test == 'configs' else lambda *rest: run(given.test, *rest))(
        given.pre, given.dist, given.source, given.pictures)
    print('\n'.join(lines))
    sys.exit(0 if passed(lines) else 1)


if __name__ == '__main__':
    main()
