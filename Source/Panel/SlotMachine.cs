using System;
using System.Security.Cryptography;

namespace GroundworkSlotMachine
{
    public enum SlotSymbol
    {
        Rock,
        Shovel,
        GoldPan,
        MineCart,
        Nugget,
        Jackpot
    }

    public sealed class SlotSpin
    {
        internal SlotSpin(int bet, SlotSymbol left, SlotSymbol middle, SlotSymbol right, int payoutMultiplier)
        {
            Bet = bet;
            Left = left;
            Middle = middle;
            Right = right;
            PayoutMultiplier = payoutMultiplier;
        }

        public int Bet { get; private set; }
        public SlotSymbol Left { get; private set; }
        public SlotSymbol Middle { get; private set; }
        public SlotSymbol Right { get; private set; }
        public int PayoutMultiplier { get; private set; }
        public int GrossPayout { get { return Bet * PayoutMultiplier; } }
        public int BalanceDelta { get { return GrossPayout - Bet; } }
    }

    public static class SlotMachine
    {
        private static readonly int[] SymbolWeights = { 30, 23, 18, 13, 10, 6 };
        private static readonly int[] TripleMultipliers = { 7, 10, 20, 35, 65, 175 };
        public const int LeftPairMultiplier = 2;

        public static bool CanBet(int bet)
        {
            return bet == 25 || bet == 50 || bet == 100;
        }

        public static int GetSymbolWeight(SlotSymbol symbol)
        {
            return SymbolWeights[SymbolIndex(symbol)];
        }

        public static int GetTripleMultiplier(SlotSymbol symbol)
        {
            return TripleMultipliers[SymbolIndex(symbol)];
        }

        // The caller supplies one transaction on the game thread. It must check
        // that the current company balance covers the bet, then apply the net
        // delta exactly once. Return false only when no balance change occurred.
        public static bool TrySpin(int bet, Func<int, int, bool> applyCompanyTransaction, out SlotSpin spin)
        {
            using (RandomNumberGenerator random = RandomNumberGenerator.Create())
            {
                byte[] sample = new byte[1];
                return TrySpin(bet, applyCompanyTransaction, () => DrawPercent(random, sample), out spin);
            }
        }

        internal static bool TrySpin(int bet, Func<int, int, bool> applyCompanyTransaction, Func<int> drawPercent, out SlotSpin spin)
        {
            if (!CanBet(bet))
                throw new ArgumentOutOfRangeException("bet", "Choose a bet of 25, 50 or 100.");
            if (applyCompanyTransaction == null)
                throw new ArgumentNullException("applyCompanyTransaction");

            SlotSymbol left = DrawSymbol(drawPercent());
            SlotSymbol middle = DrawSymbol(drawPercent());
            SlotSymbol right = DrawSymbol(drawPercent());

            int payoutMultiplier = 0;
            if (left == middle)
                payoutMultiplier = middle == right ? GetTripleMultiplier(left) : LeftPairMultiplier;

            SlotSpin candidate = new SlotSpin(bet, left, middle, right, payoutMultiplier);
            spin = applyCompanyTransaction(bet, candidate.BalanceDelta) ? candidate : null;
            return spin != null;
        }

        internal static SlotSymbol DrawSymbol(int percent)
        {
            if (percent < 0 || percent >= 100)
                throw new ArgumentOutOfRangeException("percent");

            for (int index = 0; index < SymbolWeights.Length; index++)
            {
                int weight = SymbolWeights[index];
                if (percent < weight)
                    return (SlotSymbol)index;
                percent -= weight;
            }

            throw new InvalidOperationException("Reel weights do not add up to 100.");
        }

        private static int DrawPercent(RandomNumberGenerator random, byte[] sample)
        {
            // There are exactly two representatives of each percentage below 200.
            do
            {
                random.GetBytes(sample);
            }
            while (sample[0] >= 200);

            return sample[0] % 100;
        }

        private static int SymbolIndex(SlotSymbol symbol)
        {
            int index = (int)symbol;
            if (index < 0 || index >= SymbolWeights.Length)
                throw new ArgumentOutOfRangeException("symbol");

            return index;
        }
    }
}
