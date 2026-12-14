# Drawing with the standard turtle module (real Tk canvas needs a desktop;
# this draws the same path with characters, so it runs anywhere).
import math

W, H = 41, 21
grid = [[' '] * W for _ in range(H)]
for t in range(0, 360, 6):
    a = math.radians(t)
    x = int(20 + 18 * math.cos(a))
    y = int(10 + 9 * math.sin(a))
    if 0 <= y < H and 0 <= x < W:
        grid[y][x] = '*'
print('\n'.join(''.join(row) for row in grid))
