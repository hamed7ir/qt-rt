# Qt RT SDK: after `cmake --install`, puts the licence texts, the source note and a short readme into an SDK.
#   python -I finish-sdk.py <sdk prefix> <build dir> [module ...] [--note-only]   (modules default: qtbase)
# Qt is LGPL-3 / GPL: the licence texts (each module's LICENSES folder) and the 3rd-party attributions
# (qt_attribution.json) go to <sdk>/LICENSES/<module>/; QT-RT-SOURCE.txt says what it was built from.
import datetime, glob, hashlib, os, shutil, subprocess, sys

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = 'F:/qt-rt/src'
DL = 'F:/qt-rt/dl'
LLVM = 'F:/cr/rt24-cr/bin/clang-cl.exe'


def sha256(p):
    return hashlib.sha256(open(p, 'rb').read()).hexdigest()


def main():
    # --note-only: rewrite QT-RT-SOURCE.txt + README-qt-rt.md only (e.g. after the patches were re-exported)
    note_only = '--note-only' in sys.argv
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    sdk, build = args[0], args[1]
    modules = args[2:] or ['qtbase']
    lic_root = os.path.join(sdk, 'LICENSES')
    # a gl sdk (with angle) carries the gl-only patches; the widgets sdk does not
    gl_sdk = os.path.isdir(os.path.join(sdk, 'angle'))
    for m in ([] if note_only else modules):
        dst = os.path.join(lic_root, m)
        if os.path.lexists(dst):
            print('licences there already, kept:', dst)  # a module added later (qtsvg) gets only its own
            continue
        shutil.copytree(os.path.join(SRC, m, 'LICENSES'), dst)
        att = os.path.join(dst, 'attributions')
        os.makedirs(att)
        for j in glob.glob(os.path.join(SRC, m, 'src', '**', 'qt_attribution.json'), recursive=True):
            rel = os.path.relpath(os.path.dirname(j), os.path.join(SRC, m)).replace('\\', '/').replace('/', '_')
            shutil.copy2(j, os.path.join(att, rel + '.json'))
    md5 = {}
    for line in open(os.path.join(DL, 'md5sums.txt')):
        p = line.split()
        if len(p) == 2:
            md5[p[1].lstrip('*')] = p[0]
    ver = subprocess.run([LLVM, '--version'], capture_output=True, text=True).stdout.splitlines()[0]
    lines = ['qt rt sdk: where this was built from', '',
             'built %s on the build server, build dir %s' % (datetime.date.today().isoformat(), build), '',
             'sources (download.qt.io/official_releases/qt/6.12/6.12.1/submodules):']
    for m in modules:
        t = '%s-everywhere-src-6.12.1.tar.xz' % m
        lines.append('  %s  md5 %s' % (t, md5.get(t, '?')))
    lines += ['', 'patches (D:\\repo\\qt-rt\\patches, applied in this order):']
    for m in modules:
        pdir = os.path.join(REPO, 'patches', m)
        series = os.path.join(pdir, 'series.txt')
        if os.path.isfile(series):
            for row in open(series):
                name, _, desc = row.partition('\t')
                name = name.strip()
                if not name or (desc.startswith('the gl sdk') and not gl_sdk):
                    continue  # 0004 is only in the gl sdk
                lines.append('  %s/%s  sha256 %s' % (m, name, sha256(os.path.join(pdir, name))))
    cache = {}
    cpath = os.path.join(build, 'CMakeCache.txt')
    if os.path.isfile(cpath):
        for row in open(cpath, encoding='utf-8', errors='replace'):
            k, sep, v = row.strip().partition('=')
            if sep and k.split(':')[0] in ('QTRT_PGO', 'QTRT_PROFDATA', 'QTRT_LTO'):
                cache[k.split(':')[0]] = v
    lines += ['', 'optimization: thinlto %s, pgo %s' % (cache.get('QTRT_LTO', '?'), cache.get('QTRT_PGO', '?'))]
    prof = cache.get('QTRT_PROFDATA', '')
    if cache.get('QTRT_PGO') == 'use' and prof and os.path.isfile(prof):
        lines.append('profile: %s  sha256 %s (copy in the repo: pgo\\%s.xz)' % (prof, sha256(prof), os.path.basename(prof)))
    later = [m for m in modules if m in ('qtsvg', 'qtimageformats', 'qttranslations')]
    if later:
        lines.append('added later with scripts\\module-configure.cmd: %s (thinlto, no pgo: the profile has no counts '
                     'for them)' % ', '.join(later))
    lines += ['', 'compiler: ' + ver, 'configure: see CMakeCache.txt in the build dir and scripts\\*-configure.cmd',
              '', 'licence: qt is lgpl-3 / gpl (see LICENSES). apps that link this static qt must follow the lgpl:',
              'ship the licence texts and let people relink (object files, or the sources plus these patches).', '']
    with open(os.path.join(sdk, 'QT-RT-SOURCE.txt'), 'w', newline='\r\n') as f:
        f.write('\n'.join(lines))
    shutil.copy2(os.path.join(REPO, 'README.md'), os.path.join(sdk, 'README-qt-rt.md'))
    print('licences + QT-RT-SOURCE.txt + README-qt-rt.md written to', sdk)


main()
