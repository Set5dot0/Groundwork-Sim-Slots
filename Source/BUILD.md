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

Build the Windows panel with a C# compiler targeting .NET Framework 4.5 or
later. For example, with Mono's compiler:

```sh
mcs -sdk:4.5 -langversion:5 -target:winexe -platform:x64 \
  -r:System.Windows.Forms -r:System.Drawing -out:PaydirtSlots.exe \
  Source/Panel/PaydirtSlots.cs Source/Panel/SlotWindow.cs Source/Panel/SlotMachine.cs
```

The native bridge accepts one request at a time while the local player
uses the cabinet. The native game thread settles the spin and returns
the new company balance to the panel.
