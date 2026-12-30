/* Solver in the moving hull frame, lengths in model units (1 unit = 1.8 m).
 * Data layout shared with hold.gd: 64 header, capacity * (xyz,velocity,mass),
 * oriented colliders, then optional MultiMesh rows. s[60]=1 selects compact
 * ArrayMesh storage and s[61] is the requested worker count. The API also
 * returns the mean number of participating pair workers and the elapsed
 * pair time in microseconds via s[62] and s[63], respectively. */
typedef struct {float x,y,z;} V;
static inline V add(V a,V b){return (V){a.x+b.x,a.y+b.y,a.z+b.z};}
static inline V sub(V a,V b){return (V){a.x-b.x,a.y-b.y,a.z-b.z};}
static inline V mul(V a,float b){return (V){a.x*b,a.y*b,a.z*b};}
static inline float dot(V a,V b){return a.x*b.x+a.y*b.y+a.z*b.z;}
static inline V cross(V a,V b){return (V){a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x};}
static inline float max(float a,float b){return a>b?a:b;}
static inline float min(float a,float b){return a<b?a:b;}
#if defined(_MSC_VER)
#include <math.h>
static inline float absf(float x){return fabsf(x);}
static inline float root(float x){return sqrtf(x);}
static inline float cbrt_fast(float x){return cbrtf(x);}
#define SEVER_STATIC_ASSERT(cond, msg) static_assert(cond, msg)
#else
static inline float absf(float x){return __builtin_fabsf(x);}
static inline float root(float x){return __builtin_sqrtf(x);}
static inline float cbrt_fast(float x){
    if(x<=1.001f)return 1.f;
    float y=1.f+(x-1.f)*.333f;
    y=(2.f*y+x/(y*y))*.3333333f;
    return (2.f*y+x/(y*y))*.3333333f;
}
#define SEVER_STATIC_ASSERT(cond, msg) _Static_assert(cond, msg)
#endif
static inline V limit(V a,float r){float q=dot(a,a);return q>r*r?mul(a,r/root(q)):a;}
static inline int index_at(float x,int n){return x>0?(x<n?(int)x:n-1):0;}
typedef struct {V p,v; float m;} Drop;
typedef struct {V p,h,x,y,z,v; float dynamic; V impulse,torque; float pad[2];} Solid;
SEVER_STATIC_ASSERT(sizeof(Solid)==STRIDE*4,"collider layout");
#define HASH_SIZE 65536
#define HASH_MASK (HASH_SIZE-1)
static inline int hash_cell(int x,int y,int z){
    return (int)(((unsigned)x*73856093u ^ (unsigned)y*19349663u ^ (unsigned)z*83492791u) & HASH_MASK);
}
static V before[MAXP];
typedef struct {V shift,dv;} Correction;
static Correction correct[MAXP];
static unsigned char sleeping[MAXP];
static unsigned char bulk_occ[96*12*24];
static V prev_up={0,1,0};
static int sleep_ready=0;
static int buckets[HASH_SIZE],next[MAXP],keys[MAXP],cx[MAXP],cy[MAXP],cz[MAXP];
/* The extension accepts at most 50,000 colliders. Store the identity
 * basis flag in the next bit, leaving all 16 index bits intact. */
enum { BOX_ID=65535, BOX_ALIGNED=65536 };
static int coarse[48*12*14+1],link_to[200000];
/* 32,768 is the inline capacity in cell *memberships*, not bodies.
 * A small box on a grid corner already needs eight. The single hull job
 * owns this index; no worker can use it during construction or release. */
enum { DYN_INLINE=32768 };
static int dyn_coarse[48*12*14],dyn_buf[2*DYN_INLINE];
static int *dyn_to=dyn_buf,*dyn_next=dyn_buf+DYN_INLINE,dyn_capacity=DYN_INLINE;
#ifdef SEVER_GRID_STORAGE
static void release_dynamic_links(void){
    if(dyn_to!=dyn_buf)grid_release(dyn_to,0);
    dyn_to=dyn_buf;dyn_next=dyn_buf+DYN_INLINE;dyn_capacity=DYN_INLINE;
}
static int grow_dynamic_links(void){
    if(!grid_allocate || !grid_release || dyn_capacity>134217727)return 0;
    int cap=dyn_capacity*2;
    int *p=(int*)grid_allocate((size_t)cap*2*sizeof(int),0);
    if(!p)return 0;
    for(int k=0;k<dyn_capacity;k++){p[k]=dyn_to[k];p[k+cap]=dyn_next[k];}
    release_dynamic_links();
    dyn_to=p;dyn_next=p+cap;dyn_capacity=cap;
    return 1;
}
#else
/* Freestanding numerical test harness without the Godot allocator. */
static int grow_dynamic_links(void){return 0;}
#endif
static int cached_static=-1,cached_nb_static=-1;
static float cached_r=-1.f;
static void sn_forget_walls(void);
static float extent(float a,float b,float c,V h){return absf(a)*h.x+absf(b)*h.y+absf(c)*h.z;}
/* Identical cell extents and order for the worker and the independent
 * main-thread scan. Only the worker may invalidate the surface cache. */
