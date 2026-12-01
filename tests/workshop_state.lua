-- Exercise account persistence without the live client or combat board.
local R={Leaders={}}
RiftWatch=R
local wins={}
function R.Leaders.HasVictory(id) return wins[id]==true end
function R.Roll(state,sides)
    state.rng=(state.rng*48271)%2147483647
    return 1+math.floor(state.rng/2147483647*sides)
end
local function boot()
    dofile("RiftWatch/Workshop.lua")
    return R.Workshop
end
local W=boot()

assert(W.Status("defense")==nil)
assert(W.Status("sluice")=="locked" and W.Start("sluice")==nil)
assert(not W.SetMachine(2,"boulder") and not W.ToggleCharge(1))
assert(W.Team()[2]=="cannon")

local function regular(previous)
    local s={phase="deploy",scenarioId="sluice",seed=421,difficulty="normal"}
    assert(W.Prepare(s,previous,{workshop=true}))
    R.state=s
    return s
end

local function pickup(s)
    s.phase="player"
    s.pod={status="collected",collector=1}
    return W.ClaimCrystal(s)
end

local first=regular()
assert(first.crystalChance==25 and first.crystalRoll>=1 and first.crystalRoll<=100)
local roll,serial=first.crystalRoll,first.workshopBattleId
assert(W.Prepare(first,nil,{workshop=true}))
assert(first.crystalRoll==roll and first.workshopBattleId==serial)

local abandoned=regular(first)
assert(abandoned.crystalChance==5)
-- A discarded deployment does not restore a previous roll nor create inventory.
assert(abandoned.workshopBattleId~=serial and W.Supply().charges==0)
assert(not pickup(abandoned))
abandoned.phase="deploy"
assert(W.Commit(abandoned))
assert(pickup(abandoned))
assert(W.Supply().items==1 and W.Supply().charges==3 and not W.ClaimCrystal(abandoned))
W=boot()
assert(not W.ClaimCrystal(abandoned) and W.Supply().charges==3)

assert(W.ToggleCharge(1))
assert(W.ToggleCharge(3))
local reserved=regular(abandoned)
assert(reserved.crystalChance==5 and reserved.chargedSlots[1] and reserved.chargedSlots[3])
assert(W.SetMachine(2,"combat") and W.Team()[2]=="combat")
assert(not W.Supply().slots[1] and W.Supply().slots[2] and W.Supply().slots[3])
assert(reserved.workshopTeam[1]=="combat" and reserved.chargedSlots[1] and not reserved.chargedSlots[2])
assert(W.SetMachine(1,"combat"))
assert(W.ToggleCharge(1) and reserved.chargedSlots[1])
assert(W.ToggleCharge(2) and not reserved.chargedSlots[2])
local staged=regular(reserved)
assert(staged.chargedSlots[2] and staged.chargedSlots[3] and W.Supply().charges==3)
assert(W.Commit(staged) and W.Supply().charges==1 and not next(W.Supply().slots))
assert(W.Commit(staged) and W.Supply().charges==1)
staged.workshopCommitted=nil
W=boot()
assert(W.Commit(staged) and W.Supply().charges==1)
assert(staged.chargedSlots[2] and staged.chargedSlots[3])

staged.phase="won"
staged.pod={status="missed"}
assert(W.Finish(staged) and W.Supply().items==2 and W.Supply().charges==4)
assert(not W.Finish(staged))
assert(W.ToggleCharge(3) and not W.ToggleCharge(1))
local nextBattle=regular(staged)
assert(nextBattle.crystalChance==25)
assert(W.Commit(nextBattle) and W.Supply().items==1 and W.Supply().activeCharges==3)
assert(pickup(nextBattle) and W.Supply().items==2 and W.Supply().activeCharges==3)
local fill=regular(nextBattle)
assert(W.Commit(fill) and pickup(fill))
assert(W.Supply().items==3 and W.Supply().charges==9)
local full=regular(fill)
assert(W.Commit(full) and not pickup(full))
assert(W.Supply().items==3 and W.Supply().charges==9)
full.phase="won"
assert(not W.Finish(full))

