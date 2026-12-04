"""Trois bijoux a imprimer en 3D pour la carte S3 (nRF9151 + nRF7000 + puce
Bluetooth Nordic, sans module ESP32) : pendentif galet, bracelet, broche papillon.

Ce sont des maquettes pour juger la taille et la forme en main. Les cartes S3
n'existent pas encore : leurs dimensions sont les estimations du dossier
(carte ovale 26,5 x 34 mm, carte rectangulaire 25 x 30 mm) et la position du
bouton, de la LED, du micro et des contacts de charge est supposee.

Produit dans ce dossier :
  pendentif/  bracelet/  papillon/   coque arriere + face avant de chaque bijou
  communs/                           bague du bouton, gabarits carte et batterie
  apercus/                           une planche PNG par bijou

Dependances : pip install manifold3d trimesh numpy matplotlib
Lancement   : python bijoux_s3.py

Repere : x = largeur, y = hauteur (+y = haut de la carte, depart d'antenne
LTE), z = epaisseur (z = 0 : dos du bijou, z = T : face avant). Cotes en mm.

Reprend les principes du galet (../boitier_3d/galet.py) : coque arriere en
cuvette + face avant emboitee au niveau du dessus de la carte, aretes
chanfreinees puis arrondies pour imprimer sans support, ruban d'antenne LTE
colle dans un logement de la paroi interieure, aucune piece metallique pres
de l'antenne.
"""
import math
import os

import numpy as np
import manifold3d as m3
import trimesh

HERE = os.path.dirname(os.path.abspath(__file__))
ROUND = m3.JoinType.Round

# ------------------------------------------------------------------ empilement S3
# Du dos vers la face avant. Le module ESP32 (2,7 mm) disparait : la face A ne
# porte plus que des puces de moins d'1 mm.
FACE = 1.0                  # dos et face avant
BAT = (20.0, 25.0, 5.0)     # batterie LP502025
BAT_Z0 = FACE + 0.2         # isolant sous la batterie
B_SIDE = 1.3                # composants de la face B (nRF9151 ~1,1 mm)
PCB_T = 0.8
A_SIDE = 1.2                # composants de la face A (puces radio, LED)
PCB_Z = BAT_Z0 + BAT[2] + B_SIDE        # dessous de la carte = 7,5
SPLIT_Z = PCB_Z + PCB_T                 # plan de joint = dessus de la carte = 8,3
T = SPLIT_Z + A_SIDE + FACE             # epaisseur totale = 10,5

GAP = 1.5                   # jeu carte - paroi (passage du ruban d'antenne)
WALL = 2.0
LAP_H, LAP_T, FIT = 0.9, 0.9, 0.15      # emboitement face avant / coque
# Arrondi exterieur plus petit que sur le galet (3,0 / 0,9) : a 10,5 mm
# d'epaisseur, l'ancien arrondi mangeait la levre de l'emboitement (0,2 mm).
ARC_R, CHAMFER = 2.0, 0.6
CAV_R = 1.2                             # arrondi interieur

# Bouton C&K KSC6 : corps 6,2 x 6,2 x 2,5 mm, poussoir a 3,4 mm de la carte.
# Sans le module, le corps depasse de 0,3 mm la face avant : il traverse un
# trou de 9,4 mm entoure d'une bague collee (piece separee, imprimee a part).
BTN_BODY, BTN_BODY_H, BTN_H = 6.2, 2.5, 3.4
BTN_HOLE = 9.4
RING_OD = 13.0
RING_H = round(SPLIT_Z + BTN_H + 0.3 - T, 2)   # poussoir 0,3 mm sous le haut de la bague

# Antenne LTE : ruban de cuivre (ou circuit souple) de 3 a 4 mm de haut, colle
# dans un logement de 0,4 mm creuse dans la paroi interieure. Depart en haut a
# droite, relie a la pastille ANT_FEED de la carte par un contact ressort ;
# le ruban tourne dans le sens horaire. Longueur de depart 80 mm (quart d'onde
# a 826 MHz raccourci par le plastique), a ajuster a l'analyseur de reseau.
RIBBON_L = 80.0
GROOVE_D = 0.4
FEED_TAB = 3.0              # sur 3 mm au depart, le logement monte jusqu'a la carte

N_ELL = 160                 # segments par ellipse


# ------------------------------------------------------------------ contours 2D
def ellipse_pts(a, b, n=N_ELL):
    t = np.linspace(0, 2 * math.pi, n, endpoint=False)
    return np.stack([a * np.cos(t), b * np.sin(t)], 1)


