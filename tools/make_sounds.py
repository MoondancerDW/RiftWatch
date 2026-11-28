"""Build the original RiftWatch foley bank. Requires numpy, scipy and soundfile.

Run from any directory: python tools/make_sounds.py
Use --demo path.ogg to also render a short sequence of the mastered cues.
All excitations, resonances and reflections are generated here.
"""
import argparse
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy.signal import butter, sosfilt

RATE = 44100
OUTPUT = Path(__file__).resolve().parents[1] / "RiftWatch" / "Sound"


def clock(duration):
    return np.arange(round(duration * RATE)) / RATE


def envelope(t, attack, decay):
    return -np.expm1(-t / attack) * np.exp(-t / decay)


def oscillator(hz):
    return np.sin(2 * np.pi / RATE * np.cumsum(hz))


class Foley:
    def __init__(self, length, seed):
        self.samples = np.zeros(round(length * RATE))
        self.rng = np.random.default_rng(seed)

    def add(self, offset, clip, gain=1.0):
        start = round(offset * RATE)
        n = min(len(clip), len(self.samples) - start)
        if n > 0:
            self.samples[start:start+n] += gain * clip[:n]

    def noise(self, t, low, high):
        spec = butter(2, [low, high], btype="bandpass", fs=RATE, output="sos")
        raw = sosfilt(spec, self.rng.standard_normal(len(t)))
        return raw / max(np.sqrt(np.mean(raw**2)), 1e-6)

    def breath(self, at, length, low, high, attack, decay, gain):
        t = clock(length)
        self.add(at, self.noise(t, low, high) * envelope(t, attack, decay), gain)

    def drum(self, at, length, low, high, glide, decay, gain):
        t = clock(length)
        hz = low + (high - low) * np.exp(-t / glide)
        self.add(at, oscillator(hz) * envelope(t, .0019, decay), gain)

    def ring(self, at, modes, strength, decay_scale=1):
        # Unequal modes emulate a cast plate, lug, shell or stone struck at
        # one point. Each contact excites a slightly different combination.
        length = min(max(tau for _, _, tau in modes)*decay_scale*7, .85)
        t = clock(length)
        clip = np.zeros_like(t)
        for hz, weight, tau in modes:
            hz *= self.rng.uniform(.982, 1.018)
            phase = 2*np.pi*hz*(t + .00022*np.exp(-t/.009))
            clip += (weight*self.rng.uniform(.77, 1.12) * np.sin(phase)
                     * envelope(t, .0008, tau*decay_scale))
        self.add(at, clip, strength)

    def flakes(self, start, span, count, band, strength):
        # Short, discrete grains leave small gaps in an earth or grit sound.
        for i in range(count):
            at = start + span*(i+self.rng.uniform(0,.8))/count
            strength_i = strength * self.rng.uniform(.35,1) * (1-.55*i/count)
            self.breath(at, .025, band[0], band[1], .0005,
                        self.rng.uniform(.0018,.006), strength_i)

    def reflections(self, echoes):
        dry = self.samples.copy()
        for delay, strength, cutoff in echoes:
            filtered = sosfilt(butter(2, cutoff, fs=RATE, output="sos"), dry)
            self.add(delay, filtered, strength)


IRON = ((198,.64,.068), (329,.40,.088), (541,.41,.044),
        (1049,.28,.038), (1756,.21,.026), (3120,.12,.014))
SMALL_METAL = ((668,.32,.044), (1011,.59,.035), (1739,.30,.038),
               (2603,.22,.024), (3995,.12,.013))
STONE = ((206,.59,.019), (342,.56,.013), (729,.28,.012), (1560,.18,.008))


def metal_step(f):
    f.breath(0,.085,800,4100,.004,.015,.18)           # hinge releases
    f.drum(.018,.20,68,151,.017,.043,1.25)           # iron heel meets ground
    f.breath(.018,.16,90,470,.0013,.034,.62)
    f.ring(.021,IRON,.60,.68)
    f.ring(.071,SMALL_METAL,.42,.43)                  # trailing plate seats
    f.flakes(.053,.06,5,(950,4900),.13)


