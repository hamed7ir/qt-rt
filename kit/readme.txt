qt rt test kit

this checks the qt 6.12.1 arm32 sdk on the tablet: surface rt or surface 2, windows rt 8.1 or
windows 10 arm32 15035. nothing gets installed.

the programs:
- qtrt-probe.exe runs about 40 checks (windows version, screen and dpi, styles, fonts, text,
  locale, time zone, files and settings, threads, c++ exceptions, sqlite, xml, process,
  images, clipboard, dns and https) and writes a report.
- gallery.exe is qt's widgets gallery. look at it and click around.
- qtrt-tour.exe clicks through styles, lists, text and dialogs by itself.
- qtrt-vlcqt.exe checks the qt parts vlc's interface needs: svg pictures and icons, the jpeg and
  ico formats, the windows style and qt's private headers. it runs a few seconds, no window.
- bin\cmake and bin\qmake have the same programs, built once with cmake and once with qmake.
  both have to work, because fort firewall rt and vlc build with qmake.

how to run:
1. copy the whole folder to the tablet, for example to the desktop.
2. connect to the internet (the probe does a dns lookup and an https request to api.github.com).
3. double-click run-tests.cmd. the probes run on their own (about a minute each), then the
   gallery opens twice. close it each time.
4. zip the results folder and send it back.

if a program does not start or crashes:
- right-click dumps-on.cmd, run as administrator. it turns on crash dumps only for
  qtrt-probe.exe, gallery.exe and qtrt-tour.exe. then run run-tests.cmd again (not as
  administrator).
- afterwards right-click dumps-off.cmd, run as administrator. it puts things back.
- the dumps are in results\dumps. send them too.

the kit also copies three small system files (mscms.dll, authz.dll and odbc32.dll) into
results\dlls, so i can check the programs against your windows. nothing else from the tablet is
copied.

SHA256SUMS.txt has the checksums of the files in this kit.