def rrect_pts(hw, hh, r, na=16, nx=24, ny=28):
    """Rectangle a coins arrondis, sens trigonometrique, nombre de points fixe
    (necessaire pour empiler des contours de tailles differentes)."""
    r = max(r, 0.05)
    cx, cy = hw - r, hh - r
    pts = []

    def arc(ox, oy, a0):
        for k in range(na):
            a = math.radians(a0 + 90.0 * k / na)
            pts.append((ox + r * math.cos(a), oy + r * math.sin(a)))

    def line(p, q, n):
        for k in range(n):
            pts.append((p[0] + (q[0] - p[0]) * k / n, p[1] + (q[1] - p[1]) * k / n))

    line((hw, 0), (hw, cy), ny // 2)
    arc(cx, cy, 0)
    line((cx, hh), (-cx, hh), nx)
    arc(-cx, cy, 90)
    line((-hw, cy), (-hw, -cy), ny)
    arc(-cx, -cy, 180)
    line((-cx, -hh), (cx, -hh), nx)
    arc(cx, -cy, 270)
    line((hw, -cy), (hw, 0), ny // 2)
    return np.array(pts)


class Shape:
    """Contour de la carte, de la cavite (carte + jeu) et de l'exterieur."""

    def __init__(self, kind, hw, hh, r=0.0):
        self.kind, self.hw, self.hh, self.r = kind, hw, hh, r

    def pts(self, grow=0.0):
        if self.kind == "ellipse":
            return ellipse_pts(self.hw + grow, self.hh + grow)
        return rrect_pts(self.hw + grow, self.hh + grow, self.r + grow)

    def inside(self, x, y, margin=0.0):
        """Le point est-il dans le contour, a au moins margin du bord ?"""
        if self.kind == "ellipse":
            a, b = self.hw - margin, self.hh - margin
            return (x / a) ** 2 + (y / b) ** 2 <= 1
        hw, hh, r = self.hw - margin, self.hh - margin, max(self.r - margin, 0)
        dx, dy = max(abs(x) - (hw - r), 0), max(abs(y) - (hh - r), 0)
        return abs(x) <= hw and abs(y) <= hh and math.hypot(dx, dy) <= r


def cs(pts):
    p = np.asarray(pts, float)
    area = 0.5 * np.sum(p[:, 0] * np.roll(p[:, 1], -1) - np.roll(p[:, 0], -1) * p[:, 1])
    if area < 0:
        p = p[::-1]
    return m3.CrossSection([p])


# ------------------------------------------------------------------ solides
def loft(levels):
    """Solide par empilement de contours de meme nombre de points (sens trigo)."""
    verts, tris = [], []
    n = len(levels[0][1])
    for z, p in levels:
        verts += [(x, y, z) for x, y in p]
    L = len(levels)
    for k in range(L - 1):
        for i in range(n):
            j = (i + 1) % n
            a, b, c, d = k * n + i, k * n + j, (k + 1) * n + i, (k + 1) * n + j
            tris += [(a, b, d), (a, d, c)]
    c0, c1 = len(verts), len(verts) + 1
    m0, m1 = np.mean(levels[0][1], 0), np.mean(levels[-1][1], 0)
    verts += [(m0[0], m0[1], levels[0][0]), (m1[0], m1[1], levels[-1][0])]
    for i in range(n):
        j = (i + 1) % n
        tris += [(c0, j, i), (c1, (L - 1) * n + i, (L - 1) * n + j)]
    mesh = m3.Mesh(vert_properties=np.array(verts, np.float32), tri_verts=np.array(tris, np.uint32))
    return m3.Manifold(mesh)


def zs(z0, z1, step=0.15):
    k = max(2, int(round((z1 - z0) / step)) + 1)
    return list(np.linspace(z0, z1, k))


def edge_inset(d):
    """Retrait du contour exterieur a la distance d du dos ou de la face avant :
    chanfrein a 45 degres puis arc (imprimable a plat sans support)."""
    arc_h = ARC_R * math.sin(math.pi / 4)
    arc_in = ARC_R * (1 - math.cos(math.pi / 4))
    if d >= CHAMFER + arc_h:
        return 0.0
    if d >= CHAMFER:
        h = CHAMFER + arc_h - d
        return ARC_R - math.sqrt(ARC_R ** 2 - h ** 2)
    return arc_in + (CHAMFER - d)


def cav_inset(d):
    return 0.0 if d >= CAV_R else CAV_R - math.sqrt(CAV_R ** 2 - (CAV_R - d) ** 2)


def prism(pts, z0, z1):
    return loft([(z0, pts), (z1, pts)])


def box(cx, cy, sx, sy, z0, z1):
    return m3.Manifold.cube([sx, sy, z1 - z0]).translate([cx - sx / 2, cy - sy / 2, z0])


def cyl(cx, cy, d, z0, z1, seg=48):
    return m3.Manifold.cylinder(z1 - z0, d / 2, d / 2, seg).translate([cx, cy, z0])


def union(parts):
    return m3.Manifold.batch_boolean(parts, m3.OpType.Add)


def bevel_extrude(sec, h, bev=0.8, steps=5):
    """Extrusion de hauteur h dont l'arete du haut est chanfreinee a 45 degres."""
    parts = [sec.extrude(h - bev)]
    dz = bev / steps
    for k in range(1, steps + 1):
        # chaque marche chevauche la precedente de 0,02 mm (pas de faces jointives)
        parts.append(sec.offset(-k * dz, ROUND).extrude(dz + 0.02).translate([0, 0, h - bev + (k - 1) * dz - 0.02]))
    return union(parts)


def stroke(points, width):
    """Trait 2D d'epaisseur width le long d'une polyligne (bouts arrondis)."""
    r = width / 2
    segs = []
    for p, q in zip(points[:-1], points[1:]):
        segs.append(m3.CrossSection.batch_hull([m3.CrossSection.circle(r, 20).translate(p),
                                                m3.CrossSection.circle(r, 20).translate(q)]))
    out = segs[0]
    for s in segs[1:]:
        out = out + s
    return out


def catmull(ctrl, per=24):
    """Courbe fermee lisse passant par les points de controle."""
    P = np.asarray(ctrl, float)
    n, out = len(P), []
    for i in range(n):
        p0, p1, p2, p3 = P[i - 1], P[i], P[(i + 1) % n], P[(i + 2) % n]
        for t in np.linspace(0, 1, per, endpoint=False):
            t2, t3 = t * t, t * t * t
            out.append(0.5 * (2 * p1 + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
                              + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    return np.array(out)


# ------------------------------------------------------------------ boitier generique
class Case:
    def __init__(self, name, board, groove_z, feed_x, front_holes, back_holes, supports, holds,
                 btn, extras_back=None, cuts_back=None):
        self.name, self.board = name, board
        self.cav = Shape(board.kind, board.hw + GAP, board.hh + GAP, board.r + GAP)
        self.out = Shape(board.kind, self.cav.hw + WALL, self.cav.hh + WALL, self.cav.r + WALL)
        self.groove_z = groove_z
        self.feed_x = feed_x
        self.front_holes, self.back_holes = front_holes, back_holes
        self.supports, self.holds, self.btn = supports, holds, btn
        self.extras_back = extras_back or (lambda c: [])
        self.cuts_back = cuts_back or (lambda c: [])

    # -- volumes de base
    def outer(self, z0=0.0, z1=T):
        return loft([(z, self.out.pts(-edge_inset(min(z, T - z)))) for z in zs(z0, z1)])

    def cavity(self, z0=FACE, z1=T - FACE):
        return loft([(z, self.cav.pts(-cav_inset(min(z - FACE, T - FACE - z)))) for z in zs(z0, z1)])

    def lap(self, extra):
        return prism(self.cav.pts(LAP_T + extra), SPLIT_Z, T + 1)

    # -- ruban d'antenne LTE
    def ribbon_path(self):
        """Points du contour de la cavite occupes par le ruban, du depart (haut a
        droite) dans le sens horaire, sur RIBBON_L ; et longueur du contour."""
        p = self.cav.pts() if self.cav.kind == "ellipse" else self.cav.pts()
        p = np.asarray(p)
        # densifie le contour
        dense = []
        for i in range(len(p)):
            a, b = p[i], p[(i + 1) % len(p)]
            for t in np.linspace(0, 1, 8, endpoint=False):
                dense.append(a + (b - a) * t)
        p = np.array(dense)
        seg = np.linalg.norm(np.roll(p, -1, 0) - p, axis=1)
        perim = seg.sum()
        top = np.where(p[:, 1] > 0)[0]
        i0 = top[np.argmin(np.abs(p[top, 0] - self.feed_x))]
        path, s, i = [p[i0]], 0.0, i0
        while s < RIBBON_L:
            j = (i - 1) % len(p)                  # sens horaire
            s += np.linalg.norm(p[j] - p[i])
            path.append(p[j])
            i = j
        return np.array(path), perim

    def groove(self):
        path, _ = self.ribbon_path()
        # normales sortantes
        d = np.gradient(path, axis=0)
        nrm = np.stack([-d[:, 1], d[:, 0]], 1)          # parcours horaire -> normale exterieure
        nrm /= np.linalg.norm(nrm, axis=1, keepdims=True)
        # extremites decalees d'un tiers de segment : elles ne doivent pas passer
        # par un sommet de la paroi (sinon arete degeneree dans le maillage)
        path = path.copy()
        path[0] += (path[1] - path[0]) * 0.37
        path[-1] += (path[-2] - path[-1]) * 0.37
        outer = path + nrm * GROOVE_D
        inner = path - nrm * 0.3
        strip = cs(np.vstack([outer, inner[::-1]]))
        z0, z1 = self.groove_z
        g = strip.extrude(z1 - z0).translate([0, 0, z0])
        # au depart, le logement monte jusqu'a la carte pour le contact ressort
        k = max(2, int(FEED_TAB / (RIBBON_L / len(path))))
        tp = path[:k].copy()
        tp[0] += (tp[1] - tp[0]) * 0.5          # commence apres le debut du logement
        tp[-1] += (tp[-2] - tp[-1]) * 0.37
        # un peu plus etroit que le logement : pas de face commune avec lui
        tab = cs(np.vstack([tp + nrm[:k] * (GROOVE_D - 0.05), (tp - nrm[:k] * 0.25)[::-1]]))
        g += tab.extrude(PCB_Z - 0.1 - (z0 + 0.5)).translate([0, 0, z0 + 0.5])
        return g

    # -- pieces
    def back_shell(self):
        cav = self.cavity()
        s = self.outer(0, SPLIT_Z + LAP_H)
        extra = self.extras_back(self)
        if extra:
            s = union([s] + extra)
        s = s - cav - self.lap(FIT)
        for x, y in self.supports:
            s += cyl(x, y, 2.0, FACE - 0.2, PCB_Z)
        s -= self.groove()
        for x, y in self.back_holes:                      # contacts de charge (ressorts)
            s -= cyl(x, y, 2.4, -1, FACE + 0.5)
        for c in self.cuts_back(self):
            s -= c
        return s

    def front_lid(self):
        top = self.outer(SPLIT_Z + LAP_H, T)
        tongue = prism(self.cav.pts(LAP_T), SPLIT_Z + 0.1, SPLIT_Z + LAP_H + 0.01)
        s = (top + tongue) - self.cavity()
        for x, y in self.holds:
            s += cyl(x, y, 2.0, SPLIT_Z, T - FACE + 0.2)
        bx, by = self.btn
        s -= cyl(bx, by, BTN_HOLE, SPLIT_Z, T + 1, 64)
        for (x, y), dia in self.front_holes:
            s -= cyl(x, y, dia, SPLIT_Z, T + 1)
        return s

    def checks(self):
        """Verifie que les appuis et les contacts tombent sur la carte, hors
        batterie, et que les butees evitent bouton et ouvertures."""
        msgs = []
        bw, bh = BAT[0] / 2, BAT[1] / 2
        for x, y in self.supports:
            if not self.board.inside(x, y, 1.0):
                msgs.append("appui (%.1f, %.1f) deborde de la carte" % (x, y))
            if abs(x) < bw + 1.0 + 0.3 and abs(y) < bh + 1.0 + 0.3:
                msgs.append("appui (%.1f, %.1f) touche la batterie" % (x, y))
        for x, y in self.back_holes:
            if not self.board.inside(x, y, 0.0):
                msgs.append("contact (%.1f, %.1f) hors carte" % (x, y))
            if abs(x) < bw + 1.2 and abs(y) < bh + 1.2:
                msgs.append("contact (%.1f, %.1f) sur la batterie" % (x, y))
        bx, by = self.btn
        for x, y in self.holds:
            if not self.board.inside(x, y, 1.0):
                msgs.append("butee (%.1f, %.1f) deborde de la carte" % (x, y))
            if math.hypot(x - bx, y - by) < BTN_BODY * 0.71 + 1.3:
                msgs.append("butee (%.1f, %.1f) touche le bouton" % (x, y))
        for (x, y), dia in self.front_holes:
            if math.hypot(x - bx, y - by) < RING_OD / 2 + dia / 2 + 0.6:
                msgs.append("ouverture (%.1f, %.1f) sous la bague du bouton" % (x, y))
        if lip_thickness() < 0.7:
            msgs.append("levre de l'emboitement trop fine : %.2f mm" % lip_thickness())
        return msgs


def lip_thickness():
    """Epaisseur de la levre exterieure de la coque, en haut de l'emboitement."""
    return WALL - LAP_T - FIT - edge_inset(T - (SPLIT_Z + LAP_H))


# ------------------------------------------------------------------ cartes S3 supposees
BOARD_OVAL = Shape("ellipse", 13.25, 17.0)          # 26,5 x 34 mm
BOARD_RECT = Shape("rrect", 12.5, 15.0, 1.0)        # 25 x 30 mm


# ------------------------------------------------------------------ 1. pendentif galet
def bail(c):
    by = c.out.hh
    loop = m3.Manifold.hull(cyl(0, by - 1.0, 7.0, 0, 4.0) + cyl(0, by + 4.5, 7.0, 0, 4.0))
    hole = m3.Manifold.hull(cyl(0, by + 2.0, 3.4, -1, 5.0) + cyl(0, by + 4.5, 3.4, -1, 5.0))
    return [loop - hole]


OVAL_FRONT = dict(
    btn=(0.0, 1.5),
    front_holes=[((0.0, 10.0), 2.0),          # LED
                 ((6.2, 8.6), 1.2)],          # micro
    back_holes=[(-2.2, -15.0), (2.2, -15.0)],  # contacts de charge, au dos sous la batterie
    supports=[(-5.5, 14.0), (5.5, 14.0), (-5.5, -14.0), (5.5, -14.0)],
    holds=[(-9.5, -8.0), (9.5, -8.0), (0.0, -13.5)],
)

pendentif = Case("pendentif", BOARD_OVAL, groove_z=(2.2, 6.2), feed_x=4.0, extras_back=bail, **OVAL_FRONT)


# ------------------------------------------------------------------ 2. bracelet
STRAP_W = 20.0          # largeur du bracelet textile (type NATO ou velcro)
LUG_L = 7.5             # longueur des anses au-dela du boitier
BAR_W = 2.4             # barre fixe en bout d'anse : pas de barrette metallique
HORN_W = 2.6
LUG_Z = 4.2


def lugs(c):
    out = []
    for sgn in (1, -1):
        y_wall = c.out.hh
        xi = STRAP_W / 2 + 0.3                       # bord interieur des cornes
        xo = xi + HORN_W
        y0, y1 = y_wall - 3.0, y_wall + LUG_L
        rects = [((-xo, y0), (-xi, y1)), ((xi, y0), (xo, y1)), ((-xo, y1 - BAR_W), (xo, y1))]
        sec = m3.CrossSection()
        for (ax, ay), (bx2, by2) in rects:
            sec = sec + m3.CrossSection.square([bx2 - ax, by2 - ay]).translate([ax, ay])
        sec = sec.offset(0.6, ROUND).offset(-0.6, ROUND).offset(-0.8, ROUND).offset(0.8, ROUND)
        if sgn < 0:
            sec = sec.mirror([0, 1])
        out.append(bevel_extrude(sec, LUG_Z, bev=0.8))
    return out


bracelet = Case(
    "bracelet", BOARD_RECT, groove_z=(3.0, 7.0), feed_x=4.0, extras_back=lugs,
    btn=(0.0, 0.0),
    front_holes=[((0.0, 9.0), 2.0), ((6.5, 7.5), 1.2)],
    back_holes=[(-4.0, -13.85), (4.0, -13.85)],
    supports=[(-11.2, 13.8), (11.2, 13.8), (-11.2, -13.8), (11.2, -13.8)],
    holds=[(-10.0, -11.5), (10.0, -11.5), (-10.0, 11.5), (10.0, 11.5)],
)


# ------------------------------------------------------------------ 3. broche papillon
WING_T = 2.2            # epaisseur des ailes, posees au niveau du dos
VEIN_W, VEIN_D = 0.8, 0.5

# Ailes droites (la gauche est le miroir), coordonnees depuis le centre du corps.
# Aile anterieure : grande, pointe vers le haut et l'exterieur.
UPPER = [(8, 6), (12, 15), (19, 23), (28, 28), (35, 28.5), (38.5, 24), (37, 15), (31, 7.5), (22, 2.5), (12, 0.5)]
# Aile posterieure : arrondie, terminee par une petite queue.
LOWER = [(10, -1.5), (20, -3), (28.5, -7), (31, -14), (28, -20.5), (22, -24), (17, -29), (13.5, -27), (12, -20), (9, -10)]
VEINS = [[(9, 3), (20, 22)], [(9, 3), (29, 26)], [(9, 3), (35.5, 19)], [(9, 3), (34, 10)],
         [(11, -2), (25, -6)], [(11, -2), (28, -15)], [(11, -2), (21.5, -22)], [(11, -2), (15.5, -26)]]
EYES = [(30.0, 19.5, 3.2), (24.0, -14.5, 2.2)]
ANTENNAE = [(2.0, 18.5), (4.0, 23.5), (7.0, 27.5), (10.5, 30.0)]


def mirror_x(pts):
    return [(-x, y) for x, y in pts]


def wings_2d():
    parts = []
    for w in (UPPER, LOWER):
        c = catmull(w)
        parts += [cs(c), cs(np.array(mirror_x(c)))]
    sec = parts[0]
    for p in parts[1:]:
        sec = sec + p
    return sec


def butterfly_back(c):
    # les ailes recouvrent le bas du corps : la cavite est retiree ensuite
    w = bevel_extrude(wings_2d(), WING_T, bev=0.9)
    ant = stroke(ANTENNAE, 1.4) + m3.CrossSection.circle(1.3, 24).translate(ANTENNAE[-1])
    ant = ant + stroke(mirror_x(ANTENNAE), 1.4) + m3.CrossSection.circle(1.3, 24).translate((-ANTENNAE[-1][0], ANTENNAE[-1][1]))
    return [w, bevel_extrude(ant, 1.8, bev=0.5, steps=3)]


def butterfly_cuts(c):
    # nervures gravees sur le dessus des ailes
    lines = None
    for v in VEINS:
        for pts in (v, mirror_x(v)):
            s = stroke(pts, VEIN_W)
            lines = s if lines is None else lines + s
    for ex, ey, er in EYES:
        for sx in (1, -1):
            ring = m3.CrossSection.circle(er, 48) - m3.CrossSection.circle(er - VEIN_W, 48)
            lines = lines + ring.translate((sx * ex, ey))
    keep = wings_2d().offset(-1.6, ROUND) - cs(c.out.pts(0.6))
    veins = (lines ^ keep).extrude(VEIN_D + 1).translate([0, 0, WING_T - VEIN_D])
    # zone de collage de l'epingle de broche (metal), au dos, derriere la
    # batterie : 22 mm de long pour rester a plus de 3 mm de la paroi et du ruban
    pin = box(0, 4.0, 22.0, 5.0, -1, 0.3)
    return [veins, pin]


papillon = Case("papillon", BOARD_OVAL, groove_z=(2.2, 6.2), feed_x=4.0,
                extras_back=butterfly_back, cuts_back=butterfly_cuts, **OVAL_FRONT)


# ------------------------------------------------------------------ pieces communes
def button_ring():
    r = cyl(0, 0, RING_OD, 0, RING_H - 0.4, 96) + m3.Manifold.cylinder(0.4, RING_OD / 2, RING_OD / 2 - 0.4, 96).translate([0, 0, RING_H - 0.4])
    return r - cyl(0, 0, BTN_HOLE, -1, RING_H + 1, 96)


def board_dummy(c):
    """Fausse carte S3 : contour, bouton, LED, puces radio (face A), nRF9151 (face B)."""
    b = c.board
    s = prism(b.pts(), 0, PCB_T)
    bx, by = c.btn
    s += box(bx, by, BTN_BODY, BTN_BODY, PCB_T, PCB_T + BTN_BODY_H)
    s += cyl(bx, by, 3.5, PCB_T, PCB_T + BTN_H)
    (lx, ly), _ = c.front_holes[0]
    s += box(lx, ly, 2.0, 1.25, PCB_T, PCB_T + 0.8)                 # LED RGB 0805
    s += box(-4.5 if b.kind == "ellipse" else -5.0, -8.5 if b.kind == "ellipse" else -9.0, 6, 6, PCB_T, PCB_T + 0.9)   # nRF7000
    s += box(4.5 if b.kind == "ellipse" else 5.0, -8.5 if b.kind == "ellipse" else -9.0, 5, 5, PCB_T, PCB_T + 0.9)     # puce Bluetooth
    s += box(0, 3.0, 12.1, 11.1, -1.1, 0)                            # nRF9151 sous la carte
    return s


def battery_dummy():
    return box(0, 0, BAT[0], BAT[1], 0, BAT[2])


# ------------------------------------------------------------------ export
def to_tm(man):
    me = man.to_mesh()
    return trimesh.Trimesh(vertices=np.asarray(me.vert_properties)[:, :3], faces=np.asarray(me.tri_verts), process=True)


def save(man, rel, flip=False):
    me = man.to_mesh()
    tm = trimesh.Trimesh(vertices=np.asarray(me.vert_properties)[:, :3], faces=np.asarray(me.tri_verts), process=False)
    if flip:                                 # face exterieure contre le plateau
        tm.apply_transform(trimesh.transformations.rotation_matrix(math.pi, [0, 1, 0]))
    tm.apply_translation([0, 0, -tm.bounds[0][2]])
    path = os.path.join(HERE, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tm.export(path)
    tm = trimesh.load(path)                   # relu comme le lira le trancheur
    size = tm.bounds[1] - tm.bounds[0]
    print("  %-38s etanche=%-5s %5.2f cm3  %5.1f x %5.1f x %4.1f mm" % (
        rel, tm.is_watertight, tm.volume / 1000, size[0], size[1], size[2]))
    return tm


# ------------------------------------------------------------------ apercus
def render(ax, parts, elev, azim, title):
    """Rendu ombre simple : toutes les pieces dans une seule collection pour que
    matplotlib trie les faces en profondeur."""
    import matplotlib.colors as mc
    from mpl_toolkits.mplot3d.art3d import Poly3DCollection
    e, a = math.radians(elev), math.radians(azim)
    view = np.array([math.cos(e) * math.cos(a), math.cos(e) * math.sin(a), math.sin(e)])
    light = view + np.array([0.3, 0.4, 0.6])
    light /= np.linalg.norm(light)
    polys, cols = [], []
    for tm, color in parts:
        n = np.nan_to_num(tm.face_normals)
        k = np.clip(n @ light, 0, 1) * 0.7 + 0.3
        base = np.array(mc.to_rgb(color))
        polys.append(tm.vertices[tm.faces])
        cols.append(np.clip(base[None, :] * k[:, None], 0, 1))
    ax.add_collection3d(Poly3DCollection(np.concatenate(polys), facecolors=np.concatenate(cols),
                                         edgecolors="none", linewidths=0))
    allv = np.vstack([tm.vertices for tm, _ in parts])
    lo, hi = allv.min(0), allv.max(0)
    mid, span = (lo + hi) / 2, (hi - lo).max() / 2 * 0.8
    ax.set_xlim(mid[0] - span, mid[0] + span)
    ax.set_ylim(mid[1] - span, mid[1] + span)
    ax.set_zlim(mid[2] - span, mid[2] + span)
    ax.set_box_aspect((1, 1, 1))
    ax.view_init(elev=elev, azim=azim)
    ax.set_axis_off()
    ax.set_title(title, fontsize=10)


def preview(c, back, lid, title):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib.patches import Rectangle

    fig = plt.figure(figsize=(15, 13))
    ax0 = fig.add_subplot(2, 2, 1)
    ax1 = fig.add_subplot(2, 2, 2)
    ax2 = fig.add_subplot(2, 2, 3, projection="3d")
    ax3 = fig.add_subplot(2, 2, 4, projection="3d")

    # -- vue de face, interieur
    for ring in back.slice(0.3).to_polygons():
        r = np.vstack([ring, ring[:1]])
        ax0.fill(r[:, 0], r[:, 1], color="#d9e6df", zorder=0)
        ax0.plot(r[:, 0], r[:, 1], color="#2e7d5b", lw=1)
    for p, col, lw in [(c.cav.pts(), "#2e7d5b", 1), (c.board.pts(), "#1b4f9c", 1.5)]:
        q = np.vstack([p, p[:1]])
        ax0.plot(q[:, 0], q[:, 1], color=col, lw=lw)
    ax0.add_patch(Rectangle((-BAT[0] / 2, -BAT[1] / 2), BAT[0], BAT[1], fill=False, ls="--", color="#777777"))
    path, perim = c.ribbon_path()
    ax0.plot(path[:, 0], path[:, 1], color="#c47f1b", lw=4, solid_capstyle="butt", label="ruban LTE %.0f mm" % RIBBON_L)
    ax0.plot(*path[0], "o", color="#c47f1b", ms=8)
    ax0.annotate("depart LTE\n(contact ressort)", path[0], xytext=(path[0][0] + 4, path[0][1] + 6), fontsize=8,
                 arrowprops=dict(arrowstyle="-", color="#c47f1b"))
    t = np.linspace(0, 2 * math.pi, 60)
    for x, y in c.supports:
        ax0.fill(x + np.cos(t), y + np.sin(t), color="#2e7d5b")
    for x, y in c.back_holes:
        ax0.fill(x + 1.2 * np.cos(t), y + 1.2 * np.sin(t), color="#b23b3b")
    bx, by = c.btn
    for (x, y), d in [((bx, by), BTN_HOLE), ((bx, by), RING_OD)] + list(c.front_holes):
        ax0.plot(x + d / 2 * np.cos(t), y + d / 2 * np.sin(t), color="k", lw=0.8, ls=":")
    for x, y in c.holds:
        ax0.plot(x, y, "s", color="#c9a24a", ms=5)
    # zone conseillee pour l'antenne Wi-Fi / Bluetooth de la carte S3 : dans le trou du ruban
    gap_mid = path[-1] + (path[0] - path[-1]) * 0.5
    ax0.plot(*gap_mid, "*", color="#7a3fb0", ms=14)
    ax0.annotate("antenne Wi-Fi/BLE\nconseillee ici", gap_mid, xytext=(gap_mid[0] - 22, gap_mid[1] + 6), fontsize=8,
                 color="#7a3fb0", arrowprops=dict(arrowstyle="-", color="#7a3fb0"))
    ax0.set_aspect("equal")
    ax0.set_title("Interieur vu de face (dos en vert clair)\nruban LTE : %.0f mm sur %.0f mm de tour, %.0f mm sans antenne"
                  % (RIBBON_L, perim, perim - RIBBON_L), fontsize=10)
    ax0.legend(loc="lower right", fontsize=8)

    # -- coupe x = 0
    for man, col in [(back, "#2e7d5b"), (lid, "#c9a24a")]:
        for ring in man.rotate([0, 90, 0]).slice(0).to_polygons():
            r = np.vstack([ring, ring[:1]])
            ax1.fill(r[:, 1], r[:, 0], color=col, alpha=0.55)
            ax1.plot(r[:, 1], r[:, 0], color=col, lw=1)
    ax1.add_patch(Rectangle((-c.board.hh, PCB_Z), 2 * c.board.hh, PCB_T, color="#1b4f9c"))
    ax1.add_patch(Rectangle((-BAT[1] / 2, BAT_Z0), BAT[1], BAT[2], color="#999999"))
    ax1.add_patch(Rectangle((c.btn[1] - BTN_BODY / 2, SPLIT_Z), BTN_BODY, BTN_BODY_H, color="#444444"))
    ax1.add_patch(Rectangle((c.btn[1] - 1.75, SPLIT_Z), 3.5, BTN_H, color="#444444"))
    ax1.add_patch(Rectangle((c.btn[1] - RING_OD / 2, T), (RING_OD - BTN_HOLE) / 2, RING_H, color="#c9a24a"))
    ax1.add_patch(Rectangle((c.btn[1] + BTN_HOLE / 2, T), (RING_OD - BTN_HOLE) / 2, RING_H, color="#c9a24a"))
    ax1.set_aspect("equal")
    ax1.set_ylim(-1, T + RING_H + 2)
    ax1.set_title("Coupe dans la hauteur (haut du bijou a droite)\nepaisseur %.1f mm, %.1f mm a la bague du bouton"
                  % (T, T + RING_H), fontsize=10)

    # -- vues 3D : bijou ferme, puis coque ouverte
    tb, tl = to_tm(back), to_tm(lid)
    tr = to_tm(button_ring().translate([c.btn[0], c.btn[1], T]))
    render(ax2, [(tb, "#5c9e82"), (tl, "#8fc4ab"), (tr, "#c9a24a")], 34, -58, "Bijou ferme (bague du bouton en dore)")
    render(ax3, [(tb, "#5c9e82")], 62, -75, "Coque arriere ouverte : appuis, logement du ruban")

    fig.suptitle(title, fontsize=13)
    fig.tight_layout()
    os.makedirs(os.path.join(HERE, "apercus"), exist_ok=True)
    fig.savefig(os.path.join(HERE, "apercus", c.name + ".png"), dpi=110)
    plt.close(fig)


# ------------------------------------------------------------------ main
def build(c, prefix, title):
    print("\n%s : carte %.1f x %.1f mm, exterieur %.1f x %.1f x %.1f mm (corps)" % (
        c.name, 2 * c.board.hw, 2 * c.board.hh, 2 * c.out.hw, 2 * c.out.hh, T))
    for m in c.checks():
        print("  ATTENTION :", m)
    back, lid = c.back_shell(), c.front_lid()
    save(back, "%s/%s_coque_arriere.stl" % (c.name, prefix))
    save(lid, "%s/%s_face_avant.stl" % (c.name, prefix), flip=True)
    pcbd = board_dummy(c).translate([0, 0, PCB_Z])
    bat = battery_dummy().translate([0, 0, BAT_Z0])
    print("  interferences (mm3) : coque/face %.3f, carte/coque %.3f, carte/face %.3f, batterie/coque %.3f, batterie/carte %.3f" % (
        (back ^ lid).volume(), (pcbd ^ back).volume(), (pcbd ^ lid).volume(), (bat ^ back).volume(), (bat ^ pcbd).volume()))
    path, perim = c.ribbon_path()
    print("  ruban LTE %.0f mm, tour interieur %.0f mm, partie sans ruban %.0f mm" % (RIBBON_L, perim, perim - RIBBON_L))
    preview(c, back, lid, title)
    return back, lid


if __name__ == "__main__":
    build(pendentif, "galet_s3", "1. Pendentif galet S3 - carte ovale 26,5 x 34 mm")
    build(bracelet, "bracelet", "2. Bracelet - carte rectangulaire 25 x 30 mm, bracelet textile de %.0f mm" % STRAP_W)
    build(papillon, "papillon", "3. Broche papillon - carte ovale 26,5 x 34 mm")
    print("\ncommuns")
    save(button_ring(), "communs/bague_bouton.stl")
    save(board_dummy(pendentif), "communs/gabarit_carte_ovale_s3.stl")
    save(board_dummy(bracelet), "communs/gabarit_carte_rect_s3.stl")
    save(battery_dummy(), "communs/gabarit_batterie.stl")