static int build_wall_grid(Solid *boxes,int n_static,float r,int *starts,int *links){
    int count=0;
    for(int j=0;j<=48*12*14;j++)starts[j]=0;
    /* Static rebuilds are infrequent. Count cell memberships, then
     * fill contiguous spans backwards to preserve projection order. */
    for(int pass=0;pass<2;pass++){
        for(int j=0;j<n_static;j++){
            Solid *b=boxes+j;
            b->impulse=b->torque=(V){0};
            float x=extent(b->x.x,b->y.x,b->z.x,b->h)+r;
            float y=extent(b->x.y,b->y.y,b->z.y,b->h)+r;
            float z=extent(b->x.z,b->y.z,b->z.z,b->h)+r;
            int aligned=b->dynamic<=0 && b->x.x==1 && b->y.y==1 && b->z.z==1 &&
                b->x.y==0 && b->x.z==0 && b->y.x==0 && b->y.z==0 && b->z.x==0 && b->z.y==0;
            int entry=j | (aligned?BOX_ALIGNED:0);
            for(int k=index_at(b->p.z+7-z,14);k<=index_at(b->p.z+7+z,14);k++)
            for(int l=index_at(b->p.y+5-y,12);l<=index_at(b->p.y+5+y,12);l++)
            for(int m=index_at(b->p.x+24-x,48);m<=index_at(b->p.x+24+x,48);m++){
                int key=m+48*(l+12*k);
                if(pass)links[--starts[key]]=entry;
                else{
                    if(count>=200000)return 0;
                    starts[key]++;count++;
                }
            }
        }
        if(!pass)for(int j=1;j<=48*12*14;j++)starts[j]+=starts[j-1];
    }
    return 1;
}
static int solid_grid(Solid *boxes,int nb,int n_static,int dirty,float r){
    if(dirty || n_static!=cached_nb_static || r!=cached_r || n_static!=cached_static){
        /* Never reuse a partially rebuilt index if link capacity is hit. */
        cached_nb_static=cached_static=-1;
        sn_forget_walls();
        if(!build_wall_grid(boxes,n_static,r,coarse,link_to))return 0;
        cached_nb_static=n_static;
        cached_static=n_static;
        cached_r=r;
    }
    int dcount=0;
#ifdef SEVER_GRID_STORAGE
    if(nb==n_static && dyn_to!=dyn_buf)release_dynamic_links();
#endif
    for(int j=0;j<48*12*14;j++)dyn_coarse[j]=-1;
    for(int j=n_static;j<nb;j++){
        Solid *b=boxes+j;
        b->impulse=b->torque=(V){0};
        float x=extent(b->x.x,b->y.x,b->z.x,b->h)+r;
        float y=extent(b->x.y,b->y.y,b->z.y,b->h)+r;
        float z=extent(b->x.z,b->y.z,b->z.z,b->h)+r;
        for(int k=index_at(b->p.z+7-z,14);k<=index_at(b->p.z+7+z,14);k++)
        for(int l=index_at(b->p.y+5-y,12);l<=index_at(b->p.y+5+y,12);l++)
        for(int m=index_at(b->p.x+24-x,48);m<=index_at(b->p.x+24+x,48);m++){
            if(dcount>=dyn_capacity && !grow_dynamic_links())return 0;
            int key=m+48*(l+12*k);
            dyn_to[dcount]=j;dyn_next[dcount]=dyn_coarse[key];dyn_coarse[key]=dcount++;
        }
    }
    return 1;
}
static inline void project_box(Drop *a,Solid *b,float r,float dt){
    V u=sub(a->p,b->p);
    float x=dot(u,b->x),y=dot(u,b->y),z=dot(u,b->z);
    float dx=b->h.x+r-absf(x),dy=b->h.y+r-absf(y),dz=b->h.z+r-absf(z);
    if(dx<=0 || dy<=0 || dz<=0)return;
    V n;
    float t;
    if(dx<dy && dx<dz){t=dx;n=mul(b->x,x>=0?1:-1);}
    else if(dy<dz){t=dy;n=mul(b->y,y>=0?1:-1);}
    else {t=dz;n=mul(b->z,z>=0?1:-1);}
    if(b->dynamic>0){
        float share=b->dynamic/(a->m+b->dynamic);
        t=min(t,r*.45f)*share;
        float approach=max(0,dot(sub(b->v,a->v),n));
        V impulse=mul(n,-a->m*.09f*min(t/dt,approach));
        b->impulse=add(b->impulse,impulse);
        b->torque=add(b->torque,cross(mul(u,1.8f),impulse));
    }
    a->p=add(a->p,mul(n,t));
}
static inline void project_static(Drop *a,Solid *boxes,int entry,float r,float dt){
    Solid *b=boxes+(entry&BOX_ID);
    /* Reject only. Even for a perfectly aligned static wall, leave
     * penetration, direction and tie-breaking to the original code. */
    if(entry&BOX_ALIGNED){
        V u=sub(a->p,b->p);
        float dx=b->h.x+r-absf(u.x),dy=b->h.y+r-absf(u.y),dz=b->h.z+r-absf(u.z);
        if(dx<=0 || dy<=0 || dz<=0)return;
    }
    project_box(a,b,r,dt);
}
/* Project each sphere outside its nearby oriented boxes. A body gets the
 * opposite contact impulse and torque about its centre at the contact. */
static void project(Drop *a,Solid *boxes,float r,float dt){
    int key=index_at(a->p.x+24,48)+48*(index_at(a->p.y+5,12)+12*index_at(a->p.z+7,14));
    for(int k=coarse[key];k<coarse[key+1];k++)
        project_static(a,boxes,link_to[k],r,dt);
    for(int k=dyn_coarse[key];k>=0;k=dyn_next[k])
        project_box(a,boxes+dyn_to[k],r,dt);
}
static void hash_neighbors(Drop *p,int count,float d,float dt,float rest_ratio,float reach_ratio){
    const float reach=reach_ratio*d, reach2=reach*reach, inv=1/reach;
    const float target=rest_ratio*d;
    for(int i=0;i<count;i++){
        V a=p[i].p;
        int ix=(int)((a.x+24)*inv);
        int iy=(int)((a.y+5)*inv);
        int iz=(int)((a.z+7)*inv);
        cx[i]=ix;cy[i]=iy;cz[i]=iz;
        int key=hash_cell(ix,iy,iz);
        keys[i]=key;
        buckets[key]=-1;
        correct[i].shift=correct[i].dv=(V){0};
    }
    for(int i=0;i<count;i++){
        int ix=cx[i],iy=cy[i],iz=cz[i],key=keys[i];
        int si=sleeping[i];
        Drop a=p[i];
        for(int z=-1;z<=1;z++)for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){
            int h=hash_cell(ix+x,iy+y,iz+z);
            for(int j=buckets[h];j>=0;j=next[j]){
                int sj=sleeping[j];
                if(si && sj)continue;
                V v=sub(a.p,p[j].p);
                float q=dot(v,v);
                if(q>=reach2)continue;
                if(q<1e-10f){v=(V){.0001f,0,0};q=1e-8f;}
                float len=root(q), inv_len=1.f/len, w=1-len*inv;
                float wi=p[j].m/(a.m+p[j].m);
                // Unilateral distance constraints + low viscosity so water spreads flat quickly.
                float coh=rest_ratio<.60f?.006f:0.f;
                float offset=len<target?.84f*(target-len):-coh*w*d;
                V delta=mul(v,offset*inv_len);
                float visc_k=rest_ratio<.60f?.23f:.018f;
                V visc=mul(sub(p[j].v,a.v),w*visc_k*dt);
                if(si && !sj && dot(p[j].v,p[j].v)>0.25f){sleeping[i]=0;si=0;}
                if(!si && sj && dot(a.v,a.v)>0.25f){sleeping[j]=0;sj=0;}
                if(!si){
                    float f=sj?1.f:wi;
                    correct[i].shift=add(correct[i].shift,mul(delta,f));
                    correct[i].dv=add(correct[i].dv,mul(visc,f));
                }
                if(!sj){
                    float f=si?1.f:(1.f-wi);
                    correct[j].shift=sub(correct[j].shift,mul(delta,f));
                    correct[j].dv=sub(correct[j].dv,mul(visc,f));
                }
            }
        }
        next[i]=buckets[key];buckets[key]=i;
    }
    for(int i=0;i<count;i++)buckets[keys[i]]=-1;
}
#include "water_pairs.h"
#include "project_parallel.h"
/* Reject incoming sea parcels only when the inlet is genuinely packed.
 * Newly spawned batch siblings do not choke each other out. */