def tank_step(f):
    f.breath(0,.24,65,300,.018,.085,.48)
    f.breath(.008,.20,360,2250,.013,.060,.36)
    for at, level in ((.012,1),(.052,.72),(.098,.52),(.151,.32)):
        f.drum(at,.11,62,104,.014,.026,.82*level)
        f.ring(at+.002,IRON,.39*level,.41)
        f.breath(at+.004,.054,470,4400,.0009,.010,.34*level)
    f.flakes(.044,.14,9,(480,2900),.24)


def light_step(f):
    f.breath(0,.085,360,2760,.006,.020,.32)
    f.drum(.012,.12,108,201,.011,.024,.71)
    f.ring(.014,STONE,.66,.64)
    f.ring(.052,SMALL_METAL,.39,.48)
    f.flakes(.019,.070,7,(1000,5500),.25)


def insect_step(f):
    for at,level in ((0,.70),(.022,.93),(.056,.54)):
        f.drum(at,.052,345,1010,.003,.006,.63*level)
        f.breath(at,.035,1200,6300,.0007,.003,.51*level)
    f.flakes(.038,.055,4,(390,2050),.35)


def cannon(f):
    f.drum(.004,.42,43,161,.021,.095,1.55)
    f.breath(0,.10,900,7100,.0007,.012,1.16)          # muzzle crack
    f.breath(.003,.25,220,2200,.0014,.043,.87)
    f.breath(.006,.52,51,490,.006,.097,1.20)
    f.ring(.010,IRON,.53,1.12)
    f.ring(.132,SMALL_METAL,.40,.55)                  # breech cycles
    f.reflections(((.052,.21,2700),(.123,.11,1120),(.205,.07,690)))


def mortar(f):
    f.drum(0,.25,77,225,.012,.050,1.40)
    f.ring(.006,((328,.72,.065),(666,.37,.036),(1123,.23,.030)),.63)
    f.breath(0,.26,105,1250,.003,.049,.84)
    f.breath(.022,.35,530,4400,.021,.070,.56)
    t=clock(.47)
    whistle=oscillator(1220 + 680*np.exp(-t/.116)+15*np.sin(2*np.pi*51*t))
    f.add(.031,whistle*envelope(t,.043,.114),.20)
    f.reflections(((.069,.14,1800),(.161,.07,1050)))


def spit(f):
    f.breath(.002,.18,260,1350,.011,.036,.70)
    for at, hz in ((.013,407),(.032,545),(.066,338),(.104,285)):
        f.drum(at,.07,hz*.55,hz*2,.004,.012,.43)
    t=clock(.27)
    rasp=f.noise(t,1000,5300)*(0.6+.4*oscillator(41+25*np.exp(-t/.065)))
    f.add(.045,rasp*envelope(t,.012,.066),.63)
    f.flakes(.112,.11,5,(950,3500),.22)


def melee(f):
    f.ring(.002,SMALL_METAL,.52,.42)                  # piston catch
    t=clock(.155)
    f.add(.004,f.noise(t,260,3900)*np.sin(np.pi*t/.155)**2,.75)
    f.breath(.038,.12,105,850,.015,.039,.49)
    f.drum(.121,.24,69,169,.015,.056,1.36)
    f.ring(.122,IRON,.84,.88)
    f.breath(.120,.14,580,4900,.0008,.020,.68)
    f.ring(.209,SMALL_METAL,.35,.50)


def sting(f):
    t=clock(.24)
    hz=128+92*np.sin(np.pi*np.minimum(t/.215,1))**2
    phase=2*np.pi/RATE*np.cumsum(hz)
    wings=sum((1/n**.85)*np.sin(phase*n+.31*n) for n in (1,2,3,5,7,9,13))
    turbulence=f.noise(t,1300,4100)*(.45+.55*np.sin(phase)**2)
    f.add(0,(.53*wings+.17*turbulence)*np.sin(np.pi*t/.24)**1.7)
    f.drum(.169,.095,426,1520,.003,.014,.78)
    f.breath(.170,.078,1250,6050,.0007,.010,.65)
    f.flakes(.181,.03,3,(1100,3100),.25)


