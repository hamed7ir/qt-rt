qt rt gl profiling kit

this is the counting build of the gl qt (opengl es through angle, qt quick, the qml jit). while it runs it
counts what qt's code does: qt quick on the gpu and on the software renderer, with the qml jit and the
interpreter, a QOpenGLWidget, the widgets tour and the probe. the final gl qt is then built from those counts
(pgo), like the widgets sdk before.

how to run:
1. copy the folder to the tablet, keep it on power, connect to the internet (the probe needs it).
2. double-click run-gl-profile.cmd (not as administrator) and leave the tablet alone, about 10 minutes.
   every window runs and closes by itself.
3. zip the prof and results folders and send them back.

the counting build is slower than the normal one, that's expected. if you can, run it on both tablets: the
counts of both go into the same profile.

bin-instr has libEGL.dll and libGLESv2.dll from venetium (angle, bsd licence, LICENSE-angle.txt).
SHA256SUMS.txt has the checksums of the files in this kit.
