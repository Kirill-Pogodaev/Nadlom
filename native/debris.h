/* Rigid debris on the scene thread. Only Solid snapshots cross into solve().
 * No object pointers are cached across calls. All arrays belong to the level.
 * Transform3D has three rows followed by its origin in the single-precision ABI. */
#define ID_ARRAY GDEXTENSION_VARIANT_TYPE_PACKED_INT64_ARRAY
static GDExtensionVariantGetInternalPtrFunc id_array;
static API(PackedInt64ArrayOperatorIndexConst) id_at;
static API(ObjectGetInstanceFromId) by_id;
static API(ObjectCastTo) cast_object;
static void *rigid_tag,*multi_tag;
typedef GDExtensionMethodBindPtr Method;
static Method d_linear_damp,d_angular_damp,d_count,d_transform,d_main,d_pose,d_set_pose,d_lin,d_ang,d_sleep,d_frozen,d_deleted,d_inside,d_contacts,
              d_impulse,d_spin,d_force,d_torque,d_constant,d_current;
static GDExtensionPtrUtilityFunction d_sine,d_power;
static int d_ready;
static Method d_rid,d_direct,d_normal,d_point,d_other_id,d_shape,d_num;
static void *d_server;
static int d_hints;
static Method debris_method(const char *class_name,const char *func,uint32_t hash){
    API(StringNameNewWithLatin1Chars) make_name=(API(StringNameNewWithLatin1Chars))api("string_name_new_with_latin1_chars");
    GDExtensionPtrDestructor drop_name=((API(VariantGetPtrDestructor))api("variant_get_ptr_destructor"))(GDEXTENSION_VARIANT_TYPE_STRING_NAME);
    uint64_t c,m;
    make_name(&c,class_name,0);
    make_name(&m,func,0);
    Method b=((API(ClassdbGetMethodBind))api("classdb_get_method_bind"))(&c,&m,hash);
    drop_name(&c);drop_name(&m);
    return b;
}
static void debris_init(void){
    /* Hashes from Godot 4.8 extension_api.json, not virtual table offsets. */
    API(StringNameNewWithLatin1Chars) make_name=(API(StringNameNewWithLatin1Chars))api("string_name_new_with_latin1_chars");
    GDExtensionPtrDestructor drop_name=((API(VariantGetPtrDestructor))api("variant_get_ptr_destructor"))(GDEXTENSION_VARIANT_TYPE_STRING_NAME);
    API(VariantGetPtrUtilityFunction) utility=(API(VariantGetPtrUtilityFunction))api("variant_get_ptr_utility_function");
    uint64_t name;
    make_name(&name,"RigidBody3D",0);
    rigid_tag=((API(ClassdbGetClassTag))api("classdb_get_class_tag"))(&name);
    drop_name(&name);
    make_name(&name,"MultiMesh",0);
    multi_tag=((API(ClassdbGetClassTag))api("classdb_get_class_tag"))(&name);
    drop_name(&name);
    d_count=debris_method("MultiMesh","get_instance_count",3905245786u);
    d_transform=debris_method("MultiMesh","set_instance_transform",3616898986u);
    make_name(&name,"sin",0);d_sine=utility(&name,2140049587u);drop_name(&name);
    make_name(&name,"pow",0);d_power=utility(&name,92296394);drop_name(&name);
    by_id=(API(ObjectGetInstanceFromId))api("object_get_instance_from_id");
    cast_object=(API(ObjectCastTo))api("object_cast_to");
    id_array=((API(GetVariantGetInternalPtrFunc))api("variant_get_ptr_internal_getter"))(ID_ARRAY);
    id_at=(API(PackedInt64ArrayOperatorIndexConst))api("packed_int64_array_operator_index_const");
    d_rid=debris_method("CollisionObject3D","get_rid",2944877500u);
    d_direct=debris_method("PhysicsServer3D","body_get_direct_state",3029727957u);
#define STATE_BIND(method,hash) debris_method("PhysicsDirectBodyState3D",method,hash)
    d_num=STATE_BIND("get_contact_count",3905245786u);
    d_normal=STATE_BIND("get_contact_local_normal",711720468u);
    d_point=STATE_BIND("get_contact_local_position",711720468u);
    d_other_id=STATE_BIND("get_contact_collider_id",923996154u);
    d_shape=STATE_BIND("get_contact_collider_shape",923996154u);
#undef STATE_BIND
    d_hints=d_rid && d_direct && d_num && d_normal && d_point && d_other_id && d_shape;
    d_main=debris_method("Thread","is_main_thread",2240911060u);
    d_pose=debris_method("Node3D","get_global_transform",3229777777u);
    d_set_pose=debris_method("Node3D","set_global_transform",2952846383u);
    d_deleted=debris_method("Object","is_queued_for_deletion",36873697);
    d_inside=debris_method("Node","is_inside_tree",36873697);
#define RBIND(method,hash) debris_method("RigidBody3D",method,hash)
    d_lin=RBIND("get_linear_velocity",3360562783u);
    d_ang=RBIND("get_angular_velocity",3360562783u);
    d_sleep=RBIND("is_sleeping",36873697);
    d_frozen=RBIND("is_freeze_enabled",36873697);
    d_contacts=RBIND("get_contact_count",3905245786u);
    d_impulse=RBIND("apply_central_impulse",3460891852u);
    d_spin=RBIND("apply_torque_impulse",3460891852u);
    d_force=RBIND("apply_central_force",3460891852u);
    d_torque=RBIND("apply_torque",3460891852u);
    d_linear_damp=RBIND("set_linear_damp",373806689);
    d_angular_damp=RBIND("set_angular_damp",373806689);
    d_constant=RBIND("set_constant_force",3460891852u);
    d_current=RBIND("get_constant_force",3360562783u);
#undef RBIND
    d_ready=rigid_tag && by_id && cast_object && id_array && id_at && d_main && d_pose && d_set_pose &&
        d_lin && d_ang && d_sleep && d_frozen && d_deleted && d_inside && d_contacts &&
        d_impulse && d_spin && d_force && d_torque && d_constant && d_current && d_linear_damp && d_angular_damp &&
        d_sine && d_power && water_ptrcall;
}
static inline int body_flag(void *obj, Method fn){
    GDExtensionBool result=0;
    water_ptrcall(fn,obj,0,&result);return result!=0;
}
static inline void *debris_object(int64_t id,int include_fixed){
    void *obj=by_id((uint64_t)id);
    if(!obj || !cast_object(obj,rigid_tag) || body_flag(obj,d_deleted) ||
       !body_flag(obj,d_inside) || (!include_fixed && body_flag(obj,d_frozen)))return 0;
    return obj;
}
static inline void *debris_body(int64_t id){return debris_object(id,0);}
static inline V body_read(void *obj,Method fn){
    V v;water_ptrcall(fn,obj,0,&v);return v;
}
static inline void body_write(void *obj,Method fn,V v){
    const void *args[1]={&v};water_ptrcall(fn,obj,args,0);
}
static inline int supported(void *obj){
    int64_t n=0;water_ptrcall(d_contacts,obj,0,&n);return n>0;
}
typedef struct {V row[3],pos;} Pose;
typedef struct {V x,y,z;} Axes;
static inline Axes axes_of(const Pose *t){
    return (Axes){{t->row[0].x,t->row[1].x,t->row[2].x},
                  {t->row[0].y,t->row[1].y,t->row[2].y},
                  {t->row[0].z,t->row[1].z,t->row[2].z}};
}
static inline V local_v(Axes a,V p){return (V){dot(a.x,p),dot(a.y,p),dot(a.z,p)};}
static inline V world_v(Axes a,V p){return add(add(mul(a.x,p.x),mul(a.y,p.y)),mul(a.z,p.z));}
static inline V from_row(const float *s){return (V){s[0],s[1],s[2]};}
static inline Axes hull_axes(const float *s){return (Axes){from_row(s+8),from_row(s+11),from_row(s+14)};}
static inline V hull_position(const float *s,Axes hull,V p){
    return mul(local_v(hull,sub(p,from_row(s+4))),1.f/1.8f);
}
static inline float sea_sin(double angle){
    double result=0;const void *args[1]={&angle};
    d_sine(&result,args,1);return (float)result;
}
/* Same frequencies and hull mask as ship.gd. The waves are sampled, never
 * used to set a body's position or freeze a collision shape. */
