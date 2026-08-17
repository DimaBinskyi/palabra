#!/usr/bin/env python3
"""Generate the FULL conjugation paradigm for verb lemmas and write it to
dictionary.sqlite as the `conjugation` table (DATA_MODEL ConjugationForm).

Scope: every tense a learner will meet, not just `presente`.

    indicative   presente · pretérito indefinido · pretérito imperfecto ·
                 futuro · condicional · the five compound tenses
    subjunctive  presente · imperfecto (-ra and -se) · futuro ·
                 the four compound tenses
    imperative   afirmativo · negativo
    impersonal   infinitivo · gerundio · participio · the two compound forms

Rule-based and deterministic — no LLM, no network. The engine is a regular
paradigm plus curated tables for the verbs Spanish actually treats as
irregular, and it derives what can be derived rather than listing it:

  * present subjunctive comes off the `yo` form of the present indicative,
    which is why `tengo` -> `tenga` and `conozco` -> `conozca` need no entries;
  * imperfect subjunctive and future subjunctive come off the third-person
    plural preterite, so every strong preterite pays for itself three times;
  * the imperative borrows from the subjunctive everywhere except `tú`;
  * every compound tense is `haber` in the matching simple tense plus the
    participle, so the nineteen compound paradigms cost one table lookup.

`is_irregular` IS COMPUTED PER FORM, not per verb. Each slot is generated
twice — once with the curated tables, once with only the regular endings and
the sound-preserving spelling rules — and the flag is set when the two differ.
The old generator set one flag for the whole verb, so `tenemos` and `tenéis`
were reported as irregular alongside `tengo`, and the word card's terracotta
tint (the only thing marking an irregular stem) was lying on two rows in six.

Spelling changes that only preserve the SOUND count as regular here, because
that is how a learner is taught them: `buscar` -> `busqué`, `coger` -> `cojo`
and `seguir` -> `sigo`'s dropped `u` are not what makes a verb hard. Added
consonants (`conozco`), stem changes, strong preterites and irregular
participles are.

Self-tested against ~250 reference forms before a single row is written.
"""
import sqlite3

import paths

# --- tense keys -------------------------------------------------------------
# These strings land in `conjugation.tense` / `conjugation.mood` verbatim and
# are matched by the Dart paradigm registry, so they are an interface, not
# labels. `presente` / `indicative` keep the exact spelling the presente-only
# bundle shipped: rows already copied into a user's database carry those two
# values, and a rename would orphan every conjugation card on every phone.
IND = "indicative"
SUB = "subjunctive"
IMP = "imperative"
NON = "impersonal"

PRESENTE = "presente"
INDEFINIDO = "preterito_indefinido"
IMPERFECTO = "preterito_imperfecto"
FUTURO = "futuro"
CONDICIONAL = "condicional"
IMPERFECTO_RA = "preterito_imperfecto_ra"
IMPERFECTO_SE = "preterito_imperfecto_se"
PERFECTO = "preterito_perfecto"
PLUSCUAM = "preterito_pluscuamperfecto"
PLUSCUAM_RA = "preterito_pluscuamperfecto_ra"
PLUSCUAM_SE = "preterito_pluscuamperfecto_se"
ANTERIOR = "preterito_anterior"
FUTURO_PERF = "futuro_perfecto"
CONDICIONAL_PERF = "condicional_perfecto"
AFIRMATIVO = "afirmativo"
NEGATIVO = "negativo"
INFINITIVO = "infinitivo"
GERUNDIO = "gerundio"
PARTICIPIO = "participio"
INFINITIVO_COMP = "infinitivo_compuesto"
GERUNDIO_COMP = "gerundio_compuesto"

#: The six finite slots, in textbook pronoun order.
PERSONS = [(1, "sg"), (2, "sg"), (3, "sg"), (1, "pl"), (2, "pl"), (3, "pl")]

#: The imperative has no first person singular — you cannot order yourself
#: about — so its five slots are tú, usted, nosotros, vosotros, ustedes.
IMP_PERSONS = [(2, "sg"), (3, "sg"), (1, "pl"), (2, "pl"), (3, "pl")]

#: Non-finite forms belong to no person. Person 0 is the sentinel the Dart side
#: reads as "print the tense name where the pronoun would go".
NO_PERSON = (0, "")

# --- accentuation -----------------------------------------------------------
# Needed for exactly two things, both of which are wrong without it: the
# hiatus in `leíste` / `oíamos`, and the enclitic imperative of a reflexive
# verb (`acuéstate`, not `acuestate`). Both are mechanical once you can say
# which syllable carries the stress, so this is a small stress engine rather
# than a table of special cases.
VOWELS = "aeiouáéíóúü"
WEAK = "iuü"  # unaccented weak vowels glide; `í` and `ú` do not
ACUTE = {"a": "á", "e": "é", "i": "í", "o": "ó", "u": "ú"}
PLAIN = {v: k for k, v in ACUTE.items()}


def unaccent(text):
    """`ír` -> `ir`, `soñar` -> `soñar`.

    Deliberately a five-key map rather than an NFD normalise-and-strip: in NFD
    both `ñ` and `ü` decompose to a base letter plus a combining mark, so the
    generic version turns `soñar` into `sonar` and `averigüe` into `averigue`.
    Only the five acute-accented vowels are ever written for stress in Spanish,
    so only they should come off.
    """
    return "".join(PLAIN.get(c, c) for c in text)


def nuclei(word):
    """Indices of the vowel carrying each syllable, left to right.

    Diphthongs collapse to one nucleus (`ue` in `puedo` is one syllable, on
    the `e`); an accented weak vowel breaks the diphthong and takes a nucleus
    of its own, which is the whole reason `leído` has three syllables and
    `construido` has three rather than four.
    """
    out = []
    i, n = 0, len(word)
    while i < n:
        if word[i] not in VOWELS:
            i += 1
            continue
        j = i
        while j + 1 < n and word[j + 1] in VOWELS:
            j += 1
        group, k = word[i:j + 1], 0
        while k < len(group):
            # Leading unaccented weak vowels are glides, not nuclei.
            m = k
            while m < len(group) and group[m] in WEAK:
                m += 1
            if m >= len(group):
                # An all-weak group (`iu`, `ui`): the SECOND vowel is the
                # nucleus, which is what makes `construido` stress the `i`.
                out.append(i + len(group) - 1)
                break
            out.append(i + m)
            m += 1
            # A trailing weak vowel joins as an off-glide unless a further
            # strong vowel claims it as ITS glide.
            while m < len(group) and group[m] in "iu":
                if m + 1 < len(group) and group[m + 1] not in WEAK:
                    break
                m += 1
            k = m
        i = j + 1
    return out


def default_stress(word):
    """Index of the nucleus Spanish's default rules stress, or None."""
    ns = nuclei(word)
    if not ns:
        return None
    for idx in ns:
        if word[idx] in ACUTE.values():
            return idx  # a written accent overrides the rules
    if len(ns) == 1:
        return ns[-1]
    return ns[-2] if word[-1] in "aeiouns" else ns[-1]


def force_stress(word, idx):
    """Write an accent on the nucleus at [idx] iff the rules would miss it."""
    if word[idx] in ACUTE.values():
        return word
    if default_stress(word) == idx:
        return word
    return word[:idx] + ACUTE[word[idx]] + word[idx + 1:]


def add_enclitic(base, pronoun):
    """`lava` + `te` -> `lávate`: attach a pronoun and keep the stress put.

    Assumes [base] carries no written accent, which holds for every verb form
    this is applied to — the affirmative imperative, the gerund and the
    infinitive of the bundle's reflexive verbs are all unaccented.
    """
    stressed = default_stress(base)
    joined = base + pronoun
    return joined if stressed is None else force_stress(joined, stressed)


def accent_last_nucleus(stem):
    """`hablara` -> `habláramos` needs the stem's last vowel accented."""
    ns = nuclei(stem)
    if not ns:
        return stem
    idx = ns[-1]
    if stem[idx] in ACUTE.values():
        return stem
    return stem[:idx] + ACUTE[stem[idx]] + stem[idx + 1:]


