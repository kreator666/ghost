# -*- coding: utf-8 -*-
"""把设定书概念立绘抠成游戏可用的透明底贴片。
抠图：从边缘洪泛去除深色背景（保留图形内部的黑色细节）。
缩放：按设定书 1m=40px。弟子按门派色相轮转生成 6 个变体。
"""
import cv2
import numpy as np
from PIL import Image
import colorsys
import os

RAW = "assets/units_raw"
OUT = "assets/units"
os.makedirs(OUT, exist_ok=True)

PX_PER_M = 40


def flood_bg_rgba(img_bgra: np.ndarray, thresh: int = 48, sat_max: int = 60, val_max: int = 85) -> np.ndarray:
    """边缘洪泛去除背景。
    背景候选 = 暗且低饱和（深色主体如毛僵的蓝、魃的赭石因此受保护）。
    种子从边缘出发，在候选集合内膨胀至稳定。"""
    gray = cv2.cvtColor(img_bgra, cv2.COLOR_BGRA2GRAY)
    hsv = cv2.cvtColor(cv2.cvtColor(img_bgra, cv2.COLOR_BGRA2BGR), cv2.COLOR_BGR2HSV)
    cand = ((gray < thresh * 2) & (hsv[:, :, 1] < sat_max) & (hsv[:, :, 2] < val_max * 3)).astype(np.uint8)
    seed = cand.copy()
    seed[1:-1, 1:-1] = 0
    bg = seed
    while True:
        dil = cv2.dilate(bg, np.ones((3, 3), np.uint8))
        grown = dil & cand
        if (grown == bg).all():
            break
        bg = grown
    out = img_bgra.copy()
    out[bg.astype(bool), 3] = 0
    return out


def load_rgba(path: str) -> np.ndarray:
    return cv2.imread(path, cv2.IMREAD_UNCHANGED)


def crop_to_alpha(img: np.ndarray, pad: int = 4) -> np.ndarray:
    ys, xs = np.where(img[:, :, 3] > 8)
    y0, y1 = max(0, ys.min() - pad), min(img.shape[0], ys.max() + pad)
    x0, x1 = max(0, xs.min() - pad), min(img.shape[1], xs.max() + pad)
    return img[y0:y1, x0:x1]


def resize_h(img: np.ndarray, target_h: int) -> np.ndarray:
    h, w = img.shape[:2]
    nw = round(w * target_h / h)
    return cv2.resize(img, (nw, target_h), interpolation=cv2.INTER_AREA)


def save(img: np.ndarray, name: str) -> None:
    Image.fromarray(cv2.cvtColor(img, cv2.COLOR_BGRA2RGBA)).save(f"{OUT}/{name}.png")
    print("saved", name, img.shape[1], "x", img.shape[0])


def process(name: str, meters: float, out: str, thresh: int = 48, tint=None) -> None:
    img = load_rgba(f"{RAW}/{name}.png")
    img = flood_bg_rgba(img, thresh)
    img = drop_slivers(img)
    img = crop_to_alpha(img)
    if tint is not None:
        img = apply_tint(img, tint)
    img = resize_h(img, round(meters * PX_PER_M))
    save(img, out)


def apply_tint(img: np.ndarray, tint) -> np.ndarray:
    """整体叠乘色调（仅作用在不透明像素上）。"""
    out = img.copy()
    m = out[:, :, 3] > 128
    for c in range(3):
        out[:, :, c][m] = np.clip(out[:, :, c][m].astype(float) * tint[c], 0, 255).astype(np.uint8)
    return out


def hue_rotate(img: np.ndarray, deg: float, sat_min: float = 0.25, val_min: float = 0.15) -> np.ndarray:
    """对饱和像素做色相轮转，黑/白/灰线条保持不变。
    注意：float32 输入时 OpenCV 的 H 量程是 0-360（uint8 才是 0-179）。"""
    out = img.copy()
    m = out[:, :, 3] > 128
    rgb = cv2.cvtColor(out, cv2.COLOR_BGRA2BGR).astype(np.float32) / 255.0
    hsv = cv2.cvtColor(rgb, cv2.COLOR_BGR2HSV)  # H: 0-360
    sel = m & (hsv[:, :, 1] > sat_min) & (hsv[:, :, 2] > val_min)
    hsv[:, :, 0][sel] = (hsv[:, :, 0][sel] + deg) % 360.0
    bgr = (cv2.cvtColor(hsv, cv2.COLOR_HSV2BGR) * 255).astype(np.uint8)
    out[:, :, :3] = bgr
    return out

