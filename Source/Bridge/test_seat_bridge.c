#include <assert.h>
#include <stdio.h>
#include <string.h>

#include "seat_bridge.c"

static SlotChannel shared;
static uint8_t simulation[0x3200];
static uint8_t object[VEHICLE_LENGTH];
static int64_t external_balance = 10000;
static int64_t clock_ticks = 10000;
static uint32_t rolls[16];
static unsigned roll_index;
static unsigned settlements;
static unsigned helper_launches;
static unsigned dismounts;
static unsigned event_queue;
static int verified_company = 1;
static int on_economy_thread;

static void *WIN mock_create_mapping(void *file, void *security, uint32_t protection,
                                     uint32_t high, uint32_t length, const uint16_t *name)
{
    assert(file == (void *)(uintptr_t)-1 && !security && protection == 4 && !high);
    assert(length == CHANNEL_SIZE && !memcmp(name, u"Local\\PaydirtSlots-42", sizeof(u"Local\\PaydirtSlots-42")));
    return &shared;
}

static void *WIN mock_map_view(void *handle, uint32_t access, uint32_t high, uint32_t low, size_t length)
{
    assert(handle == &shared && access == 2 && !high && !low && length == CHANNEL_SIZE);
    return &shared;
}

static uint32_t WIN mock_pid(void) { return 42; }
static int WIN mock_counter(int64_t *result) { *result = clock_ticks; return 1; }
static int WIN mock_frequency(int64_t *result) { *result = 1000; return 1; }

static int32_t WIN mock_rng(void *provider, uint8_t *out, uint32_t size, uint32_t flags)
{
    assert(!provider && size == 4 && flags == 2 && roll_index < sizeof(rolls) / sizeof(rolls[0]));
    memcpy(out, &rolls[roll_index++], size);
    return 0;
}

static uint32_t WIN mock_path(void *module, uint16_t *path, uint32_t count)
{
    (void)module;
    static const char16_t fake[] = u"C:\\Groundwork\\game.exe";
    assert(count >= sizeof(fake) / sizeof(fake[0]));
    memcpy(path, fake, sizeof(fake));
    return sizeof(fake) / sizeof(fake[0]) - 1;
}

static uint32_t WIN mock_wait(void *handle, uint32_t milliseconds)
{
    assert(handle == &shared && !milliseconds);
    return WAIT_TIMEOUT;
}

static int WIN mock_close(void *handle) { assert(handle == &shared); return 1; }

static int WIN mock_spawn(const uint16_t *path, uint16_t *arguments, void *a, void *b, int inherit,
                          uint32_t flags, void *env, const uint16_t *dir, const StartupInfo *start,
                          ProcessInfo *result)
{
    assert(!a && !b && !inherit && !flags && !env && !dir);
    static const char16_t expected[] = u"C:\\Groundwork\\Paydirt_Slots\\PaydirtSlots.exe";
    assert(!memcmp(path, expected, sizeof(expected)));
    assert(!memcmp(arguments, u"PaydirtSlots.exe 42", sizeof(u"PaydirtSlots.exe 42")));
    assert(start->size == sizeof(*start));
    ++helper_launches;
    result->process = &shared;
    result->thread = &shared;
    return 1;
}

CreateMapping paydirt_create_mapping = mock_create_mapping;
MapView paydirt_map_view = mock_map_view;
ProcessId paydirt_process_id = mock_pid;
PerformanceClock paydirt_counter = mock_counter;
PerformanceClock paydirt_frequency = mock_frequency;
RandomBytes paydirt_random_bytes = mock_rng;
ModuleName paydirt_module_name = mock_path;
Wait paydirt_wait = mock_wait;
Close paydirt_close = mock_close;
Spawn paydirt_create_process = mock_spawn;

void WIN paydirt_native_dismount(uint8_t *sim, void *events)
{
    assert(sim == simulation && events == &event_queue && !on_economy_thread);
    ++dismounts;
    sim[FOOT_STATE] = 1;
}

int WIN paydirt_identity_matches(const uint8_t *machine) { return machine[0] == 9; }

int WIN paydirt_balance(const uint8_t *sim, int64_t *value)
{
    assert(on_economy_thread && sim == simulation);
    if (!verified_company)
        return UNAVAILABLE;
    *value = external_balance;
    return SETTLED;
}

int WIN paydirt_settle(const uint8_t *sim, int32_t bet, int32_t gross, int64_t *value)
{
    assert(on_economy_thread && sim == simulation);
    if (!verified_company)
        return UNAVAILABLE;
    if (external_balance < bet) {
        *value = external_balance;
        return INSUFFICIENT;
    }
    ++settlements;
    external_balance = external_balance - bet + gross;
    *value = external_balance;
    return SETTLED;
}

static void economy_tick(void)
{
    on_economy_thread = 1;
    paydirt_on_economy_tick(simulation);
    on_economy_thread = 0;
}

static uint32_t request(int bet, int64_t valid_for)
{
    shared.bet = bet;
    shared.request_deadline = clock_ticks + valid_for;
    return ++shared.request_sequence;
}

