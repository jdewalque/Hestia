import sys
from openpyxl import Workbook
from openpyxl.styles import Font, PatternFill, Alignment, Border, Side
from openpyxl.utils import get_column_letter
from openpyxl.worksheet.datavalidation import DataValidation
from openpyxl.formatting.rule import ColorScaleRule, FormulaRule
from openpyxl.chart import BarChart, ScatterChart, Reference, Series

OUT = sys.argv[1]
FIRST, LAST = 5, 1004  # lignes de données dans Tests
REF = "'Référence'"

F = "Arial"
def font(**k):
    k.setdefault("name", F)
    return Font(**k)

TITLE = font(size=14, bold=True, color="1F3864")
SUB = font(size=10, italic=True, color="595959")
HDR = font(size=10, bold=True, color="FFFFFF")
BODY = font(size=10)
BOLD = font(size=10, bold=True)
HDR_FILL = PatternFill("solid", fgColor="1F3864")
IN_FILL = PatternFill("solid", fgColor="FFF2CC")   # à remplir
FX_FILL = PatternFill("solid", fgColor="EDEDED")   # formules
SEC_FILL = PatternFill("solid", fgColor="D9E1F2")
thin = Side(style="thin", color="BFBFBF")
BORDER = Border(left=thin, right=thin, top=thin, bottom=thin)
WRAP = Alignment(wrap_text=True, vertical="center", horizontal="center")

wb = Workbook()

# ------------------------------------------------------------------ Référence
ref = wb.active
ref.title = "Référence"

categories = [
    ("Rue", "Extérieur"), ("Parc / espace vert", "Extérieur"), ("Place / marché", "Extérieur"),
    ("Tram", "Transport"), ("Bus", "Transport"), ("Train", "Transport"), ("Voiture", "Transport"),
    ("Métro (rame)", "Souterrain"), ("Station de métro", "Souterrain"),
    ("Parking souterrain", "Souterrain"), ("Cave / sous-sol", "Souterrain"),
    ("Domicile – séjour", "Domicile"), ("Domicile – salle de bain", "Domicile"),
    ("Domicile – chambre", "Domicile"), ("Domicile – escalier / autre étage", "Domicile"),
    ("Commerce / supermarché", "Intérieur public"), ("Restaurant / café", "Intérieur public"),
    ("Gare / bâtiment public", "Intérieur public"), ("Cinéma / salle de spectacle", "Intérieur public"),
    ("Ascenseur", "Intérieur public"),
    ("Autre", "Autre"),
]
N_CAT_SLOTS = 30
familles = ["Extérieur", "Transport", "Souterrain", "Domicile", "Intérieur public", "Autre"]
N_FAM_SLOTS = 10
lists = {
    "Environnement": ["Plein air", "Intérieur bâtiment", "Intérieur véhicule", "Souterrain"],
    "Mouvement": ["Statique", "Marche", "Véhicule lent (< 30 km/h)", "Véhicule rapide (> 30 km/h)"],
    "Port du bijou": ["Au cou", "Au poignet", "Poche de pantalon", "Poche de veste", "Sac", "Posé (table, meuble)"],
    "Réseau": ["LTE-M", "NB-IoT", "Aucun"],
    "Position obtenue": ["Wi-Fi", "Antennes mobiles", "Dernière connue", "Aucune"],
    "Envoi réussi": ["Oui", "Non"],
    "Canal reçu": ["Notification appli", "SMS (Twilio)", "WhatsApp", "ntfy", "nRF Cloud seulement", "SMS direct", "Plusieurs", "Aucun"],
}
N_LIST_SLOTS = 10

ref["A1"] = "Listes de référence (menus déroulants de la feuille Tests)"
ref["A1"].font = TITLE
ref["A2"] = ("Ajouter une valeur dans une case jaune vide d'une liste : elle apparaît aussitôt dans le menu "
             "déroulant et dans les statistiques. Pour une nouvelle catégorie, indiquer aussi sa famille.")
ref["A2"].font = SUB

ref["A4"], ref["B4"] = "Catégorie de lieu", "Famille"
ref["D4"] = "Familles"
for c in ("A4", "B4", "D4"):
    ref[c].font, ref[c].fill, ref[c].alignment = HDR, HDR_FILL, WRAP
