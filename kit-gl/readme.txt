qt rt gpu kit

this checks the new gl build of qt. qt quick and a QOpenGLWidget are drawn by the gpu through angle
(opengl es on top of d3d9 on the tegra, d3d11 on gpus that have feature level 9_3), and the same qt
quick test runs on the software renderer to compare. it also checks that a qt quick app without the
angle dlls next to it still starts (it falls back to the software renderer), and the qml jit (new on
arm32 windows) against the qml interpreter, and qt quick's threaded render loop (rendering on its own
thread instead of the gui thread).

how to run:
1. copy the folder to the tablet, keep it on power.
2. double-click run-gl.cmd (not as administrator) and leave the tablet alone, about 2 minutes.
   8 windows open and close by themselves, about 15 seconds each.
3. if a window hangs, it closes itself after about a minute (you can also close it). the script goes on
   with the next one.
4. zip the results folder and send it back. gl-summary.txt has one line per run (backend, gpu, time to
   the first frame, fps, cpu use, js time). the png files are the last frame of each run, read back from
   the gpu.

if you can, run it on both tablets (the surface rt on 8.1 too).

bin\quick and bin\glwidget have libEGL.dll and libGLESv2.dll from venetium (angle, bsd licence,
LICENSE-angle.txt). bin\quick-noangle has the same qt quick test without them, on purpose.
SHA256SUMS.txt has the checksums of the files in this kit.
