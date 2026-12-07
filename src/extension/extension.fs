\ Public extension vocabulary. Builtins are registered before this source runs.
\ Further extension libraries belong here; no audio/graphics vocabulary is required.

1 CONSTANT TERM-ALT-SCREEN
2 CONSTANT TERM-PASTE
4 CONSTANT TERM-HIDE-CURSOR
8 CONSTANT TERM-MOUSE

2147483682 CONSTANT K-MOUSE
2147483683 CONSTANT K-PASTE-BEGIN
2147483684 CONSTANT K-PASTE-END

\ The results of the ZIP words; INFLATE gives ZIP-E-DATA too (words_compress.zig).
-320 CONSTANT ZIP-E-FORMAT
-321 CONSTANT ZIP-E-UNSUPPORTED
-322 CONSTANT ZIP-E-DATA
-323 CONSTANT ZIP-E-LIMIT
-324 CONSTANT ZIP-E-NAME
