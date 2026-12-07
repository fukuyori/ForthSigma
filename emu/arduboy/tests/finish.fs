\ Result line; exit status 1 after a failure.
DEPTH 0 AB@TEST-EQ
." passed " AB@TEST-PASSED @ . ." failed " AB@TEST-FAILED @ . ." skipped 0" CR
:NONAME AB@TEST-FAILED @ IF QUIT THEN ; EXECUTE
BYE
