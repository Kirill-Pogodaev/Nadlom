/* Hull-local connectivity only. Same 2-unit cells, insertion order, strict
 * box overlap and LIFO visit order as ship.reference_components(). Glass
 * can be reached but cannot transmit structural support. Scratch memory
 * belongs to this call. No access to the water worker or scene objects. */
typedef struct { V lo,hi; float leaf; } PanelBox;
SEVER_STATIC_ASSERT(sizeof(PanelBox)==7*sizeof(float),"panel index format");
typedef struct { int low[3], high[3], seen; } PanelSpan;
enum { PANEL_NX=32, PANEL_NY=16, PANEL_NZ=16, PANEL_CELLS=PANEL_NX*PANEL_NY*PANEL_NZ };
#define FOR_PANEL_CELLS(span) \
    for(int x=(span)->low[0];x<=(span)->high[0];++x) \
    for(int y=(span)->low[1];y<=(span)->high[1];++y) \
    for(int z=(span)->low[2];z<=(span)->high[2];++z)
static inline int panel_axis(float coord,int width){
    if(!(coord>=-width && coord<width))return -1;
    float t=.5f*coord;
    int a=(int)t;
    return a-(t<a)+width/2;
}
static inline int overlaps_panel(const PanelBox *a,const PanelBox *b){
    return a->lo.x<b->hi.x && b->lo.x<a->hi.x &&
           a->lo.y<b->hi.y && b->lo.y<a->hi.y &&
           a->lo.z<b->hi.z && b->lo.z<a->hi.z;
}
/* Zero result length requests the unbounded script traversal, e.g. for
 * custom maps outside this ship's local coordinate range. */
static int visit_panels(const PanelBox *box,int n,PanelSpan *sp,int *result){
    int *stack=result+n+1,*offset=stack+n;
    for(int i=0;i<=PANEL_CELLS;i++)offset[i]=0;
    int count=0;
    for(int i=0;i<n;++i){
        PanelSpan *p=sp+i;
        p->seen=box[i].leaf<0;
        if(p->seen)continue;
        V a=box[i].lo,b=box[i].hi;
        p->low[0]=panel_axis(a.x,PANEL_NX);p->high[0]=panel_axis(b.x,PANEL_NX);
        p->low[1]=panel_axis(a.y,PANEL_NY);p->high[1]=panel_axis(b.y,PANEL_NY);
        p->low[2]=panel_axis(a.z,PANEL_NZ);p->high[2]=panel_axis(b.z,PANEL_NZ);
        for(int k=0;k<3;++k)if(p->low[k]<0 || p->high[k]<p->low[k])return 0;
        FOR_PANEL_CELLS(p){
            if(++count>4000000)return 0;
            offset[(x*PANEL_NY+y)*PANEL_NZ+z]++;
        }
    }
    if(!count)return 0;
    int *links=grid_allocate((size_t)count*sizeof(int),0);
    if(!links)return 0;
    for(int i=1;i<=PANEL_CELLS;i++)offset[i]+=offset[i-1];
    for(int i=n-1;i>=0;--i){
        PanelSpan *p=sp+i;
        if(p->seen)continue;
        FOR_PANEL_CELLS(p)links[--offset[(x*PANEL_NY+y)*PANEL_NZ+z]]=i;
    }
    int groups=0,w=1;
    for(int start=0;start<n;++start){
        if(sp[start].seen)continue;
        int top=0;
        ++groups;
        stack[top++]=start;
        sp[start].seen=1;
        while(top){
            int i=stack[--top];
            result[w++]=(i==start)?~i:i;
            if(box[i].leaf>0)continue;
            PanelSpan *p=sp+i;
            FOR_PANEL_CELLS(p){
                int cell=(x*PANEL_NY+y)*PANEL_NZ+z;
                for(int k=offset[cell];k<offset[cell+1];++k){
                    int j=links[k];
                    if(!sp[j].seen && overlaps_panel(box+i,box+j)){
                        sp[j].seen=1;
                        stack[top++]=j;
                    }
                }
            }
        }
    }
    grid_release(links,0);
    result[0]=groups;
    return groups==1?1:w;
}
#undef FOR_PANEL_CELLS
static void call_panel_groups(void *u,void *self,const void *const *args,GDExtensionInt argc,void *ret,GDExtensionCallError *err){
    err->error=GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;err->argument=0;err->expected=PACK;
    if(argc!=2 || type(args[0])!=PACK || type(args[1])!=INTT)return;
    int64_t n=0;
    to_int(&n,(void*)args[1]);
    uint64_t raw[6],v[6],length[6],tmp[6];
    int32_arr_ctor(raw,0);
    from_int32_arr(v,raw);
    drop_index_array(raw);
    if(n>0 && n<=1000000 && enough((void*)args[0],(int)n*7-1) && grid_allocate && grid_release){
        const PanelBox *box=(const PanelBox*)read_at(get_array((void*)args[0]),0);
        PanelSpan *sp=grid_allocate(n*sizeof(PanelSpan)+(2*n+2+PANEL_CELLS)*sizeof(int),0);
        if(sp){
            int *order=(int*)(sp+n);
            int64_t size=visit_panels(box,(int)n,sp,order);
            if(size){
                const void *params[]={length};
                GDExtensionCallError e={0};
                from_int(length,&size);
                vcall(v,names+6,params,1,tmp,&e);
                destroy(tmp);destroy(length);
                if(e.error==GDEXTENSION_CALL_OK && enough(v,(int)size-1)){
                    int32_t *out=int32_at(get_int32_arr(v),0);
                    for(int i=0;i<size;++i)out[i]=order[i];
                }
            }
            grid_release(sp,0);
        }
    }
    destroy(ret);copy(ret,v);destroy(v);
    err->error=GDEXTENSION_CALL_OK;
}