def impact(f):
    f.drum(.002,.2,76,242,.011,.039,.91)
    f.breath(0,.093,670,5900,.0007,.013,.80)
    f.breath(.003,.18,140,1250,.003,.035,.75)
    f.ring(.004,STONE,.80,.89)
    f.flakes(.033,.11,9,(390,3850),.34)


def collision(f):
    f.drum(0,.34,55,133,.023,.085,1.34)
    f.ring(.001,IRON,1.05,1.49)
    f.breath(.002,.18,95,570,.002,.051,.77)
    f.ring(.050,((133,.72,.084),(273,.59,.108),(709,.31,.066)),.90)
    f.breath(.053,.25,345,3060,.004,.053,.52)
    f.flakes(.105,.14,8,(550,3050),.28)
    f.reflections(((.049,.12,1840),(.115,.07,880)))


def push(f):
    t=clock(.34)
    grit=f.noise(t,330,2950)
    hz=65+37*np.sin(np.pi*t/.34)
    chatter=.28+.72*(.5+.5*oscillator(hz))**2
    f.add(0,grit*chatter*np.sin(np.pi*t/.34)**1.1,.91)
    f.breath(.021,.30,83,370,.033,.09,.60)
    f.flakes(.027,.22,15,(370,3800),.29)
    f.ring(.245,IRON,.31,.45)


def emerge(f):
    f.breath(0,.53,44,370,.026,.138,.93)
    f.flakes(.018,.27,16,(320,2930),.43)
    for at,level in ((.035,.65),(.089,.88),(.161,1),(.233,.55)):
        f.drum(at,.135,68,180,.014,.034,.91*level)
        f.ring(at,STONE,.65*level,.91)
    t=clock(.30)
    hz=146+113*np.sin(np.pi*t/.30)**2+6*np.sin(2*np.pi*36*t)
    phase=2*np.pi/RATE*np.cumsum(hz)
    throat=(np.sin(phase*3)+.45*np.sin(phase*6)+.29*np.sin(phase*9))
    chatter=.51+.49*np.sin(phase*.18)**2
    f.add(.182,(.50*throat+.39*f.noise(t,660,3200))*chatter*np.sin(np.pi*t/.30)**2)
    f.flakes(.26,.23,6,(650,3250),.29)


def rocket_engine(f):
    t=clock(.75)
    envelope=np.minimum(1,t/.09)*(.18+.8*t/.75)
    f.add(0,envelope*(f.noise(t,74,1280)*.57 + f.noise(t,1300,4200)*.17
                       + oscillator(68+62*t)*.21))


def rocket_exhaust(f):
    f.drum(0,.45,42,146,.021,.11,1.02)
    f.breath(0,.49,64,1600,.009,.13,1.25)
    f.breath(.06,.46,1100,4800,.061,.15,.51)
    f.reflections(((.037,.20,1600),(.11,.12,1150)))


def rewind(f):
    t=clock(.88)
    taper=np.sin(np.pi*t/.88)**1.7
    f.add(0,taper*(.68*oscillator(210+630*t*t)+.35*oscillator(320+990*t*t)))
    f.breath(.34,.52,900,3400,.084,.19,.5)


def wing_step(f):
    t = clock(.17)
    flap = (.48+.52*np.sin(2*np.pi*(31*t+26*t*t))**2)
    span = np.sin(np.pi*t/.17)**1.5
    air = f.noise(t,730,3250)
    membranes = oscillator(154+46*np.sin(2*np.pi*5*t))
    f.add(0, span*flap*(.83*air+.24*membranes))
    f.flakes(.025,.10,5,(1900,5100),.13)


