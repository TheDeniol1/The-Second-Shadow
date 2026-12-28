/* Fixed Helios input adapter and targeted Blueprint interactions.
 * Loaded by Lua on the game thread; all effects use original game functions.
 * The compiled adapter supports only the installed executable/runtime build. */
#include <windows.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <stdio.h>
#include "lua-rvas.h"
#include "runtime-identity.h"
typedef struct lua_State lua_State;
typedef int (*LuaFn)(lua_State*);
static int (*gettop)(lua_State*);
static long long (*toint)(lua_State*,int,int*);
static double (*tonum)(lua_State*,int,int*);
static void (*pushbool)(lua_State*,int);
static void (*pushint)(lua_State*,long long);
static const char* (*pushstr)(lua_State*,const char*);
static void (*pushfn)(lua_State*,LuaFn,int);
static void (*newtable)(lua_State*,int,int);
static void (*setfield)(lua_State*,int,const char*);
static int (*luaerr)(lua_State*,const char*,...);
static unsigned char *game;
static uintptr_t owner,player,pawn,primary,primary_pawn;
static DWORD game_thread;
static void clear_school_escort(void);
/* XInput's fixed Windows ABI. TinyCC's SDK does not ship xinput.h. */
typedef struct {
 DWORD packet;
 WORD buttons;
 BYTE left_trigger, right_trigger;
 SHORT left_x, left_y, right_x, right_y;
} GamepadState;
typedef DWORD (WINAPI *GetGamepadState)(DWORD, GamepadState*);

static int read_gamepad(lua_State *L){
 static GetGamepadState get_state;
 static int initialized;
 int valid=0;
 long long slot=toint(L,1,&valid);
 if(!valid || slot<0 || slot>3)return luaerr(L,"Expected XInput slot from zero to three");
 if(!initialized){
  initialized=1;
  /* Helios imports XInput 1.3. Reuse that instance for Steam Input emulation. */
  HMODULE module=GetModuleHandleW(L"xinput1_3.dll");
  if(!module)module=LoadLibraryExW(L"xinput1_4.dll",NULL,0x00000800); /* System32 only. */
  if(!module)module=LoadLibraryExW(L"xinput9_1_0.dll",NULL,0x00000800);
  if(module)get_state=(GetGamepadState)GetProcAddress(module,"XInputGetState");
 }
 GamepadState state;
 if(!get_state || get_state((DWORD)slot,&state)!=ERROR_SUCCESS)return 0;
 pushint(L,state.left_x);pushint(L,state.left_y);
 pushint(L,state.buttons);pushint(L,state.left_trigger);pushint(L,state.right_trigger);
 pushint(L,state.right_x);pushint(L,state.right_y);
 return 7;
}
/* Readable memory check. VirtualQuery is a system call, and the player
 * lookup hook checks frames and pawns thousands of times a second in busy
 * rooms (School: heavy stutter with P2 events on). On the game thread:
 * - the script frames and their locals live on the thread's own stack, above
 *   the caller's frame and below the stack base: that range is always
 *   committed, so it needs no system call;
 * - other addresses reuse the committed region seen for their 64 KB block a
 *   short time ago. With only eight shared entries the School's many objects
 *   evicted each other and almost every check asked Windows again.
 * Memory the running scripts point at does not leave a committed region that
 * fast. Other threads always ask Windows. */
enum { readable_slots=1024, readable_block_shift=16, readable_ttl_ms=100 };
typedef struct { uintptr_t base,end; DWORD tick; } ReadableRegion;
static ReadableRegion readable_cache[readable_slots];
static unsigned int readable_queries;
static uintptr_t readable_stack_base(void){
 return (uintptr_t)((NT_TIB*)NtCurrentTeb())->StackBase;
}
static int readable(uintptr_t p,size_t size){
 if(p<=0x10000 || p+size<p)return 0;
 int cached=game_thread && GetCurrentThreadId()==game_thread;
 DWORD now=0;
 ReadableRegion *slot=NULL;
 if(cached){
  uintptr_t here=(uintptr_t)&now,top=readable_stack_base();
  if(p>=here && top && p+size<=top)return 1;
  now=GetTickCount();
  slot=&readable_cache[(p>>readable_block_shift)%readable_slots];
  if(slot->end && p>=slot->base && p+size<=slot->end && now-slot->tick<readable_ttl_ms)return 1;
 }
 MEMORY_BASIC_INFORMATION m;
 readable_queries++;
 if(!VirtualQuery((void*)p,&m,sizeof(m)) || m.State!=MEM_COMMIT || (m.Protect&(PAGE_NOACCESS|PAGE_GUARD)))return 0;
 uintptr_t base=(uintptr_t)m.BaseAddress,end=base+m.RegionSize;
 if(p+size>end)return 0;
 if(slot){slot->base=base;slot->end=end;slot->tick=now;}
 return 1;
}
static void readable_forget(void){memset(readable_cache,0,sizeof(readable_cache));}
static int identity(unsigned char *base,unsigned long timestamp,unsigned long image_size){
 if(!base || !readable((uintptr_t)base,4096) || *(unsigned short*)base!=0x5a4d)return 0;
 unsigned long off=*(unsigned long*)(base+60);
 if(off>3500 || *(unsigned long*)(base+off)!=0x4550)return 0;
 return *(unsigned long*)(base+off+8)==timestamp && *(unsigned long*)(base+off+24+56)==image_size;
}
static int owns_second(void){
 if(!owner || owner==primary || !readable(owner,0x640) || !readable(player,0xc0)
  || !readable(pawn,0x680) || pawn==primary_pawn
  || *(uintptr_t*)(owner+0x290)!=player || *(int*)(player+0xb8)!=1
  || *(uintptr_t*)(owner+0x248)!=pawn || *(uintptr_t*)(pawn+0x250)!=owner)return 0;
 return 1;
}
static int checked(lua_State *L){
 if(GetCurrentThreadId()!=game_thread)return luaerr(L,"P2 native input must run on its bound game thread");
 if(!owns_second())
  return luaerr(L,"P2 native input ownership changed; bind the replacement pawn first");
 typedef void* (*ResolveWeak)(void*);
 void *board=((ResolveWeak)(game+0xee2420))((void*)(owner+0x634));
 if(!board || board!=(void*)*(uintptr_t*)(pawn+0x670))
  return luaerr(L,"P2 native input is not linked to its own chalkboard");
 return 1;
}
static unsigned int lookup_calls;
/* Windows memory checks and player lookups since the last call. */
static int readable_stats(lua_State *L){pushint(L,readable_queries);pushint(L,lookup_calls);readable_queries=lookup_calls=0;return 2;}
static int bind_owner(lua_State *L){
 int valid=0;
 uintptr_t values[5];
 for(int i=0;i<5;i++){values[i]=(uintptr_t)toint(L,i+1,&valid);if(!valid)return luaerr(L,"Expected five object addresses");}
 if(owner!=values[0] || pawn!=values[2] || primary_pawn!=values[4])clear_school_escort();
 readable_forget();
 owner=values[0];player=values[1];pawn=values[2];primary=values[3];primary_pawn=values[4];
 game_thread=GetCurrentThreadId();checked(L);pushbool(L,1);return 1;
}
static int slide_ready;
static int crouch(lua_State *L){
 checked(L);int valid=0;double value=tonum(L,1,&valid);
 if(!valid || !(value>=0.0 && value<=1.0))return luaerr(L,"Crouch amount must be between zero and one");
 typedef void (*Axis)(void*,float);
 ((Axis)(game+0xae0510))((void*)owner,(float)value);
 /* Helios binds the crouch button twice: AxisSneak (crouch) and ActionSlide,
  * an axis that writes /FlowControl:Slide. Sprint + slide axis is the slide. */
 if(slide_ready)((Axis)(game+0xae0460))((void*)owner,(float)value);
 pushbool(L,1);return 1;
}
static int six_crouch(lua_State *L){
 if(GetCurrentThreadId()!=game_thread)return luaerr(L,"Six input must run on the bound game thread");
 int valid=0;
 uintptr_t six=(uintptr_t)toint(L,1,&valid);
 if(!valid)return luaerr(L,"Expected Six's pawn address");
 uintptr_t animator=(uintptr_t)toint(L,2,&valid);
 if(!valid)return luaerr(L,"Expected Six's animator address");
 long long held=toint(L,3,&valid);
 if(!valid || (held!=0 && held!=1))return luaerr(L,"Expected a crouch button state");
 /* A release can accompany a controller replacement. Verify the old Six and
  * her animator before clearing input, even if the spare local pawn is gone. */
 if((held && !owns_second()) || six==pawn || six==primary_pawn
  || !readable(six,0x678) || !readable(animator,0x100) || *(uintptr_t*)(animator+0xf8)!=six){
  pushbool(L,0);return 1;
 }
 uintptr_t controller=*(uintptr_t*)(six+0x250);
 uintptr_t wrapper=*(uintptr_t*)(six+0x670);
 if(controller==owner || controller==primary || !readable(controller,0x2b0) || !readable(wrapper,0x30)
  || *(uintptr_t*)(controller+0x248)!=six || *(uintptr_t*)(controller+0x2a8)!=animator){
  pushbool(L,0);return 1;
 }
 uintptr_t board=*(uintptr_t*)(wrapper+0x28);
 if(!readable(board,0x1c0)){pushbool(L,0);return 1;}
 /* AxisCrouch and SneakComponent both write this float to the pawn's chalkboard. */
 const float amount=held ? 1.0f : 0.0f;
 typedef void (*SetFloat)(void*,const void*,const float*);
 ((SetFloat)(game+0x99ea90))((void*)board,game+0x3eb7ae0,&amount);
 /* ActionSlide writes /FlowControl:Slide beside the crouch float. */
 if(slide_ready)((SetFloat)(game+0x99ea90))((void*)board,game+0x3eb7b70,&amount);
 pushbool(L,1);return 1;
}
typedef void (*BlueprintNative)(void*,void*,void*);
static void *volatile *player_lookup;
static uintptr_t vent_graph,vent_actor;
static uintptr_t cage_graph;
static unsigned char *cage_code;
static unsigned int vent_reads,cage_reads;
typedef struct { uintptr_t actor; int target; } RouteEntry;
static RouteEntry *route_entries;
static size_t route_count,route_capacity;
static int route_enabled;
static int frame_rule_enabled;
static unsigned int frame_rule_reads;
/* Slot rule: a Blueprint graph that handles each overlapping pawn keeps that
 * pawn in one Ubergraph local. When the local holds P2, its player lookups
 * answer P2 (the deep mud of the Wilderness handles each pawn this way). */
enum { slot_rule_limit=4, slot_rule_depth=2 };
static uintptr_t slot_graphs[slot_rule_limit];
static int slot_offsets[slot_rule_limit];
static int slot_count;
static unsigned int slot_reads;
static uintptr_t box_pawn,box_primary;
static DWORD box_route_tick;
static unsigned int box_route_reads;
static unsigned int keep_reads;

enum { weapon_dispatch_call=0xa5fe6f, multicast_dispatch=0x53b370, max_hit_receivers=32 };
typedef struct {
 uintptr_t instigator, actor;
 uintptr_t receivers[max_hit_receivers];
 size_t count;
} WeaponHit;
static const WeaponHit *weapon_hit;
static unsigned char *weapon_dispatch_bridge;
static unsigned int weapon_hit_reads;

static void dispatch_weapon_hit(void *delegate,void *params){
 typedef void (*Dispatch)(void*,void*);
 Dispatch dispatch=(Dispatch)(game+multicast_dispatch);
 if(GetCurrentThreadId()!=game_thread || !route_enabled){
  dispatch(delegate,params);
  return;
 }

 /* DamageReciever::mOnWeaponHit is at 0xb0. Its first parameter is Instigator.
  * Capture the component owner and the live recipients of this exact event. */
 WeaponHit hit={0};
 const WeaponHit *previous=weapon_hit;
 uintptr_t receiver=(uintptr_t)delegate-0xb0;
 if(readable((uintptr_t)params,sizeof(uintptr_t)))hit.instigator=*(uintptr_t*)params;
 if(readable(receiver,0xc0)){
  hit.actor=*(uintptr_t*)(receiver+0xa0); /* UActorComponent::GetOwner. */
  uintptr_t list=*(uintptr_t*)delegate;
  int count=*(int*)((unsigned char*)delegate+8);
  if(count>0 && count<=max_hit_receivers && readable(list,(size_t)count*16)){
   typedef void* (*ResolveWeak)(void*);
   for(int i=0;i<count;i++){
    uintptr_t target=(uintptr_t)((ResolveWeak)(game+0xee2420))((void*)(list+(size_t)i*16));
    if(target)hit.receivers[hit.count++]=target;
   }
  }
 }
 weapon_hit=&hit;
 dispatch(delegate,params);
 weapon_hit=previous;
}

