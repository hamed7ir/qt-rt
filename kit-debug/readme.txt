qt rt debug kit 3

in test kit 2 and profiling kit 2 the tour (qtrt-tour.exe) stopped right at the start on your
surface 2, while in kit 1 it ran fine. this kit finds out where it stops.

how to run:
1. copy the folder to the surface 2.
2. right-click run-debug.cmd, run as administrator. it runs the old tour from kit 1 and the
   new tour (cmake and qmake builds), each by itself, hands off, about a minute each.
   crash dumps are on only for qtrt-tour.exe while it runs, and off again at the end.
3. zip the results folder and send it back (the dumps can be big; 7z is fine).

if you also have the surface rt at hand, run it there too and send both result folders.

SHA256SUMS.txt has the checksums of the files in this kit.