def hover_step(f):
    t = clock(.19)
    flutter = .61+.39*np.sin(2*np.pi*(19*t+38*t*t))**2
    air = f.noise(t,350,1300)+.26*f.noise(t,1650,4700)
    f.add(0, flutter*np.sin(np.pi*t/.19)**1.2*air)


def rail_step(f):
    f.breath(0,.34,80,452,.015,.087,.65)
    for at, gain in ((.005,.83),(.074,.61),(.155,.56),(.226,.41)):
        f.drum(at,.13,49,121,.004,.026,gain)
        f.ring(at+.01,IRON,gain,.29)
        f.breath(at+.008,.049,460,3240,.003,.012,gain*.63)
    f.breath(.074,.22,1930,3900,.016,.068,.25)


def rail_stop(f):
    t = clock(.41)
    wheel = oscillator(2300*np.exp(-t/.18)+380)
    f.add(0,wheel*envelope(t,.031,.109),.31)
    f.breath(.013,.41,790,3550,.031,.092,.78)
    f.ring(.197,IRON,.81,.60)
    f.drum(.201,.18,57,137,.011,.046,.92)


def splash(f):
    f.breath(0,.29,206,3080,.005,.070,1.0)
    f.drum(.015,.15,69,170,.009,.036,.62)
    f.flakes(.027,.20,18,(570,3900),.27)
    for i in range(9):
        pitch = f.rng.uniform(480,1700)
        f.drum(.029+i*.019,.034,pitch,pitch*.65,.006,.008,.32)


def fall(f):
    t = clock(.33)
    f.add(0, f.noise(t,260,1650)*envelope(t,.011,.070))
    f.drum(.120,.36,34,102,.038,.086,.91)
    f.flakes(.046,.27,14,(490,3200),.52)
    f.reflections(((.081,.32,1270),(.172,.22,490)))


def claw(f):
    f.breath(0,.12,310,3260,.008,.027,.82)
    for at, level in ((.021,.39),(.074,1),(.101,.61)):
        f.drum(at,.12,150,455,.006,.023,.73*level)
        f.breath(at,.09,910,5300,.001,.010,.73*level)
    f.ring(.082,STONE,.57,.52)


def reserve_cannon(f):
    f.drum(0,.23,53,188,.017,.049,1.22)
    f.breath(.003,.17,125,1840,.001,.037,.81)
    f.breath(.017,.22,1420,5700,.019,.048,.43)
    f.ring(.038,SMALL_METAL,.60,.75)
    f.flakes(.059,.12,7,(540,2990),.29)


def battery_fire(f):
    f.drum(0,.34,55,199,.030,.077,1.3)
    f.ring(.017,IRON,.83,1.02)
    f.breath(.015,.28,280,2130,.004,.067,.81)
    t = clock(.30)
    f.add(.039, oscillator(710+290*np.exp(-t/.097))*envelope(t,.028,.068), .26)
    f.reflections(((.044,.24,1880),(.113,.15,980)))


def armour_hit(f):
    f.drum(0,.19,70,261,.008,.032,.77)
    f.ring(.001,IRON,.91,.62)
    f.breath(0,.09,1102,6600,.0009,.014,.76)
    f.ring(.037,SMALL_METAL,.36,.50)


def chitin_hit(f):
    f.drum(0,.10,119,346,.007,.023,.84)
    f.breath(0,.13,450,3780,.001,.028,.59)
    f.flakes(.012,.072,7,(950,4800),.47)
    f.ring(.029,STONE,.38,.49)


def mech_down(f):
    f.drum(0,.38,38,125,.021,.096,1.04)
    f.ring(0,IRON,1.0,1.27)
    f.breath(.012,.44,350,4100,.005,.120,.71)
    f.flakes(.041,.30,17,(390,6270),.58)
    f.ring(.203,SMALL_METAL,.69,.69)
    f.ring(.313,IRON,.40,.43)


def chitin_break(f):
    f.drum(0,.21,74,298,.018,.052,1.07)
    f.breath(.006,.17,610,4910,.001,.022,1.0)
    f.flakes(.026,.16,15,(860,5630),.50)
    f.breath(.066,.22,110,870,.018,.043,.62)


