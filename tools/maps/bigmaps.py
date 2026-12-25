"""Mapas grandes de Dominio Global: usa tools/maps/make_maps.py (sin tocarlo) con dos proyecciones y
muestreo inverso (cada punto de la rejilla busca su lon/lat en una máscara de tierra de toda la Tierra)."""
import sys, os, math, glob, re, json
D, R, OUT = sys.argv[1], sys.argv[2], sys.argv[3]
sys.path.insert(0, D + "/pylib"); sys.path.insert(0, R + "/tools/maps")
import numpy as np
from PIL import Image, ImageDraw
from scipy.io import netcdf_file
import make_maps as M
Image.MAX_IMAGE_PIXELS = None
SRC = D + "/worldsrc"
RES = 60  # muestras por grado de la máscara
M.module_path = lambda spec: os.path.join(OUT, spec["module"] + ".luau")

class Laea:
    """Azimutal equivalente (Lambert): conserva las áreas; centro lon/lat y ventana en grados desde él."""
    def __init__(s, spec):
        s.k = spec["ppd"]; s.px = s.py = s.k
        s.l0, s.p0 = math.radians(spec["center"][0]), math.radians(spec["center"][1])
        s.x0, s.x1, s.y0, s.y1 = spec["win"]  # oeste, este, sur, norte
        s.w, s.h = int(round((s.x1 - s.x0) * s.k)), int(round((s.y1 - s.y0) * s.k)); s.world = False
    def project(s, lon, lat):
        l, p = np.radians(np.asarray(lon, float)) - s.l0, np.radians(np.asarray(lat, float))
        c = 1 + math.sin(s.p0) * np.sin(p) + math.cos(s.p0) * np.cos(p) * np.cos(l)
        k = np.degrees(np.sqrt(2 / np.maximum(c, 1e-6)))
        x = k * np.cos(p) * np.sin(l)
        y = k * (math.cos(s.p0) * np.sin(p) - math.sin(s.p0) * np.cos(p) * np.cos(l))
        return (x - s.x0) * s.k, (s.y1 - y) * s.k
    def grid(s, xs, ys):
        x, y = np.meshgrid(np.radians(xs / s.k + s.x0), np.radians(s.y1 - ys / s.k))
        rho = np.hypot(x, y); c = 2 * np.arcsin(np.clip(rho / 2, 0, 1)); rho = np.maximum(rho, 1e-12)
        lat = np.arcsin(np.clip(np.cos(c) * math.sin(s.p0) + y * np.sin(c) * math.cos(s.p0) / rho, -1, 1))
        lon = s.l0 + np.arctan2(x * np.sin(c), rho * math.cos(s.p0) * np.cos(c) - y * math.sin(s.p0) * np.sin(c))
        return (np.degrees(lon) + 180) % 360 - 180, np.degrees(lat)
    def inside(s, x, y): return 0 <= x < s.w and 0 <= y < s.h

class Rect(M.Proj):
    def grid(s, xs, ys):
        lon, _ = s.unproject(xs, 0 * xs); _, lat = s.unproject(0 * ys, ys)
        return np.meshgrid(lon, lat)

def make_proj(spec): return Laea(spec) if "center" in spec else Rect(spec)
M.Proj = make_proj

_masks = {}
def world_mask(lakes):
    if lakes in _masks: return _masks[lakes]
    img = Image.new("L", (360 * RES, 180 * RES), 0); d = ImageDraw.Draw(img)
    def rings(rs, a, b):
        for i, r in enumerate(rs):
            q = np.asarray(r)[:, :2]
            d.polygon(list(zip(((q[:, 0] + 180) * RES).tolist(), ((90 - q[:, 1]) * RES).tolist())), fill=a if i == 0 else b)
    for _, rs in sorted(M.polygons(SRC + "/ne_10m_land.geojson"), key=lambda p: -M.ring_area(p[1][0])): rings(rs, 1, 0)
    def rank(p):
        r = p.get("scalerank"); return 99 if r is None else r
    for p, rs in sorted(M.polygons(SRC + "/ne_10m_lakes.geojson"), key=lambda p: -M.ring_area(p[1][0])):
        if rank(p) <= lakes: rings(rs, 0, 1)
    a = np.array(img, dtype=bool); a[-RES:, :] = True
    _masks[lakes] = a; return a