static int hit_recipient(const WeaponHit *hit,uintptr_t actor){
 if(!actor)return 0;
 if(hit->actor==actor)return 1;
 for(size_t i=0;i<hit->count;i++)if(hit->receivers[i]==actor)return 1;
 return 0;
}

static int install_relative_call(unsigned long site,unsigned long original_offset,
 const unsigned char *expected,size_t length,uintptr_t wrapper,unsigned char **installed){
 if(*installed)return 1;
 unsigned char *call=game+site;
 if(((uintptr_t)(call+1)&3) || !readable((uintptr_t)call,length) || memcmp(call,expected,length)!=0)return 0;

 /* The original five-byte call can reach only a nearby destination. Keep the
  * bridge separate from game code and make it executable after writing it. */
 SYSTEM_INFO info;
 GetSystemInfo(&info);
 uintptr_t step=info.dwAllocationGranularity;
 uintptr_t base=(uintptr_t)call & ~(step-1);
 unsigned char *bridge=NULL;
 for(uintptr_t delta=step;delta<0x7fff0000 && !bridge;delta+=step){
  if(base>delta)bridge=VirtualAlloc((void*)(base-delta),16,MEM_RESERVE|MEM_COMMIT,PAGE_READWRITE);
  if(!bridge)bridge=VirtualAlloc((void*)(base+delta),16,MEM_RESERVE|MEM_COMMIT,PAGE_READWRITE);
 }
 if(!bridge)return 0;
 const unsigned char start[]={0x48,0xb8}; /* mov rax, wrapper; jmp rax */
 const unsigned char finish[]={0xff,0xe0};
 memcpy(bridge,start,sizeof(start));
 memcpy(bridge+2,&wrapper,sizeof(wrapper));
 memcpy(bridge+10,finish,sizeof(finish));

 DWORD old,unused;
 HMODULE pinned;
 if(!VirtualProtect(bridge,16,PAGE_EXECUTE_READ,&old) ||
    !FlushInstructionCache(GetCurrentProcess(),bridge,12) ||
    !GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS|GET_MODULE_HANDLE_EX_FLAG_PIN,
                        (LPCWSTR)wrapper,&pinned) ||
    !VirtualProtect(call,5,PAGE_EXECUTE_READWRITE,&old)){
  VirtualFree(bridge,0,MEM_RELEASE);
  return 0;
 }
 /* The immediate operand is aligned in this build. Leave another mod's
  * replacement alone if the target changed after the signature check. */
 LONG relative=(LONG)((intptr_t)bridge-(intptr_t)(call+5));
 LONG original=(LONG)(original_offset-site-5);
 if(InterlockedCompareExchange((volatile LONG*)(call+1),relative,original)!=original){
  VirtualProtect(call,5,old,&unused);
  VirtualFree(bridge,0,MEM_RELEASE);
  return 0;
 }
 FlushInstructionCache(GetCurrentProcess(),call,5);
 VirtualProtect(call,5,old,&unused);
 *installed=bridge;
 return 1;
}

static int install_weapon_dispatch(void){
 const unsigned char expected[]={0xe8,0xfc,0xb4,0xad,0xff,0x48,0x83,0xc4,0x58,0xc3};
 return install_relative_call(weapon_dispatch_call,multicast_dispatch,expected,sizeof(expected),
  (uintptr_t)dispatch_weapon_hit,&weapon_dispatch_bridge);
}

enum { school_perception_call=0x9c4f93, ignore_stimulus=0x9c2a00, max_school_observers=48 };
static unsigned char *school_perception_bridge;
static uintptr_t school_pawn,school_observers[max_school_observers];
static int school_count;
static unsigned int school_reads;
static void clear_school_escort(void){school_pawn=0;school_count=0;}

static int protected_stimulus(void *analyzer,void *owned_stimulus){
 if(!school_pawn || GetCurrentThreadId()!=game_thread || !owns_second())return 0;
 int i=0;
 while(i<school_count && school_observers[i]!=(uintptr_t)analyzer)i++;
 if(i==school_count || !readable((uintptr_t)owned_stimulus,sizeof(uintptr_t)))return 0;
 uintptr_t stimulus=*(uintptr_t*)owned_stimulus;
 if(!readable(stimulus,0x90))return 0;
 typedef void* (*ResolveWeak)(void*);
 ResolveWeak resolve=(ResolveWeak)(game+0xee2420);
 uintptr_t actor=(uintptr_t)resolve((void*)(stimulus+0x80));
 if(actor && actor!=school_pawn)return 0;
 /* The secondary weak reference is PawnPropertiesComponent, not a pawn. */
 uintptr_t properties=(uintptr_t)resolve((void*)(stimulus+0x88));
 if(properties)
  return readable(school_pawn,0x680) && *(uintptr_t*)(school_pawn+0x678)==properties;
 return actor==school_pawn;
}

static unsigned char school_ignore_stimulus(void *analyzer,void *owned_stimulus){
 int escorted=protected_stimulus(analyzer,owned_stimulus);
 typedef unsigned char (*IgnoreStimulus)(void*,void*);
 /* The original consumes the reference passed by the caller. Run it even
  * when an escort overrides the result. */
 unsigned char ignored=((IgnoreStimulus)(game+ignore_stimulus))(analyzer,owned_stimulus);
 if(escorted && !ignored)school_reads++;
 return ignored || escorted;
}

static int school_escort(lua_State *L){
 if(GetCurrentThreadId()!=game_thread)return luaerr(L,"School escort must run on the bound game thread");
 int valid=0;
 uintptr_t companion=(uintptr_t)toint(L,1,&valid);
 if(!valid)return luaerr(L,"Expected escorted pawn address");
 if(!companion){clear_school_escort();return 0;}
 int count=gettop(L)-1;
 if(!owns_second() || companion==primary_pawn || !readable(companion,0x680)
  || count<1 || count>max_school_observers)return luaerr(L,"Invalid school escort context");
 uintptr_t observers[max_school_observers];
 for(int i=0;i<count;i++){
  observers[i]=(uintptr_t)toint(L,i+2,&valid);
  if(!valid || !readable(observers[i],0xf0))return luaerr(L,"Invalid school observer");
 }
 const unsigned char expected[]={0xe8,0x68,0xda,0xff,0xff,0x48,0x8b,0x5f,0x08,0x84,0xc0};
 if(!install_relative_call(school_perception_call,ignore_stimulus,expected,sizeof(expected),
     (uintptr_t)school_ignore_stimulus,&school_perception_bridge))
  return luaerr(L,"The school perception call does not match the supported build");
 memcpy(school_observers,observers,(size_t)count*sizeof(uintptr_t));
 school_pawn=companion;
 school_count=count;
 return 0;
}

static int school_escort_reads(lua_State *L){pushint(L,school_reads);return 1;}

static int second_crossed_tripwire(uintptr_t level){
 /* The level's tripwire retains OtherActor in its persistent Blueprint frame. */
 if(!readable(level,0x3e0))return 0;
 uintptr_t wire=*(uintptr_t*)(level+0x3d8);
 if(!readable(wire,0x530))return 0;
 uintptr_t locals=*(uintptr_t*)(wire+0x528);
 return readable(locals,0x60) && *(uintptr_t*)(locals+0x58)==pawn;
}


/* Bounds of the calling thread's stack (Windows 8 and later). Only the game
 * thread calls it, and only from Blueprint lookups. */
static void thread_stack_bounds(uintptr_t *low,uintptr_t *high){
 typedef void (WINAPI *Limits)(PULONG_PTR,PULONG_PTR);
 static Limits limits;
 static int resolved;
 if(!resolved){
  HMODULE kernel=GetModuleHandleA("kernel32.dll");
  limits=kernel?(Limits)GetProcAddress(kernel,"GetCurrentThreadStackLimits"):NULL;
  resolved=1;
 }
 *low=*high=0;
 if(limits){ULONG_PTR l=0,h=0;limits(&l,&h);*low=(uintptr_t)l;*high=(uintptr_t)h;}
}

/* Event subject observation (phase 0). Read only: it records which player the
 * calling Blueprint frames refer to, without changing the lookup result.
 * FFrame layout confirmed in UObject::ProcessEvent of this build (0xecddc3):
 * Node 0x10, Object 0x18, Code 0x20, Locals 0x28, PreviousFrame 0x70.
 * UStruct::PropertiesSize is 0x50 and Script 0x58 in the same function. */
enum { frame_node=0x10, frame_object=0x18, frame_locals=0x28, frame_previous=0x70,
 struct_properties_size=0x50, struct_script=0x58, subject_scan_bytes=4096, subject_depth=4,
 subject_slots=1024, subject_limit=768 };
enum { verdict_none, verdict_p1, verdict_p2, verdict_both, verdict_self1, verdict_self2, verdict_count };
typedef struct {
 uintptr_t graph,actor;
 unsigned int counts[verdict_count];
 unsigned int routed;
 unsigned int grabs[2];
 int depth;
 int offsets[2];
 long code;
 int dirty;
} SubjectEntry;
static SubjectEntry subject_entries[subject_slots];
static size_t subject_count,subject_cursor;
static unsigned int subject_dropped;
static int subject_enabled;
static uintptr_t subject_grab[2];

/* Slots where a player lookup has left its answer. Persistent Ubergraph
 * frames keep those answers (P1) next to fresh event parameters, so a frame
 * that stored an old answer must not count as naming P1. */
enum { return_slot_capacity=1024 };
typedef struct { uintptr_t node; int offset; } ReturnSlot;
static ReturnSlot return_slots[return_slot_capacity];
static unsigned int return_slot_count;

static size_t return_slot_hash(uintptr_t node,int offset){
 return (size_t)(((node>>4)*0x9e3779b97f4a7c15ULL)^((uint64_t)(unsigned)offset*0xc2b2ae3d27d4eb4fULL))%return_slot_capacity;
}

static int return_slot_known(uintptr_t node,int offset){
 if(!node || !return_slot_count)return 0;
 size_t i=return_slot_hash(node,offset);
 for(size_t probe=0;probe<return_slot_capacity;probe++,i=(i+1)%return_slot_capacity){
  if(!return_slots[i].node)return 0;
  if(return_slots[i].node==node && return_slots[i].offset==offset)return 1;
 }
 return 0;
}

static void return_slot_note(unsigned char *frame,uintptr_t result){
 if(!frame)return;
 uintptr_t node=*(uintptr_t*)(frame+frame_node),locals=*(uintptr_t*)(frame+frame_locals);
 if(!node || !locals || result<locals || !readable(node,struct_script))return;
 int size=*(int*)(node+struct_properties_size);
 if(size<=0 || result-locals>=(uintptr_t)size || (result-locals)%sizeof(uintptr_t))return;
 int offset=(int)(result-locals);
 if(return_slot_known(node,offset) || return_slot_count>=return_slot_capacity*3/4)return;
 size_t i=return_slot_hash(node,offset);
 while(return_slots[i].node)i=(i+1)%return_slot_capacity;
 return_slots[i].node=node;return_slots[i].offset=offset;
 return_slot_count++;
}

static int subject_scan(uintptr_t node,uintptr_t locals,int size,uintptr_t second,uintptr_t first,uintptr_t exclude,int offsets[2]){
 if(size<=0 || !locals)return 0;
 if(size>subject_scan_bytes)size=subject_scan_bytes;
 if(!readable(locals,(size_t)size))return 0;
 const uintptr_t *slots=(const uintptr_t*)locals;
 size_t n=(size_t)size/sizeof(uintptr_t);
 int found=0;
 for(size_t i=0;i<n && found!=3;i++){
  /* The lookup's own return slot holds the answer, not a subject. */
  if((uintptr_t)&slots[i]==exclude)continue;
  if((slots[i]==second || slots[i]==first) && return_slot_known(node,(int)(i*sizeof(uintptr_t))))continue;
  if(slots[i]==second && !(found&2)){found|=2;offsets[1]=(int)(i*sizeof(uintptr_t));}
  else if(slots[i]==first && !(found&1)){found|=1;offsets[0]=(int)(i*sizeof(uintptr_t));}
 }
 return found;
}

/* The nearest frame that names a player decides. A frame naming both players
 * is ambiguous and must never redirect a lookup. */
/* Script functions keep their locals on the game thread's stack and clear
 * them on entry. Ubergraph locals live on the object and keep old values. */
static int stack_local(uintptr_t p){
 uintptr_t low=0,high=0;
 thread_stack_bounds(&low,&high);
 return low && p>=low && p<high;
}