static float sea_level(const float *s,float x,float z){
    double t=s[17];
    float h=0;
    if(s[18]!=0)h=s[18]*(.22f*sea_sin(x*.11+z*.16+t*.85)+.14f*sea_sin(-x*.18+z*.12+t*1.15)+.05f*sea_sin(x*.49+z*.37+t*1.55));
    if(s[19]>.001f)h+=.55f*s[19]*sea_sin(x*.065+z*.095+t*.92);
    return h;
}
static int in_hold(V p){
    if(absf(p.x)>=22 || p.y<=-1.6f || p.y>=2.f)return 0;
    if(p.x<=10.f)return absf(p.z)<beam(p.x);
    double t=(p.x-10.)/12.,v=1.-t*t,k=.78,w=0;
    const void *args[2]={&v,&k};d_power(&w,args,2);
    return absf(p.z)<max(.35f,(float)(5.*w));
}
/* The first 33 floats are a frame header. Each entry below occupies exactly
 * 46 floats. Indices into this array never double as object ids. */
enum { D_HEAD=33, D_ROW=46, D_HOLD=1, D_SEA=2 };
typedef struct {
    V half; float mass,drag,volume,span,ratio;          /* 0..7, immutable */
    float calm,full,locked,source,wet,lod,interval,age; /* 8..15 */
    V accel,torque;                                    /* 16..21, SI */
    float wave,slope,elapsed,anchor,ready,settled;      /* 22..27 */
    float air_linear,air_angular,friction,probes;              /* 28..31 */
    float deck; /* 32: 0 free, 1 floor, -1 overhead, 2 water release requested */
    Axes deck_axes; V deck_pos; /* 33..44, hull frame, metres, no scale */
    float deck_next; /* 45: held event link or free-row support hint for this tick */
} Debris;
SEVER_STATIC_ASSERT(sizeof(Debris)==D_ROW*sizeof(float),"debris layout");
static inline int small_chip(const Debris *r){return r->span<=.68f && r->volume<=.14f;}
static inline float motion(const Debris *r,V v,V w){
    return dot(v,v)+.25f*r->span*r->span*dot(w,w);
}
/* Confirmation window before transferring calm floating support to Jolt.
 * No velocity is clipped and no body is put to sleep here. Smaller, lighter
 * pieces can settle sooner. Motion and unbalanced lift restore the full
 * observation window. At least two consecutive results must be quiet even
 * with a slow fluid tick. Jolt still applies its own island sleep criteria. */
