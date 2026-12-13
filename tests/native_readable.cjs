// Compile the adapter's readable() against a fake VirtualQuery: the game
// thread reuses recent regions instead of asking Windows every time.
const fs=require('fs'),path=require('path'),os=require('os'),cp=require('child_process');
const root=path.resolve(__dirname,'..');
const source=fs.readFileSync(path.join(root,'tools/native-build/ln2_native.c'),'utf8');
const start=source.indexOf('/* Readable memory check.');
const end=source.indexOf('static int identity(',start);
if(start<0||end<0)throw Error('Native readable helper not found');
const harness=`
#include <stdint.h>
#include <string.h>
#include <assert.h>
#include <stddef.h>
typedef unsigned long DWORD;
typedef struct { void *BaseAddress; size_t RegionSize; DWORD State,Protect; } MEMORY_BASIC_INFORMATION;
enum { MEM_COMMIT=0x1000, PAGE_NOACCESS=1, PAGE_GUARD=0x100 };
static DWORD ticks,thread=7,calls;
static uintptr_t region_base=0x100000,region_size=0x10000;
static DWORD GetTickCount(void){return ticks;}
static DWORD GetCurrentThreadId(void){return thread;}
static size_t VirtualQuery(const void *p,MEMORY_BASIC_INFORMATION *m,size_t n){
 calls++;
 uintptr_t a=(uintptr_t)p;
 if(a<region_base || a>=region_base+region_size)return 0;
 m->BaseAddress=(void*)region_base;m->RegionSize=region_size;m->State=MEM_COMMIT;m->Protect=4;
 return n;
}
static DWORD game_thread;
typedef struct { void *ExceptionList,*StackBase,*StackLimit; } NT_TIB;
static NT_TIB fake_tib;
static void *NtCurrentTeb(void){return &fake_tib;}
${source.slice(start,end)}
int main(void){
 assert(!readable(0x10,8) && calls==0);
 assert(readable(0x100010,8) && calls==1);          /* other thread before binding: asks */
 assert(readable(0x100010,8) && calls==2);
 game_thread=7;
 assert(readable(0x100010,8) && calls==3);          /* first game-thread check asks */
 assert(readable(0x108000,0x100) && calls==3);      /* same region: cached */
 assert(!readable(0x10fff0,0x100) && calls==4);     /* crosses the end: never cached as readable */
 assert(!readable(0x200000,8) && calls==5);         /* outside: asks and refuses */
 ticks=readable_ttl_ms;
 assert(readable(0x100010,8) && calls==6);          /* stale entry asks again */
 thread=9;
 assert(readable(0x100010,8) && calls==7);          /* other threads never use the cache */
 thread=7;readable_forget();
 assert(readable(0x100010,8) && calls==8);          /* a new binding forgets regions */
 /* Many regions at once (the School): each block keeps its own entry. */
 region_base=0x10000000;region_size=0x1000000;
 for(int i=0;i<64;i++)readable(region_base+(uintptr_t)i*0x10000+8,8);
 DWORD before=calls;
 for(int round=0;round<4;round++)
  for(int i=0;i<64;i++)assert(readable(region_base+(uintptr_t)i*0x10000+8,8));
 assert(calls==before);                             /* no thrashing between 64 regions */
 /* The game thread's own stack, above the caller: no system call. */
 char frame[64];
 fake_tib.StackBase=frame+sizeof(frame);
 before=calls;
 assert(readable((uintptr_t)frame,32) && calls==before);
 assert(!readable((uintptr_t)frame+32,64) || calls==before+1);   /* past the base: asks Windows */
 thread=9;before=calls;
 readable((uintptr_t)frame,32);
 assert(calls==before+1);                           /* other threads always ask */
 return 0;
}`;
const base=path.join(os.tmpdir(),'ln2-readable-'+process.pid);
const exe=base+(process.platform==='win32'?'.exe':'');
const compiler=process.platform==='win32'?path.join(root,'tools/native-build/tcc/tcc.exe'):(process.env.CC||'cc');
try{
 fs.writeFileSync(base+'.c',harness);
 cp.execFileSync(compiler,['-o',exe,base+'.c'],{stdio:'inherit'});
 cp.execFileSync(exe,[],{stdio:'inherit'});
 console.log('PASS: native readable() reuses recent regions per block on the game thread only, trusts its own stack, expires entries and refuses ranges past a region.');
}finally{
 for(const file of [base+'.c',exe])if(fs.existsSync(file))fs.unlinkSync(file);
}
