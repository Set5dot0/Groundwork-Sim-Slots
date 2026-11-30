using System;
using GroundworkSlotMachine;

internal static class SlotMachineTests
{
    private static readonly int[] FirstRollBySymbol = { 0, 30, 53, 71, 84, 94 };

    public static int Main()
    {
        VerifyReelWeights();
        VerifyPayoutsAndReturn();
        VerifyCompanyTransactions();
        VerifyPublicSpin();
        Console.WriteLine("Passed all slot machine checks. Gross payout return: 92.1781%.");
        return 0;
    }

    private static void VerifyReelWeights()
    {
        int[] observed = new int[FirstRollBySymbol.Length];
        for (int roll = 0; roll < 100; roll++)
            observed[(int)SlotMachine.DrawSymbol(roll)]++;

        int[] expected = { 30, 23, 18, 13, 10, 6 };
        for (int index = 0; index < expected.Length; index++)
        {
            Check(observed[index] == expected[index], "Each reel matches its advertised weights.");
            Check(observed[index] == SlotMachine.GetSymbolWeight((SlotSymbol)index), "Published reel weight.");
        }

        ExpectOutOfRange(delegate { SlotMachine.DrawSymbol(-1); }, "Negative sample must reject.");
        ExpectOutOfRange(delegate { SlotMachine.DrawSymbol(100); }, "Out-of-range sample must reject.");
    }

    private static void VerifyPayoutsAndReturn()
    {
        int[] expectedTriples = { 7, 10, 20, 35, 65, 175 };
        int expectedGrossPayout = 0;
        int winningCombinations = 0;
        for (int left = 0; left < expectedTriples.Length; left++)
        {
            for (int middle = 0; middle < expectedTriples.Length; middle++)
            {
                for (int right = 0; right < expectedTriples.Length; right++)
                {
                    SlotSpin spin = Spin(25, left, middle, right, (bet, delta) => true);
                    int expected = 0;
                    if (left == middle)
                        expected = middle == right ? expectedTriples[left] : 2;

                    Check(spin.PayoutMultiplier == expected, "Payout multiplier, all symbol combinations.");
                    Check(spin.GrossPayout == expected * 25, "Gross payout scales with the bet.");
                    Check(spin.BalanceDelta == spin.GrossPayout - 25, "Balance delta includes the bet.");

                    int weight = SlotMachine.GetSymbolWeight((SlotSymbol)left)
                        * SlotMachine.GetSymbolWeight((SlotSymbol)middle)
                        * SlotMachine.GetSymbolWeight((SlotSymbol)right);

                    expectedGrossPayout += weight * spin.PayoutMultiplier;
                    if (spin.PayoutMultiplier > 0)
                        winningCombinations += weight;
                }
            }
        }

        Check(expectedGrossPayout == 921781, "Expected gross payout per million currency units bet.");
        Check(winningCombinations == 205800, "Expected number of wins per million spins.");
    }

    private static void VerifyCompanyTransactions()
    {
        TestCompany company = new TestCompany(100);
        SlotSpin lost = Spin(100, 0, 1, 2, company.Apply);
        Check(lost.GrossPayout == 0 && company.Balance == 0 && company.Requests == 1,
            "A lost spin can spend the last available cash exactly once.");

        SlotSpin rejected = Spin(25, 5, 5, 5, company.Apply);
        Check(rejected == null && company.Balance == 0 && company.Requests == 2,
            "Insufficient funds prevent every spin, even an otherwise winning outcome.");

        TestCompany winner = new TestCompany(100);
        SlotSpin jackpot = Spin(50, 5, 5, 5, winner.Apply);
        Check(jackpot.GrossPayout == 8750 && jackpot.BalanceDelta == 8700
            && winner.Balance == 8800 && winner.Requests == 1,
            "A jackpot settles with one net company transaction.");

        ExpectOutOfRange(delegate { Spin(0, 0, 0, 0, winner.Apply); }, "Zero bet must reject.");
        ExpectOutOfRange(delegate { Spin(-25, 0, 0, 0, winner.Apply); }, "Negative bet must reject.");
        ExpectOutOfRange(delegate { Spin(15, 0, 0, 0, winner.Apply); }, "Unsupported bet must reject.");
        Check(winner.Requests == 1, "Invalid bets never request a company transaction.");
    }

    private static void VerifyPublicSpin()
    {
        TestCompany company = new TestCompany(1000);
        SlotSpin spin;
        Check(SlotMachine.TrySpin(25, company.Apply, out spin), "The production random source yields a spin.");
        Check(spin != null && company.Balance == 1000 + spin.BalanceDelta && company.Requests == 1,
            "The production path applies exactly its reported balance delta.");
    }

    private static SlotSpin Spin(int bet, int left, int middle, int right, Func<int, int, bool> transaction)
    {
        int[] draws = { FirstRollBySymbol[left], FirstRollBySymbol[middle], FirstRollBySymbol[right] };
        int index = 0;
        SlotSpin spin;
        SlotMachine.TrySpin(bet, transaction, () => draws[index++], out spin);
        Check(index == draws.Length, "One independent draw per reel.");
        return spin;
    }

    private static void ExpectOutOfRange(Action action, string description)
    {
        try
        {
            action();
        }
        catch (ArgumentOutOfRangeException)
        {
            return;
        }

        throw new InvalidOperationException(description);
    }

    private static void Check(bool condition, string description)
    {
        if (!condition)
            throw new InvalidOperationException(description);
    }

    private sealed class TestCompany
    {
        internal TestCompany(int balance)
        {
            Balance = balance;
        }

        internal int Balance { get; private set; }
        internal int Requests { get; private set; }

        internal bool Apply(int minimum, int delta)
        {
            Requests++;
            if (Balance < minimum)
                return false;
            Balance = checked(Balance + delta);
            return true;
        }
    }
}