static inline float support_delay(const Debris *r,float speed2,float lift_error,
                                  float dt,int sea){
    /* At low water rates even a single missed sample can materially
     * change the immersion depth. Keep the original confirmation window. */
    if(!sea && dt>.080f)return .22f;
    float size=min(1.f,max(0.f,(r->span-.18f)*2.f));
    float load=min(1.f,r->mass*(1.f/110.f));
    float large=max(size,load);
    float motion2=min(1.f,speed2*(sea?2500.f:138.889f));
    float residual=min(1.f,lift_error*(sea?2.857143f:.625f));
    float stable=.035f+.082f*large;
    float caution=max(motion2,residual*residual);
    float delay=stable+( (sea?.21f:.22f)-stable )*caution;
    return max(1.5f*dt,delay);
}
static inline int sample_period(const Debris *r,float m){
    if(!small_chip(r) || m>.32f || r->full>0)return 1;
    if(m>.065f || r->span>.48f)return 2;
    return r->span<.28f?6:4;
}
static inline float length2(V v){return dot(v,v);}
static inline float horizontal2(V v){return v.x*v.x+v.z*v.z;}
static inline void change_support(void *obj,Debris *r,float weight){
    /* Only the fluid's own contribution is added/removed. An external
     * constant force belonging to gameplay must survive a transition. */
    if(r->locked==weight)return;
    V old=body_read(obj,d_current);
    old.y+=weight-r->locked;
    body_write(obj,d_constant,old);
    /* A resting floater still dissipates small relative motion. Transfer
     * the viscous terms to Jolt's continuous damping instead of setting a
     * new force every tick (which resets sleep for its whole island). */
    double linear=r->air_linear+(weight?3.4f*r->drag:0);
    double angular=r->air_angular+(weight?5.7f*r->drag:0);
    const void *lin[1]={&linear},*ang[1]={&angular};
    water_ptrcall(d_linear_damp,obj,lin,0);
    water_ptrcall(d_angular_damp,obj,ang,0);
    r->locked=weight;
}
static inline void clear_fluid(void *obj,Debris *r){
    if(r->locked)change_support(obj,r,0);
    r->calm=r->source=r->wet=r->lod=r->ready=r->settled=0;
    r->accel=r->torque=(V){0};
}
/* Angular damping scales with box inertia. This avoids applying an impulse
 * suitable for a plank to a tiny shard of the same material. */
static inline V angular_drag(const Debris *r,Axes axes,V omega,float wet){
    V h=r->half,w=local_v(axes,omega);
    V iw={(h.y*h.y+h.z*h.z)*w.x,(h.x*h.x+h.z*h.z)*w.y,(h.x*h.x+h.y*h.y)*w.z};
    return mul(world_v(axes,iw),-r->mass*wet*r->drag*1.9f);
}
static inline int phase_due(int tick,int slot,int interval){
    /* Interleaved groups, including consecutive particles of the same size. */
    unsigned x=(unsigned)tick+(unsigned)slot*5u;
    /* Constant divisors keep ARMv7 freestanding (no __aeabi_uidivmod). */
    switch(interval){
        case 2:return !(x&1u);
        case 3:return x%3u==0;
        case 4:return !(x&3u);
        case 6:return x%6u==0;
        case 20:return ((unsigned)tick+(unsigned)slot)%20u==0;
        default:return 1;
    }
}
/* Build OBBs in one main-thread pass. Sleeping bodies still displace drops.
 * Only their repeated hydrodynamic queries can be omitted. */
static void debris_pack(const float *s,const int64_t *ids,float *moving,int n,int doors){
    const Debris *rows=(const Debris*)(s+D_HEAD);
    int nb=doors;
    Axes hull=hull_axes(s);
    for(int j=0;j<n;j++){
        const Debris *r=rows+j;
        void *obj=debris_object(ids[j],r->deck!=0);if(!obj || !(r->mass>0))continue;
        Pose t;water_ptrcall(d_pose,obj,0,&t);
        V p=hull_position(s,hull,t.pos);
        if(absf(p.x)>22.5f || absf(p.y)>2.4f || absf(p.z)>5.4f || !in_hold(p))continue;
        Axes a=axes_of(&t);
        int asleep=r->deck!=0 || body_flag(obj,d_sleep);
        V v=asleep?(V){0}:body_read(obj,d_lin);
        float mode=r->drag;
        /* A support is stationary in the fluid frame. Keep the OBB and
         * fluid reactions even though Jolt no longer integrates this body. */
        if(r->deck!=0){
            mode=phase_due((int)s[20],j,3)?r->drag:-r->drag;
        }else if(small_chip(r) && s[22]==0){
            float m=asleep?0:motion(r,v,body_read(obj,d_ang));
            int period=sample_period(r,m);
            if(asleep && r->ratio<.96f && r->settled)
                mode=phase_due((int)s[20],j,20)?-r->drag:-12.f;
            else if(r->locked && r->calm<0)mode=r->drag; /* confirm at eight points */
            else if((asleep || r->locked) && !phase_due((int)s[20],j,3))mode=-11.f;
            else if(period>1 && r->source==D_HOLD && !phase_due((int)s[20],j,period))mode=-r->drag;
        }
        Solid *b=(Solid*)(moving+nb*STRIDE);
        b->p=p;b->h=mul(r->half,1.f/1.8f);
        b->x=local_v(hull,a.x);b->y=local_v(hull,a.y);b->z=local_v(hull,a.z);
        b->v=mul(local_v(hull,v),1.f/1.8f);b->dynamic=r->mass;
        b->impulse=b->torque=(V){0};
        b->pad[0]=mode;b->pad[1]=(float)(j+1);
        nb++;
    }
    moving[(doors+n)*STRIDE]=(float)(nb*STRIDE);
}
/* Only the scene thread may dereference a Godot instance id. The immutable
 * launch list also guards against slot reuse while an async solve is running. */
