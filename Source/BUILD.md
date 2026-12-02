# Build Paydirt Slots

Use the composition source in Groundwork Mod Launcher v0.2.47 to reproduce
the two native executable variants shipped with Paydirt Slots v0.1.17.
Provide the Windows x64 Groundwork Simulator 0.1.4.8 files from your own
installation. On x86-64 Linux or WSL with Python 3, GCC and GNU binutils,
run the following from the extracted Paydirt Slots ZIP.

```sh
python3 -B /path/to/launcher/Composition/build_profile_deltas.py \
  --stock-exe /path/to/stock/game.exe \
  --selector-exe /path/to/menu-selector/game.exe \
  --slots . --profile slots --output ./profiles
```

The generated `profiles/slots.json` contains the assets and reversible
deltas for both variants. The installer manifest also records verified
panel and previous-release hashes used during installation and removal.

Build the Windows panel with Go 1.24 or newer. From the extracted ZIP
root on Linux or WSL:

```sh
cd Source/Panel
GOOS=windows GOARCH=amd64 CGO_ENABLED=0 go build -trimpath -buildvcs=false \
  -ldflags "-s -w -H windowsgui" -o ../../PaydirtSlots.exe .
```

On Windows x64, run the same `go build` command without the environment
variable assignments. The panel uses the Go standard library.

The cabinet GLB included in the ZIP already contains the marker used by the
cabinet-specific hitch hook. After preparing a replacement cabinet model,
run `Source/Cabinet/mark_cabinet_glb.py` on the new GLB before rebuilding.

The native bridge accepts one request at a time while the local player
uses the cabinet. The native game thread settles the spin and returns
the new company balance to the panel.