def drop_mask(drop):
    """Máscara (global, a RES/3 por grado) de la tierra de los continentes `drop`, para dejarla como mar."""
    from scipy import ndimage
    r = RES // 3; im = Image.new("L", (360 * r, 180 * r), 0); d = ImageDraw.Draw(im)
    for keep in (False, True):  # 1 = se quita, 2 = se queda
        for p, rs in M.polygons(SRC + "/ne_50m_admin_0_countries.geojson"):
            q = np.asarray(rs[0])[:, :2]; c = p.get("CONTINENT")
            gone = c in drop and not (c == "Europe" and q[:, 0].max() < -30 and q[:, 1].max() < 12)
            if gone == keep: continue
            d.polygon(list(zip(((q[:, 0] + 180) * r).tolist(), ((90 - q[:, 1]) * r).tolist())), fill=2 if keep else 1)
    a = np.array(im)
    near = ndimage.distance_transform_edt(a == 0, return_distances=False, return_indices=True)
    return a[near[0], near[1]] == 1, r

def coords(proj):
    return proj.grid((np.arange(proj.w * M.SS) + .5) / M.SS, (np.arange(proj.h * M.SS) + .5) / M.SS)
def land_samples(src, proj, spec):
    m = world_mask(spec["lakes"]); lon, lat = coords(proj)
    out = m[np.clip(((90 - lat) * RES).astype(int), 0, m.shape[0] - 1), ((lon + 180) * RES).astype(int) % m.shape[1]]
    if spec.get("drop"):
        g, r = drop_mask(spec["drop"])
        out &= ~g[np.clip(((90 - lat) * r).astype(int), 0, g.shape[0] - 1), ((lon + 180) * r).astype(int) % g.shape[1]]
    return out
def elevation_samples(src, proj, spec):
    with netcdf_file(SRC + "/etopo.nc", "r", mmap=False) as nc:
        la, lo = np.array(nc.variables["latitude"][:], float), np.array(nc.variables["longitude"][:], float)
        alt = np.array(nc.variables["altitude"][:], float)
    lon, lat = coords(proj)
    i = np.clip(np.rint((lat - la[0]) / (la[1] - la[0])).astype(int), 0, len(la) - 1)
    j = np.clip(np.rint((lon - lo[0]) / (lo[1] - lo[0])).astype(int), 0, len(lo) - 1)
    return np.maximum(alt[i, j], 0) * spec.get("relief", 1.0)
M.land_samples, M.elevation_samples = land_samples, elevation_samples

# solo nombres que ya usa alguno de los 10 mapas del juego
names = set()
for f in glob.glob(R + "/src/server/MapData/*.luau") + [R + "/src/shared/Data/Maps/World.luau"]:
    names |= set(re.findall(r'\{ name = "([^"]+)", flag', open(f, encoding="utf-8").read()))
_c, _p = M.countries, M.provinces
extra = {"Greenland", "Kazakhstan", "Mongolia", "Honduras", "El Salvador", "Costa Rica", "Haiti", "Bolivia", "Jamaica",
         "Belize", "Papua New Guinea", "Russia", "China", "India", "Gambia", "Togo", "Laos", "Slovenia", "Estonia",
         "Armenia", "Burundi", "Fiji"}
M.countries = lambda src, fl: [r for r in _c(src, fl) if r[1] in names | extra and r[5] not in CUR.get('drop', [])]
CUR = {}
M.provinces = lambda src, iso, fl, rng=None: [r for r in _p(src, iso, fl, rng) if r[0] in names]

