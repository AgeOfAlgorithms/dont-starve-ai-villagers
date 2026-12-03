"""Dev only: the SCORECARD of a live run (SCENE_SRC=live LLM=real) - the same measures every time, so that one run can
be set against the next and a change judged by what it did to them, not by an impression of the log.

    python tools/devtest/scorecard.py <the run's client_log.txt or run.txt> [--errors N] [--said N]

Reads the scene's [PCTEST] lines (CALL / SAID / tNNN reports) and the mod's own "[AI Villagers]" lines.
"""
import collections
import re
import sys

path = sys.argv[1]
opt = dict(zip(sys.argv[2::2], sys.argv[3::2]))
N_ERR = int(opt.get('--errors', 18))
N_SAID = int(opt.get('--said', 6))

TS = re.compile(r'^\[(\d\d):(\d\d):(\d\d)\]: (.*)$')
lines = []
for raw in open(path, encoding='utf-8', errors='replace'):
    m = TS.match(raw.rstrip('\n').rstrip('\t').rstrip())
    if m:
        lines.append((int(m[1]) * 3600 + int(m[2]) * 60 + int(m[3]), m[4]))

t0 = next((t for t, s in lines if '[PCTEST] live:' in s), None)
if t0 is None:
    print('no "[PCTEST] live:" line: not a live run, or it never started')
    sys.exit(1)


