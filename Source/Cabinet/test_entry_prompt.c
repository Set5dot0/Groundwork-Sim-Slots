#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

enum {
    MACHINE_SIZE = 0x620,
    MACHINE_KIND = 0x616,
    SIMULATION_MACHINES = 0x2e48,
    PICKUP = 0x0b,
};

extern const unsigned char *test_context_entry_prompt(const void *machine);
extern const unsigned char *test_overlay_entry_prompt(const void *simulation, size_t index);
extern const unsigned char paydirt_stock_entry_format[];

static void make_record(unsigned char *record, const char *id, unsigned char kind)
{
    uint64_t length = strlen(id);
    uintptr_t pointer = (uintptr_t)id;
    memcpy(record, &length, sizeof(length));
    memcpy(record + 8, &pointer, sizeof(pointer));
    memcpy(record + 16, &length, sizeof(length));
    record[MACHINE_KIND] = kind;
}

static void check_prompt(const unsigned char *format, int plays_slots)
{
    if (plays_slots) {
        const char *expected = "Play Slots";
        assert(format != NULL && format[0] == strlen(expected));
        assert(memcmp(format + 1, expected, strlen(expected)) == 0);
        assert(format[1 + strlen(expected)] == 0);
    } else {
        assert(format == paydirt_stock_entry_format);
    }
}

int main(void)
{
    const struct {
        const char *id;
        unsigned char kind;
        int plays_slots;
    } cases[] = {
        {"stock-pickup", PICKUP, 0},
        {"runtime-spawn-0-paydirt-cabinet", PICKUP, 1},
        {"runtime-spawn-758-paydirt-cabinet", PICKUP, 1},
        {"runtime-spawn-758-orange-road-coupe", PICKUP, 0},
        {"runtime-spawn-0758-paydirt-cabinet", PICKUP, 0},
        {"runtime-spawn-18446744073709551616-paydirt-cabinet", PICKUP, 0},
        {"runtime-spawn-758-paydirt-cabinet", 0, 0},
    };
    enum { COUNT = sizeof(cases) / sizeof(cases[0]) };
    unsigned char machines[COUNT][MACHINE_SIZE] = {{0}};
    unsigned char simulation[SIMULATION_MACHINES + sizeof(uintptr_t)] = {0};
    uintptr_t machine_base = (uintptr_t)machines;
    memcpy(simulation + SIMULATION_MACHINES, &machine_base, sizeof(machine_base));

    for (size_t i = 0; i < COUNT; ++i) {
        make_record(machines[i], cases[i].id, cases[i].kind);
        check_prompt(test_context_entry_prompt(machines[i]), cases[i].plays_slots);
        check_prompt(test_overlay_entry_prompt(simulation, i), cases[i].plays_slots);
    }

    puts("Both hover paths select Play Slots for cabinets and preserve truck prompts.");
    return 0;
}
