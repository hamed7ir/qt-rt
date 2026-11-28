# Qt RT SDK (copied from 7-Zip RT, tools/check-pe.py): release checks for the ARM32 binaries (adapted from kodi-rt's scripts/check-imports.py).
#   - machine is ARMNT (0x1C4), every image is Thumb-2 (no ARM-mode code: RT 8.x refuses it)
#   - PE subsystem version 6.02 (runs on Windows RT 8.0/8.1 and Windows 10 ARM32)
#   - static CRT: no vcruntime*/msvcp*/ucrtbase/api-ms-win-crt imports
#   - every imported function is exported by the DEVICE's copy of that DLL (Surface RT, Windows RT 8.1 System32),
#     so nothing needs a Windows 10 API
#   - Qt RT: an API-set import passes when the API-set DLL is in the device's System32 list (system32-files.txt
#     next to the DLL folder) and, for the sets in API_HOSTS, the 8.1 host DLL exports every function; a DLL
#     that is on the device but has no copy in the folder is a WARN with its functions listed (check them by hand)
# Usage: python -I check-pe.py <llvm-readobj.exe> <device dll dir> <image> ...
# Exit 0 = all pass (warnings allowed).
import os, re, subprocess, sys

readobj, devdir, images = sys.argv[1], sys.argv[2], sys.argv[3:]
dev = {f.lower(): os.path.join(devdir, f) for f in os.listdir(devdir)}
listing = os.path.join(os.path.dirname(os.path.normpath(devdir)), 'system32-files.txt')
on_device = set()
if os.path.isfile(listing):
    on_device = {l.strip().lower() for l in open(listing, encoding='utf-8', errors='replace') if l.strip()}
# where Windows 8.1 implements these API sets
API_HOSTS = [('api-ms-win-core-synch-', 'kernelbase.dll'), ('api-ms-win-core-winrt-', 'combase.dll'),
             ('api-ms-win-shcore-', 'shcore.dll')]
cache = {}


def exports(dll):
    key = dll.lower()
    if key not in cache:
        p = dev.get(key)
        if p is None:
            cache[key] = None
        else:
            out = subprocess.run([readobj, '--coff-exports', p], capture_output=True, text=True).stdout
            cache[key] = (set(re.findall(r'^\s*Name: (\S+)', out, re.M)) |
                          {'#' + o for o in re.findall(r'^\s*Ordinal: (\d+)', out, re.M)})
    return cache[key]


rc = 0
for img in images:
    hdr = subprocess.run([readobj, '--file-headers', img], capture_output=True, text=True).stdout
    def field(name):
        m = re.search(r'^\s*' + name + r': (.*)$', hdr, re.M)
        return m.group(1).strip() if m else '?'
    machine = field('Machine')
    subsys = field('MajorSubsystemVersion') + '.' + field('MinorSubsystemVersion').zfill(2)
    problems = []
    if 'ARMNT' not in machine:
        problems.append('machine ' + machine)
    if subsys != '6.02':
        problems.append('subsystem version ' + subsys + ' (want 6.02)')
    out = subprocess.run([readobj, '--coff-imports', img], capture_output=True, text=True).stdout
    cur, imports, prev = None, {}, ''
    for line in out.splitlines():
        m = re.match(r'^\s*Name: (\S+)$', line)
        if m and 'Import {' in prev:
            cur = m.group(1)
            imports.setdefault(cur, [])
        m2 = re.match(r'^\s*Symbol: (\S*) \((\d+)\)', line)
        if m2 and cur:
            imports[cur].append(m2.group(1) if m2.group(1) else '#' + m2.group(2))
        prev = line
    lines = []
    warnings = []
    for dll, syms in imports.items():
        d = dll.lower()
        if re.match(r'^(vcruntime|msvcp|ucrtbase|api-ms-win-crt|concrt)', d):
            problems.append('dynamic CRT import ' + dll)
            continue
        if re.match(r'^(api|ext)-ms-', d):
            if d not in on_device:
                problems.append('API-set import ' + dll + ' (not on RT 8.1)')
                continue
            host = next((h for prefix, h in API_HOSTS if d.startswith(prefix)), None)
            ex = exports(host) if host else None
            if ex is None:
                warnings.append('API set %s is on RT 8.1, functions not checked: %s' % (dll, ', '.join(syms)))
                continue
            missing = [s for s in syms if s not in ex]
            lines.append('   %-14s %3d functions (API set, 8.1 host %s)%s' % (
                dll, len(syms), host, ('; MISSING on RT 8.1: ' + ', '.join(missing)) if missing else ''))
            if missing:
                problems.append(dll + ': ' + ', '.join(missing))
            continue
        ex = exports(dll)
        if ex is None:
            if d in on_device:
                warnings.append('%s is on RT 8.1 but has no copy here, functions not checked: %s'
                                % (dll, ', '.join(syms)))
            else:
                problems.append(dll + ' is not on RT 8.1')
            continue
        missing = [s for s in syms if s not in ex]
        lines.append('   %-14s %3d functions%s' % (dll, len(syms), ('; MISSING on RT 8.1: ' + ', '.join(missing)) if missing else ''))
        if missing:
            problems.append(dll + ': ' + ', '.join(missing))
    print('%s %s  [%s, subsystem %s]' % ('FAIL' if problems else 'ok  ', img, machine.split()[0], subsys))
    for l in lines:
        print(l)
    for w in warnings:
        print('   WARN: ' + w)
    for p in problems:
        print('   PROBLEM: ' + p)
    if problems:
        rc = 1
sys.exit(rc)
