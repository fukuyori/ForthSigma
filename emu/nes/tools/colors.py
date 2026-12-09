"""Makes emu/nes/colors.fs: the 64 colors of the NES as a TV shows them, from the voltages of the video signal.
python3 emu/nes/tools/colors.py > emu/nes/colors.fs"""
import math
LOW, HIGH = (.350, .518, .962, 1.550), (1.094, 1.506, 1.962, 1.962) # volts for the four brightness levels
BLACK, WHITE, TINT, SATURATION, GAMMA = .518, 1.962, 3.9, 1.7, 2.2/1.8
def color(n):
    hue, level = n & 15, n >> 4
    if hue > 13: level = 1
    low, high = LOW[level], HIGH[level]
    if hue == 0: low = high
    if hue > 12: high = low
    y = i = q = 0
    for p in range(12): # twelve steps of one period of the color carrier
        s = ((high if (hue + p) % 12 < 6 else low) - BLACK)/(WHITE - BLACK)/12
        y += s; i += s*math.cos(math.pi/6*(p + TINT))*SATURATION; q += s*math.sin(math.pi/6*(p + TINT))*SATURATION
    byte = lambda v: round(255*min(1, max(0, v)**GAMMA))
    return byte(y + .946882*i + .623557*q) << 16 | byte(y - .274788*i - .635691*q) << 8 | byte(y - 1.108545*i + 1.709007*q)
if __name__ == '__main__':
    print('\\ The 64 colors of the NES as red, green and blue. Made by emu/nes/tools/colors.py.\nCREATE NES-RGB')
    for row in range(8): print(' '+' '.join(f'${color(row*8 + k):06X} ,' for k in range(8)))
