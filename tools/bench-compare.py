# Qt RT SDK: compare qtrt-tour step times: ThinLTO-only vs ThinLTO+PGO (bench kit results)
import glob, os, re, statistics, sys

res = sys.argv[1]
WAITS = ('menu', 'dialogs')  # steps dominated by fixed auto-close timers


def load(path):
    t = open(path, encoding='utf-8', errors='replace').read()
    if not re.search(r'^total \d+ ms, 47 steps', t, re.M):
        return None  # crashed / incomplete run
    return {m.group(2).strip(): int(m.group(1)) for m in re.finditer(r'^\s*(\d+) ms  (r0 .+)$', t, re.M)}


runs = {'lto': [], 'pgo': []}
for v in runs:
    for p in sorted(glob.glob(os.path.join(res, 'bench-%s-*.txt' % v))):
        if p.endswith('.events.txt'):
            continue
        d = load(p)
        print('%-16s %s' % (os.path.basename(p), 'ok' if d else 'INCOMPLETE (skipped)'))
        if d:
            runs[v].append(d)

steps = list(runs['pgo'][0].keys())
groups = {}
for s in steps:
    kind = re.sub(r'^r0 \S+ ', '', s)
    kind = re.sub(r'tab \d', 'tabs', kind)
    groups.setdefault(kind, []).append(s)

print('\n%-22s %10s %10s %8s' % ('step (all 3 styles)', 'lto ms', 'pgo ms', 'pgo'))
tot = {'lto': 0, 'pgo': 0}
work = {'lto': 0, 'pgo': 0}
for kind, ss in groups.items():
    val = {}
    for v in runs:
        per_run = [sum(r[s] for s in ss if s in r) for r in runs[v]]
        val[v] = statistics.median(per_run)
        tot[v] += val[v]
        if kind not in WAITS:
            work[v] += val[v]
    print('%-22s %10.0f %10.0f %+7.1f%%%s' % (kind, val['lto'], val['pgo'], (val['pgo'] / val['lto'] - 1) * 100,
                                          '  (fixed waits)' if kind in WAITS else ''))
print('\n%-22s %10.0f %10.0f %+7.1f%%' % ('all steps', tot['lto'], tot['pgo'], (tot['pgo'] / tot['lto'] - 1) * 100))
print('%-22s %10.0f %10.0f %+7.1f%%' % ('without menu/dialogs', work['lto'], work['pgo'], (work['pgo'] / work['lto'] - 1) * 100))
print('runs used: lto %d, pgo %d (median per step group)' % (len(runs['lto']), len(runs['pgo'])))
