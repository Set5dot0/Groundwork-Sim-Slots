#include <stddef.h>
#include <stdint.h>
#include <uchar.h>

#define WIN __attribute__((ms_abi))
#define PRIVATE __attribute__((visibility("hidden")))

typedef struct {
    uint32_t magic;
    uint32_t version;
    uint32_t cabinet_active;
    uint32_t balance_ready;
    int64_t balance;
    uint32_t request_sequence;
    int32_t bet;
    uint32_t response_sequence;
    int32_t status;
    int32_t symbols[3];
    int32_t gross_payout;
    int64_t heartbeat;
    int64_t request_deadline;
    uint32_t seat_serial;
    uint32_t exit_serial;
    int64_t exit_deadline;
} SlotChannel;

_Static_assert(sizeof(SlotChannel) == 88, "IPC layout");
_Static_assert(offsetof(SlotChannel, balance) == 16, "IPC balance");
_Static_assert(offsetof(SlotChannel, request_sequence) == 24, "IPC request");
_Static_assert(offsetof(SlotChannel, response_sequence) == 32, "IPC response");
_Static_assert(offsetof(SlotChannel, heartbeat) == 56, "IPC heartbeat");
_Static_assert(offsetof(SlotChannel, request_deadline) == 64, "IPC deadline");
_Static_assert(offsetof(SlotChannel, seat_serial) == 72, "IPC seat serial");
_Static_assert(offsetof(SlotChannel, exit_serial) == 76, "IPC exit serial");
_Static_assert(offsetof(SlotChannel, exit_deadline) == 80, "IPC exit deadline");

typedef struct {
    uint32_t size;
    uint16_t *reserved, *desktop, *title;
    uint32_t x, y, width, height, x_chars, y_chars, fill, flags;
    uint16_t show, reserved_bytes;
    uint8_t *reserved_data;
    void *stdin_handle, *stdout_handle, *stderr_handle;
} StartupInfo;

typedef struct {
    void *process, *thread;
    uint32_t process_id, thread_id;
} ProcessInfo;

_Static_assert(sizeof(char16_t) == 2, "UTF-16");
_Static_assert(sizeof(StartupInfo) == 104, "Win64 STARTUPINFO");
_Static_assert(sizeof(ProcessInfo) == 24, "Win64 PROCESS_INFORMATION");

typedef void *(WIN *CreateMapping)(void *, void *, uint32_t, uint32_t, uint32_t, const uint16_t *);
typedef void *(WIN *MapView)(void *, uint32_t, uint32_t, uint32_t, size_t);
typedef uint32_t (WIN *ProcessId)(void);
typedef int (WIN *PerformanceClock)(int64_t *);
typedef int32_t (WIN *RandomBytes)(void *, uint8_t *, uint32_t, uint32_t);
typedef uint32_t (WIN *ModuleName)(void *, uint16_t *, uint32_t);
typedef uint32_t (WIN *Wait)(void *, uint32_t);
typedef int (WIN *Close)(void *);
typedef int (WIN *Spawn)(const uint16_t *, uint16_t *, void *, void *, int, uint32_t, void *,
                         const uint16_t *, const StartupInfo *, ProcessInfo *);

extern CreateMapping paydirt_create_mapping PRIVATE;
extern MapView paydirt_map_view PRIVATE;
extern ProcessId paydirt_process_id PRIVATE;
extern PerformanceClock paydirt_counter PRIVATE;
extern PerformanceClock paydirt_frequency PRIVATE;
extern RandomBytes paydirt_random_bytes PRIVATE;
extern ModuleName paydirt_module_name PRIVATE;
extern Wait paydirt_wait PRIVATE;
extern Close paydirt_close PRIVATE;
extern Spawn paydirt_create_process PRIVATE;

extern void WIN PRIVATE paydirt_native_dismount(uint8_t *simulation, void *events);
extern int WIN PRIVATE paydirt_identity_matches(const uint8_t *machine);
extern int WIN PRIVATE paydirt_balance(const uint8_t *simulation, int64_t *balance);
extern int WIN PRIVATE paydirt_settle(const uint8_t *simulation, int32_t bet,
                                    int32_t gross_payout, int64_t *balance);

