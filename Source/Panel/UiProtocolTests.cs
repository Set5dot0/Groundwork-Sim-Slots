using System;
using System.Diagnostics;
using System.Globalization;
using System.IO.MemoryMappedFiles;

namespace GroundworkSlotMachine
{
    internal static class UiProtocolTests
    {
        public static void Main()
        {
            int pid = Process.GetCurrentProcess().Id;
            string name = "Local\\PaydirtSlots-" + pid.ToString(CultureInfo.InvariantCulture);
            using (MemoryMappedFile game = MemoryMappedFile.CreateNew(name, 72))
            using (MemoryMappedViewAccessor view = game.CreateViewAccessor())
            {
                Assert(SlotChannel.TryConnect(pid) == null, "reject uninitialized mapping");
                view.Write(0, 0x544f4c53u);
                view.Write(4, 2u);
                Assert(SlotChannel.TryConnect(pid) == null, "reject unknown protocol version");
                view.Write(4, 1u);

                using (SlotChannel channel = SlotChannel.TryConnect(pid))
                {
                    Assert(channel != null, "open initialized mapping");
                    Assert(!channel.HasHeartbeat && !channel.CabinetActive && !channel.BalanceReady, "inactive state");
                    view.Write(8, 1);
                    view.Write(12, 1);
                    const long balance = 2147491000L;
                    view.Write(16, balance);
                    view.Write(56, Stopwatch.GetTimestamp());
                    Assert(channel.HasHeartbeat && channel.CabinetActive && channel.BalanceReady, "eligible seat");
                    Assert(channel.Balance == balance, "64-bit company balance");

                    long deadline = Stopwatch.GetTimestamp() + 4L * Stopwatch.Frequency;
                    Assert(channel.Request(50, deadline) == 1, "publish sequence one");
                    Assert(view.ReadInt32(24) == 1 && view.ReadInt32(28) == 50 && view.ReadInt64(64) == deadline, "request payload");
                    Assert(view.ReadInt64(16) == balance && view.ReadInt32(32) == 0, "UI leaves game-owned fields alone");

                    view.Write(36, 1);
                    view.Write(40, 3);
                    view.Write(44, 3);
                    view.Write(48, 3);
                    view.Write(52, 1750);
                    view.Write(32, 1);
                    SlotReceipt receipt = channel.ReadReceipt();
                    Assert(channel.ResponseSequence == 1 && receipt.Status == 1 && receipt.Left == SlotSymbol.MineCart &&
                           receipt.Middle == SlotSymbol.MineCart && receipt.Right == SlotSymbol.MineCart &&
                           receipt.GrossPayout == 1750, "read settled payout");

                    view.Write(48, 7);
                    Assert(channel.ReadReceipt().Status == 3, "reject invalid symbol");
                    view.Write(36, 2);
                    Assert(channel.ReadReceipt().Status == 2 && channel.ReadReceipt().GrossPayout == 0, "insufficient funds status");
                    view.Write(56, Stopwatch.GetTimestamp() - 3L * Stopwatch.Frequency);
                    Assert(!channel.HasHeartbeat, "reject stale heartbeat");
                    view.Write(56, Stopwatch.GetTimestamp() + 3L * Stopwatch.Frequency);
                    Assert(!channel.HasHeartbeat, "reject future heartbeat");
                    view.Write(24, -1);
                    Assert(channel.Request(25, deadline) == 1, "skip reserved zero after wrap");
                }
            }
            Console.WriteLine("Paydirt Slots IPC tests passed.");
        }

        private static void Assert(bool result, string reason)
        {
            if (!result)
                throw new InvalidOperationException(reason);
        }
    }
}
