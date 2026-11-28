# Qt RT SDK: positive PGO check: does a hot static function of a unity file carry profile data in the PGO build?
import json, re, subprocess, sys

compdb, want, func = sys.argv[1], sys.argv[2], sys.argv[3]
e = next(x for x in json.load(open(compdb)) if x.get('file', '').replace('\\', '/').endswith(want))
cmd = re.sub(r'/Fo\S+', lambda m: '/FoF:/qt-rt/work/profuse-check.ll', e['command'])
cmd = re.sub(r'/Fd\S+', '', cmd).replace('/showIncludes', '')
ir_flags = ' /clang:-S /clang:-emit-llvm /FaF:/qt-rt/work/profuse-check.ll'
cmd = cmd.replace(' -- ', ir_flags + ' -- ', 1) if ' -- ' in cmd else cmd + ir_flags
print('cmd tail:', cmd[-260:])
r = subprocess.run(cmd, cwd=e['directory'], capture_output=True, text=True)
print('rc', r.returncode, (r.stderr or '')[:300])
ir = open('F:/qt-rt/work/profuse-check.ll', encoding='utf-8', errors='replace').read()
defs = [l for l in ir.splitlines() if l.startswith('define') and func in l]
print(len(defs), 'definitions containing', func)
for d in defs[:3]:
    m = re.search(r'!prof (![0-9]+)', d)
    count = None
    if m:
        mm = re.search(r'^' + re.escape(m.group(1)) + r' = !\{!"function_entry_count", i64 (\d+)\}', ir, re.M)
        count = mm.group(1) if mm else '?'
    print('  ', d[:140], '-> entry count', count)
print('functions with entry counts in this TU:', len(re.findall(r'"function_entry_count", i64 [1-9]', ir)))