static void debris_apply(float *s,const int64_t *ids,const float *packet,const int64_t *launch,int n,int count){
    Debris *rows=(Debris*)(s+D_HEAD);
    int nb=(int)packet[8],start=(int)packet[54];
    const Solid *boxes=(const Solid*)(packet+HEADER+7*(int)packet[7]);
    float dt=packet[2];
    Axes hull=hull_axes(s);
    for(int k=start;k<nb;k++){
        const Solid *b=boxes+k;
        if(!(b->dynamic>0 && b->pad[1]>=1 && b->pad[1]<=n && b->pad[1]<=count))continue;
        int j=(int)b->pad[1]-1;
        if(ids[j]!=launch[j])continue;
        Debris *r=rows+j;
        void *obj=debris_object(ids[j],r->deck!=0);if(!obj)continue;
        float mass=r->mass;
        if(!(mass>0))continue;
        V impulse=world_v(hull,b->impulse);
        V torque=world_v(hull,b->torque);
        float mode=b->pad[0];
        V a=limit(mul(impulse,1.f/(mass*dt)),24.f);
        if(r->deck!=0){
            /* Release on lift, a strong current, or a genuine impact.
             * The main thread restores dynamics before applying the load. */
            r->wet=length2(a)>.0001f;
            r->lod=mode<0;
            r->source=D_HOLD;
            r->age=0;
            V load=sub(a,(V){0,s[3],0});
            float normal=dot(load,hull.y);
            float across=length2(sub(load,mul(hull.y,normal)));
            float friction=absf(normal)*r->friction;
            int lifted=r->deck<0 ? normal<.25f :
                (normal>-.2f || a.y < -4.f || (r->ratio>=1.f && r->wet));
            if(lifted || across>max(1.44f,friction*friction)
               || length2(torque)>mass*mass*dt*dt*2.25f){
                r->deck=2;
                r->accel=limit(impulse,mass*dt*24.f);
                r->torque=limit(torque,mass*dt*3.f);
            }
            continue;
        }
        if(r->source!=D_HOLD){
            clear_fluid(obj,r);r->source=D_HOLD;
        }
        r->age=0;
        r->probes=mode<=-10?0:(mode<0?1:8);
        r->lod=mode<0;
        if(mode<=-10 && length2(a)<4.f)
            continue;
        int sleeping_now=body_flag(obj,d_sleep);
        r->wet=length2(a)>.0001f;
        if(!small_chip(r) || s[22]!=0){
            if(length2(impulse)<.00001f)continue;
            body_write(obj,d_impulse,limit(impulse,mass*dt*24.f));
            body_write(obj,d_spin,limit(torque,mass*dt*3.f));
            continue;
        }
        V v=body_read(obj,d_lin),w=body_read(obj,d_ang);
        float speed2=motion(r,v,w);
        if(speed2>.32f)r->full=.12f;
        if(mode<=-10){
            /* Omitted buoyancy is not a dry reading. Only an actual impact
             * with a moving drop reached this branch. */
            r->full=.15f;
            if(r->locked)a.y+=s[3];
        }
        /* Only ignore loads inside the static friction cone. Contact
         * pressure varies with buoyancy; the old fixed sideways threshold
         * could continually wake a dense shard on a level floor. */
        int quiet=speed2<.036f && absf(v.y)<.055f;
        float friction=max(0,s[3]-a.y)*r->friction;
        int weak=horizontal2(a)<=friction*friction && a.y<s[3]*.98f && a.y>-4.0f;
        /* Neighbour contacts are not proof of floor support for a floater.
         * Interrupting lift in a raft would apply a spurious -g kick. */
        if(quiet && weak && (r->ratio<1.f || !r->wet) && (sleeping_now || supported(obj))){
            /* Floor support carries the remaining weight. Applying even a
             * tiny impulse every frame would reset Jolt's sleep countdown. */
            if(r->locked)change_support(obj,r,0);
            r->settled=1;r->accel=r->torque=(V){0};r->calm=0;
            continue;
        }
        if(r->settled && !sleeping_now && !quiet)r->full=.15f;
        r->settled=0;
        if(r->locked && speed2<.0144f && horizontal2(a)<3.24f){
            float delta=a.y-s[3];
            if(absf(delta)<5.4f){
                /* A sample on a cell edge may read high, then low. Require
                 * two consistent full-pressure observations before waking
                 * a contacting island. Large changes bypass the filter. */
                if(mode<0){
                    if(absf(delta)>3.1f)r->calm=-1.f;
                    continue;
                }
                r->slope=.55f*r->slope+.45f*delta;
                if(absf(delta)<3.1f || absf(r->slope)<3.1f){
                    r->calm=absf(delta)<3.1f?.22f:-1.f;
                    continue;
                }
            }
        }
        if(r->locked){change_support(obj,r,0);r->full=.15f;s[28]+=1;}
        if(!r->wet){
            r->accel=r->torque=(V){0};r->calm=0;continue;
        }
        if(sleeping_now && (a.y>s[3]*1.04f || horizontal2(a)>5.76f)){
            r->full=.18f;s[28]+=1;
        }
        /* Filter only sub-step fluctuations of small calm bodies. The
         * solver's impulse divided by its own dt is integrated by Jolt
         * every physics tick, also at 10/15/20 Hz fluid rates. */
        float blend=(r->full>0 || !r->ready || speed2>.16f)?1.f:min(1,dt*15.f);
        r->accel=add(r->accel,mul(sub(a,r->accel),blend));
        r->ready=1;
        float limit_t=mass*min(3.f,2.4f*r->span*r->span);
        r->torque=limit(mul(torque,1.f/dt),limit_t);
        if(speed2<.0072f && r->ratio>1.f && absf(r->accel.y-s[3])<1.6f &&
           horizontal2(r->accel)<.36f && r->full<=0){
            r->calm+=dt;
            if(r->calm>=support_delay(r,speed2,absf(r->accel.y-s[3]),dt,0)){
                change_support(obj,r,mass*s[3]);
                r->slope=0;
                r->accel=r->torque=(V){0};
            }
        }else r->calm=0;
    }
}
static void emit_force(void *obj,const Debris *r,Axes axes,V omega){
    if(length2(r->accel)>1.e-10f)body_write(obj,d_force,mul(r->accel,r->mass));
    V tau=add(r->torque,angular_drag(r,axes,omega,min(1.f,absf(r->accel.y)*.15f)));
    if(length2(tau)>1.e-12f)body_write(obj,d_torque,tau);
}
/* Open water. Large/energetic bodies sample eight sub-volumes with torque.
 * Slow small ones update a local surface prediction on staggered ticks.
 * Depth and relative velocity are still integrated each Jolt step. */
