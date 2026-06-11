"""
gen_icon.py — Pure-Python gaming controller ICO generator.
No external dependencies; uses only struct + math.
Produces a multi-size ICO (32x32 + 16x16) with BGRA pixels.
"""
import struct, math

# ── helpers ──────────────────────────────────────────────────────────────────

def new_canvas(w, h):
    """Return a w×h list of [B,G,R,A] pixels, initialised transparent."""
    return [[0, 0, 0, 0] for _ in range(w * h)]

def _idx(w, h, x, y):
    """BMP is stored bottom-to-top, so flip y."""
    return (h - 1 - y) * w + x

def put(px, w, h, x, y, b, g, r, a=255):
    if 0 <= x < w and 0 <= y < h:
        px[_idx(w, h, x, y)] = [b, g, r, a]

def circle(px, w, h, cx, cy, radius, b, g, r, a=255):
    for dx in range(-radius, radius + 1):
        for dy in range(-radius, radius + 1):
            if dx*dx + dy*dy <= radius*radius:
                put(px, w, h, cx+dx, cy+dy, b, g, r, a)

def rect(px, w, h, x0, y0, x1, y1, b, g, r, a=255):
    for x in range(max(0,x0), min(w, x1+1)):
        for y in range(max(0,y0), min(h, y1+1)):
            put(px, w, h, x, y, b, g, r, a)

def rounded_rect(px, w, h, x0, y0, x1, y1, rad, b, g, r, a=255):
    rect(px, w, h, x0+rad, y0, x1-rad, y1, b, g, r, a)
    rect(px, w, h, x0, y0+rad, x1, y1-rad, b, g, r, a)
    for cx, cy in [(x0+rad, y0+rad), (x1-rad, y0+rad),
                   (x0+rad, y1-rad), (x1-rad, y1-rad)]:
        circle(px, w, h, cx, cy, rad, b, g, r, a)

def aa_ring(px, w, h, cx, cy, inner, outer, b, g, r, a=255):
    """Draw a filled annulus (ring) with soft edges."""
    for dx in range(-outer-1, outer+2):
        for dy in range(-outer-1, outer+2):
            d2 = dx*dx + dy*dy
            d = math.sqrt(d2)
            if inner < d <= outer:
                put(px, w, h, cx+dx, cy+dy, b, g, r, a)

# ── draw the controller at given resolution ──────────────────────────────────

def draw_controller(size):
    w = h = size
    px = new_canvas(w, h)
    s = size / 32.0  # scale factor

    def sc(v): return int(round(v * s))

    # Background: transparent
    # Body: dark slate, rounded rect
    BG_B, BG_G, BG_R = 45, 50, 58          # dark controller body
    GRIP_B, GRIP_G, GRIP_R = 35, 40, 46    # slightly darker grips
    CYAN_B, CYAN_G, CYAN_R = 220, 210, 0   # cyan accent (BGR!)
    LT_B, LT_G, LT_R = 60, 65, 75         # light element

    # Main body
    rounded_rect(px, w, h, sc(2), sc(7), sc(29), sc(22), sc(3),
                 BG_B, BG_G, BG_R)

    # Left grip (extends down-left)
    rounded_rect(px, w, h, sc(1), sc(19), sc(11), sc(30), sc(3),
                 GRIP_B, GRIP_G, GRIP_R)

    # Right grip (extends down-right)
    rounded_rect(px, w, h, sc(20), sc(19), sc(30), sc(30), sc(3),
                 GRIP_B, GRIP_G, GRIP_R)

    # Shoulder buttons LB / RB
    rounded_rect(px, w, h, sc(2), sc(4), sc(13), sc(8), sc(2),
                 LT_B, LT_G, LT_R)
    rounded_rect(px, w, h, sc(18), sc(4), sc(29), sc(8), sc(2),
                 LT_B, LT_G, LT_R)

    # Cyan outline highlight on top of body
    for ox, oy, ox2, oy2 in [(sc(2), sc(7), sc(29), sc(7)),    # top edge
                               (sc(2), sc(7), sc(2), sc(22)),   # left edge
                               (sc(29), sc(7), sc(29), sc(22)), # right edge
                              ]:
        rect(px, w, h, ox, oy, ox2, oy2, CYAN_B, CYAN_G, CYAN_R)

    # D-pad (left side) — cross shape
    DPAD_B, DPAD_G, DPAD_R = 80, 90, 100
    dpx, dpy = sc(9), sc(16)
    dp = max(1, sc(2))
    rect(px, w, h, dpx-dp*2, dpy-dp, dpx+dp*2, dpy+dp, DPAD_B, DPAD_G, DPAD_R)
    rect(px, w, h, dpx-dp, dpy-dp*2, dpx+dp, dpy+dp*2, DPAD_B, DPAD_G, DPAD_R)

    # Left thumbstick (cyan glowing circle)
    lsx, lsy = sc(10), sc(21)
    circle(px, w, h, lsx, lsy, max(1,sc(3)), CYAN_B+20, CYAN_G+10, CYAN_R, 80)  # glow
    circle(px, w, h, lsx, lsy, max(1,sc(2)), CYAN_B, CYAN_G, CYAN_R)            # stick

    # Right thumbstick (cyan glowing circle)
    rsx, rsy = sc(21), sc(19)
    circle(px, w, h, rsx, rsy, max(1,sc(3)), CYAN_B+20, CYAN_G+10, CYAN_R, 80)
    circle(px, w, h, rsx, rsy, max(1,sc(2)), CYAN_B, CYAN_G, CYAN_R)

    # ABXY face buttons (right cluster)
    btn_r = max(1, sc(2))
    bx, by = sc(24), sc(14)  # centre of cluster
    gap = sc(3)
    # Y (top) — yellow
    circle(px, w, h, bx, by-gap, btn_r, 0, 220, 200)
    # A (bottom) — green
    circle(px, w, h, bx, by+gap, btn_r, 80, 200, 60)
    # X (left) — blue
    circle(px, w, h, bx-gap, by, btn_r, 200, 120, 40)
    # B (right) — red
    circle(px, w, h, bx+gap, by, btn_r, 80, 60, 210)

    # Start / Menu (right of centre)
    circle(px, w, h, sc(18), sc(13), max(1,sc(1)), LT_B+40, LT_G+40, LT_R+40)
    # Back / View (left of centre)
    circle(px, w, h, sc(14), sc(13), max(1,sc(1)), LT_B+40, LT_G+40, LT_R+40)

    # Guide button (centre, small cyan)
    circle(px, w, h, sc(16), sc(15), max(1,sc(1)), CYAN_B, CYAN_G, CYAN_R)

    return px, w, h

