/* Parallel projection. Only a drop's owner may move the drop. When any dynamic
   collider can receive a reaction, remember its coarse list from the
   original point. Replay all such lists on one thread in particle order.
   This keeps the original addition sequence for impulse and torque. */
typedef struct {
    Drop *p;
    Solid *boxes;
    float r,dt;
    int count,reactive;
} ObstaclePass;

static void obstacle_block(void *data,uint32_t id){
    ObstaclePass *pass=(ObstaclePass*)data;
    int start=(int)id*1024;
    int stop=start+1024;
    if(stop>pass->count)stop=pass->count;
    for(int i=start;i<stop;i++){
        if(sleeping[i])continue;
        Drop *a=pass->p+i;
        int key=index_at(a->p.x+24,48)+48*(index_at(a->p.y+5,12)+12*index_at(a->p.z+7,14));
        for(int k=coarse[key];k<coarse[key+1];k++)
            project_static(a,pass->boxes,link_to[k],pass->r,pass->dt);
        if(pass->reactive)keys[i]=dyn_coarse[key];
        else for(int k=dyn_coarse[key];k>=0;k=dyn_next[k])
            project_box(a,pass->boxes+dyn_to[k],pass->r,pass->dt);
    }
}
static void obstacle_pass(Drop *p,int n,Solid *b,int reactive,float r,float dt,int workers){
    ObstaclePass pass={p,b,r,dt,n,reactive};
    water_group(obstacle_block,&pass,(n+1023)/1024,workers);
    if(reactive)for(int i=0;i<n;i++){
        if(sleeping[i])continue;
        for(int k=keys[i];k>=0;k=dyn_next[k])project_box(p+i,b+dyn_to[k],r,dt);
    }
}
