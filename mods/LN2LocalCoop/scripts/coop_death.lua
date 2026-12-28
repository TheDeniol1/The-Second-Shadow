-- One checkpoint reload per death, retaining local-player/controller ownership.
-- P2's death keeps its own ending: the body stays for a moment, both views fade to
-- black and only then the checkpoint is requested. If the game reloads by itself
-- meanwhile, that reload is used and nothing is asked twice.
-- P1's death is the game's own: the mod only keeps P2 in sight, darkening P2's half
-- at the same pace, until the game asks for the checkpoint.
local D={};D.__index=D
D.look=1.2 -- seconds watching P2's death before fading
D.lostLimit=5 -- the game left P2's death unfinished (back to the main menu)
D.veilLimit=15 -- never keep the screen black longer than this (real time)
function D.new(api)return setmetatable({api=api},D)end
function D:reset()
 self.pending=nil
 if self.veil then
  local second=self.veil.second
  self.veil=nil
  self.api.unfade(second)
 end
end
function D:holding()return self.pending~=nil and self.pending.hold~=nil end
-- The game asked for the checkpoint while P2's death was still on screen.
-- Cleanup waits for the next update: this runs inside the game's own call.
function D:reloading()
 if not self:holding() then return false end
 self.pending.game=true
 return true
end
function D:confirmReload(first)
 if self.pending and not self.pending.confirmed and self.api.same(first,self.pending.first) then
  self.pending.confirmed=true
  return true
 end
end
function D:begin(pc,first,who,restart,lost)
 -- Latch before invoking engine callbacks: never reload once per polling frame.
 self.pending={first=first,sawDeath=not restart}
 self.api.begin(who,pc,lost)
 if restart then self.api.restart(pc,who) end
end
-- second: only P2's view; the game darkens P1's.
function D:fade(amount,second)
 self.api.fade(amount,second)
 self.veil=self.veil or {}
 self.veil.second=second
end
function D:hold(pc,first,who,lost)
 local now=self.api.clock(pc)
 self.pending={first=first,hold=who,lost=lost,since=now,fadeAt=now+(lost and 0 or D.look),length=self.api.fadeTime()}
 self.api.hold(who,lost)
 self:fade(0)
end
-- P1 died: P2 stays where it is and the game does the rest.
function D:watch(pc,first)
 local now=self.api.clock(pc)
 self.pending={first=first,hold='P1',native=true,since=now,length=self.api.fadeTime(),
  fadeAt=now+math.min(6,self.api.fadeWait and self.api.fadeWait(pc) or D.look)}
 self.api.hold('P1',false)
 self:fade(0,true)
end
function D:lose(pc,first,who)
 if self.pending or not self.api.live(first) or not self.api.alive(first) then return false end
 self:hold(pc,first,who,true)
 return true
end
-- Ends the wait: cleans up once and requests the checkpoint only if nobody else did.
function D:cut(pc,first,reason)
 local held=self.pending
 self.pending={first=held.first,sawDeath=reason=='P1' or held.native,confirmed=held.confirmed}
 self.api.begin(held.hold,pc,held.lost)
 if held.confirmed and first and self.api.confirmed then self.api.confirmed(first) end
 if self.api.ended then self.api.ended(reason,pc and self.api.clock(pc)-held.since or 0,held.hold) end
 if reason=='mod' then self.api.restart(pc,held.hold) end
end
function D:updateHold(pc,first)
 local api,held=self.api,self.pending
 if not api.live(first) then return end
 local now=api.clock(pc) -- the game clock restarts with the checkpoint
 if not api.same(first,held.first) or held.confirmed or held.game or now<held.since then self:cut(pc,first,'juego');return end
 local amount=math.max(0,(now-held.fadeAt)/held.length)
 if held.native then
  if api.alive(first) then self:cut(pc,first,'juego');return end
  amount=math.min(1,amount)
  self:fade(amount*amount*(3-2*amount),true)
  return
 end
 -- P1 died too: the game's own death sequence reloads for both.
 if not api.alive(first) then self:cut(pc,first,'P1');return end
 if amount>=1 then self:fade(1);self:cut(pc,first,'mod')
 else self:fade(amount*amount*(3-2*amount)) end
end
function D:update(pc,first,second)
 local api=self.api
 if self:holding() then
  self:updateHold(pc,first)
  return false
 end
 if self.pending then
  if not api.live(first) then return false end
  if not api.alive(first) then self.pending.sawDeath=true;return false end
  if not api.same(first,self.pending.first) or self.pending.sawDeath or self.pending.confirmed then
   self.pending=nil
   return true
  end
  return false
 end
 if not api.live(first) then return false end
 local who
 if not api.alive(first) then who='P1'
 elseif api.live(second) and api.sameWorld(first,second) and not api.alive(second) then who='P2' end
 if not who then return true end
 -- P1 already uses the game's normal death sequence. Only P2 needs a request.
 if who=='P2' then self:hold(pc,first,who)
 elseif api.live(second) and api.sameWorld(first,second) and api.alive(second)
  and api.keeps and api.keeps() then self:watch(pc,first)
 else self:begin(pc,first,who,false) end
 return false
end
-- Runs every tick, even while loading: the black screen always ends. The game clears
-- P1's view itself after the reload; ours is removed once it had time to do so.
function D:updateVeil(playing,pc)
 local veil=self.veil
 if not veil then return end
 local now=self.api.real()
 -- The game already took the dead P1 away: clean up P2 before the new one is born.
 if self:holding() and self.pending.native and not playing then self:cut(pc,nil,'juego') end
 if self:holding() then
  veil.lostAt=not playing and (veil.lostAt or now) or nil
  if veil.lostAt and now-veil.lostAt>=D.lostLimit then self:reset() end
  return
 end
 if self.pending or not playing then veil.readyAt=nil
 elseif not veil.readyAt then
  veil.readyAt=now
  self.api.unfadeSecond()
 end
 veil.cutAt=veil.cutAt or now
 if now-veil.cutAt>=D.veilLimit or (veil.readyAt and now-veil.readyAt>=self.api.fadeGrace()) then
  self.veil=nil
  self.api.unfade(veil.second)
 end
end
return D
