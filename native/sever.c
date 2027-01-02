/* Godot 4.8 GDExtension. No libc dependency on Android. The scratch grids
 * are used only by the water worker (with disjoint Z slices for surface_slice).
 * All persistent state belongs to GDScript. */
#include "../gdextension_interface.h"
#define API(n) GDExtensionInterface##n
static API(GetProcAddress) api;
static GDExtensionClassLibraryPtr library;
static uint64_t names[31], empty;
static GDExtensionVariantGetInternalPtrFunc get_array, get_vec3_arr, get_int32_arr, get_arr;
static API(PackedFloat32ArrayOperatorIndex) data_at;
static API(PackedFloat32ArrayOperatorIndexConst) read_at;
static GDExtensionPtrDestructor drop_vector_array,drop_index_array,drop_array;
static API(PackedVector3ArrayOperatorIndex) vec3_at;
static API(PackedInt32ArrayOperatorIndex) int32_at;
static API(PackedInt32ArrayOperatorIndexConst) read_int32;
static API(ArrayOperatorIndex) arr_at;
static API(VariantGetIndexed) indexed;
static API(VariantGetType) type;
static API(VariantNewCopy) copy;
static API(VariantDestroy) destroy;
static API(VariantCall) vcall;
static GDExtensionPtrConstructor vec3_arr_ctor, int32_arr_ctor, arr_ctor;
static GDExtensionVariantFromTypeConstructorFunc from_vec3_arr, from_int32_arr, from_arr, from_int;
static GDExtensionTypeFromVariantConstructorFunc to_int, to_float;
#define PACK GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY
#define VEC3A GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY
#define INT32A GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY
#define ARRT GDEXTENSION_VARIANT_TYPE_ARRAY
#define INTT GDEXTENSION_VARIANT_TYPE_INT
#define FLOATT GDEXTENSION_VARIANT_TYPE_FLOAT
#define MAXP 96000
#define HEADER 64
#define STRIDE 27
#include "worker_pool.h"
#define SEVER_GRID_STORAGE 1
static API(MemAlloc2) grid_allocate;
static API(MemFree2) grid_release;
#include "water.h"

static int enough(void *v, int last) {
    uint64_t tmp[6];
    GDExtensionBool valid=0,oob=0;
    indexed(v,last,tmp,&valid,&oob);
    destroy(tmp);
    return valid && !oob;
}
#include "debris.h"
#include "panel_groups.h"

/* Convert an immutable pause snapshot into horizontal cell lists once.
 * No global grids, scene access, or writes to the solver packet. Each
 * entry is a one-based particle index. See paused_water.gd for queries. */
static void call_pause_cells(void *u,void *self,const void *const *args,GDExtensionInt argc,void *ret,GDExtensionCallError *err){
    enum { NX=68, NZ=20, CELLS=NX*NZ };
    err->error=GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;err->argument=0;err->expected=PACK;
    if(argc!=2 || type(args[0])!=PACK || type(args[1])!=INT32A || !enough((void*)args[0],HEADER-1))return;
    const float *s=read_at(get_array((void*)args[0]),0);
    if(!(s[0]>=0.f && s[0]<=MAXP))return;
    int count=(int)s[0];
    if(!enough((void*)args[0],HEADER+7*count-1) || !enough((void*)args[1],CELLS+count-1))return;
    destroy(ret);
    copy(ret,args[1]);
    int32_t *head=int32_at(get_int32_arr(ret),0),*link=head+CELLS;
    for(int k=0;k<CELLS;k++)head[k]=0;
    for(int i=0;i<count;i++){
        const float *p=s+HEADER+7*i;
        float x=p[0]/.72f+NX/2, z=p[2]/.72f+NZ/2;
        link[i]=0;
        if(!(x>=0.f && x<NX && z>=0.f && z<NZ))continue;
        int cell=(int)x+(int)z*NX;
        link[i]=head[cell];
        head[cell]=i+1;
    }
    err->error=GDEXTENSION_CALL_OK;
}

