#!/usr/bin/env python3
import math
import plistlib
import random

G = 100.0
random.seed(20261128)


def body(name, x, y, vx, vy, material, radius, mass, color, fixed=False):
    result = {
        "name": name,
        "x": round(x, 4), "y": round(y, 4),
        "vx": round(vx, 4), "vy": round(vy, 4),
        "material": material,
        "radius": radius,
        "mass": mass,
        "color": [round(c, 3) for c in color],
    }
    if fixed:
        result["fixed"] = True
    return result


def circular(name, radius, material, mass, cmass, color, theta=0.0, fixed=False, center=(0.0, 0.0), speed_scale=1.0):
    # Circular speed in the softened potential: v^2 = GM r^2 / (r^2 + eps^2)^(3/2)
    soft2 = radius * radius + 2.0 * 2.0
    speed = math.sqrt(G * cmass * radius * radius / (soft2 * math.sqrt(soft2))) * speed_scale
    x = center[0] + radius * math.cos(theta)
    y = center[1] + radius * math.sin(theta)
    vx = speed * math.sin(theta)
    vy = -speed * math.cos(theta)
    return body(name, x, y, vx, vy, material, mass_body_radius(material), mass, color, fixed)


def mass_body_radius(material):
    return {"rock": 5, "ice": 4, "gas": 12, "star": 7, "sun": 22, "blackhole": 8, "debris": 1}.get(material, 5)


def zero_momentum(bodies):
    total = sum(b["mass"] for b in bodies)
    if total <= 0:
        return
    px = sum(b["mass"] * b["vx"] for b in bodies)
    py = sum(b["mass"] * b["vy"] for b in bodies)
    for b in bodies:
        b["vx"] = round(b["vx"] - px / total, 6)
        b["vy"] = round(b["vy"] - py / total, 6)


def write(filename, display_name, bodies, balance=False, center=None):
    if balance and not any(b.get("fixed") for b in bodies):
        zero_momentum(bodies)
    preset = {"name": display_name, "bodies": bodies}
    if center is not None:
        preset["center"] = center
    plistlib.dump(preset, open("Resources/Presets/%s.plist" % filename, "wb"), fmt=plistlib.FMT_XML, sort_keys=True)


presets = []

figure = []
L = 150.0
star_mass = 1500.0
velocity_scale = math.sqrt(G * star_mass / L)
positions = [(-0.97000436, 0.24308753), (0.97000436, -0.24308753), (0.0, 0.0)]
velocities = [(0.46620369, 0.43236573), (0.46620369, 0.43236573), (-0.93240737, -0.86473146)]
for i in range(3):
    figure.append(body("Figure %d" % (i + 1), positions[i][0] * L, positions[i][1] * L,
                       velocities[i][0] * velocity_scale, velocities[i][1] * velocity_scale,
                       "star", 6, star_mass, (1.0, 0.85, 0.4)))
presets.append(("10-FigureEight", "Figure eight", figure, False))

tatooine = []
m1, m2, separation = 6000.0, 4000.0, 80.0
total = m1 + m2
x1, x2 = separation * m2 / total, -separation * m1 / total
vrel = math.sqrt(G * total / separation)
tatooine.append(body("Tatooine A", x1, 0, 0, -vrel * m2 / total, "star", 10, m1, (1.0, 0.9, 0.6)))
tatooine.append(body("Tatooine B", x2, 0, 0, vrel * m1 / total, "star", 9, m2, (1.0, 0.75, 0.4)))
for i, r in enumerate([320.0, 520.0, 760.0]):
    tatooine.append(circular("Tatooine %d" % (i + 1), r, "rock", 20 + i * 10, total, (0.6, 0.7, 0.9), i * 1.7))
presets.append(("11-Tatooine", "Tatooine", tatooine, True))

pluto = []
m1, m2, separation = 800.0, 100.0, 60.0
total = m1 + m2
vrel = math.sqrt(G * total / separation)
pluto.append(body("Pluto", separation * m2 / total, 0, 0, -vrel * m2 / total, "rock", 6, m1, (0.75, 0.68, 0.6)))
pluto.append(body("Charon", -separation * m1 / total, 0, 0, vrel * m1 / total, "ice", 4, m2, (0.8, 0.85, 0.9)))
for i, r in enumerate([140.0, 190.0]):
    pluto.append(circular("Tracer %d" % (i + 1), r, "ice", 0.1, total, (0.7, 0.8, 0.95), i * 2.1))
presets.append(("12-PlutoCharon", "Pluto and Charon", pluto, True))

