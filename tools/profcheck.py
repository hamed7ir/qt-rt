# Qt RT SDK: does a .profdata fit the current Qt code? Compiles a few unity TUs of the LTO build with
# -fprofile-use and prints clang's "of N functions, M have mismatched data" summary per TU.
#   python -I profcheck.py <profdata> [compdb.json]   (compdb: ninja -C <build dir> -t compdb > file, no BOM)
import json, os, re, subprocess, sys

prof = sys.argv[1]
compdb = sys.argv[2] if len(sys.argv) > 2 else 'F:/qt-rt/work/compdb-lto.json'
WANT = ['corelib/CMakeFiles/Core.dir/Unity/unity_0_cxx.cxx',
        'gui/CMakeFiles/Gui.dir/Unity/unity_0_cxx.cxx',
        'gui/CMakeFiles/Gui.dir/Unity/unity_3_cxx.cxx',
        'widgets/CMakeFiles/Widgets.dir/Unity/unity_0_cxx.cxx',
        'widgets/CMakeFiles/Widgets.dir/Unity/unity_4_cxx.cxx']
entries = json.load(open(compdb))
for want in WANT:
    e = next((x for x in entries if x.get('file', '').replace('\\', '/').endswith(want)), None)
    if not e:
        print('not in compdb:', want)
        continue
    cmd = e['command']
    # compile to nowhere, with the profile; keep everything else of the real command
    cmd = re.sub(r'/Fo\S+', '/FoNUL', cmd)
    cmd = re.sub(r'/Fd\S+', '', cmd).replace('/showIncludes', '')
    extra = ' -fprofile-use=' + prof + ' -Wprofile-instr-out-of-date -Wprofile-instr-unprofiled -Wno-error'
    # CMake ends clang-cl commands with "-- <source>": options must go before it
    cmd = cmd.replace(' -- ', extra + ' -- ', 1) if ' -- ' in cmd else cmd + extra
    r = subprocess.run(cmd, cwd=e['directory'], capture_output=True, text=True)
    out = r.stdout + r.stderr
    m = re.findall(r'profile data may be out of date: of (\d+) functions?, (\d+) (?:has|have) mismatched data', out)
    u = re.findall(r'no profile data available for file', out)
    if r.returncode:
        print('\n'.join(l for l in out.splitlines() if 'error' in l)[:600])
    print('%-58s rc=%d  %s%s' % (want, r.returncode,
                                 ('of %s functions, %s mismatched' % m[0]) if m else 'no mismatch warning',
                                 ' (no profile data for file)' if u else ''))