static int admit(Drop *p,int old,int count,float d,float *s,float rest_ratio){
    int n=0;
    float cell_r=1.18f*d;
    float inv=1/cell_r, inv2=inv*inv;
    float rr2=(rest_ratio*d)*(rest_ratio*d);
    for(int i=0;i<count;i++){
        V a=p[i].p;
        int ix=(int)((a.x+24)*inv);
        int iy=(int)((a.y+5)*inv);
        int iz=(int)((a.z+7)*inv);
        int key=hash_cell(ix,iy,iz);
        if(i>=old){
            float density=0;
            for(int z=-1;z<=1;z++)for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){
                int h=hash_cell(ix+x,iy+y,iz+z);
                for(int j=buckets[h];j>=0;j=next[j]){
                    V delta=sub(a,p[j].p);
                    float q=dot(delta,delta);
                    if(q>=cell_r*cell_r)continue;
                    density+=1-q*inv2;
                    if(q<rr2*(j>=old?.24f:.14f))density+=3.0f;
                }
            }
            float depth=max(0,-s[49]-dot(a,(V){s[46],s[47],s[48]}));
            if(density>3.8f+min(4.2f,.85f*depth)){ s[51]+=p[i].m; continue; }
        }
        p[n]=p[i];
        sleeping[n]=(i<old)?sleeping[i]:0;
        keys[n]=key;
        next[n]=buckets[key];
        buckets[key]=n++;
    }
    for(int i=0;i<n;i++)buckets[keys[i]]=-1;
    return n;
}
static float beam(float x){
    if(x>10.f){float t=(x-10.f)/12.f; if(t>1.f)t=1.f; float u=max(0.f,1.f-t*t); float ru=root(u); return max(0.35f,5.0f*ru*root(ru));}
    if(x<-12.f){float t=(-x-12.f)/10.f; if(t>1.f)t=1.f; return max(1.85f,5.0f*(1.f-0.58f*t*t));}
    return 5.0f;
}
/* The sea outside a cut exerts hydrostatic pressure across a thicker boundary
 * layer so inflow forms a strong jet instead of stalling at the hull skin. */
static V sea_push(V a,float d,float *s){
    float depth=-s[49]-dot(a,(V){s[46],s[47],s[48]});
    if(depth<=0)return (V){0};
    float band=d*.95f;
    float side=max(0,1+(absf(a.z)-beam(a.x))/band);
    float ends=max(0,1+(absf(a.x)-22.f)/band);
    float keel=max(0,1-(a.y+1.5f)/band);
    float deck=max(0,1+(a.y-1.9f)/band);
    V n={a.x<0?ends:-ends,keel-deck,a.z<0?side:-side};
    if(a.x>10)n.x-=side*.55f;
    if(a.x< -12)n.x+=side*.45f;
    return mul(n,9.81f*depth/(1.8f*d));
}
static int cell(V a,float inv){
    return hash_cell((int)((a.x+24)*inv),(int)((a.y+5)*inv),(int)((a.z+7)*inv));
}
/* Eight subvolumes displace water where supported by neighboring drops.
 * Distribute the reaction among those drops. */
static void floaters(Solid *boxes,int nb,Drop *p,int count,V gravity,float dt,float d){
    int start=0;
    while(start<nb && boxes[start].dynamic<=0)start++;
    if(start==nb)return;
    float inv=1/(2*d), inv2=inv*inv;
    for(int i=0;i<count;i++){
        int ix=(int)((p[i].p.x+24)*inv);
        int iy=(int)((p[i].p.y+5)*inv);
        int iz=(int)((p[i].p.z+7)*inv);
        int key=hash_cell(ix,iy,iz);
        keys[i]=key;next[i]=buckets[key];buckets[key]=i;
    }
    for(int j=start;j<nb;j++){
        Solid *b=boxes+j;
        /* Only game debris opts into the two spare snapshot fields. The
         * full path, including the eight reaction updates, is unchanged
         * for untagged bodies. All OBB contacts have already been solved. */
        if(b->dynamic<=0 || b->pad[0]<=-10.f)continue;
        const int simple=b->pad[0]<0;
        const float resistance=b->pad[0]==0?3.4f:3.4f*absf(b->pad[0]);
        float displaced=5832*b->h.x*b->h.y*b->h.z;
        for(int k=0;k<(simple?1:8);k++){
            V u=add(add(mul(b->x,b->h.x*(k&1?.55f:-.55f)),mul(b->y,b->h.y*(k&2?.55f:-.55f))),mul(b->z,b->h.z*(k&4?.55f:-.55f)));
            if(simple)u=(V){0};
            V a=add(b->p,u),flow={0};
            int ix=(int)((a.x+24)*inv),iy=(int)((a.y+5)*inv),iz=(int)((a.z+7)*inv);
            int n=0,ids[64];
            float weights[64],sum=0;
            for(int z=-1;z<=1;z++)for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++)
            for(int i=buckets[hash_cell(ix+x,iy+y,iz+z)];i>=0 && n<64;i=next[i]){
                V v=sub(a,p[i].p);
                float w=1-dot(v,v)*inv2;
                if(w<=0)continue;
                w*=w;
                sum+=w;flow=add(flow,mul(p[i].v,w));
                ids[n]=i;weights[n++]=w;
            }
            if(!n)continue;
            V drag=mul(sub(mul(flow,1/sum),b->v),resistance);
            float mass=min(displaced,b->dynamic*.5f)*min(1,sum*.47f);
            if(simple)mass*=8.f;
            V push=mul(sub(drag,gravity),1.8f*dt*mass);
            b->impulse=add(b->impulse,push);
            b->torque=add(b->torque,cross(mul(u,1.8f),push));
            for(int i=0;i<n;i++){
                Drop *dp=p+ids[i];
                dp->v=sub(dp->v,mul(push,weights[i]/(sum*1.8f*dp->m)));
            }
        }
    }
    for(int i=0;i<count;i++)buckets[keys[i]]=-1;
}
/* Hybrid bulk-water sleep pass: ONLY truly calm, deep interior particles
 * (speed < 0.18 m/s, surrounded on all sides + above by fluid, well below
 * the surface, stable hull tilt, no recent damage) sleep. Active surface
 * particles stay 100% live so water spreads flat instead of piling like ice! */
