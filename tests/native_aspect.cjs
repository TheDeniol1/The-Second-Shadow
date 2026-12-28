// Compile the actual aspect override helpers against an isolated camera buffer.
const fs=require('fs'),path=require('path'),os=require('os'),cp=require('child_process');
const root=path.resolve(__dirname,'..');
const source=fs.readFileSync(path.join(root,'tools/native-build/ln2_native.c'),'utf8');
const start=source.indexOf('typedef struct { uintptr_t view,controller;');
const end=source.indexOf('static int camera_fill(',start);
if(start<0||end<0)throw Error('Native aspect helpers not found');
const harness=`
#include <stdint.h>
#include <string.h>
#include <assert.h>
#include <math.h>
static int fill_split_view=1,camera_mode=2,owned=1;
static float fill_aspect;
static int readable(uintptr_t p,unsigned long n){return p!=0;}
static int owns_second(void){return owned;}
typedef unsigned long DWORD;
typedef struct lua_State { double value[12]; int count; } lua_State;
static DWORD ticks=1000,game_thread;
static DWORD GetTickCount(void){return ticks;}
static DWORD GetCurrentThreadId(void){return 1;}
static int gettop(lua_State *L){return L->count;}
static long long toint(lua_State *L,int i,int *ok){*ok=i<=L->count;return *ok?(long long)L->value[i-1]:0;}
static double tonum(lua_State *L,int i,int *ok){*ok=i<=L->count;return *ok?L->value[i-1]:0;}
static int pushed=-1;
static void pushbool(lua_State *L,int v){(void)L;pushed=v;}
static int counts[2],counted;
static void pushint(lua_State *L,long long v){(void)L;counts[counted++&1]=(int)v;}
static int luaerr(lua_State *L,const char *text){(void)L;(void)text;return -1;}
static uintptr_t viewport_address;
${source.slice(start,end)}
int main(void){
 unsigned char view[0x1b00]={0},second[0x1b00]={0},controller[0x300]={0},other[0x300]={0};
 *(uintptr_t*)(controller+0x2b0)=(uintptr_t)view;
 *(uintptr_t*)(view+0x218)=(uintptr_t)controller;
 *(uintptr_t*)(other+0x2b0)=(uintptr_t)second;
 *(uintptr_t*)(second+0x218)=(uintptr_t)other;
 view[0x1a50]=0xad;second[0x1a50]=0x7b;
 apply_aspect(view,0);apply_aspect(second,1);
 assert(view[0x1a50]==0xac && second[0x1a50]==0x7a);
 restore_aspect(&aspect_overrides[0]);restore_aspect(&aspect_overrides[1]);
 assert(view[0x1a50]==0xad && second[0x1a50]==0x7b);
 view[0x1a50]=0xac;apply_aspect(view,0);restore_aspect(&aspect_overrides[0]);
 assert(view[0x1a50]==0xac);
 view[0x1a50]=1;apply_aspect(view,0);
 *(float*)(view+0x1a10)=2;view[0x1a50]=0x44;
 restore_aspect(&aspect_overrides[0]);assert(view[0x1a50]==0x44);
 view[0x1a50]=1;apply_aspect(view,0);*(uintptr_t*)(controller+0x2b0)=0;
 restore_aspect(&aspect_overrides[0]);assert(view[0x1a50]==0);
 view[0x1a50]=1;camera_mode=1;apply_aspect(view,0);assert(view[0x1a50]==1);
 camera_mode=2;fill_split_view=0;apply_aspect(view,0);assert(view[0x1a50]==1);
 fill_split_view=1;owned=0;apply_aspect(view,0);assert(view[0x1a50]==1);
 // Horizontal split fill: a 32:9 view keeps the 16:9 vertical field by widening the lens.
 owned=1;*(uintptr_t*)(controller+0x2b0)=(uintptr_t)view;*(float*)(view+0x1a10)=3;
 view[0x1a50]=1;*(float*)(view+0x1a4c)=16.f/9;*(float*)(view+0x1a38)=60;fill_aspect=32.f/9;
 apply_aspect(view,0);
 float wide=*(float*)(view+0x1a38),expect=(float)(2*atan(2*tan(30*0.017453292519943295))*57.29577951308232);
 assert(view[0x1a50]==0 && fabsf(wide-expect)<.01f && wide>98 && wide<99);
 restore_aspect(&aspect_overrides[0]);
 assert(view[0x1a50]==1 && *(float*)(view+0x1a38)==60);
 // The game moved the lens itself this frame: never overwrite it with the saved value.
 apply_aspect(view,0);*(float*)(view+0x1a38)=45;restore_aspect(&aspect_overrides[0]);
 assert(*(float*)(view+0x1a38)==45);
 // Vertical split (taller than authored) and already unconstrained views keep their lens.
 fill_aspect=8.f/9;*(float*)(view+0x1a38)=60;view[0x1a50]=1;apply_aspect(view,0);
 assert(*(float*)(view+0x1a38)==60);restore_aspect(&aspect_overrides[0]);
 fill_aspect=32.f/9;view[0x1a50]=0;apply_aspect(view,0);
 assert(*(float*)(view+0x1a38)==60);restore_aspect(&aspect_overrides[0]);
 // Experimental first person: only the chosen view, only in split mode, POV and lens replaced.
 float pov[7]={1,2,3,-5,90,0,85};
 memcpy(first_person_pov[1],pov,sizeof(pov));first_person_on[1]=1;
 *(float*)(second+0x1a20)=7;*(float*)(second+0x1a38)=60;*(float*)(view+0x1a20)=7;
 camera_mode=1;apply_first_person(second,1);assert(*(float*)(second+0x1a20)==7);
 camera_mode=2;apply_first_person(second,1);apply_first_person(view,0);
 assert(*(float*)(second+0x1a20)==1 && *(float*)(second+0x1a30)==90 && *(float*)(second+0x1a38)==85);
 assert(*(float*)(view+0x1a20)==7);
 // Dynamic split: lens, turn and offset on the displayed POV, taken back before the next update.
 float *shown=(float*)(view+0x1a20);
 for(int i=0;i<6;i++)shown[i]=(float)(i+1);
 shown[6]=60;
 lua_State aim={{0,.575,0,10,100,0,-50},7};
 assert(split_aim(&aim)==0);apply_split_aim(view,0);
 float lens=(float)(2*atan(.575*tan(30*0.017453292519943295))*57.29577951308232);
 assert(shown[0]==101 && shown[1]==2 && shown[2]==-47 && shown[3]==4 && shown[4]==15 && fabsf(shown[6]-lens)<.01f);
 restore_split_aim(0);assert(shown[0]==1 && shown[2]==3 && shown[4]==5 && shown[6]==60);
 apply_split_aim(view,0);shown[0]=9;restore_split_aim(0);assert(shown[0]==9);
 shown[6]=60;ticks+=501;apply_split_aim(view,0);assert(shown[6]==60 && shown[0]==9);
 // The turn and the offset travel over the next frames; the lens keeps up with the line.
 split_aim(&aim);
 lua_State next={{0,.6,0,20,0,0,-50},7};
 assert(split_aim(&next)==0 && split_aims[0].yaw==10);
 ease_split_aim(0,.016f);
 assert(split_aims[0].factor>.5f && split_aims[0].factor<.7f && split_aims[0].yaw>12 && split_aims[0].yaw<14 && split_aims[0].offset[0]<75 && split_aims[0].offset[0]>60);
 ease_split_aim(0,0);assert(split_aims[0].yaw<14);
 for(int i=0;i<60;i++)ease_split_aim(0,.016f);
 assert(fabsf(split_aims[0].yaw-20)<.01f && fabsf(split_aims[0].offset[0])<.01f && split_aims[0].offset[2]==-50);
 split_aim(&aim);camera_mode=1;apply_split_aim(view,0);assert(shown[6]==60);camera_mode=2;
 lua_State off={{0},1};split_aim(&off);apply_split_aim(view,0);assert(shown[6]==60);
 lua_State wrong={{0,.575,0,80,0,0,0},7};assert(split_aim(&wrong)==-1 && split_aims[0].factor==0);
 // Dynamic split: rectangles are written only over the engine's own values.
 float rows[10][8]={{1,1,0,0},{1,.5f,0,0,1,.5f,0,.5f},{.5f,1,0,0,.5f,1,.5f,0}};
 struct { void *data; int num,max; } layouts[10],info;
 for(int i=0;i<10;i++){layouts[i].data=rows[i];layouts[i].num=layouts[i].max=i==0?1:2;}
 info.data=layouts;info.num=info.max=10; // this game: rows and columns for three and four players too
 unsigned char viewport[0x100]={0};memcpy(viewport+0x58,&info,16);
 // The address does not fit a double exactly on every system: read it from the harness.
 viewport_address=(uintptr_t)viewport;
 lua_State place={{(double)viewport_address,1,.75,1,0,0,.25,1,.75,0},10};
 assert((uintptr_t)place.value[0]==viewport_address);
 assert(split_rect(&place)==1 && pushed==1 && rows[2][0]==.75f && rows[2][6]==.75f && rows[1][0]==1);
 // Afterwards the line moves with the rendered frames, once per frame, and the lens with it.
 lua_State half={{(double)viewport_address,1,.5,1,0,0,.5,1,.5,0},10};
 lua_State wide_lens={{0,.75,0,0,0,0,0},7},narrow={{0,.5,0,0,0,0,0},7};
 split_aims[0].factor=0;split_aim(&wide_lens);split_rect(&half);split_aim(&narrow);
 assert(rows[2][0]==.75f);
 ease_split_aim(0,.016f);
 float moved=rows[2][0];assert(moved<.75f && moved>.5f && fabsf(split_aims[0].factor-moved)<1e-6f);
 assert(fabsf(rows[2][0]+rows[2][4]-1)<1e-6f && fabsf(rows[2][6]-moved)<1e-6f);
 ease_split_aim(1,.016f);assert(rows[2][0]==moved);
 ease_split_aim(0,.016f);assert(rows[2][0]<moved);
 for(int i=0;i<40;i++)ease_split_aim(0,.016f);
 assert(rows[2][0]==.5f && split_aims[0].factor==.5f);
 lua_State back={{(double)viewport_address},1};
 split_rect(&back);assert(rows[2][0]==.5f && rows[2][6]==.5f);
 place.value[1]=0;rows[1][1]=.7f;assert(split_rect(&place)==3 && pushed==0 && counts[0]==10 && counts[1]==2 && rows[1][1]==.7f);
 place.value[1]=1;info.num=2;memcpy(viewport+0x58,&info,16);split_rect(&place);assert(pushed==0);
 place.value[2]=0;assert(split_rect(&place)==-1);
 return 0;
}`;
const base=path.join(os.tmpdir(),'ln2-aspect-'+process.pid);
try{
 fs.writeFileSync(base+'.c',harness);
 cp.execFileSync((process.env.TCC || 'tcc'),['-o',base+'.exe',base+'.c'].concat(process.platform==='win32'?[]:['-lm']),{stdio:'inherit'});
 cp.execFileSync(base+'.exe',[],{stdio:'inherit'});
 console.log('PASS: native aspect flags, horizontal fill lens, both views, restoration, fresh frames, ownership gates, experimental first person and dynamic split.');
}finally{
 for(const ext of ['.c','.exe'])if(fs.existsSync(base+ext))fs.unlinkSync(base+ext);
}