enum {
    FOOT_STATE = 0x100c,
    ACTIVE_MACHINE = 0x3170,
    SIMULATION_OVERRIDE = 0x31a9,
    VEHICLES = 0x2e48,
    VEHICLE_COUNT = 0x2e50,
    VEHICLE_LENGTH = 0x620,
    VEHICLE_KIND = 0x616,
    PICKUP_KIND = 0x0b,
    SETTLED = 1,
    INSUFFICIENT = 2,
    UNAVAILABLE = 3,
    WAIT_TIMEOUT = 258,
    PATH_CAPACITY = 32768,
    CHANNEL_SIZE = 4096
};

static SlotChannel *channel;
static void *mapping_handle;
static void *ui_process;
static int64_t retry_at;
static int64_t next_balance_read;
static int64_t frequency;
static int64_t last_seat_update;
static uint32_t game_pid;
static uint8_t tick_lock;
static uint16_t application_path[PATH_CAPACITY];
static const uint8_t *active_simulation;
static const uint8_t *active_vehicle;
static uint64_t active_index;

static uint64_t read_word(const uint8_t *address)
{
    uint64_t value;
    __builtin_memcpy(&value, address, sizeof value);
    return value;
}

static const uint8_t *selected_cabinet(const uint8_t *simulation, uint64_t selected)
{
    if (!simulation || simulation[FOOT_STATE] || selected >= read_word(simulation + VEHICLE_COUNT))
        return NULL;
    const uint8_t *machines = (const uint8_t *)(uintptr_t)read_word(simulation + VEHICLES);
    if (!machines)
        return NULL;
    const uint8_t *machine = machines + selected * VEHICLE_LENGTH;
    return machine[VEHICLE_KIND] == PICKUP_KIND && paydirt_identity_matches(machine) ? machine : NULL;
}

static void append_process_id(uint16_t *output, uint32_t pid)
{
    uint16_t digits[10];
    unsigned count = 0;
    do {
        digits[count++] = (uint16_t)('0' + pid % 10);
        pid /= 10;
    } while (pid);
    while (count)
        *output++ = digits[--count];
    *output = 0;
}

static int connect_channel(void)
{
    if (channel)
        return 1;
    game_pid = paydirt_process_id();
    if (!game_pid)
        return 0;

    static const char16_t prefix[] = u"Local\\PaydirtSlots-";
    uint16_t name[sizeof(prefix) / sizeof(prefix[0]) + 10];
    size_t prefix_length = sizeof(prefix) / sizeof(prefix[0]) - 1;
    for (size_t i = 0; i < prefix_length; ++i)
        name[i] = prefix[i];
    append_process_id(name + prefix_length, game_pid);

    mapping_handle = paydirt_create_mapping((void *)(uintptr_t)-1, NULL, 4, 0, CHANNEL_SIZE, name);
    if (!mapping_handle)
        return 0;
    channel = paydirt_map_view(mapping_handle, 2, 0, 0, CHANNEL_SIZE);
    if (!channel) {
        paydirt_close(mapping_handle);
        mapping_handle = NULL;
        return 0;
    }

    channel->magic = UINT32_C(0x544f4c53);
    __atomic_store_n(&channel->version, 2, __ATOMIC_RELEASE);
    return 1;
}

static void start_panel(void)
{
    if (ui_process) {
        if (paydirt_wait(ui_process, 0) == WAIT_TIMEOUT)
            return;
        paydirt_close(ui_process);
        ui_process = NULL;
    }

    uint32_t length = paydirt_module_name(NULL, application_path, PATH_CAPACITY);
    if (!length || length >= PATH_CAPACITY)
        return;
    while (length && application_path[length - 1] != '\\' && application_path[length - 1] != '/')
        --length;

    static const char16_t program_path[] = u"Paydirt_Slots\\PaydirtSlots.exe";
    size_t tail_length = sizeof(program_path) / sizeof(program_path[0]);
    if (!length || length + tail_length > PATH_CAPACITY)
        return;
    for (size_t i = 0; i < tail_length; ++i)
        application_path[length + i] = program_path[i];

    static const char16_t argument_prefix[] = u"PaydirtSlots.exe ";
    size_t prefix_length = sizeof(argument_prefix) / sizeof(argument_prefix[0]) - 1;
    uint16_t arguments[sizeof(argument_prefix) / sizeof(argument_prefix[0]) + 10];
    for (size_t i = 0; i < prefix_length; ++i)
        arguments[i] = argument_prefix[i];
    append_process_id(arguments + prefix_length, game_pid);

    StartupInfo start = { .size = sizeof(StartupInfo) };
    ProcessInfo result = {0};
    if (paydirt_create_process(application_path, arguments, NULL, NULL, 0, 0, NULL, NULL,
                               &start, &result)) {
        ui_process = result.process;
        paydirt_close(result.thread);
    }
}