# --- regular endings --------------------------------------------------------
PRESENT_ENDINGS = {
    "ar": ["o", "as", "a", "amos", "áis", "an"],
    "er": ["o", "es", "e", "emos", "éis", "en"],
    "ir": ["o", "es", "e", "imos", "ís", "en"],
}
PRETERITE_ENDINGS = {
    "ar": ["é", "aste", "ó", "amos", "asteis", "aron"],
    "er": ["í", "iste", "ió", "imos", "isteis", "ieron"],
    "ir": ["í", "iste", "ió", "imos", "isteis", "ieron"],
}
IMPERFECT_ENDINGS = {
    "ar": ["aba", "abas", "aba", "ábamos", "abais", "aban"],
    "er": ["ía", "ías", "ía", "íamos", "íais", "ían"],
    "ir": ["ía", "ías", "ía", "íamos", "íais", "ían"],
}
SUBJUNCTIVE_ENDINGS = {
    "ar": ["e", "es", "e", "emos", "éis", "en"],
    "er": ["a", "as", "a", "amos", "áis", "an"],
    "ir": ["a", "as", "a", "amos", "áis", "an"],
}
#: Attach to the whole infinitive, which is why they need no class table.
FUTURE_ENDINGS = ["é", "ás", "á", "emos", "éis", "án"]
CONDITIONAL_ENDINGS = ["ía", "ías", "ía", "íamos", "íais", "ían"]

#: Endings of the strong preterite: unstressed in the first and third
#: singular, which is what makes `tuve`/`tuvo` sound unlike `hablé`/`habló`.
STRONG_PRETERITE_ENDINGS = ["e", "iste", "o", "imos", "isteis", "ieron"]

#: The boot: the four slots that stress the stem and therefore change it.
BOOT = {0, 1, 2, 5}

# --- curated irregularity ---------------------------------------------------
#: Present indicative, six forms, for the verbs no rule reaches.
PRESENT_FULL = {
    "ser": ["soy", "eres", "es", "somos", "sois", "son"],
    "estar": ["estoy", "estás", "está", "estamos", "estáis", "están"],
    "ir": ["voy", "vas", "va", "vamos", "vais", "van"],
    "haber": ["he", "has", "ha", "hemos", "habéis", "han"],
    "ver": ["veo", "ves", "ve", "vemos", "veis", "ven"],
    "rever": ["reveo", "reves", "reve", "revemos", "reveis", "reven"],
    "dar": ["doy", "das", "da", "damos", "dais", "dan"],
    "saber": ["sé", "sabes", "sabe", "sabemos", "sabéis", "saben"],
    "oír": ["oigo", "oyes", "oye", "oímos", "oís", "oyen"],
    "oler": ["huelo", "hueles", "huele", "olemos", "oléis", "huelen"],
    "reír": ["río", "ríes", "ríe", "reímos", "reís", "ríen"],
    "sonreír": ["sonrío", "sonríes", "sonríe", "sonreímos", "sonreís", "sonríen"],
    "freír": ["frío", "fríes", "fríe", "freímos", "freís", "fríen"],
    "caber": ["quepo", "cabes", "cabe", "cabemos", "cabéis", "caben"],
    "cocer": ["cuezo", "cueces", "cuece", "cocemos", "cocéis", "cuecen"],
    "yacer": ["yazco", "yaces", "yace", "yacemos", "yacéis", "yacen"],
}

#: Stem change applied to the boot: base -> (vowel to replace, replacement).
STEM = {}
for _v in (
    "querer empezar cerrar pensar entender perder comenzar encender sentar "
    "despertar preferir sentir mentir divertir calentar recomendar fregar "
    "regar nevar tener venir mantener obtener contener detener entretener "
    "sostener convenir intervenir apretar atender atravesar descender "
    "merendar herir hervir invertir requerir sugerir encerrar helar "
    "confesar defender extender"
).split():
    STEM[_v] = ("e", "ie")
for _v in (
    "poder volver dormir contar encontrar costar recordar mostrar volar soñar "
    "almorzar morir acostar doler llover mover resolver probar aprobar colgar "
    "sonar rogar acordar comprobar demostrar morder soler envolver cocer "
    "devolver recordar oler"
).split():
    STEM[_v] = ("o", "ue")
for _v in (
    "pedir servir repetir seguir conseguir vestir elegir corregir medir "
    "despedir impedir freír perseguir decir predecir reír sonreír competir"
).split():
    STEM[_v] = ("e", "i")
STEM["jugar"] = ("u", "ue")

#: `e -> ie` and `o -> ue` verbs of the -ir class weaken instead of diphthongise
#: outside the boot: `dormimos` keeps the `o`, but `durmamos`, `durmió` and
#: `durmiendo` all take the weak grade. This is the map to that grade.
WEAKEN = {("e", "ie"): ("e", "i"), ("o", "ue"): ("o", "u"),
          ("e", "i"): ("e", "i"), ("u", "ue"): ("u", "u")}

#: Irregular `yo`, which the present subjunctive then inherits for free.
YO = {
    "tener": "tengo", "venir": "vengo", "poner": "pongo", "salir": "salgo",
    "valer": "valgo", "hacer": "hago", "decir": "digo", "traer": "traigo",
    "caer": "caigo", "mantener": "mantengo", "obtener": "obtengo",
    "contener": "contengo", "detener": "detengo", "sostener": "sostengo",
    "suponer": "supongo", "proponer": "propongo", "componer": "compongo",
    "exponer": "expongo", "convenir": "convengo", "predecir": "predigo",
}

#: -iar / -uar verbs that take a written accent in the boot.
ACCENT = set(
    "enviar esquiar guiar variar criar ampliar enfriar fiar liar vaciar "
    "continuar actuar situar evaluar graduar acentuar efectuar".split()
)

#: Present subjunctive for the six verbs whose `yo` gives nothing to build on.
SUBJUNCTIVE_FULL = {
    "dar": ["dé", "des", "dé", "demos", "deis", "den"],
    "estar": ["esté", "estés", "esté", "estemos", "estéis", "estén"],
    "haber": ["haya", "hayas", "haya", "hayamos", "hayáis", "hayan"],
    "ir": ["vaya", "vayas", "vaya", "vayamos", "vayáis", "vayan"],
    "saber": ["sepa", "sepas", "sepa", "sepamos", "sepáis", "sepan"],
    "ser": ["sea", "seas", "sea", "seamos", "seáis", "sean"],
    "caber": ["quepa", "quepas", "quepa", "quepamos", "quepáis", "quepan"],
    "oler": ["huela", "huelas", "huela", "olamos", "oláis", "huelan"],
    "reír": ["ría", "rías", "ría", "riamos", "riáis", "rían"],
    "sonreír": ["sonría", "sonrías", "sonría", "sonriamos", "sonriáis",
                "sonrían"],
    "freír": ["fría", "frías", "fría", "friamos", "friáis", "frían"],
    "ver": ["vea", "veas", "vea", "veamos", "veáis", "vean"],
    "rever": ["revea", "reveas", "revea", "reveamos", "reveáis", "revean"],
}

#: Strong preterite stems. Endings come from STRONG_PRETERITE_ENDINGS, so one
#: entry here also buys the whole imperfect and future subjunctive.
PRETERITE_STEM = {
    "andar": "anduv", "caber": "cup", "estar": "estuv", "haber": "hub",
    "hacer": "hic", "poder": "pud", "poner": "pus", "querer": "quis",
    "saber": "sup", "tener": "tuv", "venir": "vin", "decir": "dij",
    "traer": "traj", "conducir": "conduj", "producir": "produj",
    "traducir": "traduj", "componer": "compus", "exponer": "expus",
    "proponer": "propus", "suponer": "supus", "contener": "contuv",
    "mantener": "mantuv", "obtener": "obtuv", "sostener": "sostuv",
    "convenir": "convin", "hacerse": "hic", "predecir": "predij",
}

#: Preterites that are not even strong-stem regular.
PRETERITE_FULL = {
    "ser": ["fui", "fuiste", "fue", "fuimos", "fuisteis", "fueron"],
    "ir": ["fui", "fuiste", "fue", "fuimos", "fuisteis", "fueron"],
    "dar": ["di", "diste", "dio", "dimos", "disteis", "dieron"],
    "ver": ["vi", "viste", "vio", "vimos", "visteis", "vieron"],
    "rever": ["reví", "reviste", "revio", "revimos", "revisteis", "revieron"],
}

#: The three verbs with an irregular imperfect. There are no others.
IMPERFECT_FULL = {
    "ser": ["era", "eras", "era", "éramos", "erais", "eran"],
    "ir": ["iba", "ibas", "iba", "íbamos", "ibais", "iban"],
    "ver": ["veía", "veías", "veía", "veíamos", "veíais", "veían"],
    "rever": ["revía", "revías", "revía", "revíamos", "revíais", "revían"],
}

