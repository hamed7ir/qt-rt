qt rt shader cache kit

on the tegras angle runs opengl es 2.0 on d3d9. until now qt never kept its compiled shaders there, so
every start of a qt quick app compiled all of them again: 0.6-0.7 s on the surface rt, about 0.3 s on
the surface 2. this build of the gl sdk fixes that. the first start of an app fills a shader cache, the
next starts load the shaders from it.

the kit starts qt quick 3 times with no cache (like before), then 4 times with the cache, and compares
the time to the first frame and the time qt spends making shaders (pipeline_ms). it also runs qt's
per-program cache alone, the qml tour, the QOpenGLWidget test and the software renderer.

how to run:
1. copy the folder to the tablet, keep it on power.
2. double-click run-gl-cache.cmd (not as administrator) and leave the tablet alone, about 4 minutes.
   14 windows open and close by themselves, about 15 seconds each.
3. if a window hangs, it closes itself after about a minute (you can also close it). the script goes on
   with the next one.
4. zip the results folder and send it back. gl-cache-summary.txt has one line per run.

if you can, run it on both tablets.

the kit leaves its caches in %LOCALAPPDATA%\qtrt-cache-<number> (and -legacy, -tour, -glw), a few
hundred kb. delete them when you like. each start of the kit makes new ones.

bin\quick and bin\glwidget have libEGL.dll and libGLESv2.dll from venetium (angle, bsd licence,
LICENSE-angle.txt). SHA256SUMS.txt has the checksums of the files in this kit.
