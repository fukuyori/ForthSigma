\ A Tk window that opens in fullscreen shows its first image as large as fits the screen
\ (tque 4698). Opens a fullscreen window for a second; needs a screen and Tk.
\   sigma tests/scripts/check-tk-fullscreen.fs
REQUIRE-GRAPHICS ALSO GRAPHICS DECIMAL
VARIABLE PW  VARIABLE PH  VARIABLE RW  VARIABLE RH
: CHECK ( -- )
   DISPLAY-TK  200 120 GFX-INIT  400 300 WINDOW-SIZE  TRUE FULLSCREEN SHOW  1000 MS
   WINDOW-PIXELS PH ! PW !  WINDOW-IMAGE-RECT RH ! RW ! 2DROP
   ." window " PW @ . PH @ . ." image " RW @ . RH @ . CR
   \ Whole factors only: one more would not fit, in Tk's units of up to 3 pixels.
   PW @ 0>  RW @ 600 + PW @ >  RH @ 360 + PH @ > OR  AND
   IF ." TK-FULLSCREEN PASS" ELSE ." TK-FULLSCREEN FAIL" THEN CR ;
CHECK BYE
