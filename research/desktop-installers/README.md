# Desktop installers: package size probes

DT-INS-00. Two standard-library scripts that produced the size figures in the [zero-cost and size study](../../docs/research/desktop-delivery-investigations/DT-INS-00/README.md). They read public release files and change nothing.

Work in a scratch directory outside the checkout. One macOS ZIP and its extracted PCK need about 4.7 GB.

```sh
TAG=v0.6.6
BASE=https://github.com/bultodepapas/OpenRCsimulator/releases/download/$TAG

# Member sizes of a release ZIP, without downloading it
python3 -I remote_zip_listing.py $BASE/openrc-simulator-$TAG-windows-x86_64.zip 8

# The macOS ZIP keeps the game data as a separate PCK
curl -sSL --fail -o mac.zip $BASE/openrc-simulator-$TAG-macos-universal.zip
unzip -q -j mac.zip "OpenRC Simulator.app/Contents/Resources/OpenRC Simulator.pck" -d .
python3 -I pck_inventory.py "OpenRC Simulator.pck"

# Whole-file compression; --long=31 needs about 4 GB of memory at level 19
gzip -9 -c "OpenRC Simulator.pck" | wc -c
zstd -3 --long=31 -T0 -c "OpenRC Simulator.pck" | wc -c
```

`pck_inventory.py` reads pack formats 2 to 4. The per-group table in the study compressed each group of files on its own with deflate 6 and `zstd -3 --long=31`.
