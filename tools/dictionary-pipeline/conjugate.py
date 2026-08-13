#!/usr/bin/env python3
"""Generate present-indicative (presente) conjugations for verb lemmas and add
them to dictionary.sqlite as a `conjugation` table (DATA_MODEL ConjugationForm).

MVP scope: presente indicative only, 6 forms per verb. Rule-based engine:
  regular -ar/-er/-ir  +  curated stem-change / irregular-yo / fully-irregular maps
  +  spelling rules (-cer/-cir zc, -ger/-gir j, -guir drop-u, -uir add-y, -iar/-uar accent)
  +  reflexive (-se) handling. Self-tested against known forms before writing.
"""
import sqlite3

import paths

ENDINGS = {
    "ar": ["o", "as", "a", "amos", "áis", "an"],
    "er": ["o", "es", "e", "emos", "éis", "en"],
    "ir": ["o", "es", "e", "imos", "ís", "en"],
}
BOOT = {0, 1, 2, 5}  # yo, tú, él, ellos (stressed-stem "boot")

# fully irregular: explicit 6 forms
FULL = {
    "ser": ["soy","eres","es","somos","sois","son"],
    "estar": ["estoy","estás","está","estamos","estáis","están"],
    "ir": ["voy","vas","va","vamos","vais","van"],
    "haber": ["he","has","ha","hemos","habéis","han"],
    "ver": ["veo","ves","ve","vemos","veis","ven"],
    "dar": ["doy","das","da","damos","dais","dan"],
    "saber": ["sé","sabes","sabe","sabemos","sabéis","saben"],
    "oír": ["oigo","oyes","oye","oímos","oís","oyen"],
    "oler": ["huelo","hueles","huele","olemos","oléis","huelen"],
    "reír": ["río","ríes","ríe","reímos","reís","ríen"],
    "sonreír": ["sonrío","sonríes","sonríe","sonreímos","sonreís","sonríen"],
    "caber": ["quepo","cabes","cabe","cabemos","cabéis","caben"],
}
# stem change (applied to boot forms): base -> (src_vowel, dst)
STEM = {}
for v in ("querer empezar cerrar pensar entender perder comenzar encender sentar despertar "
          "preferir sentir mentir divertir calentar recomendar fregar regar nevar "
          "tener venir mantener obtener contener detener entretener convenir intervenir").split():
    STEM[v] = ("e","ie")
for v in "poder volver dormir contar encontrar costar recordar mostrar volar soñar almorzar morir acostar doler llover mover resolver probar aprobar colgar sonar rogar".split():
    STEM[v] = ("o","ue")
for v in ("pedir servir repetir seguir conseguir vestir elegir corregir medir despedir "
          "impedir freír perseguir decir predecir").split():
    STEM[v] = ("e","i")
STEM["jugar"] = ("u","ue")
# irregular yo (may combine with a stem change): base -> yo form
YO = {
    "tener":"tengo","venir":"vengo","poner":"pongo","salir":"salgo","valer":"valgo",
    "hacer":"hago","decir":"digo","traer":"traigo","caer":"caigo",
    "mantener":"mantengo","obtener":"obtengo","contener":"contengo","detener":"detengo",
    "suponer":"supongo","proponer":"propongo","componer":"compongo",
}
# -iar/-uar that take a written accent in boot forms
ACCENT = set("enviar esquiar guiar variar criar ampliar enfriar fiar liar "
             "continuar actuar situar evaluar graduar acentuar".split())

def stem_change(stem, pair):
    src, dst = pair
    i = stem.rfind(src)
    return stem[:i] + dst + stem[i+1:] if i >= 0 else stem

def add_accent(stem):
    for i in range(len(stem)-1, -1, -1):
        if stem[i] in "iu":
            return stem[:i] + {"i":"í","u":"ú"}[stem[i]] + stem[i+1:]
    return stem

def conjugate_base(base):
    if base in FULL:
        return FULL[base], True
    end = base[-2:]
    if end not in ENDINGS:
        return None, False
    stem, ends = base[:-2], ENDINGS[end]
    irr = False
    boot = stem
    if base in STEM:
        boot = stem_change(stem, STEM[base]); irr = True
    is_uir = base.endswith("uir") and not base.endswith(("guir","quir"))
    forms = []
    for i in range(6):
        st = boot if i in BOOT else stem
        if base in ACCENT and i in BOOT:
            st = add_accent(st)
        if is_uir and i in {1,2,5}:      # add y in tú/él/ellos (yo handled below)
            st = st + "y"; irr = True
        forms.append(st + ends[i])
    # yo overrides / spelling rules
    if base in YO:
        forms[0] = YO[base]; irr = True
    elif is_uir:
        forms[0] = boot + "yo"; irr = True
    elif base.endswith("guir"):
        forms[0] = boot[:-1] + "o"; irr = True          # drop the 'u': sigo, distingo
    elif base.endswith(("ger","gir")):
        forms[0] = boot[:-1] + "jo"; irr = True          # coger->cojo, elegir->elijo
    elif base.endswith(("cer","cir")) and len(base) >= 4 and base[-4] in "aeiouáéíóú":
        forms[0] = stem[:-1] + "zco"; irr = True         # conocer->conozco, conducir->conduzco
    elif base.endswith(("cer","cir")):
        forms[0] = stem[:-1] + "zo"; irr = True          # vencer->venzo
    return forms, irr