for i in range(N_CAT_SLOTS):
    r = 5 + i
    a, b = (categories[i] if i < len(categories) else (None, None))
    ref.cell(r, 1, a); ref.cell(r, 2, b)
    for col in (1, 2):
        c = ref.cell(r, col); c.font = BODY; c.fill = IN_FILL; c.border = BORDER
for i in range(N_FAM_SLOTS):
    c = ref.cell(5 + i, 4, familles[i] if i < len(familles) else None)
    c.font = BODY; c.fill = IN_FILL; c.border = BORDER

list_ranges = {}
col = 6
for name, vals in lists.items():
    h = ref.cell(4, col, name); h.font, h.fill, h.alignment = HDR, HDR_FILL, WRAP
    for i in range(N_LIST_SLOTS):
        c = ref.cell(5 + i, col, vals[i] if i < len(vals) else None)
        c.font = BODY; c.fill = IN_FILL; c.border = BORDER
    L = get_column_letter(col)
    list_ranges[name] = (f"{REF}!${L}$5:${L}${4 + N_LIST_SLOTS}", L, len(vals))
    ref.column_dimensions[L].width = 22
    col += 1
ref.column_dimensions["A"].width = 32
ref.column_dimensions["B"].width = 18
ref.column_dimensions["C"].width = 3
ref.column_dimensions["D"].width = 18
ref.column_dimensions["E"].width = 3

# Seuils qualité du signal
SR = 5 + N_CAT_SLOTS + 2  # ligne de départ du bloc seuils
ref.cell(SR, 1, "Seuils de qualité du signal (RSRP)").font = BOLD
ref.cell(SR + 1, 1, "Qualité").font = HDR; ref.cell(SR + 1, 1).fill = HDR_FILL
ref.cell(SR + 1, 2, "RSRP ≥ (dBm)").font = HDR; ref.cell(SR + 1, 2).fill = HDR_FILL
seuils = [("Excellent", -80), ("Bon", -90), ("Moyen", -100), ("Faible", -110), ("Très faible", -200)]
for i, (q, s) in enumerate(seuils):
    ref.cell(SR + 2 + i, 1, q).font = BODY
    c = ref.cell(SR + 2 + i, 2, s); c.font = font(size=10, color="0000FF"); c.fill = IN_FILL
    for cc in (1, 2):
        ref.cell(SR + 2 + i, cc).border = BORDER
ref.cell(SR + 8, 1, ("Convention indicative pour le LTE : au-dessus de -80 dBm excellent, -80 à -90 bon, -90 à -100 moyen, "
                     "-100 à -110 faible. En dessous de -110 dBm, le LTE-M/NB-IoT ne tient souvent que grâce aux "
                     "répétitions (niveaux CE 1 à 3), au prix de plus de latence et de consommation. Seuils modifiables.")).font = SUB
ref.merge_cells(start_row=SR + 8, start_column=1, end_row=SR + 8, end_column=6)
ref.cell(SR + 8, 1).alignment = Alignment(wrap_text=True, vertical="top")
ref.row_dimensions[SR + 8].height = 54
SEUIL = {q: f"{REF}!$B${SR + 2 + i}" for i, (q, _) in enumerate(seuils)}

# ------------------------------------------------------------------ Tests
ts = wb.create_sheet("Tests", 0)
cols = [
    # (clé, entête, largeur, type) type: in / list:<name> / fx / date / time / num
    ("id", "N°", 6, "fx"),
    ("date", "Date", 11, "date"),
    ("heure", "Heure", 8, "time"),
    ("lieu", "Lieu (description courte)", 30, "in"),
    ("ville", "Ville", 12, "in"),
    ("cat", "Catégorie de lieu", 24, "list:cat"),
    ("fam", "Famille", 15, "fx"),
    ("env", "Environnement", 17, "list:Environnement"),
    ("mvt", "Mouvement", 19, "list:Mouvement"),
    ("port", "Port du bijou", 17, "list:Port du bijou"),
    ("res", "Réseau", 9, "list:Réseau"),
    ("op", "Opérateur (PLMN)", 17, "in"),
    ("bande", "Bande", 7, "num"),
    ("cell", "Cell ID", 11, "in"),
    ("rsrp", "RSRP (dBm)", 9, "num"),
    ("rsrq", "RSRQ (dB)", 9, "num"),
    ("snr", "SNR (dB)", 8, "num"),
    ("ce", "Niveau CE (0-3)", 9, "num"),
    ("qual", "Qualité signal", 12, "fx"),
    ("acc", "Accroche réseau (s)", 10, "num"),
    ("pos", "Position obtenue", 15, "list:Position obtenue"),
    ("ok", "Envoi réussi", 9, "list:Envoi réussi"),
    ("canal", "Canal reçu", 16, "list:Canal reçu"),
    ("cloudlat", "Appui → nRF Cloud (s)", 11, "num"),
    ("lat", "Latence appui → réception (s)", 12, "num"),
    ("tent", "Tentatives", 9, "num"),
    ("batt", "Batterie (%)", 9, "num"),
    ("fw", "Firmware / SIM", 16, "in"),
    ("notes", "Notes", 40, "in"),
    ("rang", "aide: rang lieu", 6, "helper"),
]
C = {k: get_column_letter(i + 1) for i, (k, *_r) in enumerate(cols)}
def rng(k):
    return f"Tests!${C[k]}${FIRST}:${C[k]}${LAST}"

