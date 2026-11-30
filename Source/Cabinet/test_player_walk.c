#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

extern int probe_walk(const unsigned char *machine, unsigned int subtype, float dimensions[2]);

static void set_identity(unsigned char *machine, const char *id)
{
    const size_t length = strlen(id);
    memcpy(machine, &length, sizeof(length));
    memcpy(machine + 8, &id, sizeof(id));
    memcpy(machine + 16, &length, sizeof(length));
}

int main(void)
{
    unsigned char machine[0x620] = {0};
    float dimensions[2] = {0};
    set_identity(machine, "runtime-spawn-130-paydirt-cabinet");
    assert(probe_walk(machine, 11, dimensions) == 2);
    assert(dimensions[0] == 0.54f && dimensions[1] == 0.43f);
    assert(probe_walk(machine, 21, dimensions) == 0);

    set_identity(machine, "runtime-spawn-130-orange-road-coupe");
    assert(probe_walk(machine, 11, dimensions) == 0);
    machine[0x604] = 1;
    assert(probe_walk(machine, 11, dimensions) == 1);
    assert(probe_walk(machine, 21, dimensions) == 1);

    puts("Cabinet walk collision: exact identity and subtype select width/length only for Paydirt.");
    return 0;
}
