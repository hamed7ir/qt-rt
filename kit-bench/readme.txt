qt rt bench kit

this shows how much faster qt got from pgo (the counts from your profiling runs). the same tour
runs built two ways: bin\lto = thinlto only, bin\pgo = thinlto + pgo, in turn, three times each.
first the pgo build of the probe checks that everything still works (it needs internet).

how to run:
1. copy the folder to the tablet, keep it on power, connect to the internet.
2. double-click run-bench.cmd (not as administrator) and leave the tablet alone, about 10 minutes.
3. zip the results folder and send it back. bench-summary.txt has the total time of each run.

if you can, run it on both tablets.

SHA256SUMS.txt has the checksums of the files in this kit.