ts["A1"] = "Hestia – Tests d'envoi du signal en situation réelle"
ts["A1"].font = TITLE
ts["A2"] = ("Une ligne par test. Cases jaunes : à remplir (menus déroulants quand il y en a). Cases grises : calculées. "
            "Un test compte dans les statistiques dès que « Envoi réussi » est rempli. Voir la feuille « Mode d'emploi ».")
ts["A2"].font = SUB
HR = FIRST - 1
for i, (k, h, w, t) in enumerate(cols):
    c = ts.cell(HR, i + 1, h)
    c.font, c.fill, c.alignment, c.border = HDR, HDR_FILL, WRAP, BORDER
    ts.column_dimensions[get_column_letter(i + 1)].width = w
ts.row_dimensions[HR].height = 42

qual_f = lambda r: (f'=IF({C["rsrp"]}{r}="","",IF({C["rsrp"]}{r}>={SEUIL["Excellent"]},"Excellent",'
                    f'IF({C["rsrp"]}{r}>={SEUIL["Bon"]},"Bon",IF({C["rsrp"]}{r}>={SEUIL["Moyen"]},"Moyen",'
                    f'IF({C["rsrp"]}{r}>={SEUIL["Faible"]},"Faible","Très faible")))))')
for r in range(FIRST, LAST + 1):
    for i, (k, h, w, t) in enumerate(cols):
        c = ts.cell(r, i + 1)
        c.font = BODY
        c.border = BORDER
        if t == "fx":
            c.fill = FX_FILL
        elif t != "helper":
            c.fill = IN_FILL
        if t == "date":
            c.number_format = "dd/mm/yyyy"
        elif t == "time":
            c.number_format = "hh:mm"
        elif k in ("rsrq", "snr", "lat", "acc", "cloudlat"):
            c.number_format = "0.0"
        if k in ("notes", "lieu"):
            c.alignment = Alignment(wrap_text=True, vertical="center")
        else:
            c.alignment = Alignment(horizontal="center", vertical="center")
    ts[f"{C['id']}{r}"] = f'=IF(AND({C["date"]}{r}="",{C["lieu"]}{r}=""),"",ROW()-{HR})'
    ts[f"{C['fam']}{r}"] = (f'=IF({C["cat"]}{r}="","",IFERROR(INDEX({REF}!$B$5:$B${4 + N_CAT_SLOTS},'
                            f'MATCH({C["cat"]}{r},{REF}!$A$5:$A${4 + N_CAT_SLOTS},0)),"?"))')
    ts[f"{C['qual']}{r}"] = qual_f(r)
    L, R = C["lieu"], C["rang"]
    ts[f"{R}{r}"] = f'=IF({L}{r}="","",IF(COUNTIF(${L}${FIRST}:{L}{r},{L}{r})=1,MAX(${R}${HR}:{R}{r - 1})+1,""))'
    ts[f"{R}{r}"].font = font(size=8, color="A6A6A6")

# validations
def add_dv(formula, colkey):
    dv = DataValidation(type="list", formula1=formula, allow_blank=True, showErrorMessage=True,
                        errorTitle="Valeur hors liste",
                        error="Choisir une valeur de la liste (ou l'ajouter dans la feuille Référence).")
    ts.add_data_validation(dv)
    dv.add(f"{C[colkey]}{FIRST}:{C[colkey]}{LAST}")