def drop_slivers(img: np.ndarray, keep_frac: float = 0.05) -> np.ndarray:
    """丢掉面积不足最大连通域 5% 的碎块（切图边缘带过来的邻图残影）。"""
    n, labels, stats, _ = cv2.connectedComponentsWithStats((img[:, :, 3] > 8).astype(np.uint8), 8)
    if n <= 2:
        return img
    areas = stats[1:, cv2.CC_STAT_AREA]
    keep = {i + 1 for i in range(n - 1) if areas[i] >= areas.max() * keep_frac}
    out = img.copy()
    kill = ~np.isin(labels, list(keep))
    out[:, :, 3][kill] = 0
    return out


# ---------------- 鬼族：冤魂立绘（新鬼 2.0m / 厉鬼 2.4m 加红） ----------------
process("gui", 2.0, "ghost_gui")
process("gui", 2.4, "ghost_gui_t1", tint=(0.58, 0.62, 1.0))  # BGR：偏红即厉
# 煞：黑剪影+朱砂裂纹
process("sha", 3.2, "ghost_sha", thresh=40)

# ---------------- 精怪：墨绿精祟（祟 2.2m / 精 2.6m） ----------------
process("jingsui", 2.2, "ghost_sui")
process("jingsui", 2.6, "ghost_sui_t1", tint=(0.75, 0.75, 0.75))

# ---------------- 尸族：四格僵尸图切成白僵/毛僵 ----------------
js = cv2.imread(f"{RAW}/jiangshi4.png")
js = cv2.cvtColor(js, cv2.COLOR_BGR2BGRA)
h, w = js.shape[:2]
# 按"全暗列"找图间隙，在间隙中线切分（等宽切会把披风/手臂切断）
gray = cv2.cvtColor(js, cv2.COLOR_BGRA2GRAY)
col_fg = (gray > 60).any(axis=0)
gaps = []
run = 0
for x in range(w):
    if not col_fg[x]:
        run += 1
    else:
        if run >= 12:
            gaps.append((x - run, x))
        run = 0
if run >= 12:
    gaps.append((w - run, w))