BIG = ["us", "ca", "mx", "br", "ar", "ru", "cn", "in", "au", "kz", "id", "mn", "co", "pe", "ve", "bo"]
def reg(rows): return rows
G = ("Greenland", "gl", -42.0, 65.5)
base = dict(lakes=3, frequency=10, modifiers=[], split=BIG, keep=BIG, edge=12, min_gap=34)
MAPS = [
    dict(base, id="americas", name="The Americas", module="Americas", lon0=-170., lon1=-30., lat_top=80., lat_bottom=-57., ppd=11.1,
         lat_std=30., categories=["global", "north_america", "south_america"], nations=75,
         regions=[("Patagonia", "ar", -69., -45.5)]),
    dict(base, id="eurasia", drop=["Africa"], name="Europe & Asia", module="Eurasia", lon0=-25., lon1=180., lat_top=79., lat_bottom=-11., ppd=12.0,
         lat_std=40., categories=["global", "europe", "asia"], nations=90,
         regions=[("Siberia", "ru", 98., 63.), ("Yakutia", "ru", 128., 64.), ("Kamchatka", "ru", 159., 56.5)]),
    dict(base, id="asiaoceania", drop=["Africa"], name="Asia & Oceania", module="AsiaOceania", lon0=26., lon1=180., lat_top=78., lat_bottom=-48., ppd=10.8,
         lat_std=25., categories=["global", "asia", "oceania"], nations=85,
         regions=[("Siberia", "ru", 98., 63.), ("Yakutia", "ru", 128., 64.), ("Kamchatka", "ru", 159., 56.5)]),
    dict(base, id="southatlantic", drop=["Asia", "Europe", "North America"], name="Africa & South America", module="SouthAtlantic", lon0=-83., lon1=60., lat_top=38., lat_bottom=-57., ppd=12.4,
         lat_std=15., categories=["global", "africa", "south_america"], nations=80, regions=[("Patagonia", "ar", -69., -45.5)]),
    dict(base, id="northatlantic", drop=["Africa", "South America"], name="North Atlantic", module="NorthAtlantic", center=(-42., 60.), win=(-60., 60., -39., 33.), ppd=15.4,
         categories=["global", "north_america", "europe"], nations=80, min_gap=38),
    dict(base, id="antarctica", name="Antarctica", module="Antarctica", center=(0., -90.), win=(-28., 28., -26., 26.), ppd=27.0, relief=0.3,
         categories=["global", "antarctica"], nations=40, split=[], keep=[], countries=["-"], min_gap=60,
         regions=[(n, "aq", x, y) for n, x, y in [
            ("Graham Land", -63., -66.5), ("Palmer Land", -65., -71.5), ("Ellsworth Land", -85., -75.5), ("Marie Byrd Land", -125., -78.),
            ("Coats Land", -25., -77.), ("Queen Maud Land", 5., -74.), ("Enderby Land", 50., -68.5), ("Kemp Land", 58., -69.5),
            ("Princess Elizabeth Land", 80., -71.), ("Queen Mary Land", 96., -69.), ("Wilkes Land", 118., -69.5), ("George V Land", 146., -69.5),
            ("Oates Land", 158., -71.), ("Victoria Land", 160., -75.), ("South Pole", 0., -89.5), ("Dome Argus", 77., -80.4),
            ("Dome Fuji", 39.7, -77.3), ("Dome Charlie", 123., -75.), ("Lake Vostok", 106., -78.), ("Pensacola Mountains", -55., -83.7),
            ("Ellsworth Mountains", -85., -79.), ("Queen Maud Mountains", -160., -86.), ("Executive Range", -127., -81.),
            ("Ford Ranges", -145., -77.), ("Hudson Mountains", -99., -74.5), ("Prince Charles Mountains", 65., -73.),
            ("Yamato Mountains", 35., -71.7), ("Shackleton Range", -25., -80.5), ("Beardmore", 170., -84.), ("Byrd Plateau", 140., -81.),
            ("Lambert Plateau", 60., -78.), ("Terra Nova", 150., -77.5), ("Ridge B", 90., -84.), ("Wohlthat Mountains", 12., -71.3),
            ("Heimefront", -9., -75.5), ("Aurora Basin", 112., -73.), ("Wilkes Basin", 140., -73.), ("Sabrina Coast", 118., -67.)]]),
]
if __name__ == "__main__":
    os.makedirs(SRC, exist_ok=True); os.makedirs(OUT, exist_ok=True)
    M.fetch(SRC, [dict(id="world", world=True)])
    only = sys.argv[4].split(",") if len(sys.argv) > 4 else None
    for spec in MAPS:
        if only and spec["id"] not in only: continue
        CUR.clear(); CUR.update(spec)
        spec, proj, land, n = M.build(SRC, spec, OUT + "/preview")
        json.dump(dict(width=proj.w, height=proj.h, land=land, nations=n), open(OUT + "/" + spec["id"] + ".json", "w"))
