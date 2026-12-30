/* Broad phase in ship coordinates. Disjoint strips with a one-cell halo.
 * The constraint sweep visits i and its earlier neighbours in the original
 * order. In particular, waking a particle can affect a later pair that same
 * iteration, so an unordered atomic float reduction is not interchangeable. */
enum { GRID_X=160, GRID_Y=36, GRID_Z=48, GRID_N=GRID_X*GRID_Y*GRID_Z, MAX_STRIPS=GRID_X/2 };
typedef struct {V p; int i;} IndexedPoint;
#if defined(__ARM_NEON) && (defined(__GNUC__) || defined(__clang__))
#include <arm_neon.h>
#define SEVER_FILTER4 1
#elif defined(__SSE2__) && (defined(__GNUC__) || defined(__clang__))
#include <emmintrin.h>
#define SEVER_FILTER4 1
#endif
static int cell_start[GRID_N+1];
/* Coordinates are contiguous for NEON / SSE2. Three extra lanes make
 * the final unaligned vector load valid even at the full particle limit. */
static float gridx[MAXP+3],gridy[MAXP+3],gridz[MAXP+3];
static int gridi[MAXP+3];
static inline IndexedPoint fetch(int t){return (IndexedPoint){{gridx[t],gridy[t],gridz[t]},gridi[t]};}
static int strip_list[2*MAXP];
static uint64_t halo_wake[MAXP];
typedef struct {
    Drop *p;
    int strips,offset[MAX_STRIPS+1];
    float d,dt,reach2,inv,target;
} Query;
static inline int cell_key(int x,int y,int z){return x+GRID_X*(y+GRID_Y*z);}

/* start[k]..start[k+1] contains indices in decreasing order, just like
 * pushing particles onto the original per-cell lists. Out-of-domain inputs
 * use the unbounded hash path, never clamping particles to this grid. */
/* Scratch arrays are reused after admit() and before floaters(). For this
 * sweep cx = X column, cy = sorted slot, cz = owner, next = halo strip.
 * Each strip in a multi-strip grid is at least four cells wide, so a
 * particle can be read as a halo by at most one other strip. */
static int compact_grid(Query *q,Drop *p,int count,float inv,int workers) {
    int lo=GRID_X,hi=0;
    int hist[GRID_X];
    for(int x=0;x<GRID_X;x++)hist[x]=0;
    for(int i=0;i<=GRID_N;i++)cell_start[i]=0;
    for(int i=0;i<count;i++){
        V a=p[i].p;
        int x=(int)((a.x+24)*inv);
        int y=(int)((a.y+5)*inv);
        int z=(int)((a.z+7)*inv);
        if(x<1||x>=GRID_X-1||y<1||y>=GRID_Y-1||z<1||z>=GRID_Z-1)return 0;
        int key=cell_key(x,y,z);
        keys[i]=key;
        if(x<lo)lo=x;
        if(x>hi)hi=x;
        cx[i]=x;
        hist[x]++;
        cell_start[key]++;
    }
    int sum=0;
    for(int i=0;i<=GRID_N;i++){
        sum+=cell_start[i];
        cell_start[i]=sum;
    }
    /* Split near particle-count quantiles, leaving at least four columns
     * per strip. Offer two tasks per worker so faster cores can help. */
    int target=workers>1?workers*2:1;
    if(target>(hi-lo+1)/4)target=(hi-lo+1)/4;
    if(target<1)target=1;
    int owner_at[GRID_X],strips=1,used=0,begin=lo;
    for(int x=lo;x<=hi;x++){
        owner_at[x]=strips-1;
        used+=hist[x];
        if(strips<target && x-begin>=3 && hi-x>=4 &&
           (used*target>=count*strips || hi-x<=4*(target-strips))){
            begin=x+1;
            strips++;
        }
    }
    int halo_at[GRID_X];
    for(int x=lo;x<=hi;x++){
        int id=owner_at[x];
        halo_at[x]=x>lo && owner_at[x-1]<id?id-1:(x<hi && owner_at[x+1]>id?id+1:-1);
    }
    q->strips=strips;
    int cursor[MAX_STRIPS];
    for(int i=0;i<=strips;i++)q->offset[i]=0;
    for(int i=0;i<count;i++){
        int id=--cell_start[keys[i]];
        gridx[id]=p[i].p.x;
        gridy[id]=p[i].p.y;
        gridz[id]=p[i].p.z;
        gridi[id]=i;
        cy[i]=id;
        int owner=owner_at[cx[i]];
        int halo=halo_at[cx[i]];
        cz[i]=owner;
        next[i]=halo;
        q->offset[owner+1]++;
        if(halo>=0){
            q->offset[halo+1]++;
            halo_wake[i]=sleeping[i]?UINT64_MAX:0;
        }
    }
    for(int s=0;s<strips;s++){
        cursor[s]=q->offset[s];
        q->offset[s+1]+=q->offset[s];
    }
    for(int i=0;i<count;i++){
        strip_list[cursor[cz[i]]++]=i;
        if(next[i]>=0)strip_list[cursor[next[i]]++]=i;
    }
    return 1;
}