static int draw_symbol(int32_t *symbol)
{
    static const unsigned thresholds[] = {30, 53, 71, 84, 94, 100};
    uint32_t value;
    do {
        if (paydirt_random_bytes(NULL, (uint8_t *)&value, sizeof(value), 2) != 0)
            return 0;
    } while (value >= UINT32_C(4294967200));
    value %= 100;
    int32_t index = 0;
    while (value >= thresholds[index])
        ++index;
    *symbol = index;
    return 1;
}

static int32_t gross_payout(int32_t bet, const int32_t symbols[3])
{
    static const int32_t triple_multiplier[] = {7, 10, 20, 35, 65, 175};
    if (symbols[0] != symbols[1])
        return 0;
    if (symbols[1] != symbols[2])
        return 2 * bet;
    return triple_multiplier[symbols[0]] * bet;
}

static void respond(uint32_t request, int32_t status, int64_t balance,
                    const int32_t symbols[3], int32_t gross)
{
    channel->status = status;
    if (status == SETTLED) {
        __atomic_store_n(&channel->balance, balance, __ATOMIC_RELAXED);
        for (unsigned i = 0; i < 3; ++i)
            channel->symbols[i] = symbols[i];
        channel->gross_payout = gross;
    } else {
        if (status == INSUFFICIENT)
            __atomic_store_n(&channel->balance, balance, __ATOMIC_RELAXED);
        for (unsigned i = 0; i < 3; ++i)
            channel->symbols[i] = -1;
        channel->gross_payout = 0;
    }
    __atomic_store_n(&channel->response_sequence, request, __ATOMIC_RELEASE);
}

static void reject_pending(void)
{
    uint32_t request = __atomic_load_n(&channel->request_sequence, __ATOMIC_ACQUIRE);
    if (request != channel->response_sequence)
        respond(request, UNAVAILABLE, 0, NULL, 0);
}

static void update_balance(const uint8_t *simulation, int64_t now)
{
    if (now < next_balance_read)
        return;
    next_balance_read = now + frequency / 10;
    int64_t balance = 0;
    int ready = paydirt_balance(simulation, &balance) == SETTLED;
    if (ready)
        __atomic_store_n(&channel->balance, balance, __ATOMIC_RELAXED);
    __atomic_store_n(&channel->balance_ready, (uint32_t)!!ready, __ATOMIC_RELEASE);
}

static void settle_pending(const uint8_t *simulation, int64_t now)
{
    uint32_t request = __atomic_load_n(&channel->request_sequence, __ATOMIC_ACQUIRE);
    if (request == channel->response_sequence)
        return;
    int32_t bet = __atomic_load_n(&channel->bet, __ATOMIC_RELAXED);
    int64_t deadline = __atomic_load_n(&channel->request_deadline, __ATOMIC_RELAXED);
    if (now >= deadline || deadline - now > 5 * frequency ||
        (bet != 500 && bet != 2500 && bet != 5000) || !channel->balance_ready) {
        respond(request, UNAVAILABLE, 0, NULL, 0);
        return;
    }

    int32_t symbols[3];
    if (!draw_symbol(&symbols[0]) || !draw_symbol(&symbols[1]) || !draw_symbol(&symbols[2])) {
        respond(request, UNAVAILABLE, 0, NULL, 0);
        return;
    }

    int32_t gross = gross_payout(bet, symbols);
    int64_t balance = 0;
    int32_t status = paydirt_settle(simulation, bet, gross, &balance);
    if (status != SETTLED && status != INSUFFICIENT)
        status = UNAVAILABLE;
    if (status == UNAVAILABLE)
        __atomic_store_n(&channel->balance_ready, 0, __ATOMIC_RELEASE);
    respond(request, status, balance, symbols, gross);
}

