#include <stddef.h>
#include <stdint.h>
#include <string.h>

#if defined(__x86_64__) && defined(__GNUC__)
#define WIN __attribute__((ms_abi))
#define HIDDEN __attribute__((visibility("hidden")))
#else
#error The Paydirt pickup visual hook targets the Windows x64 ABI.
#endif

/* A named mesh is present in the cabinet GLB only. The pickup visual
 * assembler borrows the source model's native sorted name index. */
static const unsigned char cabinet_marker[] = "Paydirt Cabinet Shell No Tow";

enum {
    NODE_KEYS = 0x8,
    KEY_SIZE = 0x18,
    KEY_POINTER = 0x8,
    KEY_LENGTH = 0x10,
    NODE_KEY_COUNT = 0x16a,
    NODE_CHILDREN = 0x170,
    NODE_KEY_CAPACITY = 11,
    MAX_TREE_DEPTH = 16
};

static size_t read_size(const unsigned char *src)
{
    size_t value;
    __builtin_memcpy(&value, src, sizeof value);
    return value;
}

static unsigned key_count(const unsigned char *node)
{
    uint16_t value;
    __builtin_memcpy(&value, node + NODE_KEY_COUNT, sizeof value);
    return value;
}

static int marker_compare(const unsigned char *key)
{
    const unsigned char *bytes = (const unsigned char *)read_size(key + KEY_POINTER);
    const size_t length = read_size(key + KEY_LENGTH);
    const size_t marker_length = sizeof cabinet_marker - 1;
    const size_t count = length < marker_length ? length : marker_length;
    for (size_t i = 0; i < count; ++i) {
        if (cabinet_marker[i] != bytes[i])
            return (int)cabinet_marker[i] - (int)bytes[i];
    }
    return (marker_length > length) - (marker_length < length);
}

HIDDEN int WIN paydirt_hitch_model_marker(const unsigned char *node, size_t depth)
{
    if (depth > MAX_TREE_DEPTH)
        return 0;

    while (node) {
        const unsigned count = key_count(node);
        if (count > NODE_KEY_CAPACITY)
            return 0;

        unsigned edge = 0;
        for (; edge < count; ++edge) {
            const int cmp = marker_compare(node + NODE_KEYS + edge * KEY_SIZE);
            if (!cmp)
                return 1;
            if (cmp < 0)
                break;
        }
        if (!depth)
            return 0;
        node = (const unsigned char *)read_size(node + NODE_CHILDREN + edge * sizeof(size_t));
        --depth;
    }
    return 0;
}