static void sea_step(float *s,void *obj,Debris *r,const Pose *t,int slot){
    float dt=s[1],gravity=s[3];
    int asleep=body_flag(obj,d_sleep);
    if(r->source!=D_SEA){
        clear_fluid(obj,r);r->source=D_SEA;r->elapsed=0;
    }
    V p=t->pos;
    float wave_bound=.41f*absf(s[18])+.55f*absf(s[19]);
    float radius=root(dot(r->half,r->half));
    if(p.y-radius>wave_bound){
        if(r->wet || r->locked)clear_fluid(obj,r);
        return;
    }
    if(asleep && r->settled && r->ratio<.96f && p.y+radius<-wave_bound)return;
    V v=asleep?(V){0}:body_read(obj,d_lin);
    V omega=asleep?(V){0}:body_read(obj,d_ang);
    float m=motion(r,v,omega);
    if(m>.32f)r->full=.14f;
    if(!asleep && r->settled && m>.02f){r->full=.15f;r->settled=0;}
    int period=s[22]!=0?1:sample_period(r,m);
    if(!r->ready)period=1;
    r->lod=period>1;
    r->interval=(float)period;
    int due=phase_due((int)s[2],slot,period);
    Axes axes=axes_of(t);
    float height=max(.005f,extent(axes.x.y,axes.y.y,axes.z.y,r->half));
    int deep=p.y+radius<-wave_bound;
    r->elapsed+=dt;
    if(due || !r->ready){
        float level=deep?0:sea_level(s,p.x,p.z);
        float slope=r->ready?(level-r->wave)/max(r->elapsed,.0001f):0;
        r->slope=max(-1.6f,min(1.6f,slope));
        r->wave=level;r->elapsed=0;r->ready=1;
        if(!deep)s[26]+=1;
    }
    float level=r->wave+r->slope*r->elapsed;
    if(r->locked){
        if(m<.01f && absf(level-r->anchor)<min(.018f,.12f*height) && absf(r->slope)<.17f)return;
        change_support(obj,r,0);r->calm=0;r->full=.15f;s[28]+=1;
        period=1;r->lod=0;
    }
    if(level<p.y-height-.055f*radius){
        r->wet=0;r->settled=0;r->calm=0;return;
    }
    float subm=0;
    V center={0};
    if(period==1 && !deep){
        for(int k=0;k<8;k++){
            V local={r->half.x*(k&1?.5f:-.5f),r->half.y*(k&2?.5f:-.5f),r->half.z*(k&4?.5f:-.5f)};
            V off=world_v(axes,local);
            float surface=sea_level(s,p.x+off.x,p.z+off.z);
            float w=min(1,max(0,.5f+(surface-p.y-off.y)/height))*.125f;
            center=add(center,mul(off,w));subm+=w;
        }
    }else subm=deep?1:min(1,max(0,.5f+(level-p.y)*(.5f/height)));
    r->wet=subm>0;
    if(!r->wet){r->calm=0;return;}
    float drag=min(.55f/dt,3.4f*r->drag*min(r->ratio,2.f)*subm);
    V accel=mul(v,-drag);
    accel.y+=min(24.f,gravity*min(r->ratio,4.f)*subm);
    if(small_chip(r) && s[22]==0 && m<.0256f && accel.y<gravity*.96f &&
       (asleep || supported(obj))){
        r->settled=1;return;
    }
    r->settled=0;
    if(small_chip(r) && s[22]==0 && m<.0004f && absf(accel.y-gravity)<.35f &&
       absf(r->slope)<.075f && r->full<=0){
        r->calm+=dt;
        if(r->calm>=support_delay(r,m,absf(accel.y-gravity),dt,1)){
            r->anchor=level;change_support(obj,r,r->mass*gravity);
            return;
        }
    }else r->calm=0;
    if(asleep && accel.y<gravity*1.04f && r->ratio<1.f)return;
    r->accel=limit(accel,30.f);
    V lift={0,gravity*r->mass*min(r->ratio,4.f),0};
    r->torque=cross(center,lift);
    emit_force(obj,r,axes,omega);
}
/* Keep frozen chips in their original scene and draw pages. Transform
 * once per physics tick before interpolation. Only exceptional events
 * (new pressure, contact with a moving body, reaching the sea) need a
 * script lookup. No Godot object access from a worker thread. */
