/* Compile against exactly the production solver. QEMU here is a correctness
   check only. No timing and no Godot or Android device required. */
#include "sever.c"
static int cells_scratch[16384],result_scratch[10000];
static PanelSpan spans_test[320];
static PanelBox fixture[320];
static int32_t packet[4+320+64];
static void *local_alloc(size_t n,GDExtensionBool pad){(void)pad;return n<=sizeof(cells_scratch)?cells_scratch:0;}
static void local_drop(void *p,GDExtensionBool pad){(void)p;(void)pad;}
static void put_plate(int i,float x,float y,float kind){
    fixture[i].lo=(V){x-.53f,y-.53f,-.2f};
    fixture[i].hi=(V){x+.53f,y+.53f,.2f};
    fixture[i].leaf=kind;
}
static int verify_local(void){
    grid_allocate=local_alloc;grid_release=local_drop;
    int accepted=0,broken=0,wrong=0;
    for(int test=0;test<1024;++test){
        /* Two load-bearing rows with a third row of glass. Remove the
           lower plate, sometimes the upper one as well. A local insert
           can reconnect the two halves only when it is structural. */
        int center=2+((test>>3)%20),lost=1+(test&1),base=72;
        for(int i=0;i<base;++i)put_plate(i,(i%24)-12,i/24,i>=48);
        int old=visit_panels(fixture,base,spans_test,result_scratch);
        if(!old||result_scratch[0]!=1)return 1;
        for(int j=0;j<lost;++j)fixture[center+24*j].leaf=-1;
        int n=base;
        if(test&2)put_plate(n++,center-12,0,(test>>2)&1);
        if(test&8)put_plate(n++,center-12,1,(test>>4)&1);
        if(test&256)put_plate(n++,center-12,6,0);
        int count=0,radius=1+((test>>5)&7);
        for(int i=0;i<n;++i){
            int d=(i%24)-center;
            if(fixture[i].leaf>=0 && (i>=base || (d>=-radius && d<=radius)))packet[4+count++]=i;
        }
        packet[0]=n;packet[1]=base;packet[2]=count;packet[3]=lost;
        for(int j=0;j<lost;++j)packet[4+count+j]=center+24*j;
        int local=section_connected(fixture,packet);
        if(!visit_panels(fixture,n,spans_test,result_scratch))return 2;
        if(result_scratch[0]!=1)broken++;
        if(local)accepted++;
        if(local && result_scratch[0]!=1)wrong++;
    }
    /* Every boundary slot occupied, including a full local flood stack. */
    for(int i=0;i<320;++i){put_plate(i,0,0,0);packet[4+i]=i;}
    packet[0]=320;packet[1]=1;packet[2]=320;packet[3]=0;
    if(!section_connected(fixture,packet))return 3;
    packet[4+319]=320;
    if(section_connected(fixture,packet))return 4;
#ifdef HOST
    extern int printf(const char *,...);
    printf("cases=%d accepted=%d split=%d false_accept=%d\n",1024,accepted,broken,wrong);
#endif
    return (wrong || !accepted || !broken)?5:0;
}
#ifdef HOST
int main(void){return verify_local();}
#else
void _start(void){
    int code=verify_local();
#ifdef __aarch64__
    register long status __asm__("x0")=code;
    register long nr __asm__("x8")=93;
#else
    register long status __asm__("r0")=code;
    register long nr __asm__("r7")=1;
#endif
    __asm__ volatile ("svc #0"::"r"(status),"r"(nr):"memory");
    __builtin_unreachable();
}
#endif
