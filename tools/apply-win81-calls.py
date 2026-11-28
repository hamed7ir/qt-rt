# Qt RT SDK: points Qt's direct calls of Windows 10 functions at the QWin81Compat stand-ins
# (src/corelib/platform/windows/qwin81compat_p.h). Idempotent; skips comments and string literals.
#   python -I apply-win81-calls.py <qtbase src dir>
import os, re, sys

FUNCS = ['GetDpiForWindow', 'GetDpiForSystem', 'GetSystemMetricsForDpi', 'AdjustWindowRectExForDpi',
         'SystemParametersInfoForDpi', 'EnableNonClientDpiScaling', 'SetProcessDpiAwarenessContext',
         'GetDpiAwarenessContextForProcess', 'AreDpiAwarenessContextsEqual', 'GetWindowDpiAwarenessContext',
         'GetThreadDpiAwarenessContext', 'SetThreadDpiAwarenessContext', 'IsValidDpiAwarenessContext',
         'GetThreadDescription']
FILES = ['src/gui/text/windows/qwindowsfontdatabasebase.cpp',
         'src/plugins/platforms/windows/qwindowscontext.cpp',
         'src/plugins/platforms/windows/qwindowskeymapper.cpp',
         'src/plugins/platforms/windows/qwindowstheme.cpp',
         'src/plugins/platforms/windows/qwindowswindow.cpp',
         'src/widgets/styles/qwindowsstyle.cpp',
         'src/corelib/global/qlogging.cpp']
INCLUDE = '#include <QtCore/private/qwin81compat_p.h>'
CALL = re.compile(r'(?<![\w.>])(?:::)?(' + '|'.join(FUNCS) + r')\s*\(')


def code_part(line):
    """index where a // comment starts outside a string (or len)"""
    in_str = False
    i = 0
    while i < len(line):
        c = line[i]
        if c == '\\' and in_str:
            i += 2
            continue
        if c == '"':
            in_str = not in_str
        elif not in_str and line.startswith('//', i):
            return i
        i += 1
    return len(line)


def in_string(line, pos):
    return line[:pos].replace('\\"', '').count('"') % 2 == 1


def patch(path):
    text = open(path, encoding='utf-8', newline='').read()
    nl = '\r\n' if '\r\n' in text else '\n'
    lines = text.split(nl)
    changed = 0
    in_block_comment = False
    for n, line in enumerate(lines):
        stripped = line.lstrip()
        if in_block_comment:
            if '*/' in line:
                in_block_comment = False
            continue
        if stripped.startswith('/*') and '*/' not in stripped:
            in_block_comment = True
            continue
        if stripped.startswith('*') or stripped.startswith('#'):
            continue
        end = code_part(line)
        out, last = [], 0
        for m in CALL.finditer(line, 0, end):
            if in_string(line, m.start()) or line[max(0, m.start() - 14):m.start()] == 'QWin81Compat::':
                continue
            out.append(line[last:m.start()])
            out.append('QWin81Compat::' + m.group(1) + '(')
            last = m.end()
            changed += 1
        if out:
            out.append(line[last:])
            lines[n] = ''.join(out)
    if changed and INCLUDE not in lines:
        first = next(i for i, l in enumerate(lines) if l.startswith('#include'))
        lines.insert(first + 1, INCLUDE)
    if changed:
        open(path, 'w', encoding='utf-8', newline='').write(nl.join(lines))
    return changed


root = sys.argv[1]
total = 0
for f in FILES:
    c = patch(os.path.join(root, f))
    print('%3d  %s' % (c, f))
    total += c
print('%d calls now go through QWin81Compat' % total)