static void follow_deck(float *s,Axes hull,Debris *r,int64_t id,int slot){
    void *obj=debris_object(id,1);
    if(!obj)return;
    V x=world_v(hull,r->deck_axes.x),y=world_v(hull,r->deck_axes.y),z=world_v(hull,r->deck_axes.z);
    V p=add(from_row(s+4),world_v(hull,r->deck_pos));
    Pose pose={{{x.x,y.x,z.x},{x.y,y.y,z.y},{x.z,y.z,z.z}},p};
    const void *args[1]={&pose};
    water_ptrcall(d_set_pose,obj,args,0);
    int splash=p.y<=.41f*absf(s[18])+.55f*absf(s[19])+.6f && !in_hold(mul(r->deck_pos,1.f/1.8f));
    if(r->deck<0)r->age+=s[1];
    if(r->deck==2 || (r->deck<0 && (s[7]<=0 || r->age>.36f)) || splash || supported(obj)){
        r->deck_next=s[32];
        s[32]=(float)(slot+1);
    }
}
static void debris_step(float *s,const int64_t *ids,int n){
    Debris *rows=(Debris*)(s+D_HEAD);
    Axes hull=hull_axes(s);
    for(int k=23;k<=27;k++)s[k]=0;
    s[32]=0;
    float dt=s[1];
    for(int j=0;j<n;j++){
        Debris *r=rows+j;
        if(r->deck!=0){
            follow_deck(s,hull,r,ids[j],j);
            if(r->wet){s[23]+=1;if(r->lod)s[24]+=1;}
            s[25]+=1;
            continue;
        }
        void *obj=debris_body(ids[j]);if(!obj || !(r->mass>0))continue;
        Pose t;water_ptrcall(d_pose,obj,0,&t);
        r->full=max(0,r->full-dt);
        V p=hull_position(s,hull,t.pos);
        if(in_hold(p)){
            if(s[7]<=0 || r->source!=D_HOLD){
                if(r->source!=0)clear_fluid(obj,r);
                continue;
            }
            r->age+=dt;
            /* A Jolt collision or gameplay impulse may arrive between two
             * asynchronous fluid replies. Restore the full path now. */
            if((r->locked || r->settled) && !body_flag(obj,d_sleep) &&
               motion(r,body_read(obj,d_lin),body_read(obj,d_ang))>.04f){
                if(r->locked)change_support(obj,r,0);
                r->settled=r->ready=r->calm=r->lod=0;
                r->full=.18f;s[28]+=1;
            }
            if(small_chip(r) && s[22]==0 && r->wet && !r->locked && !r->settled){
                if(r->age<=max(.15f,s[29]*2.f)){
                    Axes axes=axes_of(&t);
                    float raw_y=r->accel.y;
                    /* Added heave damping only in partial, calm immersion.
                     * Linearization of Archimedes' force gives natural
                     * frequency sqrt(g/draft). Subtract existing drag; never
                     * oppose a moving hull as if it were fixed in space. */
                    if(r->ratio>1.f && !r->full && raw_y>.55f*s[3] && raw_y<1.5f*s[3]){
                        float draft=2.f*extent(axes.x.y,axes.y.y,axes.z.y,r->half)/r->ratio;
                        float damp=max(0,1.35f*root(s[3]/max(.06f,draft))-3.4f*r->drag);
                        float speed=body_read(obj,d_lin).y-s[31];
                        r->accel.y-=min(2.5f,max(-2.5f,speed*damp));
                    }
                    emit_force(obj,r,axes,body_read(obj,d_ang));
                    r->accel.y=raw_y;
                }
            }
            if(r->probes>0)s[26]+=1;
        }else{
            sea_step(s,obj,r,&t,j);
            s[27]+=1;
        }
        if(r->wet){s[23]+=1;if(r->lod)s[24]+=1;}
        if(r->settled || r->locked)s[25]+=1;
    }
}
/* Broad phase for the separate splash solver. It can reject a body only
 * when neither sphere projection nor any of its four corner samples can
 * reach the query box. The scalar solver does the exact tests in ID order. */
static void debris_query(const float *s,const int64_t *ids,float *box,int n){
    V lo=from_row(box+1),hi=from_row(box+4);
    float h=box[7];
    const Debris *rows=(const Debris*)(s+D_HEAD);
    int found=0;
    for(int j=0;j<n;j++){
        void *obj=by_id((uint64_t)ids[j]);
        if(!obj || !cast_object(obj,rigid_tag) || !body_flag(obj,d_inside))continue;
        Pose t;water_ptrcall(d_pose,obj,0,&t);
        V p=t.pos;
        V delta={max(lo.x-p.x,max(p.x-hi.x,0)),max(lo.y-p.y,max(p.y-hi.y,0)),max(lo.z-p.z,max(p.z-hi.z,0))};
        float radius=root(dot(rows[j].half,rows[j].half));
        float reach=max(radius+h,radius*.52f+3.465f*h)+.001f;
        if(dot(delta,delta)<=reach*reach)box[8+found++]=(float)j;
    }
    box[0]=(float)found;
}
/* The free row has no event link. Reuse it for a one-tick support hint:
 * negative: no possible support, zero: script must resolve the manifold,
 * positive: all eligible contacts point to one hull shape (index + 1).
 * Never store a direct-state pointer, decide stability or change impulses here.
 * Ambiguous contacts/near-threshold rounding go through the full script. */
