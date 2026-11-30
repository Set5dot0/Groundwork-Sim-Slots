#ifndef PAYDIRT_ECONOMY_H
#define PAYDIRT_ECONOMY_H

#include <stdint.h>

#ifndef WIN
#define WIN __attribute__((ms_abi))
#endif

enum PaydirtEconomyStatus {
    PAYDIRT_ECONOMY_OK = 1,
    PAYDIRT_ECONOMY_INSUFFICIENT = 2,
    PAYDIRT_ECONOMY_UNAVAILABLE = 3,
};

/* These calls are scoped to the callback for the same live simulation. */
int WIN paydirt_balance(const uint8_t *simulation, int64_t *balance);
int WIN paydirt_settle(const uint8_t *simulation, int32_t bet,
                       int32_t gross_payout, int64_t *new_balance);

void WIN paydirt_on_economy_tick(const uint8_t *simulation)
    __attribute__((visibility("hidden")));

void WIN paydirt_economy_tick(const uint8_t *simulation, uint8_t *funds,
                             uint32_t *changed, uint32_t tick,
                             const uint8_t *session);

#endif
