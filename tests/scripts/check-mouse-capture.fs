\ Check by hand of MOUSE-CAPTURE in Sigma's own window (Issue #15).
\ Run from the repository root, after `zig build`:
\   zig-out/bin/sigma tests/scripts/check-mouse-capture.fs
\ Click in the window: it takes the mouse, whose cursor goes. Then:
\   move          the cross follows and stops at the edges of the image; the way moved goes
\                 on being counted there (P prints it)
\   buttons       each press and release is printed with the way moved up to it
\   Alt+Tab       (macOS: Command+Tab) lets the mouse go, with "capture 0", and a held button is released;
\                 coming back does not take it again
\   R  let the mouse go    X  end with an error (the cursor comes back)    Q  quit
\   P  print the way moved. F5, F6 and F7 are P, R and X also while an input method takes
\      the letters (a Mac's own keyboard may want Fn with them); Q needs it off.
\ verify-windows-mouse-capture.py, verify-macos-mouse-capture.py and
\ verify-linux-mouse-capture.py run the same program with moves made by a program.

REQUIRE-GRAPHICS ALSO GRAPHICS
DECIMAL

VARIABLE CROSS-X   VARIABLE CROSS-Y
VARIABLE WAY-X     VARIABLE WAY-Y
VARIABLE LAST-CAPTURE   0 LAST-CAPTURE !

: MOVE-CROSS ( dx dy -- )
   DUP WAY-Y +!  CROSS-Y @ + 0 MAX GFX-HEIGHT 1- MIN CROSS-Y !
   DUP WAY-X +!  CROSS-X @ + 0 MAX GFX-WIDTH 1- MIN CROSS-X ! ;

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
      DUP [CHAR] r = OVER K-F6 = OR IF FALSE MOUSE-CAPTURE THEN
      DUP [CHAR] p = OVER K-F5 = OR IF REPORT THEN
      DUP [CHAR] x = SWAP K-F7 = OR IF 1 THROW THEN
      PICTURE 10 FRAME
   AGAIN ;

[DEFINED] CAPTURE-BY-PROGRAM [IF] [ELSE] CHECK-CAPTURE CR ." done" CR BYE [THEN]