/* The speed threshold that wakes another particle (> .25 squared)
 * is strictly above the sleep threshold (.045 squared). During this
 * iteration velocity is immutable. A sleeping particle wakes exactly on
 * its first fast contact. Its owner updates the real flag in visit order.
 * The one neighbouring strip has a private copy and reconstructs the
 * event on demand without ever reading the owner's mutable flag. */
static inline uint64_t event_id(int high,int low_slot) {
    return ((uint64_t)high<<32)|(uint32_t)low_slot;
}
static uint64_t first_wake(Query *q,int i){
    Drop *p=q->p;
    V a=p[i].p;
    int key=keys[i];
    uint64_t first=UINT64_MAX-1;
    for(int z=-1;z<=1;z++)for(int y=-1;y<=1;y++){
        int row=key+GRID_X*(y+GRID_Y*z);
        for(int t=cell_start[row-1];t<cell_start[row+2];t++){
            int j=gridi[t];
            V v=sub(a,fetch(t).p);
            if(dot(v,v)>=q->reach2 || dot(p[j].v,p[j].v)<=.25f)continue;
            uint64_t id=i>j?event_id(i,t):event_id(j,cy[i]);
            if(id<first)first=id;
        }
    }
    halo_wake[i]=first;
    return first;
}
static inline int halo_asleep(Query *q,int i,uint64_t event){
    uint64_t first=halo_wake[i];
    if(first==UINT64_MAX)first=first_wake(q,i);
    return first>event;
}

/* The interior specialization never touches a strip boundary. The owner
 * alone writes the shift, viscosity and sleep flags of its own particles.
 * A boundary pair is evaluated on both sides, once per destination. */
static inline void solve_contact(Query *q,int strip,int i,Drop a,int own,int *si,V *sum,V *drag,int t,int interior){
    Drop *p=q->p;
    int j=gridi[t];
    int other=interior || cz[j]==strip;
    uint64_t ev=event_id(i,t);
    if(!own)*si=halo_asleep(q,i,ev);
    int sj=other?sleeping[j]:halo_asleep(q,j,ev);
    if(*si && sj)return;
    V v=sub(a.p,p[j].p);
    float r2=dot(v,v);
    if(r2>=q->reach2)return;
    if(r2<1e-10f){v=(V){.0001f,0,0};r2=1e-8f;}
    float len=root(r2), inv_len=1.f/len, w=1-len*q->inv;
    float wi=p[j].m/(a.m+p[j].m);
    float offset=len<q->target?.84f*(q->target-len):-0.f*w*q->d;
    V delta=mul(v,offset*inv_len);
    V visc=mul(sub(p[j].v,a.v),w*.018f*q->dt);
    if(own && *si && !sj && dot(p[j].v,p[j].v)>0.25f){sleeping[i]=0;*si=0;}
    if(other && !*si && sj && dot(a.v,a.v)>0.25f){sleeping[j]=0;sj=0;}
    if(own && !*si){
        float f=sj?1.f:wi;
        *sum=add(*sum,mul(delta,f));
        *drag=add(*drag,mul(visc,f));
    }
    if(other && !sj){
        float f=*si?1.f:(1.f-wi);
        correct[j].shift=sub(correct[j].shift,mul(delta,f));
        correct[j].dv=sub(correct[j].dv,mul(visc,f));
    }
}

/* Four squared distances per group, no reciprocal approximation.
 * The final contact test uses the same scalar arithmetic as the solver. */