static void call(void *u,void *self,const void *const *args,GDExtensionInt n,void *ret,GDExtensionCallError *err) {
    err->error=GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;
    err->argument=0;
    err->expected=PACK;
    if(n!=1 || type(args[0])!=PACK || !enough((void*)args[0],HEADER-1)) return;
    destroy(ret);
    copy(ret,args[0]);
    float *p=data_at(get_array(ret),0);
    if(!(p[7]>=1 && p[7]<=MAXP && p[8]>=0 && p[8]<=50000 && p[0]>=0 && p[0]<=p[7]
        && p[1]>=.14f && p[1]<=.95f && p[2]>0 && p[2]<=.11f && p[3]>=1 && p[3]<=6))return;
    if(!enough(ret,HEADER+(int)p[7]*(p[60]==1.f?7:19)+(int)p[8]*STRIDE-1))return;
    water_pair_us=water_passes=water_pair_width=0;
    simulate(p);
    /* Spare packed header slots. No additional call across the API. */
    p[62]=water_passes?(float)water_pair_width/(float)water_passes:0.f;
    p[63]=water_read_ticks && water_time?(float)water_pair_us:-1.f;
    err->error=GDEXTENSION_CALL_OK;
}
/* Keep the mesh a single transparent draw. Pack tight per-region bounds
 * as pairs of Vector3, starting with the entire mesh. Every Surface Nets
 * quad emits six consecutive indices. Include ALL its points in one bin,
 * even at boundaries, so no triangle falls through a gap between bins.
 * Like sn_verts this scratch space belongs only to the meshing worker. */
#define VIEW_NX ((SN_GX+7)/8)
#define VIEW_NY ((SN_GY+7)/8)
#define VIEW_NZ ((SN_GZ+3)/4)
#define VIEW_BINS (VIEW_NX*VIEW_NY*VIEW_NZ)
typedef struct { V lo,hi; } ViewBox;
static void include_point(ViewBox *box,V p) {
    if(p.x<box->lo.x)box->lo.x=p.x; if(p.x>box->hi.x)box->hi.x=p.x;
    if(p.y<box->lo.y)box->lo.y=p.y; if(p.y>box->hi.y)box->hi.y=p.y;
    if(p.z<box->lo.z)box->lo.z=p.z; if(p.z>box->hi.z)box->hi.z=p.z;
}
static void pack_view_boxes(void *slot) {
    static ViewBox boxes[VIEW_BINS+1];
    static int map[VIEW_BINS];
    int count=0;
    for(int i=0;i<VIEW_BINS;i++)map[i]=0;
    for(int i=0;i<sn_icount;i+=6) {
        int id=sn_idx[i];
        int key=sn_cx[id]/8+VIEW_NX*(sn_cy[id]/8+VIEW_NY*(sn_cz[id]/4));
        int bin=map[key];
        if(!bin) {
            bin=map[key]=++count;
            boxes[bin].lo=boxes[bin].hi=sn_verts[id];
        }
        for(int k=0;k<6;k++)include_point(boxes+bin,sn_verts[sn_idx[i+k]]);
    }
    if(count) {
        boxes[0]=boxes[1];
        for(int i=2;i<=count;i++) {
            include_point(boxes,boxes[i].lo);
            include_point(boxes,boxes[i].hi);
        }
    } else boxes[0]=(ViewBox){0};
    uint64_t raw[8],result[6],length[6],tmp[6]={0};
    vec3_arr_ctor(raw,0);
    from_vec3_arr(result,raw);
    drop_vector_array(raw);
    int64_t n=2*(count+1);
    from_int(length,&n);
    const void *args[1]={length};
    GDExtensionCallError err={0};
    vcall(result,names+6,args,1,tmp,&err);
    destroy(tmp);destroy(length);
    float *out=(float*)vec3_at(get_vec3_arr(result),0);
    for(int i=0;i<=count;i++) {
        out[i*6]=boxes[i].lo.x; out[i*6+1]=boxes[i].lo.y; out[i*6+2]=boxes[i].lo.z;
        out[i*6+3]=boxes[i].hi.x; out[i*6+4]=boxes[i].hi.y; out[i*6+5]=boxes[i].hi.z;
    }
    copy(slot,result);
    destroy(result);
}
/* The extra bounds belong to this exact immutable snapshot. The legacy
 * APIs keep returning three arrays. Do not query shared grids on the main
 * thread while the worker is already processing the next step. */
