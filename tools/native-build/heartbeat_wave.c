/* Short, self-contained PCM cue for the local separation warning. */
#include <windows.h>
#include <math.h>
#include <string.h>

/* The TinyCC Windows SDK does not ship mmeapi.h. */
#pragma pack(push, 1)
typedef struct {
 WORD tag,channels;
 DWORD sample_rate,bytes_per_second;
 WORD block_align,bits,extra_size;
} WaveFormat;
#pragma pack(pop)

typedef struct {
 char *data;
 DWORD length,recorded;
 DWORD_PTR user;
 DWORD flags,loops;
 void *next;
 DWORD_PTR reserved;
} WaveBuffer;

typedef UINT (WINAPI *WaveOpen)(HANDLE*,UINT,const WaveFormat*,DWORD_PTR,DWORD_PTR,DWORD);
typedef UINT (WINAPI *WaveBlock)(HANDLE,WaveBuffer*,UINT);
typedef UINT (WINAPI *WaveDevice)(HANDLE);
static WaveOpen open_wave;
static WaveBlock prepare_wave,write_wave,unprepare_wave;
static WaveDevice reset_wave,close_wave;
static HANDLE device;
static WaveBuffer buffer;
static int prepared;
enum { SAMPLE_RATE=22050, SAMPLE_COUNT=5*SAMPLE_RATE, CLIP_LIMIT=10*SAMPLE_RATE };
static short samples[SAMPLE_COUNT];
static short clip[CLIP_LIMIT];
static DWORD clip_count;
static short scaled[CLIP_LIMIT];
static void clip_out(DWORD i,double volume){scaled[i]=(short)(clip[i]*volume);}

static int load_wave(void){
 static HMODULE library;
 if(!library){
  library=LoadLibraryExW(L"winmm.dll",NULL,0x00000800); /* System32. */
  if(!library)return 0;
  open_wave=(WaveOpen)GetProcAddress(library,"waveOutOpen");
  prepare_wave=(WaveBlock)GetProcAddress(library,"waveOutPrepareHeader");
  write_wave=(WaveBlock)GetProcAddress(library,"waveOutWrite");
  unprepare_wave=(WaveBlock)GetProcAddress(library,"waveOutUnprepareHeader");
  reset_wave=(WaveDevice)GetProcAddress(library,"waveOutReset");
  close_wave=(WaveDevice)GetProcAddress(library,"waveOutClose");
 }
 return open_wave&&prepare_wave&&write_wave&&unprepare_wave&&reset_wave&&close_wave;
}

int stop_heartbeat_wave(void){
 if(!device)return 1;
 if(reset_wave(device))return 0;
 if(prepared && unprepare_wave(device,&buffer,sizeof(buffer)))return 0;
 prepared=0;
 if(close_wave(device))return 0;
 device=NULL;
 return 1;
}

static double mix[SAMPLE_COUNT];

/* Low, muffled beat, as if heard from inside the body. */
static void add_thud(double start,double strength){
 int first=(int)(start*SAMPLE_RATE),length=SAMPLE_RATE*30/100;
 for(int i=0;i<length && first+i<SAMPLE_COUNT;i++){
  double t=(double)i/SAMPLE_RATE;
  double envelope=(1-exp(-90*t))*exp(-18*t);
  double phase=6.28318530718*(60*t-40*t*t);
  /* Harmonics so small speakers still carry the beat. */
  mix[first+i]+=strength*envelope*(sin(phase)+.6*sin(2*phase)+.35*sin(3*phase));
 }
}

/* latido.wav next to this DLL: mono, 22050 Hz, 16-bit PCM, up to 10 s.
   It loops for as long as the warning lasts. */