def at(t):
    d = t - t0
    return '%d:%02d' % (d // 60, d % 60)


calls, said, reports, deaths, stuck, noans, luaerr = [], [], [], [], [], [], []
tokens = requests = None
CALL = re.compile(r'\[PCTEST\] CALL\s+(\S+(?: \S+)??)\s+([a-z_]+)\s+(.*?)\s*->\s+(.*)$')
NAMES = ['Wilson', 'Willow', 'Wendy', 'Wolfgang', 'Woodie', 'Ms. Wickerbottom', 'Wickerbottom', 'Wigfrid', 'Webber', 'Winona',
         'Maxwell', 'WX-78', 'Wes', 'Wormwood', 'Wurt', 'Walter', 'Wanda', 'Warly', 'Wortox']
for t, s in lines:
    if '[PCTEST] CALL' in s:
        body = s.split('[PCTEST] CALL', 1)[1].strip()
        who = next((n for n in NAMES if body.startswith(n + '\t') or body.startswith(n + ' ')), None)
        if not who:
            continue
        rest = body[len(who):].strip()
        fn, _, rest = rest.partition(' ')
        args, _, result = rest.partition('-> ')
        calls.append((t, who, fn.strip(), args.strip(), result.strip()))
    elif '[PCTEST] SAID' in s:
        said.append((t, s.split('[PCTEST] SAID', 1)[1].strip().replace('\t', ' ')))
    elif re.search(r'\[PCTEST\] t\d+\s', s):
        reports.append((t, s.split('[PCTEST] ', 1)[1].replace('\t', ' ')))
    elif '[AI Villagers]' in s and ' died (' in s:
        deaths.append((t, s.split('[AI Villagers]', 1)[1].strip()))
    elif '[AI Villagers] stuck:' in s:
        stuck.append((t, s.split('stuck:', 1)[1].strip()))
    elif 'got no answer' in s or 'questions in a row' in s:
        noans.append((t, s.split('[AI Villagers]', 1)[1].strip()))
    if 'LUA ERROR' in s or 'attempt to ' in s:
        luaerr.append((t, s[:200]))
    m = re.search(r'tokens in\s+(\d+)\s+cached\s+(\d+)\s+out\s+(\d+)', s.replace('\t', ' '))
    if m:
        tokens = (int(m[1]), int(m[2]), int(m[3]))
    m = re.search(r'\[PCTEST\] t\d+\s+requests\s+(\d+)', s.replace('\t', ' '))
    if m:
        requests = int(m[1])

who_all = sorted({c[1] for c in calls})
end = max(t for t, _ in lines)
print('== OUTCOME ==  run length %s, villagers seen calling: %s' % (at(end), ', '.join(who_all) or 'NONE'))
for t, d in deaths:
    print('  DEATH %s  %s' % (at(t), d))
if not deaths:
    print('  nobody died')
last = {}
for t, r in reports:
    m = re.match(r't(\d+) (\S+(?: \S+)?) focus (\S+) doing (.*?) hp (\d+) hunger (\d+) dark (\S+) hand (\S+) pack (.*?) goals (.*)$', r)
    if m:
        last[m[2]] = (m[1], m[3], m[4], m[5], m[6], m[8], m[9], m[10])
for n, v in last.items():
    print('  END %-9s t%s focus %s, doing %s, hp %s, hunger %s, hand %s | pack: %s' % (n, v[0], v[1], v[2][:28], v[3], v[4], v[5], v[6][:150]))

print('== MILESTONES (time since they spawned; who) ==')
ok = [c for c in calls if not c[4].startswith('error')]


def first(label, test):
    for t, who, fn, args, res in ok:
        if test(fn, args.lower(), res):
            print('  %-22s %s  %s' % (label, at(t), who))
            return
    print('  %-22s -' % label)


for item in ['axe', 'pickaxe', 'torch', 'campfire', 'fire pit', 'science machine', 'spear', 'trap', 'sign', 'crock pot', 'drying rack',
             'grass suit', 'log suit', 'chest', 'boards', 'rope']:
    first('craft ' + item, lambda fn, a, r, item=item: fn == 'craft' and ('item=' + item) in a)
for fn0 in ['set_goals', 'pin_place', 'journal', 'cook', 'set_trap', 'rest', 'write_sign', 'store', 'give', 'kite', 'read_book', 'fuel_fire']:
    first(fn0, lambda fn, a, r, fn0=fn0: fn == fn0)
first('explore + look_for', lambda fn, a, r: fn == 'explore' and 'look_for=' in a)

print('== CALLS ==')
per = collections.defaultdict(lambda: [0, 0])
byfn = collections.Counter()
for t, who, fn, args, res in calls:
    per[who][1 if res.startswith('error') else 0] += 1
    byfn[fn] += 1
for n in who_all:
    print('  %-9s ok %3d  refused %3d' % (n, per[n][0], per[n][1]))
print('  by function: ' + ', '.join('%s %d' % kv for kv in byfn.most_common()))
why = sum(1 for c in calls if 'why=' in c[3])
print('  calls with a why: %d of %d' % (why, len(calls)))

print('== REFUSALS (the same answer counted together; the most frequent first) ==')
errs = collections.Counter()
ex = {}
for t, who, fn, args, res in calls:
    if res.startswith('error'):
        key = fn + ' -> ' + re.sub(r'\d+', 'N', res)[:150]
        errs[key] += 1
        ex.setdefault(key, '%s %s %s' % (at(t), who, re.sub(r'why=.*', '', args)[:70]))
for key, n in errs.most_common(N_ERR):
    print('  %2dx %s   [e.g. %s]' % (n, key, ex[key]))

print('== THE SAME REFUSED CALL 3 TIMES OR MORE (one villager, one function, the same arguments) ==')
rep = collections.Counter()
for t, who, fn, args, res in calls:
    if res.startswith('error'):
        rep[(who, fn, re.sub(r'\s*why=.*', '', args)[:60])] += 1
any_rep = False
for (who, fn, args), n in rep.most_common(12):
    if n >= 3:
        any_rep = True
        print('  %2dx %s %s %s' % (n, who, fn, args))
if not any_rep:
    print('  none')

print('== IDLE AND NEEDS (the 30-second reports) ==')
idle = collections.Counter()
seen = collections.Counter()
low = {}
for t, r in reports:
    m = re.match(r't(\d+) (\S+(?: \S+)?) focus (\S+) doing (.*?) hp (\d+) hunger (\d+) ', r)
    if m:
        seen[m[2]] += 1
        if m[4].strip() in ('nil', ''):
            idle[m[2]] += 1
        lo = low.setdefault(m[2], [100, 100])
        lo[0], lo[1] = min(lo[0], int(m[5])), min(lo[1], int(m[6]))
for n in seen:
    print('  %-9s no task at %d of %d reports; lowest health %d%%, lowest hunger %d%%' % (n, idle[n], seen[n], low[n][0], low[n][1]))

for t, x in lines:
    if '[PCTEST] BUSY' in x:
        print('  ' + x.split('[PCTEST] ', 1)[1])
queued = [x for t, x in lines if '[AI Villagers]' in x and ': queued ' in x]
print('  queued tasks: %d named, %d started by themselves' % (sum(1 for x in queued if ' after ' in x), sum(1 for x in queued if '-> started' in x)))
print('== SPEECH ==  %d lines' % len(said))
for t, s in said[:N_SAID // 2] + said[-(N_SAID - N_SAID // 2):]:
    print('  %s %s' % (at(t), s[:170]))

print('== SYSTEM ==')
print('  requests %s; tokens in %s, cached %s, out %s' % ((requests,) + (tokens or (None, None, None))))
night = [x for x in lines if '[PCTEST] NIGHT+' in x[1]]
dark = [x for x in night if 'inlight false' in x[1]]
print('  first 45 s of night: %d villager-samples, %d of them in the dark' % (len(night), len(dark)))
for t, x in dark[:8]:
    print('    ' + x.split('[PCTEST] ', 1)[1][:170])
print('  stuck lines %d; no-answer lines %d; Lua errors %d' % (len(stuck), len(noans), len(luaerr)))
for t, s in stuck[:6]:
    print('    stuck %s %s' % (at(t), s[:150]))
for t, s in noans[:4]:
    print('    no answer %s %s' % (at(t), s[:150]))
for t, s in luaerr[:6]:
    print('    LUA %s %s' % (at(t), s[:190]))