def masonry(f):
    f.drum(0,.24,61,193,.018,.063,.87)
    f.ring(.006,STONE,1.02,1.20)
    f.flakes(.021,.27,20,(500,4400),.70)


def ward(f):
    f.ring(.002,((692,.61,.079),(1247,.37,.054),(2471,.22,.037)),.92)
    f.ring(.028,SMALL_METAL,.54,.88)
    f.breath(.006,.15,820,2810,.008,.035,.54)


def ice_crack(f):
    for at, strength in ((.007,1),(.047,.71),(.089,.58)):
        f.breath(at,.10,1250,6220,.0005,.010,strength)
        f.drum(at,.095,540,1200,.007,.019,.48*strength)
    f.flakes(.032,.13,12,(1700,7800),.35)


def dust(f):
    f.breath(0,.23,350,2790,.013,.073,.82)
    f.drum(.009,.16,72,152,.014,.037,.45)
    f.flakes(.029,.15,13,(630,3580),.31)


def silk(f):
    t=clock(.37)
    fiber=oscillator(180+620*(t/.37)**1.1)
    tremor=.36+.64*np.sin(2*np.pi*48*t)**2
    f.add(0, .35*fiber*tremor*envelope(t,.015,.079))
    f.breath(.013,.24,850,5070,.014,.050,.91)
    for at in (.051,.126,.191):
        f.breath(at,.065,1300,6500,.002,.015,.66)
        f.drum(at,.07,240,870,.006,.009,.40)


def fissure(f):
    f.drum(.015,.48,34,102,.046,.134,1.02)
    f.breath(.018,.43,76,720,.019,.101,.82)
    for at, weight in ((.061,1),(.113,.82),(.201,.71)):
        f.ring(at,STONE,.94*weight,.74)
        f.breath(at,.11,580,4250,.0012,.025,.46*weight)
    f.flakes(.095,.25,16,(390,2820),.48)


def breach_block(f):
    f.drum(0,.26,37,158,.018,.061,1.27)
    f.ring(.005,((130,.71,.062),(386,.32,.061),(778,.19,.039)),.89)
    f.breath(.003,.19,180,1800,.003,.036,.76)
    f.flakes(.022,.11,8,(530,2680),.35)


def aura(f):
    t = clock(.33)
    pulse = .25+.75*np.sin(2*np.pi*(25*t-7*t*t))**2
    phase = oscillator(260-167*(t/.33)**1.4)
    cloud = f.noise(t,480,1700)
    f.add(0,(phase*.54+cloud*.50)*pulse*np.sin(np.pi*t/.33)**1.5)
    f.flakes(.045,.16,9,(1150,4830),.30)


def fire_tick(f):
    f.breath(0,.19,260,2580,.006,.040,.65)
    f.flakes(.013,.18,15,(1780,6090),.88)
    f.breath(.027,.13,510,3930,.002,.029,.37)


def fire_ignite(f):
    f.breath(.010,.37,81,1090,.014,.096,1.11)
    f.breath(0,.25,837,4660,.009,.079,.66)
    f.flakes(.037,.23,20,(970,6200),.59)


def water_rush(f):
    f.breath(0,.30,124,2334,.019,.090,.84)
    f.breath(.028,.22,660,4320,.011,.052,.67)
    f.flakes(.041,.16,16,(470,3340),.27)


def aerial_blast(f):
    f.drum(.035,.35,44,151,.017,.091,1.26)
    f.breath(0,.22,650,5100,.009,.065,.95)
    f.breath(.051,.36,77,720,.012,.088,.96)
    f.flakes(.076,.23,17,(380,2500),.33)
    f.reflections(((.044,.19,1940),(.126,.13,970)))


def rune_blast(f):
    f.drum(0,.29,52,239,.009,.059,1.45)
    f.breath(.002,.33,124,2518,.001,.067,1.28)
    f.ring(.009,((680,.46,.057),(1737,.32,.039),(2425,.23,.030)),.75)
    f.flakes(.029,.23,23,(600,4350),.45)


