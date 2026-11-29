# gpu for qt on rt: the plan

research done 2026-11-28 (7 sonnet researchers, every claim checked again by hand in the 6.12.1 sources,
on github and on the dlls). the estimates are not measured.

## status (2026-11-28)

step 1 is done, the same day: the gl sdk builds (`F:\qt-rt\sdk\qt6-arm32-static-gl`), patch 0004 and
`patches\qtdeclarative` are exported, and they turn the official tarballs into exactly the trees that were built.
the x86 test sdk runs every gl test on this server: angle d3d11 (es 3.0), angle d3d9 (es 2.0, like the tegra),
no angle dlls (falls back to the software renderer), software renderer, x86 without the switch (qt's own d3d11).
the server has no gpu, so angle runs on microsoft's software rasterizer here: fps from the server mean nothing.

found on the way and fixed:
- qtopengl called desktop gl directly once egl was on: apps would have imported opengl32.dll. three more krita
  commits (731ab8bba8, 8ec599f593, 7f50d93a7f). no installed qt library has a direct gl or egl call now.
- angle on d3d9 has no depth or stencil renderbuffers when the driver can't make d24s8 depth textures
  (`renderer9_utils.cpp`), as on this server. every qt quick layer failed. now the gles2 rhi drops a separate
  stencil it can't attach, and layers and QQuickWidget render without depth-stencil in that case.
- `QT_ANGLE_PLATFORM` alone was ignored, a unity build clash in krita's code, a garbled warning.
- the qml jit already writes thumb-2 code (webkit's MacroAssemblerARMv7); windows arm32 only needed the configure
  switch and an instruction cache flush. it's on in the gl sdk. the a32 -> thumb-2 patcher from v8-thumb2-rt is
  not needed.

then a read-only review of the whole port by five sonnet reviewers (30 findings, each checked by hand in the
source). fixed: krita code paths for adopted native contexts (sharing was always off, the app's context was
destroyed), lost contexts leaked, a window surface failure killed the context, a failed angle init was tried
again on every query, an explicit `QT_ANGLE_PLATFORM=d3d11` could slip into angle's default display (the tegra
stall), null derefs (swapchain, egl helpers, renderdoc helper), `QT_WIDGETS_RHI` still asked for d3d11 on arm32,
the layer fallback's flag and renderer mode, and the jit: `canAllocateExecutableMemory()` now really tries it on
windows (no jit instead of a crash where dynamic code is forbidden). left as they are: stencil clipping inside a
depth-less layer (no way around it without stencil), unwind info for jit code (no c++ exception passes through
it), yarr jit stack probing (same as upstream on x86 windows). the kit got a watchdog (no hung run blocks the
script), per-run cleanup, warm-up-free fps, cpu use, time to the first frame and a blank-frame check.

## first device results (qtrt-gl-2, surface 2 / tegra 4, windows 10 15035)

| run | backend | fps | cpu (one core) | js loop |
|---|---|---|---|---|
| qt quick, gpu (angle d3d9) | opengl es 2.0, vs_2_0 / ps_2_0 | 60 (vsync) | 39-44% | 114 ms (jit) |
| qt quick, gpu, jit off | same | 60 | 41% | 629 ms (interpreter) |
| qt quick, software renderer | software | 51-52 | 98-99% | 115-122 ms |
| QOpenGLWidget (angle d3d9) | opengl es 2.0 | 60 | 40% | - |

- the probe picked d3d9 ("no d3d11 device at feature level 9_3 or better"), as planned.
- the gpu keeps qt quick at a steady 60 fps with less than half the cpu; the software renderer can't reach 60
  and uses a whole core. on the slower tegra 3 the gap should be bigger.
- the qml jit works on arm32 windows: the js loop is 5.5x faster than the interpreter. no crash.
- the tegra 4's d3d9 driver has depth textures, so angle offers GL_OES_packed_depth_stencil there and layers
  keep their depth-stencil buffer (the fallback stays unused). 32-bit indices, npot and vertex array objects too.
- the app without angle dlls fell back to the software renderer as designed.
- one bug: antialiased round shapes (the slider handle) drew thin streaks to the middle of the window. vs_2_0
  has no real branches, so the skipped side of an `if` in qt quick's smoothcolor / smoothtexture vertex shaders
  ran too and its normalize(0) gave NaN. fixed (clamped, the same result elsewhere) in `patches\qtdeclarative`.
- qt quick runs its basic render loop on angle (rendering on the gui thread); the next kit tries the threaded one.
- every window logs "Unable to set dark window border" on 15035 (a windows 11 dwm attribute): harmless.

## second device run (qtrt-gl-3, surface 2 / tegra 4, 15035)

the scene got 13 more antialiased round shapes with borders (one spinning).

| run | fps | cpu (one core) | first frame | js loop |
|---|---|---|---|---|
| qt quick, gpu, basic render loop | 60 | 54-57% | 0.7-0.8 s | 114 ms |
| qt quick, gpu, jit off | 60 | 51% | 1.6 s | 628 ms |
| qt quick, gpu, threaded render loop | 60 | 67% | 0.7 s | 115 ms |
| qt quick, software renderer | 45 | 97-99% | 0.3-0.4 s | 115 ms |
| QOpenGLWidget, gpu | 60 | 35-39% | 0.2-0.3 s | - |

- the streaks are gone: every antialiased circle and rounded rect draws right with shader model 2.
- with the bigger scene the gpu still holds 60 fps; the software renderer fell to 45 fps on a full core.
- the jit also halves the time to the first frame (qml bindings run 2x faster at start-up).
- the threaded render loop works on angle d3d9 (stable, same frames), at 10 points more cpu. it only pays off
  when the gui thread is busy (js, layouts); the basic loop stays the default for now.

the surface rt's run has its own section below.

## pgo for the gl sdk (step 5, started 2026-11-28)

the counting gl sdk (`sdk\qt6-arm32-static-gl-instr`, qtbase and qtdeclarative with -fprofile-generate) and its
apps are built; the profiling kit `C:\handoff\qtrt-gl-profile-1.zip` runs a qml tour (`tests\qtrt-quick\Tour.qml`:
controls, lists, text, animations, effects) on the gpu, with the interpreter and on the software renderer, the
demo scene on both render loops, the QOpenGLWidget, the widgets tour and the probe. with the counts, the final gl
sdk gets built in the counting build's folders (`scripts\gl-build.ps1 -Mode arm32-pgo`); the thinlto one stays as
`sdk\qt6-arm32-static-gl-lto` for comparing.

done the same day: his profiling run on the surface 2 (every run fine, probe 33/33) gave 10.9 billion counts,
merged into `F:\qt-rt\pgo\gl\qtrt-gl-arm32-1128-s2.profdata` (xz copy in `pgo\`). the pgo gl sdk is built and
installed as `sdk\qt6-arm32-static-gl`; the sampled unity files have no profile mismatch and the gui one alone
has 329 functions with counts. qtrt-quick came out 13% smaller (27.5 against 31.5 mb).

bench (qtrt-gl-bench-1, the qml tour, surface 2 / 15035, 3 rounds each, every run fine):

| | thinlto | pgo | change |
|---|---|---|---|
| software renderer fps (cpu-bound) | 41.1 | 44.8 | +9% (ahead in every round) |
| software renderer first frame | 535 ms | 335 ms | -37% (thinlto noisy, 364-749 ms) |
| gpu cpu use, same 58 fps | 46.3% | 44.0% | -5% |
| gpu first frame | 786 ms | 716 ms | -9% |
| js loop (jit) | 112-114 ms | 109-111 ms | -3% |

smaller gains than pgo gave the widgets sdk (-14% on widget work): on the gpu path much of the time is in angle
(venetium builds it without pgo) and the driver, and the jit writes its own code. the pgo gl sdk stays the
default. still open: qt quick shapes and multieffect are untested on shader model 2.

## the surface rt (tegra 3, windows rt 8.1)

his surface rt ran qtrt-gl-3 and qtrt-gl-bench-1 on 2026-11-28. every run fine (exit 0), no unexpected warning.

| run | fps | cpu (one core) | first frame | js loop |
|---|---|---|---|---|
| qt quick, gpu, basic render loop | 58-59 | 75-82% | 1.2 s | 195-205 ms |
| qt quick, gpu, jit off | 59 | 75% | 1.2 s | 825 ms |
| qt quick, gpu, threaded render loop | 56.5 | 91% | 1.4 s | 203 ms |
| qt quick, software renderer | 15 | 98-99% | 0.6 s | 197-201 ms |
| QOpenGLWidget, gpu | 58-60 | 27-28% | 0.4 s | - |

- the probe picked d3d9 here too (no d3d11 device at feature level 9_3, 0x887a0004). angle runs on the tegra 3's
  d3d9ex driver with vs_2_0 / ps_2_0.
- on the tegra 3 the gpu matters most: qt quick draws 58-59 fps instead of 15 on the software renderer, about
  4x, and uses less cpu doing it.
- every frame draws right: antialiased shapes without streaks, distance field text, the shader effect, the
  tour's controls and popups.
- the tegra 3's d3d9 driver has depth textures too, so layers keep their depth-stencil buffer.
- the qml jit runs on rt 8.1: the js loop is 4x faster than the interpreter. with the jit off the start took
  about as long here (1.2 s), unlike on the surface 2 (one run each).
- the first run after unpacking is slow (2.9 s to the first frame, 45 fps): reading libGLESv2.dll from the flash
  took 1.3 s. later runs get it from the file cache. every folder with its own angle copy pays this once.
- the threaded render loop works, at 10 points more cpu and a little less fps. the basic loop stays the default.
- found: qt quick compiles all its shaders on every start, 0.6-0.7 s per run on the tegra 3 (0.26-0.28 s on the
  tegra 4). qt's gles2 backend only uses program binaries on es 3.0 (its comment: "do not bother with the old
  extensions like GL_OES_get_program_binary"), and angle on d3d9 is es 2.0. so qt quick's pipeline cache stays
  empty: the server's es 3.0 run writes one, the tablets never do. both tablets offer GL_OES_get_program_binary.
  fixed the next day, see "shader cache on es 2.0" below.
- the bench lines from the surface rt have an empty gl_renderer, while the same tour fills it on the surface 2
  and on the server. the backend is opengl (qt quick says so, and the fps differ from the software runs).
  explained by the cache kit the next day: on rt 8.1 the scene graph starts while the qml loads (see below).

pgo on the tegra 3 (qtrt-gl-bench-1, the qml tour, 3 rounds each):

| | thinlto | pgo | change |
|---|---|---|---|
| gpu fps (the tour stays under 60 here) | 51.8 | 52.5 | +1.4% (ahead in every round) |
| gpu cpu use | 61.0% | 60.7% | same |
| gpu first frame | 1424 ms | 1359 ms | -5% |
| software renderer fps | 40.9 | 42.3 | +3.4% (ahead in every round) |
| software renderer cpu use | 55.0% | 53.7% | -2% |
| software renderer first frame | 521 ms | 487 ms | -7% |
| js loop (jit) | 196-199 ms | 202-205 ms | +3% (slower in every round) |

the counts come from the surface 2. on the tegra 3's older cores (cortex-a9) pgo still wins the drawing and the
start, but the js loop came out 3% slower. the pgo gl sdk stays the default. counts from a surface rt run, merged
with the surface 2 ones, might win the js loop back. not worth a round on its own.

## shader cache on es 2.0 (2026-11-29)

qt quick compiled all its shaders on every start on the tablets. two causes, both in qt:

- qt's shader disk cache (QOpenGLProgramBinaryCache, used by QOpenGLShaderProgram and by the gles2 rhi) has a
  branch for es 2.0 contexts (GL_OES_get_program_binary), but only in opengles2 builds. the gl sdk is a desktop
  opengl build that gets its es contexts from angle at run time. so on es 2.0 qt called the es 3.0 functions,
  angle refused them, and nothing was ever saved. the check before it still said "supported".
- qt quick's own pipeline cache (QRhiGles2) used program binaries only from es 3.0 on.

angle on d3d9 is es 2.0, so both stayed empty. patch 0004 now builds the es 2.0 branch in every build, and lets
QRhiGles2 use GL_OES_get_program_binary on es 2.0. angle checks a binary before it takes it (its own version, the
renderer, the d3d adapter) and qt checks the gl strings, so an old cache after an angle or driver update just gets
compiled again.

on the server (x86 build of the same sources, angle d3d9 = es 2.0, `tests\run-gl-cache-checks.ps1`, a quiet run;
pipeline_ms = the time qt spent making pipelines, link_ms = QOpenGLShaderProgram::link):

| run | shader setup | first frame |
|---|---|---|
| qt quick, no cache | 85-120 ms | 224 ms |
| qt quick with the cache: first start (fills it), next starts | 76 ms, then 3 ms | 199 ms, then 128-139 ms |
| only qt's per-program cache: first start, next start | 106 ms, then 12 ms | |
| the qml tour, its own cache: first start, next start | 101 ms, then 3 ms | |
| QOpenGLWidget with cacheable shaders: first start, next start | 35 ms, then 3.5 ms | 432 ms, then 87 ms |
| es 3.0 (d3d11 warp), qt's own path, still works | 57 ms, then 2 ms | |

frames drawn from cached shaders look the same. on a busy server the numbers wander (a tour start once took 65 ms
with every binary from the cache), so the tablets decide. with qt quick's pipeline cache on, qt saves only to it
(one file, written when the app quits), not also to the per-program cache.

a sonnet review (3 reviewers) found 8 points, checked by hand: fixed a forced re-save that could keep a stale entry,
a file the driver refuses is now dropped (else every start tries it again), and kit / script points (the tour and
the QOpenGLWidget got their own cache folders so their first start is cold, the -Incremental switch now checks the
dirs are the pgo build of that profile). not a bug: an adopted native context reports es 2.0 and takes the OES
calls, which angle also has on es 3.0. left as upstream: the cache files have no checksum. qt writes them with
QSaveFile (flushed to disk, then renamed), so a dead battery can't leave half a file, but damage later on disk is
not caught; then deleting the app's cache folder helps.

device kit `C:\handoff\qtrt-gl-cache-1.zip` (`kit-gl-cache`, 14 runs, about 4 minutes): qt quick 3 times without a
cache, 4 times with it (the first fills it), the per-program cache alone, the tour and the QOpenGLWidget in their
own cache folders, the software renderer. every kit start gets new cache folders (`%LOCALAPPDATA%\qtrt-cache-*`).

the surface rt (tegra 3, rt 8.1), 2026-11-29, every run fine (exit 0):

| run | shader setup | first frame |
|---|---|---|
| qt quick, no cache (runs 2 and 3) | 501-514 ms | 1139-1169 ms |
| qt quick with the cache: first start (fills it) | 467 ms | 1142 ms |
| qt quick with the cache: the next 3 starts | 32-38 ms | 718-763 ms |
| only qt's per-program cache: first start, next start | 678 ms, then 282 ms | 1345 ms, then 959 ms |
| the qml tour, its own cache: first start, next start | 649 ms, then 41 ms | 1278 ms, then 880 ms |
| QOpenGLWidget with cacheable shaders: first start, next start | 90 ms, then 30 ms (link) | |

- qt quick's shader setup fell 93% (about 510 ms to 35 ms), and the first frame comes 0.4 s sooner (about
  1150 ms to 730 ms) on every start after the first. filling the cache costs the first start nothing you can see.
  60 fps, cpu use and the js loop are the same as before.
- the frames drawn from cached shaders are right (shapes without streaks, text, the shader effect, the tour).
- qt quick uses its single-file pipeline cache (45 kb per app). qt's per-program cache alone is slower here (282
  ms): it reads one file per program from the flash. QOpenGLShaderProgram apps use that one: link 90 -> 30 ms.
- the first start of the freshly unpacked qtrt-quick.exe waited 11.7 s before qt's code ran at all (the
  glwidget exe's first start 1.2 s, every later start 0.07 s): windows on the new file, not qt. the first run
  also read angle from the flash again (first frame 2.1 s), as in the earlier kits.
- why the bench had no gl_renderer on the surface rt: on rt 8.1 the window is shown and the scene graph starts
  while the qml loads. the qrhi is created, the pipeline cache seeded and the first pipelines built before
  `engine.load()` returns, so signals connected after the load miss sceneGraphInitialized (on 15035 it comes
  later, from the event loop). qtrt-quick now reads the strings at the first frame it sees, which may be the
  second one (a few ms off, the same in every run). for apps: connect to the window before loading the qml, or
  create the window hidden and show it after connecting.

the surface 2 hasn't run this kit; its shaders took about 0.27 s per start before.

## what draws today

- widgets: the cpu paints into an image (raster engine), then gdi copies it to the window. dwm puts the
  windows together on the gpu. it is like this in every qt 6 windows build.
- qt quick: not built yet. on these tablets only its software backend can run. qt's d3d11 backend needs
  shader model 5 (feature level 11): it test-creates a vs_5_0 shader and compiles everything as vs_5_0 /
  ps_5_0 (qrhid3d11.cpp). the tegras have d3d11 only at 9_1, adreno at 9_3. when d3d11 fails, qt quick
  tries warp, then shows an error box and quits.
- opengl: off in our sdk. qt 6 removed angle in 2020 (commit 752497910b). its windows plugin only knows
  wgl (opengl32.dll), and configure refuses opengl es2 on windows.

## who gains

- qt quick (qml) apps: a lot. animation, scrolling and transitions move from the cpu to the gpu.
- QOpenGLWidget / QRhiWidget apps: they can run at all.
- plain widgets apps like fort: almost nothing. widgets paint on the cpu in every qt 6 setup.
  QT_WIDGETS_RHI only moves the last copy to the gpu, and on tegra the texture upload per frame likely
  costs more than the gdi copy. fort keeps using the current sdk.

## the route: angle

what we already have:

- angle for arm32 from the venetium v1.4 rt 8.x package (venetium-150.0.7871.226-win8-8.1-arm32-thumb2.zip):
  libEGL.dll, libGLESv2.dll, d3dcompiler_47.dll, copied to `F:\qt-rt\work\angle-v14`. subsystem 6.02, and
  check-pe finds every import in the rt 8.1 dlls. libGLESv2 exports 1773 names (all of gles 2 and 3, the
  egl entry points, eglGetPlatformDisplayEXT). it has both backends: d3d9 for the tegra (shader model 2,
  venetium 0033 picks ps_2_a / ps_2_b) and d3d11 at 9_3 for adreno (0045, 0065, 0068, 0069). bsd-3 licence.
  - sha256 libEGL 70fca17a..., libGLESv2 8bf5a08b..., d3dcompiler_47 0b382d5c...
  - not the dlls in `F:\cr\src\out\arm-pgo`: that build says subsystem 10.0 (venetium 0064 is not in that
    tree now), and rt 8.1 refuses an exe that asks for 10.0.
- krita's qt 6.11.3 fork: github.com/dimula73/qtbase, branch for-krita/6.11.3, 92 commits on top of
  v6.11.3. its angle commits bring the egl context back into the windows plugin. the code carries qt's own
  licence header (lgpl-3 / gpl-2 / gpl-3). gl stays loaded at run time: an app that never uses gl never
  loads libEGL / libGLESv2.
  - take: f5a65b7761 (recover angle, 22 files), 72a68d87fd, 927cee712e, 02216d26ba, 1efb3f6434,
    261c23275e, 1a543f2832, 77d2b02daf, 70086804f9.
  - maybe, if the others need them to apply: 7ad4a8bc17 (color space for es), 95bb9c74f1 (drops the
    opengl-dynamic define).
  - not diffed against 6.12.1 yet. krita ships x64 only, so arm32, rt 8.1, d3d9 and 9_x are new for it.
- qt's gles2 rhi backend runs on plain es 2.0 (qrhigles2.cpp says so), and qt quick bakes its shaders as
  glsl 100es by default (Qt6ShaderToolsMacros.cmake). so qt quick needs no qt code change for es 2.0.

what we add:

- pick the angle backend like venetium 0045 does: a d3d11 device at 9_3 or better -> d3d11, else d3d9.
  QT_ANGLE_PLATFORM=d3d9 / d3d11 / warp overrides it.
- qt quick on arm32 asks for opengl first (qt asks for d3d11 on windows), and falls back to the software
  backend when gl fails, so a qml app always starts.
- no static import of libEGL / libGLESv2 in any exe (check-pe on every test exe).
- the qml engine has no jit on windows arm32 (qt allows the arm jit only on linux, android, ios, qnx,
  vxworks). qml runs as bytecode plus qmlcachegen's ahead-of-time code. that is a cpu cost, not a gpu one.

the builds:

- a new sdk folder, `F:\qt-rt\sdk\qt6-arm32-static-gl`: qtbase with gl + egl, then qtshadertools and
  qtdeclarative, thinlto. the current `qt6-arm32-static` stays as it is.
- host-x64 gets qtshadertools and qtdeclarative (qsb, qmlcachegen and the other host tools).
- server tests need an x86 test build: the only non-arm angle on the server is venetium's x86 one
  (`F:\cr\src\out\x86-rt21`). it covers the egl plumbing and es 2.0 on warp. d3d9 runs on the server only
  while his rdp session is connected, and the 9_3 paths only run on arm32, so those wait for the tablets.

## steps

1. port the krita commits onto 6.12.1 (patch 0004) plus our backend pick, build the gl sdk for arm32 and
   x86, and qtshadertools + qtdeclarative. about 3 to 5 days.
2. server tests: a qt quick test app and a QOpenGLWidget test on the x86 build (warp, es 2.0 forced).
   about 2 days.
3. device kit: the same tests with an fps counter and the crash log, each run on d3d9, d3d11 and the
   software backend, on the surface rt (8.1) and the surface 2.
4. shader limits: a qt quick shader that does not fit shader model 2 or 9_3 gets a fix or a fallback.
   likely ones: outlined or styled distance field text, qt quick shapes, the multieffect blur.
5. pgo again, with a profile that covers qt quick.

all together about 2 to 4 weeks, with 2 or 3 device rounds.

## not first: qt's own d3d11 at 9_x

qt's d3d11 backend would need a level-9 smoke test, level-9 shader targets (vs_4_0_level_9_1), level-9
profiles in qsb, every qt quick shader rebuilt, and many feature level 11 limits reworked (about 400 to
800 lines). it would only help adreno (9_3). d3d11 at 9_1 on the tegra is unproven, and venetium never
used d3d11 there. maybe later, for the lumias.

## risks

- this angle has only run inside chromium's gpu process. a plain win32 app on the tegra or adreno is new.
- qt quick's shaders at shader model 2 are untested.
- the tegra 3 max texture size is 2048.
- angle windows can flicker while resizing. krita carries workarounds (02216d26ba, 1a543f2832, 77d2b02daf).