static int subject_verdict_from(unsigned char *frame,uintptr_t second,uintptr_t first,uintptr_t exclude,int fresh,int *depth,int offsets[2]){
 *depth=-1;offsets[0]=offsets[1]=-1;
 if(!frame || !second || !first)return verdict_none;
 uintptr_t actor=*(uintptr_t*)(frame+frame_object);
 if(actor==second)return verdict_self2;
 if(actor==first)return verdict_self1;
 for(int d=0;d<subject_depth && frame;d++){
  uintptr_t node=*(uintptr_t*)(frame+frame_node);
  uintptr_t locals=*(uintptr_t*)(frame+frame_locals);
  if(node && readable(node,struct_script) && (!fresh || stack_local(locals))){
   int found=subject_scan(node,*(uintptr_t*)(frame+frame_locals),*(int*)(node+struct_properties_size),second,first,exclude,offsets);
   if(found){*depth=d;return found==3?verdict_both:found==2?verdict_p2:verdict_p1;}
  }
  uintptr_t previous=*(uintptr_t*)(frame+frame_previous);
  frame=previous && readable(previous,frame_previous+sizeof(uintptr_t))?(unsigned char*)previous:NULL;
 }
 return verdict_none;
}

static int subject_verdict(unsigned char *frame,uintptr_t second,uintptr_t first,uintptr_t exclude,int *depth,int offsets[2]){
 return subject_verdict_from(frame,second,first,exclude,0,depth,offsets);
}

/* Phase 1, rule 1: a script that is handling P2 (an overlap, a hit, a step)
 * and names no P1 is asking about P2. Only fresh frames decide: the function
 * itself, or the event stub that started the Ubergraph, whose parameters
 * belong to this event. Persistent Ubergraph locals may hold any earlier
 * player and are skipped. Ambiguous frames and the pawns' own Blueprints keep P1. */
enum { frame_rule_depth=2 };
static int frame_names_second(unsigned char *frame,uintptr_t second,uintptr_t first,uintptr_t exclude){
 int depth,offsets[2];
 return subject_verdict_from(frame,second,first,exclude,1,&depth,offsets)==verdict_p2 && depth<=frame_rule_depth;
}

static SubjectEntry *subject_slot(uintptr_t graph,uintptr_t actor){
 size_t i=(size_t)(((graph>>4)*0x9e3779b97f4a7c15ULL)^((actor>>4)*0xc2b2ae3d27d4eb4fULL))%subject_slots;
 for(size_t probe=0;probe<subject_slots;probe++,i=(i+1)%subject_slots){
  SubjectEntry *e=&subject_entries[i];
  if(e->graph==graph && e->actor==actor)return e;
  if(!e->graph){
   if(subject_count>=subject_limit){subject_dropped++;return NULL;}
   memset(e,0,sizeof(*e));
   e->graph=graph;e->actor=actor;
   subject_count++;
   return e;
  }
 }
 subject_dropped++;
 return NULL;
}

static void subject_record(unsigned char *frame,unsigned char *code,int routed,uintptr_t second,uintptr_t first,uintptr_t exclude){
 uintptr_t graph=*(uintptr_t*)(frame+frame_node),actor=*(uintptr_t*)(frame+frame_object);
 if(!graph)return;
 int depth,offsets[2];
 int verdict=subject_verdict(frame,second,first,exclude,&depth,offsets);
 SubjectEntry *e=subject_slot(graph,actor);
 if(!e)return;
 e->counts[verdict]++;
 if(routed)e->routed++;
 /* The object a player holds right now, as reported by Lua each tick. */
 for(int i=0;i<2;i++)if(actor && actor==subject_grab[i])e->grabs[i]++;
 e->depth=depth;
 e->offsets[0]=offsets[0];e->offsets[1]=offsets[1];
 uintptr_t script=readable(graph,struct_script+sizeof(uintptr_t))?*(uintptr_t*)(graph+struct_script):0;
 e->code=script && (uintptr_t)code>=script?(long)((uintptr_t)code-script):-1;
 e->dirty=1;
}

static void subject_reset(void){
 memset(subject_entries,0,sizeof(subject_entries));
 subject_count=subject_cursor=0;
 subject_dropped=0;
 subject_grab[0]=subject_grab[1]=0;
}

/* Returns 1 when the actor is kept on P1: the later rules leave it alone. */
static int route_player(unsigned char *frame,unsigned char *code,void *result){
 uintptr_t graph=*(uintptr_t*)(frame+0x10);
 uintptr_t actor=*(uintptr_t*)(frame+0x18);
 if(vent_actor && graph==vent_graph && actor==vent_actor && owns_second()){
  *(uintptr_t*)result=pawn;
  vent_reads++;
  return 0;
 }
 if(cage_graph && graph==cage_graph && code==cage_code &&
    owns_second() && second_crossed_tripwire(actor)){
  *(uintptr_t*)result=pawn;
  cage_reads++;
  return 0;
 }
 if(!route_enabled || !owns_second())return 0;
 if(weapon_hit){
  if(weapon_hit->instigator!=pawn)return 0;
  if(hit_recipient(weapon_hit,actor)){
   *(uintptr_t*)result=pawn;
   weapon_hit_reads++;
   return 0;
  }
 }else{
  for(size_t i=0;i<route_count;i++)
   if(route_entries[i].actor==actor){
    if(route_entries[i].target==1){*(uintptr_t*)result=pawn;return 0;}
    if(route_entries[i].target==2){
     if(primary_pawn)*(uintptr_t*)result=primary_pawn;
     keep_reads++;
     return 1;
    }
    if(route_entries[i].target==3){*(uintptr_t*)result=pawn;return 1;}
   }
  /* Targets two and three also decide for functions their scripts call,
   * such as Blueprint library helpers, up to two frames down. */
  unsigned char *caller=frame;
  for(int d=0;d<2;d++){
   uintptr_t previous=*(uintptr_t*)(caller+frame_previous);
   if(!previous || !readable(previous,frame_previous+sizeof(uintptr_t)))break;
   caller=(unsigned char*)previous;
   uintptr_t owner_actor=*(uintptr_t*)(caller+frame_object);
   for(size_t i=0;i<route_count;i++)
    if(route_entries[i].actor==owner_actor){
     if(route_entries[i].target==2){
      if(primary_pawn)*(uintptr_t*)result=primary_pawn;
      keep_reads++;
      return 1;
     }
     if(route_entries[i].target==3){*(uintptr_t*)result=pawn;return 1;}
    }
  }
 }
 /* Lua renews this only during P2's final music box interaction. */
 if(box_pawn==pawn && box_primary==primary_pawn && GetTickCount()-box_route_tick<250 &&
    *(uintptr_t*)result==primary_pawn){
  *(uintptr_t*)result=pawn;
  box_route_reads++;
 }
 return 0;
}

static int slot_names_second(unsigned char *frame,uintptr_t second){
 for(int d=0;d<slot_rule_depth && frame;d++){
  uintptr_t node=*(uintptr_t*)(frame+frame_node);
  for(int i=0;i<slot_count;i++){
   if(node!=slot_graphs[i])continue;
   uintptr_t locals=*(uintptr_t*)(frame+frame_locals);
   if(!locals || !readable(locals+slot_offsets[i],sizeof(uintptr_t)))return 0;
   return *(uintptr_t*)(locals+slot_offsets[i])==second;
  }
  uintptr_t previous=*(uintptr_t*)(frame+frame_previous);
  frame=previous && readable(previous,frame_previous+sizeof(uintptr_t))?(unsigned char*)previous:NULL;
 }
 return 0;
}

static void interaction_player(void *context,void *stack,void *result){
 unsigned char *frame=stack;
 unsigned char *code=*(unsigned char**)(frame+0x20);
 ((BlueprintNative)(game+0xbe9e00))(context,stack,result);
 if(GetCurrentThreadId()!=game_thread)return;
 lookup_calls++;
 uintptr_t original=*(uintptr_t*)result;
 if(route_enabled || subject_enabled)return_slot_note(frame,(uintptr_t)result);
 int kept=route_player(frame,code,result);
 if(!kept && slot_count && route_enabled && !weapon_hit && primary_pawn && *(uintptr_t*)result==primary_pawn &&
    owns_second() && slot_names_second(frame,pawn)){
  *(uintptr_t*)result=pawn;
  slot_reads++;
 }
 if(!kept && frame_rule_enabled && route_enabled && !weapon_hit && owns_second() &&
    *(uintptr_t*)result==primary_pawn && primary_pawn &&
    frame_names_second(frame,pawn,primary_pawn,(uintptr_t)result)){
  *(uintptr_t*)result=pawn;
  frame_rule_reads++;
 }
 if(subject_enabled && owns_second())
  subject_record(frame,code,original!=*(uintptr_t*)result,pawn,primary_pawn,(uintptr_t)result);
}

static void release_player_lookup(void){
 if(!player_lookup || vent_actor || cage_graph || route_enabled || subject_enabled)return;
 InterlockedCompareExchangePointer(player_lookup,game+0xbe9e00,(void*)interaction_player);
 player_lookup=NULL;
}

static void install_player_lookup(lua_State *L,uintptr_t lookup){
 if(!readable(lookup,0xc8))luaerr(L,"Invalid player lookup");
 void *volatile *native_fn=(void *volatile *)(lookup+0xc0); /* UFunction::Func */
 if(player_lookup==native_fn && *native_fn==(void*)interaction_player)return;
 if(player_lookup ||
    InterlockedCompareExchangePointer(native_fn,(void*)interaction_player,game+0xbe9e00)!=game+0xbe9e00)
  luaerr(L,"The player lookup already has a different native handler");
 player_lookup=native_fn;
}

static int route_vent(lua_State *L){
 int valid=0;
 uintptr_t lookup=(uintptr_t)toint(L,1,&valid);
 if(!valid)return luaerr(L,"Expected tunnel grate function address");
 if(GetCurrentThreadId()!=game_thread && game_thread)
  return luaerr(L,"The grate must be routed on its bound game thread");
 vent_graph=0;vent_actor=0;
 release_player_lookup();
 if(!lookup){pushint(L,vent_reads);vent_reads=0;return 1;}
 checked(L);
 uintptr_t graph=(uintptr_t)toint(L,2,&valid);
 if(!valid || !readable(graph,0xc8))return luaerr(L,"Invalid tunnel grate graph");
 uintptr_t actor=(uintptr_t)toint(L,3,&valid);
 if(!valid || !readable(actor,0x30))return luaerr(L,"Invalid tunnel grate object");
 install_player_lookup(L,lookup);
 vent_graph=graph;vent_actor=actor;vent_reads=0;
 return 0;
}

static int route_cage(lua_State *L){
 int valid=0;
 uintptr_t lookup=(uintptr_t)toint(L,1,&valid);
 if(!valid)return luaerr(L,"Expected cage player lookup address");
 if(GetCurrentThreadId()!=game_thread && game_thread)
  return luaerr(L,"The cage must be routed on its bound game thread");
 cage_graph=0;cage_code=NULL;
 release_player_lookup();
 if(!lookup){pushint(L,cage_reads);cage_reads=0;return 1;}
 checked(L);
 uintptr_t graph=(uintptr_t)toint(L,2,&valid);
 if(!valid || !readable(graph,0x68))return luaerr(L,"Invalid cage graph");
 /* UStruct::Script, then EX_CallMath, UFunction pointer and EX_EndFunctionParms. */
 unsigned char *script=*(unsigned char**)(graph+0x58);
 int length=*(int*)(graph+0x60);
 if(length!=3711 || !readable((uintptr_t)script,length) ||
    script[0x496]!=0x68 || script[0x49f]!=0x16)
  return luaerr(L,"The cage animation bytecode does not match");
 uintptr_t callee;
 memcpy(&callee,script+0x497,sizeof(callee));
 if(callee!=lookup)return luaerr(L,"The cage animation has a different player lookup");
 install_player_lookup(L,lookup);
 cage_graph=graph;
 cage_code=script+0x49f;
 cage_reads=0;
 return 0;
}

/* route_slot(graph, offset) adds a slot rule; route_slot(0) clears them all
 * and returns how many lookups they answered with P2. */
static int route_slot(lua_State *L){
 int valid=0;
 uintptr_t graph=(uintptr_t)toint(L,1,&valid);
 if(!valid)return luaerr(L,"Expected a graph address");
 if(game_thread && GetCurrentThreadId()!=game_thread)
  return luaerr(L,"Slot rules must change on the bound game thread");
 if(!graph){slot_count=0;pushint(L,slot_reads);slot_reads=0;return 1;}
 long long offset=toint(L,2,&valid);
 if(!valid || !readable(graph,struct_script) || offset<0 || offset%sizeof(uintptr_t)
    || offset+(long long)sizeof(uintptr_t)>*(int*)(graph+struct_properties_size))
  return luaerr(L,"Invalid slot rule");
 for(int i=0;i<slot_count;i++)
  if(slot_graphs[i]==graph){slot_offsets[i]=(int)offset;pushint(L,slot_reads);return 1;}
 if(slot_count>=slot_rule_limit)return luaerr(L,"Too many slot rules");
 slot_graphs[slot_count]=graph;slot_offsets[slot_count]=(int)offset;slot_count++;
 pushint(L,slot_reads);
 return 1;
}