gaps = [g for g in gaps if 200 < (g[0] + g[1]) // 2 < w - 200]
cuts = sorted([(a + b) // 2 for a, b in gaps[:3]])
bounds = [0] + cuts + [w]
assert len(bounds) == 5, f"期望切出 4 只僵尸，实际边界 {bounds}"
for i, (nm, meters) in enumerate([("shi_bai", 2.2), ("shi_mao", 2.6), ("shi_fei", 2.6), ("shi_ba", 3.0)]):
    part = js[:, bounds[i]:bounds[i + 1]].copy()
    part = flood_bg_rgba(part, 48)
    part = drop_slivers(part)
    part = crop_to_alpha(part)
    part = resize_h(part, round(meters * PX_PER_M))
    save(part, nm)

# ---------------- 弟子：6 个门派色相变体（1.7m） ----------------
base = load_rgba(f"{RAW}/disciple.png")
base = flood_bg_rgba(base, 48)
base = drop_slivers(base)
base = crop_to_alpha(base)
base = resize_h(base, round(1.7 * PX_PER_M))
schools = {
    "disc_fulu": 0,      # 原图黄袍朱砂 = 符箓
    "disc_leifa": -25,   # 偏靛蓝
    "disc_neidan": -100, # 偏灰青
    "disc_zhaijiao": 12, # 偏赭金
    "disc_kanyu": 70,    # 偏墨绿
    "disc_zhuyou": 150,  # 偏青灰
}
for nm, deg in schools.items():
    if deg == 0:
        save(base, nm)
    else:
        save(hue_rotate(base, deg), nm)

print("ALL DONE")

# ---------------- 建筑：模块库组件表抠切 ----------------
# 组件不严格对齐网格（直的街件斜跨格界、香炉广场本身是宽件），
# 连通域切割不可靠。改为：按行带 + 列背景间隙直接定每个模块的矩形域。
MOKUAI_LAYOUT = {
    # (行, 列序): (名称, 高度px或None)
    (0, 2): ("tile_well", None),
    (0, 3): ("bld_gatehouse", 240),
    (1, 0): ("bld_tower", 260),
    (1, 1): ("bld_house", 200),
    (1, 2): ("bld_shop", 200),
    (1, 3): ("bld_temple", 260),
    (2, 0): ("bld_pavilion", 200),
    (2, 1): ("road_straight", None),
    (2, 2): ("road_corner", None),
    (2, 3): ("road_tee", None),
    (3, 0): ("bld_paifang", 180),
    (3, 1): ("bld_wallhouse", 180),
    (3, 2): ("l4_censer", None),
}
ROW_BANDS = [(140, 460), (450, 760), (750, 1050), (1040, 1536)]
SLAB_WIDTH_PX = 400


def cut_buildings() -> None:
    img = cv2.imread("assets/bld_raw/mokuai.png", cv2.IMREAD_UNCHANGED)
    if img is None:
        raise RuntimeError("mokuai.png 加载失败")
    img = cv2.cvtColor(img, cv2.COLOR_BGR2BGRA)
    h, w = img.shape[:2]
    # 整图去背景：深灰低饱和 = 背景候选，边缘洪泛
    gray = cv2.cvtColor(img, cv2.COLOR_BGRA2GRAY)
    hsv = cv2.cvtColor(cv2.cvtColor(img, cv2.COLOR_BGRA2BGR), cv2.COLOR_BGR2HSV)
    cand = ((gray < 82) & (hsv[:, :, 1] < 50)).astype(np.uint8)
    seed = cand.copy()
    seed[1:-1, 1:-1] = 0
    bg = seed
    while True:
        grown = cv2.dilate(bg, np.ones((3, 3), np.uint8)) & cand
        if (grown == bg).all():
            break
        bg = grown
    fg = (~bg.astype(bool) & (img[:, :, 3] > 0)).astype(np.uint8)

    # 组件归属：行 0-2 各 4 件、行 3 共 3 件。
    # 整组件按质心 x 归属最近的格心（组件会溢出格界，但质心不离谱；
    # 直巷这类"底座+条带"多组件模块因此自动归并，不会被切半）。
    n0, lab0, st0, ce0 = cv2.connectedComponentsWithStats(fg, 8)
    groups: dict = {}
    cell = w // 4
    grid_cx = [cell * (k + 0.5) for k in range(4)]
    row3_comps = []
    for i in range(1, n0):
        area = st0[i, cv2.CC_STAT_AREA]
        if area < 2000:
            continue
        cx, cy = ce0[i]
        row = min(3, int(cy // cell))
        if row == 3:
            row3_comps.append((cx, i))
            continue
        best = min(range(4), key=lambda k: abs(cx - grid_cx[k]))
        groups.setdefault((row, best), []).append(i)
    row3_comps.sort()
    for order, (_, i) in enumerate(row3_comps[:3]):
        groups.setdefault((3, order), []).append(i)

    for (row, col), (name, height_px) in MOKUAI_LAYOUT.items():
        ids = groups.get((row, col))
        if not ids:
            print(f"WARN: 格 {(row, col)} 无组件，跳过 {name}")
            continue
        mask = np.isin(lab0, ids)
        ys, xs = np.where(mask)
        pad = 4
        y0, y1 = max(0, ys.min() - pad), min(h, ys.max() + pad)
        x0, x1 = max(0, xs.min() - pad), min(w, xs.max() + pad)
        part = img[y0:y1, x0:x1].copy()
        part[~mask[y0:y1, x0:x1], 3] = 0
        part = drop_slivers(part, keep_frac=0.02)
        part = crop_to_alpha(part)
        if height_px is None:
            scale = SLAB_WIDTH_PX / part.shape[1]
            part = cv2.resize(part, (SLAB_WIDTH_PX, round(part.shape[0] * scale)), interpolation=cv2.INTER_AREA)
        else:
            scale = height_px / part.shape[0]
            part = cv2.resize(part, (round(part.shape[1] * scale), height_px), interpolation=cv2.INTER_AREA)
        save(part, name)
        if name.startswith("road_"):
            im = Image.fromarray(cv2.cvtColor(part, cv2.COLOR_BGRA2RGBA))
            for k in (90, 180, 270):
                im.rotate(-k, expand=True, resample=Image.BICUBIC).save(f"{OUT}/{name}_r{k}.png")


cut_buildings()
print("BUILDINGS DONE")
