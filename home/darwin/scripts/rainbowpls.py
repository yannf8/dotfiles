#!/usr/bin/env python3
"""Play a GIF (default ~/Downloads/RainbowPls.gif) in the terminal with a live clock.

Usage:  rainbowpls [--blocks] [--full | --balanced] [path/to/file.gif]
Ctrl+C to quit. No extra packages needed.

Power: on battery it runs in balanced mode automatically (10 frames a second,
clock colors shift once a second); plugged in it runs at full speed.
--full or --balanced picks one mode and keeps it.

In iTerm2 the real GIF is shown at full sharpness. Elsewhere (or with --blocks)
it is drawn with colored blocks.
"""
import base64
import bisect
import subprocess
import colorsys
import os
import shutil
import sys
import time


# ---------- minimal GIF decoder ----------

def _lzw(data, min_size, npix):
    clear, end = 1 << min_size, (1 << min_size) + 1
    size = min_size + 1
    table = [bytes([i]) for i in range(clear)] + [b"", b""]
    out = bytearray()
    prev = None
    bitbuf = bitcnt = pos = 0
    n = len(data)
    while len(out) < npix:
        while bitcnt < size and pos < n:
            bitbuf |= data[pos] << bitcnt
            bitcnt += 8
            pos += 1
        if bitcnt < size:
            break
        code = bitbuf & ((1 << size) - 1)
        bitbuf >>= size
        bitcnt -= size
        if code == clear:
            size = min_size + 1
            table = table[: end + 1]
            prev = None
            continue
        if code == end:
            break
        if code < len(table):
            entry = table[code]
            if prev is not None:
                table.append(prev + entry[:1])
        elif prev is not None:
            entry = prev + prev[:1]
            table.append(entry)
        else:
            break
        out += entry
        prev = entry
        if len(table) == (1 << size) and size < 12:
            size += 1
    return out


def load_gif(path):
    d = open(path, "rb").read()
    if d[:3] != b"GIF":
        raise ValueError("not a GIF")
    W = d[6] | d[7] << 8
    H = d[8] | d[9] << 8
    flags, bg = d[10], d[11]
    p = 13
    gct = None
    if flags & 0x80:
        n = 3 << ((flags & 7) + 1)
        gct = d[p:p + n]
        p += n
    canvas = [None] * (W * H)  # None = transparent, else (r,g,b)
    frames = []
    delay, trans, disposal = 100, None, 0
    while p < len(d):
        b = d[p]
        p += 1
        if b == 0x21:  # extension
            label = d[p]
            p += 1
            blocks = []
            while d[p]:
                blocks.append(d[p + 1:p + 1 + d[p]])
                p += d[p] + 1
            p += 1
            if label == 0xF9 and blocks:
                g = blocks[0]
                disposal = (g[0] >> 2) & 7
                delay = (g[1] | g[2] << 8) * 10 or 100
                trans = g[3] if g[0] & 1 else None
        elif b == 0x2C:  # image
            x = d[p] | d[p + 1] << 8
            y = d[p + 2] | d[p + 3] << 8
            w = d[p + 4] | d[p + 5] << 8
            h = d[p + 6] | d[p + 7] << 8
            f = d[p + 8]
            p += 9
            ct = gct
            if f & 0x80:
                n = 3 << ((f & 7) + 1)
                ct = d[p:p + n]
                p += n
            min_size = d[p]
            p += 1
            data = bytearray()
            while d[p]:
                data += d[p + 1:p + 1 + d[p]]
                p += d[p] + 1
            p += 1
            idx = _lzw(bytes(data), min_size, w * h)
            rows = list(range(h))
            if f & 0x40:  # interlaced
                rows = list(range(0, h, 8)) + list(range(4, h, 8)) + list(range(2, h, 4)) + list(range(1, h, 2))
            saved = canvas[:] if disposal == 3 else None
            for i, ry in enumerate(rows):
                cy = y + ry
                if cy >= H:
                    continue
                base = i * w
                for rx in range(w):
                    k = base + rx
                    if k >= len(idx):
                        break
                    c = idx[k]
                    if c == trans or x + rx >= W:
                        continue
                    canvas[cy * W + x + rx] = (ct[c * 3], ct[c * 3 + 1], ct[c * 3 + 2])
            frames.append((canvas[:], delay / 1000))
            if disposal == 2:
                for ry in range(y, min(y + h, H)):
                    for rx in range(x, min(x + w, W)):
                        canvas[ry * W + rx] = None
            elif disposal == 3 and saved is not None:
                canvas = saved
            delay, trans, disposal = 100, None, 0
        elif b == 0x3B:
            break
        else:
            break
    return W, H, frames


# ---------- rendering ----------

DIGITS = {
    "0": ["███", "█ █", "█ █", "█ █", "███"],
    "1": [" █ ", "██ ", " █ ", " █ ", "███"],
    "2": ["███", "  █", "███", "█  ", "███"],
    "3": ["███", "  █", "███", "  █", "███"],
    "4": ["█ █", "█ █", "███", "  █", "  █"],
    "5": ["███", "█  ", "███", "  █", "███"],
    "6": ["███", "█  ", "███", "█ █", "███"],
    "7": ["███", "  █", "  █", "  █", "  █"],
    "8": ["███", "█ █", "███", "█ █", "███"],
    "9": ["███", "█ █", "███", "  █", "███"],
    ":": ["   ", " █ ", "   ", " █ ", "   "],
}