static int route_actor(lua_State *L){
 int valid=0;
 uintptr_t addr=(uintptr_t)toint(L,1,&valid);
 if(!valid || !addr)return luaerr(L,"Expected an actor address");
 long long target=toint(L,2,&valid);
 if(!valid || target<0 || target>3)return luaerr(L,"Expected route target from zero to three");
 if(game_thread && GetCurrentThreadId()!=game_thread)
  return luaerr(L,"Routing must run on the bound game thread");
 for(size_t i=0;i<route_count;i++)
  if(route_entries[i].actor==addr){route_entries[i].target=(int)target;return 0;}
 if(route_count==route_capacity){
  size_t capacity=route_capacity?route_capacity*2:64;
  RouteEntry *expanded=realloc(route_entries,capacity*sizeof(*expanded));
  if(!expanded)return luaerr(L,"Could not allocate route entries");
  route_entries=expanded;route_capacity=capacity;
 }
 route_entries[route_count].actor=addr;
 route_entries[route_count].target=(int)target;
 route_count++;
 return 0;
}

/* A Helios pawn's ChalkboardWrapper, the object its crouch reports come from. */
static int pawn_board(lua_State *L){
 int valid=0;
 uintptr_t target=(uintptr_t)toint(L,1,&valid);
 if(!valid || !target || !readable(target,0x678)){pushint(L,0);return 1;}
 pushint(L,(long long)*(uintptr_t*)(target+0x670));
 return 1;
}

/* Player lookups kept on P1 by a target-two actor since the last call. */
static int route_keep_reads(lua_State *L){
 pushint(L,keep_reads);keep_reads=0;return 1;
}

static int route_clear(lua_State *L){
 free(route_entries);route_entries=NULL;route_count=route_capacity=0;return 0;
}

static int route_hit_reads(lua_State *L){
 pushint(L,weapon_hit_reads);
 return 1;
}

static int route_music_box(lua_State *L){
 int valid=0;long long on=toint(L,1,&valid);
 if(!valid || (on!=0 && on!=1) || GetCurrentThreadId()!=game_thread)
  return luaerr(L,"Expected box route state on the bound game thread");
 box_pawn=on && route_enabled && owns_second()?pawn:0;
 box_primary=primary_pawn;
 box_route_tick=GetTickCount();
 pushint(L,box_route_reads);
 return 1;
}

static int route_frames(lua_State *L){
 int valid=0;long long on=toint(L,1,&valid);
 if(!valid || (on!=0 && on!=1))return luaerr(L,"Expected frame rule state zero or one");
 if(game_thread && GetCurrentThreadId()!=game_thread)
  return luaerr(L,"The frame rule must change on the bound game thread");
 frame_rule_enabled=(int)on;
 pushint(L,frame_rule_reads);
 return 1;
}

static int route_active(lua_State *L){
 int valid=0;long long on=toint(L,1,&valid);
 if(!valid || (on!=0 && on!=1))return luaerr(L,"Expected route active zero or one");
 if(on){
  if(game_thread && GetCurrentThreadId()!=game_thread)
   return luaerr(L,"The route must be installed on the bound game thread");
  uintptr_t lookup=(uintptr_t)toint(L,2,&valid);
  if(!valid)return luaerr(L,"Expected player lookup address");
  if(!install_weapon_dispatch())return luaerr(L,"The weapon hit dispatcher does not match the supported build");
  install_player_lookup(L,lookup);
  route_enabled=1;
 }else{
  route_enabled=0;slot_count=0;
  frame_rule_enabled=0;
  box_pawn=0;
  free(route_entries);route_entries=NULL;route_count=route_capacity=0;
  release_player_lookup();
 }
 return 0;
}


static void push_names(lua_State *L,const char *prefix,uintptr_t object,int levels){
 char key[4];
 for(int i=1;i<=levels && object && readable(object,0x28);i++){
  key[0]=prefix[0];key[1]=(char)('0'+i);key[2]=0;key[3]=0;
  pushint(L,*(unsigned int*)(object+0x18));setfield(L,-2,key);
  key[2]='n';
  pushint(L,*(unsigned int*)(object+0x1c));setfield(L,-2,key);
  object=*(uintptr_t*)(object+0x20);
 }
}

static int subject_observe(lua_State *L){
 int valid=0;long long on=toint(L,1,&valid);
 if(!valid || (on!=0 && on!=1))return luaerr(L,"Expected subject observation zero or one");
 if(game_thread && GetCurrentThreadId()!=game_thread)
  return luaerr(L,"Subject observation must run on the bound game thread");
 if(on){
  uintptr_t lookup=(uintptr_t)toint(L,2,&valid);
  if(!valid)return luaerr(L,"Expected player lookup address");
  install_player_lookup(L,lookup);
  if(!subject_enabled)subject_reset();
  subject_enabled=1;
 }else{
  subject_enabled=0;
  subject_reset();
  release_player_lookup();
 }
 return 0;
}

static int subject_next(lua_State *L){
 if(GetCurrentThreadId()!=game_thread)return 0;
 for(size_t n=0;n<subject_slots;n++){
  SubjectEntry *e=&subject_entries[subject_cursor];
  subject_cursor=(subject_cursor+1)%subject_slots;
  if(!e->graph || !e->dirty)continue;
  e->dirty=0;
  newtable(L,0,26);
  static const char *names[verdict_count]={"none","p1","p2","both","self1","self2"};
  for(int v=0;v<verdict_count;v++){pushint(L,e->counts[v]);setfield(L,-2,names[v]);}
  pushint(L,e->routed);setfield(L,-2,"routed");
  pushint(L,e->depth);setfield(L,-2,"depth");
  pushint(L,e->grabs[0]);setfield(L,-2,"grab1");
  pushint(L,e->grabs[1]);setfield(L,-2,"grab2");
  pushint(L,e->offsets[0]);setfield(L,-2,"slot1");
  pushint(L,e->offsets[1]);setfield(L,-2,"slot2");
  pushint(L,e->code);setfield(L,-2,"code");
  pushint(L,(long long)e->graph);setfield(L,-2,"graph");
  pushint(L,(long long)e->actor);setfield(L,-2,"actor");
  push_names(L,"g",e->graph,4);
  push_names(L,"a",e->actor,5);
  if(e->actor && readable(e->actor,0x28))push_names(L,"c",*(uintptr_t*)(e->actor+0x10),1);
  return 1;
 }
 return 0;
}

static int subject_grabs(lua_State *L){
 int valid=0;
 for(int i=0;i<2;i++){
  long long value=toint(L,i+1,&valid);
  if(!valid)return luaerr(L,"Expected two grabbed actor addresses");
  subject_grab[i]=(uintptr_t)value;
 }
 return 0;
}

static int subject_stats(lua_State *L){
 pushint(L,(long long)subject_count);
 pushint(L,subject_dropped);
 return 2;
}

/* Keep Helios in charge of the displayed view and isolate the hidden P2 view. */
typedef void (*CameraUpdate)(void*,float);
static void *volatile *camera_update_slot;
static uintptr_t first_view,second_view,dollhouse_class,zoom_tracks[2];
static float zoom_request,zoom_eased,zoom_applied,original_fov,applied_fov,applied_time;
static int camera_mode;
static int fill_split_view;
static float fill_aspect;
typedef struct { uintptr_t view,controller; float time,fov,filled; unsigned char constrained; } AspectOverride;
static AspectOverride aspect_overrides[2];
/* Verified object dump: CameraCachePrivate 0x1a10 + POV 0x10 + flags 0x30, mask 1. */
static void restore_aspect(AspectOverride *saved){
 if(saved->view && readable(saved->view,0x1a51) && readable(saved->controller,0x2b8) &&
    *(uintptr_t*)(saved->controller+0x2b0)==saved->view &&
    *(uintptr_t*)(saved->view+0x218)==saved->controller &&
    *(float*)(saved->view+0x1a10)==saved->time){
  unsigned char *flags=(unsigned char*)(saved->view+0x1a50);
  *flags=(*flags&~1u)|saved->constrained;
  if(saved->filled>0 && *(float*)(saved->view+0x1a38)==saved->filled)*(float*)(saved->view+0x1a38)=saved->fov;
 }
 saved->view=0;saved->filled=0;
}
static void apply_aspect(unsigned char *view,int index){
 if(!fill_split_view || camera_mode!=2 || !owns_second() || !readable((uintptr_t)view,0x1a51))return;
 AspectOverride *saved=&aspect_overrides[index];
 saved->view=(uintptr_t)view;
 saved->controller=*(uintptr_t*)(view+0x218);
 saved->time=*(float*)(view+0x1a10);
 saved->constrained=view[0x1a50]&1;
 saved->filled=0;
 view[0x1a50]&=~1u;
 /* POV 0x1a20: FOV 0x18, AspectRatio 0x2c. Unconstrained views keep the horizontal FOV, so a
    view wider than the authored ratio (horizontal split) loses height. Widen the FOV so the
    authored vertical field is kept and the extra width shows more of the scene instead. */
 float ratio=*(float*)(view+0x1a4c),fov=*(float*)(view+0x1a38);
 if(!saved->constrained || !(fill_aspect>ratio*1.01f) || !(ratio>.5f && ratio<4) || !(fov>5 && fov<120))return;
 const double half_rad=0.008726646259971648;
 double filled=atan(tan(fov*half_rad)*fill_aspect/ratio)/half_rad;
 if(filled>150)filled=150;
 saved->fov=fov;
 saved->filled=(float)filled;
 *(float*)(view+0x1a38)=saved->filled;
}
/* Experimental first person (split screen only): after the game computes a view, replace its
   displayed POV (CameraCachePrivate POV 0x1a20: Location 0x0, Rotation 0xc, FOV 0x18). */
static int first_person_on[2];
static float first_person_pov[2][7];
static void apply_first_person(unsigned char *view,int index){
 if(!first_person_on[index] || camera_mode!=2 || !readable((uintptr_t)view,0x1a3c))return;
 float *pov=(float*)(view+0x1a20);
 for(int i=0;i<6;i++)pov[i]=first_person_pov[index][i];
 *(float*)(view+0x1a38)=first_person_pov[index][6];
}
/* Dynamic split: each half keeps the scale of the full view, turns slightly towards its own
   player and starts where the shared camera was. Applied to the displayed POV after the game
   computes it and taken back before the next update, so the game never reads our values. */
typedef struct { float factor,pitch,yaw,offset[3],ratio; } SplitAim;
typedef struct { uintptr_t view; float time,original[7],applied[7]; } SplitPov;
static SplitAim split_aims[2],split_goals[2];
static SplitPov split_povs[2];
static DWORD split_aim_stamp;
static void restore_split_aim(int index){
 SplitPov *saved=&split_povs[index];
 if(saved->view && readable(saved->view,0x1a3c) && *(float*)(saved->view+0x1a10)==saved->time &&
    !memcmp((void*)(saved->view+0x1a20),saved->applied,sizeof(saved->applied)))
  memcpy((void*)(saved->view+0x1a20),saved->original,sizeof(saved->original));
 saved->view=0;
}
/* The Lua loop does not run once per rendered frame: the view reaches its values over the next
   frames instead of stepping, so moving the shared camera never looks like a stutter. */
static float ease_share(float delta){
 if(!(delta>0))return 0;
 return delta>=.1f?1:(float)(1-exp(-24*delta));
}
/* The dividing line, as Lua wants it and as it is on screen: P1's and P2's {width,height,x,y}. */
typedef struct { uintptr_t viewport; int layout,on,stepped[2]; float goal[8],shown[8]; } SplitLine;
static SplitLine split_line;
static float *split_rects(uintptr_t viewport,int layout);
/* Side by side, the lens of each half depends on its width. */
static float line_width(const float *rects,int index){
 return split_line.on && split_line.layout==1?rects[index*4]:1;
}
/* One step per rendered frame, whichever view the game computes first. */
static void step_split_line(int index,float delta){
 SplitLine *line=&split_line;
 if(line->stepped[index])line->stepped[0]=line->stepped[1]=0;
 int first=!line->stepped[0] && !line->stepped[1];
 line->stepped[index]=1;
 if(!first || !line->on)return;
 float share=ease_share(delta),left=0;
 for(int i=0;i<8;i++){
  line->shown[i]+=(line->goal[i]-line->shown[i])*share;
  if(fabsf(line->goal[i]-line->shown[i])>left)left=fabsf(line->goal[i]-line->shown[i]);
 }
 if(left<.0005f)memcpy(line->shown,line->goal,sizeof(line->shown));
 float *data=split_rects(line->viewport,line->layout);
 if(data)memcpy(data,line->shown,sizeof(line->shown));
}
/* The lens follows the line that is on screen; the rest is eased per frame. */
static void ease_split_aim(int index,float delta){
 SplitAim *aim=&split_aims[index],*goal=&split_goals[index];
 float share=ease_share(delta);
 step_split_line(index,delta);
 if(goal->factor<=0)return;
 aim->ratio+=(goal->ratio-aim->ratio)*share;
 aim->factor=aim->ratio*line_width(split_line.shown,index);
 aim->pitch+=(goal->pitch-aim->pitch)*share;
 aim->yaw+=(goal->yaw-aim->yaw)*share;
 for(int i=0;i<3;i++)aim->offset[i]+=(goal->offset[i]-aim->offset[i])*share;
}
static void apply_split_aim(unsigned char *view,int index){
 SplitAim *aim=&split_aims[index];
 /* Lua renews the values every tick: without it the game's own view comes back by itself. */
 if(aim->factor<=0 || camera_mode!=2 || GetTickCount()-split_aim_stamp>500 || !readable((uintptr_t)view,0x1a3c))return;
 float *pov=(float*)(view+0x1a20);
 float fov=pov[6];
 if(!(fov>5 && fov<150))return;
 SplitPov *saved=&split_povs[index];
 saved->view=(uintptr_t)view;
 saved->time=*(float*)(view+0x1a10);
 memcpy(saved->original,pov,sizeof(saved->original));
 const double half_rad=0.008726646259971648;
 for(int i=0;i<3;i++)pov[i]+=aim->offset[i];
 pov[3]+=aim->pitch;
 pov[4]+=aim->yaw;
 pov[6]=(float)(atan(tan(fov*half_rad)*aim->factor)/half_rad);
 memcpy(saved->applied,pov,sizeof(saved->applied));
}
/* split_aim(view, factor, pitch, yaw, x, y, z): horizontal lens factor, turn in degrees and
   world offset for one half. split_aim(view) leaves it as the game computes it. */
