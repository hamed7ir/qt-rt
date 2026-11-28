qt rt gl bench kit

this shows how much faster the gl qt got from pgo (the counts from your profiling run). the same qt quick
tour runs built two ways: bin\lto = gl qt with thinlto only, bin\pgo = gl qt with thinlto + pgo, in turn,
three times each, on the gpu and on the software renderer.

how to run:
1. copy the folder to the tablet, keep it on power.
2. double-click run-gl-bench.cmd (not as administrator) and leave the tablet alone, about 9 minutes.
   the tour windows open and close by themselves.
3. zip the results folder and send it back. gl-bench-summary.txt has one line per run.

on the gpu the fps stay at 60 (the screen), so there the cpu use tells the builds apart; the software
renderer has no such cap, its fps tell them apart.

bin\lto and bin\pgo have libEGL.dll and libGLESv2.dll from venetium (angle, bsd licence, LICENSE-angle.txt).
SHA256SUMS.txt has the checksums of the files in this kit.
