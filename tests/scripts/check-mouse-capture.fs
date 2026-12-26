\ Check by hand of MOUSE-CAPTURE in Sigma's own window on Windows (Issue #15).
\ Run from the repository root, after `zig build`:
\   zig-out/bin/sigma tests/scripts/check-mouse-capture.fs
\ Click in the window: it takes the mouse, whose cursor goes. Then:
\   move          the cross follows, also when moved one way for long: it comes in again
\                 at the other side, and never stops at an edge of the window
\   buttons       each press and release is printed with the way moved up to it
\   Alt+Tab       lets the mouse go, with "capture 0", and a held button is released;
\                 coming back does not take it again
\   R  let the mouse go    X  end with an error (the cursor comes back)    Q  quit
\ verify-windows-mouse-capture.py runs the same program with moves made by a program.

REQUIRE-GRAPHICS ALSO GRAPHICS
DECIMAL

VARIABLE CROSS-X   VARIABLE CROSS-Y
VARIABLE WAY-X     VARIABLE WAY-Y
VARIABLE LAST-CAPTURE   0 LAST-CAPTURE !

: MOVE-CROSS ( dx dy -- )
   DUP WAY-Y +!  CROSS-Y @ + GFX-HEIGHT MOD CROSS-Y !
   DUP WAY-X +!  CROSS-X @ + GFX-WIDTH MOD CROSS-X ! ;

: PICTURE ( -- )
   CLS 255 255 0 COLOR
   0 0 GFX-WIDTH GFX-HEIGHT RECT
   CROSS-X @ 5 - CROSS-Y @ CROSS-X @ 5 + CROSS-Y @ LINE
   CROSS-X @ CROSS-Y @ 5 - CROSS-X @ CROSS-Y @ 5 + LINE ;

: TELL ( -- )
   MOUSE-CAPTURE? DUP LAST-CAPTURE @ <> IF
      DUP LAST-CAPTURE !  DUP 0<> 1 AND ." capture " . CR
   THEN DROP ;

\ The way before each event first, then the event; a press takes the mouse.
: EVENTS ( -- )
   BEGIN MOUSE-EVENT WHILE
      MOUSE-EVENT-DELTA MOVE-CROSS
      ." event way " WAY-X @ . WAY-Y @ . ." kind " DUP . ." button " SWAP . ." y " SWAP . ." x " SWAP . CR
      1 = MOUSE-CAPTURE? 0= AND IF TRUE MOUSE-CAPTURE TELL THEN
   REPEAT
   MOUSE-DELTA MOVE-CROSS ;

: REPORT ( -- )
   ." way " WAY-X @ . WAY-Y @ . ." mouse " MOUSE DROP SWAP . . CR
   0 WAY-X ! 0 WAY-Y ! ;

: CHECK-CAPTURE ( -- )
   320 200 GFX-INIT 160 CROSS-X ! 100 CROSS-Y ! DISPLAY-WINDOW
   BEGIN
      EVENTS TELL
      INKEY
      DUP [CHAR] q = IF DROP EXIT THEN
      DUP [CHAR] r = IF FALSE MOUSE-CAPTURE THEN
      DUP [CHAR] p = IF REPORT THEN
      [CHAR] x = IF 1 THROW THEN
      PICTURE 10 FRAME
   AGAIN ;

[DEFINED] CAPTURE-BY-PROGRAM [IF] [ELSE] CHECK-CAPTURE CR ." done" CR BYE [THEN]
