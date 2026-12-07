\ 1696: games in ZIP files, made here with the ZIP words: .work/arduboy/tests/arc.v1.arduboy.
REQUIRE-EXTENSION ALSO EXTENSION
VARIABLE AB@TEST-ARC-ZIP CREATE AB@TEST-ARC-ROM 32768 ALLOT CREATE AB@TEST-ARC-HEX 2048 ALLOT VARIABLE AB@TEST-ARC-HEX-N
: AB@TEST-ARC$ S" .work/arduboy/tests/arc.v1.arduboy" ;
: AB@TEST-ARC-EEP S" .work/arduboy/tests/arc.v1.eep" ;
: AB@TEST-ARC-FXS S" .work/arduboy/tests/arc.v1.fxs" ;
: AB@TEST-ARC-NEW AB@TEST-ARC$ ZIP-CREATE THROW AB@TEST-ARC-ZIP ! ;
: AB@TEST-ARC-ADD ( addr u name u -- ) AB@TEST-ARC-ZIP @ ZIP-ADD THROW ;
: AB@TEST-ARC-DONE AB@TEST-ARC-ZIP @ ZIP-CLOSE THROW ;
: AB@TEST-ARC-GAME ( name u -- ) AB@TEST-ARC-HEX AB@TEST-ARC-HEX-N @ 2SWAP AB@TEST-ARC-ADD ;
: AB@TEST-ARC-INFO ( addr u -- ) S" info.json" AB@TEST-ARC-ADD ;
: AB@TEST-ARC-FILLED { byte size a n -- } AB@TEST-SAVE-BUF size byte FILL AB@TEST-SAVE-BUF size a n AB@TEST-ARC-ADD ;
: AB@TEST-ARC-GO AB@TEST-ARC$ AB@PLAY-LOAD ;
: AB@TEST-ARC-ROM? AB@STATE-FLASH 32768 AB@TEST-ARC-ROM 32768 COMPARE 0 AB@TEST-EQ AB@ARC-ZIP @ 0 AB@TEST-EQ AB@LOAD-TEXT @ 0 AB@TEST-EQ ;
: AB@TEST-ARC-CHOSEN ( a n i -- ) AB@ARC-NAME$ COMPARE 0 AB@TEST-EQ ;
\ Loads and expects one diagnostic with the text; the game from before stays.
: AB@TEST-ARC-TRY ( -- code ) AB@TEST-ARC$ ['] AB-LOAD CATCH DUP IF NIP NIP THEN ;
: AB@TEST-ARC-BAD { a n | out size -- }
 S" .work/arduboy/tests/sum.hex" AB-LOAD
 ['] AB@TEST-ARC-TRY >STRING-EXECUTE TO size TO out -4301 AB@TEST-EQ
 out size S" ARDUBOY error phase=loader code=-4301" SEARCH NIP NIP TRUE AB@TEST-EQ out size a n SEARCH NIP NIP TRUE AB@TEST-EQ
 out 1+ size 1- S" ARDUBOY error" SEARCH NIP NIP FALSE AB@TEST-EQ out FREE THROW AB@TEST-ARC-ROM?
 AB@LOAD-NAME AB@LOAD-NAME-N @ S" .work/arduboy/tests/sum.hex" COMPARE 0 AB@TEST-EQ ;
: AB@TEST-ARC-BAD-INFO ( json u a n -- ) 2>R AB@TEST-ARC-NEW S" a.hex" AB@TEST-ARC-GAME AB@TEST-ARC-INFO AB@TEST-ARC-DONE 2R> AB@TEST-ARC-BAD ;
: AB@TEST-ARC-START
 AB@TEST-ARC-EEP DELETE-FILE DROP AB@TEST-ARC-FXS DELETE-FILE DROP
 S" .work/arduboy/tests/sum.hex" AB@TEST-SAVE-GET DUP AB@TEST-ARC-HEX-N ! AB@TEST-SAVE-BUF AB@TEST-ARC-HEX ROT MOVE
 S" .work/arduboy/tests/sum.hex" AB-LOAD AB@STATE-FLASH AB@TEST-ARC-ROM 32768 MOVE ;

: AB@TEST-ARC-PLAIN
 AB@TEST-ARC-START AB@TEST-ARC-NEW S" note" S" a/readme.txt" AB@TEST-ARC-ADD S" x" S" __MACOSX/a/._Game.HEX" AB@TEST-ARC-ADD
 S" a/Game.HEX" AB@TEST-ARC-GAME AB@TEST-ARC-DONE
 S" .work/arduboy/tests/lowercase.hex" AB-LOAD AB@TEST-ARC-GO AB@TEST-ARC-ROM? AB@FX-MEM @ 0 AB@TEST-EQ
 S" a/Game.HEX" 0 AB@TEST-ARC-CHOSEN
 \ The save goes beside the ZIP; a ZIP runs headless too.
 90 5 AB-EEPROM! AB-SAVE-EEPROM 90 255 AB@TEST-ARC-EEP AB@TEST-SAVE-IS
 AB@TEST-ARC-GO 5 AB-EEPROM@ 90 AB@TEST-EQ AB@TEST-ARC-EEP DELETE-FILE THROW
 AB@TEST-ARC$ 43 AB-HEADLESS 43 AB@TEST-EQ 17 AB-REG@ 55 AB@TEST-EQ ;
' AB@TEST-ARC-PLAIN S" 1696 ZIP with one HEX file" AB@TEST-GROUP

CREATE AB@TEST-ARC-JSON-BUF 1024 ALLOT VARIABLE AB@TEST-ARC-JSON-N \ a literal holds 255 characters at most
: AB@TEST-ARC-JSON+ ( addr u -- ) AB@TEST-ARC-JSON-BUF AB@TEST-ARC-JSON-N AB@SAVE-SUFFIX ;
: AB@TEST-ARC-JSON
 AB@TEST-ARC-START AB@TEST-ARC-NEW S" bad" S" mini.hex" AB@TEST-ARC-ADD S" bad" S" b.hex" AB@TEST-ARC-ADD S\" \xE3\x81\x82\".hex" AB@TEST-ARC-GAME
 \ BOM, other values and nesting, escapes, a surrogate pair, a comma before the end, "binaries" inside something else.
 0 AB@TEST-ARC-JSON-N ! S\" \xEF\xBB\xBF{\r\n\t\"schemaVersion\" : 4, \"title\":\"a \\\"q\\\" \\\\ \\/ \\n \\uD83D\\uDE00 ]}\", \"n\":[-1.5e+3,true,null,[],{}],\"x\":{\"binaries\":[{\"filename\":\"b.hex\"}]}," AB@TEST-ARC-JSON+
 S\" \"binaries\":[{\"device\":\"ArduboyMini\",\"filename\":\"mini.hex\"},{\"filename\":\"\\u3042\\u0022.hex\",\"device\":\"arduboy\",\"more\":[1,{\"filename\":\"b.hex\"}]}," AB@TEST-ARC-JSON+
 S\" {\"device\":\"ArduboyFX\",\"filename\":\"b.hex\"},],}" AB@TEST-ARC-JSON+
 AB@TEST-ARC-JSON-BUF AB@TEST-ARC-JSON-N @ AB@TEST-ARC-INFO AB@TEST-ARC-DONE AB@TEST-ARC-GO AB@TEST-ARC-ROM? S\" \xE3\x81\x82\".hex" 0 AB@TEST-ARC-CHOSEN
 \ null is as if absent; a raw line end in a text and text after the end do no harm.
 AB@TEST-ARC-NEW S" a.hex" AB@TEST-ARC-GAME S" bad" S" b.hex" AB@TEST-ARC-ADD
 S\" {\"t\":\"x\ny\",\"binaries\":[{\"filename\":\"a.hex\",\"flashdata\":null}]}\n;" AB@TEST-ARC-INFO AB@TEST-ARC-DONE
 AB@TEST-ARC-GO AB@TEST-ARC-ROM? AB@FX-MEM @ 0 AB@TEST-EQ
 \ No binaries: as without info.json.
 AB@TEST-ARC-NEW S" a.hex" AB@TEST-ARC-GAME S\" {\"binaries\":[]}" AB@TEST-ARC-INFO AB@TEST-ARC-DONE AB@TEST-ARC-GO AB@TEST-ARC-ROM? ;
' AB@TEST-ARC-JSON S" 1696 .arduboy package: info.json chooses the program" AB@TEST-GROUP

: AB@TEST-ARC-AT ( address -- byte ) AB@FX-MEM @ + C@ ;
: AB@TEST-ARC-FX
 AB@TEST-ARC-START AB@TEST-ARC-NEW S" g.hex" AB@TEST-ARC-GAME 3 300 S" d.bin" AB@TEST-ARC-FILLED 4 10 S" s.bin" AB@TEST-ARC-FILLED
 S\" {\"binaries\":[{\"device\":\"ArduboyFX\",\"filename\":\"g.hex\",\"flashdata\":\"d.bin\",\"flashsave\":\"s.bin\"}]}" AB@TEST-ARC-INFO AB@TEST-ARC-DONE
 \ Beside the ZIP, a data file of the same name is not used.
 9 300 S" .work/arduboy/tests/arc.v1.bin" AB@TEST-SAVE-FILE AB@TEST-ARC-GO S" .work/arduboy/tests/arc.v1.bin" DELETE-FILE THROW
 AB@ARC-ZIP @ 0 AB@TEST-EQ 65520 24 AB@TEST-FXL-PAGE 65518 20 AB@TEST-FXL-PAGE
 16773120 AB@TEST-ARC-AT 4 AB@TEST-EQ 16773129 AB@TEST-ARC-AT 4 AB@TEST-EQ 16773130 AB@TEST-ARC-AT 255 AB@TEST-EQ
 16772608 AB@TEST-ARC-AT 3 AB@TEST-EQ 16772907 AB@TEST-ARC-AT 3 AB@TEST-EQ 16772908 AB@TEST-ARC-AT 255 AB@TEST-EQ
 \ A changed sector is saved beside the ZIP and comes back.
 77 AB@FX-MEM @ 16773120 + C! TRUE AB@FX-DIRTY 4095 + C! TRUE AB@FX-UNSAVED ! AB-SAVE-FX
 AB@TEST-ARC-GO 16773120 AB@TEST-ARC-AT 77 AB@TEST-EQ AB@TEST-ARC-FXS DELETE-FILE THROW
 \ Only a save: the data vector stays as it is.
 AB@TEST-ARC-NEW S" g.hex" AB@TEST-ARC-GAME 4 2048 S" s.bin" AB@TEST-ARC-FILLED
 S\" {\"binaries\":[{\"filename\":\"g.hex\",\"flashsave\":\"s.bin\"}]}" AB@TEST-ARC-INFO AB@TEST-ARC-DONE
 AB@TEST-ARC-GO 65520 24 AB@TEST-FXL-PAGE 20 AB@TEST-FXL-PLAIN 16773120 AB@TEST-ARC-AT 4 AB@TEST-EQ
 \ Without info.json: beside the HEX file in the ZIP.
 AB@TEST-ARC-NEW S" d/g.hex" AB@TEST-ARC-GAME 5 300 S" fxdata.bin" AB@TEST-ARC-FILLED AB@TEST-ARC-DONE AB@TEST-ARC-GO AB@FX-MEM @ 0 AB@TEST-EQ
 AB@TEST-ARC-NEW S" d/g.hex" AB@TEST-ARC-GAME 3 300 S" d/fxdata.bin" AB@TEST-ARC-FILLED 4 10 S" d/fxsave.bin" AB@TEST-ARC-FILLED AB@TEST-ARC-DONE
 AB@TEST-ARC-GO 65520 24 AB@TEST-FXL-PAGE 65518 20 AB@TEST-FXL-PAGE
 AB@TEST-ARC-NEW S" d/g.hex" AB@TEST-ARC-GAME 2 300 S" d/g-fx.bin" AB@TEST-ARC-FILLED 3 300 S" d/fxdata.bin" AB@TEST-ARC-FILLED
 4 10 S" d/fxsave.bin" AB@TEST-ARC-FILLED AB@TEST-ARC-DONE AB@TEST-ARC-GO 2 AB@TEST-FXL-FOUND
 AB@TEST-ARC-NEW S" d/g.hex" AB@TEST-ARC-GAME 1 300 S" d/g.bin" AB@TEST-ARC-FILLED 2 300 S" d/g-fx.bin" AB@TEST-ARC-FILLED AB@TEST-ARC-DONE AB@TEST-ARC-GO 1 AB@TEST-FXL-FOUND
 \ The next game has no chip, and a plain HEX file looks beside itself again.
 AB@TEST-ARC-NEW S" g.hex" AB@TEST-ARC-GAME AB@TEST-ARC-DONE AB@TEST-ARC-GO AB@FX-MEM @ 0 AB@TEST-EQ
 \ An empty data file.
 AB@TEST-ARC-NEW S" g.hex" AB@TEST-ARC-GAME 0 0 S" g.bin" AB@TEST-ARC-FILLED AB@TEST-ARC-DONE
 ['] AB@TEST-ARC-GO -4301 S" 1 byte to 16 MiB" AB@TEST-FXL-ERROR AB@ARC-ZIP @ 0 AB@TEST-EQ ;
' AB@TEST-ARC-FX S" 1696 FX data in a ZIP" AB@TEST-GROUP

: AB@TEST-ARC-REFUSED
 AB@TEST-ARC-START
 S" PK nothing" AB@TEST-ARC$ AB@TEST-SAVE-PUT S" not a ZIP file, or a damaged one" AB@TEST-ARC-BAD
 AB@TEST-ARC-NEW S" x" S" readme.txt" AB@TEST-ARC-ADD AB@TEST-ARC-DONE S" no HEX file" AB@TEST-ARC-BAD
 AB@TEST-ARC-NEW AB@TEST-ARC-DONE S" no HEX file" AB@TEST-ARC-BAD
 AB@TEST-ARC-NEW S" a.hex" AB@TEST-ARC-GAME S" b.hex" AB@TEST-ARC-GAME AB@TEST-ARC-DONE S" several HEX files" AB@TEST-ARC-BAD
 AB@TEST-ARC-NEW S" :00" S" a.hex" AB@TEST-ARC-ADD AB@TEST-ARC-DONE S" line=1" AB@TEST-ARC-BAD
 S\" {\"binaries\":[{\"device\":\"ArduboyMini\",\"filename\":\"a.hex\"}]}" S" no program for the Arduboy" AB@TEST-ARC-BAD-INFO
 S\" {\"binaries\":[{\"filename\":\"c.hex\"}]}" S" named in info.json is not in" AB@TEST-ARC-BAD-INFO
 S\" {\"binaries\":[{\"filename\":\"a.hex\",\"flashdata\":\"c.bin\"}]}" S" named in info.json is not in" AB@TEST-ARC-BAD-INFO
 S" " S" info.json in the ZIP file is not valid" AB@TEST-ARC-BAD-INFO
 S" []" S" is not valid" AB@TEST-ARC-BAD-INFO
 S\" {\"a\":" S" is not valid" AB@TEST-ARC-BAD-INFO
 S\" {\"a\":true false}" S" is not valid" AB@TEST-ARC-BAD-INFO
 S\" {\"binaries\":[{\"device\":1,\"filename\":\"a.hex\"}]}" S" is not valid" AB@TEST-ARC-BAD-INFO
 S\" {\"binaries\":[{\"filename\":\"a.hex\",\"flashdata\":[]}]}" S" is not valid" AB@TEST-ARC-BAD-INFO
 S\" {\"a\":\"b" S" is not valid" AB@TEST-ARC-BAD-INFO
 S\" {\"a\" 1}" S" is not valid" AB@TEST-ARC-BAD-INFO
 S\" {\"a\":1 \"b\":2}" S" is not valid" AB@TEST-ARC-BAD-INFO
 S\" {\"a\":\"\\x\"}" S" is not valid" AB@TEST-ARC-BAD-INFO
 S\" {\"a\":\"\\uD800\"}" S" is not valid" AB@TEST-ARC-BAD-INFO
 S\" {\"a\":\"\\uDC00\\uDC00\"}" S" is not valid" AB@TEST-ARC-BAD-INFO
 S\" {\"a\":[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[" S" is not valid" AB@TEST-ARC-BAD-INFO
 AB@TEST-ARC$ DELETE-FILE THROW FALSE AB@STATE-SAVE ! ;
' AB@TEST-ARC-REFUSED S" 1696 ZIP files that are refused keep the game from before" AB@TEST-GROUP
PREVIOUS
