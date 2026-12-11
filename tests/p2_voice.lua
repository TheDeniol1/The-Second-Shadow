local Voice=require('p2_voice')
local oldFind,oldHook=StaticFindObject,RegisterHook
local pre,post
RegisterHook=function(path,before,after)
 assert(path=='/Script/AkAudio.AkComponent:PostAkEvent',path)
 pre,post=before,after
end
local stops={}
local statics={}
function statics:ExecuteActionOnPlayingID(action,id,duration,curve)
 stops[#stops+1]={action=action,id=id}
end
StaticFindObject=function(path)
 if path=='/Script/AkAudio.Default__AkGameplayStatics' then return statics end
 if path=='/Script/AkAudio.AkGameplayStatics:ExecuteActionOnPlayingID' then return {valid=true} end
end
statics.valid=true
local function object(name)
 local o={valid=true,name=name}
 function o:GetFullName()return self.name end
 return o
end
local function pawn(name)
 local p=object('BP_PlayerPawn_C '..name)
 p.audio=object('PhysicsAudioComponent '..name..'.AudioComponent')
 function p.audio:GetOwner()return p end
 return p
end
local first,second,six=pawn('P1'),pawn('P2'),pawn('Six')
local muted,extra=false,nil
local logs={}
local voice=Voice.new({live=function(o)return o and o.valid end,same=function(a,b)return a==b end,
 log=function(t)logs[#logs+1]=t end,pawn=function(i)return i==1 and first or second end,
 also=function()return extra end,muted=function()return muted end,trace=function()return false end})
voice:install()
local function param(v)return {get=function()return v end} end
-- UE4SS 3.0.1 hands the post-hook other values (a number), so only the
-- pre-hook's parameters are read.
local function play(p,event)
 pre(param(p.audio),param(event))
 assert(#stops==0 or stops.checked,'nothing stops before the event plays')
 post({get=function()error('no context')end},param(0),param(4127))
end
local call=object('AkAudioEvent /Game/Audio/Events/Characters/Friendly/Shared/Voice/Call/Play_Voice_Friendly_Call_PlayerAlone.Play_Voice_Friendly_Call_PlayerAlone')
local step=object('AkAudioEvent /Game/Audio/Events/Characters/Friendly/Shared/Foley/Play_Foley_Shared_Jog.Play_Foley_Shared_Jog')
play(second,call)
assert(#stops==0,'Mono P2 keeps the voice')
muted=true
play(second,step)
play(first,call)
assert(#stops==0,'footsteps and P1 voice stay')
play(second,call)
stops.checked=true
assert(#stops==1 and stops[1].action==0 and stops[1].id==4127,
 'P2 voice stops when P2 is not Mono')
extra=six
play(six,call)
assert(#stops==2,'Dark Six driving the game Six is silent too')
-- Without a PlayingID the pawn's audio component is stopped.
local stopped=false
function second.audio:Stop()stopped=true end
pre(param(second.audio),param(call));post(param(0))
assert(stopped and #stops==2,'fallback stops the component')
assert(Voice.isVoice(call.name) and not Voice.isVoice(step.name))
StaticFindObject,RegisterHook=oldFind,oldHook
print('PASS: P2 keeps Mono voice only as Mono; Dark Six, Runaway Kid and Low stay silent while footsteps play.')
