#include <stddef.h>
#include <stdint.h>

#define WIN __attribute__((ms_abi))
#define PRIVATE __attribute__((visibility("hidden")))

typedef struct {
    const char *class_name;
    size_t class_name_length;
    const char *description;
    size_t description_length;
    int64_t price;
    uint32_t power_kw;
    uint32_t fuel_lph;
    uint32_t mass_kg;
    uint8_t group;
    uint8_t subtype;
    uint16_t options;
} StoreRow;

typedef struct {
    size_t capacity;
    const StoreRow **items;
    size_t length;
} RowVector;

_Static_assert(sizeof(StoreRow) == 0x38, "native descriptor stride");
_Static_assert(offsetof(StoreRow, price) == 0x20, "native dealer price");
_Static_assert(offsetof(StoreRow, group) == 0x34, "native group");
_Static_assert(offsetof(StoreRow, subtype) == 0x35, "native subtype");

extern uint32_t paydirt_showroom_paid PRIVATE;
extern void WIN PRIVATE paydirt_showroom_reserve(RowVector *vector, size_t length,
                                               size_t additional, size_t alignment, size_t width);

PRIVATE StoreRow paydirt_showroom_row;
static uint8_t configured;

PRIVATE const StoreRow *WIN paydirt_showroom_descriptor(void)
{
    if (__atomic_load_n(&configured, __ATOMIC_ACQUIRE) != 2) {
        uint8_t expected = 0;
        if (__atomic_compare_exchange_n(&configured, &expected, 1, 0,
                                         __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE)) {
            static const char category[] = "SLOT MACHINE";
            static const char purchase[] = "Placeable three-reel cabinet. Delivered to a free equipment bay. Walk up and press Enter Machine to play.";
            static const char preview[] = "Three-reel mining-themed cabinet.";
            const int paid = paydirt_showroom_paid != 0;
            paydirt_showroom_row.class_name = category;
            paydirt_showroom_row.class_name_length = sizeof category - 1;
            paydirt_showroom_row.description = paid ? purchase : preview;
            paydirt_showroom_row.description_length = paid ? sizeof purchase - 1 : sizeof preview - 1;
            paydirt_showroom_row.price = paid ? 1000 : 0;
            paydirt_showroom_row.power_kw = 0;
            paydirt_showroom_row.fuel_lph = 0;
            paydirt_showroom_row.mass_kg = 120;
            paydirt_showroom_row.group = 0;
            paydirt_showroom_row.subtype = 2;
            paydirt_showroom_row.options = 0;
            __atomic_store_n(&configured, 2, __ATOMIC_RELEASE);
        } else {
            while (__atomic_load_n(&configured, __ATOMIC_ACQUIRE) != 2)
                __asm__ volatile ("pause");
        }
    }
    return &paydirt_showroom_row;
}

size_t WIN PRIVATE paydirt_showroom_append(RowVector *vector)
{
    const StoreRow *row = paydirt_showroom_descriptor();
    for (size_t i=0; i < vector->length; ++i)
        if (vector->items[i] == row)
            return vector->length;
    if (vector->length == vector->capacity)
        paydirt_showroom_reserve(vector, vector->length, 1, _Alignof(void *), sizeof(void *));
    vector->items[vector->length++] = row;
    return vector->length;
}
