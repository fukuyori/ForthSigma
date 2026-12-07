\ Original HEX bytes from tools/fixtures.py; generated here without Python.
\ Preserve malformed bytes, CRLF and exact size boundaries.
: AB@FIX-OPEN ( a n -- fid ) W/O CREATE-FILE THROW ;
: AB@FIX-WRITE ( a n fid -- ) WRITE-FILE THROW ;
CREATE AB@FIX-NEWLINES 4096 ALLOT
AB@FIX-NEWLINES 4096 10 FILL
: AB@FIX-LF { n fid -- }
 BEGIN n 0> WHILE n 4096 MIN { count -- }
 AB@FIX-NEWLINES count fid AB@FIX-WRITE n count - TO n REPEAT ;
: AB@FIX-MAKE ( -- )
 S" .work/arduboy/tests" 511 MKDIR-PARENTS DUP -529 = IF DROP ELSE THROW THEN
 S" .work/arduboy/tests/bad-after-eof.hex" AB@FIX-OPEN >R
 S\" :020000000000FE\x0A:00000001FF\x0A:020000000000FE" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-bare-cr.hex" AB@FIX-OPEN >R
 S\" :020000000000FE\x0A:00000001FF\x0D" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-bom.hex" AB@FIX-OPEN >R
 S\" \xEF\xBB\xBF:020000000000FE\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-boundary.hex" AB@FIX-OPEN >R
 S\" :02FFFF00000000\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-checksum.hex" AB@FIX-OPEN >R
 S\" :020000000000FF\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-colon.hex" AB@FIX-OPEN >R
 S\" 020000000000FE\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-comment.hex" AB@FIX-OPEN >R
 S\" :020000000000FE;comment\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-cr-inside.hex" AB@FIX-OPEN >R
 S\" :02\x0D0000000000FE\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-digit.hex" AB@FIX-OPEN >R
 S\" :02000000000GFE\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-duplicate.hex" AB@FIX-OPEN >R
 S\" :020000000000FE\x0A:020000000000FE\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-empty.hex" AB@FIX-OPEN >R
 S\" :00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-eof-address.hex" AB@FIX-OPEN >R
 S\" :020000000000FE\x0A:00000101FE" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-eof-count.hex" AB@FIX-OPEN >R
 S\" :020000000000FE\x0A:0100000100FE" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-inside-space.hex" AB@FIX-OPEN >R
 S\" :0200 00000000FE\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-large.hex" AB@FIX-OPEN >R
 1048577 R@ AB@FIX-LF
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-length.hex" AB@FIX-OPEN >R
 S\" :030000000000FC\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-linear-address.hex" AB@FIX-OPEN >R
 S\" :020001040000F9\x0A:020000000000FE\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-linear-count.hex" AB@FIX-OPEN >R
 S\" :0100000400FB\x0A:020000000000FE\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-linear-high.hex" AB@FIX-OPEN >R
 S\" :02000004FFFFFC\x0A:020000000000FE\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-longline.hex" AB@FIX-OPEN >R
 S\"  :00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" R@ AB@FIX-WRITE
 S\" 0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" R@ AB@FIX-WRITE
 S\" 0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" R@ AB@FIX-WRITE
 S\" 0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" R@ AB@FIX-WRITE
 S\" 0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" R@ AB@FIX-WRITE
 S\" 000000000000000000000000" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-no-eof-cut.hex" AB@FIX-OPEN >R
 S\" :020000000000FE\x0A:02000200000" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-no-eof-empty.hex" AB@FIX-OPEN >R
 1 R@ AB@FIX-LF
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/no-eof.hex" AB@FIX-OPEN >R
 S\" :020000001234B8\x0D\x0A:0200020056782E" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-odd.hex" AB@FIX-OPEN >R
 S\" :00000001F" R@ AB@FIX-WRITE
 1 R@ AB@FIX-LF
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-overlap.hex" AB@FIX-OPEN >R
 S\" :020000000000FE\x0A:0100010000FE\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-past-end.hex" AB@FIX-OPEN >R
 S\" :027FFF00000080\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-past-flash.hex" AB@FIX-OPEN >R
 S\" :01800000007F\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-segment-address.hex" AB@FIX-OPEN >R
 S\" :020001020000FB\x0A:020000000000FE\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-segment-count.hex" AB@FIX-OPEN >R
 S\" :0100000200FD\x0A:020000000000FE\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-segment-high.hex" AB@FIX-OPEN >R
 S\" :02000002FFFFFE\x0A:020000000000FE\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-start3-address.hex" AB@FIX-OPEN >R
 S\" :0400010300000000F8\x0A:020000000000FE\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-start3-count.hex" AB@FIX-OPEN >R
 S\" :020000030000FB\x0A:020000000000FE\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-start5-address.hex" AB@FIX-OPEN >R
 S\" :0400010500000000F6\x0A:020000000000FE\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-start5-count.hex" AB@FIX-OPEN >R
 S\" :020000050000F9\x0A:020000000000FE\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-two-eof.hex" AB@FIX-OPEN >R
 S\" :020000000000FE\x0A:00000001FF\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-unknown.hex" AB@FIX-OPEN >R
 S\" :00000006FA\x0A:020000000000FE\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/bad-zero-data.hex" AB@FIX-OPEN >R
 S\" :0000000000\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/extensions.hex" AB@FIX-OPEN >R
 S\" :020000020001FB\x0A:01000200AA53\x0A:020000040000FA\x0A:01000300BB41\x0A:0400000301020304EF\x0A:0400000505060708DD\x0A" R@ AB@FIX-WRITE
 S\" :00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/last.hex" AB@FIX-OPEN >R
 S\" :017FFF00423F\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/lowercase.hex" AB@FIX-OPEN >R
 S\" :03000000efcdab96\x0A:00000001ff" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/maxfile.hex" AB@FIX-OPEN >R
 S\" :020000000000FE\x0A:00000001FF" R@ AB@FIX-WRITE
 1048549 R@ AB@FIX-LF
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/maxrecord.hex" AB@FIX-OPEN >R
 S\" :FF000000000102030405060708090A0B0C0D0E0F101112131415161718191A1B1C1D1E1F202122232425262728292A2B2C2" R@ AB@FIX-WRITE
 S\" D2E2F303132333435363738393A3B3C3D3E3F404142434445464748494A4B4C4D4E4F505152535455565758595A5B5C5D5E5" R@ AB@FIX-WRITE
 S\" F606162636465666768696A6B6C6D6E6F707172737475767778797A7B7C7D7E7F808182838485868788898A8B8C8D8E8F909" R@ AB@FIX-WRITE
 S\" 192939495969798999A9B9C9D9E9FA0A1A2A3A4A5A6A7A8A9AAABACADAEAFB0B1B2B3B4B5B6B7B8B9BABBBCBDBEBFC0C1C2C" R@ AB@FIX-WRITE
 S\" 3C4C5C6C7C8C9CACBCCCDCECFD0D1D2D3D4D5D6D7D8D9DADBDCDDDEDFE0E1E2E3E4E5E6E7E8E9EAEBECEDEEEFF0F1F2F3F4F" R@ AB@FIX-WRITE
 S\" 5F6F7F8F9FAFBFCFDFE80\x0A:00000001FF" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/spaces.hex" AB@FIX-OPEN >R
 S\" \x09 \x0A \x09:0300010012345660\x09 \x0D\x0A :00000001FF \x0D\x0A\x09" R@ AB@FIX-WRITE
 R> CLOSE-FILE THROW
 S" .work/arduboy/tests/sum.hex" AB@FIX-OPEN >R
 S\" :100000000AE010E0100F0A95E9F710930003FFCF04\x0A:00000001FF" R@ AB@FIX-WRITE
 1 R@ AB@FIX-LF
 R> CLOSE-FILE THROW
;
AB@FIX-MAKE
: AB@TEST-HEX-ALL-BAD
 S" .work/arduboy/tests/bad-after-eof.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-bare-cr.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-bom.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-boundary.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-checksum.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-colon.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-comment.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-cr-inside.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-digit.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-duplicate.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-empty.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-eof-address.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-eof-count.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-inside-space.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-large.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-length.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-linear-address.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-linear-count.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-linear-high.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-longline.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-no-eof-cut.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-no-eof-empty.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-odd.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-overlap.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-past-end.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-past-flash.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-segment-address.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-segment-count.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-segment-high.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-start3-address.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-start3-count.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-start5-address.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-start5-count.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-two-eof.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-unknown.hex" AB@TEST-HEX-FAIL
 S" .work/arduboy/tests/bad-zero-data.hex" AB@TEST-HEX-FAIL
;