/* Given an already connected hull, every old path that crosses the cut
 * enters/leaves through a surviving neighbor of a retired box. If all these
 * neighbors and all new panels are reachable from one surviving solid, each
 * interrupted path has a replacement. A glass panel can be reached but
 * cannot carry support. Failure to prove this says nothing about a split:
 * the exact ordered traversal still decides. The bounds on scratch below
 * only select an algorithm and never truncate the simulation. */
enum { LOCAL_PANELS=320, LOCAL_RETIRED=64 };
static int section_connected(const PanelBox *boxes, const int32_t *p){
    int n=p[0], base=p[1], count=p[2], lost=p[3];
    const int32_t *live=p+4, *removed=live+count;
    int stack[LOCAL_PANELS], top=0, root=-1, needed=0;
    unsigned char required[LOCAL_PANELS],seen[LOCAL_PANELS];
    for(int k=0;k<lost;++k){
        int i=removed[k];
        if(i<0 || i>=base || !(boxes[i].leaf<0))return 0;
    }
    for(int k=0;k<count;++k){
        int i=live[k];
        if(i<0 || i>=n || !(boxes[i].leaf>=0))return 0;
        int touched=i>=base;
        for(int j=0;!touched && j<lost;++j)
            touched=overlaps_panel(boxes+i,boxes+removed[j]);
        required[k]=(unsigned char)touched;
        needed+=touched;
        seen[k]=0;
        if(touched && boxes[i].leaf==0 && (root<0 || i<base))root=k;
    }
    if(!needed)return 0;
    /* Only affected leaves? Start at a solid touching one of them. */
    if(root<0){
        int first=0;
        while(!required[first])++first;
        for(int k=0;k<count;++k)
            if(boxes[live[k]].leaf==0 && overlaps_panel(boxes+live[k],boxes+live[first])){
                root=k;
                break;
            }
        if(root<0)return 0;
    }
    int anchored=live[root]<base;
    stack[top++]=root;
    seen[root]=1;
    needed-=required[root];
    while(top){
        int a=live[stack[--top]];
        for(int k=0;k<count;++k){
            if(seen[k])continue;
            int b=live[k];
            if(!overlaps_panel(boxes+a,boxes+b))continue;
            seen[k]=1;
            needed-=required[k];
            if(boxes[b].leaf==0){
                stack[top++]=k;
                if(b<base)anchored=1;
            }
            if(!needed && anchored)return 1;
        }
    }
    return !needed && anchored;
}
static void call_panel_section(void *u,void *self,const void *const *args,GDExtensionInt argc,void *ret,GDExtensionCallError *err){
    err->error=GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;err->argument=0;err->expected=PACK;
    if(argc!=2 || type(args[0])!=PACK || type(args[1])!=INT32A)return;
    int64_t verified=0;
    if(read_int32 && enough((void*)args[1],3)){
        const int32_t *packet=read_int32(get_int32_arr((void*)args[1]),0);
        int n=packet[0],base=packet[1],count=packet[2],lost=packet[3];
        if(n>0 && n<=1000000 && base>0 && base<=n &&
           count>0 && count<=LOCAL_PANELS && lost>=0 && lost<=LOCAL_RETIRED &&
           enough((void*)args[1],3+count+lost) && enough((void*)args[0],n*7-1)){
            const PanelBox *boxes=(const PanelBox*)read_at(get_array((void*)args[0]),0);
            verified=section_connected(boxes,packet);
        }
    }
    destroy(ret);
    from_int(ret,&verified);
    err->error=GDEXTENSION_CALL_OK;
}