static int split_aim(lua_State *L){
 int valid=0;long long index=toint(L,1,&valid);
 if(!valid || index<0 || index>1)return luaerr(L,"Expected split view zero or one");
 if(game_thread && GetCurrentThreadId()!=game_thread)return luaerr(L,"Split aim must run on the game thread");
 if(gettop(L)<7){split_aims[index].factor=split_goals[index].factor=0;restore_split_aim((int)index);return 0;}
 static const double limit[6]={4,45,45,1000,1000,1000};
 float value[6];
 for(int i=0;i<6;i++){
  int ok=0;double v=tonum(L,i+2,&ok);
  if(!ok || !(v>=-limit[i] && v<=limit[i]))return luaerr(L,"Invalid split aim");
  value[i]=(float)v;
 }
 if(!(value[0]>=.1f))return luaerr(L,"Invalid split lens factor");
 memcpy(&split_goals[index],value,sizeof(value));
 split_goals[index].ratio=value[0]/line_width(split_line.goal,(int)index);
 if(split_aims[index].factor<=0)split_aims[index]=split_goals[index];
 split_aim_stamp=GetTickCount();
 return 0;
}
/* Verified object dump: GameViewportClient DebugProperties 0x48 and World 0x78. UE 4.24 keeps
   TArray<FSplitscreenData> SplitscreenInfo between them (0x58), one entry per layout: 1 = two
   players top/bottom, 2 = left/right, each with {SizeX,SizeY,OriginX,OriginY} per player.
   This game's engine has ten layouts (three and four players can also share in rows/columns);
   the two-player entries keep their place whatever the total is.
   The engine copies them to both players every frame. */
static const float split_default[2][2][4]={
 {{1,.5f,0,0},{1,.5f,0,.5f}},
 {{.5f,1,0,0},{.5f,1,.5f,0}},
};
static float *split_known[2];
static int split_layouts,split_players; /* what was found, for the log when it is refused */
static float *split_rects(uintptr_t viewport,int layout){
 if(!readable(viewport+0x58,0x10))return 0;
 uintptr_t info=*(uintptr_t*)(viewport+0x58);
 int layouts=*(int*)(viewport+0x60);
 split_layouts=layouts;split_players=0;
 if(layouts<3 || layouts>16 || !readable(info,layouts*0x10))return 0;
 uintptr_t entry=info+(layout+1)*0x10;
 float *data=*(float**)entry;
 split_players=*(int*)(entry+8);
 if(split_players!=2 || !readable((uintptr_t)data,32))return 0;
 /* Only write where the engine's own values were seen first. */
 if(split_known[layout]!=data){
  if(memcmp(data,split_default[layout],32))return 0;
  split_known[layout]=data;
 }
 return data;
}
/* split_rect(viewport, layout, 8 numbers) places both halves: at once the first time, then the
   line moves towards them on every rendered frame. split_rect(viewport) restores the engine's.
   Returns false, the layouts and the players found when the engine data is not the expected one. */
static int split_rect(lua_State *L){
 int valid=0;uintptr_t viewport=(uintptr_t)toint(L,1,&valid);
 if(!valid)return luaerr(L,"Expected the game viewport");
 if(game_thread && GetCurrentThreadId()!=game_thread)return luaerr(L,"Split rectangles must run on the game thread");
 if(gettop(L)<10){
  split_line.on=0;
  for(int i=0;i<2;i++){
   float *data=split_known[i]?split_rects(viewport,i):0;
   if(data)memcpy(data,split_default[i],32);
  }
  pushbool(L,1);return 1;
 }
 long long layout=toint(L,2,&valid);
 if(!valid || layout<0 || layout>1)return luaerr(L,"Expected split layout zero or one");
 float value[8];
 for(int i=0;i<8;i++){
  int ok=0;double v=tonum(L,i+3,&ok);
  if(!ok || !(v>=0 && v<=1) || (i%4<2 && v<.01))return luaerr(L,"Invalid split rectangle");
  value[i]=(float)v;
 }
 float *data=split_rects(viewport,(int)layout);
 if(!data)split_line.on=0;
 else{
  if(!split_line.on || split_line.layout!=(int)layout || split_line.viewport!=viewport){
   memcpy(split_line.shown,value,sizeof(value));
   memcpy(data,value,sizeof(value));
  }
  split_line.on=1;split_line.layout=(int)layout;split_line.viewport=viewport;
  memcpy(split_line.goal,value,sizeof(value));
 }
 pushbool(L,data!=0);
 if(data)return 1;
 pushint(L,split_layouts);pushint(L,split_players);
 return 3;
}
static int camera_fill(lua_State *L){
 int valid=0;long long enabled=toint(L,1,&valid);
 if(!valid || (enabled!=0 && enabled!=1))return luaerr(L,"Expected fill-screen zero or one");
 double aspect=0;
 if(gettop(L)>=2){
  int ok=0;aspect=tonum(L,2,&ok);
  if(!ok || !(aspect>=0 && aspect<16))return luaerr(L,"Invalid fill-screen aspect");
 }
 if(game_thread && GetCurrentThreadId()!=game_thread)return luaerr(L,"Camera fill must run on the game thread");
 fill_split_view=(int)enabled;
 fill_aspect=enabled?(float)aspect:0;
 if(!enabled){restore_aspect(&aspect_overrides[0]);restore_aspect(&aspect_overrides[1]);}
 return 0;
}
/* Both views use the same camera actors of the level, and the game keeps in them where each
   camera is going. Besides the blend weight (0x2d0, already known) every number that one player's
   update changes in a camera is found by comparing it before and after, and from then on each
   player has their own copy. Only plain numbers (and the switches next to them) are kept apart:
   pointers, lists and identifiers are never touched. */
enum { shot_words=200, shot_blocks=8, shot_report=20 };
enum { shot_follow, shot_blend, shot_extra };
typedef struct { uint32_t *at; int count,label; } ShotBlock;
typedef struct {
 uint64_t weak;
 uintptr_t swapped;
 unsigned char first[5],second[5];
 int kind,tail,seen;
 unsigned char apart[shot_words];
 uint32_t before[shot_words],first_words[shot_words],second_words[shot_words],left[shot_words];
} SplitCameraActor;
static int shot_apart[shot_report],shot_apart_count; /* offsets found, for the log */
static int shot_shared[shot_report],shot_shared_count;
static void shot_note(int *list,int *count,int label){
 for(int i=0;i<*count;i++)if(list[i]==label)return;
 if(*count<shot_report)list[(*count)++]=label;
}
static int shot_span(ShotBlock *out,int n,uintptr_t base,int from,int to,int label){
 out[n].at=base?(uint32_t*)(base+from):0;
 out[n].count=to>from?(to-from)/4:0;
 out[n].label=label+from;
 return n+1;
}
/* SceneComponent: relative transform and velocity 0x11c, ComponentToWorld 0x1c0, camera lens 0x1f0. */
static int shot_component(ShotBlock *out,int n,uintptr_t actor,int offset){
 uintptr_t component=*(uintptr_t*)(actor+offset);
 if(!readable(component,0x1f4))component=0;
 n=shot_span(out,n,component,0x11c,0x14c,offset<<12);
 return shot_span(out,n,component,0x1c0,0x1f4,offset<<12);
}
static int shot_layout(const SplitCameraActor *entry,uintptr_t actor,ShotBlock *out){
 int n=0;
 if(entry->kind==shot_extra){
  n=shot_span(out,n,actor,0x27c,entry->tail,0);
  return shot_component(out,n,actor,0x260);
 }
 n=shot_span(out,n,actor,0x2d8,0x3b0,0);
 if(entry->kind==shot_blend)return n;
 n=shot_span(out,n,actor,0x44c,0x450,0);
 n=shot_span(out,n,actor,0x460,entry->tail,0);
 n=shot_component(out,n,actor,0x3b0);
 return shot_component(out,n,actor,0x3b8);
}
static int shot_number(uint32_t bits){
 float value;memcpy(&value,&bits,4);value=fabsf(value);
 return bits==0 || bits==0x80000000u || (value>=1e-6f && value<1e7f);
}
static int shot_switch(uint32_t bits){return !(bits&0xfefefefeu);}
static int shot_pointer(uint32_t low,uint32_t high){return high>=0x10 && high<=0x7fff && !(low&7);}
/* Words of one camera that the update just changed: adds the plain ones to `apart`. */
static void shot_learn(SplitCameraActor *entry,const ShotBlock *blocks,int count,int second){
 for(int pass=0;pass<3;pass++){
  int base=0;
  for(int b=0;b<count;b++){
   const uint32_t *now=blocks[b].at,*was=entry->before+base;
   unsigned char *apart=entry->apart+base;
   int size=blocks[b].count;
   base+=size;
   if(!now)continue;
   for(int i=0;i<size;i++){
    if(now[i]==was[i] || apart[i])continue;
    int plain;
    if(pass==0){
     int pair=((uintptr_t)(now+i)&4)?i-1:i+1;
     plain=shot_number(now[i]) && shot_number(was[i]);
     if(plain && pair>i && pair<size)
      plain=!shot_pointer(now[i],now[pair]) && !shot_pointer(was[i],was[pair]);
    }else plain=shot_switch(now[i]) && shot_switch(was[i]) &&
     ((i>0 && apart[i-1]) || (i+1<size && apart[i+1]));
    if(plain){
     apart[i]=1;
     int at=(int)(apart-entry->apart)+i;
     if(second)entry->first_words[at]=was[i];else entry->second_words[at]=was[i];
     shot_note(shot_apart,&shot_apart_count,blocks[b].label+i*4);
    }else if(pass==2)shot_note(shot_shared,&shot_shared_count,blocks[b].label+i*4);
   }
  }
 }
}
/* Before an update: put P2's own numbers in place if it is theirs, and remember what there is.
   A number that changed since the last update was moved by the level itself: that is for both. */
static void shot_begin(SplitCameraActor *entry,uintptr_t actor,int second){
 ShotBlock blocks[shot_blocks];
 int count=shot_layout(entry,actor,blocks),at=0;
 for(int b=0;b<count;b++)for(int i=0;i<blocks[b].count;i++,at++){
  uint32_t *word=blocks[b].at;
  if(!word)continue;
  if(entry->seen && entry->apart[at] && word[i]!=entry->left[at])entry->second_words[at]=word[i];
  if(second && entry->apart[at]){
   entry->first_words[at]=word[i];
   if(word[i]!=entry->second_words[at])word[i]=entry->second_words[at];
  }
  entry->before[at]=word[i];
 }
}
static void shot_end(SplitCameraActor *entry,uintptr_t actor,int second){
 ShotBlock blocks[shot_blocks];
 int count=shot_layout(entry,actor,blocks),at=0;
 shot_learn(entry,blocks,count,second);
 entry->seen=1;
 for(int b=0;b<count;b++)for(int i=0;i<blocks[b].count;i++,at++){
  uint32_t *word=blocks[b].at;
  if(!word)continue;
  if(second && entry->apart[at]){
   entry->second_words[at]=word[i];
   if(word[i]!=entry->first_words[at])word[i]=entry->first_words[at];
  }
  entry->left[at]=word[i];
 }
}
static SplitCameraActor *split_actors;
static size_t split_count,split_capacity;
static int split_updating,split_clear_pending;

static void clear_split_actors(void){
 if(split_updating){split_clear_pending=1;return;}
 free(split_actors);
 split_actors=NULL;
 split_count=split_capacity=0;
 split_clear_pending=0;
}

static uintptr_t resolve_camera_actor(uint64_t *weak){
 typedef void* (*ResolveWeak)(void*);
 return (uintptr_t)((ResolveWeak)(game+0xee2420))(weak);
}