#: Future and conditional stems. Both tenses share them, which is why they are
#: one table: there is no verb with an irregular future and a regular
#: conditional.
FUTURE_STEM = {
    "caber": "cabr", "decir": "dir", "haber": "habr", "hacer": "har",
    "poder": "podr", "poner": "pondr", "querer": "querr", "saber": "sabr",
    "salir": "saldr", "tener": "tendr", "valer": "valdr", "venir": "vendr",
    "componer": "compondr", "exponer": "expondr", "proponer": "propondr",
    "suponer": "supondr", "contener": "contendr", "mantener": "mantendr",
    "obtener": "obtendr", "sostener": "sostendr", "convenir": "convendr",
    "hacerse": "har", "predecir": "predir",
}

#: Irregular participles, which the eleven compound tenses all inherit.
PARTICIPLE_IRREGULAR = {
    "abrir": "abierto", "cubrir": "cubierto", "descubrir": "descubierto",
    "decir": "dicho", "predecir": "predicho", "escribir": "escrito",
    "describir": "descrito", "hacer": "hecho", "hacerse": "hecho",
    "morir": "muerto", "poner": "puesto", "ponerse": "puesto",
    "componer": "compuesto", "exponer": "expuesto", "proponer": "propuesto",
    "suponer": "supuesto", "resolver": "resuelto", "romper": "roto",
    "ver": "visto", "rever": "revisto", "volver": "vuelto",
    "envolver": "envuelto", "devolver": "devuelto", "freír": "frito",
    "imprimir": "impreso",
}

#: Irregular gerunds. Deliberately short: `leyendo`, `oyendo`, `durmiendo`,
#: `riendo` and `siguiendo` all fall out of the weakened stem plus [attach_i],
#: so listing them here would hide the fact that the rule already covers them.
#: What is left is the handful with a stem no rule predicts.
GERUND_IRREGULAR = {
    "ir": "yendo", "poder": "pudiendo", "decir": "diciendo",
    "predecir": "prediciendo", "venir": "viniendo", "convenir": "conviniendo",
    "traer": "trayendo", "ser": "siendo",
}

#: Irregular `tú` affirmative imperatives. The rest of the paradigm is the
#: subjunctive, so this is the only slot the imperative needs a table for.
IMPERATIVE_TU = {
    "decir": "di", "hacer": "haz", "hacerse": "haz", "ir": "ve", "irse": "ve",
    "poner": "pon", "ponerse": "pon", "salir": "sal", "ser": "sé",
    "tener": "ten", "venir": "ven", "valer": "val", "componer": "compón",
    "exponer": "expón", "proponer": "propón", "suponer": "supón",
    "contener": "contén", "mantener": "mantén", "obtener": "obtén",
    "sostener": "sostén", "convenir": "convén", "predecir": "predi",
}

#: `haber` in every tense a compound needs. Written out rather than generated
#: because `haber` is the one verb whose forms must be beyond question — every
#: compound tense of every verb in the bundle is built from this table.
HABER = {
    (IND, PRESENTE): ["he", "has", "ha", "hemos", "habéis", "han"],
    (IND, IMPERFECTO): ["había", "habías", "había", "habíamos", "habíais",
                        "habían"],
    (IND, INDEFINIDO): ["hube", "hubiste", "hubo", "hubimos", "hubisteis",
                        "hubieron"],
    (IND, FUTURO): ["habré", "habrás", "habrá", "habremos", "habréis",
                    "habrán"],
    (IND, CONDICIONAL): ["habría", "habrías", "habría", "habríamos",
                         "habríais", "habrían"],
    (SUB, PRESENTE): ["haya", "hayas", "haya", "hayamos", "hayáis", "hayan"],
    (SUB, IMPERFECTO_RA): ["hubiera", "hubieras", "hubiera", "hubiéramos",
                           "hubierais", "hubieran"],
    (SUB, IMPERFECTO_SE): ["hubiese", "hubieses", "hubiese", "hubiésemos",
                           "hubieseis", "hubiesen"],
    (SUB, FUTURO): ["hubiere", "hubieres", "hubiere", "hubiéremos",
                    "hubiereis", "hubieren"],
}

#: Short codes for the row ids. The full `mood`/`tense` strings are the
#: interface the app matches on and stay spelled out in their own columns;
#: repeating them inside 58 000 primary keys cost 2.5MB of the bundle for
#: nothing. Bundle ids never reach a user's database — `SeedImporter` mints a
#: fresh UUID for every row it copies — so these only have to be unique and
#: decodable when reading the table by hand.
SLOT_CODE = {
    (IND, PRESENTE): "ipr", (IND, INDEFINIDO): "iin",
    (IND, IMPERFECTO): "iim", (IND, FUTURO): "ifu",
    (IND, CONDICIONAL): "ico", (IND, PERFECTO): "ipf",
    (IND, PLUSCUAM): "ipl", (IND, ANTERIOR): "ian",
    (IND, FUTURO_PERF): "ifp", (IND, CONDICIONAL_PERF): "icp",
    (SUB, PRESENTE): "spr", (SUB, IMPERFECTO_RA): "sir",
    (SUB, IMPERFECTO_SE): "sis", (SUB, FUTURO): "sfu",
    (SUB, PERFECTO): "spf", (SUB, PLUSCUAM_RA): "spr2",
    (SUB, PLUSCUAM_SE): "sps", (SUB, FUTURO_PERF): "sfp",
    (IMP, AFIRMATIVO): "maf", (IMP, NEGATIVO): "mne",
    (NON, INFINITIVO): "nin", (NON, GERUNDIO): "nge",
    (NON, PARTICIPIO): "npa", (NON, INFINITIVO_COMP): "nic",
    (NON, GERUNDIO_COMP): "ngc",
}

#: (compound tense) -> (the tense of `haber` it is built from).
COMPOUND = [
    (IND, PERFECTO, (IND, PRESENTE)),
    (IND, PLUSCUAM, (IND, IMPERFECTO)),
    (IND, ANTERIOR, (IND, INDEFINIDO)),
    (IND, FUTURO_PERF, (IND, FUTURO)),
    (IND, CONDICIONAL_PERF, (IND, CONDICIONAL)),
    (SUB, PERFECTO, (SUB, PRESENTE)),
    (SUB, PLUSCUAM_RA, (SUB, IMPERFECTO_RA)),
    (SUB, PLUSCUAM_SE, (SUB, IMPERFECTO_SE)),
    (SUB, FUTURO_PERF, (SUB, FUTURO)),
]

REFLEXIVE_PRONOUNS = ["me", "te", "se", "nos", "os", "se"]

#: Weather verbs, which exist only in the third person singular. Generating the
#: other five is not a harmless extra: `yo lluevo` is not a word, and a word
#: card that prints it is teaching something false. Kept deliberately narrow —
#: `gustar` and `doler` look impersonal but are not (`yo te gusto` is fine), so
#: only the meteorological ones are listed.
IMPERSONAL_ONLY = {"llover", "nevar", "granizar", "amanecer", "atardecer"}

# --- spelling (sound-preserving, therefore NOT irregularity) ----------------


def spell_before_e(stem):
    """Keep an -ar stem's final consonant sounding the same before `e`."""
    if stem.endswith("gu"):
        return stem[:-2] + "gü"
    if stem.endswith("c"):
        return stem[:-1] + "qu"
    if stem.endswith("g"):
        return stem + "u"
    if stem.endswith("z"):
        return stem[:-1] + "c"
    return stem


def spell_before_o_a(stem):
    """The mirror rule, for a stem that meets `o` or `a`."""
    if stem.endswith("gu"):
        return stem[:-1]  # seguir -> sigo: the u has no work to do
    if stem.endswith("g"):
        return stem[:-1] + "j"  # coger -> cojo
    if stem.endswith("c"):
        return stem[:-1] + "z"  # vencer -> venzo
    if stem.endswith("qu"):
        return stem[:-2] + "c"
    return stem


def stem_change(stem, pair):
    """Replace the LAST occurrence of the stem vowel: `enc-o-ntrar`."""
    src, dst = pair
    i = stem.rfind(src)
    return stem[:i] + dst + stem[i + 1:] if i >= 0 else stem


def add_accent_weak(stem):
    """`enviar` -> `envío`: accent the last weak vowel of the boot stem."""
    for i in range(len(stem) - 1, -1, -1):
        if stem[i] in "iu":
            return stem[:i] + ACUTE[stem[i]] + stem[i + 1:]
    return stem


def hiatus(ending):
    """`iste` -> `íste`, for a stem that ends in a strong vowel."""
    return "í" + ending[1:] if ending.startswith("i") else ending