def acid_burst(f):
    f.breath(0,.20,349,5500,.002,.043,.86)
    f.drum(0,.16,93,283,.013,.048,.97)
    for i in range(12):
        hz = f.rng.uniform(370,1450)
        f.drum(.018+i*.017,.065,hz,hz*.70,.006,.012,.70*(1-i/16))
    f.breath(.083,.24,1330,7200,.012,.061,.67)


def rocket_liftoff(f):
    t = clock(.58)
    propulsion = .76*f.noise(t,53,1850)+.29*f.noise(t,1740,4400)
    f.add(0,propulsion*envelope(t,.011,.167))
    f.drum(0,.41,41,131,.031,.112,1.05)
    f.breath(.072,.47,830,5200,.037,.110,.72)
    f.reflections(((.091,.22,1480),(.175,.13,720)))


def crystal_fall(f):
    t = clock(.61)
    f.add(0,f.noise(t,460,2060)*np.sin(np.pi*t/.61)**2,.63)
    f.add(0,oscillator(650+890*t+730*t*t)*envelope(t,.113,.196),.46)
    f.breath(.29,.23,1900,4950,.031,.057,.38)


def crystal_contact(f):
    f.ring(.003,((823,.65,.065),(1901,.48,.074),(3029,.39,.049),(4354,.24,.022)),.91)
    f.breath(0,.18,260,2000,.004,.034,.58)
    f.flakes(.019,.10,6,(910,4500),.24)


def crystal_collect(f):
    f.ring(0,((1110,.74,.093),(1743,.56,.090),(3017,.36,.061)),.95)
    f.ring(.034,((1853,.37,.066),(3251,.32,.057),(4672,.21,.035)),.70)
    f.breath(.012,.24,1700,5200,.012,.055,.45)


def crystal_break(f):
    f.ring(.004,((815,.50,.037),(2153,.42,.027),(3773,.31,.022)),.89)
    f.breath(0,.12,1400,7500,.0008,.018,.83)
    f.flakes(.012,.155,17,(1650,6150),.60)


def repair(f):
    f.ring(0,SMALL_METAL,.77,.53)
    f.drum(.022,.14,93,197,.011,.029,.59)
    f.breath(.033,.23,440,4700,.018,.070,.78)
    for at in (.091,.144,.210):
        f.ring(at,IRON,.37,.47)
    f.breath(.168,.16,850,2800,.004,.025,.47)


def victory(f):
    f.ring(.002,IRON,.77,.83)
    f.ring(.074,SMALL_METAL,.67,1.08)
    f.breath(.036,.31,530,3900,.038,.094,.55)
    f.drum(.074,.25,68,131,.012,.057,.69)


def defeat(f):
    f.drum(0,.53,36,126,.065,.143,.88)
    f.breath(.007,.49,126,1390,.029,.144,.77)
    f.ring(.029,IRON,.68,1.40)
    f.flakes(.105,.24,12,(320,2810),.34)