# ── pack into ICO ─────────────────────────────────────────────────────────────

def pack_bmp_in_ico(px, w, h):
    """Pack BGRA pixel array into a BMP-in-ICO image chunk with proper AND mask."""
    # BITMAPINFOHEADER (biHeight doubled for XOR+AND in ICO format)
    bih = struct.pack('<IiiHHIIiiII',
        40,    # biSize
        w,     # biWidth
        h*2,   # biHeight (doubled — mandatory for ICO BMP)
        1,     # biPlanes
        32,    # biBitCount (BGRA)
        0,     # biCompression BI_RGB
        0,     # biSizeImage
        0, 0,  # DPI
        0, 0,  # colors
    )
    # Pixel rows (BGRA, already bottom-to-top in our array)
    pixel_bytes = b''.join(struct.pack('4B', *p) for p in px)
    
    # Calculate AND mask (1 bit per pixel, 0 = opaque, 1 = transparent)
    and_mask_bytes = []
    for y in range(h):
        row_bytes = []
        current_byte = 0
        for x in range(w):
            idx = y * w + x
            alpha = px[idx][3]
            # If transparent (alpha < 128), set bit to 1, else 0
            bit = 1 if alpha < 128 else 0
            
            bit_pos = 7 - (x % 8)
            current_byte |= (bit << bit_pos)
            
            if bit_pos == 0 or x == w - 1:
                row_bytes.append(current_byte)
                current_byte = 0
        
        # Pad row to a multiple of 4 bytes
        while len(row_bytes) % 4 != 0:
            row_bytes.append(0)
            
        and_mask_bytes.extend(row_bytes)
        
    and_mask = bytes(and_mask_bytes)
    return bih + pixel_bytes + and_mask

def make_ico(*sizes):
    images = []
    for sz in sizes:
        px, w, h = draw_controller(sz)
        data = pack_bmp_in_ico(px, w, h)
        images.append((w, h, data))

    count = len(images)
    # ICONDIR
    ico = struct.pack('<HHH', 0, 1, count)
    # Image entries come right after header (6 bytes) + entries (16*count bytes)
    offset = 6 + 16 * count
    entries = b''
    blobs   = b''
    for w, h, data in images:
        entries += struct.pack('<BBBBHHII',
            w if w < 256 else 0,
            h if h < 256 else 0,
            0,           # colorCount
            0,           # reserved
            1,           # planes
            32,          # bitCount
            len(data),
            offset,
        )
        offset += len(data)
        blobs  += data
    return ico + entries + blobs

# ── entry point ───────────────────────────────────────────────────────────────

if __name__ == '__main__':
    ico_bytes = make_ico(32, 16)
    out = 'icon.ico'
    with open(out, 'wb') as f:
        f.write(ico_bytes)
    print(f'Gaming controller {out} written ({len(ico_bytes):,} bytes, sizes: 32x32 + 16x16)')
