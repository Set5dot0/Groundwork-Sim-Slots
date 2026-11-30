using System;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.Globalization;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace GroundworkSlotMachine
{
    internal sealed class SlotWindow : Form
    {
        private static readonly int[] Bets = { 25, 50, 100 };
        private static readonly string[] SymbolNames = { "Rock", "Shovel", "Gold pan", "Mine cart", "Nugget", "Jackpot" };
        private static readonly int[] ReelStopDelays = { 260, 420, 580 };
        private static readonly Color Background = Color.FromArgb(27, 34, 30);
        private static readonly Color Surface = Color.FromArgb(38, 46, 40);
        private static readonly Color Frame = Color.FromArgb(75, 83, 67);
        private static readonly Color DarkInk = Color.FromArgb(44, 36, 25);
        private static readonly Color Brass = Color.FromArgb(232, 174, 86);
        private static readonly Color LightInk = Color.FromArgb(246, 237, 218);
        private static readonly Color Muted = Color.FromArgb(178, 190, 173);
        private static readonly Color Success = Color.FromArgb(194, 222, 148);
        private static readonly Color Warning = Color.FromArgb(247, 164, 133);
        private const int WindowWidth = 482;
        private const int WindowHeight = 446;
        private const int HotkeyBet = 0x50d1;
        private const int HotkeySpin = 0x50d2;

        private readonly bool preview;
        private readonly Timer animation;
        private readonly Font title = new Font("Segoe UI", 25.0f, FontStyle.Bold, GraphicsUnit.Pixel);
        private readonly Font heading = new Font("Segoe UI", 13.0f, FontStyle.Bold, GraphicsUnit.Pixel);
        private readonly Font body = new Font("Segoe UI", 13.0f, FontStyle.Regular, GraphicsUnit.Pixel);
        private readonly Font balanceFont = new Font("Segoe UI", 26.0f, FontStyle.Bold, GraphicsUnit.Pixel);
        private readonly Font reelFont = new Font("Segoe UI", 16.0f, FontStyle.Bold, GraphicsUnit.Pixel);
        private readonly SlotSymbol[] resultSymbols = { SlotSymbol.GoldPan, SlotSymbol.Nugget, SlotSymbol.MineCart };
        private int betIndex;
        private int grossPayout;
        private bool balanceReady;
        private long balance;
        private long displayedBalance;
        private bool spinning;
        private bool delayed;
        private long spinStarted;
        private long receiptAt;
        private bool betHotkey;
        private bool spinHotkey;
        private bool previewSpinKeyDown;
        private string status = "Choose a bet to spin.";
        private Color statusColor = Muted;

        public SlotWindow(bool preview)
        {
            this.preview = preview;
            AutoScaleMode = AutoScaleMode.None;
            ClientSize = new Size(WindowWidth, WindowHeight);
            DoubleBuffered = true;
            ResizeRedraw = true;
            BackColor = Background;
            FormBorderStyle = FormBorderStyle.None;
            MaximizeBox = false;
            MinimizeBox = false;
            ShowInTaskbar = preview;
            TopMost = !preview;
            StartPosition = preview ? FormStartPosition.CenterScreen : FormStartPosition.Manual;
            base.Text = "Paydirt Slots";
            KeyPreview = preview;
            animation = new Timer { Interval = 24 };
            animation.Tick += Animate;
            if (preview)
                UpdateCompanyBalance(true, 2500);
        }

        public event EventHandler SpinRequested;
        public int Bet { get { return Bets[betIndex]; } }
        protected override bool ShowWithoutActivation { get { return !preview; } }

        protected override CreateParams CreateParams
        {
            get
            {
                CreateParams parameters = base.CreateParams;
                if (!preview)
                    parameters.ExStyle |= 0x08000000 | 0x00000080; // WS_EX_NOACTIVATE and WS_EX_TOOLWINDOW.
                return parameters;
            }
        }

        public void SetGameVisibility(bool cabinetActive, IntPtr gameWindow)
        {
            if (!cabinetActive || gameWindow == IntPtr.Zero)
            {
                if (Visible)
                {
                    UnregisterShortcuts();
                    Hide();
                }
                return;
            }

            Rectangle screen = Screen.FromHandle(gameWindow).WorkingArea;
            SurfaceRect gameBounds;
            if (GetWindowRect(gameWindow, out gameBounds))
            {
                Rectangle insideGame = Rectangle.Intersect(screen, Rectangle.FromLTRB(gameBounds.Left, gameBounds.Top, gameBounds.Right, gameBounds.Bottom));
                if (insideGame.Width >= Width + 24 && insideGame.Height >= Height + 24)
                    screen = insideGame;
            }

            var corner = new Point(Math.Max(screen.Left, screen.Right - Width - 18), Math.Max(screen.Top, screen.Bottom - Height - 32));
            if (Location != corner)
                Location = corner;
            if (!Visible)
            {
                Show();
                RegisterShortcuts();
            }
        }

        public void UpdateCompanyBalance(bool ready, long value)
        {
            if (balanceReady != ready || balance != value)
            {
                balanceReady = ready;
                balance = value;
                if (!spinning)
                    displayedBalance = value;
                Invalidate();
            }
        }

        public void BeginSpin()
        {
            spinning = true;
            delayed = false;
            spinStarted = Stopwatch.GetTimestamp();
            receiptAt = 0;
            grossPayout = 0;
            SetStatus("Reels spinning…", Muted);
            animation.Start();
        }

        public void FinishSpin(SlotReceipt receipt)
        {
            if (receipt.Status == 1)
            {
                resultSymbols[0] = receipt.Left;
                resultSymbols[1] = receipt.Middle;
                resultSymbols[2] = receipt.Right;
                grossPayout = receipt.GrossPayout;
                delayed = false;
                receiptAt = Stopwatch.GetTimestamp();
                animation.Start();
                return;
            }

            StopAnimation();
            if (receipt.Status == 2)
                SetStatus(preview ? "Insufficient preview funds." : "Insufficient company funds.", Warning);
            else
                SetStatus("Cabinet unavailable. Try again when it reconnects.", Warning);
        }

        public void WaitForSettlement()
        {
            if (!delayed)
            {
                delayed = true;
                animation.Stop();
                SetStatus("Awaiting game confirmation…", Warning);
            }
        }

        protected override void OnPaint(PaintEventArgs args)
        {
            base.OnPaint(args);
            Graphics graphics = args.Graphics;
            graphics.SmoothingMode = SmoothingMode.AntiAlias;
            graphics.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
            graphics.Clear(Background);

            Fill(graphics, Brass, new Rectangle(0, 0, WindowWidth, 4));
            Stroke(graphics, Frame, new Rectangle(0, 3, WindowWidth - 1, WindowHeight - 4));
            PaintHeader(graphics);
            PaintCabinet(graphics);
            PaintControls(graphics);
            PaintPaytable(graphics);
        }

        private void PaintHeader(Graphics graphics)
        {
            Draw(graphics, "PAYDIRT SLOTS", title, LightInk, new Rectangle(20, 15, 272, 34), ContentAlignment.MiddleLeft);
            if (preview)
            {
                Draw(graphics, "PREVIEW", heading, Brass, new Rectangle(364, 19, 67, 25), ContentAlignment.MiddleRight);
                Draw(graphics, "×", title, Muted, CloseBounds, ContentAlignment.MiddleCenter);
            }

            var balanceBox = new Rectangle(20, 60, 442, 51);
            Fill(graphics, Surface, balanceBox);
            Stroke(graphics, Frame, balanceBox);
            Fill(graphics, Brass, new Rectangle(20, 60, 3, 52));
            string label = preview ? "PREVIEW BALANCE" : "COMPANY BALANCE";
            Draw(graphics, label, heading, Muted, new Rectangle(37, 60, 168, 51), ContentAlignment.MiddleLeft);
            string amount = balanceReady ? Amount(displayedBalance) : "Syncing…";
            Draw(graphics, amount, balanceFont, LightInk, new Rectangle(200, 60, 244, 51), ContentAlignment.MiddleRight);
        }

        private void PaintCabinet(Graphics graphics)
        {
            var bezel = new Rectangle(20, 124, 442, 112);
            Fill(graphics, Color.FromArgb(18, 24, 20), bezel);
            Stroke(graphics, Frame, bezel);
            Fill(graphics, Brass, new Rectangle(21, 179, 5, 2));
            Fill(graphics, Brass, new Rectangle(457, 179, 5, 2));

            long now = Stopwatch.GetTimestamp();
            for (int index = 0; index < resultSymbols.Length; ++index)
            {
                var well = new Rectangle(30 + index * 143, 134, 135, 92);
                using (var background = new LinearGradientBrush(well, Color.FromArgb(182, 166, 127), Color.FromArgb(241, 225, 185), 90f))
                {
                    background.Blend = new Blend { Factors = new[] { 0f, 1f, 0.1f }, Positions = new[] { 0f, 0.5f, 1f } };
                    graphics.FillRectangle(background, well);
                }

                GraphicsState clipped = graphics.Save();
                graphics.SetClip(well);
                bool moving = spinning && !delayed && (receiptAt == 0 || ElapsedMilliseconds(receiptAt, now) < ReelStopDelays[index]);
                if (moving)
                {
                    long ticks = ElapsedMilliseconds(spinStarted, now) + index * 57;
                    int frame = (int)(ticks / 85);
                    int offset = (int)(ticks % 85) * well.Height / 85;
                    DrawReelSymbol(graphics, (SlotSymbol)((frame + index) % SymbolNames.Length), well, offset);
                    DrawReelSymbol(graphics, (SlotSymbol)((frame + index + 1) % SymbolNames.Length), well, offset - well.Height);
                }
                else
                {
                    DrawReelSymbol(graphics, resultSymbols[index], well, 0);
                }
                graphics.Restore(clipped);
                Stroke(graphics, Color.FromArgb(90, 76, 48), well);
            }
        }

        private void DrawReelSymbol(Graphics graphics, SlotSymbol symbol, Rectangle well, int offset)
        {
            Symbols.Paint(graphics, symbol, well.Left + well.Width / 2, well.Top + 35 + offset, 46, DarkInk, Brass);
            var label = new Rectangle(well.Left + 4, well.Top + 61 + offset, well.Width - 8, 23);
            Draw(graphics, SymbolNames[(int)symbol].ToUpperInvariant(), reelFont, DarkInk, label, ContentAlignment.MiddleCenter);
        }

        private void PaintControls(Graphics graphics)
        {
            Draw(graphics, "BET", heading, Muted, new Rectangle(20, 247, 31, 33), ContentAlignment.MiddleLeft);
            for (int index = 0; index < Bets.Length; ++index)
            {
                Rectangle box = BetBounds(index);
                bool selected = index == betIndex;
                Fill(graphics, selected ? Color.FromArgb(90, 70, 39) : Surface, box);
                Stroke(graphics, selected ? Brass : Frame, box);
                Draw(graphics, Amount(Bets[index]), heading, selected ? LightInk : Muted, box, ContentAlignment.MiddleCenter);
            }

            bool canSpin = balanceReady && !spinning;
            Fill(graphics, canSpin ? Brass : Surface, SpinBounds);
            Stroke(graphics, canSpin ? Color.FromArgb(255, 204, 118) : Frame, SpinBounds);
            string spinLabel = delayed ? "AWAITING GAME" : spinning ? "SPINNING" : "SPIN";
            Draw(graphics, spinLabel, heading, canSpin ? DarkInk : Muted, SpinBounds, ContentAlignment.MiddleCenter);
            Draw(graphics, status, body, statusColor, new Rectangle(20, 287, 310, 25), ContentAlignment.MiddleLeft);
            string payout = spinning ? "PAYOUT  —" : "PAYOUT  " + Amount(grossPayout);
            Draw(graphics, payout, heading, grossPayout > 0 && !spinning ? Success : Muted, new Rectangle(315, 287, 147, 25), ContentAlignment.MiddleRight);
        }

        private void PaintPaytable(Graphics graphics)
        {
            Fill(graphics, Surface, new Rectangle(20, 322, 442, 106));
            Stroke(graphics, Frame, new Rectangle(20, 322, 442, 106));
            Draw(graphics, "PAYTABLE", heading, Brass, new Rectangle(32, 329, 98, 18), ContentAlignment.MiddleLeft);
            Draw(graphics, "Matching triples", body, Muted, new Rectangle(257, 329, 191, 18), ContentAlignment.MiddleRight);

            for (int index = 0; index < SymbolNames.Length; ++index)
            {
                var symbol = (SlotSymbol)index;
                int left = 32 + index % 3 * 141;
                int top = 351 + index / 3 * 23;
                Symbols.Paint(graphics, symbol, left + 8, top + 10, 16, Muted, Brass);
                Draw(graphics, SymbolNames[index], body, LightInk, new Rectangle(left + 20, top, 73, 20), ContentAlignment.MiddleLeft);
                Draw(graphics, "×" + SlotMachine.GetTripleMultiplier(symbol), heading, Brass, new Rectangle(left + 89, top, 41, 20), ContentAlignment.MiddleRight);
            }

            Draw(graphics, "Matching left pair  ×" + SlotMachine.LeftPairMultiplier, body, Muted, new Rectangle(32, 400, 180, 20), ContentAlignment.MiddleLeft);
            if (!preview && betHotkey && spinHotkey)
                Draw(graphics, "Shift+F6 Bet   Shift+F7 Spin", body, Muted, new Rectangle(220, 400, 228, 20), ContentAlignment.MiddleRight);
            if (preview)
                Draw(graphics, "Space to spin", body, Muted, new Rectangle(260, 400, 188, 20), ContentAlignment.MiddleRight);
        }

        private static Rectangle CloseBounds { get { return new Rectangle(432, 15, 33, 33); } }
        private static Rectangle SpinBounds { get { return new Rectangle(274, 245, 188, 37); } }
        private static Rectangle BetBounds(int index) { return new Rectangle(61 + index * 66, 247, 59, 33); }

        protected override void OnMouseDown(MouseEventArgs args)
        {
            base.OnMouseDown(args);
            if (args.Button != MouseButtons.Left)
                return;
            if (preview && CloseBounds.Contains(args.Location))
            {
                Close();
                return;
            }
            if (SpinBounds.Contains(args.Location))
                ClickSpin();
            for (int index = 0; index < Bets.Length; ++index)
            {
                if (BetBounds(index).Contains(args.Location))
                    ChooseBet(index);
            }
        }

        protected override void OnKeyDown(KeyEventArgs args)
        {
            base.OnKeyDown(args);
            if (preview && (args.KeyCode == Keys.Space || args.KeyCode == Keys.Enter))
            {
                if (!previewSpinKeyDown)
                {
                    previewSpinKeyDown = true;
                    ClickSpin();
                }
                args.Handled = true;
            }
            if (preview && args.KeyCode == Keys.Escape)
                Close();
        }

        protected override void OnKeyUp(KeyEventArgs args)
        {
            base.OnKeyUp(args);
            if (args.KeyCode == Keys.Space || args.KeyCode == Keys.Enter)
                previewSpinKeyDown = false;
        }

        protected override void WndProc(ref Message message)
        {
            if (!preview && message.Msg == 0x0021) // WM_MOUSEACTIVATE.
            {
                message.Result = new IntPtr(3); // MA_NOACTIVATE.
                return;
            }
            if (!preview && message.Msg == 0x0312) // WM_HOTKEY.
            {
                if (message.WParam.ToInt32() == HotkeyBet)
                    ChooseBet((betIndex + 1) % Bets.Length);
                else if (message.WParam.ToInt32() == HotkeySpin)
                    ClickSpin();
                return;
            }
            base.WndProc(ref message);
        }

        private void ChooseBet(int index)
        {
            if (!spinning)
            {
                betIndex = index;
                Invalidate();
            }
        }

        private void ClickSpin()
        {
            if (!balanceReady || spinning)
                return;
            if (!preview)
            {
                EventHandler request = SpinRequested;
                if (request != null)
                    request(this, EventArgs.Empty);
                return;
            }

            BeginSpin();
            SlotSpin result;
            SlotMachine.TrySpin(Bet, ApplyPreviewTransaction, out result);
            FinishSpin(SlotReceipt.FromPreview(result));
        }

        private bool ApplyPreviewTransaction(int minimum, int delta)
        {
            if (balance < minimum)
                return false;
            UpdateCompanyBalance(true, balance + delta);
            return true;
        }

        private void Animate(object sender, EventArgs args)
        {
            if (receiptAt != 0 && ElapsedMilliseconds(receiptAt, Stopwatch.GetTimestamp()) >= ReelStopDelays[2])
            {
                StopAnimation();
                SetStatus(grossPayout > 0 ? "Payout added." : "No match. Try another spin.", grossPayout > 0 ? Success : Muted);
            }
            Invalidate();
        }

        private void StopAnimation()
        {
            spinning = false;
            delayed = false;
            receiptAt = 0;
            displayedBalance = balance;
            animation.Stop();
        }

        private void SetStatus(string message, Color color)
        {
            status = message;
            statusColor = color;
            Invalidate();
        }

        private void RegisterShortcuts()
        {
            const uint shiftWithoutRepeat = 0x4004;
            betHotkey = RegisterHotKey(Handle, HotkeyBet, shiftWithoutRepeat, (uint)Keys.F6);
            spinHotkey = RegisterHotKey(Handle, HotkeySpin, shiftWithoutRepeat, (uint)Keys.F7);
            Invalidate();
        }

        private void UnregisterShortcuts()
        {
            if (betHotkey)
                UnregisterHotKey(Handle, HotkeyBet);
            if (spinHotkey)
                UnregisterHotKey(Handle, HotkeySpin);
            betHotkey = false;
            spinHotkey = false;
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing)
            {
                if (IsHandleCreated)
                    UnregisterShortcuts();
                animation.Dispose();
                title.Dispose();
                heading.Dispose();
                body.Dispose();
                balanceFont.Dispose();
                reelFont.Dispose();
            }
            base.Dispose(disposing);
        }

        private static long ElapsedMilliseconds(long from, long to) { return (to - from) * 1000 / Stopwatch.Frequency; }
        private static string Amount(long amount) { return amount.ToString("N0", CultureInfo.CurrentCulture); }

        private static void Fill(Graphics graphics, Color color, Rectangle bounds)
        {
            using (var brush = new SolidBrush(color))
                graphics.FillRectangle(brush, bounds);
        }

        private static void Stroke(Graphics graphics, Color color, Rectangle bounds)
        {
            using (var pen = new Pen(color))
                graphics.DrawRectangle(pen, bounds);
        }

        private static void Draw(Graphics graphics, string value, Font font, Color color, Rectangle bounds, ContentAlignment align)
        {
            using (var brush = new SolidBrush(color))
            using (var format = new StringFormat { LineAlignment = StringAlignment.Center, Trimming = StringTrimming.EllipsisCharacter })
            {
                format.Alignment = align == ContentAlignment.MiddleCenter ? StringAlignment.Center :
                    align == ContentAlignment.MiddleRight ? StringAlignment.Far : StringAlignment.Near;
                graphics.DrawString(value, font, brush, bounds, format);
            }
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct SurfaceRect
        {
            public int Left, Top, Right, Bottom;
        }

        [DllImport("user32.dll")]
        private static extern bool GetWindowRect(IntPtr window, out SurfaceRect bounds);

        [DllImport("user32.dll")]
        private static extern bool RegisterHotKey(IntPtr window, int id, uint modifiers, uint key);

        [DllImport("user32.dll")]
        private static extern bool UnregisterHotKey(IntPtr window, int id);
    }

    internal static class Symbols
    {
        public static void Paint(Graphics graphics, SlotSymbol symbol, float x, float y, int size, Color ink, Color accent)
        {
            GraphicsState saved = graphics.Save();
            graphics.TranslateTransform(x, y);
            graphics.ScaleTransform(size / 40f, size / 40f);
            using (var pen = new Pen(ink, 2.6f) { LineJoin = LineJoin.Round, StartCap = LineCap.Round, EndCap = LineCap.Round })
            using (var detail = new Pen(ink, 1.9f) { LineJoin = LineJoin.Round, StartCap = LineCap.Round, EndCap = LineCap.Round })
            using (var fill = new SolidBrush(accent))
            {
                switch (symbol)
                {
                    case SlotSymbol.Rock:
                        graphics.DrawPolygon(pen, Points(-16, 9, -12, -5, -4, -13, 8, -12, 16, -2, 17, 9, 7, 14, -9, 13));
                        graphics.DrawLines(detail, Points(-12, -5, -4, -4, 6, -7, 16, -2));
                        graphics.DrawLines(detail, Points(-4, -4, 2, 5, 7, 14));
                        break;
                    case SlotSymbol.Shovel:
                        graphics.DrawLine(pen, -9, -7, 6, 7);
                        graphics.DrawPolygon(detail, Points(-14, -6, -18, -11, -13, -16, -8, -11));
                        graphics.FillPolygon(fill, Points(2, 8, 9, 1, 16, 7, 17, 13, 11, 17, 4, 15));
                        graphics.DrawPolygon(pen, Points(2, 8, 9, 1, 16, 7, 17, 13, 11, 17, 4, 15));
                        break;
                    case SlotSymbol.GoldPan:
                        graphics.FillEllipse(fill, -16, -9, 32, 17);
                        graphics.DrawEllipse(pen, -17, -11, 34, 20);
                        graphics.DrawArc(detail, -12, -6, 24, 11, 10, 160);
                        graphics.DrawLines(pen, Points(-16, 1, -11, 11, -6, 13, 7, 13, 12, 10, 16, 1));
                        break;
                    case SlotSymbol.MineCart:
                        graphics.DrawPolygon(pen, Points(-17, -8, 15, -8, 11, 6, -11, 6));
                        graphics.DrawLines(detail, Points(-13, -9, -7, -15, -2, -12, 5, -16, 12, -9));
                        graphics.DrawEllipse(detail, -11, 8, 7, 7);
                        graphics.DrawEllipse(detail, 4, 8, 7, 7);
                        graphics.DrawLine(detail, -19, 17, 19, 17);
                        break;
                    case SlotSymbol.Nugget:
                        graphics.FillPolygon(fill, Points(-15, 3, -12, -7, -3, -13, 10, -10, 15, -2, 11, 10, -1, 14, -12, 10));
                        graphics.DrawPolygon(pen, Points(-15, 3, -12, -7, -3, -13, 10, -10, 15, -2, 11, 10, -1, 14, -12, 10));
                        graphics.DrawLines(detail, Points(-12, -7, -4, 0, 4, 3, 11, 10));
                        graphics.DrawLines(detail, Points(-4, 0, 2, -7, 10, -10));
                        break;
                    default:
                        PointF[] star = Points(0, -17, 4, -6, 15, -5, 7, 3, 10, 15, 0, 9, -10, 15, -7, 3, -15, -5, -4, -6);
                        graphics.FillPolygon(fill, star);
                        graphics.DrawPolygon(pen, star);
                        break;
                }
            }
            graphics.Restore(saved);
        }

        private static PointF[] Points(params float[] coordinates)
        {
            var points = new PointF[coordinates.Length / 2];
            for (int index = 0; index < points.Length; ++index)
                points[index] = new PointF(coordinates[index * 2], coordinates[index * 2 + 1]);
            return points;
        }
    }
}
