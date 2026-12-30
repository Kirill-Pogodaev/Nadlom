/* A nested native group uses the engine's existing pool. Its wait yields the
 * calling Godot worker to runnable tasks. No threads are created here. */
static API(WorkerThreadPoolAddNativeGroupTask) water_add_group;
static API(ObjectMethodBindPtrcall) water_ptrcall;
static GDExtensionObjectPtr water_pool;
static GDExtensionMethodBindPtr water_wait_group;
static uint64_t water_label;
static int water_label_ready;

/* Counters belong to the single outer solve. Children touch only the
 * per-dispatch participant counter, once after their last useful block. */
#define SEVER_WATER_METRICS 1
static GDExtensionObjectPtr water_time;
static GDExtensionMethodBindPtr water_read_ticks;
static uint32_t water_last_width,water_pair_width,water_passes,water_pair_us;
static inline uint32_t water_ticks(void){
    uint64_t ticks=0;
    if(water_time && water_read_ticks && water_ptrcall)
        water_ptrcall(water_read_ticks,water_time,0,&ticks);
    return (uint32_t)ticks;
}
static inline uint32_t water_pair_begin(void){
    water_last_width=1;
    return water_ticks();
}
static inline void water_pair_end(uint32_t begin){
    water_pair_us+=water_ticks()-begin;
    water_pair_width+=water_last_width;
    water_passes++;
}

static void water_pool_init(void) {
    API(StringNameNewWithLatin1Chars) make_name=(API(StringNameNewWithLatin1Chars))api("string_name_new_with_latin1_chars");
    API(VariantGetPtrDestructor) destructor=(API(VariantGetPtrDestructor))api("variant_get_ptr_destructor");
    GDExtensionPtrDestructor drop_name=destructor(GDEXTENSION_VARIANT_TYPE_STRING_NAME);
    uint64_t cls,method;
    make_name(&cls,"WorkerThreadPool",0);
    make_name(&method,"wait_for_group_task_completion",0);
    water_add_group=(API(WorkerThreadPoolAddNativeGroupTask))api("worker_thread_pool_add_native_group_task");
    water_ptrcall=(API(ObjectMethodBindPtrcall))api("object_method_bind_ptrcall");
    water_pool=((API(GlobalGetSingleton))api("global_get_singleton"))(&cls);
    /* Godot 4.8 extension_api.json: void wait_for_group_task_completion(int). */
    water_wait_group=((API(ClassdbGetMethodBind))api("classdb_get_method_bind"))(&cls,&method,1286410249);
    drop_name(&cls);
    drop_name(&method);
    make_name(&cls,"Time",0);
    make_name(&method,"get_ticks_usec",0);
    water_time=((API(GlobalGetSingleton))api("global_get_singleton"))(&cls);
    /* Godot 4.8 extension_api.json, Time.get_ticks_usec() const. */
    water_read_ticks=((API(ClassdbGetMethodBind))api("classdb_get_method_bind"))(&cls,&method,3905245786u);
    drop_name(&cls);
    drop_name(&method);
    ((API(StringNewWithLatin1Chars))api("string_new_with_latin1_chars"))(&water_label,"SeverWaterPairs");
    water_label_ready=1;
}
static void water_pool_shutdown(void) {
    if(water_label_ready){
        ((API(VariantGetPtrDestructor))api("variant_get_ptr_destructor"))(GDEXTENSION_VARIANT_TYPE_STRING)(&water_label);
        water_label_ready=0;
    }
    water_pool=0;
    water_time=0;
    water_read_ticks=0;
}
/* The calling Godot worker also executes blocks. Without participation
 * a three-worker pool can leave only two threads for the nested group.
 * One relaxed fetch per block, no atomics in particle loops. The group
 * completion barrier keeps all writes visible and the stack context live. */
#if defined(__GNUC__) || defined(__clang__)
typedef struct {
    GDExtensionWorkerThreadPoolGroupTask fn;
    void *payload;
    uint32_t limit,cursor,participants;
} BlockDispatch;
static void drain_blocks(void *raw,uint32_t unused){
    (void)unused;
    BlockDispatch *d=(BlockDispatch*)raw;
    int worked=0;
    for(;;){
        uint32_t index=__atomic_fetch_add(&d->cursor,1,__ATOMIC_RELAXED);
        if(index>=d->limit)break;
        worked=1;
        d->fn(d->payload,index);
    }
    /* A callback drains until exhaustion. It cannot run another useful
     * callback for this group after exhausting the shared cursor. */
    if(worked)__atomic_fetch_add(&d->participants,1,__ATOMIC_RELAXED);
}
#endif
static void water_group(GDExtensionWorkerThreadPoolGroupTask fn,void *context,int elements,int workers) {
    if(workers>1 && elements>1 && water_pool && water_wait_group && water_ptrcall && water_add_group){
        if(workers>elements)workers=elements;
#if defined(__GNUC__) || defined(__clang__)
        BlockDispatch dispatch={fn,context,(uint32_t)elements,0,0};
        int64_t group=water_add_group(water_pool,drain_blocks,&dispatch,workers-1,workers-1,1,&water_label);
        if(group>=0)drain_blocks(&dispatch,0);
#else
        int64_t group=water_add_group(water_pool,fn,context,elements,workers,1,&water_label);
#endif
        if(group>=0){
            const GDExtensionConstTypePtr argv[1]={&group};
            water_ptrcall(water_wait_group,water_pool,argv,0);
#if defined(__GNUC__) || defined(__clang__)
            water_last_width=__atomic_load_n(&dispatch.participants,__ATOMIC_RELAXED);
#else
            water_last_width=0; /* The alternate dispatcher has no counter. */
#endif
            return;
        }
    }
    for(int i=0;i<elements;i++)fn(context,(uint32_t)i);
}