add_dv(f"{REF}!$A$5:$A${4 + N_CAT_SLOTS}", "cat")
for k, h, w, t in cols:
    if t.startswith("list:") and t != "list:cat":
        add_dv(list_ranges[t[5:]][0], k)
dvn = DataValidation(type="decimal", operator="between", formula1="-160", formula2="-30", allow_blank=True,
                     showErrorMessage=True, error="RSRP attendu entre -160 et -30 dBm.")
ts.add_data_validation(dvn); dvn.add(f"{C['rsrp']}{FIRST}:{C['rsrp']}{LAST}")

# mise en forme conditionnelle
qr = f"{C['qual']}{FIRST}:{C['qual']}{LAST}"
for txt, color in [("Excellent", "63BE7B"), ("Bon", "B5D99C"), ("Moyen", "FFEB84"), ("Faible", "F8B26A"), ("Très faible", "F8696B")]:
    ts.conditional_formatting.add(qr, FormulaRule(formula=[f'${C["qual"]}{FIRST}="{txt}"'], fill=PatternFill("solid", fgColor=color)))
okr = f"{C['ok']}{FIRST}:{C['ok']}{LAST}"
ts.conditional_formatting.add(okr, FormulaRule(formula=[f'${C["ok"]}{FIRST}="Oui"'], fill=PatternFill("solid", fgColor="C6EFCE"), font=Font(color="006100")))
ts.conditional_formatting.add(okr, FormulaRule(formula=[f'${C["ok"]}{FIRST}="Non"'], fill=PatternFill("solid", fgColor="FFC7CE"), font=Font(color="9C0006")))

ts.freeze_panes = f"{C['cat']}{FIRST}"
ts.auto_filter.ref = f"A{HR}:{C['notes']}{LAST}"
ts.column_dimensions[C["rang"]].hidden = True

# ------------------------------------------------------------------ Statistiques
st = wb.create_sheet("Statistiques", 1)
metrics = [
    ("Nb tests", 8, "0"), ("Réussis", 8, "0"), ("Taux de succès", 9, "0%"),
    ("Latence moy. (s)", 9, "0.0"), ("Latence max (s)", 9, "0.0"), ("Appui → nRF Cloud moy. (s)", 10, "0.0"),
    ("Accroche moy. (s)", 9, "0.0"),
    ("RSRP moy. (dBm)", 9, "0.0"), ("RSRP min", 8, "0"), ("RSRP max", 8, "0"),
    ("RSRQ moy. (dB)", 9, "0.0"), ("RSRQ min", 8, "0.0"), ("RSRQ max", 8, "0.0"),
    ("SNR moy. (dB)", 9, "0.0"), ("SNR min", 8, "0.0"), ("SNR max", 8, "0.0"),
    ("Part LTE-M", 8, "0%"), ("Tentatives moy.", 9, "0.0"),
]
st.column_dimensions["A"].width = 32
for i, (h, w, f) in enumerate(metrics):
    st.column_dimensions[get_column_letter(i + 2)].width = w
st.column_dimensions[get_column_letter(len(metrics) + 2)].width = 22

OK = rng("ok")
def stat_row(r, crit_range, crit_val, guard=True):
    """crit_range/crit_val: critère de regroupement. guard: vide si étiquette vide."""
    base = f'{crit_range},{crit_val},{OK},"<>"'
    succ = f'{crit_range},{crit_val},{OK},"Oui"'
    def g(expr):
        return f'=IF($A{r}="","",{expr})' if guard else f"={expr}"
    def avg(k, cond=base):
        return g(f'IFERROR(AVERAGEIFS({rng(k)},{cond}),"")')
    def mn(k, fn, cond=base):
        return g(f'IF(COUNTIFS({cond},{rng(k)},"<>")=0,"",_xlfn.{fn}({rng(k)},{cond}))')
    out = [
        g(f"COUNTIFS({base})"),
        g(f"COUNTIFS({succ})"),
        g(f'IF($B{r}=0,"",$C{r}/$B{r})'),
        avg("lat", succ), mn("lat", "MAXIFS", succ), avg("cloudlat", succ), avg("acc"),
        avg("rsrp"), mn("rsrp", "MINIFS"), mn("rsrp", "MAXIFS"),
        avg("rsrq"), mn("rsrq", "MINIFS"), mn("rsrq", "MAXIFS"),
        avg("snr"), mn("snr", "MINIFS"), mn("snr", "MAXIFS"),
        g(f'IF($B{r}=0,"",COUNTIFS({base},{rng("res")},"LTE-M")/$B{r})'),
        avg("tent"),
    ]
    for i, f in enumerate(out):
        c = st.cell(r, i + 2, f)
        c.font = BODY; c.number_format = metrics[i][2]; c.border = BORDER
        c.alignment = Alignment(horizontal="center")
    st.cell(r, 1).font = BODY
    st.cell(r, 1).border = BORDER

