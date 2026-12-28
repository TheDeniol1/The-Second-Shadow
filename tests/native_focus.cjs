// Compile the actual shared focus code against isolated view, pawn and camera volume buffers.
const fs=require('fs'),path=require('path'),os=require('os'),cp=require('child_process');
const source=fs.readFileSync(path.resolve(__dirname,'..','tools/native-build/ln2_native.c'),'utf8');
function slice(from,to){
 const start=source.indexOf(from),end=source.indexOf(to,start);
 if(start<0||end<0)throw Error('Native focus helpers not found: '+from);
 return source.slice(start,end);
}
const harness=`
#include <stdint.h>
#include <string.h>
#include <assert.h>
#include <math.h>
typedef unsigned long DWORD;
typedef struct lua_State { double value[12]; int count; } lua_State;
static DWORD ticks=1000,game_thread=1;
static int owned=1,camera_mode=1,gameplay=1;
static uintptr_t primary_pawn,dollhouse_class;
static int readable(uintptr_t p,unsigned long n){(void)n;return p!=0;}
static int owns_second(void){return owned;}
static int gameplay_view(unsigned char *view){(void)view;return gameplay;}
static uintptr_t resolve_camera_actor(uint64_t *weak){return (uintptr_t)*weak;}
static DWORD GetTickCount(void){return ticks;}
static DWORD GetCurrentThreadId(void){return 1;}
static double tonum(lua_State *L,int i,int *ok){*ok=i<=L->count;return *ok?L->value[i-1]:0;}
static long long pushed;
static void pushint(lua_State *L,long long v){(void)L;pushed=v;}
static int luaerr(lua_State *L,const char *text){(void)L;(void)text;return -1;}
${slice('static float ease_share(','/* The dividing line, as Lua')}
${slice('/* Shared focus, the way','static int camera_tracks(unsigned char')}
${slice('/* camera_focus(weight','static int use_item(')}
static unsigned char view[0x2800],pawn[0x200],root[0x200],actor[0x300],volume[0x420],second_actor[0x300],second_volume[0x420];
static unsigned char follow[0x60],blend[0x60],other[0x60],base[8];
static uint64_t list[2];
static float *place=(float*)(root+0x1d0);
static void shot(unsigned char *a,unsigned char *v,unsigned char *type,float x,float y,float z,float yaw,float ex,float ey,float ez){
 *(uintptr_t*)(a+0x10)=(uintptr_t)type;*(uintptr_t*)(a+0x218)=(uintptr_t)v;
 float *q=(float*)(v+0x1c0),*t=(float*)(v+0x1d0),*s=(float*)(v+0x1e0),*e=(float*)(v+0x3f8);
 q[0]=q[1]=0;q[2]=sinf(yaw/2);q[3]=cosf(yaw/2);t[0]=x;t[1]=y;t[2]=z;s[0]=2;s[1]=s[2]=1;e[0]=ex/2;e[1]=ey;e[2]=ez;
}
static int focus(double weight,double limit,double x,double y,double z){
 lua_State L={{weight,limit,place[0],place[1],place[2],x,y,z},8};
 return camera_focus(&L);
}
static float seen[3];
static void frame(float delta){
 feed_focus(view,delta);memcpy(seen,place,sizeof(seen));take_back_focus();
}
static int near(float a,float b){return fabsf(a-b)<.6f;}
int main(void){
 primary_pawn=(uintptr_t)pawn;dollhouse_class=(uintptr_t)follow;
 *(uintptr_t*)(pawn+0x130)=(uintptr_t)root;
 *(uintptr_t*)(follow+0x40)=*(uintptr_t*)(blend+0x40)=(uintptr_t)base;
 list[0]=(uint64_t)(uintptr_t)actor;list[1]=(uint64_t)(uintptr_t)second_actor;
 *(uintptr_t*)(view+0x26d8)=(uintptr_t)list;*(int*)(view+0x26e0)=1;
 shot(actor,volume,follow,0,0,0,0,1000,300,200);
 place[0]=100;place[1]=0;place[2]=50;place[3]=7;
 // In the middle of a wide shot: the game sees the midpoint, and only during its own update.
 assert(focus(.5,1100,500,100,50)==1 && pushed==0);
 frame(.016f);assert(seen[0]>150 && seen[0]<200 && place[0]==100 && place[1]==0 && place[2]==50 && place[3]==7);
 for(int i=0;i<60;i++)frame(.016f);
 assert(near(seen[0],300) && near(seen[1],50) && near(seen[2],50) && place[0]==100);
 focus(.5,1100,500,100,50);assert(pushed==206);
 // It never leaves the shot: 1000 cm to each side here.
 focus(.5,1100,2100,1000,50);
 for(int i=0;i<60;i++)frame(.016f);
 assert(near(seen[0],1000) && near(seen[1],300));
 // A limit shortens it without changing its direction.
 focus(.5,250,900,0,50);for(int i=0;i<60;i++)frame(.016f);
 assert(near(seen[0],350));
 // P1 past the edge of the shot: the focus does not go further out, but may come back in.
 place[0]=1200;focus(.5,1100,2000,0,50);for(int i=0;i<60;i++)frame(.016f);assert(near(seen[0],1200));
 focus(.5,1100,200,0,50);for(int i=0;i<60;i++)frame(.016f);assert(near(seen[0],700));
 // A turned volume: long side along Y.
 shot(actor,volume,follow,0,0,0,1.5707963f,1000,300,200);
 place[0]=0;focus(.5,1100,1600,1200,50);for(int i=0;i<60;i++)frame(.016f);
 assert(near(seen[0],300) && near(seen[1],600));
 // Between two shots, the one that lets it go further decides; unknown actors are ignored.
 *(int*)(view+0x26e0)=2;shot(second_actor,second_volume,blend,0,0,0,0,900,900,200);
 for(int i=0;i<60;i++)frame(.016f);assert(near(seen[0],800) && near(seen[1],600));
 *(uintptr_t*)(second_actor+0x10)=(uintptr_t)other;
 for(int i=0;i<60;i++)frame(.016f);assert(near(seen[0],300));
 // The editable volume of the shot wins over the plain one.
 *(uintptr_t*)(second_actor+0x10)=(uintptr_t)blend;*(uintptr_t*)(actor+0x220)=(uintptr_t)second_volume;*(int*)(view+0x26e0)=1;
 for(int i=0;i<60;i++)frame(.016f);assert(near(seen[0],800));
 *(uintptr_t*)(actor+0x220)=0;
 // A paused game does not move it, and it comes back to P1 when Lua stops asking.
 float kept=seen[0];focus(0,1100,1600,1200,50);frame(0);assert(seen[0]==kept);
 focus(.5,1100,1600,1200,50);ticks+=301;for(int i=0;i<60;i++)frame(.016f);
 assert(seen[0]==0 && length3(focus_delta)==0);
 // The game moving P1 during its update keeps that movement.
 focus(.5,1100,400,0,50);feed_focus(view,.2f);assert(near(place[0],200));place[0]+=10;take_back_focus();assert(near(place[0],10));
 place[0]=0;take_back_focus();assert(place[0]==0);
 // Scenes, split halves, a lost P2 and a position that does not match leave P1 alone.
 gameplay=0;frame(.2f);assert(seen[0]==0 && length3(focus_delta)==0);gameplay=1;
 camera_mode=2;frame(.2f);assert(seen[0]==0);camera_mode=1;
 owned=0;frame(.2f);assert(seen[0]==0);owned=1;
 view[0x1a54]=1;frame(.2f);assert(seen[0]==0);view[0x1a54]=0;
 place[0]=900;frame(.2f);assert(seen[0]==900);place[0]=0;
 frame(.2f);assert(near(seen[0],200));
 assert(focus(.6,1100,0,0,0)==-1 && focus(.5,-1,0,0,0)==-1 && focus(.5,1100,NAN,0,0)==-1);
 return 0;
}`;
const base=path.join(os.tmpdir(),'ln2-focus-'+process.pid);
try{
 fs.writeFileSync(base+'.c',harness);
 cp.execFileSync((process.env.TCC || 'tcc'),['-o',base+'.exe',base+'.c'].concat(process.platform==='win32'?[]:['-lm']),{stdio:'inherit'});
 cp.execFileSync(base+'.exe',[],{stdio:'inherit'});
 console.log('PASS: shared focus midpoint, shot limits, turned and blended volumes, pause, expiry, restoration and ownership gates.');
}finally{
 for(const ext of ['.c','.exe'])if(fs.existsSync(base+ext))fs.unlinkSync(base+ext);
}