static int update_sleeping(Drop *p,int count,float d,float *s,int dirty,int is_lab){
    if(is_lab || count<150){
        for(int i=0;i<count;i++)sleeping[i]=0;
        sleep_ready=0;
        return 0;
    }
    V up={s[46],s[47],s[48]};
    float tilt_delta=absf(up.x-prev_up.x)+absf(up.y-prev_up.y)+absf(up.z-prev_up.z);
    if(dirty || !sleep_ready || tilt_delta>0.012f){
        for(int i=0;i<count;i++)sleeping[i]=0;
        prev_up=up;
        sleep_ready=1;
        return 0;
    }
    const float ox=-22.5f,oy=-1.65f,oz=-5.35f;
    const float hx=45.0f/95.f,hy=3.80f/11.f,hz=10.70f/23.f;
    const float invx=1.f/hx,invy=1.f/hy,invz=1.f/hz;
    for(int i=0;i<96*12*24;i++)bulk_occ[i]=0;
    for(int i=0;i<count;i++){
        V a=p[i].p;
        int gx=index_at((a.x-ox)*invx,96);
        int gy=index_at((a.y-oy)*invy,12);
        int gz=index_at((a.z-oz)*invz,24);
        bulk_occ[gx+96*(gy+12*gz)]=1;
    }
    int n_sleep=0;
    float edge_pad=max(d*1.05f,0.28f);
    for(int i=0;i<count;i++){
        V a=p[i].p;
        /* Only sleep genuinely calm particles — never freeze flowing/falling water! */
        if(dot(p[i].v,p[i].v)>0.045f || a.y<-1.48f || a.y>1.50f || absf(a.x)>21.2f || absf(a.z)>beam(a.x)-edge_pad){
            sleeping[i]=0;
            continue;
        }
        int gx=index_at((a.x-ox)*invx,96);
        int gy=index_at((a.y-oy)*invy,12);
        int gz=index_at((a.z-oz)*invz,24);
        if(gx<=1 || gx>=94 || gy<=0 || gy>=10 || gz<=1 || gz>=22){
            sleeping[i]=0;
            continue;
        }
        int base=gx+96*(gy+12*gz);
        /* Require fluid on all 4 horizontal sides AND above AND directly below (never near floor/edges/mounds!). */
        int surrounded=bulk_occ[base-1] && bulk_occ[base+1]
            && bulk_occ[base-96*12] && bulk_occ[base+96*12]
            && bulk_occ[base+96] && bulk_occ[base-96];
        if(surrounded){
            /* Keep sleeping particles away from steep columns: also require 2 layers above OR very slow speed. */
            if(bulk_occ[base+96*2] || dot(p[i].v,p[i].v)<0.015f){
                sleeping[i]=1;
                n_sleep++;
            } else {
                sleeping[i]=0;
            }
        } else {
            sleeping[i]=0;
        }
    }
    return n_sleep;
}
static void simulate(float *s){
    int count=(int)s[0],cap=(int)s[7],nb=(int)s[8];
    float d=s[1];
    int is_lab=s[45]!=0.f;
    float rest_ratio=is_lab?.50f:.88f;
    float reach_ratio=is_lab?.75f:1.12f;
    float r=(is_lab?.23f:.25f)*d;
    int steps=s[2]>.036f?2:1;
    float dt=s[2]/steps;
    V gravity={s[4],s[5],s[6]};
    Drop *p=(Drop*)(s+HEADER);
    Solid *boxes=(Solid*)(p+cap);
    float *render=s[60]==1.f?0:(float*)(boxes+nb);
    int workers=s[61]>=1.f && s[61]<=8.f?(int)s[61]:1;
    static int ready;
    if(!ready){for(int i=0;i<HASH_SIZE;i++)buckets[i]=-1;ready=1;}
    int n_static=(int)s[54];
    int dirty=s[53]!=0.f || n_static<=0 || n_static>nb;
    if(n_static<=0 || n_static>nb) n_static=0;
    s[51]=0;
    if(!solid_grid(boxes,nb,n_static,dirty,r)){s[11]=-1;s[53]=1;return;}
    s[53]=0;
    s[11]=0;
    if(s[52] && s[50]>=0 && s[50]<count)
        count=admit(p,(int)s[50],count,d,s,rest_ratio);
    int n_sleep=update_sleeping(p,count,d,s,dirty,is_lab);
    int split=workers>1 && n_static>=48 && count>=4096;
    int reactive=0;
    if(split){
        for(int i=0;i<n_static;i++)if(boxes[i].dynamic>0){split=0;break;}
        for(int i=n_static;i<nb;i++)if(boxes[i].dynamic>0){reactive=1;break;}
    }
    float vmax=max(1.45f*r/dt,4.5f);
    for(int t=0;t<steps;t++){
        for(int i=0;i<count;i++){
            if(sleeping[i])continue;
            before[i]=p[i].p;
            V accel=is_lab?gravity:add(gravity,sea_push(before[i],d,s));
            p[i].v=limit(add(p[i].v,mul(accel,dt)),vmax);
            p[i].p=add(p[i].p,mul(p[i].v,dt));
            if(!split)project(p+i,boxes,r,dt);
        }
        if(split)obstacle_pass(p,count,boxes,reactive,r,dt,workers);
        for(int k=0;k<(int)s[3];k++){
#ifdef SEVER_WATER_METRICS
            uint32_t pass_begin=water_pair_begin();
#endif
            neighbors(p,count,d,dt,rest_ratio,reach_ratio,workers);
#ifdef SEVER_WATER_METRICS
            water_pair_end(pass_begin);
#endif
            for(int i=0;i<count;i++){
                if(sleeping[i])continue;
                p[i].p=add(p[i].p,limit(add(correct[i].shift,correct[i].dv),.48f*r));
                if(!split)project(p+i,boxes,r,dt);
            }
            if(split)obstacle_pass(p,count,boxes,reactive,r,dt,workers);
        }
        for(int i=0;i<count;i++){
            if(sleeping[i])continue;
            p[i].v=mul(sub(p[i].p,before[i]),(1-(is_lab?.14f:.05f)*dt)/dt);
        }
    }
#ifdef SEVER_WATER_METRICS
    uint32_t buoy_start=water_ticks();
#endif
    floaters(boxes,nb,p,count,gravity,s[2],d);
#ifdef SEVER_WATER_METRICS
    s[9]=water_read_ticks?(float)(water_ticks()-buoy_start):-1.f;
#endif
    for(int i=12;i<40;i++)s[i]=0;
    float max_y=-1000;
    int near=0;
    float cam_density=0;
    V eye={s[40],s[41],s[42]};
    V cam={s[56],s[57],s[58]};
    float cam_r=max(d*.90f,.40f);
    float cam_r2=cam_r*cam_r, cam_inv_r2=1.f/cam_r2;
    for(int i=0;i<count;){
        V v=p[i].p;
        float width=beam(v.x);
        // Only actual particles leaving the open hull are returned to the sea.
        if(!s[45] && (absf(v.x)>22.25f || absf(v.z)>width+.18f || v.y< -1.65f || v.y>4.8f)){
            s[10]+=p[i].m;
            p[i]=p[--count];
            sleeping[i]=sleeping[count];
            continue;
        }
        int bay=index_at((v.x+22.f)*(7.f/44.f),7);
        s[12+bay]+=p[i].m;
        s[19+bay]+=p[i].m*v.z;
        s[26+bay]+=p[i].m*v.x;
        s[33+bay]+=p[i].m*v.y;
        V diff=sub(v,eye);
        if(diff.x*diff.x+diff.z*diff.z<d*d*2 && diff.y<.95f && diff.y>-.36f){
            float surface=dot(v,(V){s[46],s[47],s[48]})+s[49]+r*1.8f;
            max_y=max(max_y,surface);near++;
        }
        V cdiff=sub(v,cam);
        float cq=dot(cdiff,cdiff);
        if(cq<cam_r2){float cw=1.f-cq*cam_inv_r2;cam_density+=cw*cw;}
        if(!render){i++;continue;}
        float *m=render+12*i;
        m[0]=m[5]=m[10]=d*.47f;
        m[1]=m[2]=m[4]=m[6]=m[8]=m[9]=0;
        m[3]=v.x;m[7]=v.y;m[11]=v.z;
        i++;
    }
    s[0]=count;s[43]=max_y;s[44]=near;s[55]=cam_density>=.34f?1.f:0.f;s[59]=(float)n_sleep;
}