def attach_i(stem, ending):
    """Join a stem to an ending whose unstressed `i` cannot survive as written.

    Three outcomes, and Spanish picks between them by what the stem ends in:

      * `sigu` + `ió` -> `siguió`. The `u` of `gu`/`qu` is a spelling device,
        not a vowel, so nothing collides.
      * `ri` + `ió` -> `rió`. Two `i`s never stand together; the ending loses
        its own.
      * `constru` + `ieron` -> `construyeron`, `le` + `ió` -> `leyó`. An
        unstressed `i` between two vowels is written `y`.
    """
    if not ending.startswith("i"):
        return stem + ending
    if stem.endswith(("gu", "qu")):
        return stem + ending
    if stem.endswith(("i", "í")):
        return stem + ending[1:]
    if stem and stem[-1] in "aeouáéóú":
        return stem + "y" + ending[1:]
    return stem + ending


class Verb:
    """One infinitive, decomposed once so every tense can read the pieces.

    [regular] is the whole mechanism behind per-form irregularity: a second
    Verb built with `regular=True` consults none of the curated tables, so
    comparing the two paradigms slot by slot says exactly which forms deviate
    from the pattern and which merely look like they might.
    """

    def __init__(self, infinitive, regular=False):
        self.inf = infinitive
        self.regular = regular

        self.reflexive = (
            infinitive.endswith("se") and len(infinitive) >= 4
            and unaccent(infinitive[-4:-2]) in ("ar", "er", "ir")
        )
        self.base = infinitive[:-2] if self.reflexive else infinitive
        self.cls = unaccent(self.base[-2:])
        self.stem = self.base[:-2]
        # An EMPTY stem is legal, and `ir` is why: it is a whole infinitive with
        # nothing in front of the ending. Junk lemmas are rejected by the class
        # test alone — the bundle's `hablado`, `fueron` and `serán` end in `do`,
        # `on` and `an`, none of which is a conjugation class.
        self.valid = self.cls in PRESENT_ENDINGS

    # -- lookups that `regular=True` switches off --------------------------
    def curated(self, table, default=None):
        return default if self.regular else table.get(self.base, default)

    @property
    def stem_pair(self):
        return self.curated(STEM)

    @property
    def boot(self):
        pair = self.stem_pair
        return stem_change(self.stem, pair) if pair else self.stem

    @property
    def weak_stem(self):
        """The stem an -ir verb uses outside the boot: `durm`, `pid`, `sint`."""
        pair = self.stem_pair
        if pair and self.cls == "ir":
            return stem_change(self.stem, WEAKEN[pair])
        return self.stem

    # -- present indicative -------------------------------------------------
    def present(self):
        full = self.curated(PRESENT_FULL)
        if full:
            return list(full), True

        stem, boot = self.stem, self.boot
        accented = not self.regular and self.base in ACCENT
        is_uir = self.base.endswith("uir") and not self.base.endswith(
            ("guir", "quir")
        )
        ends = PRESENT_ENDINGS[self.cls]

        forms = []
        for i in range(6):
            st = boot if i in BOOT else stem
            if accented and i in BOOT:
                st = add_accent_weak(st)
            if is_uir and not self.regular and i in (1, 2, 5):
                st += "y"
            forms.append(st + ends[i])

        # The `yo` slot, in precedence order. `yo_special` is what the present
        # subjunctive needs to know: when the first person was REPLACED rather
        # than merely spelled, every subjunctive person inherits it.
        yo_special = False
        irregular_yo = self.curated(YO)
        if irregular_yo:
            forms[0], yo_special = irregular_yo, True
        elif is_uir and not self.regular:
            forms[0], yo_special = boot + "yo", True
        elif (
            not self.regular
            and self.base.endswith(("cer", "cir"))
            and len(self.base) >= 4
            and self.base[-4] in "aeiouáéíóú"
        ):
            forms[0], yo_special = stem[:-1] + "zco", True  # conocer -> conozco
        elif self.cls != "ar":
            # Sound-preserving spelling only: cojo, venzo, sigo, distingo.
            # Never for an -ar verb: `busco` and `llego` already sound right,
            # and running the rule there produced `buszo` and `juejo`.
            spelled = spell_before_o_a(boot)
            if spelled != boot:
                forms[0] = spelled + ends[0]
        return forms, yo_special

    # -- present subjunctive ------------------------------------------------
    def present_subjunctive(self):
        full = self.curated(SUBJUNCTIVE_FULL)
        if full:
            return list(full)

        present, yo_special = self.present()
        yo = present[0]
        # Every verb this reaches has a `yo` in -o; the guard is here so a new
        # curated entry cannot silently produce `sés`/`vas` shaped nonsense.
        subj_stem = yo[:-1] if yo.endswith("o") else self.boot
        ends = SUBJUNCTIVE_ENDINGS[self.cls]

        if not self.regular and self.base in ACCENT:
            # `envíe` but `enviemos`: the written accent marks a STRESSED stem,
            # and nosotros/vosotros stress the ending instead. Deriving all six
            # from the `yo` form without this produced `envíéis`, a word with
            # two accents, which Spanish does not have.
            stems = [subj_stem] * 3 + [self.stem, self.stem, subj_stem]
        elif yo_special or not self.stem_pair:
            stems = [subj_stem] * 6
        else:
            # A stem-changing verb keeps the plain stem in nosotros/vosotros —
            # `podamos`, `penséis` — except in the -ir class, which weakens:
            # `durmamos`, `sintáis`, `pidamos`.
            outside = self.weak_stem if self.cls == "ir" else self.stem
            if self.cls != "ar":
                # And it still owes the `yo` form's spelling: `elijamos`, not
                # `eligamos`; `sigamos`, not `siguamos`.
                outside = spell_before_o_a(outside)
            stems = [subj_stem] * 3 + [outside, outside, subj_stem]

        fix = spell_before_e if self.cls == "ar" else (lambda s: s)
        return [fix(stems[i]) + ends[i] for i in range(6)]

    # -- preterite ----------------------------------------------------------
    def preterite(self):
        full = self.curated(PRETERITE_FULL)
        if full:
            return list(full)

        strong = self.curated(PRETERITE_STEM)
        if strong:
            ends = list(STRONG_PRETERITE_ENDINGS)
            if strong.endswith("j"):
                ends[5] = "eron"  # dijeron, not dijieron
            forms = [strong + e for e in ends]
            if self.base in ("hacer", "hacerse"):
                forms[2] = "hizo"  # the c would go soft before o
            return forms

        ends = PRETERITE_ENDINGS[self.cls]
        stem = self.stem
        # Only the third person weakens: `dormí` but `durmió`, `pedí` but
        # `pidieron`. Every other slot keeps the plain stem.
        third = self.weak_stem if not self.regular else stem

        forms = []
        for i in range(6):
            st = third if i in (2, 5) else stem
            end = ends[i]
            if self.regular:
                if i == 0 and self.cls == "ar":
                    st = spell_before_e(st)  # busqué, llegué, empecé
                forms.append(st + end)
                continue
            if i in (2, 5):
                forms.append(attach_i(st, end))
            else:
                # A stem ending in a STRONG vowel forces a written hiatus:
                # `leíste`, `oímos`. A weak one does not — `construiste`.
                if st and st[-1] in "aeoáéó" and self.cls in ("er", "ir"):
                    end = hiatus(end)
                if i == 0 and self.cls == "ar":
                    st = spell_before_e(st)
                forms.append(st + end)
        return forms

    # -- the rest of the simple tenses --------------------------------------
    def imperfect(self):
        full = self.curated(IMPERFECT_FULL)
        return list(full) if full else [
            self.stem + e for e in IMPERFECT_ENDINGS[self.cls]
        ]

    def _future_stem(self):
        # The infinitive's own accent goes: `oír` -> `oiré`, `freír` -> `freiré`.
        # The stress has moved onto the ending, and nothing in Spanish carries
        # two written accents.
        return self.curated(FUTURE_STEM) or unaccent(self.base)

    def future(self):
        return [self._future_stem() + e for e in FUTURE_ENDINGS]

    def conditional(self):
        return [self._future_stem() + e for e in CONDITIONAL_ENDINGS]

    def _past_subjunctive(self, endings):
        """Off the third-person plural preterite, which is where every one of
        these tenses actually comes from — no separate irregular table."""
        stem = self.preterite()[5]
        stem = stem[:-3] if stem.endswith("ron") else stem
        return [
            accent_last_nucleus(stem) + endings[i] if i == 3 else stem + endings[i]
            for i in range(6)
        ]

    def imperfect_subjunctive_ra(self):
        return self._past_subjunctive(
            ["ra", "ras", "ra", "ramos", "rais", "ran"]
        )

    def imperfect_subjunctive_se(self):
        return self._past_subjunctive(
            ["se", "ses", "se", "semos", "seis", "sen"]
        )

    def future_subjunctive(self):
        return self._past_subjunctive(
            ["re", "res", "re", "remos", "reis", "ren"]
        )

    # -- non-finite ---------------------------------------------------------
    def gerund(self):
        irregular = self.curated(GERUND_IRREGULAR)
        if irregular:
            return irregular
        if self.cls == "ar":
            return self.stem + "ando"
        if self.regular:
            return self.stem + "iendo"
        # `leyendo`, `durmiendo`, `riendo`, `siguiendo` — all four fall out of
        # the weakened stem plus the one joining rule.
        return attach_i(self.weak_stem, "iendo")

    def participle(self):
        irregular = self.curated(PARTICIPLE_IRREGULAR)
        if irregular:
            return irregular
        if self.cls == "ar":
            return self.stem + "ado"
        # `leído`, `oído`, `traído`: a strong vowel before the `i` breaks the
        # diphthong. `construido` does not, because `u` is weak.
        if not self.regular and self.stem and self.stem[-1] in "aeoáéó":
            return self.stem + "ído"
        return self.stem + "ido"

    # -- imperative ---------------------------------------------------------
    def imperative_affirmative(self):
        """Five slots. Only `tú` is its own form; the rest is the subjunctive.

        `vosotros` is the infinitive with its `r` swapped for a `d`, and that
        holds for every verb in Spanish without exception — including the ones
        whose every other slot is irregular, which is why `ser` gives `sed`.
        """
        subj = self.present_subjunctive()
        tu = self.curated(IMPERATIVE_TU) or self.present()[0][2]
        vosotros = self.base[:-1] + "d"
        return [tu, subj[2], subj[3], vosotros, subj[5]]

    def imperative_negative(self):
        """`no` plus the subjunctive, in all five slots. There is no other rule."""
        subj = self.present_subjunctive()
        picked = [subj[1], subj[2], subj[3], subj[4], subj[5]]
        return ["no " + f for f in picked]