trojans = [body("Sun", 0, 0, 0, 0, "sun", 22, 14000, (1.0, 0.85, 0.4), True)]
planet_mass = 300.0
trojans.append(circular("Jupiter-like", 300.0, "gas", planet_mass, 14000, (0.85, 0.65, 0.4)))
omega = math.sqrt(G * (14000.0 + planet_mass) / (300.0 ** 3))
for side, angle0 in [(1, 60.0), (-1, -60.0)]:
    base_theta = math.radians(angle0)
    base_x = 300.0 * math.cos(base_theta)
    base_y = 300.0 * math.sin(base_theta)
    for i in range(12):
        offset_angle = 2.0 * math.pi * i / 12.0
        px = base_x + 5.0 * math.cos(offset_angle)
        py = base_y + 5.0 * math.sin(offset_angle)
        trojans.append(body("Trojan %s%d" % ("L4" if side > 0 else "L5", i),
                            px, py, omega * py, -omega * px,
                            "debris", 0.005, 0.00001, (0.6, 0.6, 0.55)))
presets.append(("13-Trojans", "Trojans", trojans, False))

ringed = [body("Giant", 0, 0, 0, 0, "gas", 16, 3000, (0.85, 0.7, 0.45))]
for i, r in enumerate([70.0, 88.0, 110.0]):
    ringed.append(circular("Moon %d" % (i + 1), r, "ice", 3 + i, 3000, (0.8, 0.88, 0.95), i * 2.0))
for i in range(150):
    r = random.uniform(35.0, 55.0)
    theta = random.uniform(0, 2 * math.pi)
    speed = math.sqrt(G * 3000.0 / r) * random.uniform(0.98, 1.02)
    ringed.append(body("Ring %d" % i, r * math.cos(theta), r * math.sin(theta),
                       speed * math.sin(theta), -speed * math.cos(theta),
                       "debris", 1, 0.01, (0.6, 0.58, 0.55)))
presets.append(("14-RingedGiant", "Ringed giant", ringed, True))

disc = [body("Black hole", 0, 0, 0, 0, "blackhole", 8, 40000, (0, 0, 0), True)]
for i in range(600):
    r = math.sqrt(random.uniform(60.0 ** 2, 400.0 ** 2))
    theta = random.uniform(0, 2 * math.pi)
    speed = math.sqrt(G * 40000.0 / r) * random.uniform(0.95, 1.05)
    disc.append(body("Disc %d" % i, r * math.cos(theta), r * math.sin(theta),
                     speed * math.sin(theta), -speed * math.cos(theta),
                     "debris", 1, 0.01, (0.55, 0.52, 0.5)))
presets.append(("15-SpiralDisc", "Spiral disc", disc, False))

galaxy = []
escape = math.sqrt(2.0 * G * 16000.0 / 700.0)
vrel = 0.8 * escape
for sign in [-1, 1]:
    cx = sign * 350.0
    cy = sign * 75.0
    vx = sign * vrel * 0.5
    vy = -sign * vrel * 0.5 * 0.2
    galaxy.append(body("Core %s" % ("A" if sign < 0 else "B"), cx, cy, vx, vy, "star", 12, 8000, (1.0, 0.9, 0.6)))
    for i in range(250):
        r = random.uniform(40.0, 160.0)
        theta = random.uniform(0, 2 * math.pi)
        speed = math.sqrt(G * 8000.0 / r)
        galaxy.append(body("Core%s tracer %d" % ("A" if sign < 0 else "B", i),
                           cx + r * math.cos(theta), cy + r * math.sin(theta),
                           vx + speed * math.sin(theta), vy - speed * math.cos(theta),
                           "debris", 1, 0.01, (0.6, 0.65, 0.8)))
presets.append(("16-GalaxyCollision", "Galaxy collision", galaxy, True))

rogue = [body("Sun", 0, 0, 0, 0, "sun", 22, 14000, (1.0, 0.85, 0.4), True)]
for i, r in enumerate([50.0, 90.0, 150.0, 240.0]):
    rogue.append(circular("Planet %d" % (i + 1), r, "rock", 20, 14000, (0.6, 0.65, 0.9), i))
rogue.append(body("Rogue star", -2500.0, -400.0, 150.0, 24.0, "star", 14, 6000, (1.0, 0.7, 0.5)))
presets.append(("17-RogueStar", "Rogue star", rogue, False))

comets = [body("Sun", 0, 0, 0, 0, "sun", 22, 14000, (1.0, 0.85, 0.4), True)]
for i in range(80):
    a = random.uniform(100.0, 600.0)
    e = random.uniform(0.8, 0.97)
    rp = a * (1.0 - e)
    vp = math.sqrt(G * 14000.0 / a * (1.0 + e) / (1.0 - e))
    theta = random.uniform(0, 2 * math.pi)
    ux, uy = math.cos(theta), math.sin(theta)
    tx, ty = math.sin(theta), -math.cos(theta)
    comets.append(body("Comet %d" % i, rp * ux, rp * uy, vp * tx, vp * ty,
                       "debris", 1, 0.01, (0.7, 0.75, 0.8)))