static int load_clip(void){
 static int tried;
 if(tried)return clip_count>0;
 tried=1;
 HMODULE self=NULL;
 WCHAR path[MAX_PATH];
 /* Resolved at run time: the TinyCC headers may not declare it. */
 typedef BOOL (WINAPI *ModuleFrom)(DWORD,LPCWSTR,HMODULE*);
 ModuleFrom module_from=(ModuleFrom)GetProcAddress(GetModuleHandleW(L"kernel32.dll"),"GetModuleHandleExW");
 if(!module_from||!module_from(6,(LPCWSTR)(void*)&load_clip,&self))return 0; /* FROM_ADDRESS|UNCHANGED_REFCOUNT */
 DWORD length=GetModuleFileNameW(self,path,MAX_PATH);
 if(!length||length>=MAX_PATH)return 0;
 while(length && path[length-1]!='\\' && path[length-1]!='/')length--;
 if(length+11>=MAX_PATH)return 0;
 memcpy(path+length,L"latido.wav",11*sizeof(WCHAR));
 HANDLE file=CreateFileW(path,GENERIC_READ,FILE_SHARE_READ,NULL,OPEN_EXISTING,0,NULL);
 if(file==INVALID_HANDLE_VALUE)return 0;
 static unsigned char raw[44+2*CLIP_LIMIT+4096];
 DWORD got=0;
 BOOL ok=ReadFile(file,raw,sizeof(raw),&got,NULL);
 CloseHandle(file);
 if(!ok||got<44||memcmp(raw,"RIFF",4)||memcmp(raw+8,"WAVE",4))return 0;
 int format_ok=0;
 DWORD at=12;
 while(at+8<=got){
  DWORD size=raw[at+4]|raw[at+5]<<8|raw[at+6]<<16|(DWORD)raw[at+7]<<24;
  const unsigned char *body=raw+at+8;
  if(!memcmp(raw+at,"fmt ",4) && size>=16 && at+8+16<=got){
   WORD tag=body[0]|body[1]<<8,channels=body[2]|body[3]<<8,bits=body[14]|body[15]<<8;
   DWORD rate=body[4]|body[5]<<8|body[6]<<16|(DWORD)body[7]<<24;
   format_ok=tag==1&&channels==1&&bits==16&&rate==SAMPLE_RATE;
  }else if(!memcmp(raw+at,"data",4)){
   if(!format_ok)return 0;
   DWORD bytes=got-(at+8);
   if(size<bytes)bytes=size;
   clip_count=bytes/2;
   if(clip_count>CLIP_LIMIT)clip_count=CLIP_LIMIT;
   memcpy(clip,body,clip_count*2);
   return clip_count>0;
  }
  at+=8+size+(size&1);
 }
 return 0;
}

int play_heartbeat_wave(double volume){
 if(!stop_heartbeat_wave()||!load_wave())return 0;
 if(volume==0)return 1;
 int looped=load_clip();
 if(looped){
  for(DWORD i=0;i<clip_count;i++)clip_out(i,volume);
 }else{
  memset(mix,0,sizeof(mix));
  /* From 110 to 160 beats per minute across the five-second warning. */
  double at=.05;
  while(at<4.85){
   add_thud(at,1);
   add_thud(at+.15,.7);
   at+=60/(110+50*at/4.85);
 }
  /* One-pole low-pass at 700 Hz, then scale the peak to the volume. */
  double keep=exp(-6.28318530718*700/SAMPLE_RATE),y=0,peak=0;
  for(int i=0;i<SAMPLE_COUNT;i++){
   y=(1-keep)*mix[i]+keep*y;mix[i]=y;
   if(fabs(y)>peak)peak=fabs(y);
 }
  double gain=peak>0?32000*volume/peak:0;
  for(int i=0;i<SAMPLE_COUNT;i++)samples[i]=(short)(mix[i]*gain);
 }
 WaveFormat format={1,1,SAMPLE_RATE,2*SAMPLE_RATE,2,16,0};
 HANDLE opened=NULL;
 if(open_wave(&opened,(UINT)-1,&format,0,0,0))return 0;
 device=opened;
 memset(&buffer,0,sizeof(buffer));
 buffer.data=looped?(char*)scaled:(char*)samples;
 buffer.length=looped?clip_count*2:sizeof(samples);
 prepared=prepare_wave(device,&buffer,sizeof(buffer))==0;
 if(looped){buffer.flags|=4|8;buffer.loops=1000;} /* WHDR_BEGINLOOP|WHDR_ENDLOOP */
 if(prepared && !write_wave(device,&buffer,sizeof(buffer)))return 1;
 stop_heartbeat_wave();
 return 0;
}