void WIN PRIVATE paydirt_on_economy_tick(const uint8_t *simulation)
{
    if (__atomic_test_and_set(&tick_lock, __ATOMIC_ACQUIRE))
        return;
    int64_t now;
    if (active_vehicle && active_simulation == simulation && paydirt_counter(&now) &&
        now >= last_seat_update && now - last_seat_update <= frequency / 2 &&
        selected_cabinet(simulation, active_index) == active_vehicle) {
        update_balance(simulation, now);
        __atomic_store_n(&channel->heartbeat, now, __ATOMIC_RELEASE);
        settle_pending(simulation, now);
    }
    __atomic_clear(&tick_lock, __ATOMIC_RELEASE);
}

void WIN PRIVATE paydirt_seat_tick(const uint8_t *simulation, uint64_t selected)
{
    if (__atomic_test_and_set(&tick_lock, __ATOMIC_ACQUIRE))
        return;

    const uint8_t *cabinet = selected_cabinet(simulation, selected);
    if (!cabinet) {
        if (active_vehicle && channel) {
            __atomic_store_n(&channel->exit_serial, 0, __ATOMIC_RELEASE);
            __atomic_store_n(&channel->cabinet_active, 0, __ATOMIC_RELEASE);
            __atomic_store_n(&channel->balance_ready, 0, __ATOMIC_RELEASE);
            reject_pending();
        }
        active_vehicle = NULL;
        active_simulation = NULL;
        goto done;
    }

    int64_t now;
    if ((!frequency && !paydirt_frequency(&frequency)) || frequency <= 0 ||
        !paydirt_counter(&now) || now <= 0 || !connect_channel())
        goto done;
    if (active_simulation != simulation || active_vehicle != cabinet) {
        __atomic_store_n(&channel->cabinet_active, 0, __ATOMIC_RELEASE);
        __atomic_store_n(&channel->balance_ready, 0, __ATOMIC_RELEASE);
        __atomic_store_n(&channel->heartbeat, 0, __ATOMIC_RELEASE);
        reject_pending();
        __atomic_store_n(&channel->exit_serial, 0, __ATOMIC_RELEASE);
        uint32_t serial = channel->seat_serial + 1;
        __atomic_store_n(&channel->seat_serial, serial ? serial : 1, __ATOMIC_RELEASE);
        active_simulation = simulation;
        active_vehicle = cabinet;
        next_balance_read = 0;
        retry_at = 0;
    }
    active_index = selected;
    last_seat_update = now;
    __atomic_store_n(&channel->cabinet_active, 1, __ATOMIC_RELEASE);
    if (now >= retry_at) {
        start_panel();
        retry_at = now + frequency * 2;
    }
done:
    __atomic_clear(&tick_lock, __ATOMIC_RELEASE);
}

void WIN PRIVATE paydirt_process_exit_request(uint8_t *simulation, void *events)
{
    if (__atomic_test_and_set(&tick_lock, __ATOMIC_ACQUIRE))
        return;

    int leave = 0;
    if (channel && active_simulation == simulation && events) {
        uint32_t serial = __atomic_exchange_n(&channel->exit_serial, 0, __ATOMIC_ACQUIRE);
        int64_t now;
        if (serial && serial == channel->seat_serial && active_vehicle &&
            !simulation[SIMULATION_OVERRIDE] && read_word(simulation + ACTIVE_MACHINE) == active_index &&
            selected_cabinet(simulation, active_index) == active_vehicle &&
            paydirt_counter(&now) && now > 0) {
            int64_t deadline = __atomic_load_n(&channel->exit_deadline, __ATOMIC_RELAXED);
            int64_t heartbeat = __atomic_load_n(&channel->heartbeat, __ATOMIC_RELAXED);
            // Economy publishes a heartbeat only for a verified local company.
            leave = deadline >= now && deadline - now <= frequency * 2 &&
                    heartbeat > 0 && now >= heartbeat && now - heartbeat <= frequency;
        }
    }
    __atomic_clear(&tick_lock, __ATOMIC_RELEASE);

    if (leave)
        paydirt_native_dismount(simulation, events);
}
