#include <assert.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

typedef struct { float center[3], half[3]; uint32_t flags; } Box;
extern int probe_moving(const char *), probe_attachment(const char *), probe_wheels(const char *);
extern int probe_rock_specs(const char *, const Box **);
extern const Box paydirt_stock_rock_specs[];
typedef struct {float center[3], half[3], rotation[4]; uint32_t flags;} Precise;
extern size_t probe_precise(const char *, const void *, const Precise **);

static void set_identity(char *machine, const char *id)
{
    size_t n = strlen(id);
    memcpy(machine, &n, sizeof n);
    memcpy(machine + 8, &id, sizeof id);
    memcpy(machine + 16, &n, sizeof n);
}

static int contains(const Box *boxes, int count, float x, float y, float z)
{
    for (int i=0; i<count; ++i) {
        if (fabsf(x-boxes[i].center[0]) <= boxes[i].half[0]+.0001f &&
            fabsf(y-boxes[i].center[1]) <= boxes[i].half[1]+.0001f &&
            fabsf(z-boxes[i].center[2]) <= boxes[i].half[2]+.0001f)
            return 1;
    }
    return 0;
}

int main(void)
{
    char m[0x620] = {0}; const Box *boxes = NULL;
    m[0x616] = 11; set_identity(m, "runtime-spawn-42-paydirt-cabinet");
    assert(probe_moving(m)==2 && probe_attachment(m)==2 && probe_wheels(m)==2);
    int n=probe_rock_specs(m,&boxes); assert(n==7 && boxes!=paydirt_stock_rock_specs);
    assert(contains(boxes,n,0,.02,0) && contains(boxes,n,0,.91,.38));
    assert(contains(boxes,n,.45,1.26,.06) && contains(boxes,n,0,1.67,0));
    assert(!contains(boxes,n,0,1.68,0) && !contains(boxes,n,0,.70,1.30));
    assert(!contains(boxes,n,.45,.75,.08) && !contains(boxes,n,.7,.3,-1.2));
    const Precise *precise;
    assert(probe_precise(m,paydirt_stock_rock_specs,&precise)==7*sizeof(Precise));
    for (int i=0; i<n; ++i) {
        assert(memcmp(&boxes[i],&precise[i],6*sizeof(float))==0);
        assert(precise[i].rotation[0]==0 && precise[i].rotation[1]==0 &&
               precise[i].rotation[2]==0 && precise[i].rotation[3]==1);
    }
    m[0x616]=10;
    assert(probe_moving(m)==0 && probe_attachment(m)==0 && probe_wheels(m)==2);
    assert(probe_rock_specs(m,&boxes)==5 && boxes==paydirt_stock_rock_specs);
    set_identity(m,"runtime-spawn-42-orange-road-coupe"); m[0x616]=11;
    assert(probe_moving(m)==0 && probe_attachment(m)==0 && probe_wheels(m)==0);
    assert(probe_rock_specs(m,&boxes)==5 && boxes==paydirt_stock_rock_specs);
    assert(probe_precise(m,paydirt_stock_rock_specs,&precise)==792 &&
           (const void *)precise==(const void *)paydirt_stock_rock_specs);
    m[0x604]=1;
    assert(probe_moving(m)==1 && probe_attachment(m)==1);
    puts("Cabinet uses its fitted shell and lever; native pickup wheel and attachment geometry excluded.");
}