/* Surface Nets metaball isosurface mesher: turns discrete fluid particles
 * into a single continuous 3D water mesh clipped cleanly against solid walls,
 * decks, and closed doors so water never pokes into dry compartments. */
#define SN_GX 128
#define SN_GY 30
#define SN_GZ 40
#define SN_N (SN_GX*SN_GY*SN_GZ)
/* At most one vertex per cell, three quads (18 indices) per vertex.
 * Static BSS, touched only up to the number actually produced. */
#define SN_MAXV ((SN_GX-1)*(SN_GY-1)*(SN_GZ-1))
#define SN_MAXI (18*SN_MAXV)
static float sn_field[SN_N];
static int sn_vid[SN_N];
static unsigned char sn_cx[SN_MAXV],sn_cy[SN_MAXV],sn_cz[SN_MAXV];
static V sn_verts[SN_MAXV],sn_norms[SN_MAXV];
static int sn_idx[SN_MAXI];
static int sn_vcount,sn_icount;
static unsigned char sn_outside[SN_GZ][SN_GX];
static int sn_outline_ready;
static int sn_cut[9],sn_parts;
static void partition_slices(const float *s){
    int n=(s[61]>=2 && s[61]<=8)?(int)s[61]:1;
    sn_parts=n;
    if(n<=1)return;
    const Drop *p=(const Drop*)(s+HEADER);
    const float invz=1.f/(10.70f/(SN_GZ-1));
    int dz=(int)(max(s[1]*.78f,.24f)*invz)+1;
    int activity[SN_GZ];
    for(int z=0;z<SN_GZ;z++)activity[z]=0;
    for(int i=0;i<(int)s[0];i++){
        int gz=(int)((p[i].p.z+5.35f)*invz);
        int radius=sleeping[i]?1:dz;
        int lo=gz-radius,hi=gz+radius;
        if(lo<1)lo=1;
        if(hi>SN_GZ-2)hi=SN_GZ-2;
        if(lo<=hi){
            int cost=sleeping[i]?1:3;
            activity[lo]+=cost;
            activity[hi+1]-=cost;
        }
    }
    /* Preserve increasing particle order within each voxel. Only the
     * boundaries of the disjoint half-open Z ranges are changed. */
    int active=0,work=0;
    for(int z=1;z<SN_GZ-1;z++){
        active+=activity[z];
        work+=active+300;
        activity[z]=work;
    }
    int z=1;
    sn_cut[0]=1;
    for(int i=1;i<n;i++){
        while(z<SN_GZ-2-(n-i) && activity[z]*n<work*i)z++;
        sn_cut[i]=++z;
    }
    sn_cut[n]=SN_GZ-1;
}
static unsigned char sn_deck[SN_GX*SN_GZ];
static unsigned char sn_bh[SN_GY*SN_GZ],sn_side[SN_GX];
static inline unsigned sn_zone(float x){
    return (x>=-10.f) | ((x>=-6.f)<<1) | ((x>=-2.f)<<2) |
           ((x>=2.f)<<3) | ((x>=6.f)<<4) | ((x>=10.f)<<5);
}
static unsigned char sn_lw[SN_GX*SN_GY];

static inline int sn_at(int x,int y,int z){return x+SN_GX*(y+SN_GY*z);}
/* Static hull only. Invalidate together with the coarse index, including
 * changes in radius and failed builds. A field sample belongs
 * to exactly one Z slice. Dynamic doors and cargo are tested on every call. */
typedef struct {
    unsigned char deck[SN_GX*SN_GZ],bh[6*SN_GY*SN_GZ],lw[SN_GX*SN_GY],field[SN_N];
} WallCache;
static WallCache sn_walls;
static int sn_walls_used;
static void sn_forget_walls(void){
    if(!sn_walls_used)return;
    sn_walls_used=0;
    unsigned char *p=(unsigned char*)&sn_walls;
    for(unsigned int i=0;i<sizeof(sn_walls);i++)p[i]=0;
}
static inline int in_hull(int key,V pt,const Solid *boxes,float margin,const int *starts,const int *links){
    for(int k=starts[key];k<starts[key+1];k++){
        const Solid *b=boxes+(links[k]&BOX_ID);
        V u=sub(pt,b->p);
        if(absf(dot(u,b->x))<b->h.x+margin && absf(dot(u,b->y))<b->h.y+margin && absf(dot(u,b->z))<b->h.z+margin)
            return 1;
    }
    return 0;
}
static inline int in_solids(V pt,const Solid *boxes,float margin,unsigned char *memo){
    if(memo && *memo==2)return 1;
    int key=index_at(pt.x+24,48)+48*(index_at(pt.y+5,12)+12*index_at(pt.z+7,14));
    if(!memo || !*memo){
        int inside=in_hull(key,pt,boxes,margin,coarse,link_to);
        if(memo)*memo=(unsigned char)(1+inside);
        if(inside)return 1;
    }
    for(int k=dyn_coarse[key];k>=0;k=dyn_next[k]){
        const Solid *b=boxes+dyn_to[k];
        V u=sub(pt,b->p);
        if(absf(dot(u,b->x))<b->h.x+margin && absf(dot(u,b->y))<b->h.y+margin && absf(dot(u,b->z))<b->h.z+margin)
            return 1;
    }
    return 0;
}
/* Only scan_hull_portals uses this storage. The active solver owns
 * coarse/link_to, dyn_coarse and the surface memoization independently. */