def header(r, label, extra=None):
    st.cell(r, 1, label)
    hs = [m[0] for m in metrics] + ([extra] if extra else [])
    for i, h in enumerate([label] + hs):
        c = st.cell(r, i + 1, h)
        c.font, c.fill, c.alignment, c.border = HDR, HDR_FILL, WRAP, BORDER
    st.row_dimensions[r].height = 30

def section(r, title, note=None):
    c = st.cell(r, 1, title); c.font = font(size=12, bold=True, color="1F3864")
    for i in range(1, len(metrics) + 3):
        st.cell(r, i).fill = SEC_FILL
    if note:
        st.cell(r, 4, note).font = SUB
    return r + 1

st["A1"] = "Hestia – Statistiques des tests de signal"
st["A1"].font = TITLE
st["A2"] = ("Tout est calculé par formules à partir de la feuille Tests : rien à saisir ici. Latences calculées sur les "
            "envois réussis ; signal (RSRP, RSRQ, SNR) sur tous les tests. Une case vide = pas encore de donnée.")
st["A2"].font = SUB

blocks = {}
r = 4
r = section(r, "Vue d'ensemble")
header(r, "Périmètre"); r += 1
st.cell(r, 1, "Tous les tests")
stat_row(r, OK, '"<>"', guard=False)
st.cell(r, 1).font = BOLD
blocks["global"] = (r, r)
r += 2

def list_block(r, title, key, src_col, n_slots, count_used, note=None):
    r = section(r, title, note)
    header(r, title.replace("Par ", "").capitalize()); r += 1
    start = r
    for i in range(n_slots):
        st.cell(r, 1, f'=IF({REF}!{src_col}{5 + i}="","",{REF}!{src_col}{5 + i})')
        stat_row(r, rng(key), f"$A{r}")
        r += 1
    return r + 1, (start, start + count_used - 1)

r, blocks["fam"] = list_block(r, "Par famille de lieu", "fam", "$D$", N_FAM_SLOTS, len(familles))
r, blocks["cat"] = list_block(r, "Par catégorie de lieu", "cat", "$A$", N_CAT_SLOTS, len(categories))
for name, key in [("Environnement", "env"), ("Mouvement", "mvt"), ("Port du bijou", "port"), ("Réseau", "res")]:
    rngref, L, n = list_ranges[name]
    r, blocks[key] = list_block(r, f"Par {name.lower()}", key, f"${L}$", N_LIST_SLOTS, n)

# Par lieu : liste dynamique des lieux distincts
N_LIEUX = 60
r = section(r, "Par lieu précis", "(les lieux apparaissent automatiquement, dans l'ordre du premier test)")
header(r, "Lieu", extra="Catégorie (1er test)"); r += 1
blocks["lieu"] = (r, r + N_LIEUX - 1)
for i in range(N_LIEUX):
    st.cell(r, 1, f'=IFERROR(INDEX({rng("lieu")},MATCH({i + 1},{rng("rang")},0)),"")')
    stat_row(r, rng("lieu"), f"$A{r}")
    c = st.cell(r, len(metrics) + 2,
                f'=IF($A{r}="","",IFERROR(INDEX({rng("cat")},MATCH({i + 1},{rng("rang")},0)),""))')
    c.font = BODY; c.border = BORDER
    r += 1

# échelle de couleur sur les taux de succès
for k, (a, b) in blocks.items():
    st.conditional_formatting.add(f"D{a}:D{b}", ColorScaleRule(start_type="num", start_value=0, start_color="F8696B",
                                                               mid_type="num", mid_value=0.5, mid_color="FFEB84",
                                                               end_type="num", end_value=1, end_color="63BE7B"))
    st.conditional_formatting.add(f"I{a}:I{b}", ColorScaleRule(start_type="num", start_value=-120, start_color="F8696B",
                                                               mid_type="num", mid_value=-95, mid_color="FFEB84",
                                                               end_type="num", end_value=-70, end_color="63BE7B"))