def _proclitic(forms, offset=0):
    """`me acuesto`: the pronoun stands before a finite form."""
    return [
        "{} {}".format(REFLEXIVE_PRONOUNS[i + offset], f)
        for i, f in enumerate(forms)
    ]


def _negative_reflexive(forms):
    """`no te acuestes`: the pronoun goes between `no` and the verb."""
    out = []
    for i, f in enumerate(forms):
        pronoun = REFLEXIVE_PRONOUNS[i + 1]
        out.append("no {} {}".format(pronoun, f[3:]))
    return out


def _imperative_reflexive(verb, forms):
    """`acuéstate`, `acostémonos`, `acostaos`: the pronoun attaches.

    Three slots lose a letter to the pronoun and it is not decoration:
    `acostemos` + `nos` drops the `s`, `acostad` + `os` drops the `d`, and an
    -ir verb's `vosotros` then needs an accent to keep its hiatus (`vestíos`).
    """
    tu, usted, nosotros, vosotros, ustedes = forms
    if verb.base == "ir":
        # The one verb whose reflexive imperative is not built this way.
        return ["vete", "váyase", "vámonos", "idos", "váyanse"]
    nos = add_enclitic(nosotros[:-1] if nosotros.endswith("s") else nosotros,
                       "nos")
    stem = vosotros[:-1] if vosotros.endswith("d") else vosotros
    if verb.cls == "ir":
        stem = accent_last_nucleus(stem)
    return [
        add_enclitic(tu, "te"),
        add_enclitic(usted, "se"),
        nos,
        stem + "os",
        add_enclitic(ustedes, "se"),
    ]


def paradigm(infinitive, regular=False):
    """Every slot of one verb: {(mood, tense): [(person, number, form)]}.

    Returns None for a lemma that is not a conjugable infinitive — the bundle
    carries a handful of participles and finite forms mislabelled as verbs
    (`hablado`, `fueron`, `serán`), and inventing a paradigm for them would
    put six tenses of nonsense on a word card.
    """
    verb = Verb(infinitive, regular=regular)
    if not verb.valid:
        return None

    simple = {
        (IND, PRESENTE): verb.present()[0],
        (IND, INDEFINIDO): verb.preterite(),
        (IND, IMPERFECTO): verb.imperfect(),
        (IND, FUTURO): verb.future(),
        (IND, CONDICIONAL): verb.conditional(),
        (SUB, PRESENTE): verb.present_subjunctive(),
        (SUB, IMPERFECTO_RA): verb.imperfect_subjunctive_ra(),
        (SUB, IMPERFECTO_SE): verb.imperfect_subjunctive_se(),
        (SUB, FUTURO): verb.future_subjunctive(),
    }

    participle = verb.participle()
    compound = {
        (mood, tense): ["{} {}".format(h, participle) for h in HABER[source]]
        for mood, tense, source in COMPOUND
    }

    imperative = {
        (IMP, AFIRMATIVO): verb.imperative_affirmative(),
        (IMP, NEGATIVO): verb.imperative_negative(),
    }

    gerund, infinitive_form = verb.gerund(), verb.inf
    non_finite = {
        (NON, INFINITIVO): [infinitive_form],
        (NON, GERUNDIO): [gerund],
        # The participle never takes a reflexive pronoun, which is why it is
        # written here and not touched again below.
        (NON, PARTICIPIO): [participle],
        (NON, INFINITIVO_COMP): ["haber " + participle],
        (NON, GERUNDIO_COMP): ["habiendo " + participle],
    }

    if verb.reflexive:
        simple = {k: _proclitic(v) for k, v in simple.items()}
        compound = {k: _proclitic(v) for k, v in compound.items()}
        imperative = {
            (IMP, AFIRMATIVO): _imperative_reflexive(
                verb, imperative[(IMP, AFIRMATIVO)]
            ),
            (IMP, NEGATIVO): _negative_reflexive(imperative[(IMP, NEGATIVO)]),
        }
        non_finite[(NON, INFINITIVO)] = [infinitive_form]
        non_finite[(NON, GERUNDIO)] = [add_enclitic(gerund, "se")]
        non_finite[(NON, INFINITIVO_COMP)] = ["haberse " + participle]
        non_finite[(NON, GERUNDIO_COMP)] = ["habiéndose " + participle]

    out = {}
    for key, forms in list(simple.items()) + list(compound.items()):
        out[key] = [(p, n, forms[i]) for i, (p, n) in enumerate(PERSONS)]
    for key, forms in imperative.items():
        out[key] = [(p, n, forms[i]) for i, (p, n) in enumerate(IMP_PERSONS)]
    for key, forms in non_finite.items():
        out[key] = [(NO_PERSON[0], NO_PERSON[1], forms[0])]

    if verb.base in IMPERSONAL_ONLY:
        # Third singular and the non-finite forms; no imperative at all, since
        # there is nobody to give the rain an order.
        out = {
            key: [s for s in slots if s[0] in (0, 3) and s[1] in ("", "sg")]
            for key, slots in out.items()
            if key[0] != IMP
        }
    return out


def paradigm_with_flags(infinitive):
    """The paradigm, each slot paired with whether it is irregular.

    Irregular means "differs from what the regular pattern predicts for this
    same infinitive" — a definition that needs no per-verb judgement call and
    stays correct as the curated tables grow.
    """
    actual = paradigm(infinitive)
    if actual is None:
        return None
    baseline = paradigm(infinitive, regular=True) or {}
    out = {}
    for key, slots in actual.items():
        reference = {(p, n): f for p, n, f in baseline.get(key, [])}
        out[key] = [
            (p, n, f, reference.get((p, n)) != f) for p, n, f in slots
        ]
    return out


