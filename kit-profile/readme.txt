qt rt profiling kit

the programs in bin-instr are counting builds (pgo): they are slower and bigger than normal, and
they write what qt's code did into prof\*.profraw when they exit. the final qt rt sdk is built from
those counts, so apps made with it start and draw faster on the tegras.

how to run:
1. copy the whole folder to the tablet (the desktop is fine), keep the tablet on power.
2. connect to the internet.
3. double-click run-profile.cmd. first the tour clicks through qt by itself (hands off, a few
   minutes), then the probe runs, then the gallery opens: use it for two or three minutes, then
   close it.
4. zip the prof and results folders and send them back.

run it normally, not as administrator (the tour only stopped in normal runs so far). if a program
stops early, results\*.events.txt says why (qt's own error messages land there).

run it on the surface rt (rt 8.1) and on the surface 2 if you can. each tablet makes its own
files; i merge them.

SHA256SUMS.txt has the checksums of the files in this kit.
