// Compile the actual split camera code against simulated cameras that both views share.
const fs=require('fs'),path=require('path'),os=require('os'),cp=require('child_process');
const source=fs.readFileSync(path.resolve(__dirname,'..','tools/native-build/ln2_native.c'),'utf8');
function slice(from,to){
 const start=source.indexOf(from),end=source.indexOf(to,start);
 if(start<0||end<0)throw Error('Native split helpers not found: '+from);
 return source.slice(start,end);
}
const harness=`
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <stdio.h>
#include <assert.h>
#include <math.h>
typedef void (*CameraUpdate)(void*,float);
typedef struct lua_State { long long value[4]; int count; } lua_State;
static uintptr_t second_view;
static int readable(uintptr_t p,unsigned long n){(void)n;return p!=0;}
static int luaerr(lua_State *L,const char *text){(void)L;(void)text;return -1;}
static long long numbers[8];static int pushed;
static char texts[2][400];static int said;
static void pushint(lua_State *L,long long v){(void)L;numbers[pushed++]=v;}
static void pushstr(lua_State *L,const char *s){(void)L;strcpy(texts[said++],s);}
${slice('/* Both views use the same camera actors','static uintptr_t resolve_camera_actor(')}
static uintptr_t alive;
static uintptr_t resolve_camera_actor(uint64_t *weak){return alive?(uintptr_t)*weak:0;}
static void assign(void *weak,void *actor){*(uint64_t*)weak=(uintptr_t)actor;}
${slice('static void register_split_actor(','static int split_camera_scan(').replace('((AssignWeak)(game+0xedfcc0))','assign').replace(/ typedef void \(\*AssignWeak\)[^\n]*\n/,'')}
${slice('/* One player\'s camera update','static int gameplay_view(unsigned char')}
#define F(p,o) (*(float*)((unsigned char*)(p)+(o)))
#define I(p,o) (*(int*)((unsigned char*)(p)+(o)))
static unsigned char shot[0x600],component[0x220],type[0x60],first[0x2700],second[0x2700],heap[64];
static float target[2]={0,1000};
static int isolate=1,calls;
/* What the game may do: keep where the camera is going inside the camera itself. */
static void update(void *view,float delta){
 int index=view==second;
 float share=delta*4>1?1:delta*4;
 calls++;
 F(shot,0x2d0)+=(1-F(shot,0x2d0))*share;
 F(shot,0x2e0)+=(target[index]-F(shot,0x2e0))*share;
 I(shot,0x2e4)=fabsf(target[index]-F(shot,0x2e0))>1; /* switch next to it */
 F(component,0x1d0)=F(shot,0x2e0);
 I(shot,0x310)++;                              /* identifier */
 *(void**)(shot+0x320)=heap+(index?32:16);     /* pointer */
 F(shot,0x470)=target[index];                  /* past the known properties */
 F(view,0x1a20)=F(component,0x1d0);
}
static void frame(float delta){
 if(isolate){update_split_camera(update,first,delta,0);update_split_camera(update,second,delta,1);}
 else{update(first,delta);update(second,delta);}
 watch_view(first,0);watch_view(second,1);
}
int main(void){
 alive=1;
 *(void**)(shot+0x10)=type;I(type,0x50)=0x480;*(void**)(shot+0x3b8)=component;*(void**)(shot+0x320)=heap;
 F(shot,0x2d0)=1;
 // As it was: each view is dragged towards the other one.
 isolate=0;for(int i=0;i<200;i++)frame(i&1?.03f:.008f);
 assert(F(first,0x1a20)>100 && F(second,0x1a20)<900);
 assert(view_watches[0].shakes>50 && view_watches[1].shakes>50);
 split_report(0);assert(numbers[0]==200 && numbers[1]>50 && !texts[0][0] && view_watches[0].frames==0);
 // With their own state each one reaches its own player and stays there.
 isolate=1;F(shot,0x2e0)=0;
 register_split_actor(0,(uintptr_t)shot,shot_follow);register_split_actor(0,(uintptr_t)shot,shot_follow);
 assert(split_count==1 && split_actors[0].tail==0x480);
 // The way of P2's view is made before anybody sees it, without moving P1's.
 calls=0;settle_second_view(update,second);assert(calls==30 && second_cut && F(second,0x1a20)>990 && F(shot,0x2e0)==0);
 settle_second_view(update,second);assert(calls==30);
 for(int i=0;i<200;i++)frame(i&1?.03f:.008f);
 assert(fabsf(F(first,0x1a20))<.01f && fabsf(F(second,0x1a20)-1000)<1);
 // Between updates the camera always holds P1's state.
 assert(F(shot,0x2e0)==0 && F(component,0x1d0)==0 && I(shot,0x2e4)==0 && F(shot,0x470)==0);
 pushed=said=0;split_report(0);
 assert(numbers[1]==0 && numbers[3]==0);
 assert(strstr(texts[0],"2e0") && strstr(texts[0],"2e4") && strstr(texts[0],"470") && strstr(texts[0],"3b8+1d0"));
 assert(strstr(texts[1],"310") && strstr(texts[1],"320") && !strstr(texts[0],"310") && !strstr(texts[0],"320"));
 // Pointers and identifiers go on as the game left them.
 assert(*(void**)(shot+0x320)==heap+32);
 // Something the level moves by itself reaches both.
 F(shot,0x2e0)=500;update_split_camera(update,second,0,1);assert(F(second,0x1a20)==500 && F(shot,0x2e0)==500);
 // An actor that is gone is left alone.
 alive=0;F(shot,0x2e0)=7;target[1]=9;update_split_camera(update,second,1,1);assert(F(shot,0x2e0)==9);
 return 0;
}`;
const base=path.join(os.tmpdir(),'ln2-split-'+process.pid);
try{
 fs.writeFileSync(base+'.c',harness);
 cp.execFileSync((process.env.TCC || 'tcc'),['-o',base+'.exe',base+'.c'].concat(process.platform==='win32'?[]:['-lm']),{stdio:'inherit'});
 cp.execFileSync(base+'.exe',[],{stdio:'inherit'});
 console.log('PASS: each view keeps its own camera state, first image already in place, level changes for both, pointers untouched and log measures.');
}finally{
 for(const ext of ['.c','.exe'])if(fs.existsSync(base+ext))fs.unlinkSync(base+ext);
}