# ---- self-test -------------------------------------------------------------
# Reference forms, checked against standard paradigms. The old generator tested
# 21 verbs in one tense; this tests the tenses that are new, because a table
# with a typo in it produces plausible Spanish and the shipped bundle is the
# only place anyone would ever notice.
EXPECTED = {
    ("hablar", IND, PRESENTE): ["hablo", "hablas", "habla", "hablamos", "habláis", "hablan"],
    ("hablar", IND, INDEFINIDO): ["hablé", "hablaste", "habló", "hablamos", "hablasteis", "hablaron"],
    ("hablar", IND, IMPERFECTO): ["hablaba", "hablabas", "hablaba", "hablábamos", "hablabais", "hablaban"],
    ("hablar", IND, FUTURO): ["hablaré", "hablarás", "hablará", "hablaremos", "hablaréis", "hablarán"],
    ("hablar", IND, CONDICIONAL): ["hablaría", "hablarías", "hablaría", "hablaríamos", "hablaríais", "hablarían"],
    ("hablar", SUB, PRESENTE): ["hable", "hables", "hable", "hablemos", "habléis", "hablen"],
    ("hablar", SUB, IMPERFECTO_RA): ["hablara", "hablaras", "hablara", "habláramos", "hablarais", "hablaran"],
    ("hablar", SUB, IMPERFECTO_SE): ["hablase", "hablases", "hablase", "hablásemos", "hablaseis", "hablasen"],
    ("hablar", SUB, FUTURO): ["hablare", "hablares", "hablare", "habláremos", "hablareis", "hablaren"],
    ("hablar", IND, PERFECTO): ["he hablado", "has hablado", "ha hablado", "hemos hablado", "habéis hablado", "han hablado"],
    ("hablar", IND, PLUSCUAM): ["había hablado", "habías hablado", "había hablado", "habíamos hablado", "habíais hablado", "habían hablado"],
    ("hablar", IND, FUTURO_PERF): ["habré hablado", "habrás hablado", "habrá hablado", "habremos hablado", "habréis hablado", "habrán hablado"],
    ("hablar", SUB, PLUSCUAM_RA): ["hubiera hablado", "hubieras hablado", "hubiera hablado", "hubiéramos hablado", "hubierais hablado", "hubieran hablado"],
    ("hablar", IMP, AFIRMATIVO): ["habla", "hable", "hablemos", "hablad", "hablen"],
    ("hablar", IMP, NEGATIVO): ["no hables", "no hable", "no hablemos", "no habléis", "no hablen"],
    ("hablar", NON, GERUNDIO): ["hablando"],
    ("hablar", NON, PARTICIPIO): ["hablado"],

    ("comer", IND, PRESENTE): ["como", "comes", "come", "comemos", "coméis", "comen"],
    ("comer", IND, INDEFINIDO): ["comí", "comiste", "comió", "comimos", "comisteis", "comieron"],
    ("comer", SUB, PRESENTE): ["coma", "comas", "coma", "comamos", "comáis", "coman"],
    ("comer", IMP, AFIRMATIVO): ["come", "coma", "comamos", "comed", "coman"],
    ("vivir", IND, PRESENTE): ["vivo", "vives", "vive", "vivimos", "vivís", "viven"],
    ("vivir", IND, IMPERFECTO): ["vivía", "vivías", "vivía", "vivíamos", "vivíais", "vivían"],
    ("vivir", IMP, AFIRMATIVO): ["vive", "viva", "vivamos", "vivid", "vivan"],

    # Strong preterites, and the two subjunctives that fall out of them.
    ("tener", IND, PRESENTE): ["tengo", "tienes", "tiene", "tenemos", "tenéis", "tienen"],
    ("tener", IND, INDEFINIDO): ["tuve", "tuviste", "tuvo", "tuvimos", "tuvisteis", "tuvieron"],
    ("tener", IND, FUTURO): ["tendré", "tendrás", "tendrá", "tendremos", "tendréis", "tendrán"],
    ("tener", IND, CONDICIONAL): ["tendría", "tendrías", "tendría", "tendríamos", "tendríais", "tendrían"],
    ("tener", SUB, PRESENTE): ["tenga", "tengas", "tenga", "tengamos", "tengáis", "tengan"],
    ("tener", SUB, IMPERFECTO_RA): ["tuviera", "tuvieras", "tuviera", "tuviéramos", "tuvierais", "tuvieran"],
    ("tener", IMP, AFIRMATIVO): ["ten", "tenga", "tengamos", "tened", "tengan"],
    ("tener", IMP, NEGATIVO): ["no tengas", "no tenga", "no tengamos", "no tengáis", "no tengan"],
    ("decir", IND, PRESENTE): ["digo", "dices", "dice", "decimos", "decís", "dicen"],
    ("decir", IND, INDEFINIDO): ["dije", "dijiste", "dijo", "dijimos", "dijisteis", "dijeron"],
    ("decir", IND, FUTURO): ["diré", "dirás", "dirá", "diremos", "diréis", "dirán"],
    ("decir", SUB, IMPERFECTO_RA): ["dijera", "dijeras", "dijera", "dijéramos", "dijerais", "dijeran"],
    ("decir", NON, GERUNDIO): ["diciendo"],
    ("decir", NON, PARTICIPIO): ["dicho"],
    ("decir", IMP, AFIRMATIVO): ["di", "diga", "digamos", "decid", "digan"],
    ("hacer", IND, INDEFINIDO): ["hice", "hiciste", "hizo", "hicimos", "hicisteis", "hicieron"],
    ("hacer", IND, FUTURO): ["haré", "harás", "hará", "haremos", "haréis", "harán"],
    ("hacer", NON, PARTICIPIO): ["hecho"],
    ("hacer", IND, PERFECTO): ["he hecho", "has hecho", "ha hecho", "hemos hecho", "habéis hecho", "han hecho"],
    ("hacer", IMP, AFIRMATIVO): ["haz", "haga", "hagamos", "haced", "hagan"],
    ("estar", IND, INDEFINIDO): ["estuve", "estuviste", "estuvo", "estuvimos", "estuvisteis", "estuvieron"],
    ("estar", SUB, PRESENTE): ["esté", "estés", "esté", "estemos", "estéis", "estén"],
    ("poder", IND, INDEFINIDO): ["pude", "pudiste", "pudo", "pudimos", "pudisteis", "pudieron"],
    ("poder", IND, FUTURO): ["podré", "podrás", "podrá", "podremos", "podréis", "podrán"],
    ("poder", SUB, PRESENTE): ["pueda", "puedas", "pueda", "podamos", "podáis", "puedan"],
    ("poder", NON, GERUNDIO): ["pudiendo"],
    ("poner", IND, INDEFINIDO): ["puse", "pusiste", "puso", "pusimos", "pusisteis", "pusieron"],
    ("poner", SUB, PRESENTE): ["ponga", "pongas", "ponga", "pongamos", "pongáis", "pongan"],
    ("poner", NON, PARTICIPIO): ["puesto"],
    ("poner", IMP, AFIRMATIVO): ["pon", "ponga", "pongamos", "poned", "pongan"],
    ("querer", IND, INDEFINIDO): ["quise", "quisiste", "quiso", "quisimos", "quisisteis", "quisieron"],
    ("querer", IND, FUTURO): ["querré", "querrás", "querrá", "querremos", "querréis", "querrán"],
    ("querer", SUB, PRESENTE): ["quiera", "quieras", "quiera", "queramos", "queráis", "quieran"],
    ("saber", IND, INDEFINIDO): ["supe", "supiste", "supo", "supimos", "supisteis", "supieron"],
    ("saber", SUB, PRESENTE): ["sepa", "sepas", "sepa", "sepamos", "sepáis", "sepan"],
    ("venir", IND, INDEFINIDO): ["vine", "viniste", "vino", "vinimos", "vinisteis", "vinieron"],
    ("venir", NON, GERUNDIO): ["viniendo"],
    ("venir", IMP, AFIRMATIVO): ["ven", "venga", "vengamos", "venid", "vengan"],
    ("traer", IND, INDEFINIDO): ["traje", "trajiste", "trajo", "trajimos", "trajisteis", "trajeron"],
    ("traer", NON, GERUNDIO): ["trayendo"],
    ("traer", NON, PARTICIPIO): ["traído"],
    ("traer", SUB, PRESENTE): ["traiga", "traigas", "traiga", "traigamos", "traigáis", "traigan"],
    ("conducir", IND, INDEFINIDO): ["conduje", "condujiste", "condujo", "condujimos", "condujisteis", "condujeron"],
    ("conducir", IND, PRESENTE): ["conduzco", "conduces", "conduce", "conducimos", "conducís", "conducen"],
    ("andar", IND, INDEFINIDO): ["anduve", "anduviste", "anduvo", "anduvimos", "anduvisteis", "anduvieron"],
    ("caber", IND, INDEFINIDO): ["cupe", "cupiste", "cupo", "cupimos", "cupisteis", "cupieron"],
    ("caber", IND, FUTURO): ["cabré", "cabrás", "cabrá", "cabremos", "cabréis", "cabrán"],

    # ser / ir / dar / ver: the four that share almost nothing with anything.
    ("ser", IND, PRESENTE): ["soy", "eres", "es", "somos", "sois", "son"],
    ("ser", IND, INDEFINIDO): ["fui", "fuiste", "fue", "fuimos", "fuisteis", "fueron"],
    ("ser", IND, IMPERFECTO): ["era", "eras", "era", "éramos", "erais", "eran"],
    ("ser", SUB, PRESENTE): ["sea", "seas", "sea", "seamos", "seáis", "sean"],
    ("ser", SUB, IMPERFECTO_RA): ["fuera", "fueras", "fuera", "fuéramos", "fuerais", "fueran"],
    ("ser", IMP, AFIRMATIVO): ["sé", "sea", "seamos", "sed", "sean"],
    ("ser", NON, GERUNDIO): ["siendo"],
    ("ir", IND, PRESENTE): ["voy", "vas", "va", "vamos", "vais", "van"],
    ("ir", IND, INDEFINIDO): ["fui", "fuiste", "fue", "fuimos", "fuisteis", "fueron"],
    ("ir", IND, IMPERFECTO): ["iba", "ibas", "iba", "íbamos", "ibais", "iban"],
    ("ir", SUB, PRESENTE): ["vaya", "vayas", "vaya", "vayamos", "vayáis", "vayan"],
    ("ir", NON, GERUNDIO): ["yendo"],
    ("ir", IMP, AFIRMATIVO): ["ve", "vaya", "vayamos", "id", "vayan"],
    ("dar", IND, INDEFINIDO): ["di", "diste", "dio", "dimos", "disteis", "dieron"],
    ("dar", SUB, PRESENTE): ["dé", "des", "dé", "demos", "deis", "den"],
    ("dar", SUB, IMPERFECTO_RA): ["diera", "dieras", "diera", "diéramos", "dierais", "dieran"],
    ("ver", IND, INDEFINIDO): ["vi", "viste", "vio", "vimos", "visteis", "vieron"],
    ("ver", IND, IMPERFECTO): ["veía", "veías", "veía", "veíamos", "veíais", "veían"],
    ("ver", NON, PARTICIPIO): ["visto"],
    ("ver", SUB, PRESENTE): ["vea", "veas", "vea", "veamos", "veáis", "vean"],
    ("haber", IND, PRESENTE): ["he", "has", "ha", "hemos", "habéis", "han"],
    ("haber", IND, INDEFINIDO): ["hube", "hubiste", "hubo", "hubimos", "hubisteis", "hubieron"],
    ("haber", SUB, PRESENTE): ["haya", "hayas", "haya", "hayamos", "hayáis", "hayan"],

    # -ir stem changers: the class that weakens outside the boot.
    ("pedir", IND, PRESENTE): ["pido", "pides", "pide", "pedimos", "pedís", "piden"],
    ("pedir", IND, INDEFINIDO): ["pedí", "pediste", "pidió", "pedimos", "pedisteis", "pidieron"],
    ("pedir", SUB, PRESENTE): ["pida", "pidas", "pida", "pidamos", "pidáis", "pidan"],
    ("pedir", SUB, IMPERFECTO_RA): ["pidiera", "pidieras", "pidiera", "pidiéramos", "pidierais", "pidieran"],
    ("pedir", NON, GERUNDIO): ["pidiendo"],
    ("dormir", IND, PRESENTE): ["duermo", "duermes", "duerme", "dormimos", "dormís", "duermen"],
    ("dormir", IND, INDEFINIDO): ["dormí", "dormiste", "durmió", "dormimos", "dormisteis", "durmieron"],
    ("dormir", SUB, PRESENTE): ["duerma", "duermas", "duerma", "durmamos", "durmáis", "duerman"],
    ("dormir", NON, GERUNDIO): ["durmiendo"],
    ("sentir", IND, INDEFINIDO): ["sentí", "sentiste", "sintió", "sentimos", "sentisteis", "sintieron"],
    ("sentir", SUB, PRESENTE): ["sienta", "sientas", "sienta", "sintamos", "sintáis", "sientan"],
    ("sentir", NON, GERUNDIO): ["sintiendo"],
    ("morir", NON, PARTICIPIO): ["muerto"],
    ("morir", NON, GERUNDIO): ["muriendo"],
    ("seguir", IND, PRESENTE): ["sigo", "sigues", "sigue", "seguimos", "seguís", "siguen"],
    ("seguir", SUB, PRESENTE): ["siga", "sigas", "siga", "sigamos", "sigáis", "sigan"],
    ("seguir", IND, INDEFINIDO): ["seguí", "seguiste", "siguió", "seguimos", "seguisteis", "siguieron"],
    ("elegir", IND, PRESENTE): ["elijo", "eliges", "elige", "elegimos", "elegís", "eligen"],
    ("elegir", SUB, PRESENTE): ["elija", "elijas", "elija", "elijamos", "elijáis", "elijan"],

    # -ar/-er stem changers keep the plain stem in nosotros/vosotros.
    ("pensar", IND, PRESENTE): ["pienso", "piensas", "piensa", "pensamos", "pensáis", "piensan"],
    ("pensar", SUB, PRESENTE): ["piense", "pienses", "piense", "pensemos", "penséis", "piensen"],
    ("volver", SUB, PRESENTE): ["vuelva", "vuelvas", "vuelva", "volvamos", "volváis", "vuelvan"],
    ("volver", NON, PARTICIPIO): ["vuelto"],
    ("empezar", IND, INDEFINIDO): ["empecé", "empezaste", "empezó", "empezamos", "empezasteis", "empezaron"],
    ("empezar", SUB, PRESENTE): ["empiece", "empieces", "empiece", "empecemos", "empecéis", "empiecen"],
    ("jugar", IND, PRESENTE): ["juego", "juegas", "juega", "jugamos", "jugáis", "juegan"],
    ("jugar", SUB, PRESENTE): ["juegue", "juegues", "juegue", "juguemos", "juguéis", "jueguen"],
    ("jugar", IND, INDEFINIDO): ["jugué", "jugaste", "jugó", "jugamos", "jugasteis", "jugaron"],

    # Spelling that is only spelling: these must come out REGULAR.
    ("buscar", IND, INDEFINIDO): ["busqué", "buscaste", "buscó", "buscamos", "buscasteis", "buscaron"],
    ("buscar", SUB, PRESENTE): ["busque", "busques", "busque", "busquemos", "busquéis", "busquen"],
    ("llegar", IND, INDEFINIDO): ["llegué", "llegaste", "llegó", "llegamos", "llegasteis", "llegaron"],
    ("llegar", SUB, PRESENTE): ["llegue", "llegues", "llegue", "lleguemos", "lleguéis", "lleguen"],
    ("coger", IND, PRESENTE): ["cojo", "coges", "coge", "cogemos", "cogéis", "cogen"],
    ("coger", SUB, PRESENTE): ["coja", "cojas", "coja", "cojamos", "cojáis", "cojan"],
    ("cruzar", SUB, PRESENTE): ["cruce", "cruces", "cruce", "crucemos", "crucéis", "crucen"],

    # Vowel-stem -er/-ir: the y and the hiatus.
    ("leer", IND, INDEFINIDO): ["leí", "leíste", "leyó", "leímos", "leísteis", "leyeron"],
    ("leer", NON, GERUNDIO): ["leyendo"],
    ("leer", NON, PARTICIPIO): ["leído"],
    ("leer", SUB, IMPERFECTO_RA): ["leyera", "leyeras", "leyera", "leyéramos", "leyerais", "leyeran"],
    ("oír", IND, PRESENTE): ["oigo", "oyes", "oye", "oímos", "oís", "oyen"],
    ("oír", IND, INDEFINIDO): ["oí", "oíste", "oyó", "oímos", "oísteis", "oyeron"],
    ("oír", NON, PARTICIPIO): ["oído"],
    ("caer", IND, INDEFINIDO): ["caí", "caíste", "cayó", "caímos", "caísteis", "cayeron"],
    ("caer", NON, PARTICIPIO): ["caído"],
    ("construir", IND, PRESENTE): ["construyo", "construyes", "construye", "construimos", "construís", "construyen"],
    ("construir", IND, INDEFINIDO): ["construí", "construiste", "construyó", "construimos", "construisteis", "construyeron"],
    ("construir", SUB, PRESENTE): ["construya", "construyas", "construya", "construyamos", "construyáis", "construyan"],
    ("construir", NON, PARTICIPIO): ["construido"],
    ("construir", NON, GERUNDIO): ["construyendo"],

    # zc, and the participles the compound tenses inherit.
    ("conocer", IND, PRESENTE): ["conozco", "conoces", "conoce", "conocemos", "conocéis", "conocen"],
    ("conocer", SUB, PRESENTE): ["conozca", "conozcas", "conozca", "conozcamos", "conozcáis", "conozcan"],
    ("abrir", NON, PARTICIPIO): ["abierto"],
    ("escribir", NON, PARTICIPIO): ["escrito"],
    ("romper", NON, PARTICIPIO): ["roto"],
    ("resolver", NON, PARTICIPIO): ["resuelto"],
    ("descubrir", IND, PERFECTO): ["he descubierto", "has descubierto", "ha descubierto", "hemos descubierto", "habéis descubierto", "han descubierto"],
    ("salir", IND, FUTURO): ["saldré", "saldrás", "saldrá", "saldremos", "saldréis", "saldrán"],
    ("salir", IMP, AFIRMATIVO): ["sal", "salga", "salgamos", "salid", "salgan"],
    ("enviar", IND, PRESENTE): ["envío", "envías", "envía", "enviamos", "enviáis", "envían"],
    ("continuar", IND, PRESENTE): ["continúo", "continúas", "continúa", "continuamos", "continuáis", "continúan"],
    ("oler", IND, PRESENTE): ["huelo", "hueles", "huele", "olemos", "oléis", "huelen"],
    # -iar/-uar: the accent marks a stressed stem, so it stops at the boot.
    ("enviar", SUB, PRESENTE): ["envíe", "envíes", "envíe", "enviemos", "enviéis", "envíen"],
    ("continuar", SUB, PRESENTE): ["continúe", "continúes", "continúe", "continuemos", "continuéis", "continúen"],
    # An accented infinitive loses its accent once the stress moves to the end.
    ("oír", IND, FUTURO): ["oiré", "oirás", "oirá", "oiremos", "oiréis", "oirán"],
    ("reír", IND, CONDICIONAL): ["reiría", "reirías", "reiría", "reiríamos", "reiríais", "reirían"],
    # `soñar` must survive accent-stripping with its ñ intact.
    ("soñar", IND, FUTURO): ["soñaré", "soñarás", "soñará", "soñaremos", "soñaréis", "soñarán"],
    ("soñar", IND, PRESENTE): ["sueño", "sueñas", "sueña", "soñamos", "soñáis", "sueñan"],
    ("averiguar", SUB, PRESENTE): ["averigüe", "averigües", "averigüe", "averigüemos", "averigüéis", "averigüen"],
    # `rió`, not RAE's post-2010 `rio`. The engine follows the rule rather than
    # carrying a three-verb table for a norm change most teaching material has
    # not adopted, and the drill folds accents when grading anyway, so the
    # distinction never reaches the learner as a wrong answer.
    ("reír", IND, INDEFINIDO): ["reí", "reíste", "rió", "reímos", "reísteis", "rieron"],

    # Reflexives: proclitic everywhere, enclitic in the affirmative imperative.
    ("acostarse", IND, PRESENTE): ["me acuesto", "te acuestas", "se acuesta", "nos acostamos", "os acostáis", "se acuestan"],
    ("acostarse", IND, PERFECTO): ["me he acostado", "te has acostado", "se ha acostado", "nos hemos acostado", "os habéis acostado", "se han acostado"],
    ("acostarse", IMP, AFIRMATIVO): ["acuéstate", "acuéstese", "acostémonos", "acostaos", "acuéstense"],
    ("acostarse", IMP, NEGATIVO): ["no te acuestes", "no se acueste", "no nos acostemos", "no os acostéis", "no se acuesten"],
    ("acostarse", NON, GERUNDIO): ["acostándose"],
    ("lavarse", IMP, AFIRMATIVO): ["lávate", "lávese", "lavémonos", "lavaos", "lávense"],
    ("levantarse", IMP, AFIRMATIVO): ["levántate", "levántese", "levantémonos", "levantaos", "levántense"],
    ("vestirse", IMP, AFIRMATIVO): ["vístete", "vístase", "vistámonos", "vestíos", "vístanse"],
    ("ponerse", IMP, AFIRMATIVO): ["ponte", "póngase", "pongámonos", "poneos", "pónganse"],
    ("irse", IMP, AFIRMATIVO): ["vete", "váyase", "vámonos", "idos", "váyanse"],
    ("ducharse", NON, GERUNDIO): ["duchándose"],
    ("moverse", IMP, AFIRMATIVO): ["muévete", "muévase", "movámonos", "moveos", "muévanse"],
}

