using System;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.IO.MemoryMappedFiles;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

namespace GroundworkSlotMachine
{
    internal static class PaydirtSlots
    {
        [STAThread]
        private static void Main(string[] args)
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);

            if (args.Length == 1 && args[0] == "--preview")
            {
                Application.Run(new SlotWindow(true));
                return;
            }

            int gameId;
            if (args.Length != 1 || !int.TryParse(args[0], NumberStyles.None, CultureInfo.InvariantCulture, out gameId) || gameId <= 0)
            {
                MessageBox.Show("Enter the Paydirt cabinet in Groundwork, or run PaydirtSlots.exe --preview.", "Paydirt Slots");
                return;
            }

            try
            {
                bool firstInstance;
                string instanceName = "Local\\PaydirtSlots-Overlay-" + gameId.ToString(CultureInfo.InvariantCulture);
                using (var instance = new Mutex(true, instanceName, out firstInstance))
                using (Process game = Process.GetProcessById(gameId))
                {
                    if (!firstInstance)
                        return;
                    try
                    {
                        if (string.Equals(game.ProcessName, "game", StringComparison.OrdinalIgnoreCase))
                        {
                            using (var controller = new GameSlotSession(game))
                                Application.Run(controller);
                        }
                    }
                    finally { instance.ReleaseMutex(); }
                }
            }
            catch (ArgumentException) { } // The game closed before the helper started.
            catch (InvalidOperationException) { }
        }
    }

    internal sealed class GameSlotSession : ApplicationContext
    {
        private readonly Process game;
        private readonly SlotWindow window;
        private readonly System.Windows.Forms.Timer poll;
        private readonly long startedAt = Stopwatch.GetTimestamp();
        private SlotChannel channel;
        private long retryAt;
        private int pendingSequence;
        private long deadline;

        public GameSlotSession(Process game)
        {
            this.game = game;
            window = new SlotWindow(false);
            window.SpinRequested += RequestSpin;
            window.FormClosed += delegate { ExitThread(); };
            poll = new System.Windows.Forms.Timer { Interval = 32 };
            poll.Tick += Poll;
            poll.Start();
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing)
            {
                poll.Dispose();
                window.Dispose();
                if (channel != null)
                    channel.Dispose();
            }
            base.Dispose(disposing);
        }

        private void Poll(object sender, EventArgs args)
        {
            if (game.HasExited)
            {
                ExitThread();
                return;
            }

            long now = Stopwatch.GetTimestamp();
            if (channel == null && now >= retryAt)
            {
                channel = SlotChannel.TryConnect(game.Id);
                retryAt = now + Stopwatch.Frequency / 2;
                if (channel != null && channel.RequestSequence != channel.ResponseSequence)
                {
                    pendingSequence = channel.RequestSequence;
                    deadline = channel.RequestDeadline;
                    window.BeginSpin();
                }
            }
            if (channel == null)
            {
                // A live helper only runs when the game's mod channel exists.
                if (now - startedAt >= Stopwatch.Frequency * 15L)
                    ExitThread();
                return;
            }

            if (pendingSequence != 0 && channel.ResponseSequence == pendingSequence)
            {
                Thread.MemoryBarrier();
                SlotReceipt receipt = channel.ReadReceipt();
                pendingSequence = 0;
                window.FinishSpin(receipt);
            }
            else if (pendingSequence != 0 && now >= deadline)
            {
                window.WaitForSettlement();
            }

            bool fresh = channel.HasHeartbeat;
            bool canUseCabinet = fresh && channel.CabinetActive;
            bool balanceReady = canUseCabinet && channel.BalanceReady;
            window.UpdateCompanyBalance(balanceReady, balanceReady ? channel.Balance : 0L);
            IntPtr foreground = ForegroundWindow.ForProcess(game.Id);
            window.SetGameVisibility(canUseCabinet, foreground);
        }

        private void RequestSpin(object sender, EventArgs args)
        {
            if (pendingSequence != 0 || channel == null || !channel.HasHeartbeat || !channel.CabinetActive ||
                !channel.BalanceReady || ForegroundWindow.ForProcess(game.Id) == IntPtr.Zero)
                return;

            if (channel.RequestSequence != channel.ResponseSequence)
                return;

            deadline = Stopwatch.GetTimestamp() + Stopwatch.Frequency * 4L;
            pendingSequence = channel.Request(window.Bet, deadline);
            window.BeginSpin();
        }
    }

    internal struct SlotReceipt
    {
        public int Status;
        public SlotSymbol Left;
        public SlotSymbol Middle;
        public SlotSymbol Right;
        public int GrossPayout;

        public static SlotReceipt FromPreview(SlotSpin spin)
        {
            if (spin == null)
                return new SlotReceipt { Status = 2 };
            return new SlotReceipt
            {
                Status = 1, Left = spin.Left, Middle = spin.Middle, Right = spin.Right,
                GrossPayout = spin.GrossPayout
            };
        }
    }

    internal sealed class SlotChannel : IDisposable
    {
        private const uint Magic = 0x544f4c53u;
        private const uint Version = 1u;
        private const int Size = 72;
        private readonly MemoryMappedFile mapping;
        private readonly MemoryMappedViewAccessor view;

        private SlotChannel(MemoryMappedFile mapping, MemoryMappedViewAccessor view)
        {
            this.mapping = mapping;
            this.view = view;
        }

        public static SlotChannel TryConnect(int gameId)
        {
            MemoryMappedFile file = null;
            MemoryMappedViewAccessor accessor = null;
            try
            {
                file = MemoryMappedFile.OpenExisting("Local\\PaydirtSlots-" + gameId.ToString(CultureInfo.InvariantCulture), MemoryMappedFileRights.ReadWrite);
                accessor = file.CreateViewAccessor(0, Size, MemoryMappedFileAccess.ReadWrite);
                if (accessor.ReadUInt32(0) == Magic && accessor.ReadUInt32(4) == Version)
                    return new SlotChannel(file, accessor);
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
            catch (ArgumentException) { }

            if (accessor != null)
                accessor.Dispose();
            if (file != null)
                file.Dispose();
            return null;
        }

        public bool CabinetActive { get { return view.ReadInt32(8) == 1; } }
        public bool BalanceReady { get { return view.ReadInt32(12) == 1; } }
        public long Balance { get { return view.ReadInt64(16); } }
        public int RequestSequence { get { return view.ReadInt32(24); } }
        public int ResponseSequence { get { return view.ReadInt32(32); } }
        public long RequestDeadline { get { return view.ReadInt64(64); } }

        public bool HasHeartbeat
        {
            get
            {
                long heartbeat = view.ReadInt64(56);
                long now = Stopwatch.GetTimestamp();
                bool fresh = heartbeat > 0 && heartbeat <= now && now - heartbeat < Stopwatch.Frequency * 2L;
                if (fresh)
                    Thread.MemoryBarrier();
                return fresh;
            }
        }

        public int Request(int bet, long deadline)
        {
            int sequence = unchecked(RequestSequence + 1);
            if (sequence == 0)
                sequence = 1;
            view.Write(28, bet);
            view.Write(64, deadline);
            Thread.MemoryBarrier();
            view.Write(24, sequence);
            return sequence;
        }

        public SlotReceipt ReadReceipt()
        {
            int status = view.ReadInt32(36);
            if (status != 1)
                return new SlotReceipt { Status = status == 2 ? 2 : 3 };

            int left = view.ReadInt32(40);
            int middle = view.ReadInt32(44);
            int right = view.ReadInt32(48);
            int gross = view.ReadInt32(52);
            if (!ValidSymbol(left) || !ValidSymbol(middle) || !ValidSymbol(right) || gross < 0)
                return new SlotReceipt { Status = 3 };

            return new SlotReceipt
            {
                Status = status, Left = (SlotSymbol)left, Middle = (SlotSymbol)middle,
                Right = (SlotSymbol)right, GrossPayout = gross
            };
        }

        private static bool ValidSymbol(int symbol)
        {
            return symbol >= (int)SlotSymbol.Rock && symbol <= (int)SlotSymbol.Jackpot;
        }

        public void Dispose()
        {
            view.Dispose();
            mapping.Dispose();
        }
    }

    internal static class ForegroundWindow
    {
        [DllImport("user32.dll")]
        private static extern IntPtr GetForegroundWindow();

        [DllImport("user32.dll")]
        private static extern uint GetWindowThreadProcessId(IntPtr window, out uint processId);

        public static IntPtr ForProcess(int processId)
        {
            IntPtr foreground = GetForegroundWindow();
            uint currentProcess;
            GetWindowThreadProcessId(foreground, out currentProcess);
            return currentProcess == (uint)processId ? foreground : IntPtr.Zero;
        }
    }
}
