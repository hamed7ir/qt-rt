# Qt RT SDK: merges the .profraw files from the profiling kit runs into one .profdata for the PGO build.
#   python -I merge-profiles.py <out.profdata> <folder>[=weight] ...
# Each folder is one device's prof\ folder (from the zip he sends back). Weights default to 1, so every
# device counts the same however long its runs were; the counts inside a folder are summed.
# rt2.4 (or rt2.3) llvm-profdata reads rt2.4's compressed profile names; rt2.2's can't.
import glob, os, subprocess, sys

PROFDATA = 'F:/cr/rt24-cr/bin/llvm-profdata.exe'


def main():
    out, specs = sys.argv[1], sys.argv[2:]
    if not specs:
        sys.exit(__doc__ if __doc__ else 'usage: merge-profiles.py <out.profdata> <folder>[=weight] ...')
    parts = []
    for spec in specs:
        folder, _, weight = spec.partition('=')
        raws = sorted(glob.glob(os.path.join(folder, '*.profraw')))
        if not raws:
            sys.exit('no .profraw in ' + folder)
        # one intermediate profile per device, so the weight applies to the device as a whole
        dev_out = os.path.join(os.path.dirname(os.path.abspath(out)),
                               os.path.basename(os.path.normpath(folder)) + '.device.profdata')
        subprocess.run([PROFDATA, 'merge', '-o', dev_out] + raws, check=True)
        parts.append('--weighted-input=%s,%s' % (weight or '1', dev_out))
        print('%s: %d profraw -> %s (weight %s)' % (folder, len(raws), dev_out, weight or '1'))
    subprocess.run([PROFDATA, 'merge', '-o', out] + parts, check=True)
    show = subprocess.run([PROFDATA, 'show', '--detailed-summary', out], capture_output=True, text=True)
    print('\n'.join(show.stdout.splitlines()[:16]))


main()
