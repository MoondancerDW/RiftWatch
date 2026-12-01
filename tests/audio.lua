-- From the project root: lua5.1 tests/audio.lua
dofile("tests/frame_mock.lua")
for line in io.lines("RiftWatch/RiftWatch.toc") do
    local file=line:match("^([%w_]+%.lua)")
    if file then dofile("RiftWatch/"..file) end
end
AddonLoaded()

local R = RiftWatch
local Audio, Replay = R.Audio, R.Replay
local played, stopped = {}, {}
local clock, serial = 0, 0
function GetTime() return clock end
function PlaySoundFile(path, channel)
    assert(channel == "SFX", "effects must follow the WoW Effects channel")
    local file = path:match("^Interface\\AddOns\\RiftWatch\\Sound\\([a-z_]+)%.ogg$")
    assert(file, path)
    local stream = assert(io.open("RiftWatch/Sound/" .. file .. ".ogg", "rb"))
    assert(stream:read(4) == "OggS")
    stream:close()
    serial = serial + 1
    played[#played + 1] = file
    return true, serial
end
function StopSound(handle, fade)
    assert(fade == 0 and handle >= 1 and handle <= serial and not stopped[handle])
    stopped[handle] = true
end

local function frame(kind, style, unit, path)
    return {
        event={kind=kind, style=style, id=1, path=path},
        after={units={{kind=unit}}},
    }
end

assert(Audio.Enabled(), "sound should default to enabled for existing installs")
local movement = frame("move", nil, "combat", {1,2,3,4})
Audio.Update(movement,-1,.15); assert(#played == 0)
Audio.Update(movement,.15,.4); assert(played[1] == "metal_step")
Audio.Update(movement,.4,.7); assert(played[2] == "metal_step")
Audio.Update(movement,.7,1); assert(played[3] == "metal_step")
Audio.Update(movement,1,1); assert(#played == 3)
for kind,file in pairs({cannon="tank_step",artillery="light_step",hornet="wing_step",psion="hover_step",scorpion="insect_step"}) do
    Audio.Update(frame("move",nil,kind,{1,2}),0,1)
    assert(played[#played] == file)
end

for crew, expected in pairs({guard="tank_step",gun="light_step"}) do
    local rolling=frame("supportMove",nil,nil,{1,2})
    rolling.event.id,rolling.event.crew=nil,crew
    Audio.Update(rolling,0,1)
    assert(played[#played]==expected)
    rolling.event.pushed,rolling.event.to=true,2
    rolling.after.terrain={[2]="water"}
    local previous=#played
    Audio.Update(rolling,-1,0)
    assert(played[#played]=="push")
    Audio.Update(rolling,0,.99)
    assert(#played==previous+1)
    Audio.Update(rolling,.99,1)
    assert(#played==previous+2 and played[#played]=="splash")
end
local count=#played
local train=frame("train")
train.event.arrived=true
Audio.Update(train,-1,0)
Audio.Update(train,0,1)
assert(table.concat(played,",",count+1)=="rail_step,rail_stop")
for beat,expected in pairs({ignition="rocket_engine",exhaust="rocket_exhaust",liftoff="rocket_liftoff",
    repair="repair",rewind="rewind",crystalTaken="crystal_collect"}) do
    local first=#played
    Audio.Update(frame(beat),-1,0)
    Audio.Update(frame(beat),0,1)
    assert(#played==first+1 and played[#played]==expected)
end

for _,kind in ipairs({"cannon","artillery","spit","melee","sting","collision","impact","emerge","push"}) do
    local attack = kind == "cannon" or kind == "artillery" or kind == "spit" or kind == "melee" or kind == "sting"
    local f = frame(attack and "strike" or kind, attack and kind or nil)
    local at = attack and ((kind == "melee" or kind == "sting") and Replay.Timing.melee or Replay.Timing.shot)
        or (kind == "collision" and Replay.Timing.collision or 0)
    local count = #played
    Audio.Update(f,-1,at - .01); assert(#played == count)
    Audio.Update(f,at - .01,at)
    local cue = kind == "artillery" and "mortar" or kind
    assert(#played == count + 1 and played[#played] == cue, "incorrect cue for " .. kind)
    Audio.Update(f,at,1); assert(#played == count + 1)
end

local function at(f,step,expected)
    local size=#played
    Audio.Update(f,-1,step-.01)
    assert(#played==size)
    Audio.Update(f,step-.01,step)
    assert(#played==size+1 and played[#played]==expected, expected)
    Audio.Update(f,step,1)
    assert(#played==size+1)
end

at(frame("web"),.12,"silk")
at(frame("fissure"),.18,"fissure")
local aura=frame("intent")
aura.event.role="aura"
at(aura,.18,"aura")
local descent=frame("crystalFall")
count=#played
Audio.Update(descent,-1,1)
assert(table.concat(played,",",count+1)=="crystal_fall,crystal_contact")
local cannon=frame("strike","cannon")
cannon.event.crew="guard"
at(cannon,Replay.Timing.shot,"reserve_cannon")
local battery=frame("strike","artillery")
battery.event.crew="gun"
at(battery,Replay.Timing.shot,"battery_fire")
local claw=frame("strike","melee")
claw.before={units={{team="enemy"}}}
at(claw,Replay.Timing.melee,"claw")

local splash=frame("move",nil,"cannon",{1,2})
splash.after.terrain={[2]="water"}
at(splash,1,"splash")
local tumble=frame("push")
tumble.event.to,tumble.after.terrain=2,{[2]="chasm"}
count=#played
Audio.Update(tumble,-1,.99)
assert(table.concat(played,",",count+1)=="push")
Audio.Update(tumble,.99,1)
assert(table.concat(played,",",count+1)=="push,fall")

for style,cue in pairs({water="water_rush",fireTick="fire_tick",blockedExit="breach_block",
    rune="rune_blast",acid="acid_burst",airstrike="aerial_blast",railStop="rail_stop"}) do
    at(frame("impact",style),0,cue)
end
at(frame("damCrack"),0,"masonry")
local dam=frame("damCollapse")
count=#played
Audio.Update(dam,-1,.30)
assert(table.concat(played,",",count+1)=="masonry")
Audio.Update(dam,.30,.50)
Audio.Update(dam,.50,1)
assert(table.concat(played,",",count+1)=="masonry,water_rush")
local function impactFrame(terrain)
    local f=frame("impact")
    f.event.pos=2
    f.before={terrain={[2]=terrain},fire={},smoke={},buildings={}}
    f.after={terrain={},fire={},smoke={},buildings={},units={}}
    return f
end
at(impactFrame("ice"),0,"ice_crack")
at(impactFrame("mountain"),0,"masonry")
local ward=impactFrame("building")
ward.before.buildings[2],ward.after.buildings[2]=2,2
at(ward,0,"ward")
ward.after.buildings[2]=1
at(ward,0,"masonry")
local ignite=impactFrame("forest")
ignite.after.fire[2]=true
at(ignite,0,"fire_ignite")
local sand=impactFrame("sand")
sand.after.smoke[2]=true
at(sand,0,"dust")
local crystal=impactFrame("ground")
crystal.before.pod,crystal.after.pod={status="field",pos=2},{status="destroyed",pos=2}
at(crystal,0,"crystal_break")
for _,team in ipairs({"mech","enemy"}) do
    local hit=impactFrame("ground")
    hit.after.units[1]={team=team,hp=1}
    at(hit,0,team=="mech" and "armour_hit" or "chitin_hit")
    hit.after.units[1].hp=0
    at(hit,0,team=="mech" and "mech_down" or "chitin_break")
end
count=#played
Audio.Result("won"); Audio.Result("lost"); Audio.Result("player")
assert(table.concat(played,",",count+1)=="victory,defeat")

local victoryHandle = serial - 1
clock = clock + 1.3
Audio.Update(frame("emerge"), -1, 0)
Audio.SetEnabled(false)
assert(not Audio.Enabled() and RiftWatchSoundEnabled == false and stopped[serial])
assert(stopped[victoryHandle], "mute must stop a result cue still ringing after another sound starts")
local previous = #played
Audio.Update(frame("emerge"),-1,0); assert(#played == previous)
dofile("RiftWatch/Audio.lua")
Audio = R.Audio
assert(not Audio.Enabled(), "mute should be restored after loading the addon")
Audio.SetEnabled(true)
local owner = CreateFrame("Frame")
local finished = 0
local function play(frames)
    Replay.Play(owner,frames,function() end,function() finished = finished + 1 end)
end
local function tick(seconds)
    clock = clock + seconds
    MockTick(seconds)
end
Replay.SetFast(true)
play({frame("rewind")})
Audio.Result("won")
Audio.Update(frame("emerge"),-1,1)
assert(finished==1 and #played==previous,"instant playback emitted a cue")
Replay.SetFast(false)
play({frame("strike","artillery"),frame("emerge")})
Replay.Finish()
assert(finished == 2 and #played == previous, "skipping before the shot played a sound")
play({frame("strike","cannon"),frame("impact"),frame("emerge")})
for _=1,80 do tick(.02) end
assert(table.concat(played,",",previous+1) == "cannon,impact,emerge", "visual playback changed cue order")
assert(finished == 3 and not stopped[serial], "normal finish should leave the effect's tail")
Replay.Finish()
assert(stopped[serial], "manual finish should stop the recent sound")

-- Record a double strike from the finale resolver and feed the actual
-- animation timeline into the same driver WoW uses.
R.Leaders.UnlockFinale("heroic")
local field=assert(R.New(2,"finale","heroic"))
local z=field.scenario
local boss=field.units[z.bossId]
field.phase,field.turn,field.gridDefense="player",field.turns,0
for id=4,z.bossId-1 do field.units[id].hp,field.units[id].pos=0,nil end
field.units[1].pos=13
for _,p in ipairs({12,13,14}) do
    field.terrain[p],field.buildings[p],field.mountains[p]="ground",nil,nil
end
z.props[z.hallPos]=nil
z.hallPos,z.props[14]=14,{kind="hall",hp=4,maxHp=4}
boss.pos,boss.intent=12,{dir=2,range=2}
local ok,why,timeline=Replay.Collect(field,R.EndTurn)
assert(ok,why)
local lastFrame,lastProgress
local originalPlay=PlaySoundFile
local beats={}
function PlaySoundFile(path,channel)
    beats[#beats+1]={kind=lastFrame.event.kind,pos=lastFrame.event.pos or lastFrame.event.to,p=lastProgress}
    return originalPlay(path,channel)
end
local startCount=#played
Replay.Play(owner,timeline,function(f,p) lastFrame,lastProgress=f,p end,function() end)
for _=1,200 do tick(.014) end
assert(table.concat(played,",",startCount+1)=="claw,armour_hit,claw,masonry")
for i,beat in ipairs(beats) do
    assert(beat.kind==(i%2==1 and "strike" or "impact"))
    assert(beat.pos==(i<=2 and 13 or 14))
    assert(i%2==1 and beat.p>=Replay.Timing.melee and beat.p<.48 or i%2==0 and beat.p==0)
end
local hallHit=timeline[4]
assert(hallHit.event.pos==14 and hallHit.event.kind=="impact")
hallHit.after.scenario.props[14].hp=4
at(hallHit,0,"ward")

print("Audio passed: 51 distinct cues, timeline sync, SFX channel, persistent mute, fast-forward and natural tails")
