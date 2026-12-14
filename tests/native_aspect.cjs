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
 return 0;
}`;
const base=path.join(os.tmpdir(),'ln2-aspect-'+process.pid);
try{
 fs.writeFileSync(base+'.c',harness);
 cp.execFileSync((process.env.TCC || 'tcc'),['-o',base+'.exe',base+'.c'].concat(process.platform==='win32'?[]:['-lm']),{stdio:'inherit'});
 cp.execFileSync(base+'.exe',[],{stdio:'inherit'});
 console.log('PASS: native aspect flags, horizontal fill lens, both views, restoration, fresh frames, ownership gates and experimental first person.');
}finally{
 for(const ext of ['.c','.exe'])if(fs.existsSync(base+ext))fs.unlinkSync(base+ext);
}