static void register_split_actor(lua_State *L,uintptr_t actor,int kind){
 typedef void (*AssignWeak)(void*,void*);
 uint64_t weak=0;
 ((AssignWeak)(game+0xedfcc0))(&weak,(void*)actor);
 for(size_t i=0;i<split_count;i++)if(split_actors[i].weak==weak)return;
 if(split_count==split_capacity){
  size_t capacity=split_capacity?split_capacity*2:64;
  SplitCameraActor *expanded=realloc(split_actors,capacity*sizeof(*expanded));
  if(!expanded){luaerr(L,"Could not allocate split camera blend states");return;}
  split_actors=expanded;
  split_capacity=capacity;
 }
 SplitCameraActor *entry=&split_actors[split_count++];
 memset(entry,0,sizeof(*entry));
 entry->weak=weak;
 entry->kind=kind;
 /* The numbers a class adds after its last known property (UStruct::PropertiesSize 0x50). */
 int from=kind==shot_extra?0x27c:0x460,size=*(int*)(*(uintptr_t*)(actor+0x10)+0x50);
 entry->tail=kind==shot_blend || size<from || size>0x1000?from:size>from+0x120?from+0x120:size&~3;
 if(kind==shot_extra)return;
 /* Seed the secondary view from its current native tracks when split mode starts. */
 if(readable(second_view,0x26e4)){
  int count=*(int*)(second_view+0x26e0);
  uintptr_t list=*(uintptr_t*)(second_view+0x26d8);
  if(count>0 && count<=64 && readable(list,count*8))
   for(int i=0;i<count;i++)if(((uint64_t*)list)[i]==weak){
    float weight=1.0f/count;
    memcpy(entry->second,&weight,sizeof(weight));
    entry->second[4]=1;
    break;
   }
 }
}

static int split_camera_scan(lua_State *L){
 int valid=0;
 uintptr_t world=(uintptr_t)toint(L,1,&valid);
 if(!valid || !readable(world,0x158))return 0;
 uintptr_t blend_class=(uintptr_t)toint(L,2,&valid);
 if(!valid || GetCurrentThreadId()!=game_thread || camera_mode!=2 || split_updating)return 0;
 uintptr_t extra_class=gettop(L)>=3?(uintptr_t)toint(L,3,&valid):0;
 /* Use the world's loaded levels to include cameras owned by streamed sublevels. */
 uintptr_t levels=*(uintptr_t*)(world+0x148);
 int level_count=*(int*)(world+0x150);
 if(level_count<1 || level_count>1024 || !readable(levels,level_count*8))return 0;
 size_t retained=0;
 for(size_t i=0;i<split_count;i++)
  if(resolve_camera_actor(&split_actors[i].weak))split_actors[retained++]=split_actors[i];
 split_count=retained;
 /* FUObjectArray::ObjObjects and 64K-entry chunks of FUObjectItem. */
 unsigned char **chunks=*(unsigned char***)(game+0x3facb18);
 int objects=*(int*)(game+0x3facb2c);
 if(!chunks || objects<1 || objects>0x800000)return 0;
 for(int start=0;start<objects;start+=65536){
  unsigned char *item=chunks[start>>16];
  int end=objects-start<65536?objects-start:65536;
  if(!item)continue;
  for(int i=0;i<end;i++,item+=0x18){
   uintptr_t actor=*(uintptr_t*)item;
   if(!actor || (*(unsigned int*)(item+8)&0x30000000u))continue;
   uintptr_t type=*(uintptr_t*)(actor+0x10);
   int kind=type==dollhouse_class?shot_follow:type==blend_class?shot_blend:shot_extra;
   if(kind==shot_extra && (!extra_class || type!=extra_class))continue;
   uintptr_t level=*(uintptr_t*)(actor+0x20);
   for(int j=0;j<level_count;j++)
    if(((uintptr_t*)levels)[j]==level){register_split_actor(L,actor,kind);break;}
  }
 }
 pushint(L,split_count);
 return 1;
}

/* One player's camera update with their own state in every camera of the level. The actors
   always hold P1's; P2's is only there during P2's update. */
static void update_split_camera(CameraUpdate update,void *view,float delta,int second){
 if(split_updating){update(view,delta);return;}
 split_updating=1;
 for(size_t i=0;i<split_count;i++){
  SplitCameraActor *entry=&split_actors[i];
  entry->swapped=resolve_camera_actor(&entry->weak);
  if(!entry->swapped)continue;
  shot_begin(entry,entry->swapped,second);
  if(!second || entry->kind==shot_extra)continue;
  unsigned char *blend=(unsigned char*)(entry->swapped+0x2d0);
  memcpy(entry->first,blend,sizeof(entry->first));
  memcpy(blend,entry->second,sizeof(entry->second));
 }
 update(view,delta);
 for(size_t i=0;i<split_count;i++){
  SplitCameraActor *entry=&split_actors[i];
  if(!entry->swapped || resolve_camera_actor(&entry->weak)!=entry->swapped)continue;
  shot_end(entry,entry->swapped,second);
  if(!second || entry->kind==shot_extra)continue;
  unsigned char *blend=(unsigned char*)(entry->swapped+0x2d0);
  memcpy(entry->second,blend,sizeof(entry->second));
  memcpy(blend,entry->first,sizeof(entry->first));
 }
 split_updating=0;
 if(split_clear_pending)clear_split_actors();
}
/* While the camera is shared, P2's view stands still. When the screen splits it would start from
   where it was last time and travel to P2 in sight of everyone: that way is made at once, and the
   first image counts as a cut (bGameCameraCutThisFrame) so nothing of the old one is mixed in. */
static int second_settled,second_cut;
static void settle_second_view(CameraUpdate update,unsigned char *view){
 if(second_settled || !split_count)return;
 second_settled=1;
 for(int i=0;i<30;i++)update_split_camera(update,view,.1f,1);
 second_cut=1;
}
/* For the log: how often each view turned back on itself or jumped, as the game computed it. */
typedef struct { float last[5],step[5]; int frames,shakes,jumps; } ViewWatch;
static ViewWatch view_watches[2];
static void watch_view(const unsigned char *view,int index){
 ViewWatch *watch=&view_watches[index];
 const float *pov=(const float*)(view+0x1a20);
 float step[5],dot=0,size=0,before=0;
 for(int i=0;i<5;i++)step[i]=pov[i]-watch->last[i];
 for(int i=0;i<3;i++){dot+=step[i]*watch->step[i];size+=step[i]*step[i];before+=watch->step[i]*watch->step[i];}
 if(watch->frames>0 && size>150*150)watch->jumps++;
 else if(watch->frames>1){
  int turned=dot<0 && size>.25f && before>.25f && before<150*150;
  for(int i=3;i<5;i++)
   if(step[i]*watch->step[i]<0 && fabsf(step[i])>.1f && fabsf(watch->step[i])>.1f && fabsf(step[i])<90)turned=1;
  watch->shakes+=turned;
 }
 memcpy(watch->last,pov,sizeof(watch->last));
 memcpy(watch->step,step,sizeof(watch->step));
 watch->frames++;
}
static int shot_list(char *text,int room,const int *list,int count){
 int used=0;
 text[0]=0;
 for(int i=0;i<count && used<room-16;i++)
  used+=list[i]>>12?snprintf(text+used,room-used,"%s%x+%x",i?" ":"",list[i]>>12,list[i]&0xfff)
   :snprintf(text+used,room-used,"%s%x",i?" ":"",list[i]);
 return used;
}
/* split_report() -> frames, P1's shakes and jumps, P2's shakes and jumps, offsets kept apart,
   offsets that changed but are still shared. Starts counting again. */
static int split_report(lua_State *L){
 char text[shot_report*12+32];
 pushint(L,view_watches[0].frames);
 for(int i=0;i<2;i++){pushint(L,view_watches[i].shakes);pushint(L,view_watches[i].jumps);}
 memset(view_watches,0,sizeof(view_watches));
 shot_list(text,sizeof(text),shot_apart,shot_apart_count);pushstr(L,text);
 shot_list(text,sizeof(text),shot_shared,shot_shared_count);pushstr(L,text);
 return 7;
}

static int gameplay_view(unsigned char *view){
 return view && readable(primary,0x2b8) && readable((uintptr_t)view,0x2c52) &&
  *(uintptr_t*)(primary+0x248)==primary_pawn && *(uintptr_t*)(primary+0x2b0)==(uintptr_t)view &&
  *(uintptr_t*)(view+0x218)==primary && *(uintptr_t*)(view+0xe30)==primary_pawn &&
  !*(uintptr_t*)(view+0x1410) && !view[0x2b60] && !view[0x2c50] && !view[0x2c51];
}

static int follows_players(uintptr_t actor){
 if(!readable(actor,0x41c) || *(uintptr_t*)(actor+0x10)!=dollhouse_class ||
    !*(unsigned char*)(actor+0x22c) || !(*(float*)(actor+0x418)>.05f))return 0;
 uintptr_t volume=*(uintptr_t*)(actor+0x3c8);
 if(!volume)volume=*(uintptr_t*)(actor+0x3c0);
 if(!readable(volume,0x404))return 0;
 /* BoxComponent::GetScaledBoxExtent multiplies the box by ComponentToWorld.Scale3D. */
 float extent_x=*(float*)(volume+0x3f8) * *(float*)(volume+0x1e0);
 float extent_y=*(float*)(volume+0x3fc) * *(float*)(volume+0x1e4);
 return extent_x>=20 || extent_y>=20;
}

/* Shared focus, the way Another Me does it: while the game computes P1's view, P1 seems to be
   between both players. The game's camera does the rest, with its own rails, limits and
   smoothing. Only the root's ComponentToWorld translation (0x1d0, between the rotation 0x1c0 and
   the scale 0x1e0) changes, and only during that call. */
static float focus_weight,focus_limit,focus_first[3],focus_second[3],focus_delta[3];
static float focus_saved[3],focus_fed[3];
static uintptr_t focus_root;
static DWORD focus_stamp;
static float length3(const float *v){return sqrtf(v[0]*v[0]+v[1]*v[1]+v[2]*v[2]);}
static void clear_focus(void){focus_delta[0]=focus_delta[1]=focus_delta[2]=0;}
static void rotate3(const float *q,const float *v,float *out,int back){
 float x=back?-q[0]:q[0],y=back?-q[1]:q[1],z=back?-q[2]:q[2],w=q[3];
 float tx=2*(y*v[2]-z*v[1]),ty=2*(z*v[0]-x*v[2]),tz=2*(x*v[1]-y*v[0]);
 out[0]=v[0]+w*tx+y*tz-z*ty;
 out[1]=v[1]+w*ty+z*tx-x*tz;
 out[2]=v[2]+w*tz+x*ty-y*tx;
}
/* Part of `move` that stays inside the player volume of one camera. P1 may already be outside:
   then the focus may stay there, but never goes further out. */
static int inside_shot(uintptr_t actor,const float *first,const float *move,float *kept){
 if(!readable(actor,0x2c0))return 0;
 uintptr_t type=*(uintptr_t*)(actor+0x10);
 /* Follow cameras and blend volumes share CameraActorBase (UStruct::SuperStruct 0x40). */
 if(type!=dollhouse_class && (!readable(type,0x48) || !readable(dollhouse_class,0x48) ||
    *(uintptr_t*)(type+0x40)!=*(uintptr_t*)(dollhouse_class+0x40)))return 0;
 uintptr_t volume=*(uintptr_t*)(actor+0x220);
 if(!volume)volume=*(uintptr_t*)(actor+0x218);
 if(!readable(volume,0x404))return 0;
 const float *rotation=(float*)(volume+0x1c0),*center=(float*)(volume+0x1d0);
 const float *scale=(float*)(volume+0x1e0),*box=(float*)(volume+0x3f8);
 float from[3],start[3],step[3];
 for(int i=0;i<3;i++)from[i]=first[i]-center[i];
 rotate3(rotation,from,start,1);
 rotate3(rotation,move,step,1);
 for(int i=0;i<3;i++){
  float extent=fabsf(box[i]*scale[i]);
  if(!(extent<1e6f))return 0;
  float low=start[i]<-extent?start[i]:-extent,high=start[i]>extent?start[i]:extent;
  float end=start[i]+step[i];
  end=end<low?low:end>high?high:end;
  step[i]=end-start[i];
 }
 rotate3(rotation,step,kept,0);
 return 1;
}
/* Where the focus should be, measured from P1: towards P2 without leaving the current shot. */
static void focus_goal(unsigned char *view,const float *first,float *goal){
 goal[0]=goal[1]=goal[2]=0;
 if(!(focus_weight>0) || GetTickCount()-focus_stamp>300)return;
 int count=*(int*)(view+0x26e0);
 uintptr_t list=*(uintptr_t*)(view+0x26d8);
 if(count<1 || count>16 || !readable(list,count*8))return;
 float move[3],best=0;
 for(int i=0;i<3;i++)move[i]=(focus_second[i]-focus_first[i])*focus_weight;
 float size=length3(move);
 if(!(size>0 && size<1e5f))return;
 if(size>focus_limit)for(int i=0;i<3;i++)move[i]*=focus_limit/size;
 for(int i=0;i<count;i++){
  float kept[3];
  if(!inside_shot(resolve_camera_actor((uint64_t*)(list+i*8)),first,move,kept))continue;
  float reach=length3(kept);
  if(reach>best){best=reach;memcpy(goal,kept,sizeof(kept));}
 }
}
static void feed_focus(unsigned char *view,float delta){
 focus_root=0;
 if(camera_mode!=1 || !owns_second() || !gameplay_view(view) || (view[0x26a1]&4) || view[0x1a54] ||
    !readable(primary_pawn,0x138)){clear_focus();return;}
 uintptr_t root=*(uintptr_t*)(primary_pawn+0x130);
 if(!readable(root,0x1f0)){clear_focus();return;}
 float *location=(float*)(root+0x1d0),apart[3],goal[3];
 /* Lua gives P1's position too: anywhere else means this is not the value the camera reads. */
 for(int i=0;i<3;i++)apart[i]=location[i]-focus_first[i];
 if(!(length3(apart)<400)){clear_focus();return;}
 focus_goal(view,location,goal);
 float share=ease_share(delta);
 for(int i=0;i<3;i++)focus_delta[i]+=(goal[i]-focus_delta[i])*share;
 if(length3(focus_delta)<.05f){
  if(length3(goal)==0)clear_focus();
  return;
 }
 for(int i=0;i<3;i++){
  focus_saved[i]=location[i];
  location[i]+=focus_delta[i];
  focus_fed[i]=location[i];
 }
 focus_root=root;
}
static void take_back_focus(void){
 if(!focus_root)return;
 float *location=(float*)(focus_root+0x1d0);
 /* If the game moved P1 meanwhile, keep that movement. */
 for(int i=0;i<3;i++)location[i]=location[i]==focus_fed[i]?focus_saved[i]:location[i]-focus_delta[i];
 focus_root=0;
}