static int scan_starts[48*12*14+1],scan_links[200000];
static int point_in_solid(V pt,const Solid *boxes,float margin){
    int key=index_at(pt.x+24,48)+48*(index_at(pt.y+5,12)+12*index_at(pt.z+7,14));
    return in_hull(key,pt,boxes,margin,scan_starts,scan_links);
}
static void build_surface_prepare(const float *s,int nb){
    int count=(int)s[0];
    sn_vcount=0;sn_icount=0;
    if(count<=0)return;
    const float ox=-22.5f,oy=-1.65f,oz=-5.35f;
    const float hx=45.0f/(SN_GX-1),hy=3.80f/(SN_GY-1),hz=10.70f/(SN_GZ-1);
    static const float bh_x[6]={-10.f,-6.f,-2.f,2.f,6.f,10.f};
    const float deck_y=0.31f, lw_z=0.71f;
    partition_slices(s);
    if(!sn_outline_ready){
        for(int z=0;z<SN_GZ;z++)for(int x=0;x<SN_GX;x++){
            float px=ox+x*hx,pz=oz+z*hz;
            sn_outside[z][x]=(absf(px)>22.02f || absf(pz)>beam(px)+.05f);
        }
        for(int x=0;x<SN_GX;x++)sn_side[x]=(unsigned char)sn_zone(ox+x*hx);
        sn_outline_ready=1;
    }
    for(int i=0;i<SN_N;i++){sn_field[i]=0.f;sn_vid[i]=-1;}
    const Solid *boxes=(nb>0)?(const Solid*)((const Drop*)(s+HEADER)+(int)s[7]):0;
    if(boxes){
        sn_walls_used=1;
        for(int z=0;z<SN_GZ;z++)for(int x=0;x<SN_GX;x++)
            sn_deck[x+SN_GX*z]=(unsigned char)in_solids((V){ox+x*hx,deck_y,oz+z*hz},boxes,.03f,&sn_walls.deck[x+SN_GX*z]);
        for(int z=0;z<SN_GZ;z++)for(int y=0;y<SN_GY;y++){
            unsigned mask=0;
            for(int b=0;b<6;b++){
                if(in_solids((V){bh_x[b],oy+y*hy,oz+z*hz},boxes,.03f,&sn_walls.bh[b*(SN_GY*SN_GZ)+y+SN_GY*z]))mask|=1u<<b;
            }
            sn_bh[y+SN_GY*z]=(unsigned char)mask;
        }
        for(int y=0;y<SN_GY;y++)for(int x=0;x<SN_GX;x++)
            sn_lw[x+SN_GX*y]=(unsigned char)in_solids((V){ox+x*hx,oy+y*hy,lw_z},boxes,.03f,&sn_walls.lw[x+SN_GX*y]);
    }
}
static void build_surface_slice(const float *s,int nb,int slice_id,int num_slices){
    int count=(int)s[0];
    if(count<=0 || num_slices<1)return;
    float inv_ns=1.f/(float)num_slices;
    int z_lo=1+(int)((float)(slice_id*(SN_GZ-2))*inv_ns);
    int z_hi=1+(int)((float)((slice_id+1)*(SN_GZ-2))*inv_ns);
    if(slice_id+1>=num_slices)z_hi=SN_GZ-1;
    if(num_slices==sn_parts && sn_parts>1){
        z_lo=sn_cut[slice_id];z_hi=sn_cut[slice_id+1];
    }
    if(z_lo>=z_hi)return;
    float d=s[1];
    const float ox=-22.5f,oy=-1.65f,oz=-5.35f;
    const float hx=45.0f/(SN_GX-1),hy=3.80f/(SN_GY-1),hz=10.70f/(SN_GZ-1);
    const float invx=1.f/hx,invy=1.f/hy,invz=1.f/hz;
    const float deck_y=0.31f, lw_z=0.71f;
    const Solid *boxes=(nb>0)?(const Solid*)((const Drop*)(s+HEADER)+(int)s[7]):0;
    const Drop *p=(const Drop*)(s+HEADER);
    float rad=max(d*0.78f,0.24f);
    float rad2=rad*rad;
    float invr2=1.f/rad2;
    int rx=(int)(rad*invx)+1,ry=(int)(rad*invy)+1,rz=(int)(rad*invz)+1;
    /* A strict gap allows skipping the far negative neighbour even
     * after rounding the lattice coordinate on ARM or desktop. */
    int mx=rad+.001f<rx*hx?rx-1:rx;
    int my=rad+.001f<ry*hy?ry-1:ry;
    int mz=rad+.001f<rz*hz?rz-1:rz;
    for(int i=0;i<count;i++){
        V a=p[i].p;
        int gz=(int)((a.z-oz)*invz);
        if(sleeping[i]){
            /* Smooth 3x3x2 fill inside the deep interior so Surface Nets never forms jagged single-voxel spikes! */
            int gx=(int)((a.x-ox)*invx),gy=(int)((a.y-oy)*invy);
            int sz0=gz-1<z_lo?z_lo:gz-1, sz1=gz+1>z_hi-1?z_hi-1:gz+1;
            int sx0=gx-1<1?1:gx-1, sx1=gx+1>SN_GX-2?SN_GX-2:gx+1;
            int sy0=gy-1<1?1:gy-1, sy1=gy+1>SN_GY-2?SN_GY-2:gy+1;
            for(int zz=sz0;zz<=sz1;zz++)
            for(int yy=sy0;yy<=sy1;yy++){
                int row=sn_at(0,yy,zz);
                for(int xx=sx0;xx<=sx1;xx++)
                    if(sn_field[row+xx]<0.85f)sn_field[row+xx]=0.85f;
            }
            continue;
        }
        int z0=gz-mz<z_lo?z_lo:gz-mz;
        int z1=gz+rz>z_hi-1?z_hi-1:gz+rz;
        if(z0>z1)continue;
        int gx=(int)((a.x-ox)*invx),gy=(int)((a.y-oy)*invy);
        int x0=gx-mx<1?1:gx-mx, x1=gx+rx>SN_GX-2?SN_GX-2:gx+rx;
        int y0=gy-my<1?1:gy-my, y1=gy+ry>SN_GY-2?SN_GY-2:gy+ry;
        if(x0>x1 || y0>y1)continue;
        /* A non-negative YZ term cannot rescue an X endpoint
         * already outside the support of this particle. */
        float test=(ox+x0*hx)-a.x;
        if(test*test>=rad2)x0++;
        test=(ox+x1*hx)-a.x;
        if(test*test>=rad2)x1--;
        if(x0>x1)continue;
        unsigned side=sn_zone(a.x);
        int p_above_deck=a.y>=deck_y;
        int p_front_lw=a.z>=lw_z;
        for(int z=z0;z<=z1;z++){
            float pz=oz+z*hz;
            float dz=pz-a.z, dz2=dz*dz;
            if(dz2>=rad2)continue;
            int cross_lw=boxes && ((pz>=lw_z)!=p_front_lw);
            for(int y=y0;y<=y1;y++){
                float py=oy+y*hy;
                if(py<-1.62f || py>1.98f)continue;
                float dy=py-a.y, dyz2=dy*dy+dz2;
                if(dyz2>=rad2)continue;
                int cross_deck=boxes && ((py>=deck_y)!=p_above_deck);
                int row=sn_at(0,y,z);
                for(int x=x0;x<=x1;x++){
                    float px=ox+x*hx;
                    float dx=px-a.x;
                    float q=dx*dx+dyz2;
                    if(q>=rad2 || sn_outside[z][x])continue;
                    if(cross_deck && sn_deck[x+SN_GX*z])continue;
                    if(cross_lw && sn_lw[x+SN_GX*y])continue;
                    if(boxes && ((sn_side[x]^side)&sn_bh[y+SN_GY*z]))continue;
                    float w=1.f-q*invr2;
                    sn_field[row+x]+=w*w;
                }
            }
        }
    }
    if(boxes){
        for(int z=z_lo;z<z_hi;z++){
            float pz=oz+z*hz;
            for(int y=1;y<SN_GY-1;y++){
                float py=oy+y*hy;
                int row=sn_at(0,y,z);
                for(int x=1;x<SN_GX-1;x++){
                    if(sn_field[row+x]>0.f && in_solids((V){ox+x*hx,py,pz},boxes,.015f,&sn_walls.field[row+x]))
                        sn_field[row+x]=0.f;
                }
            }
        }
    }
}
static void build_surface_finish(const float *s){
    if((int)s[0]<=0)return;
    const float ox=-22.5f,oy=-1.65f,oz=-5.35f;
    const float hx=45.0f/(SN_GX-1),hy=3.80f/(SN_GY-1),hz=10.70f/(SN_GZ-1);
    sn_vcount=0;sn_icount=0;
    const float iso=0.34f;
    static const int e0[12]={0,1,2,3,4,5,6,7,0,1,2,3};
    static const int e1[12]={1,3,3,2,5,7,7,6,4,5,6,7};
    static const int cxo[8]={0,1,0,1,0,1,0,1};
    static const int cyo[8]={0,0,1,1,0,0,1,1};
    static const int czo[8]={0,0,0,0,1,1,1,1};
    /* Classify the field once. The index stream starts only after the
     * vertex pass, so its prefix can hold one byte per sample. */
    unsigned char *sn_sign=(unsigned char*)sn_idx;
    for(int i=0;i<SN_N;i++)sn_sign[i]=sn_field[i]>=iso;
    for(int z=0;z<SN_GZ-1;z++)for(int y=0;y<SN_GY-1;y++)for(int x=0;x<SN_GX-1;x++){
        int r=sn_at(x,y,z),k=SN_GX*SN_GY;
        unsigned mask=sn_sign[r] | (sn_sign[r+1]<<1) | (sn_sign[r+SN_GX]<<2) | (sn_sign[r+SN_GX+1]<<3)
            | (sn_sign[r+k]<<4) | (sn_sign[r+k+1]<<5) | (sn_sign[r+k+SN_GX]<<6) | (sn_sign[r+k+SN_GX+1]<<7);
        if(mask==0 || mask==255)continue;
        float c[8];
        for(int j=0;j<8;j++)c[j]=sn_field[sn_at(x+cxo[j],y+cyo[j],z+czo[j])];
        if(sn_vcount>=SN_MAXV)goto done_verts;
        V sum={0};
        int hits=0;
        for(int e=0;e<12;e++){
            int a=e0[e],b=e1[e];
            if(((mask>>a)&1)==((mask>>b)&1))continue;
            float t=(iso-c[a])/(c[b]-c[a]);
            sum.x+=cxo[a]+t*(cxo[b]-cxo[a]);
            sum.y+=cyo[a]+t*(cyo[b]-cyo[a]);
            sum.z+=czo[a]+t*(czo[b]-czo[a]);
            hits++;
        }
        float invh=1.f/hits;
        V pos={ox+(x+sum.x*invh)*hx,oy+(y+sum.y*invh)*hy,oz+(z+sum.z*invh)*hz};
        int gx=x+(sum.x*invh>0.5f?1:0);
        int gy=y+(sum.y*invh>0.5f?1:0);
        int gz=z+(sum.z*invh>0.5f?1:0);
        if(gx<1)gx=1;if(gx>SN_GX-2)gx=SN_GX-2;
        if(gy<1)gy=1;if(gy>SN_GY-2)gy=SN_GY-2;
        if(gz<1)gz=1;if(gz>SN_GZ-2)gz=SN_GZ-2;
        V n={
            sn_field[sn_at(gx-1,gy,gz)]-sn_field[sn_at(gx+1,gy,gz)],
            sn_field[sn_at(gx,gy-1,gz)]-sn_field[sn_at(gx,gy+1,gz)],
            sn_field[sn_at(gx,gy,gz-1)]-sn_field[sn_at(gx,gy,gz+1)]
        };
        float nl=root(dot(n,n));
        if(nl>1e-5f)n=mul(n,1.f/nl); else n=(V){0,1,0};
        int vid=sn_vcount++;
        sn_verts[vid]=pos;
        sn_norms[vid]=n;
        sn_cx[vid]=x;sn_cy[vid]=y;sn_cz[vid]=z;
        sn_vid[sn_at(x,y,z)]=vid;
    }
done_verts:
    for(int i=0;i<sn_vcount;i++){
        int x=sn_cx[i],y=sn_cy[i],z=sn_cz[i];
        if(x==0 || y==0 || z==0)continue;
        float v0=sn_field[sn_at(x,y,z)];
        if(x<SN_GX-1){
            float v1=sn_field[sn_at(x+1,y,z)];
            if((v0>=iso)!=(v1>=iso) && sn_icount+6<=SN_MAXI){
                int a=sn_vid[sn_at(x,y-1,z-1)],b=sn_vid[sn_at(x,y,z-1)],c=sn_vid[sn_at(x,y,z)],e=sn_vid[sn_at(x,y-1,z)];
                if(a>=0&&b>=0&&c>=0&&e>=0){
                    if(v0<iso){sn_idx[sn_icount++]=a;sn_idx[sn_icount++]=b;sn_idx[sn_icount++]=c;sn_idx[sn_icount++]=a;sn_idx[sn_icount++]=c;sn_idx[sn_icount++]=e;}
                    else      {sn_idx[sn_icount++]=a;sn_idx[sn_icount++]=c;sn_idx[sn_icount++]=b;sn_idx[sn_icount++]=a;sn_idx[sn_icount++]=e;sn_idx[sn_icount++]=c;}
                }
            }
        }
        if(y<SN_GY-1){
            float v1=sn_field[sn_at(x,y+1,z)];
            if((v0>=iso)!=(v1>=iso) && sn_icount+6<=SN_MAXI){
                int a=sn_vid[sn_at(x-1,y,z-1)],b=sn_vid[sn_at(x-1,y,z)],c=sn_vid[sn_at(x,y,z)],e=sn_vid[sn_at(x,y,z-1)];
                if(a>=0&&b>=0&&c>=0&&e>=0){
                    if(v0<iso){sn_idx[sn_icount++]=a;sn_idx[sn_icount++]=b;sn_idx[sn_icount++]=c;sn_idx[sn_icount++]=a;sn_idx[sn_icount++]=c;sn_idx[sn_icount++]=e;}
                    else      {sn_idx[sn_icount++]=a;sn_idx[sn_icount++]=c;sn_idx[sn_icount++]=b;sn_idx[sn_icount++]=a;sn_idx[sn_icount++]=e;sn_idx[sn_icount++]=c;}
                }
            }
        }
        if(z<SN_GZ-1){
            float v1=sn_field[sn_at(x,y,z+1)];
            if((v0>=iso)!=(v1>=iso) && sn_icount+6<=SN_MAXI){
                int a=sn_vid[sn_at(x-1,y-1,z)],b=sn_vid[sn_at(x,y-1,z)],c=sn_vid[sn_at(x,y,z)],e=sn_vid[sn_at(x-1,y,z)];
                if(a>=0&&b>=0&&c>=0&&e>=0){
                    if(v0<iso){sn_idx[sn_icount++]=a;sn_idx[sn_icount++]=b;sn_idx[sn_icount++]=c;sn_idx[sn_icount++]=a;sn_idx[sn_icount++]=c;sn_idx[sn_icount++]=e;}
                    else      {sn_idx[sn_icount++]=a;sn_idx[sn_icount++]=c;sn_idx[sn_icount++]=b;sn_idx[sn_icount++]=a;sn_idx[sn_icount++]=e;sn_idx[sn_icount++]=c;}
                }
            }
        }
    }
}
static void build_surface(const float *s,int nb){
    build_surface_prepare(s,nb);
    build_surface_slice(s,nb,0,1);
    build_surface_finish(s);
}
/* Automatic hull portal scanner: scans the actual outer skin (sides, rounded keel/bilge,
 * bow/stern/cut cross-sections, and upper deck / ladder shafts) against solid colliders
 * in hold.walls and returns open (local_pos, inward_normal * area) pairs for wave flooding. */