# Length in seconds, peak ceiling and nominal active RMS in dBFS.
CUES = {
    "metal_step": (metal_step,.255,-11,-26), "tank_step": (tank_step,.270,-12,-27),
    "light_step": (light_step,.185,-14,-30), "insect_step": (insect_step,.133,-17,-32),
    "cannon": (cannon,.70,-6.5,-19), "mortar": (mortar,.59,-7.5,-21),
    "spit": (spit,.30,-10,-24), "melee": (melee,.42,-8.5,-22),
    "sting": (sting,.27,-11,-24), "impact": (impact,.27,-10,-25),
    "collision": (collision,.50,-8,-22), "push": (push,.36,-13,-27),
    "emerge": (emerge,.61,-9,-23),
    "rocket_engine": (rocket_engine,.76,-10,-24),
    "rocket_exhaust": (rocket_exhaust,.67,-8,-22), "rewind": (rewind,.91,-13,-28),
    "wing_step": (wing_step,.18,-16,-30), "hover_step": (hover_step,.20,-17,-32),
    "rail_step": (rail_step,.35,-12,-27), "rail_stop": (rail_stop,.48,-12,-27),
    "splash": (splash,.32,-13,-27), "fall": (fall,.63,-12,-26),
    "claw": (claw,.22,-10,-24), "reserve_cannon": (reserve_cannon,.35,-10,-24),
    "battery_fire": (battery_fire,.52,-8,-23), "armour_hit": (armour_hit,.24,-10,-25),
    "chitin_hit": (chitin_hit,.18,-12,-27), "mech_down": (mech_down,.61,-8,-23),
    "chitin_break": (chitin_break,.32,-10,-25), "masonry": (masonry,.34,-10,-25),
    "ward": (ward,.36,-13,-27), "ice_crack": (ice_crack,.29,-13,-28), "dust": (dust,.29,-15,-30),
    "silk": (silk,.40,-13,-28), "fissure": (fissure,.53,-11,-27),
    "breach_block": (breach_block,.34,-10,-26), "aura": (aura,.35,-14,-30),
    "fire_tick": (fire_tick,.23,-15,-30), "fire_ignite": (fire_ignite,.40,-12,-28),
    "water_rush": (water_rush,.32,-13,-29), "aerial_blast": (aerial_blast,.57,-9,-25),
    "rune_blast": (rune_blast,.42,-8,-23), "acid_burst": (acid_burst,.32,-11,-26),
    "rocket_liftoff": (rocket_liftoff,.62,-9,-22),
    "crystal_fall": (crystal_fall,.63,-17,-31), "crystal_contact": (crystal_contact,.36,-13,-28),
    "crystal_collect": (crystal_collect,.34,-13,-28), "crystal_break": (crystal_break,.26,-12,-27),
    "repair": (repair,.39,-14,-29), "victory": (victory,.41,-12,-27), "defeat": (defeat,.60,-11,-26),
}


def master(samples, peak_db, rms_db):
    clean=sosfilt(butter(2,35,btype="highpass",fs=RATE,output="sos"),samples)
    clean=sosfilt(butter(3,9600,fs=RATE,output="sos"),clean)
    clean[:45]*=np.linspace(0,1,45)
    clean[-440:]*=np.linspace(1,0,440)
    clean=np.tanh(clean*.83)                           # gentle transient rounding
    active=clean[np.abs(clean)>.04*np.max(np.abs(clean))]
    gain=min(10**(peak_db/20)/np.max(abs(clean)),10**(rms_db/20)/np.sqrt(np.mean(active**2)))
    return clean*gain


def write_ogg(path, samples):
    sf.write(path,samples,RATE,format="OGG",subtype="VORBIS",compression_level=.35)
    check,sr=sf.read(path)
    peak=np.max(np.abs(check))
    if sr!=RATE or check.ndim!=1 or len(check)!=len(samples) or not (0<peak<.7):
        raise RuntimeError(f"Unexpected decoded audio in {path}")
    return check


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out",type=Path,default=OUTPUT)
    parser.add_argument("--demo",type=Path)
    args=parser.parse_args()
    args.out.mkdir(parents=True,exist_ok=True)
    bank={}
    for index,(name,(build,length,peak,rms)) in enumerate(CUES.items()):
        f=Foley(length,93341+index*67)
        build(f)
        bank[name]=write_ogg(args.out/(name+".ogg"),master(f.samples,peak,rms))
    if args.demo:
        f=Foley(5.9,0)
        for at,name in ((.08,"metal_step"),(.39,"metal_step"),(.77,"tank_step"),
                        (1.20,"cannon"),(1.52,"impact"),(2.04,"mortar"),(2.53,"collision"),
                        (3.2,"insect_step"),(3.46,"sting"),(3.93,"melee"),(4.18,"push"),(4.86,"emerge")):
            f.add(at,bank[name])
        write_ogg(args.demo,f.samples)


if __name__=="__main__":
    main()