st.freeze_panes = "B4"

# ------------------------------------------------------------------ Graphiques
gr = wb.create_sheet("Graphiques", 2)
gr["A1"] = "Hestia – Graphiques des tests de signal"
gr["A1"].font = TITLE
gr["A2"] = "Les graphiques suivent automatiquement la feuille Statistiques."
gr["A2"].font = SUB

def bar(title, ytitle, block, col, fmt=None, ymin=None, ymax=None, horizontal=True, color="1F3864"):
    a, b = blocks[block]
    ch = BarChart()
    ch.type = "bar" if horizontal else "col"
    ch.title = title
    ch.style = 10
    data = Reference(st, min_col=col, min_row=a, max_row=b)
    cats = Reference(st, min_col=1, min_row=a, max_row=b)
    ch.add_data(data, titles_from_data=False)
    ch.set_categories(cats)
    ch.legend = None
    ch.y_axis.title = ytitle
    ch.y_axis.majorGridlines = None
    if fmt:
        ch.y_axis.numFmt = fmt
        ch.y_axis.number_format = fmt
    if ymin is not None:
        ch.y_axis.scaling.min = ymin
    if ymax is not None:
        ch.y_axis.scaling.max = ymax
    if horizontal:
        ch.x_axis.scaling.orientation = "maxMin"
    s = ch.series[0]
    s.graphicalProperties.solidFill = color
    s.graphicalProperties.line.solidFill = color
    ch.roundedCorners = False
    ch.x_axis.delete = False
    ch.y_axis.delete = False
    ch.title.overlay = False
    ch.y_axis.title.overlay = False
    ch.x_axis.tickLblSkip = 1
    ch.x_axis.crosses = "min"
    ch.height, ch.width = (14 if (b - a) > 8 else 9), 16
    return ch

gr.add_chart(bar("Taux de succès par catégorie de lieu", "Taux de succès", "cat", 4, "0%", 0, 1), "A4")
gr.add_chart(bar("Latence moyenne par catégorie (envois réussis)", "Secondes", "cat", 5, "0", 0, color="2E75B6"), "K4")
gr.add_chart(bar("RSRP moyen par catégorie", "dBm (plus à droite = meilleur)", "cat", 9, "0", -130, -60, color="548235"), "A33")
gr.add_chart(bar("SNR moyen par catégorie", "dB (plus à droite = meilleur)", "cat", 15, "0", color="548235"), "K33")
gr.add_chart(bar("Taux de succès par famille de lieu", "Taux de succès", "fam", 4, "0%", 0, 1), "A62")
gr.add_chart(bar("RSRP moyen par famille de lieu", "dBm", "fam", 9, "0", -130, -60, color="548235"), "K62")
gr.add_chart(bar("Taux de succès selon le port du bijou", "Taux de succès", "port", 4, "0%", 0, 1, color="7030A0"), "A82")
gr.add_chart(bar("RSRP moyen selon le port du bijou", "dBm", "port", 9, "0", -130, -60, color="548235"), "K82")

sc = ScatterChart()
sc.title = "Latence selon le RSRP (chaque point = un test)"
sc.style = 13
xs = Reference(ts, min_col=ts[f"{C['rsrp']}1"].column, min_row=FIRST, max_row=LAST)
ys = Reference(ts, min_col=ts[f"{C['lat']}1"].column, min_row=FIRST, max_row=LAST)
se = Series(ys, xs, title="Tests")
se.marker.symbol = "circle"; se.marker.size = 7
se.marker.graphicalProperties.solidFill = "2E75B6"
se.marker.graphicalProperties.line.solidFill = "1F3864"
se.graphicalProperties.line.noFill = True
sc.series.append(se)
sc.x_axis.title = "RSRP (dBm)"; sc.y_axis.title = "Latence (s)"
sc.x_axis.scaling.min = -130; sc.x_axis.scaling.max = -60
sc.legend = None
sc.y_axis.crosses = "min"
sc.x_axis.crosses = "min"
sc.roundedCorners = False
sc.x_axis.delete = False; sc.y_axis.delete = False
sc.title.overlay = False; sc.x_axis.title.overlay = False; sc.y_axis.title.overlay = False
sc.height, sc.width = 9, 16
gr.add_chart(sc, "A102")

