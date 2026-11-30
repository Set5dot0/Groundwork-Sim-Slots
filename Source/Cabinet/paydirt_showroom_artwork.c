#include <stddef.h>
#include <stdint.h>

#define WIN __attribute__((ms_abi))
#define PRIVATE __attribute__((visibility("hidden")))

typedef struct {
    uint64_t bytes;
    uint64_t *strong_reference;
    uint64_t tail;
} ImageHandle;

typedef struct {
    size_t capacity;
    const char *data;
    size_t length;
} BorrowedGameString;

_Static_assert(sizeof(ImageHandle) == 24, "native Image handle stride");
_Static_assert(offsetof(ImageHandle, strong_reference) == 8, "native Image Arc pointer");

extern void WIN PRIVATE paydirt_load_ui_image(ImageHandle *result, const void *server,
                                            BorrowedGameString *asset_path);
extern void WIN PRIVATE paydirt_drop_ui_arc(uint64_t **reference);

static uint8_t in_use;
static const void *asset_server;
static ImageHandle cabinet_card;

static void lock(void)
{
    while (__atomic_test_and_set(&in_use, __ATOMIC_ACQUIRE))
        __asm__ volatile ("pause");
}

static void release(void)
{
    __atomic_clear(&in_use, __ATOMIC_RELEASE);
}

static int has_strong_image(const ImageHandle *handle)
{
    return (handle->bytes & 0xff) == 0 && handle->strong_reference;
}

void WIN PRIVATE paydirt_preload_card(const void *server)
{
    if (!server) return;
    lock();
    if (asset_server != server) {
        if (has_strong_image(&cabinet_card) &&
            __atomic_fetch_sub(cabinet_card.strong_reference, 1, __ATOMIC_ACQ_REL) == 1)
            paydirt_drop_ui_arc(&cabinet_card.strong_reference);
        static const char path[] = "ui/store-cards/paydirt-cabinet.png";
        BorrowedGameString name = {0, path, sizeof path - 1};
        cabinet_card.bytes = 0;
        cabinet_card.strong_reference = NULL;
        cabinet_card.tail = 0;
        paydirt_load_ui_image(&cabinet_card, server, &name);
        asset_server = server;
    }
    release();
}

int WIN PRIVATE paydirt_clone_card(ImageHandle *output)
{
    lock();
    int loaded = has_strong_image(&cabinet_card);
    if (loaded) {
        __atomic_fetch_add(cabinet_card.strong_reference, 1, __ATOMIC_RELAXED);
        output->bytes = cabinet_card.bytes;
        output->strong_reference = cabinet_card.strong_reference;
        output->tail = cabinet_card.tail;
    }
    release();
    return loaded;
}
