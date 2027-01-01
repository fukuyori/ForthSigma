\ A Tk window that opens in fullscreen shows its first image as large as fits the screen
\ (tque 4698). Opens a fullscreen window for a second; needs a screen and Tk.
\   sigma tests/scripts/check-tk-fullscreen.fs
\ Tk tells the rectangle in its own units, as WINDOW-PIXELS is 0 0 with Tk on macOS.
REQUIRE-GRAPHICS ALSO GRAPHICS DECIMAL
: CHECK ( -- )
   DISPLAY-TK  200 120 GFX-INIT  400 300 WINDOW-SIZE  TRUE FULLSCREEN SHOW  1000 MS
   ." left top width height of the image, width height of the window: "
   S" sigma_view_rect" TCL-EVAL TYPE CR
   \ Whole factors only: one more would not fit.
   S" lassign [sigma_view_rect] l t w h cw ch; expr {$w > 0 && $w <= $cw && $h <= $ch && ($w + 200 > $cw || $h + 120 > $ch)}"
   TCL-EVAL S" 1" COMPARE 0= IF ." TK-FULLSCREEN PASS" ELSE ." TK-FULLSCREEN FAIL" THEN CR ;
CHECK BYE