static void pack_surface_result(void *ret,int bounds) {
    uint8_t raw_v[64], raw_n[64], raw_i[64], raw_a[64];
    vec3_arr_ctor(raw_v, 0);
    vec3_arr_ctor(raw_n, 0);
    int32_arr_ctor(raw_i, 0);
    arr_ctor(raw_a, 0);
    uint64_t vv[6], vn[6], vi[6], va[6], varg[6], vtmp[6];
    for(int k=0;k<6;k++) vtmp[k]=0;
    from_vec3_arr(vv, raw_v);
    from_vec3_arr(vn, raw_n);
    from_int32_arr(vi, raw_i);
    from_arr(va, raw_a);
    /* from_* creates a second reference. Release the raw constructors too,
       otherwise raw_a retains every generated surface until process exit. */
    drop_vector_array(raw_v);
    drop_vector_array(raw_n);
    drop_index_array(raw_i);
    drop_array(raw_a);
    GDExtensionCallError cerr;
    cerr.error=GDEXTENSION_CALL_OK; cerr.argument=0; cerr.expected=0;
    int64_t nv=sn_vcount, ni=sn_icount, na=3+bounds;
    const void *parg[1]={varg};
    from_int(varg, &nv);
    vcall(vv, names+6, parg, 1, vtmp, &cerr); destroy(vtmp); destroy(varg);
    from_int(varg, &nv);
    vcall(vn, names+6, parg, 1, vtmp, &cerr); destroy(vtmp); destroy(varg);
    from_int(varg, &ni);
    vcall(vi, names+6, parg, 1, vtmp, &cerr); destroy(vtmp); destroy(varg);
    from_int(varg, &na);
    vcall(va, names+6, parg, 1, vtmp, &cerr); destroy(vtmp); destroy(varg);
    if(sn_vcount>0) {
        float *vp=(float*)vec3_at(get_vec3_arr(vv),0);
        float *np=(float*)vec3_at(get_vec3_arr(vn),0);
        for(int i=0;i<sn_vcount;i++) {
            vp[i*3]=sn_verts[i].x; vp[i*3+1]=sn_verts[i].y; vp[i*3+2]=sn_verts[i].z;
            np[i*3]=sn_norms[i].x; np[i*3+1]=sn_norms[i].y; np[i*3+2]=sn_norms[i].z;
        }
    }
    if(sn_icount>0) {
        int32_t *ip=(int32_t*)int32_at(get_int32_arr(vi),0);
        for(int i=0;i<sn_icount;i++) ip[i]=sn_idx[i];
    }
    void *ap=get_arr(va);
    copy(arr_at(ap,0), vv);
    copy(arr_at(ap,1), vn);
    copy(arr_at(ap,2), vi);
    if(bounds)pack_view_boxes(arr_at(ap,3));
    destroy(vv); destroy(vn); destroy(vi);
    destroy(ret);
    copy(ret, va);
    destroy(va);
}
static void call_surface_prep(void *u,void *self,const void *const *args,GDExtensionInt n,void *ret,GDExtensionCallError *err) {
    err->error=GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;
    err->argument=0;
    err->expected=PACK;
    if(n!=1 || type(args[0])!=PACK || !enough((void*)args[0],HEADER-1)) return;
    const float *p=read_at(get_array((void*)args[0]),0);
    if(!(p[7]>=1 && p[7]<=MAXP && p[0]>=0 && p[0]<=p[7] && p[1]>=.14f && p[1]<=.95f))return;
    if(!enough((void*)args[0],HEADER+(int)p[0]*7-1))return;
    int cap=(int)p[7], nb=(int)p[8];
    if(nb>=0 && nb<=50000 && enough((void*)args[0],HEADER+cap*7+nb*STRIDE-1))
        build_surface_prepare(p, nb);
    else
        build_surface_prepare(p, 0);
    err->error=GDEXTENSION_CALL_OK;
}
static void call_surface_slice(void *u,void *self,const void *const *args,GDExtensionInt n,void *ret,GDExtensionCallError *err) {
    err->error=GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;
    err->argument=0;
    err->expected=PACK;
    if(n!=3 || type(args[0])!=PACK || type(args[1])!=INTT || type(args[2])!=INTT || !enough((void*)args[0],HEADER-1)) return;
    const float *p=read_at(get_array((void*)args[0]),0);
    if(!(p[7]>=1 && p[7]<=MAXP && p[0]>=0 && p[0]<=p[7] && p[1]>=.14f && p[1]<=.95f))return;
    if(!enough((void*)args[0],HEADER+(int)p[0]*7-1))return;
    int64_t sid=0, ns=1;
    to_int(&sid, (void*)args[1]);
    to_int(&ns, (void*)args[2]);
    if(ns<1 || ns>38 || sid<0 || sid>=ns)return;
    int cap=(int)p[7], nb=(int)p[8];
    if(nb>=0 && nb<=50000 && enough((void*)args[0],HEADER+cap*7+nb*STRIDE-1))
        build_surface_slice(p, nb, (int)sid, (int)ns);
    else
        build_surface_slice(p, 0, (int)sid, (int)ns);
    err->error=GDEXTENSION_CALL_OK;
}
static void call_surface_finish(void *u,void *self,const void *const *args,GDExtensionInt n,void *ret,GDExtensionCallError *err) {
    err->error=GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;
    err->argument=0;
    err->expected=PACK;
    if(n!=1 || type(args[0])!=PACK || !enough((void*)args[0],HEADER-1)) return;
    const float *p=read_at(get_array((void*)args[0]),0);
    if(!(p[7]>=1 && p[7]<=MAXP && p[0]>=0 && p[0]<=p[7] && p[1]>=.14f && p[1]<=.95f))return;
    build_surface_finish(p);
    pack_surface_result(ret,u!=0);
    err->error=GDEXTENSION_CALL_OK;
}
static void call_scan_portals(void *u,void *self,const void *const *args,GDExtensionInt n,void *ret,GDExtensionCallError *err) {
    err->error=GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;
    err->argument=0;
    err->expected=PACK;
    if(n!=3 || type(args[0])!=PACK || !enough((void*)args[0],HEADER-1)) return;
    float *p=data_at(get_array((void*)args[0]),0);
    if(!(p[7]>=1 && p[7]<=MAXP && p[0]>=0 && p[0]<=p[7] && p[1]>=.14f && p[1]<=.95f))return;
    double dmin=-22.0, dmax=22.0;
    if(type(args[1])==FLOATT) to_float(&dmin,(void*)args[1]);
    if(type(args[2])==FLOATT) to_float(&dmax,(void*)args[2]);
    int cap=(int)p[7], nb=(int)p[8];
    int n_portals=0;
    if(nb>=0 && nb<=50000 && enough((void*)args[0],HEADER+cap*7+nb*STRIDE-1))
        n_portals=scan_hull_portals(p,nb,(float)dmin,(float)dmax);
    uint8_t raw_v[64];
    vec3_arr_ctor(raw_v, 0);
    uint64_t vv[6], varg[6], vtmp[6];
    for(int k=0;k<6;k++) vtmp[k]=0;
    from_vec3_arr(vv, raw_v);
    drop_vector_array(raw_v);
    GDExtensionCallError cerr;
    cerr.error=GDEXTENSION_CALL_OK; cerr.argument=0; cerr.expected=0;
    int64_t nvec=(int64_t)n_portals*2;
    const void *parg[1]={varg};
    from_int(varg, &nvec);
    vcall(vv, names+6, parg, 1, vtmp, &cerr); destroy(vtmp); destroy(varg);
    if(n_portals>0) {
        float *vp=(float*)vec3_at(get_vec3_arr(vv),0);
        for(int i=0;i<n_portals*2;i++) {
            vp[i*3]=portal_buf[i].x; vp[i*3+1]=portal_buf[i].y; vp[i*3+2]=portal_buf[i].z;
        }
    }
    destroy(ret);
    copy(ret, vv);
    destroy(vv);
    err->error=GDEXTENSION_CALL_OK;
}
static void call_surface(void *u,void *self,const void *const *args,GDExtensionInt n,void *ret,GDExtensionCallError *err) {
    err->error=GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;
    err->argument=0;
    err->expected=PACK;
    if(n!=1 || type(args[0])!=PACK || !enough((void*)args[0],HEADER-1)) return;
    const float *p=read_at(get_array((void*)args[0]),0);
    if(!(p[7]>=1 && p[7]<=MAXP && p[0]>=0 && p[0]<=p[7] && p[1]>=.14f && p[1]<=.95f))return;
    if(!enough((void*)args[0],HEADER+(int)p[0]*7-1))return;
    int cap=(int)p[7], nb=(int)p[8];
    if(nb>=0 && nb<=50000 && enough((void*)args[0],HEADER+cap*7+nb*STRIDE-1))
        build_surface(p, nb);
    else
        build_surface(p, 0);
    pack_surface_result(ret,0);
    err->error=GDEXTENSION_CALL_OK;
}
static void unused_free(void *u,void *i){}
static void startup(void *u,GDExtensionInitializationLevel level) {
    if(level!=GDEXTENSION_INITIALIZATION_SCENE)return;
    API(StringNameNewWithLatin1Chars) name=(API(StringNameNewWithLatin1Chars))api("string_name_new_with_latin1_chars");
    water_pool_init();
    grid_allocate=(API(MemAlloc2))api("mem_alloc2");
    grid_release=(API(MemFree2))api("mem_free2");
    name(names,"SeverWater",0);
    name(names+1,"Object",0);
    name(names+2,"solve",0);
    name(names+3,"state",0);
    name(names+4,"",0);
    name(names+5,"surface",0);
    name(names+6,"resize",0);
    name(names+7,"surface_prep",0);
    name(names+8,"surface_slice",0);
    name(names+9,"surface_finish",0);
    name(names+10,"slice_id",0);
    name(names+11,"num_slices",0);
    name(names+12,"scan_portals",0);
    name(names+13,"x_min",0);
    name(names+14,"x_max",0);
    name(names+15,"debris_step",0);
    name(names+16,"debris_pack",0);
    name(names+17,"debris_apply",0);
    name(names+18,"body_ids",0);
    name(names+19,"colliders",0);
    name(names+20,"launch_ids",0);
    name(names+21,"debris_draw",0);
    name(names+22,"mesh_id",0);
    name(names+23,"debris_query",0);
    name(names+24,"surface_finish_bounded",0);
    name(names+25,"panel_groups",0);
    name(names+26,"panel_section",0);
    name(names+27,"pause_cells",0);
    name(names+28,"debris_step_supported",0);
    name(names+29,"hull_id",0);
    name(names+30,"support_stride",0);
    static GDExtensionClassCreationInfo6 spec={.is_abstract=1,.is_exposed=1,.free_instance_func=unused_free};
    ((API(ClassdbRegisterExtensionClass6))api("classdb_register_extension_class6"))(library,names,names+1,&spec);
    register_debris();
    GDExtensionPropertyInfo info={PACK,names+3,names+4,0,&empty,6};
    GDExtensionPropertyInfo arr_info={ARRT,names+5,names+4,0,&empty,6};
    GDExtensionPropertyInfo vec3a_info={VEC3A,names+12,names+4,0,&empty,6};
    GDExtensionPropertyInfo slice_args[3];
    slice_args[0]=info;
    slice_args[1]=(GDExtensionPropertyInfo){INTT,names+10,names+4,0,&empty,6};
    slice_args[2]=(GDExtensionPropertyInfo){INTT,names+11,names+4,0,&empty,6};
    GDExtensionPropertyInfo scan_args[3];
    scan_args[0]=info;
    scan_args[1]=(GDExtensionPropertyInfo){FLOATT,names+13,names+4,0,&empty,6};
    scan_args[2]=(GDExtensionPropertyInfo){FLOATT,names+14,names+4,0,&empty,6};
    GDExtensionClassMethodArgumentMetadata meta=0;
    GDExtensionClassMethodArgumentMetadata slice_meta[3]={0,0,0};
    GDExtensionClassMethodInfo method={.name=names+2,.call_func=call,.method_flags=49,
        .has_return_value=1,.return_value_info=&info,.argument_count=1,.arguments_info=&info,.arguments_metadata=&meta};
    ((API(ClassdbRegisterExtensionClassMethod))api("classdb_register_extension_class_method"))(library,names,&method);
    GDExtensionClassMethodInfo smethod={.name=names+5,.call_func=call_surface,.method_flags=49,
        .has_return_value=1,.return_value_info=&arr_info,.argument_count=1,.arguments_info=&info,.arguments_metadata=&meta};
    ((API(ClassdbRegisterExtensionClassMethod))api("classdb_register_extension_class_method"))(library,names,&smethod);
    GDExtensionClassMethodInfo spmethod={.name=names+7,.call_func=call_surface_prep,.method_flags=49,
        .has_return_value=0,.argument_count=1,.arguments_info=&info,.arguments_metadata=&meta};
    ((API(ClassdbRegisterExtensionClassMethod))api("classdb_register_extension_class_method"))(library,names,&spmethod);
    GDExtensionClassMethodInfo sslmethod={.name=names+8,.call_func=call_surface_slice,.method_flags=49,
        .has_return_value=0,.argument_count=3,.arguments_info=slice_args,.arguments_metadata=slice_meta};
    ((API(ClassdbRegisterExtensionClassMethod))api("classdb_register_extension_class_method"))(library,names,&sslmethod);
    GDExtensionClassMethodInfo sfmethod={.name=names+9,.call_func=call_surface_finish,.method_flags=49,
        .has_return_value=1,.return_value_info=&arr_info,.argument_count=1,.arguments_info=&info,.arguments_metadata=&meta};
    ((API(ClassdbRegisterExtensionClassMethod))api("classdb_register_extension_class_method"))(library,names,&sfmethod);
    sfmethod.name=names+24;
    sfmethod.method_userdata=names+24;
    ((API(ClassdbRegisterExtensionClassMethod))api("classdb_register_extension_class_method"))(library,names,&sfmethod);
    GDExtensionPropertyInfo group_info={INT32A,names+25,names+4,0,&empty,6};
    GDExtensionClassMethodInfo groups={.name=names+25,.call_func=call_panel_groups,.method_flags=49,
        .has_return_value=1,.return_value_info=&group_info,.argument_count=2,.arguments_info=slice_args,.arguments_metadata=slice_meta};
    ((API(ClassdbRegisterExtensionClassMethod))api("classdb_register_extension_class_method"))(library,names,&groups);
    GDExtensionPropertyInfo section_args[]={info,group_info};
    GDExtensionClassMethodInfo section={.name=names+26,.call_func=call_panel_section,.method_flags=49,
        .has_return_value=1,.return_value_info=&slice_args[1],.argument_count=2,.arguments_info=section_args,.arguments_metadata=slice_meta};
    ((API(ClassdbRegisterExtensionClassMethod))api("classdb_register_extension_class_method"))(library,names,&section);
    GDExtensionClassMethodInfo pause={.name=names+27,.call_func=call_pause_cells,.method_flags=49,
        .has_return_value=1,.return_value_info=&group_info,.argument_count=2,.arguments_info=section_args,.arguments_metadata=slice_meta};
    ((API(ClassdbRegisterExtensionClassMethod))api("classdb_register_extension_class_method"))(library,names,&pause);
    GDExtensionClassMethodInfo scmethod={.name=names+12,.call_func=call_scan_portals,.method_flags=49,
        .has_return_value=1,.return_value_info=&vec3a_info,.argument_count=3,.arguments_info=scan_args,.arguments_metadata=slice_meta};
    ((API(ClassdbRegisterExtensionClassMethod))api("classdb_register_extension_class_method"))(library,names,&scmethod);
}
static void shutdown(void *u,GDExtensionInitializationLevel level){
    if(level!=GDEXTENSION_INITIALIZATION_SCENE)return;
    ((API(ClassdbUnregisterExtensionClass))api("classdb_unregister_extension_class"))(library,names);
    GDExtensionPtrDestructor drop=((API(VariantGetPtrDestructor))api("variant_get_ptr_destructor"))(GDEXTENSION_VARIANT_TYPE_STRING_NAME);
    for(int i=0;i<31;i++)drop(names+i);
    release_dynamic_links();
    water_pool_shutdown();
}
#ifdef _WIN32
#define SEVER_EXPORT __declspec(dllexport)
#else
#define SEVER_EXPORT __attribute__((visibility("default")))
#endif
SEVER_EXPORT GDExtensionBool sever_init(API(GetProcAddress) fn,GDExtensionClassLibraryPtr lib,GDExtensionInitialization *init){
    api=fn; library=lib;
    get_array=((API(GetVariantGetInternalPtrFunc))api("variant_get_ptr_internal_getter"))(PACK);
    get_vec3_arr=((API(GetVariantGetInternalPtrFunc))api("variant_get_ptr_internal_getter"))(VEC3A);
    get_int32_arr=((API(GetVariantGetInternalPtrFunc))api("variant_get_ptr_internal_getter"))(INT32A);
    get_arr=((API(GetVariantGetInternalPtrFunc))api("variant_get_ptr_internal_getter"))(ARRT);
    data_at=(API(PackedFloat32ArrayOperatorIndex))api("packed_float32_array_operator_index");
    read_at=(API(PackedFloat32ArrayOperatorIndexConst))api("packed_float32_array_operator_index_const");
    API(VariantGetPtrDestructor) destructor=(API(VariantGetPtrDestructor))api("variant_get_ptr_destructor");
    drop_vector_array=destructor(VEC3A);
    drop_index_array=destructor(INT32A);
    drop_array=destructor(ARRT);
    vec3_at=(API(PackedVector3ArrayOperatorIndex))api("packed_vector3_array_operator_index");
    read_int32=(API(PackedInt32ArrayOperatorIndexConst))api("packed_int32_array_operator_index_const");
    int32_at=(API(PackedInt32ArrayOperatorIndex))api("packed_int32_array_operator_index");
    arr_at=(API(ArrayOperatorIndex))api("array_operator_index");
    indexed=(API(VariantGetIndexed))api("variant_get_indexed");
    type=(API(VariantGetType))api("variant_get_type");
    copy=(API(VariantNewCopy))api("variant_new_copy");
    destroy=(API(VariantDestroy))api("variant_destroy");
    vcall=(API(VariantCall))api("variant_call");
    API(VariantGetPtrConstructor) ctor=(API(VariantGetPtrConstructor))api("variant_get_ptr_constructor");
    vec3_arr_ctor=ctor(VEC3A,0);
    int32_arr_ctor=ctor(INT32A,0);
    arr_ctor=ctor(ARRT,0);
    API(GetVariantFromTypeConstructor) from_t=(API(GetVariantFromTypeConstructor))api("get_variant_from_type_constructor");
    from_vec3_arr=from_t(VEC3A);
    from_int32_arr=from_t(INT32A);
    from_arr=from_t(ARRT);
    from_int=from_t(INTT);
    to_int=((API(GetVariantToTypeConstructor))api("get_variant_to_type_constructor"))(INTT);
    to_float=((API(GetVariantToTypeConstructor))api("get_variant_to_type_constructor"))(FLOATT);
    init->minimum_initialization_level=GDEXTENSION_INITIALIZATION_SCENE;
    init->initialize=startup; init->deinitialize=shutdown; init->userdata=0;
    return 1;
}