#ifdef SEVER_FILTER4
static inline unsigned candidates4(int t,int i,V a,float r2){
#if defined(__ARM_NEON)
    float32x4_t x=vsubq_f32(vdupq_n_f32(a.x),vld1q_f32(gridx+t));
    float32x4_t y=vsubq_f32(vdupq_n_f32(a.y),vld1q_f32(gridy+t));
    float32x4_t z=vsubq_f32(vdupq_n_f32(a.z),vld1q_f32(gridz+t));
    float32x4_t d=vmlaq_f32(vmlaq_f32(vmulq_f32(x,x),y,y),z,z);
    uint32x4_t earlier=vcltq_s32(vld1q_s32(gridi+t),vdupq_n_s32(i));
    uint32x4_t mask=vandq_u32(earlier,vcltq_f32(d,vdupq_n_f32(r2)));
    uint32x4_t bits=vandq_u32(mask,(uint32x4_t){1,2,4,8});
#if defined(__aarch64__)
    return vaddvq_u32(bits);
#else
    uint32x2_t pairs=vadd_u32(vget_low_u32(bits),vget_high_u32(bits));
    return vget_lane_u32(vpadd_u32(pairs,pairs),0);
#endif
#else
    __m128 x=_mm_loadu_ps(gridx+t);
    __m128 y=_mm_loadu_ps(gridy+t);
    __m128 z=_mm_loadu_ps(gridz+t);
    __m128i k=_mm_loadu_si128((const __m128i*)(gridi+t));
    x=_mm_sub_ps(_mm_set1_ps(a.x),x);
    y=_mm_sub_ps(_mm_set1_ps(a.y),y);
    z=_mm_sub_ps(_mm_set1_ps(a.z),z);
    __m128 r=_mm_add_ps(_mm_add_ps(_mm_mul_ps(x,x),_mm_mul_ps(y,y)),_mm_mul_ps(z,z));
    __m128 earlier=_mm_castsi128_ps(_mm_cmpgt_epi32(_mm_set1_epi32(i),k));
    return (unsigned)_mm_movemask_ps(_mm_and_ps(earlier,_mm_cmplt_ps(r,_mm_set1_ps(r2))));
#endif
}
#endif

static void solve_strip(void *data,uint32_t index){
    Query *q=data;
    int strip=(int)index;
    for(int pos=q->offset[strip];pos<q->offset[strip+1];pos++){
        int i=strip_list[pos];
        int own=cz[i]==strip;
        int si=own?sleeping[i]:0;
        Drop a=q->p[i];
        V sum={0},drag={0};
        int key=keys[i];
        int left=own?-1:(cz[i]<strip?1:-1),right=own?2:left+1;
        /* This is a staging buffer, not a neighbour cap. Flush and
         * continue the same row if a highly compressed cell fills it. */
        int ids[96],n=0;
        float safe=q->reach2*1.00001f;
        for(int z=-1;z<=1;z++)for(int y=-1;y<=1;y++){
            int row=key+GRID_X*(y+GRID_Y*z);
            int last=cell_start[row+right];
            int t=cell_start[row+left];
#ifdef SEVER_FILTER4
            /* The three padding records are immutable. Mask out lanes
             * beyond the current row, even across a cell or strip boundary. */
            for(;t<last;t+=4){
                unsigned mask=candidates4(t,i,a.p,safe);
                if(last-t<4)mask&=(1u<<(last-t))-1u;
                /* Keep retained lanes in ascending slot order. Extra stores
                 * land in the unused end of the batch and are overwritten. */
                static const int lanes[16][4]={
                    {0},{0},{1},{0,1},{2},{0,2},{1,2},{0,1,2},
                    {3},{0,3},{1,3},{0,1,3},{2,3},{0,2,3},{1,2,3},{0,1,2,3}
                };
                static const unsigned char used[16]={0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4};
#if defined(__ARM_NEON)
                vst1q_s32(ids+n,vaddq_s32(vdupq_n_s32(t),vld1q_s32(lanes[mask])));
#else
                __m128i seq=_mm_loadu_si128((const __m128i*)lanes[mask]);
                _mm_storeu_si128((__m128i*)(ids+n),_mm_add_epi32(_mm_set1_epi32(t),seq));
#endif
                n+=used[mask];
                if(n>92){
                    for(int k=0;k<n;k++)solve_contact(q,strip,i,a,own,&si,&sum,&drag,ids[k],0);
                    n=0;
                }
            }
#else
            for(;t<last;t++){
                IndexedPoint b=fetch(t);
                V v=sub(a.p,b.p);
                if(b.i<i && dot(v,v)<safe)ids[n++]=t;
                if(n==96){
                    for(int k=0;k<n;k++)solve_contact(q,strip,i,a,own,&si,&sum,&drag,ids[k],0);
                    n=0;
                }
            }
#endif
        }
        if(own && next[i]<0){
            for(int k=0;k<n;k++)solve_contact(q,strip,i,a,1,&si,&sum,&drag,ids[k],1);
        }else{
            for(int k=0;k<n;k++)solve_contact(q,strip,i,a,own,&si,&sum,&drag,ids[k],0);
        }
        if(own){correct[i].shift=sum;correct[i].dv=drag;}
    }
}

static void neighbors(Drop *p,int count,float d,float dt,float rest_ratio,float reach_ratio,int workers){
    const float reach=reach_ratio*d,reach2=reach*reach,inv=1/reach;
    Query q; q.p=p;q.d=d;q.dt=dt;q.reach2=reach2;q.inv=inv;q.target=rest_ratio*d;
    if(count<2048 || rest_ratio<.60f || !compact_grid(&q,p,count,inv,workers)){
        hash_neighbors(p,count,d,dt,rest_ratio,reach_ratio);
        return;
    }
    water_group(solve_strip,&q,q.strips,workers);
}
