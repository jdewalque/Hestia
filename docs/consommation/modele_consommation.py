"""Hestia : second calcul, indépendant de l'Excel, du modèle de consommation.
Mêmes hypothèses que l'onglet « Hypothèses » de hestia_modele_autonomie.xlsx
(valeurs : optimiste, typique, pessimiste). Lancer : python3 modele_consommation.py
"""
P = {
 "h_nuit": [
  8,
  8,
  8
 ],
 "h_toil": [
  1,
  1,
  1
 ],
 "h_dom": [
  11,
  11,
  11
 ],
 "h_out": [
  4,
  4,
  4
 ],
 "h_nowifi": [
  0.5,
  0.5,
  0.5
 ],
 "h_conn": [
  18,
  18,
  18
 ],
 "clics": [
  1,
  2,
  10
 ],
 "E_alerte": [
  0.15,
  0.5,
  1.5
 ],
 "cap": [
  250,
  235,
  175
 ],
 "autodech": [
  2,
  3,
  10
 ],
 "I_veille": [
  5,
  8,
  25
 ],
 "C_reseau": [
  0.05,
  0.1,
  0.5
 ],
 "I_conn": [
  1.5,
  3,
  5
 ],
 "I_adv": [
  1.0,
  2,
  3
 ],
 "Iq_conn": [
  0.3,
  0.6,
  1.0
 ],
 "Iq_adv": [
  0.15,
  0.25,
  0.4
 ],
 "I_uart": [
  0.47,
  0.49,
  0.51
 ],
 "uart_od": [
  0.1,
  0.3,
  1.0
 ],
 "ble_sess": [
  0.1,
  0.22,
  0.6
 ],
 "heartbeat": [
  0.05,
  0.05,
  0.05
 ],
 "E_boot": [
  0.005,
  0.01,
  0.02
 ],
 "E_full": [
  0.035,
  0.044,
  0.06
 ],
 "E_red": [
  0.005,
  0.0067,
  0.01
 ],
 "I3_adv": [
  0.005,
  0.008,
  0.02
 ],
 "I3_conn": [
  0.02,
  0.03,
  0.08
 ],
 "I3_veille": [
  1.5,
  2,
  4
 ],
 "E3_boot": [
  0.002,
  0.003,
  0.006
 ],
 "E3_full": [
  0.012,
  0.015,
  0.025
 ],
 "E3_red": [
  0.002,
  0.003,
  0.006
 ],
 "edrx": [
  0.3,
  0.37,
  0.5
 ],
 "I4_veille": [
  0.3,
  0.5,
  1
 ],
 "E_Ga": [
  0.8,
  1.0,
  1.0
 ],
 "E_Gb": [
  1.4,
  1.6,
  1.6
 ],
 "gnss_hw": [
  0.006,
  0.012,
  0.024
 ],
 "C_accel": [
  0.02,
  0.03,
  0.05
 ],
 "fA5": [
  0.6,
  0.7,
  0.8
 ],
 "fA15": [
  0.8,
  0.85,
  0.9
 ],
 "fA60": [
  0.9,
  0.95,
  0.98
 ],
 "fAout": [
  1,
  1,
  1
 ],
 "fD5": [
  0.15,
  0.2,
  0.3
 ],
 "fD15": [
  0.25,
  0.3,
  0.4
 ],
 "fD60": [
  0.4,
  0.5,
  0.6
 ],
 "fDout5": [
  0.85,
  0.9,
  0.95
 ],
 "fDout15": [
  0.9,
  0.95,
  1
 ],
 "fDout60": [
  1,
  1,
  1
 ],
 "pickups": [
  2,
  2,
  2
 ],
 "X_home": [
  1,
  1,
  2
 ],
 "X_resets": [
  3,
  4,
  6
 ],
 "X_per_reset": [
  4,
  4,
  4
 ]
}

def valeurs(cas):
    i = {"optimiste": 0, "typique": 1, "pessimiste": 2}[cas]
    return {k: v[i] for k, v in P.items()}

def socle(p, S):
    h_adv = 24 - p["h_conn"]
    return {
        "S0":  (p["h_conn"]*p["I_conn"] + h_adv*p["I_adv"] + 24*p["I_uart"], p["E_full"], p["E_red"]),
        "S1":  (p["h_conn"]*p["I_conn"] + h_adv*p["I_adv"] + p["uart_od"], p["E_full"], p["E_red"]),
        "S1q": (p["h_conn"]*p["Iq_conn"] + h_adv*p["Iq_adv"] + p["uart_od"], p["E_full"], p["E_red"]),
        "S2":  (p["ble_sess"] + p["heartbeat"], p["E_boot"]+p["E_full"], p["E_boot"]+p["E_red"]),
        "S2e": (p["ble_sess"] + p["heartbeat"] + p["edrx"], p["E_boot"]+p["E_full"], p["E_boot"]+p["E_red"]),
        "S3":  (p["h_conn"]*p["I3_conn"] + h_adv*p["I3_adv"] + p["I3_veille"]*24/1000 + p["heartbeat"], p["E3_boot"]+p["E3_full"], p["E3_boot"]+p["E3_red"]),
        "S4":  (p["I4_veille"]*24/1000 + p["heartbeat"], p["E3_boot"]+p["E3_full"], p["E3_boot"]+p["E3_red"]),
    }[S]

def architectures(p):
    h_porte = p["h_dom"] + p["h_out"]
    a = {"B": (0, "-", 0),
         "Ga": (0, "-", p["gnss_hw"] + p["clics"]/7*p["E_Ga"]*p["h_nowifi"]/h_porte),
         "Gb": (0, "-", p["gnss_hw"] + p["clics"]/7*p["E_Gb"])}
    for T in (5, 15, 60):
        for k, s in (("complet", ""), ("réduit", "r")):
            a[f"W{T}{s}"] = (1440/T, k, 0)
            a[f"A{T}{s}"] = (p["h_dom"]*60/T*p[f"fA{T}"] + p["h_out"]*60/T*p["fAout"] + p["pickups"], k, p["C_accel"])
            a[f"D{T}{s}"] = (p["h_dom"]*60/T*p[f"fD{T}"] + p["h_out"]*60/T*p[f"fDout{T}"] + p["pickups"], k, p["C_accel"])
    for k, s in (("complet", ""), ("réduit", "r")):
        a[f"N5{s}"] = ((24-p["h_nuit"])*12, k, 0)
        a[f"X5{s}"] = ((p["h_dom"]+p["h_toil"])*p["X_home"] + p["X_resets"]*p["X_per_reset"] + p["h_out"]*12, k, 0)
    return a

def autonomie(p, S, n_releves, kind, option):
    commun = p["I_veille"]*24/1000 + p["cap"]*p["autodech"]/100/30.4 + p["C_reseau"] + p["clics"]/7*p["E_alerte"]
    c, ef, er = socle(p, S)
    e = ef if kind == "complet" else er if kind == "réduit" else 0
    return p["cap"] / (commun + c + n_releves*e + option)

if __name__ == "__main__":
    socles = ["S0", "S1", "S1q", "S2", "S2e", "S3", "S4"]
    for cas in ("optimiste", "typique", "pessimiste"):
        p = valeurs(cas)
        print(f"\n=== Autonomie en jours, cas {cas}")
        print("arch   " + "".join(f"{s:>8s}" for s in socles))
        for nom, (n, kind, opt) in architectures(p).items():
            print(f"{nom:6s} " + "".join(f"{autonomie(p, s, n, kind, opt):8.1f}" for s in socles))