static float floor_hint(void *body,V up,uint64_t hull){
    uint64_t rid=0;
    void *state=0;
    water_ptrcall(d_rid,body,0,&rid);
    const void *params[1]={&rid};
    water_ptrcall(d_direct,d_server,params,&state);
    if(!state)return 0;
    int64_t count=0,one=-1;
    water_ptrcall(d_num,state,0,&count);
    Pose pose;water_ptrcall(d_pose,body,0,&pose);
    for(int64_t i=0;i<count;i++){
        V normal,point;
        const void *arg[1]={&i};
        water_ptrcall(d_normal,state,arg,&normal);
        float cos_up=dot(normal,up);
        if(cos_up<.96498f)continue;
        if(!(cos_up>.96502f))return 0;
        water_ptrcall(d_point,state,arg,&point);
        float dy=dot(sub(point,pose.pos),up);
        if(dy>-.00798f)continue;
        if(!(dy<-.00802f))return 0;
        uint64_t other=0;int64_t shape=0;
        water_ptrcall(d_other_id,state,arg,&other);
        if(other!=hull)return 0;
        water_ptrcall(d_shape,state,arg,&shape);
        if(shape<0 || shape>=16777215 || (one>=0 && shape!=one))return 0;
        one=shape;
    }
    return one<0?-1.f:(float)((int)one+1);
}
static void support_hints(float *s,const int64_t *ids,int n,uint64_t hull,int stride){
    Debris *rows=(Debris*)(s+D_HEAD);
    V up=hull_axes(s).y;
    /* The physics singleton is registered after scene class initialization. */
    if(!d_server){
        API(StringNameNewWithLatin1Chars) make_name=(API(StringNameNewWithLatin1Chars))api("string_name_new_with_latin1_chars");
        GDExtensionPtrDestructor drop_name=((API(VariantGetPtrDestructor))api("variant_get_ptr_destructor"))(GDEXTENSION_VARIANT_TYPE_STRING_NAME);
        uint64_t name;
        make_name(&name,"PhysicsServer3D",0);
        d_server=((API(GlobalGetSingleton))api("global_get_singleton"))(&name);
        drop_name(&name);
    }
    /* Use the same stride as the script even on freestanding ARMv7. */
    int start=stride==3?(int)((uint32_t)s[2]%3u):0;
    for(int j=start;j<n;j+=stride){
        Debris *r=rows+j;
        if(r->deck!=0)continue;
        r->deck_next=0;
        if(!d_hints || !d_server || !hull)continue;
        if(r->full>0 || r->locked!=0 || r->span>1.501f || r->volume>.281f){
            r->deck_next=-1;
            continue;
        }
        void *body=debris_body(ids[j]);
        if(!body || body_flag(body,d_sleep) || !supported(body)){
            r->deck_next=-1;
            continue;
        }
        V side=r->wet>0 && r->ratio>=1.f?mul(up,-1.f):up;
        r->deck_next=floor_hint(body,side,hull);
    }
}
/* Each public method returns a distinct COW array to its caller. No write to
 * the caller's argument variant and no shared scratch between worlds. */
static void call_debris(void *u,void *self,const void *const *a,GDExtensionInt argc,void *ret,GDExtensionCallError *err){
    int op=(int)(uintptr_t)u;
    err->error=GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;err->argument=0;err->expected=PACK;
    if(!d_ready || !body_flag(0,d_main) || argc!=(op==6?4:op==5?3:op) || type(a[0])!=PACK ||
       type(a[1])!=ID_ARRAY || !enough((void*)a[0],D_HEAD-1))return;
    const float *s=read_at(get_array((void*)a[0]),0);
    if(!(s[0]>=1 && s[0]<16777216.f && s[1]>0 && s[1]<=1.f &&
         s[2]>=0 && s[2]<16777216 && s[20]>=0 && s[20]<16777216))return;
    int n=(int)s[0];
    if(!enough((void*)a[0],D_HEAD+n*D_ROW-1) || !enough((void*)a[1],n-1))return;
    const int64_t *ids=id_at(id_array((void*)a[1]),0);
    if(op==5){
        if(type(a[2])!=PACK || !enough((void*)a[2],7+n))return;
        destroy(ret);copy(ret,a[2]);
        debris_query(s,ids,data_at(get_array(ret),0),n);
    }else if(op==3){
        if(type(a[2])!=PACK || !(s[21]>=0 && s[21]<=50000))return;
        int doors=(int)s[21];
        if(!enough((void*)a[2],(doors+n)*STRIDE))return;
        destroy(ret);copy(ret,a[2]);
        debris_pack(s,ids,data_at(get_array(ret),0),n,doors);
    }else if(op==4){
        if(type(a[2])!=PACK || type(a[3])!=ID_ARRAY || !enough((void*)a[2],HEADER-1))return;
        const float *packet=read_at(get_array((void*)a[2]),0);
        if(!(packet[7]>=1 && packet[7]<=MAXP && packet[8]>=0 && packet[8]<=50000 &&
             packet[54]>=0 && packet[54]<=packet[8] && packet[2]>0 && packet[2]<=.11f &&
             s[30]>=1 && s[30]<16777216.f))return;
        int count=(int)s[30];
        if(!enough((void*)a[2],HEADER+(int)packet[7]*7+(int)packet[8]*STRIDE-1) ||
           !enough((void*)a[3],count-1))return;
        const int64_t *launch=id_at(id_array((void*)a[3]),0);
        destroy(ret);copy(ret,a[0]);
        debris_apply(data_at(get_array(ret),0),ids,packet,launch,n,count);
    }else{
        destroy(ret);copy(ret,a[0]);
        float *result=data_at(get_array(ret),0);
        if(op==6){
            int64_t hull=0,stride=0;
            if(type(a[2])!=INTT || type(a[3])!=INTT)return;
            to_int(&hull,(void*)a[2]);to_int(&stride,(void*)a[3]);
            if(stride!=3 && stride!=1)return;
            debris_step(result,ids,n);
            support_hints(result,ids,n,(uint64_t)hull,(int)stride);
        }else debris_step(result,ids,n);
    }
    err->error=GDEXTENSION_CALL_OK;
}
/* Update the live slots of one opaque MultiMesh in a single script call.
 * The body and visual page remain entirely on the scene thread. */
