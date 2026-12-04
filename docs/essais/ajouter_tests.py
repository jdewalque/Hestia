import sys, datetime as dt, json
from openpyxl import load_workbook
src, out, data = sys.argv[1], sys.argv[2], sys.argv[3]
wb = load_workbook(src); ts = wb["Tests"]
hdr = {ts.cell(4, c).value: c for c in range(1, ts.max_column + 1)}
rows = json.load(open(data))
r = 5
while ts.cell(r, hdr["Envoi réussi"]).value not in (None, "") or ts.cell(r, hdr["Lieu (description courte)"]).value not in (None, ""):
    r += 1
for row in rows:
    for k, v in row.items():
        if k == "Date" and v: v = dt.date.fromisoformat(v)
        if k == "Heure" and v: v = dt.time.fromisoformat(v)
        ts.cell(r, hdr[k], v)
    r += 1
wb.save(out)
print("lignes ajoutées:", len(rows), "dernière ligne", r - 1)
