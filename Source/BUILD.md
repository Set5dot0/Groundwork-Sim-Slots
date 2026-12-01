# Build Paydirt Slots

The native modules build with Python 3, Pillow, GCC and GNU binutils on
x86-64 Linux or WSL. Provide an original Windows game.exe from your
Groundwork Simulator 0.1.4.8 installation. Run from the extracted ZIP root.

```sh
python3 -B Source/Cabinet/build.py \
  --original /path/to/game.exe \
  --model Paydirt_Cabinet_Groundwork.glb \
  --dealer-card Paydirt_Dealer_Card.png \
  --extra-module Source/Cabinet/seat.json \
  --extra-module Source/Bridge/bridge.json \
  --extra-module Source/Economy/paydirt_economy.json \
  --work build
```

The build recognizes the supported 0.1.4.8 Menu Map Selector executable
through an additional `--menu-selector /path/to/game.exe` argument.
It writes `build/Paydirt_Native_Data.json` and local patched game fixtures.
The release installer adds the built panel's SHA-256 to the manifest under
`supportFiles`. Keep the original game files from your own installation.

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