static int camera_tracks(unsigned char *view,uintptr_t tracks[2]){
 if(!gameplay_view(view) || (view[0x26a1]&4) || view[0x1a54])return 0;
 int count=*(int*)(view+0x26e0);
 uintptr_t list=*(uintptr_t*)(view+0x26d8);
 if(count<1 || count>2 || !readable(list,count*8))return 0;
 typedef void* (*ResolveWeak)(void*);
 for(int i=0;i<count;i++){
  tracks[i]=(uintptr_t)((ResolveWeak)(game+0xee2420))((void*)(list+i*8));
  if(!follows_players(tracks[i]))return 0;
 }
 return count;
}

static void restore_fov(void){
 if(zoom_applied>0 && readable(first_view,0x1a3c)){
  unsigned char *view=(unsigned char*)first_view;
  if(*(uintptr_t*)(view+0x218)==primary && *(float*)(view+0x1a10)==applied_time &&
     *(float*)(view+0x1a38)==applied_fov)
   *(float*)(view+0x1a38)=original_fov;
 }
 zoom_applied=0;
}

static void camera_update(void *camera,float delta){
 CameraUpdate update=(CameraUpdate)(game+0x52a750);
 if(GetCurrentThreadId()!=game_thread || !second_view){
  update(camera,delta);return;
 }
 unsigned char *view=camera;
 if((uintptr_t)view==second_view && owns_second() &&
    *(uintptr_t*)(owner+0x2b0)==second_view && *(uintptr_t*)(view+0x218)==owner){
  if(second_cut){view[0x26a1]&=~4;second_cut=0;}
  if(camera_mode==2){
   restore_split_aim(1);
   restore_aspect(&aspect_overrides[1]);
   settle_second_view(update,view);
   update_split_camera(update,view,delta,1);
   if(second_cut)view[0x26a1]|=4;
   watch_view(view,1);
   apply_aspect(view,1);
   ease_split_aim(1,delta);
   if(first_person_on[1])apply_first_person(view,1);else apply_split_aim(view,1);
   return;
  }
  if(gameplay_view((unsigned char*)first_view))update=(CameraUpdate)(game+0x2009190);
 }
 if((uintptr_t)view!=first_view){
  update(camera,delta);return;
 }
 restore_fov();
 restore_split_aim(0);
 restore_aspect(&aspect_overrides[0]);
 feed_focus(view,delta);
 if(camera_mode==2){update_split_camera(update,view,delta,0);watch_view(view,0);}
 else update(camera,delta);
 take_back_focus();
 apply_aspect(view,0);
 if(first_person_on[0] && camera_mode==2){apply_first_person(view,0);return;}
 ease_split_aim(0,delta);
 if(split_aims[0].factor>0 && camera_mode==2){apply_split_aim(view,0);return;}
 float share=ease_share(delta);
 zoom_eased+=(zoom_request-zoom_eased)*share;
 if(zoom_request<=0 && zoom_eased<.0005f)zoom_eased=0;
 if(zoom_eased<=0 || !owns_second())return;
 uintptr_t tracks[2];
 int count=camera_tracks(view,tracks);
 int continuous=0;
 for(int i=0;i<count;i++)
  if(tracks[i]==zoom_tracks[0] || tracks[i]==zoom_tracks[1])continuous=1;
 if(!continuous)return;
 float fov=*(float*)(view+0x1a38);
 if(!(fov>20 && fov<80))return;
 const double half_rad=0.008726646259971648;
 double lens=tan(fov*half_rad);
 original_fov=fov;
 applied_fov=(float)(atan(lens*(1+zoom_eased))/half_rad);
 if(applied_fov>80)applied_fov=80;
 applied_time=*(float*)(view+0x1a10);
 *(float*)(view+0x1a38)=applied_fov;
 zoom_applied=(float)(tan(applied_fov*half_rad)/lens-1);
}

static int replace_camera_update(void *volatile *slot,void *old_handler,void *new_handler){
 DWORD original,unused;
 if(!VirtualProtect((void*)slot,sizeof(*slot),PAGE_READWRITE,&original))return 0;
 void *previous=InterlockedCompareExchangePointer(slot,new_handler,old_handler);
 VirtualProtect((void*)slot,sizeof(*slot),original,&unused);
 return previous==old_handler;
}

static int first_person(lua_State *L){
 int valid=0;
 long long index=toint(L,1,&valid);
 if(!valid || index<0 || index>1)return luaerr(L,"Expected first person view zero or one");
 if(game_thread && GetCurrentThreadId()!=game_thread)return luaerr(L,"First person must run on the game thread");
 if(gettop(L)<8){first_person_on[index]=0;return 0;}
 float value[7];
 for(int i=0;i<7;i++){
  int ok=0;double v=tonum(L,i+2,&ok);
  if(!ok || !(v>-1e7 && v<1e7))return luaerr(L,"Invalid first person view");
  value[i]=(float)v;
 }
 if(!(value[6]>20 && value[6]<130))return luaerr(L,"Invalid first person field of view");
 memcpy(first_person_pov[index],value,sizeof(value));
 first_person_on[index]=1;
 return 0;
}

static int shared_camera(lua_State *L){
 int valid=0;
 long long enabled=toint(L,1,&valid);
 if(!valid || enabled<0 || enabled>2)return luaerr(L,"Expected camera mode zero, one or two");
 if(game_thread && GetCurrentThreadId()!=game_thread)
  return luaerr(L,"The shared camera must run on the bound game thread");
 if(!enabled){
  first_person_on[0]=first_person_on[1]=0;
  split_aims[0].factor=split_aims[1].factor=split_goals[0].factor=split_goals[1].factor=0;
  restore_split_aim(0);restore_split_aim(1);
  restore_aspect(&aspect_overrides[0]);restore_aspect(&aspect_overrides[1]);
  restore_fov();
  focus_weight=0;clear_focus();
  first_view=second_view=dollhouse_class=zoom_tracks[0]=zoom_tracks[1]=0;
  zoom_request=zoom_eased=0;
  camera_mode=0;
  second_settled=0;
  clear_split_actors();
  if(camera_update_slot && replace_camera_update(camera_update_slot,(void*)camera_update,game+0x52a750))
   camera_update_slot=NULL;
  return 0;
 }
 checked(L);
 uintptr_t follow_class=(uintptr_t)toint(L,2,&valid);
 if(!valid || !readable(follow_class,0x28))return luaerr(L,"Expected Dollhouse camera class");
 if(!readable(primary,0x2b8))return luaerr(L,"The primary controller is unavailable");
 uintptr_t first_camera=*(uintptr_t*)(primary+0x2b0);
 uintptr_t second_camera=*(uintptr_t*)(owner+0x2b0);
 if(!readable(first_camera,0x220) || !readable(second_camera,0x220) ||
    first_camera==second_camera || *(uintptr_t*)(second_camera+0x218)!=owner)
  return luaerr(L,"The secondary camera is unavailable");
 uintptr_t table=*(uintptr_t*)second_camera;
 if(table!=*(uintptr_t*)first_camera || table!=(uintptr_t)(game+0x2cfd720))
  return luaerr(L,"Unexpected Helios camera vtable");
 void *volatile *slot=(void *volatile *)(table+0x700);
 if(camera_update_slot!=slot || *slot!=(void*)camera_update){
  if(!replace_camera_update(slot,game+0x52a750,(void*)camera_update))
   return luaerr(L,"The camera update already has a different handler");
  camera_update_slot=slot;
 }
 first_view=first_camera;
 second_view=second_camera;
 dollhouse_class=follow_class;
 if(enabled!=2 || camera_mode!=2)second_settled=0;
 camera_mode=(int)enabled;
 return 0;
}

static int camera_track(lua_State *L){
 if(!second_view || GetCurrentThreadId()!=game_thread || !owns_second())return 0;
 uintptr_t tracks[2]={0,0};
 if(!camera_tracks((unsigned char*)first_view,tracks))return 0;
 if(tracks[1] && tracks[1]<tracks[0]){
  uintptr_t first=tracks[0];tracks[0]=tracks[1];tracks[1]=first;
 }
 pushint(L,tracks[0]);
 pushint(L,(long long)(zoom_applied*10000+.5f));
 if(!tracks[1])return 2;
 pushint(L,tracks[1]);
 return 3;
}

static int camera_zoom(lua_State *L){
 int valid=0;
 double amount=tonum(L,1,&valid);
 if(!valid || !(amount>=0 && amount<=.46))return luaerr(L,"Invalid shared camera zoom");
 uintptr_t track=(uintptr_t)toint(L,2,&valid);
 if(!valid)return luaerr(L,"Expected camera track address");
 uintptr_t blend=(uintptr_t)toint(L,3,&valid);
 if(!valid)return luaerr(L,"Expected blended camera track address");
 if(GetCurrentThreadId()!=game_thread)return 0;
 zoom_request=track? (float)amount : 0;
 zoom_tracks[0]=track;
 zoom_tracks[1]=blend;
 /* No track: a cut or a scene. The game's own view comes back at once, nothing to ease. */
 if(!track){
  zoom_eased=0;restore_fov();
 }
 return 0;
}

/* camera_focus(weight, limit, x1,y1,z1, x2,y2,z2): how far from P1 towards P2 the game's camera
   looks (0 = P1, 0.5 = the middle), at most `limit` cm. Lua renews it every tick. Returns the
   cm the focus is really away from P1. */
static int camera_focus(lua_State *L){
 float value[8];
 for(int i=0;i<8;i++){
  int valid=0;double v=tonum(L,i+1,&valid);
  if(!valid || !(v>-1e7 && v<1e7))return luaerr(L,"Invalid shared camera focus");
  value[i]=(float)v;
 }
 if(!(value[0]>=0 && value[0]<=.5f && value[1]>=0))return luaerr(L,"Invalid shared camera weight");
 if(GetCurrentThreadId()!=game_thread)return 0;
 focus_weight=value[0];focus_limit=value[1];
 memcpy(focus_first,value+2,sizeof(focus_first));
 memcpy(focus_second,value+5,sizeof(focus_second));
 focus_stamp=GetTickCount();
 pushint(L,(long long)(length3(focus_delta)+.5f));
 return 1;
}

