#!/usr/bin/env python3
import math
import plistlib
import random

G = 100.0
SUN_MASS = 14000.0
AU = 450.0
AU_KM = 149597870.7
SUN_MASS_KG = 1.9885e30
SOFTENING = 2.0
KG_TO_GAME = SUN_MASS / SUN_MASS_KG
MOON_ORBIT_SCALE = 10.0
TRACER_RATIO = 1e-7
BELT_COUNT = 320

PLANETS = [
    {"name": "Mercury", "kg": 0.33010e24, "km": 2439.7, "visual": 0.5, "material": "rock", "color": (0.62, 0.55, 0.48), "a": 0.38709893, "e": 0.20563069, "peri": 77.45645, "long": 252.25084},
    {"name": "Venus", "kg": 4.86731e24, "km": 6051.8, "visual": 0.5, "material": "rock", "color": (0.95, 0.82, 0.45), "a": 0.72333199, "e": 0.00677323, "peri": 131.53298, "long": 181.97973},
    {"name": "Earth", "kg": 5.97217e24, "km": 6371.0, "visual": 0.5, "material": "rock", "color": (0.30, 0.55, 0.95), "a": 1.00000011, "e": 0.01671022, "peri": 102.94719, "long": 100.46435},
    {"name": "Mars", "kg": 0.641691e24, "km": 3389.5, "visual": 0.5, "material": "rock", "color": (0.88, 0.42, 0.28), "a": 1.52366231, "e": 0.09341233, "peri": 336.04084, "long": 355.45332},
    {"name": "Jupiter", "kg": 1898.13e24, "km": 69911.0, "visual": 1.0, "material": "gas", "color": (0.85, 0.62, 0.42), "a": 5.20336301, "e": 0.04839266, "peri": 14.75385, "long": 34.40438},
    {"name": "Saturn", "kg": 568.32e24, "km": 58232.0, "visual": 1.0, "material": "gas", "color": (0.90, 0.78, 0.50), "a": 9.53707032, "e": 0.05415060, "peri": 92.43194, "long": 49.94432},
    {"name": "Uranus", "kg": 86.811e24, "km": 25362.0, "visual": 1.0, "material": "ice", "color": (0.55, 0.85, 0.90), "a": 19.19126393, "e": 0.04716771, "peri": 170.96424, "long": 313.23218},
    {"name": "Neptune", "kg": 102.409e24, "km": 24622.0, "visual": 1.0, "material": "ice", "color": (0.35, 0.50, 0.95), "a": 30.06896348, "e": 0.00858587, "peri": 44.97135, "long": 304.88003},
]

MOONS = [
    {"parent": "Earth", "name": "Moon", "kg": 0.073e24, "km": 1737.4, "orbit_px": 1.16, "visual": 0.2, "material": "rock", "color": (0.70, 0.70, 0.70), "retro": False},
    {"parent": "Mars", "name": "Phobos", "kg": 1.06e16, "km": 11.2667, "orbit_px": 0.5, "visual": 0.1, "material": "rock", "color": (0.60, 0.55, 0.50), "retro": False},
    {"parent": "Mars", "name": "Deimos", "kg": 2.4e15, "km": 6.2, "orbit_px": 0.9, "visual": 0.1, "material": "rock", "color": (0.60, 0.55, 0.50), "retro": False},
    {"parent": "Jupiter", "name": "Io", "kg": 8.93e22, "km": 1821.6, "orbit_px": 3.0, "visual": 0.15, "material": "rock", "color": (0.90, 0.80, 0.50), "retro": False},
    {"parent": "Jupiter", "name": "Europa", "kg": 4.80e22, "km": 1560.8, "orbit_px": 4.5, "visual": 0.15, "material": "ice", "color": (0.80, 0.85, 0.90), "retro": False},
    {"parent": "Jupiter", "name": "Ganymede", "kg": 1.482e23, "km": 2634.1, "orbit_px": 6.0, "visual": 0.2, "material": "ice", "color": (0.75, 0.80, 0.85), "retro": False},
    {"parent": "Jupiter", "name": "Callisto", "kg": 1.076e23, "km": 2410.3, "orbit_px": 7.5, "visual": 0.2, "material": "ice", "color": (0.65, 0.70, 0.75), "retro": False},
    {"parent": "Saturn", "name": "Enceladus", "kg": 1.08e20, "km": 252.1, "orbit_px": 4.5, "visual": 0.12, "material": "ice", "color": (0.85, 0.88, 0.90), "retro": False},
    {"parent": "Saturn", "name": "Rhea", "kg": 2.31e21, "km": 763.8, "orbit_px": 7.5, "visual": 0.15, "material": "ice", "color": (0.80, 0.84, 0.88), "retro": False},
    {"parent": "Saturn", "name": "Titan", "kg": 1.345e23, "km": 2574.7, "orbit_px": 6.0, "visual": 0.2, "material": "ice", "color": (0.90, 0.75, 0.50), "retro": False},
    {"parent": "Uranus", "name": "Titania", "kg": 3.527e21, "km": 788.4, "orbit_px": 5.0, "visual": 0.15, "material": "ice", "color": (0.80, 0.85, 0.90), "retro": False},
    {"parent": "Uranus", "name": "Oberon", "kg": 3.014e21, "km": 761.4, "orbit_px": 7.0, "visual": 0.15, "material": "ice", "color": (0.75, 0.80, 0.85), "retro": False},
    {"parent": "Neptune", "name": "Triton", "kg": 2.139e22, "km": 1353.4, "orbit_px": 6.0, "visual": 0.2, "material": "ice", "color": (0.80, 0.80, 0.90), "retro": True},
]