#define MAX_PORTALS 512
static V portal_buf[MAX_PORTALS*2];
static float bilge_y_at(float span,float z){
    float az=absf(z);
    float rz=min(span*0.44f,2.05f);
    float zf=max(0.14f,span-rz);
    if(az<=zf)return -1.78f;
    float u=(az-zf)/max(0.01f,span-zf);
    if(u>=1.f)return -0.82f;
    return -1.78f+0.96f*(1.f-root(max(0.f,1.f-u*u)));
}
static int scan_hull_portals(float *s,int nb,float x_min,float x_max){
    int cap=(int)s[7];
    float d=s[1];
    float r=0.25f*d;
    Drop *dp=(Drop*)(s+HEADER);
    Solid *boxes=(Solid*)(dp+cap);
    int n_static=(int)s[54];
    if(n_static<=0 || n_static>nb) n_static=nb;
    if(!build_wall_grid(boxes,n_static,r,scan_starts,scan_links))return 0;
    int pcount=0;
    float x0=max(x_min+0.5f,-21.0f);
    float x1=min(x_max-0.5f,20.5f);
    /* 1. Port & Starboard hull skin (vertical walls from bilge top -0.82 to upper deck +1.80). */
    const float ys_side[4]={-0.42f,0.20f,0.85f,1.45f};
    for(float x=x0;x<=x1 && pcount<MAX_PORTALS;x+=0.65f){
        float hb=beam(x);
        float slope=(beam(x+0.5f)-beam(x-0.5f));
        for(int yi=0;yi<4 && pcount<MAX_PORTALS;yi++){
            float y=ys_side[yi];
            for(int side=-1;side<=1;side+=2){
                if(pcount>=MAX_PORTALS)break;
                float z=side*hb;
                if(!point_in_solid((V){x,y,z},boxes,0.05f)){
                    V nrm={slope*(float)side,0.f,(float)(-side)};
                    float nl=root(dot(nrm,nrm));
                    if(nl>1e-4f)nrm=mul(nrm,1.f/nl);
                    portal_buf[pcount*2]=(V){x,y,z};
                    portal_buf[pcount*2+1]=mul(nrm,0.52f);
                    pcount++;
                }
            }
        }
        /* 2. Rounded keel & curved bilge bottom skin. */
        const float zf[5]={-0.78f,-0.40f,0.f,0.40f,0.78f};
        for(int zi=0;zi<5 && pcount<MAX_PORTALS;zi++){
            float z=hb*zf[zi];
            float yb=bilge_y_at(hb,z);
            if(!point_in_solid((V){x,yb,z},boxes,0.08f)){
                V nrm={0.f,0.88f,zf[zi]>0.2f?-0.45f:(zf[zi]<-0.2f?0.45f:0.f)};
                float nl=root(dot(nrm,nrm));
                nrm=mul(nrm,1.f/nl);
                portal_buf[pcount*2]=(V){x,yb,z};
                portal_buf[pcount*2+1]=mul(nrm,0.62f);
                pcount++;
            }
        }
        /* 3. Upper weather deck + intentional ladder hatches (x=-9, x=1). */
        int nz_d=(int)(hb*1.6f);
        if(nz_d<1)nz_d=1;
        for(int zi=-nz_d;zi<=nz_d && pcount<MAX_PORTALS;zi++){
            float z=(hb*0.80f)*((float)zi/(float)nz_d);
            if(!point_in_solid((V){x,1.90f,z},boxes,0.08f)){
                portal_buf[pcount*2]=(V){x,1.88f,z};
                portal_buf[pcount*2+1]=(V){0.f,-0.82f,0.f};
                pcount++;
            }
        }
    }
    /* 4. Exposed bow, stern, or cut-off cross-section ends. */
    float ends_x[2]={x_min<=-21.2f?-22.0f:(x_min+0.15f), x_max>=21.2f?21.55f:(x_max-0.15f)};
    float ends_n[2]={1.f,-1.f};
    const float ys_end[3]={-0.45f,0.35f,1.15f};
    for(int ei=0;ei<2 && pcount<MAX_PORTALS;ei++){
        float ex=ends_x[ei];
        float hb=beam(ex);
        float zspan=hb*0.65f;
        int steps_z=(ex>20.8f)?0:2;
        for(int yi=0;yi<3 && pcount<MAX_PORTALS;yi++){
            float y=ys_end[yi];
            for(int zi=-steps_z;zi<=steps_z && pcount<MAX_PORTALS;zi++){
                float z=steps_z>0?zspan*((float)zi/(float)steps_z):0.f;
                if(!point_in_solid((V){ex,y,z},boxes,0.12f)){
                    portal_buf[pcount*2]=(V){ex,y,z};
                    portal_buf[pcount*2+1]=(V){ends_n[ei]*0.85f,0.f,0.f};
                    pcount++;
                }
            }
        }
    }
    return pcount;
}
