# Saving PNG files with alpha (1309)

English · [日本語](PNG_ALPHA_SAVE.ja.md) · [Index](README.md)

This document records implementation and validation details. User instructions appear in the English and Japanese editions of GRAPHICS_AND_SOUND and the complete word reference.

Implemented on 2026-11-23 at the user's additional request. SAVE-PNG continues to write RGB. Two new words support alpha.

| Word | Stack | Behavior |
| --- | --- | --- |
| SAVE-PNG-ALPHA | ( c-addr u -- ) | Saves the current drawing target as an RGBA8 PNG. Uses THROW for file errors. |
| GFX-SAVE-PNG-ALPHA | ( c-addr u -- ior ) | Primitive that performs the same save and returns ior. |

Select the drawing target with DRAW-TO. The writer saves the entire image regardless of CLIP! and preserves the original RGB even for pixels with alpha 0.
It writes straight RGBA8 (PNG color type 6) without premultiplication or compositing against a background.
When the screen is the drawing target, every pixel has alpha 255.
DISPLAY-COLORS and DITHER have no effect on the saved colors.

The existing streaming PNG writer now selects RGB or RGBA at compile time. RGB and Tk keep their original row buffers.
Only RGBA output uses a row buffer of 4 bytes per pixel. This requires no additional full-image allocation or external library.
The writer still uses filter 0, no interlacing and stored deflate blocks. Both paths share the same handling order for open, write and close errors.
The words remain available with `-Dfiles=false` and are absent with `-Dgraphics=false`.

```forth
REQUIRE-GRAPHICS ALSO GRAPHICS
2 2 NEW-IMAGE DRAW-TO
$336699 GFX-CLS 128 GFX-ALPHA-CLS
S" translucent.png" SAVE-PNG-ALPHA
```

The example creates a 2×2 translucent blue image. Use `SCREEN DRAW-TO` to return to the opaque screen.
To preserve alpha when loading, set `TRUE IMAGE-KEEP-ALPHA` before LOAD-IMAGE.

## Validation

[Default build results and executable SHA-256](../measurements/2026-11-23-png-alpha-save.json).

```powershell
zig build test --summary all
zig build -Doptimize=ReleaseFast
python tests/scripts/verify-png-alpha-save.py --output docs/measurements/2026-11-23-png-alpha-save.json
```

The default tests had 1373 passes and 25 skips. Additional regressions covered alpha values 0/1/128/255, preservation of transparent magenta's RGB values,
independence from CLIP! and display color settings, agreement between the public word and primitive, screen opacity and the order of open/write/close errors.
Independent decoding with Python's CRC32 and zlib routines verified every RGBA pixel against expected values for 1×1, 3×2, 64×255, 128×128 and 16384×1 images.
The 64×255 case has exactly 65,535 raw bytes in 1 block. The 128×128 and 16384×1 cases span blocks. Every pixel's color and alpha also matched after reloading in Sigma.
Saving the same images with SAVE-PNG produced color type 2, containing only RGB.

Adding builtins changes the saved dictionary ABI. Rebuild applications and images saved with earlier versions.
Task 1309 as a whole remains open. The decisions on interpolation during enlargement and the need for alpha-aware drawing words remain separate from this addition to PNG output.


All 5 dimensions also passed with the `-Dfiles=false` ReleaseFast executable.
See the [results with files disabled](../measurements/2026-11-23-png-alpha-save-no-files.json).
The `-Dgraphics=false` tests had 1201 passes and 193 skips. Checks of every word in the live dictionary, 35 EKEYS values, 28 documentation examples and 426 standalone examples passed. The documentation check reported 0 findings.

The [original Claude Code review](../reviews/2026-11-23-png-alpha-claude-review.md) had no High or Medium findings.
See the [response record](../reviews/2026-11-23-png-alpha-response.md).
