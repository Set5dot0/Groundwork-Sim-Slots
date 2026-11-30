#include <stddef.h>
#include <stdint.h>

#define NATIVE __attribute__((ms_abi))

typedef struct {
    const char *bytes;
    size_t length;
} NativeStr;

typedef struct {
    const void *value;
    const void *formatter;
} NativeFmtArgument;

typedef struct {
    size_t capacity;
    const char *bytes;
    size_t length;
} VehicleIdentity;

typedef struct {
    VehicleIdentity identity;
    unsigned char fields[0x620 - sizeof(VehicleIdentity)];
} Vehicle;

typedef struct {
    size_t capacity;
    const Vehicle *vehicles;
    size_t length;
} Fleet;

_Static_assert(sizeof(Vehicle) == 0x620, "native vehicle stride");
_Static_assert(sizeof(NativeFmtArgument) == 16, "native formatter argument stride");

extern NATIVE void paydirt_native_runtime_formatter(void *output, const void *format,
                                                  const NativeFmtArgument *arguments)
    __attribute__((visibility("hidden")));

static const char prefix[] = "runtime-spawn-";
static const char suffix[] = "paydirt-cabinet";

static size_t build_candidate(char *id, size_t ordinal) {
    char digits[20];
    size_t digit_count = 0;
    do {
        digits[digit_count++] = '0' + ordinal % 10;
        ordinal /= 10;
    } while (ordinal != 0);

    size_t length = 0;
    for (size_t index = 0; index < sizeof(prefix) - 1; ++index)
        id[length++] = prefix[index];
    while (digit_count != 0)
        id[length++] = digits[--digit_count];
    id[length++] = '-';
    for (size_t index = 0; index < sizeof(suffix) - 1; ++index)
        id[length++] = suffix[index];
    return length;
}

static int is_occupied(const Fleet *fleet, size_t ordinal) {
    char candidate[sizeof(prefix) + 20 + sizeof(suffix)];
    size_t length = build_candidate(candidate, ordinal);
    for (size_t index = 0; index < fleet->length; ++index) {
        const VehicleIdentity *identity = &fleet->vehicles[index].identity;
        if (identity->length != length || identity->capacity > SIZE_MAX / 2 ||
            identity->capacity < length || !identity->bytes)
            continue;
        size_t offset = 0;
        while (offset < length && identity->bytes[offset] == candidate[offset])
            ++offset;
        if (offset == length)
            return 1;
    }
    return 0;
}

void NATIVE paydirt_delivery_format(void *out, const void *format,
                                 const NativeFmtArgument *args, const void *simulation) {
    const Fleet *fleet = (const void *)((const unsigned char *)simulation + 0x2e40);
    size_t ordinal = fleet->length;
    if (fleet->length > fleet->capacity || fleet->length > SIZE_MAX / sizeof(Vehicle) ||
        (fleet->length && !fleet->vehicles)) {
        paydirt_native_runtime_formatter(out, format, args);
        return;
    }
    while (is_occupied(fleet, ordinal))
        ++ordinal;

    NativeStr variant = {suffix, sizeof(suffix) - 1};
    // Retain Rust's native formatting routines and Windows allocator ownership.
    const NativeFmtArgument custom[] = {
        {&ordinal, args[0].formatter},
        {&variant, args[1].formatter},
    };
    paydirt_native_runtime_formatter(out, format, custom);
}