static void draw_debris(void *u,void *self,const void *const *a,GDExtensionInt argc,void *ret,GDExtensionCallError *err){
    err->error=GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;err->argument=0;err->expected=PACK;
    if(!d_ready || !multi_tag || !d_count || !d_transform || !body_flag(0,d_main) ||
       argc!=3 || type(a[0])!=PACK || type(a[1])!=ID_ARRAY || type(a[2])!=INTT || !enough((void*)a[0],0))return;
    const float *scales=read_at(get_array((void*)a[0]),0);
    if(!(scales[0]>=1.f && scales[0]<16777216.f))return;
    int n=(int)scales[0];
    if(!enough((void*)a[1],n-1) || !enough((void*)a[0],3*n))return;
    const int64_t *ids=id_at(id_array((void*)a[1]),0);
    int64_t target=0,count=0;
    to_int(&target,(void*)a[2]);
    void *mm=by_id((uint64_t)target);
    if(!mm || !cast_object(mm,multi_tag))return;
    water_ptrcall(d_count,mm,0,&count);
    if(count<n)return;
    for(int j=0;j<n;j++){
        void *obj=by_id((uint64_t)ids[j]);
        if(!obj || !cast_object(obj,rigid_tag) || body_flag(obj,d_sleep) || !body_flag(obj,d_inside))continue;
        Pose pose;water_ptrcall(d_pose,obj,0,&pose);
        V size=from_row(scales+1+3*j);
        for(int k=0;k<3;k++){
            pose.row[k].x*=size.x;pose.row[k].y*=size.y;pose.row[k].z*=size.z;
        }
        int64_t slot=j;
        const void *params[2]={&slot,&pose};
        water_ptrcall(d_transform,mm,params,0);
    }
    err->error=GDEXTENSION_CALL_OK;
}
static void register_debris(void){
    debris_init();
    static GDExtensionPropertyInfo inputs[4]={
        {PACK,names+3,names+4,0,&empty,6},
        {ID_ARRAY,names+18,names+4,0,&empty,6},
        {PACK,names+19,names+4,0,&empty,6},
        {ID_ARRAY,names+20,names+4,0,&empty,6}
    };
    GDExtensionClassMethodArgumentMetadata meta[4]={0};
    GDExtensionPropertyInfo draw_args[3];
    draw_args[0]=inputs[0];draw_args[1]=inputs[1];
    draw_args[2]=(GDExtensionPropertyInfo){INTT,names+22,names+4,0,&empty,6};
    GDExtensionClassMethodInfo draw={.name=names+21,.call_func=draw_debris,.method_flags=49,
        .has_return_value=0,.argument_count=3,.arguments_info=draw_args,.arguments_metadata=meta};
    ((API(ClassdbRegisterExtensionClassMethod))api("classdb_register_extension_class_method"))(library,names,&draw);
    GDExtensionPropertyInfo support_args[4]={inputs[0],inputs[1],
        {INTT,names+29,names+4,0,&empty,6},{INTT,names+30,names+4,0,&empty,6}};
    GDExtensionClassMethodInfo hints={.name=names+28,.method_userdata=(void*)(uintptr_t)6,
        .call_func=call_debris,.method_flags=49,.has_return_value=1,.return_value_info=inputs,
        .argument_count=4,.arguments_info=support_args,.arguments_metadata=meta};
    ((API(ClassdbRegisterExtensionClassMethod))api("classdb_register_extension_class_method"))(library,names,&hints);
    for(int count=2;count<=5;count++){
        int name_index=count==5?23:13+count;
        GDExtensionClassMethodInfo b={.name=names+name_index,.method_userdata=(void*)(uintptr_t)count,
            .call_func=call_debris,.method_flags=49,.has_return_value=1,.return_value_info=inputs,
            .argument_count=(uint32_t)(count==5?3:count),.arguments_info=inputs,.arguments_metadata=meta};
        ((API(ClassdbRegisterExtensionClassMethod))api("classdb_register_extension_class_method"))(library,names,&b);
    }
}