static int use_item(lua_State *L){
 checked(L);int valid=0;long long held=toint(L,1,&valid);
 if(!valid || (held!=0 && held!=1))return luaerr(L,"Expected use button state zero or one");
 typedef void (*Action)(void*);
 ((Action)(game+(held?0xae09e0:0xae0a70)))((void*)owner);
 pushbool(L,1);return 1;
}
static int jump(lua_State *L){
 checked(L);int valid=0;long long held=toint(L,1,&valid);
 if(!valid || (held!=0 && held!=1))return luaerr(L,"Expected jump button state zero or one");
 typedef void (*Action)(void*);
 /* Use the jump binding. P2's throw has its own input. */
 ((Action)(game+(held?0xadffa0:0xae0060)))((void*)owner);
 pushbool(L,1);return 1;
}
static int gadget(lua_State *L){
 checked(L);int valid=0;long long command=toint(L,1,&valid);
 if(!valid || command<0 || command>2)return luaerr(L,"Expected equipment input 0, 1 or 2");
 typedef void (*Action)(void*);
 /* Match EquipItem1, EquipItem2 and their shared release in Helios. */
 const unsigned long handlers[]={0xae4c40,0xafcae0,0xafcb30};
 ((Action)(game+handlers[command]))((void*)owner);
 if(command==2)((Action)(game+0xafcb80))((void*)owner);
 pushbool(L,1);return 1;
}
static int raw_move(lua_State *L){
 checked(L);int okx=0,oky=0,okw=0,okv=0;
 double x=tonum(L,1,&okx),y=tonum(L,2,&oky);
 double wx=tonum(L,3,&okw),wy=tonum(L,4,&okv);
 if(!okx || !oky || !okw || !okv || !(x>=-1 && x<=1 && y>=-1 && y<=1 && wx>=-1 && wx<=1 && wy>=-1 && wy<=1))return luaerr(L,"Expected normalized raw and world movement axes");
 /* This is Controller's local input, in addition to AIAnimator's world move.
  * Fixed keys are the four vector inputs written by ProcessPlayerInput. */
 /* Helios' raw vector is forward/right/up, not horizontal/vertical/up:
  * AxisLocomotionX adds (0,x,0), AxisLocomotionY adds (y,0,0). */
 float value[3]={(float)y,(float)x,0},world[3]={(float)wx,(float)wy,0};
 void *wrapper=(void*)*(uintptr_t*)(pawn+0x670);
 void *board=(void*)*(uintptr_t*)((unsigned char*)wrapper+0x28);
 typedef void (*SetVector)(void*,void*,const float*);
 ((SetVector)(game+0x9a05a0))(board,game+0x3eb7360,world);
 ((SetVector)(game+0x9a05a0))(board,game+0x3eb73c0,value);
 pushbool(L,1);return 1;
}
/* Right stick of P2: Helios' player controller writes the same pair from
 * AxisLookX/Y. FacingInputVector (world) aims the flashlight and the raw one
 * also feeds HeliosCameraLookAroundModifier of the camera that owns this pawn,
 * so only P2's own split view looks around; P1's shared camera reads P1. */
static int raw_face(lua_State *L){
 checked(L);int okx=0,oky=0,okw=0,okv=0;
 double x=tonum(L,1,&okx),y=tonum(L,2,&oky);
 double wx=tonum(L,3,&okw),wy=tonum(L,4,&okv);
 if(!okx || !oky || !okw || !okv || !(x>=-1 && x<=1 && y>=-1 && y<=1 && wx>=-1 && wx<=1 && wy>=-1 && wy<=1))return luaerr(L,"Expected normalized raw and world facing axes");
 /* AxisLookX adds (0,x,0) and AxisLookY (y,0,0), as with locomotion. */
 float value[3]={(float)y,(float)x,0},world[3]={(float)wx,(float)wy,0};
 void *wrapper=(void*)*(uintptr_t*)(pawn+0x670);
 void *board=(void*)*(uintptr_t*)((unsigned char*)wrapper+0x28);
 typedef void (*SetVector)(void*,void*,const float*);
 ((SetVector)(game+0x9a05a0))(board,game+0x3eb73f0,world);
 ((SetVector)(game+0x9a05a0))(board,game+0x3eb7420,value);
 pushbool(L,1);return 1;
}
static int foreground(lua_State *L){
 DWORD process=0;GetWindowThreadProcessId(GetForegroundWindow(),&process);
 pushbool(L,process==GetCurrentProcessId());return 1;
}
/* Physical input remains observable while a rescue owns P1's controller tick. */
static int key_down(lua_State *L){
 int valid=0;long long key=toint(L,1,&valid);
 if(!valid || key<1 || key>254)return luaerr(L,"Expected Windows virtual key from 1 to 254");
 DWORD process=0;GetWindowThreadProcessId(GetForegroundWindow(),&process);
 pushbool(L,process==GetCurrentProcessId() && (GetAsyncKeyState((int)key)&0x8000)!=0);
 return 1;
}

/* Helios applies only the top input context. Recover P1's existing bindings
 * after travel without rerunning BeginPlay or clearing a live menu context. */
typedef struct { uintptr_t bindings; uint64_t weak_controller; } InputContext;
typedef struct { InputContext *entries; int count,capacity; } InputContextStack;
static int primary_input(lua_State *L){
 int valid=0;
 uintptr_t controller=(uintptr_t)toint(L,1,&valid);
 if(!valid || !readable(controller,0x620))return 0;
 uintptr_t second=(uintptr_t)toint(L,2,&valid);
 if(!valid || second==controller || !readable(second,0x620))second=0;
 if(second){
  uintptr_t second_local=*(uintptr_t*)(second+0x290);
  if(!readable(second_local,0xc0) || *(int*)(second_local+0xb8)!=1)second=0;
 }
 uintptr_t local=*(uintptr_t*)(controller+0x290);
 uintptr_t body=*(uintptr_t*)(controller+0x248);
 uintptr_t input=*(uintptr_t*)(controller+0xf8);
 if(!readable(local,0xc0) || *(int*)(local+0xb8)!=0 || !readable(body,0x258)
  || *(uintptr_t*)(body+0x250)!=controller || *(uintptr_t*)(controller+0x618)!=body
  || !readable(input,0x120))return 0;
 int actions=*(int*)(input+0x118),axes=*(int*)(input+0xd8);
 if(actions>0 && axes>0){pushint(L,0);return 1;}
 int source_actions=*(int*)(controller+0x570),source_axes=*(int*)(controller+0x580);
 if(source_actions<=0 || source_actions>256 || source_axes<=0 || source_axes>256)return 0;
 uintptr_t helios=(uintptr_t)((void* (*)(void))(game+0xb1c7f0))();
 if(!readable(helios,0x40))return 0;
 InputContextStack *stack=*(InputContextStack**)(helios+0x38);
 if(!readable((uintptr_t)stack,sizeof(*stack)) || stack->count<0 || stack->count>128
  || stack->capacity<stack->count)return 0;
 if(stack->count && !readable((uintptr_t)stack->entries,(size_t)stack->count*sizeof(InputContext)))return 0;
 int ours=-1;
 for(int i=stack->count-1;i>=0;--i){
  InputContext *entry=&stack->entries[i];
  void *live_controller=((void* (*)(void*))(game+0xee2420))(&entry->weak_controller);
  if(!live_controller)continue;
  if(second && (uintptr_t)live_controller==second && entry->bindings==second+0x568)continue;
  if((uintptr_t)live_controller!=controller || entry->bindings!=controller+0x568)return 0;
  ours=i;
  break;
 }
 while(stack->count>ours+1){
  InputContext discarded;
  int count=stack->count;
  ((void (*)(void*,void*))(game+0xb27280))(stack,&discarded);
  if(stack->count>=count)return 0;
 }
 if(ours>=0){
  ((void (*)(void*,int))(game+0xb11ee0))(stack,ours);
 }else{
  uint64_t weak=0;
  ((void (*)(void*,void*))(game+0xedfcc0))(&weak,(void*)controller);
  ((void (*)(void*,void*,uint64_t))(game+0xb27c70))(stack,(void*)(controller+0x568),weak);
 }
 input=*(uintptr_t*)(controller+0xf8);
 if(readable(input,0x120) && *(int*)(input+0x118)>0 && *(int*)(input+0xd8)>0){pushint(L,1);return 1;}
 return 0;
}
static int menu_pointer(lua_State *L){
 HWND window=GetForegroundWindow();
 DWORD process=0;
 POINT position;
 RECT client;
 CURSORINFO cursor={0};
 GetWindowThreadProcessId(window,&process);
 if(process!=GetCurrentProcessId() || !GetCursorPos(&position)
  || !ScreenToClient(window,&position) || !GetClientRect(window,&client))return 0;
 if(client.right<=0 || client.bottom<=0)return 0;
 cursor.cbSize=sizeof(cursor);
 pushint(L,position.x);pushint(L,position.y);
 pushint(L,client.right);pushint(L,client.bottom);
 pushbool(L,!GetCursorInfo(&cursor) || ((cursor.flags&CURSOR_SHOWING)!=0 && cursor.hCursor!=NULL));
 return 5;
}
int play_heartbeat_wave(double volume);
int stop_heartbeat_wave(void);
static int heartbeat(lua_State *L){
 int valid=0;
 double volume=tonum(L,1,&valid);
 if(!valid || !(volume>=0 && volume<=1))return luaerr(L,"Heartbeat volume must be between zero and one");
 pushbool(L,play_heartbeat_wave(volume));return 1;
}
static int stop_heartbeat(lua_State *L){
 pushbool(L,stop_heartbeat_wave());return 1;
}
static int key_ids(lua_State *L){
 const unsigned long offsets[]={0x3eb7360,0x3eb73c0,0x3eb73f0,0x3eb7420,0x3eb7ae0,0x3eb8920};
 for(int i=0;i<6;i++)pushint(L,*(unsigned int*)(game+offsets[i]+32));
 return 6;
}
static void field(lua_State *L,const char *name,LuaFn fn){pushfn(L,fn,0);setfield(L,-2,name);}
__declspec(dllexport) int luaopen_ln2_native(lua_State *L){
 unsigned char *runtime=(unsigned char*)GetModuleHandleW(L"UE4SS.dll");
 game=(unsigned char*)GetModuleHandleW(NULL);
 if(!identity(runtime,UE4SS_TIMESTAMP,UE4SS_IMAGE_SIZE))return 0;
 #define API(name,variable) variable=(void*)(runtime+RVA_##name)
 API(lua_gettop,gettop);
 API(lua_tointegerx,toint);API(lua_tonumberx,tonum);API(lua_pushboolean,pushbool);
 API(lua_pushinteger,pushint);API(lua_pushstring,pushstr);API(lua_pushcclosure,pushfn);
 API(lua_createtable,newtable);API(lua_setfield,setfield);API(luaL_error,luaerr);
 if(!identity(game,GAME_TIMESTAMP,GAME_IMAGE_SIZE))return luaerr(L,"Unsupported Little Nightmares II build");
 const unsigned char signature[]={0x40,0x53,0x48,0x83,0xec,0x40,0x0f,0x29,0x74,0x24,0x30};
 if(memcmp(game+0xae0510,signature,sizeof(signature))!=0)return luaerr(L,"Native crouch signature does not match");
 /* The slide handler shares the crouch prologue. Without it P2 still crouches. */
 const unsigned char slide_key[]={0x48,0x8d,0x15,0x88,0x76,0x3d,0x03};
 slide_ready=memcmp(game+0xae0460,signature,sizeof(signature))==0
  && memcmp(game+0xae04e1,slide_key,sizeof(slide_key))==0;
 newtable(L,0,28);
 field(L,"bind",bind_owner);field(L,"crouch",crouch);field(L,"use_item",use_item);
 field(L,"six_crouch",six_crouch);
 field(L,"readable_queries",readable_stats);
 field(L,"jump",jump);
 field(L,"vent",route_vent);
 field(L,"cage",route_cage);
 field(L,"route_actor",route_actor);
 field(L,"route_keep_reads",route_keep_reads);
 field(L,"pawn_board",pawn_board);
 field(L,"route_frames",route_frames);
 field(L,"route_slot",route_slot);
 field(L,"route_clear",route_clear);
 field(L,"route_active",route_active);
 field(L,"route_hit_reads",route_hit_reads);
 field(L,"route_music_box",route_music_box);
 field(L,"subject_observe",subject_observe);
 field(L,"subject_next",subject_next);
 field(L,"subject_stats",subject_stats);
 field(L,"subject_grabs",subject_grabs);
 field(L,"school_escort",school_escort);
 field(L,"school_escort_reads",school_escort_reads);
 field(L,"shared_camera",shared_camera);
 field(L,"camera_tracks",camera_track);
 field(L,"split_camera_scan",split_camera_scan);
 field(L,"camera_zoom",camera_zoom);
 field(L,"camera_focus",camera_focus);
 field(L,"camera_fill",camera_fill);
 field(L,"first_person",first_person);
 field(L,"split_aim",split_aim);
 field(L,"split_rect",split_rect);
 field(L,"split_report",split_report);
 field(L,"gadget",gadget);
 field(L,"raw_move",raw_move);field(L,"key_ids",key_ids);
 field(L,"raw_face",raw_face);
 field(L,"foreground",foreground);
 field(L,"key_down",key_down);
 field(L,"primary_input",primary_input);
 field(L,"menu_pointer",menu_pointer);
 field(L,"gamepad",read_gamepad);
 field(L,"heartbeat",heartbeat);field(L,"stop_heartbeat",stop_heartbeat);
 pushstr(L,"Helios original / guarded P2 adapter with event instigators, school escort and subject observation");setfield(L,-2,"version");
 return 1;
}