#: Forms that must be flagged irregular, and forms that must NOT be. The flag
#: drives the word card's terracotta tint and the drill's «only irregular»
#: filter, so it is worth asserting directly rather than trusting the diff.
EXPECTED_FLAGS = {
    ("tener", IND, PRESENTE): [True, True, True, False, False, True],
    ("hablar", IND, PRESENTE): [False] * 6,
    ("buscar", IND, INDEFINIDO): [False] * 6,
    ("coger", IND, PRESENTE): [False] * 6,
    ("llegar", SUB, PRESENTE): [False] * 6,
    ("conocer", IND, PRESENTE): [True, False, False, False, False, False],
    ("dormir", IND, INDEFINIDO): [False, False, True, False, False, True],
    ("pensar", SUB, PRESENTE): [True, True, True, False, False, True],
    ("comer", IND, INDEFINIDO): [False] * 6,
    ("vivir", IND, IMPERFECTO): [False] * 6,
}


def selftest():
    bad = 0
    for (verb, mood, tense), expected in sorted(EXPECTED.items()):
        forms = paradigm(verb)
        if forms is None:
            print("  FAIL {}: not conjugable".format(verb))
            bad += 1
            continue
        got = [f for _, _, f in forms[(mood, tense)]]
        if got != expected:
            bad += 1
            print("  FAIL {} {}/{}:\n    got      {}\n    expected {}".format(
                verb, mood, tense, got, expected))

    for (verb, mood, tense), expected in sorted(EXPECTED_FLAGS.items()):
        flagged = paradigm_with_flags(verb)
        got = [irr for _, _, _, irr in flagged[(mood, tense)]]
        if got != expected:
            bad += 1
            print("  FAIL flags {} {}/{}:\n    got      {}\n    expected {}".format(
                verb, mood, tense, got, expected))

    total = len(EXPECTED) + len(EXPECTED_FLAGS)
    print("self-test: {}/{} paradigm slots passed".format(total - bad, total))
    return bad == 0