def game_mass(kg):
    return round(kg * KG_TO_GAME, 12)


def physical_px(km):
    """Real body radius in scene units at this AU scale."""
    return round(km / AU_KM * AU, 8)


def body(name, position, velocity, material, visual, mass, color, fixed=False, physical=None):
    result = {}
    if name:
        result["name"] = name
    result.update({
        "x": round(position[0], 6),
        "y": round(position[1], 6),
        "vx": round(velocity[0], 6),
        "vy": round(velocity[1], 6),
        "radius": visual,
        "material": material,
        "mass": game_mass(mass),
        "color": [round(c, 3) for c in color],
    })
    if physical is not None:
        result["physicalRadius"] = physical
    if fixed:
        result["fixed"] = True
    return result


def solve_kepler(mean_anomaly, eccentricity):
    eccentric = mean_anomaly
    for _ in range(20):
        delta = (eccentric - eccentricity * math.sin(eccentric) - mean_anomaly) / (1.0 - eccentricity * math.cos(eccentric))
        eccentric -= delta
        if abs(delta) < 1e-13:
            break
    return eccentric


def heliocentric(planet):
    a = planet["a"] * AU
    eccentricity = planet["e"]
    peri = math.radians(planet["peri"])
    mean = math.radians(planet["long"] - planet["peri"]) % (2.0 * math.pi)
    eccentric = solve_kepler(mean, eccentricity)
    true = 2.0 * math.atan2(math.sqrt(1.0 + eccentricity) * math.sin(eccentric / 2.0),
                            math.sqrt(1.0 - eccentricity) * math.cos(eccentric / 2.0))
    radius = a * (1.0 - eccentricity * math.cos(eccentric))
    angle = peri + true
    mu = G * SUN_MASS
    h = math.sqrt(mu * a * (1.0 - eccentricity * eccentricity))
    radial = mu / h * eccentricity * math.sin(true)
    tangential = h / radius
    ux = (math.cos(angle), math.sin(angle))
    tx = (math.sin(angle), -math.cos(angle))
    position = (radius * ux[0], radius * ux[1])
    velocity = (radial * ux[0] + tangential * tx[0], radial * ux[1] + tangential * tx[1])
    return position, velocity


def moon_state(parent, moon, rng):
    radius = moon["orbit_px"]
    angle = rng.random() * 2.0 * math.pi
    mass = moon["kg"] * KG_TO_GAME
    mu = G * (parent["mass_game"] + mass)
    denominator = (radius * radius + SOFTENING * SOFTENING) ** 1.5
    speed = math.sqrt(mu * radius * radius / denominator)
    sign = -1.0 if moon["retro"] else 1.0
    ux = (math.cos(angle), math.sin(angle))
    tx = (math.sin(angle), -math.cos(angle))
    offset = (radius * ux[0], radius * ux[1])
    velocity = (sign * speed * tx[0], sign * speed * tx[1])
    position = (parent["position"][0] + offset[0], parent["position"][1] + offset[1])
    return (position[0], position[1]), (parent["velocity"][0] + velocity[0], parent["velocity"][1] + velocity[1])


def main():
    rng = random.Random(2000)
    bodies = [body("Sun", (0.0, 0.0), (0.0, 0.0), "sun", 22.0, SUN_MASS_KG, (1.0, 0.85, 0.4), True, physical_px(696340.0))]
    states = {}
    for planet in PLANETS:
        position, velocity = heliocentric(planet)
        states[planet["name"]] = {
            "position": position,
            "velocity": velocity,
            "mass_game": planet["kg"] * KG_TO_GAME,
        }
        bodies.append(body(planet["name"], position, velocity, planet["material"], planet["visual"],
                           planet["kg"], planet["color"], physical=physical_px(planet["km"])))
        for moon in MOONS:
            if moon["parent"] != planet["name"]:
                continue
            moon_position, moon_velocity = moon_state(states[planet["name"]], moon, rng)
            bodies.append(body(moon["name"], moon_position, moon_velocity, moon["material"], moon["visual"],
                               moon["kg"], moon["color"], physical=physical_px(moon["km"])))

    for _ in range(BELT_COUNT):
        a = (2.1 + 1.2 * rng.random()) * AU
        eccentricity = 0.12 * rng.random()
        angle = rng.random() * 2.0 * math.pi
        radius = a * (1.0 - eccentricity)
        speed = math.sqrt(G * SUN_MASS * (1.0 + eccentricity) / radius)
        ux = (math.cos(angle), math.sin(angle))
        tx = (math.sin(angle), -math.cos(angle))
        position = (radius * ux[0], radius * ux[1])
        velocity = (speed * tx[0], speed * tx[1])
        mass_kg = 1e18 * (10.0 ** (3.0 * rng.random()))
        shade = 0.45 + 0.1 * rng.random()
        bodies.append(body("", position, velocity, "debris", 1e-5, mass_kg,
                           (shade + 0.03, shade, shade - 0.03)))

    preset = {
        "name": "Solar system",
        "bodies": bodies,
        "center": 0,
        "zoom": 0.4,
        "au": AU,
        "tracerRatio": TRACER_RATIO,
        "nameSeed": 2000,
    }
    with open("Resources/Presets/03-SolarSystem.plist", "wb") as handle:
        plistlib.dump(preset, handle, fmt=plistlib.FMT_XML, sort_keys=True)
    print("bodies:", len(bodies), "belt:", BELT_COUNT)


if __name__ == "__main__":
    main()