# ------------------------------------------------------------------ Mode d'emploi
md = wb.create_sheet("Mode d'emploi", 0)
md.column_dimensions["A"].width = 30
md.column_dimensions["B"].width = 95
md["A1"] = "Hestia – Tests d'envoi du signal : mode d'emploi"
md["A1"].font = TITLE
rows = [
    ("But", "Mesurer, dans des situations de la vie de tous les jours, si une alerte du bijou part et arrive, en combien de temps, et avec quel signal."),
    ("Feuilles", "Tests : une ligne par test. Statistiques : regroupements par famille, catégorie, lieu, environnement, mouvement, port du bijou et réseau. Graphiques : vues visuelles. Référence : listes des menus déroulants et seuils."),
    ("Légende des couleurs", "Jaune = à remplir. Gris = calculé par formule (ne pas modifier). En-têtes bleu foncé."),
    ("Quand un test compte", "Dès que la colonne « Envoi réussi » est remplie (Oui ou Non). Les autres colonnes peuvent rester vides si la mesure n'est pas disponible."),
    ("Lieu vs catégorie", "« Lieu » est libre et précis (ex. « Tram 14, via Torino »). « Catégorie » vient de la liste (ex. Tram) et donne la « Famille » (ex. Transport). Utiliser exactement le même texte de lieu pour regrouper plusieurs tests au même endroit."),
    ("Mesures radio", "RSRP en dBm (ex. -95), RSRQ en dB (ex. -11), SNR en dB (ex. 8), niveau CE 0 à 3 si connu. Valeurs déjà converties en dB/dBm, pas les indices bruts des commandes AT (Claude fait la conversion si on lui envoie la réponse brute)."),
    ("Accroche réseau (s)", "Temps entre le réveil / l'appui et l'enregistrement au réseau, si mesuré (le firmware attend 2 min au plus)."),
    ("Latence (s)", "Temps entre l'appui sur le bouton et la réception de l'alerte sur le téléphone du proche (ou côté serveur, préciser dans Notes)."),
    ("Appui → nRF Cloud (s)", "Délai entre le début de l'alerte et l'accusé de réception de nRF Cloud, donné par le rapport HESTIA_RADIO du firmware (champ cloud.at_ms)."),
    ("Rapports HESTIA_RADIO", "Avec le firmware « mesures radio », chaque alerte envoie aussi à nRF Cloud un rapport (signal, réseau, durées). Copier ces lignes de l'historique nRF Cloud dans le fil : Claude remplit les colonnes correspondantes."),
    ("Exemple de ligne", "04/12/2026 · 14:30 · Tram 14, via Torino · Milan · Tram · (Transport) · Intérieur véhicule · Véhicule lent · Poche de veste · LTE-M · Vodafone IT (22210) · 20 · 0A1B2C3 · -97 · -12 · 6 · 0 · (Moyen) · 35 · Wi-Fi · Oui · SMS (Twilio) · 48 · 1 · Hestia main / 1NCE · tram bondé"),
    ("Envoi via le fil Claude", "Envoyer chaque test dans le fil « Suivre les tests de signal du bijou ». Format libre accepté ; le modèle ci-dessous évite les oublis."),
    ("Modèle de message", "Test : 04/12 14h30\nLieu : Tram 14, via Torino (Milan) – catégorie Tram\nSituation : en mouvement, bijou dans la poche de veste\nRéseau : LTE-M, Vodafone IT, bande 20\nSignal : RSRP -97 / RSRQ -12 / SNR 6 (ou coller la réponse AT brute)\nRésultat : OK, SMS reçu en 48 s, 1 tentative, position Wi-Fi\nNotes : ..."),
]
for i, (a, b) in enumerate(rows):
    r = 3 + i
    md.cell(r, 1, a).font = BOLD
    c = md.cell(r, 2, b); c.font = BODY
    c.alignment = Alignment(wrap_text=True, vertical="top")
    md.cell(r, 1).alignment = Alignment(vertical="top")
    md.row_dimensions[r].height = 15 * max(1, b.count("\n") + 1 + len(b) // 95)
md.row_dimensions[3 + len(rows) - 1].height = 110
md.cell(3 + 2, 2).fill = IN_FILL

wb.active = 1
wb.save(OUT)
print("ok", OUT)