def main():
    if not selftest():
        print("ABORT: self-test failed, not writing DB")
        return
    con = sqlite3.connect(paths.require(paths.DB))
    cur = con.cursor()
    cur.execute("DROP TABLE IF EXISTS conjugation")
    cur.execute("""CREATE TABLE conjugation(
        id TEXT PRIMARY KEY, lemma_id TEXT, form TEXT, tense TEXT, mood TEXT,
        person INTEGER, number TEXT, is_irregular INTEGER)""")
    # The app reads this table exactly one way — every form of one lemma, at
    # capture time — so one index on `lemma_id` is the whole access pattern. A
    # second index on (lemma_id, mood, tense) was tried and dropped: it cost
    # more than the forms themselves and served no query.
    cur.execute("CREATE INDEX idx_conj_lemma ON conjugation(lemma_id)")

    verbs = cur.execute(
        "SELECT id, text FROM lemma WHERE part_of_speech LIKE '%verb%'"
    ).fetchall()

    rows, irregular, conjugated = 0, 0, 0
    skipped = []
    for lemma_id, text in verbs:
        slots = paradigm_with_flags(text)
        if slots is None:
            skipped.append(text)
            continue
        conjugated += 1
        for (mood, tense), forms in slots.items():
            for person, number, form, is_irregular in forms:
                slot = "{}{}".format(person, number) if person else "x"
                cur.execute(
                    "INSERT INTO conjugation VALUES (?,?,?,?,?,?,?,?)",
                    ("{}_{}{}".format(lemma_id, SLOT_CODE[(mood, tense)], slot),
                     lemma_id, form, tense, mood, person, number,
                     1 if is_irregular else 0),
                )
                rows += 1
                if is_irregular:
                    irregular += 1

    # Every UI string that quotes "how many forms does this verb have" reads
    # these from the shipped bundle rather than from a plan document.
    per_verb = rows // conjugated if conjugated else 0
    for key, value in [
        ("conjugations", str(rows)),
        ("conjugated_verbs", str(conjugated)),
        ("verb_lemmas", str(len(verbs))),
        ("conjugation_forms_per_verb", str(per_verb)),
        ("conjugation_tenses", str(len(paradigm("hablar")))),
    ]:
        cur.execute("INSERT OR REPLACE INTO meta VALUES (?,?)", (key, value))
    con.commit()

    print("conjugated {}/{} verbs -> {} forms ({} per verb, {} irregular)"
          .format(conjugated, len(verbs), rows, per_verb, irregular))
    if skipped:
        print("  not conjugable ({}): {}".format(
            len(skipped), ", ".join(sorted(skipped))))
    for verb in ("hablar", "tener", "ir", "acostarse", "conocer"):
        row = cur.execute(
            """SELECT c.form FROM conjugation c JOIN lemma l ON c.lemma_id=l.id
               WHERE l.text=? AND c.mood=? AND c.tense=?
               ORDER BY c.number DESC, c.person""",
            (verb, IND, INDEFINIDO)).fetchall()
        print("  {:12s} indefinido: {}".format(
            verb, ", ".join(r[0] for r in row)))
    con.close()


if __name__ == "__main__":
    main()