local function trial(id)
    wins[id]=true
    assert(W.Status(id)=="available")
    local cfg=W.Start(id)
    local s={phase="deploy",scenarioId=id,seed=cfg.seed,difficulty=cfg.difficulty,scenario={},scoreStats={mechDamage=3}}
    assert(W.Prepare(s,nil,cfg))
    R.state=s
    assert(s.trial==id and #s.workshopTeam==3 and #s.workshopDeployment==3 and s.crystalChance==0)
    assert(W.Commit(s) and not next(s.chargedSlots) and W.Supply().charges==9)
    s.phase="won"
    return s
end

assert(W.ToggleCharge(1) and W.ToggleCharge(2) and W.ToggleCharge(3))
local dam=trial("sluice")
dam.scenario.damHP=1
assert(not W.Finish(dam))
dam.scenario.damHP=0
dam.scoreStats.mechDamage=4
assert(not W.Finish(dam))
dam.scoreStats.mechDamage=3
assert(W.Finish(dam) and not W.Finish(dam) and W.Status("sluice")=="completed")
assert(W.Supply().slots[1] and W.Supply().slots[2] and W.Supply().slots[3])
assert(W.SetMachine(3,"boulder") and W.Team()[3]=="boulder")
assert(not W.Supply().slots[3] and W.Supply().charges==9)
assert(W.SetMachine(1,"boulder") and W.Team()[1]=="boulder" and W.Team()[3]=="combat")
assert(not W.Start("sluice"))
assert(not W.Supply().slots[1] and W.Supply().slots[2] and W.Supply().slots[3])

local train=trial("convoy")
train.scenario.delivered=true
assert(not W.Finish(train))
train.trialAction=true
assert(W.Finish(train))
local mines=trial("mines")
mines.trialAction=true
mines.phase="lost"
assert(not W.Finish(mines))
mines.phase="won"
assert(W.Finish(mines))

W=boot()
assert(W.Notice().machine=="boulder" and W.DismissNotice("boulder"))
assert(W.Notice().machine=="hook" and W.DismissNotice("convoy"))
assert(W.Notice().machine=="judo" and W.DismissNotice())
assert(W.Notice()==nil and not W.DismissNotice())
assert(W.IsUnlocked("judo") and W.Team()[1]=="boulder")

RiftWatchWorkshopDB=nil
wins={}
local finale={}
function R.Leaders.UnlockFinale(difficulty) finale[difficulty]=true end
local function redeem(code, expectedStage)
    local granted,message,stage=W.RedeemCode(code)
    assert(granted and message:find("Жульничество разрешено!",1,true)==1 and stage==expectedStage)
end

assert(W.RedeemCode("13376")==nil and RiftWatchWorkshopDB==nil)
redeem("  IDDQD  ",1)
assert(finale.normal and not finale.heroic and not W.IsUnlocked("hook"))
local ok,why=W.RedeemCode("iddqd")
assert(ok==false and why=="Этот код уже использован.")
redeem("0451",2)
for _,kind in ipairs({"hook","judo","boulder"}) do assert(W.IsUnlocked(kind)) end
assert(W.SetMachine(1,"hook") and not W.IsUnlocked("enemy"))
assert(W.Status("convoy")=="locked")
redeem("WhosYourDaddy",3)
assert(finale.heroic and W.Supply().items==0)

for i=1,3 do
    local battle=regular()
    assert(W.Commit(battle) and pickup(battle))
end
local gifttrial=trial("convoy")
gifttrial.scenario.delivered=true
gifttrial.trialAction=true
assert(W.Finish(gifttrial) and W.Status("convoy")=="completed" and not W.Start("convoy"))
assert(not W.Finish(gifttrial) and W.Notice()==nil)

local function spendOldest()
    local supply=W.Supply()
    for i=1,supply.activeCharges do assert(W.ToggleCharge(i)) end
    assert(W.Commit(regular()) and W.Supply().items==supply.items-1)
end

ok,why=W.RedeemCode("  ISEEDEADPEOPLE  ")
assert(ok==false and why=="нет места" and W.Supply().items==3)
spendOldest()
W=boot()
assert(not W.RedeemCode("whosyourdaddy") and W.IsUnlocked("hook"))
redeem("iseedeadpeople",4)
assert(W.Supply().items==3 and W.Supply().rows[1].id==2 and W.Supply().rows[3].id==4)
spendOldest()
redeem("1337",5)
spendOldest()
redeem("1488",6)
assert(W.Supply().items==3 and W.Supply().charges==9 and W.Supply().rows[3].id==6)
assert(not W.RedeemCode("1488"))

print("Workshop routes, charge accounting, crystal FIFO, cheat progression and persistence passed")
