# Paydirt Slots

Buy the **Paydirt Slot Machine** for €1,000 from the Machine Dealer in Groundwork Simulator. The cabinet uses your single-player company balance and keeps its purchased identity in saves.

## Installation

[Download the Windows installer ZIP](https://github.com/Set5dot0/Groundwork-Sim-Slots/releases).

1. Close Groundwork Simulator and extract the ZIP.
2. Run **Install_Paydirt.cmd** and select the game's Steam installation.
3. Open **Machine Dealer → Machines & Equipment**, buy the cabinet, and approach it. Press **E** to use it.
4. Press **Shift+F6** to cycle the bet and **Shift+F7** to spin.

Version **v0.1.1** supports the Windows x64 **Groundwork Simulator 0.1.4.8** stock executable and its verified Menu Map Selector build. To clear a v0.1.0 install record after Steam updates the game, run **Remove_Paydirt.cmd** before installing v0.1.1. Removal preserves the updated executable and the user's saves. Choose the combined profile in Groundwork Mod Launcher to run Paydirt alongside mods that use the same native hooks.

## Build

See [Source/BUILD.md](Source/BUILD.md) for the native and Windows panel build instructions. The release ZIP contains the cabinet model, dealer card, compiled panel, and installer. Supply a stock Windows executable from your own game installation.

## Verification

The 0.1.4.8 stock and Menu Map Selector patch builds were checked for exact forward and reverse reconstruction. The native cabinet bridge fixture covers seat detection, spin settlement, insufficient funds, duplicate requests, and stale requests. Live Windows gameplay remains unverified.