presets.append(("18-CometStorm", "Comet storm", comets, False))

laplace = [body("Giant", 0, 0, 0, 0, "gas", 14, 4000, (0.85, 0.65, 0.4))]
base = 2.0
for i, moon_mass in enumerate([5, 8, 10]):
    period = base * (2 ** i)
    rho = (G * 4000.0 * (period / (2.0 * math.pi)) ** 2) ** (1.0 / 3.0)
    laplace.append(circular("Io%d" % (i + 1), rho, "rock", moon_mass, 4000, (0.8, 0.8, 0.85), 0.0))
presets.append(("19-Laplace", "Laplace resonance", laplace, True))

hot = [body("Sun", 0, 0, 0, 0, "sun", 22, 14000, (1.0, 0.85, 0.4), True),
       circular("Hot Jupiter", 40.0, "gas", 300, 14000, (0.9, 0.6, 0.35)),
       circular("Outer rock", 250.0, "rock", 20, 14000, (0.6, 0.65, 0.9), 1.1)]
presets.append(("20-HotJupiter", "Hot Jupiter", hot, False))

feast = [body("Black hole", 0, 0, 0, 0, "blackhole", 8, 30000, (0, 0, 0), True)]
for i in range(12):
    a = random.uniform(120.0, 350.0)
    e = random.uniform(0.2, 0.7)
    rp = a * (1.0 - e)
    vp = math.sqrt(G * 30000.0 / a * (1.0 + e) / (1.0 - e))
    theta = random.uniform(0, 2 * math.pi)
    feast.append(body("Star %d" % i, rp * math.cos(theta), rp * math.sin(theta),
                      vp * math.sin(theta), -vp * math.cos(theta),
                      "star", random.uniform(6, 9), random.uniform(200, 600), (1.0, 0.85, 0.5)))
for i in range(100):
    r = random.uniform(60.0, 300.0)
    theta = random.uniform(0, 2 * math.pi)
    speed = math.sqrt(G * 30000.0 / r)
    feast.append(body("Feast %d" % i, r * math.cos(theta), r * math.sin(theta),
                      speed * math.sin(theta), -speed * math.cos(theta),
                      "debris", 1, 0.01, (0.55, 0.55, 0.6)))
presets.append(("21-BlackHoleFeast", "Black hole feast", feast, False))

binary = [body("Sun", 0, 0, 0, 0, "sun", 22, 14000, (1.0, 0.85, 0.4), True)]
pair_mass = 120.0
pair_v = math.sqrt(G * 14000.0 / 250.0)
pair_x = 250.0
for sign in [-1, 1]:
    binary.append(body("Binary %s" % ("A" if sign < 0 else "B"),
                       pair_x + sign * 20.0, 0,
                       0, -pair_v - sign * math.sqrt(G * pair_mass / 40.0) * 0.5,
                       "rock", 6, 60, (0.7, 0.75, 0.9)))
presets.append(("22-BinaryPlanets", "Binary planets", binary, False))

CENTERS = {
    "13-Trojans": 0,
    "14-RingedGiant": 0,
    "15-SpiralDisc": 0,
    "17-RogueStar": 0,
    "18-CometStorm": 0,
    "19-Laplace": 0,
    "20-HotJupiter": 0,
    "21-BlackHoleFeast": 0,
    "22-BinaryPlanets": 0,
}

# Visual sprite size is not a physical cross-section. Keep the sun/star and
# debris compact so comets on a 3px perihelion are not swallowed by a 22px
# sprite and discs do not merge themselves into a handful of bodies.
PHYSICAL = {
    "14-RingedGiant": {"gas": 0.5, "ice": 0.03, "debris": 0.005},
    "15-SpiralDisc": {"blackhole": 0.05, "debris": 0.002},
    "16-GalaxyCollision": {"star": 0.4, "debris": 0.002},
    "18-CometStorm": {"sun": 0.7, "debris": 0.002},
    "19-Laplace": {"gas": 0.5, "rock": 0.01},
}

for filename, name, bodies, balance in presets:
    radii = PHYSICAL.get(filename)
    if radii:
        for b in bodies:
            if b["material"] in radii:
                b["physicalRadius"] = radii[b["material"]]
    write(filename, name, bodies, balance, CENTERS.get(filename))
    print(filename, name, len(bodies))
