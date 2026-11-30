#include "paydirt_economy.h"

#include <stddef.h>

enum {
    SIMULATION_OVERRIDE = 0x31a9,
    SESSION_STATE = 0x20fa,
    SESSION_SEAT = 0x20fb,
    FUNDS_ELAPSED = 0x20,
    FUNDS_PROFILE = 0xc70,
    FUNDS_LEDGER = 0x1970,
    FUNDS_LEDGER_DETAIL = 0x19a0,
    LOCAL_FUNDS_PROFILE = 2,
    CONTRACT_INCOME_CATEGORY = 0,
};

typedef struct {
    uint64_t day_number;
    uint64_t category;
    int64_t amount_eur;
    uint64_t description_kind;
} LedgerPosting;

typedef struct {
    size_t capacity;
    void *entries;
    size_t length;
} GameVector;

typedef struct {
    const uint8_t *simulation;
    uint8_t *funds;
    uint32_t *changed;
    uint32_t tick;
    int settled;
} EconomyScope;

_Static_assert(sizeof(LedgerPosting) == 32 && sizeof(GameVector) == 24,
               "Groundwork 0.1.4.8 Windows x64 economy record size");

extern int64_t WIN stock_company_balance(const uint8_t *funds)
    __attribute__((visibility("hidden")));
extern void WIN stock_reserve_posting(GameVector *ledger)
    __attribute__((visibility("hidden")));
extern void WIN stock_add_ledger_detail(uint8_t *funds, int64_t amount,
                                        const char *description, size_t length)
    __attribute__((visibility("hidden")));

static EconomyScope active;

static int valid_vector(const GameVector *vector)
{
    return vector->length <= vector->capacity
        && vector->capacity <= (SIZE_MAX / sizeof(LedgerPosting))
        && (vector->capacity == 0 || vector->entries != NULL);
}

static int has_active_funds(const uint8_t *simulation)
{
    return simulation != NULL && simulation == active.simulation;
}

int WIN paydirt_balance(const uint8_t *simulation, int64_t *balance)
{
    if (!balance || !has_active_funds(simulation)) {
        return PAYDIRT_ECONOMY_UNAVAILABLE;
    }

    *balance = stock_company_balance(active.funds);
    return PAYDIRT_ECONOMY_OK;
}

int WIN paydirt_settle(const uint8_t *simulation, int32_t bet,
                       int32_t gross_payout, int64_t *new_balance)
{
    static const char description[] = "Paydirt Slots spin";

    if (!new_balance || !has_active_funds(simulation) || active.settled
        || bet <= 0 || gross_payout < 0) {
        return PAYDIRT_ECONOMY_UNAVAILABLE;
    }

    int64_t balance = stock_company_balance(active.funds);
    *new_balance = balance;
    if (balance < bet) {
        return PAYDIRT_ECONOMY_INSUFFICIENT;
    }

    int64_t delta = (int64_t)gross_payout - bet;
    if (delta > 0 && balance > INT64_MAX - delta) {
        return PAYDIRT_ECONOMY_UNAVAILABLE;
    }

    if (delta != 0) {
        GameVector *ledger = (GameVector *)(active.funds + FUNDS_LEDGER);
        GameVector *details = (GameVector *)(active.funds + FUNDS_LEDGER_DETAIL);
        double elapsed = *(double *)(active.funds + FUNDS_ELAPSED);
        if (!valid_vector(ledger) || !valid_vector(details)
            || !(elapsed >= 0.0 && elapsed < 1.0e15)) {
            return PAYDIRT_ECONOMY_UNAVAILABLE;
        }

        if (ledger->length == ledger->capacity) {
            stock_reserve_posting(ledger);
        }
        if (ledger->length >= ledger->capacity || !valid_vector(ledger)) {
            return PAYDIRT_ECONOMY_UNAVAILABLE;
        }

        const uint64_t day = (uint64_t)(elapsed / 86400.0 + (1.0 / 3.0)) + 1;
        LedgerPosting posting = {
            .day_number = day,
            .category = CONTRACT_INCOME_CATEGORY,
            .amount_eur = delta,
            .description_kind = 0,
        };

        stock_add_ledger_detail(active.funds, delta, description, sizeof(description) - 1);
        ((LedgerPosting *)ledger->entries)[ledger->length] = posting;
        ++ledger->length;
        *active.changed = active.tick;
        *new_balance = stock_company_balance(active.funds);
    }

    active.settled = 1;
    return PAYDIRT_ECONOMY_OK;
}

void WIN paydirt_economy_tick(const uint8_t *simulation, uint8_t *funds,
                             uint32_t *changed, uint32_t tick,
                             const uint8_t *session)
{
    /* The multiplayer controller uses 3+ for sessions starting or underway.
       0–2 are its idle / services-connection states. */
    if (!simulation || !funds || !changed || !session || active.simulation
        || session[SESSION_STATE] > 2 || session[SESSION_SEAT] != 0
        || simulation[SIMULATION_OVERRIDE] != 0
        || *(uint32_t *)(funds + FUNDS_PROFILE) != LOCAL_FUNDS_PROFILE) {
        return;
    }

    active = (EconomyScope){simulation, funds, changed, tick, 0};
    paydirt_on_economy_tick(simulation);
    active = (EconomyScope){0};
}