def fg(r, g, b):
    return f"\033[38;2;{r};{g};{b}m"


def bgc(r, g, b):
    return f"\033[48;2;{r};{g};{b}m"


def image_cells(pixels, W, H, cols, rows):
    """Scale a frame to fit cols x (rows*2) pixels with area averaging.
    Returns (width, grid) where grid[row][col] = (char, fg, bg); colors are (r,g,b) or None."""
    scale = min(cols / W, (rows * 2) / H)
    ow, oh = max(1, int(W * scale)), max(2, int(H * scale) // 2 * 2)

    def bounds(t, n):
        a = int(t / scale)
        return min(a, n - 1), min(n, max(a + 1, int((t + 1) / scale)))

    xb = [bounds(tx, W) for tx in range(ow)]
    yb = [bounds(ty, H) for ty in range(oh)]

    def sample(tx, ty):
        x0, x1 = xb[tx]
        y0, y1 = yb[ty]
        r = g = b = n = tot = 0
        for yy in range(y0, y1):
            row = yy * W
            for c in pixels[row + x0:row + x1]:
                tot += 1
                if c:
                    r += c[0]; g += c[1]; b += c[2]; n += 1
        if n * 2 < tot:
            return None
        return (r // n, g // n, b // n)

    grid = []
    for ty in range(0, oh, 2):
        row = []
        for tx in range(ow):
            top, bot = sample(tx, ty), sample(tx, ty + 1)
            if top is None and bot is None:
                row.append(BLANK)
            elif bot is None:
                row.append(("▀", top, None))
            elif top is None:
                row.append(("▄", bot, None))
            elif top == bot:
                row.append((" ", None, top))  # background fills the whole cell: no gaps between rows
            else:
                row.append(("▀", top, bot))
        grid.append(row)
    return ow, grid


BLANK = (" ", None, None)
GREY = (140, 140, 140)


def clock_cells(t):
    """Big rainbow HH:MM:SS (5 rows) + blank row + date row, as cell rows (unpadded)."""
    txt = time.strftime("%H:%M:%S")
    rows = []
    for r in range(5):
        line = "  ".join(DIGITS[c][r] for c in txt)
        row = []
        for i, ch in enumerate(line):
            if ch == " ":
                row.append(BLANK)
            else:
                cr, cg, cb = colorsys.hsv_to_rgb((t * 0.3 + (i + r) * 0.03) % 1, 0.85, 1)
                row.append((" ", None, (int(cr * 255), int(cg * 255), int(cb * 255))))
        rows.append(row)
    rows.append([])
    rows.append([(ch, GREY, None) for ch in time.strftime("%A, %d %B %Y")])
    return rows


def render_clock(cols, t):
    """String version, used by the iTerm2 mode."""
    out = []
    for row in clock_cells(t):
        pad = " " * max(0, (cols - len(row)) // 2)
        s, cur = [pad], None
        for ch, f, b in row:
            if (f, b) != cur:
                s.append(sgr(f, b))
                cur = (f, b)
            s.append(ch)
        out.append("".join(s) + "\033[0m")
    return out


def sgr(f, b):
    return "\033[%s;%sm" % ("38;2;%d;%d;%d" % f if f else "39", "48;2;%d;%d;%d" % b if b else "49")


def encode_diff(prev, cur, cols):
    """Escape codes that turn screen `prev` into `cur` (lists of rows of cells),
    touching only cells that changed. prev=None redraws everything."""
    out = []
    state = None  # (fg, bg) currently set in the terminal
    for y, row in enumerate(cur):
        old = prev[y] if prev is not None else None
        if old == row:
            continue
        x, n = 0, len(row)
        while x < n:
            if old is not None and old[x] == row[x]:
                x += 1
                continue
            # start of a changed run; extend it, absorbing short unchanged gaps
            end, gap = x, 0
            j = x
            while j < n:
                if old is not None and old[j] == row[j]:
                    gap += 1
                    if gap > 6:
                        break
                else:
                    gap = 0
                    end = j
                j += 1
            out.append("\033[%d;%dH" % (y + 1, x + 1))
            for ch, f, b in row[x:end + 1]:
                if ch == " ":
                    f = state[0] if state else None  # fg doesn't matter for a space
                if (f, b) != state:
                    out.append(sgr(f, b))
                    state = (f, b)
                out.append(ch)
            x = end + 1
    return "".join(out)


def play_iterm(path, W, H):
    """iTerm2: send the GIF once with its inline image protocol (iTerm2 animates it
    itself), then only redraw the clock underneath."""
    data = base64.b64encode(open(path, "rb").read()).decode()
    out = sys.stdout.buffer
    out.write(b"\033[?25l")
    start = time.monotonic()
    last_size = None
    try:
        while True:
            cols, rows = shutil.get_terminal_size((80, 30))
            cols, rows = cols or 80, rows or 30
            img_rows = max(4, rows - 10)
            if (cols, rows) != last_size:
                last_size = (cols, rows)
                img_cols = min(cols, round(img_rows * 2 * W / H))  # cells are ~2x taller than wide
                if img_cols == cols:
                    img_rows = max(2, round(cols * H / W / 2))
                top = max(0, (rows - (img_rows + 8)) // 2)
                out.write(b"\033[2J\033[3J")
                out.write(f"\033[{top + 1};{(cols - img_cols) // 2 + 1}H".encode())
                out.write(f"\033]1337;File=inline=1;width={img_cols};height={img_rows};"
                          f"preserveAspectRatio=1:{data}\a".encode())
                clock_row = top + img_rows + 2
            lines = render_clock(cols, time.monotonic() - start)
            buf = "".join(f"\033[{clock_row + i};1H\033[2K" + l for i, l in enumerate(lines))
            out.write(buf.encode())
            out.flush()
            time.sleep(0.05)
    except KeyboardInterrupt:
        pass
    finally:
        out.write(b"\033[0m\033[?25h\033[2J\033[3J\033[H")
        out.flush()


def main():
    args = sys.argv[1:]
    force_blocks = "--blocks" in args
    power = "full" if "--full" in args else "balanced" if "--balanced" in args else "auto"
    args = [a for a in args if a not in ("--blocks", "--full", "--balanced")]
    path = os.path.expanduser(args[0] if args else "~/Downloads/RainbowPls.gif")
    if not os.path.isfile(path):
        sys.exit(f"Couldn't find {path}\nPass the GIF's path: rainbowpls /path/to/file.gif")
    W, H, frames = load_gif(path)
    if not frames:
        sys.exit("No frames found in that GIF.")
    if not force_blocks and os.environ.get("TERM_PROGRAM") == "iTerm.app":
        return play_iterm(path, W, H)

    fd = sys.stdout.fileno()

    def write(text):
        data = text.encode()
        while data:
            data = data[os.write(fd, data):]

    # frame timing: pick the frame by elapsed time, so any frame rate keeps the GIF's speed
    delays = [max(0.02, f[1]) for f in frames]
    ends = []
    acc = 0.0
    for dl in delays:
        acc += dl
        ends.append(acc)
    total = acc

    def on_battery():
        try:
            return "Battery Power" in subprocess.run(
                ["pmset", "-g", "ps"], capture_output=True, text=True, timeout=2).stdout
        except Exception:
            return False

    balanced = power == "balanced" or (power == "auto" and on_battery())
    last_power_check = time.monotonic()

    write("\033[?25l\033[?7l\033[2J")  # hide cursor, no line wrap, clear
    start = time.monotonic()
    next_t = start
    size = None
    screen = None
    try:
        while True:
            cols, rows = shutil.get_terminal_size((80, 30))
            cols, rows = cols or 80, rows or 30
            if (cols, rows) != size:
                size = (cols, rows)
                img_rows = max(4, rows - 9)
                write("\033[0m\033[2J\033[H Loading...")
                imgs = [image_cells(f[0], W, H, cols, img_rows) for f in frames]  # pre-render all frames
                img_w = imgs[0][0]
                img_h = len(imgs[0][1])
                top = max(0, (rows - (img_h + 8)) // 2)
                left = (cols - img_w) // 2
                screen = None  # force a full redraw

            now = time.monotonic()
            if power == "auto" and now - last_power_check > 20:
                balanced = on_battery()
                last_power_check = now
            el = now - start
            fi = min(len(frames) - 1, bisect.bisect_right(ends, el % total))
            clock_t = float(int(el)) if balanced else el  # balanced: colors move once a second

            new = [[BLANK] * cols for _ in range(rows)]
            for y, row in enumerate(imgs[fi][1]):
                if top + y < rows:
                    new[top + y][left:left + len(row)] = row
            for y, row in enumerate(clock_cells(clock_t)):
                yy = top + img_h + 1 + y
                if yy < rows and row:
                    x0 = max(0, (cols - len(row)) // 2)
                    new[yy][x0:x0 + len(row)] = row[:cols - x0]
            for r in range(rows):  # keep every row exactly `cols` wide
                del new[r][cols:]

            body = encode_diff(screen, new, cols)
            if screen is None:
                body = "\033[0m\033[2J" + body
            if body:
                # synchronized update: the terminal shows the whole frame at once
                write("\033[?2026h" + body + "\033[?2026l")
            screen = new

            if balanced:
                next_t += 0.1  # 10 frames a second
            else:
                next_t = start + (el - el % total) + ends[fi]  # when the current GIF frame ends
            now = time.monotonic()
            if next_t < now - 0.5:  # fell far behind (e.g. window resize): resync
                next_t = now
            time.sleep(max(0.005, next_t - now))
    except KeyboardInterrupt:
        pass
    finally:
        sys.stdout.buffer.write(b"\033[0m\033[?2026l\033[?7h\033[?25h\033[2J\033[H")
        sys.stdout.buffer.flush()


if __name__ == "__main__":
    main()
