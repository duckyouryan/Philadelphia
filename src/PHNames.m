#import "PHNames.h"
#import "PHMaterial.h"
#import <string.h>
#import <stdio.h>

static const char *kOnsets[] = { "Tar", "Vel", "Nor", "Kir", "Zan", "Mer", "Pol", "Lyr", "Dor", "Fen", "Gar", "Hes", "Ith", "Jor", "Kael", "Mor", "Nyx", "Or", "Quel", "Rav" };
static const char *kEndings[] = { "oria", "un", "ara", "eth", "is", "ora", "el", "yx", "ani", "ene", "oth", "ura", "ian", "esh" };
static const char *kGreek[] = { "Alpha", "Beta", "Gamma", "Delta", "Epsilon", "Zeta", "Eta", "Theta", "Iota", "Kappa", "Lambda", "Mu" };
static const char *kGenitives[] = { "Lyrae", "Cygni", "Draconis", "Orionis", "Andromedae", "Persei", "Aquilae", "Tauri", "Gemini", "Cancri", "Leonis", "Virginis", "Librae", "Scorpii", "Sagittarii", "Capricorni", "Aquarii", "Piscium", "Ceti", "Eridani" };
static const char *kNominatives[] = { "Cygnus", "Draco", "Orion", "Andromeda", "Perseus", "Aquila", "Taurus", "Gemini", "Cancer", "Leo", "Virgo", "Libra", "Scorpius", "Sagittarius", "Capricornus", "Aquarius", "Pisces", "Cetus", "Eridanus", "Lyra" };
static const char *kSuns[] = { "Sol", "Helios", "Ra", "Surya", "Inti", "Atum", "Aten", "Shamash", "Amarok", "Altair", "Aditya", "Soleil" };

static unsigned int PHNext(unsigned int *state) {
	unsigned int x = *state;
	x ^= x << 13;
	x ^= x >> 17;
	x ^= x << 5;
	*state = x;
	return x;
}

static void PHCopy(char *out, int capacity, const char *text) {
	if (capacity <= 0) {
		return;
	}
	int i = 0;
	while (text[i] && i < capacity - 1) {
		out[i] = text[i];
		i++;
	}
	out[i] = 0;
}

void PHGenerateName(int material, unsigned int seed, char *out, int capacity) {
	if (capacity <= 0 || !out) {
		return;
	}
	unsigned int state = seed ? seed : 1u;
	char buffer[64];
	buffer[0] = 0;

	if (material == PHMaterialRock || material == PHMaterialIce || material == PHMaterialGas) {
		int syllables = 2 + (PHNext(&state) % 2);
		for (int i = 0; i < syllables; i++) {
			const char *onset = kOnsets[PHNext(&state) % (sizeof(kOnsets) / sizeof(kOnsets[0]))];
			const char *ending = kEndings[PHNext(&state) % (sizeof(kEndings) / sizeof(kEndings[0]))];
			char part[32];
			snprintf(part, sizeof(part), "%s%s", onset, ending);
			if (i == 0 && part[0] >= 'a' && part[0] <= 'z') {
				part[0] = part[0] - 'a' + 'A';
			}
			strncat(buffer, part, sizeof(buffer) - strlen(buffer) - 1);
		}
		if (PHNext(&state) % 4 == 0) {
			int suffix = PHNext(&state) % 3;
			const char *tail = suffix == 0 ? " b" : (suffix == 1 ? " c" : " II");
			strncat(buffer, tail, sizeof(buffer) - strlen(buffer) - 1);
		}
	} else if (material == PHMaterialDebris) {
		int a = PHNext(&state) % 26;
		int b = PHNext(&state) % 26;
		int number = 1 + (PHNext(&state) % 99);
		snprintf(buffer, sizeof(buffer), "2026 %c%c%d", 'A' + a, 'A' + b, number);
	} else if (material == PHMaterialStar) {
		const char *letter = kGreek[PHNext(&state) % (sizeof(kGreek) / sizeof(kGreek[0]))];
		const char *constellation = kGenitives[PHNext(&state) % (sizeof(kGenitives) / sizeof(kGenitives[0]))];
		snprintf(buffer, sizeof(buffer), "%s %s", letter, constellation);
	} else if (material == PHMaterialSun) {
		const char *name = kSuns[PHNext(&state) % (sizeof(kSuns) / sizeof(kSuns[0]))];
		if (PHNext(&state) % 3 == 0) {
			snprintf(buffer, sizeof(buffer), "%s %d", name, 1 + (PHNext(&state) % 9));
		} else {
			snprintf(buffer, sizeof(buffer), "%s", name);
		}
	} else if (material == PHMaterialBlackHole) {
		const char *name = kNominatives[PHNext(&state) % (sizeof(kNominatives) / sizeof(kNominatives[0]))];
		snprintf(buffer, sizeof(buffer), "%s X-%d", name, 1 + (PHNext(&state) % 99));
	}

	if (strlen(buffer) > 15) {
		buffer[15] = 0;
	}
	if (buffer[0] == 0) {
		PHCopy(buffer, sizeof(buffer), "Body");
	}
	PHCopy(out, capacity, buffer);
}