int main(void)
{
    const uint8_t *records = object;
    uint64_t count = 1;
    memcpy(simulation + VEHICLES, &records, sizeof(records));
    memcpy(simulation + VEHICLE_COUNT, &count, sizeof(count));
    object[VEHICLE_KIND] = PICKUP_KIND;
    paydirt_seat_tick(simulation, 0);
    assert(!shared.cabinet_active && !helper_launches);

    object[0] = 9;
    paydirt_seat_tick(simulation, 0);
    assert(shared.magic == UINT32_C(0x544f4c53) && shared.version == 2);
    assert(shared.cabinet_active && !shared.balance_ready && helper_launches == 1);
    const uint32_t first_seat = shared.seat_serial;
    assert(first_seat);

    rolls[0] = UINT32_MAX; /* Rejected to avoid modulo bias. */
    rolls[1] = 100;
    rolls[2] = 121;
    rolls[3] = 29;
    uint32_t pending = request(500, 1000);
    economy_tick();
    assert(shared.balance_ready && shared.heartbeat == clock_ticks);
    assert(shared.response_sequence == pending && shared.status == SETTLED);
    assert(shared.symbols[0] == 0 && shared.symbols[1] == 0 && shared.symbols[2] == 0);
    assert(shared.balance == 13000 && external_balance == 13000 && shared.gross_payout == 3500);
    assert(settlements == 1 && roll_index == 4);
    economy_tick();
    assert(settlements == 1 && roll_index == 4);

    rolls[4] = 0;
    rolls[5] = 31;
    rolls[6] = 56;
    pending = request(2500, 1000);
    economy_tick();
    assert(shared.response_sequence == pending && shared.status == SETTLED);
    assert(shared.balance == 10500 && external_balance == 10500 && shared.gross_payout == 0);

    rolls[7] = 98;
    rolls[8] = 97;
    rolls[9] = 96;
    pending = request(5000, 1000);
    economy_tick();
    assert(shared.response_sequence == pending && shared.status == SETTLED);
    assert(shared.balance == 880500 && external_balance == 880500 && shared.gross_payout == 875000);
    assert(settlements == 3 && roll_index == 10);

    pending = request(5000, 0);
    economy_tick();
    assert(shared.response_sequence == pending && shared.status == UNAVAILABLE);
    const int invalid_bets[] = {25, 50, 100, 2499, 5001};
    for (size_t i = 0; i < sizeof(invalid_bets) / sizeof(invalid_bets[0]); ++i) {
        pending = request(invalid_bets[i], 1000);
        economy_tick();
        assert(shared.response_sequence == pending && shared.status == UNAVAILABLE);
        assert(external_balance == 880500 && settlements == 3 && roll_index == 10);
    }

    external_balance = 4999;
    pending = request(5000, 3500);
    economy_tick();
    assert(shared.response_sequence == pending && shared.status == INSUFFICIENT);
    assert(external_balance == 4999 && shared.balance == 4999 && settlements == 3);

    simulation[FOOT_STATE] = 1;
    pending = request(500, 1000);
    paydirt_seat_tick(simulation, 0);
    economy_tick();
    assert(!shared.cabinet_active && !shared.balance_ready);
    assert(shared.response_sequence == pending && shared.status == UNAVAILABLE && settlements == 3);

    simulation[FOOT_STATE] = 0;
    clock_ticks += 300;
    paydirt_seat_tick(simulation, 0);
    assert(helper_launches == 1);
    verified_company = 0;
    pending = request(2500, 1000);
    economy_tick();
    assert(!shared.balance_ready && shared.status == UNAVAILABLE && shared.response_sequence == pending);
    assert(external_balance == 4999 && settlements == 3);
    assert(shared.seat_serial && shared.seat_serial != first_seat);
    shared.exit_serial = first_seat;
    shared.exit_deadline = clock_ticks + 1000;
    paydirt_process_exit_request(simulation, &event_queue);
    assert(!dismounts && !shared.exit_serial && !simulation[FOOT_STATE]);

    shared.exit_serial = shared.seat_serial;
    shared.exit_deadline = clock_ticks - 1;
    paydirt_process_exit_request(simulation, &event_queue);
    assert(!dismounts && !shared.exit_serial && !simulation[FOOT_STATE]);

    shared.exit_serial = shared.seat_serial;
    shared.exit_deadline = clock_ticks + 1000;
    simulation[SIMULATION_OVERRIDE] = 1;
    paydirt_process_exit_request(simulation, &event_queue);
    assert(!dismounts && !shared.exit_serial && !simulation[FOOT_STATE]);
    simulation[SIMULATION_OVERRIDE] = 0;

    shared.exit_serial = shared.seat_serial;
    simulation[ACTIVE_MACHINE] = 1;
    paydirt_process_exit_request(simulation, &event_queue);
    assert(!dismounts && !shared.exit_serial && !simulation[FOOT_STATE]);
    simulation[ACTIVE_MACHINE] = 0;

    shared.exit_serial = shared.seat_serial;
    paydirt_process_exit_request(simulation, &event_queue);
    assert(dismounts == 1 && !shared.exit_serial && simulation[FOOT_STATE] == 1);
    shared.exit_serial = shared.seat_serial;
    paydirt_process_exit_request(simulation, &event_queue);
    assert(dismounts == 1 && !shared.exit_serial);

    puts("Native cabinet IPC: activation, payouts, expiry, duplicate prevention, invalid funds and seat-scoped exits passed.");
    return 0;
}