def conjugate(inf):
    reflexive = inf.endswith("se") and len(inf) > 4 and inf[-4:-2] in ("ar","er","ir")
    base = inf[:-2] if reflexive else inf
    forms, irr = conjugate_base(base)
    if forms is None:
        return None, False
    if reflexive:
        pron = ["me","te","se","nos","os","se"]
        forms = [f"{pron[i]} {forms[i]}" for i in range(6)]
        irr = True
    return forms, irr

# ---- self-test ----
def selftest():
    exp = {
        "hablar": ["hablo","hablas","habla","hablamos","habláis","hablan"],
        "comer": ["como","comes","come","comemos","coméis","comen"],
        "vivir": ["vivo","vives","vive","vivimos","vivís","viven"],
        "tener": ["tengo","tienes","tiene","tenemos","tenéis","tienen"],
        "venir": ["vengo","vienes","viene","venimos","venís","vienen"],
        "decir": ["digo","dices","dice","decimos","decís","dicen"],
        "querer": ["quiero","quieres","quiere","queremos","queréis","quieren"],
        "poder": ["puedo","puedes","puede","podemos","podéis","pueden"],
        "pedir": ["pido","pides","pide","pedimos","pedís","piden"],
        "seguir": ["sigo","sigues","sigue","seguimos","seguís","siguen"],
        "jugar": ["juego","juegas","juega","jugamos","jugáis","juegan"],
        "conocer": ["conozco","conoces","conoce","conocemos","conocéis","conocen"],
        "hacer": ["hago","haces","hace","hacemos","hacéis","hacen"],
        "salir": ["salgo","sales","sale","salimos","salís","salen"],
        "coger": ["cojo","coges","coge","cogemos","cogéis","cogen"],
        "construir": ["construyo","construyes","construye","construimos","construís","construyen"],
        "ir": ["voy","vas","va","vamos","vais","van"],
        "ser": ["soy","eres","es","somos","sois","son"],
        "acostarse": ["me acuesto","te acuestas","se acuesta","nos acostamos","os acostáis","se acuestan"],
        "enviar": ["envío","envías","envía","enviamos","enviáis","envían"],
        "dormir": ["duermo","duermes","duerme","dormimos","dormís","duermen"],
    }
    bad = 0
    for v, e in exp.items():
        got, _ = conjugate(v)
        if got != e:
            bad += 1
            print(f"  FAIL {v}: {got} != {e}")
    print(f"self-test: {len(exp)-bad}/{len(exp)} passed")
    return bad == 0

def main():
    if not selftest():
        print("ABORT: self-test failed, not writing DB"); return
    con = sqlite3.connect(paths.require(paths.DB)); cur = con.cursor()
    cur.execute("DROP TABLE IF EXISTS conjugation")
    cur.execute("""CREATE TABLE conjugation(
        id TEXT PRIMARY KEY, lemma_id TEXT, form TEXT, tense TEXT, mood TEXT,
        person INTEGER, number TEXT, is_irregular INTEGER)""")
    cur.execute("CREATE INDEX idx_conj_lemma ON conjugation(lemma_id)")
    verbs = cur.execute("SELECT id, text FROM lemma WHERE part_of_speech LIKE '%verb%'").fetchall()
    persons = [(1,"sg"),(2,"sg"),(3,"sg"),(1,"pl"),(2,"pl"),(3,"pl")]
    n = 0; nirr = 0; nconj = 0
    for lid, text in verbs:
        forms, irr = conjugate(text)
        if not forms:
            continue
        nconj += 1
        if irr:
            nirr += 1
        for i,(p,num) in enumerate(persons):
            cur.execute("INSERT INTO conjugation VALUES (?,?,?,?,?,?,?,?)",
                (f"{lid}_c{i}", lid, forms[i], "presente", "indicative", p, num, 1 if irr else 0))
            n += 1
    # The promotion cascade sizes itself from these two numbers, and every UI
    # string that quotes "how many cards will this create" reads them from the
    # shipped bundle rather than from a plan document.
    for k, v in [("conjugations", str(n)), ("conjugated_verbs", str(nconj)),
                 ("verb_lemmas", str(len(verbs)))]:
        cur.execute("INSERT OR REPLACE INTO meta VALUES (?,?)", (k, v))
    con.commit()
    total_verbs = len(verbs)
    print(f"conjugated {nconj}/{total_verbs} verbs -> {n} forms ({nirr} irregular/stem-change, "
          f"{nconj-nirr} regular)")
    for v in ("ir","tener","acostarse","hablar","conocer"):
        row = cur.execute("""SELECT c.form FROM conjugation c JOIN lemma l ON c.lemma_id=l.id
                             WHERE l.text=? ORDER BY c.person, c.number DESC""", (v,)).fetchall()
        print(f"  {v:12s} {', '.join(r[0] for r in row)}")
    con.close()

if __name__ == "__main__":
    main()
