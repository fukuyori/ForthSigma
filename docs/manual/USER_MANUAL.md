# FORTH/Σ Zig Port User Manual

Japanese version: [USER_MANUAL.ja.md](USER_MANUAL.ja.md). This English version is the primary one.

This document explains how to use the current Zig port. Features that appear in the book but are not in the current implementation are not included. For the organized FORTH/Σ specification, see the [specification](../spec/SPEC.md); for whether each word appears in the book, see the [compatibility list](../spec/COMPATIBILITY.md).

This version keeps the FORTH/Σ words but follows gforth for numbers and the basic words. A cell is 64 bits, the true value is -1, and floating-point numbers use their own stack. The differences from the 16-bit specification of the book are collected in [decisions and open items](../design/DECISIONS.md).

## Starting and input

Build and start it from the root of the repository as follows.

```powershell
zig build
.\zig-out\bin\sigma.exe
```

Building with `zig build -Dfloat=false` gives a smaller version without floating-point numbers (see the chapter [Floating-point numbers](#floating-point-numbers)). In the same way, `-Dfiles=false` leaves out the words that open, read, write, or include files (such as `INCLUDE`, `REQUIRE`, `OPEN-FILE`, `STDIN`, `SLURP-FILE`, and the `$...SLURP` words), `-Dhelp=false` leaves out `HELP` and `LICENSE`, `-Dtools=false` leaves out `SEE`, `LOCATE`, and `WHERE`, `-Dimage=false` leaves out `SAVE`, `LOAD-DICTIONARY`, and `SAVESYS`, `-Dgraphics=false` leaves out `REQUIRE-GRAPHICS` and the graphics words (see [Graphics](#graphics-and-sound)), and `-Ddebug=false` leaves out the debugging features (see [Errors in compiled code](#errors-in-compiled-code)). The words left out are not in the dictionary (their names give the error `name ?`). The groups are independent: without the file words, `SAVE`, `LOAD-DICTIONARY`, and `SAVESYS` still write and read image files, and `LOCATE` still reads the source file. Reserved base-dictionary execution tokens remain the same across group settings. Calls through those reserved entries can be loaded even when their group is excluded; executing an excluded word gives `INVALID EXECUTION TOKEN`, and `SEE` shows its name. Images containing added built-in words or direct built-in operations from an excluded group are instead rejected before loading with `INVALID IMAGE`. See [Independent extension group](../spec/COMPATIBILITY.md). An image saved by an earlier build that left a group out (such as `-Dfloat=false`) gives `INVALID IMAGE`, since its built-in words had other execution tokens.

Before the interactive prompt, it prints the following two lines (only the first in a build with `-Dhelp=false`). The version number is the value of the `VERSION` file at the root.

```text
FORTH/Sigma 0.16.1  MIT License
Type `help' for basic help
```

The command-line arguments are taken as gforth takes them. Each argument names a Forth source file, which is included as `INCLUDED` includes it, in the order given; `-e text` (or `--evaluate text`) interprets `text` as one line of input. The stacks are kept from one argument to the next. When `BYE` runs, the program ends there with exit status 0. When an argument gives an error, the error is shown (for a file that cannot be opened, after its name, as in `name: NO SUCH FILE OR DIRECTORY !`), the remaining arguments are not processed, and the program ends with exit status 1. Otherwise the two lines above and the interactive prompt follow the last argument.

The program sees the arguments with `ARGC`, `ARGV`, `ARG`, `SHIFT-ARGS`, and `NEXT-ARG`, as in gforth. Each argument is removed before it is processed, so a file sees only the arguments after it, and the ones it takes with `NEXT-ARG` are not processed as files. For example, a file `greet.fs` with `NEXT-ARG TYPE CR BYE` prints `world` for `sigma greet.fs world`. Argument 0 is the program's name as it was started. Up to 256 arguments, about 10 KB in all, are kept.

In the examples, `square.fs` is a file of your own that holds these two lines. It prints 144, the square of 12.

```forth
: SQUARE DUP * ;
12 SQUARE . CR
```

```powershell
.\zig-out\bin\sigma.exe square.fs               # includes the file, then the interactive prompt
.\zig-out\bin\sigma.exe -e "12 DUP * . BYE"     # prints 144 and exits
```

### Interactive line editing

On macOS and Linux, the interactive prompt supports the following keys. Windows
continues to use the console's native line editing.

| Key | Action |
| --- | --- |
| Up / Down | Recall older / newer input; Down past the newest entry restores the unfinished line and its cursor |
| Left / Right | Move by a UTF-8 character |
| Home / End, Ctrl+A / Ctrl+E | Move to the beginning / end |
| Backspace / Delete | Delete before / after the cursor |
| Ctrl+K | Delete from the cursor to the end |
| Ctrl+U / Ctrl+W | Clear the line / delete the word before the cursor |
| Ctrl+D | End input on an empty line; otherwise delete after the cursor |

Typing inserts at the cursor. Long interactive lines and `ACCEPT` answers scroll
horizontally within the space remaining after any prompt. Missing or unusable terminal
widths use an 80-column default. Sigma tracks the starting column from its own output without sending cursor queries.
If external output or unsupported cursor controls make the position unknown, or the
remaining space cannot show a full-width character, editing starts on a fresh row. History keeps the latest 128 nonempty input lines during this process
only; consecutive duplicates and overflowing lines are omitted. It is never saved to
a file and is not part of a dictionary image. Command-line `-e` expressions, source
files, pipes, and answers entered by `ACCEPT` do not enter command history. `ACCEPT`
still supports line editing when its input and output are terminals.

### Memory and stack sizes

Options at the start of the command line choose the sizes of the memory and the stacks, with the names and units of gforth. They are read only before the first other argument; `--` ends them, and the arguments after it are taken as usual. `ARGC` and `ARGV` do not see the options.

| Option | What it sizes | Default |
|---|---|---|
| `-m SIZE`, `--dictionary-size=SIZE` | The dictionary: the system area (16 KiB), the input area (64 KiB), runtime block storage (40 KiB), and the data area that `HERE` uses. The `ALLOCATE` heap has the same size. At least 1 MiB. | 32 MiB |
| `-d SIZE`, `--data-stack-size=SIZE` | The data stack | 4096 cells |
| `-r SIZE`, `--return-stack-size=SIZE` | The return stack | 4096 cells |
| `-f SIZE`, `--fp-stack-size=SIZE` | The floating-point stack | 4096 numbers |
| `-l SIZE`, `--locals-stack-size=SIZE` | The area for local variables. At least 4 KiB. | 64 KiB |

`SIZE` is a number and a unit: none or `e` for elements (cells, or floating-point numbers), `b` for bytes, and `k`, `M`, `G`, and `T` for KiB, MiB, GiB, and TiB. Units are case-sensitive. A size in bytes is rounded up to whole elements, and `0` keeps the default. The value may follow the option (`-d 1000`), be joined to it (`-d1000`), or follow `=` in the long form (`--data-stack-size=1000`). Each stack holds 16 to 134,217,728 elements, and twice the `-m` size plus the `-l` size must be less than 4 GiB. A size outside these ranges ends Sigma with exit status 1 and a message such as `-m: INVALID SIZE !`; memory that cannot be allocated ends it with `OUT OF MEMORY !`.

```powershell
.\zig-out\bin\sigma.exe -m 256M -d 64k square.fs   # 256 MiB, and a data stack of 64 KiB (8192 cells)
```

`UNUSED` gives the bytes left in the data area, and `ENVIRONMENT?` with `STACK-CELLS`, `RETURN-STACK-CELLS`, and `FLOATING-STACK` gives the stack sizes. The system reserves the whole memory at the start, but gives it physical memory only as the program fills it. The defaults can be changed when building, with `-Dmemory-mib=` (the `-m` size in MiB), `-Dlocals-kib=`, and `-Dstack-cells=`. The number of dictionary entries (`-Dwords=`, 1024 to 65535 and enough to hold all builtins, by default 65535) and the area for their names (`-Dnames-kib=`, by default 1024) are chosen only when building.

### Errors in compiled code

When an error that no `CATCH` caught comes up while a colon definition runs, the message is followed by a backtrace and the stack:

```text
prog.fs:42: DIVISION BY ZERO !
BACKTRACE:
  AVERAGE prog.fs:12
  REPORT prog.fs:30
STACK: <2> 10 20
```

The lines after `BACKTRACE:` are the definitions that were running, the innermost first: the one where the error came up, then the one that called it, and so on. Each has the file and line of the word it was at, when the definition was compiled from a file; a definition typed at the prompt or given to `-e` has only its name. The place the outermost one was called from is the `file:line:` before the message. `STACK:` shows the data stack as the error left it, in the form of `.S` (the error then empties the stacks, as before), and `FLOAT STACK:` follows it when the floating-point stack holds something.

- A short definition whose code was copied into its caller instead of being called is marked `(INLINE)`.
- Code after `DOES>` is shown under the name of the defining word, and a definition made by `:NONAME` as `:NONAME`.
- A place that follows itself, as in a recursion, is shown once with the number of times (`DEEP prog.fs:4 *32`). The innermost 32 places are kept; `... 4064 MORE` counts the callers beyond them.
- An error outside a definition, `ABORT`, and `QUIT` show no backtrace, and neither does an error that `CATCH` caught.
- A build without the debugging features (`zig build -Ddebug=false`) shows only the message, as versions before this did.

The fast operation loop, within the same executable, runs commonly used operations faster and is used by default without changing the results. The startup option `--no-fast-loop` runs the existing operation loop for troubleshooting or comparison.

`--no-native-code` and `--native-code-proof-report` belong to a prototype that compiles words to machine code. Released executables do not contain it (`-Dnative-code` is off by default): they accept both options, which then change nothing.

`--max-steps N` (or `--max-steps=N`), among the options at the start of the command line, ends a program that does not end by itself: compiled code may run `N` operations (a word of a definition, a number, or a jump of a control structure each count as one) for each argument and for each line typed. After that the error `STEP LIMIT !` (THROW code -280) ends it with its backtrace, which shows where the program was. `CATCH` does not catch this error. `0` is no limit, which is the default; with a limit the program runs somewhat slower. A build without the debugging features (`-Ddebug=false`) does not have the option.

```powershell
.\zig-out\bin\sigma.exe --max-steps 100000000 prog.fs -e "MAIN BYE"
```

### Tracing and the debugging words

`--trace`, among the options at the start of the command line, shows on standard error each colon definition as it starts (`>`) and as it ends (`<`), with the depth of the data stack and its top nine items, indented by how deep the words are nested:

```text
> SUMSQ <2> 3 4
  > SQUARE <2> 3 4
  < SQUARE <2> 3 16
  > SQUARE <2> 16 3
  < SQUARE <2> 16 9
< SUMSQ <1> 25
```

`--trace-limit N` (or `--trace-limit=N`) ends the trace after `N` lines with the line `TRACE LIMIT`; the program goes on. A word that an error ends has no line for its end. The code after `DOES>` is not shown as a word. With `--trace`, short definitions are called instead of being copied into their callers, and the program runs slower.

```powershell
.\zig-out\bin\sigma.exe --trace --trace-limit 200 prog.fs -e "MAIN BYE" 2> trace.txt
```

These words of gforth also write to standard error:

| Word | Stack | Action |
|---|---|---|
| `~~` | `( -- )` | In a definition: when it runs, shows where it is in the source (`file:line:column:`) and the data stack. |
| `~~BT` | `( -- )` | As `~~` (the place and the data stack), and then `BACKTRACE:` and the words that called the definition, innermost first, as after an error. |
| `~~1BT` | `( -- )` | As `~~BT`, the first time only. |
| `ONCE` | `( -- )` | In a definition: what follows, up to `THEN`, runs only the first time (`ONCE ~~ THEN`). |
| `~~VALUE` | `( x "name" -- )` | Defines a `VALUE` whose every `TO` is shown: the place of the `TO`, the data stack with the new value on top, and `` `name ``. |
| `~~VARIABLE` | `( "name" -- )` | Defines a `VARIABLE` whose every use by name is shown, before its address is given: the place of the name, the data stack, and `` `name ``. The name after `'` or `[']` is not a use. |
| `+LTRACE` | `( -- )` | From the next line on, shows each line of an included file before it is interpreted, as `~~` at its start would (`file:line:1:` and the data stack). |
| `-LTRACE` | `( -- )` | Ends what `+LTRACE` started. |
| `ASSERT(` | `( "code)" -- )` | In a definition: the code up to `)` must leave true. When it leaves false, the place of the `)` is shown and the program ends with `THROW` -2 (assertion failed). |

What these words do when the definition runs is in words with parentheses, which they compile: `(~~)`, `(ASSERT)`, `(ONCE)`, `(~~BT)`, `(~~TO)`, and, for the single-step debugger below, `(BREAK:)` and `(BREAK")`. `WORDS` lists them; a program does not use them by itself.

The trace and these words are not in a build without the debugging features (`-Ddebug=false`), but for `~~` and `ASSERT(`, which stay.

### Watching memory

`WATCH ( a-addr -- )` shows on standard error, from then on, each change of the cell at `a-addr`, with the definition that made it and the file and line of its word:

```text
WATCH: 1048632 changed from 7 to 9
  in UPDATE prog.fs:12
```

A change is found however it is made: by a store through the name of a variable, by one to an address worked out, or by `MOVE`, `FILL`, and the like over the cell. It is for finding what changes a cell that should not change. A change made by a word typed at the prompt (or outside a definition in a file) has no second line. `UNWATCH ( a-addr -- )` ends it for that cell. Up to eight cells are watched; one more gives the error `too many watched cells`. With `--debug-log`, each change is also an event `watch` of the log.

```forth
SCORE WATCH   MAIN   SCORE UNWATCH
```

- The cells are looked at after each operation of compiled code, so the program runs slower from the first `WATCH` on (also after `UNWATCH`).
- A definition that was already running when the first `WATCH` of the session was run is not looked at: use `WATCH` before the program is started, outside a definition.
- gforth has no such words; these are FORTH/Sigma's own. They are not in a build without the debugging features.

### Profile

`--profile`, among the options at the start of the command line, shows on standard error, when the program ends (by `BYE`, by an error, or at the end of the input), how often each colon definition was called and how many operations it ran:

```text
PROFILE: 164 OPERATIONS
     CALLS        SELF       TOTAL  WORD
        20          60          60  SQUARE prog.fs:1
         1          54         164  RUN prog.fs:3
        10          50         110  SUMSQ prog.fs:2
```

An operation is a word of a definition, a number, or a jump of a control structure, as for `--max-steps`; the profile counts operations, not time, so two runs of the same program give the same numbers. `SELF` is the operations of the definition's own code, `TOTAL` those between its start and its end, with the words it called. The definitions are in the order of `SELF`, the largest first, each with the file and line where it starts. Only definitions that were called or ran operations are shown.

- A definition that calls itself counts its inner runs once in `TOTAL`.
- The operations after `DOES>` count in the `SELF` of the defining word.
- Built-in words are one operation each, whatever they do; time spent in them (drawing, waiting) is not in the profile.
- With `--profile`, short definitions are called instead of being copied into their callers, and the program runs slower.

```powershell
.\zig-out\bin\sigma.exe --profile prog.fs -e "MAIN BYE" 2> profile.txt
```

A build without the debugging features (`-Ddebug=false`) does not have the option.

### Single-step debugger

`DBG name` runs the colon definition `name` one operation at a time, as gforth's debugger does. Before each operation it shows the operation and `->` and waits for a key; after the key the operation runs, and what it writes and the data stack (`[ depth ]` and the top nine items) follow on the same line.

```text
2 DBG BADWORD
: BADWORD
[ 1 ] 2
0              -> [ 2 ] 2 0
DO             -> [ 0 ]
I              -> [ 1 ] 0
INNER          -> [ 1 ] 1
.              -> 1 [ 0 ]
LOOP           -> [ 0 ]
```

| Key | Action |
|---|---|
| Enter | Runs the operation. A word it calls runs without stopping. |
| `n` | Goes into the colon definition the operation calls: its name is shown after `:`, and its operations are stepped through. At its `;` the steps go on in the caller. For other operations, as Enter. |
| `u` | Runs the rest of the definition without stopping. If `n` led into it, the steps go on in the caller; otherwise they end. |
| `d` | Shows `Done...`, ends the steps, and runs the rest. |
| `s` | Ends the run with the error `debugger aborted`. |

The keys are read as `KEY` reads them, so they can also come from a pipe or a file: `printf '2 DBG BADWORD\n\n\n\nd' | sigma prog.fs`. At the end of the input the steps end as with `d`.

`BREAK:` in a definition starts the steps there: when the definition reaches it, the data stack is shown and the operations after it are stepped through. `BREAK" text"` shows `BREAK AT: text` first.

```forth
: WITHBREAK ( n -- n ) 1+ BREAK: 2* ;
```

- The operations are the compiled ones: a number is shown as the number, `IF` and `WHILE` as `?BRANCH`, `ELSE`, `AGAIN`, and `REPEAT` as `BRANCH`, the end as `;`.
- A short definition whose code was copied into its caller is one step, as a call is; `n` goes into the copied operations.
- A definition that was already running when the first `DBG` or `BREAK:` of the session was met does not stop at a `BREAK:`.
- Unlike in gforth, where the debugger works only in `gforth-itc`, the addresses of the operations are not shown, and the stack is shown in the current base without leading zeros.
- These words are not in a build without the debugging features (`-Ddebug=false`).

### Log for programs

`--debug-log FILE` (or `--debug-log=FILE`), among the options at the start of the command line, writes what the debugging features show to `FILE` as JSON Lines: one JSON object on each line, for a program (or an agent) to read. The file is made anew at the start, and each line is written out when its event happens.

```powershell
.\zig-out\bin\sigma.exe --debug-log run.jsonl --trace --profile prog.fs -e "MAIN BYE"
```

```text
{"event":"start","version":"0.16.1"}
{"event":"enter","word":"SUMSQ","depth":0,"stack_depth":2,"stack":[3,4]}
{"event":"exit","word":"SUMSQ","depth":0,"stack_depth":1,"stack":[25]}
{"event":"error","message":"top.fs:3: DIVISION BY ZERO !","code":-10,"file":"top.fs","line":3,"backtrace":[{"word":"AVERAGE","file":"bt.fs","line":3},{"word":"REPORT","file":"bt.fs","line":6}],"more":0,"stack_depth":2,"stack":[10,20],"float_stack_depth":0,"float_stack":[]}
{"event":"profile","operations":177}
{"event":"profile_word","word":"SQUARE","file":"tr.fs","line":1,"calls":21,"self":63,"total":63}
```

| `event` | When | Members |
|---|---|---|
| `start` | The log is opened. | `version` |
| `error` | An error reaches the interpreter (not `ABORT` or `QUIT`, nor an error that `CATCH` caught). The error is also shown as without a log. | `message` (as shown, with the `file:line:` before it when there is one), `code` (the THROW code), `file` and `line` (the input line, when it is in a file), `backtrace` (innermost first; each with `word`, and `file` and `line` when known, `inline` true for a short definition copied into its caller, `times` when the place came several times in a row), `more` (callers beyond those kept), `stack_depth` and `stack`, `float_stack_depth` and `float_stack` |
| `enter`, `exit` | With `--trace`: a colon definition starts or ends. | `word`, `depth` (how deep the traced words are nested), `stack_depth`, `stack` |
| `trace_limit` | With `--trace-limit`: the trace ends. | `lines` |
| `lint` | With `--lint`: one for each finding. | `check`, `word`, `file`, `line`, `message` |
| `lint_end` | With `--lint`: after the findings. | `findings`, `unchecked` (definitions not checked for their stack effect) |
| `watch` | A cell of `WATCH` changed. | `address`, `old`, `new`, `in` (the definition and the place, as in the text; not for a change by the interpreter) |
| `profile` | With `--profile`: once, when the program ends. | `operations` |
| `profile_word` | After `profile`: one for each definition, in the order of the profile. | `word`, `file` and `line` (where it starts, when known), `calls`, `self`, `total` |

`stack` holds the top items of the data stack, the top last: nine in `enter` and `exit`, 64 in `error`; `stack_depth` is the depth of the whole stack. With a log, the trace and the profile are written to it and not to standard error. Other members and events may be added later; a program that reads the log should pass over those it does not know. A build without the debugging features (`-Ddebug=false`) does not have the option.

### Checking a program (lint)

`--lint`, among the options at the start of the command line, checks the definitions of the files given after it. Forth source cannot be read without running it, so the files are loaded as usual (code outside definitions runs); then, instead of the interactive prompt, the findings are shown, one on a line, as `file:line: CHECK: text`:

```text
prog.fs:1: UNUSED: SQUARE is not used in the files
prog.fs:2: REDEFINED: SQUARE was defined at prog.fs:1
prog.fs:4: UNREACHABLE: code in AFTER that is never reached
prog.fs:5: STACK DEPTH: paths in UNEVEN meet with different stack depths
prog.fs:6: RETURN STACK: KEEPS ends with 1 more on the return stack
prog.fs:7: STACK EFFECT: WRONG is declared ( 2 -- 1 ) but its code is ( 2 -- 2 )
LINT: 6 FINDINGS
```

| Check | What it finds |
|---|---|
| `REDEFINED` | A word with the name of an earlier word of the same word list, a built-in word included. |
| `UNREACHABLE` | Code of a colon definition that no path reaches, such as words after `EXIT` or `AGAIN`. |
| `STACK DEPTH` | Paths of a definition that meet with different depths of a stack, such as an `IF` that leaves a cell and has no `ELSE`. |
| `RETURN STACK` | A definition that ends with more or fewer cells on the return stack than it started with (`>R` without `R>`), or that takes a cell from it that it did not put there (`R>` without `>R`). |
| `STACK EFFECT` | A definition whose code does not keep to the stack comment after its name: it changes the depth by another number, or needs more cells than the comment names. With a second comment `( F: r1 -- r2 )`, the floating-point stack is checked too. |
| `UNUSED` | A word that no file uses. A word used only from the command line (`-e`) or the prompt is found too. |

The exit status is 0 without findings, 2 with findings, and 1 when a file gave an error. With `--debug-log`, each finding is also an event `lint` in the log, and `lint_end` gives their number.

How the stack checks work, and what they cannot see:

- The stack comment is the first comment after the name: `: NAME ( a b -- c )`. Each item counts as one cell; `d`, `ud`, and `xd` (with a number after them or none) count as two, and the comment is also accepted when they count as one (a `d` may be a name like any other). Items in quotes or angle brackets (`"name"`) are read from the input and not counted. A comment with `|`, `...`, or `..` gives no numbers and is not checked.
- The effect of the code is worked out from its words: the built-in words by the stack comments of their `HELP` texts, the words it calls by their own code.
- A definition with a word whose effect is not fixed is not checked for `STACK DEPTH`, `RETURN STACK`, and `STACK EFFECT`: `EXECUTE`, `CATCH`, `EVALUATE`, `?DUP`, `PICK`, `N>R`, a `DEFER`, a word made by a `DOES>` definer, a recursion, a loop without an end. The report counts these (`LINT: 12 DEFINITIONS WITHOUT A FIXED STACK EFFECT WERE NOT CHECKED FOR IT`). The definitions that call such a definition take it at its stack comment, when it has one.
- `ABORT`, `QUIT`, `BYE`, and `THROW` after a number other than 0 (`1 THROW`) end a path.
- The words of the libraries that come with FORTH/Sigma are not reported.
- A build without `HELP` (`-Dhelp=false`) knows no effect of a built-in word and makes only the other checks; a build without the debugging features (`-Ddebug=false`) does not have the option.

### Formatting a program

`--format`, among the options at the start of the command line, sets the indentation of the files given after it and removes the blanks at the ends of their lines. The files are read as text and not run. A file is written only when lines change, and a line is shown for each file:

```powershell
.\zig-out\bin\sigma.exe --format prog.fs lib.fs
```

```text
prog.fs: 12 LINES FORMATTED
lib.fs: FORMATTED ALREADY
```

`--format-check` writes nothing and says how many lines `--format` would change (`prog.fs: 12 LINES TO FORMAT`); its exit status is 2 when a file has such lines. The exit status of both is 1 when a file cannot be read or written. `--format-indent N` sets the blanks of one step, 3 without it (0 to 16; with 0 the lines of a structure stand under the line that opened it).

Only the blanks before the first and after the last character of a line change; everything between them stays byte for byte, so the words, strings, and comments of the program are the ones it had. (In FORTH/Sigma a string or a `( comment )` ends on its line, so no line is the inside of one.) The rules:

```forth
: CLASS ( n -- )
   DUP 1 = IF
      ONE
   ELSE DUP 2 = IF
      TWO
   ELSE
      MANY
   THEN THEN DROP ;
```

- A line inside a colon definition or a control structure stands one step further in than the line that opened it. `IF`, `BEGIN`, `DO`, `?DO`, `CASE`, and `OF` open a structure; `THEN`, `UNTIL`, `AGAIN`, `REPEAT`, `LOOP`, `+LOOP`, `ENDOF`, and `ENDCASE` close one.
- A line that starts with a word that closes, with `ELSE`, `WHILE`, `DOES>`, or with `;` stands under the line that opened the structure, and so does a line that gives the condition or the step of a loop before the word that takes it (`DONE @ UNTIL`, `2 +LOOP`, `DUP WHILE`).
- The structures that one line opens are one step together (`h 0 DO  w 0 DO`, closed by `LOOP LOOP`); what the line of a definition's name opens is a step of its own (`: T ( -- )   10 0 DO`, closed by `   LOOP ;`). After a line that ends in `x IF y ELSE`, the lines stand under it, not a step in (a chain of conditions).
- A line that starts with none of these words and was written further in than the line before it is the rest of a long line: it keeps its distance from that line. (After a line that opened or closed a structure, only a distance of three steps or more is one; less is the indentation of a text written with other steps.)
- A line outside every structure keeps its indentation (a table after `CREATE`), and `[IF]`, `[ELSE]`, `[THEN]` do not indent.
- A tab in the indentation becomes blanks: one step inside a structure, to the next multiple of eight outside. The ends of the lines (LF or CR LF) stay as they are.
- Formatting a file that is formatted changes nothing.

The words are known by their names: a program that defines its own `IF` is indented as if it were the usual one. A word of the program that reads the rest of its line, or the lines after it, as text (not with a closing `"`) may get other blanks at the start or the end of that text. A build without the debugging features (`-Ddebug=false`) does not have these options.

### Coverage

`--coverage`, among the options at the start of the command line, counts how often each part of the code runs, for the words of gforth's `coverage.fs`. The parts are the basic blocks, as in gforth: the code after the name of a colon definition, after `IF`, `ELSE`, `THEN`, `BEGIN`, `WHILE`, `REPEAT`, `UNTIL`, `AGAIN`, `DO`, `?DO`, `LOOP`, `+LOOP`, `CASE`, `OF`, `ENDOF`, `ENDCASE`, and `DOES>`, and from the start of each further line of a definition.

```powershell
.\zig-out\bin\sigma.exe --coverage prog.fs -e "RUN .COVER-RAW COV% CR .COVERAGE BYE"
```

| Word | Stack | Action |
|---|---|---|
| `.COVER-RAW` | `( -- )` | Shows each block as `file:line:column: count`. The column is that of the blank after the word that starts the block, counted from 1 (1 for the start of a line). |
| `COV%` | `( -- )` | Shows the part of the blocks that ran at least once, as `88.8% coverage`. |
| `.COVERAGE` | `( -- )` | Shows the text of each file, with ` ( count) ` after the word that starts each block. |

```text
: pick-one ( 1)  ( f -- n ) if ( 0)  1 else ( 1)  2 then ( 1)  ;
```

The blocks are those of the colon definitions of the files that were included; definitions typed at the prompt or given to `-e`, and those of the libraries that come with FORTH/Sigma, are not shown. Without `--coverage` the words give the error `no coverage: start with --coverage`.

With `--coverage`, an operation that does nothing is compiled where a block starts, as gforth compiles a counter there after `require coverage.fs`; the program runs slower, and `SEE` shows these operations as `BRANCH n`. The places and counts are those gforth 0.7.9 gives for the same text, but that gforth shows the block after `ENDCASE` twice. `NOCOV[`, `]NOCOV`, `COV+`, `?COV+`, `BW-COVER`, `COLOR-COVER`, `ANNOTATE-COV`, `SAVE-COV`, and `LOAD-COV` are not implemented (the output is always the form of `BW-COVER`). A build without the debugging features (`-Ddebug=false`) has none of this.

`HELP` shows the basic usage, and `HELP name` shows the stack effect of a word and a one-line description in English (example: `HELP DUP`). The name is read from the same line (also in an `EVALUATE` string, it does not read past a line end). `HELP` written in a definition reads the name when that definition runs. For a word defined by the user, it suggests viewing its contents with `SEE`. An unknown name gives the error `name ?`. `LICENSE` shows the full text of the license and the copyright notice of the included CORE-MATH. HELP output is English only. With EXTENSION enabled, a worker line shows `allowed`, `conditional (...)`, `forbidden`, or `depends on definition` for a colon definition or synonym. Built-in classifications refer to the documented built-in independently of the search order. Admission still checks the entry and its reachable operations. Without EXTENSION, this line is omitted. See the [word reference](../word-reference/WORD_REFERENCE.md) for the policy details.

When an input line has been processed successfully, `OK` is printed. For example, the following input prints the square of 12.

```forth
: SQUARE DUP * ;
12 SQUARE . CR
```

The result is `144 `. `.` appends one space after the number but no line break. When a line break is needed, follow it with `CR`. Forth source of several lines can be passed through standard input; here `square.fs` is a file holding the two lines above.

```powershell
Get-Content .\square.fs | .\zig-out\bin\sigma.exe
```

`BYE` ends the program. When an error such as an undefined word occurs, Sigma prints a diagnostic, empties all stacks, and goes on to the next input line.

See [Interactive line editing](#interactive-line-editing) for editing keys, history and terminal conditions. Ctrl+C, Ctrl+\ and Ctrl+Z restore terminal settings before termination or suspension. When stdout is not a terminal, input uses terminal line input; Windows uses console editing. `KEY` and `XKEY` read terminal line input and wait for Enter.

`( ... )` skips text up to `)` on the same line as a comment, and `\` skips to the end of the line.

## Additional stack operations

| Words | Stack effect | Meaning |
|---|---|---|
| `2NIP` | `( x1 x2 x3 x4 -- x3 x4 )` | Remove the pair immediately below the top pair. |
| `2TUCK` | `( x1 x2 x3 x4 -- x3 x4 x1 x2 x3 x4 )` | Copy the top pair below the preceding pair. |
| `THIRD` | `( x1 x2 x3 -- x1 x2 x3 x1 )` | Copy the third cell from the top. |
| `FOURTH` | `( x1 x2 x3 x4 -- x1 x2 x3 x4 x1 )` | Copy the fourth cell from the top. |
| `RDROP` | `( -- ) ( R: x -- )` | Discard one user return-stack cell. |
| `2RDROP` | `( -- ) ( R: x1 x2 -- )` | Discard two user return-stack cells. |

For example, `1 2 3 4 2TUCK` leaves `3 4 1 2 3 4`. `: T 10 >R 20 >R RDROP R> ; T` leaves 10. Balance return-stack transfers inside the definition and loop where they occur. Sigma keeps user return-stack cells separate from call frames and DO-loop indices; balanced drops leave I/J intact. Insufficient data or return-stack input throws -4 or -6. 2TUCK checks its two-cell growth before moving any cells.

`RDROP`/`2RDROP` operate only on user return-stack cells in Sigma. They do not remove DO-loop control records or call frames. The low-level Gforth idiom `2RDROP EXIT` for leaving a DO loop is therefore not portable here; use `UNLOOP EXIT`. With no user return-stack cells, the former throws -6 in Sigma.

## Numbers

Integers are 64-bit signed values. Addition, subtraction, and multiplication that go out of range wrap around. `/`, `MOD`, and `/MOD` use floored division (rounding toward negative infinity): `-7 2 /` is `-4`, and `-7 2 MOD` is `1`. Dividing by 0 gives the error `DIVISION BY ZERO !`. Dividing the minimum value (-9223372036854775808) by -1 gives `RESULT OUT OF RANGE !` (exception code -11), also for `MOD`, because the quotient does not fit in one cell (the same as gforth).

`*/` (( n1 n2 n3 -- n4 )) and `*/MOD` (( n1 n2 n3 -- rem quot )) compute n1×n2 as a double cell and then divide by n3, so they give the correct quotient even when the product does not fit in one cell (floored division). `U<` and `U>` compare unsigned. `?DUP` copies the top cell unless it is zero.

A comparison gives `-1` (all bits set) for true and `0` for false. Conditions such as `IF` treat 0 as false and any other value as true.

A prefix before a number selects its base, whatever the current base is.

| Notation | Meaning |
| --- | --- |
| `$FF` | Hexadecimal |
| `#10`, `&10` | Decimal |
| `%101` | Binary |
| `0xFF`, `0XFF` | Hexadecimal, as in gforth, when the current base cannot read the number as it is (in base 36, `0x10` is a base-36 number) |
| `'a'`, `'a` | The code point of one character (UTF-8: `'日` is 26085); the closing `'` may be left out, and `''` is the quote itself |

A `-` may come before the prefix or after it (`-$10`, `$-10`, `-0x10`, `0x-10`, `-'a`), but not both.
### Additional integer comparisons

| Words | Stack effect | Meaning |
|---|---|---|
| `0<=` | `( n -- flag )` | Signed cell is zero or negative. |
| `U<=`, `U>=` | `( u1 u2 -- flag )` | Unsigned comparisons, including the high bit in the magnitude. |
| `UMAX`, `UMIN` | `( u1 u2 -- u )` | Unsigned larger/smaller operand; the raw cell bits are preserved. |
| `D0<=`, `D0<>`, `D0>`, `D0>=` | `( d -- flag )` | Signed double-cell zero comparisons. |
| `D<=`, `D<>`, `D>`, `D>=` | `( d1 d2 -- flag )` | Signed 128-bit comparisons. |
| `DU<=`, `DU>`, `DU>=` | `( ud1 ud2 -- flag )` | Unsigned 128-bit comparisons. |

Comparison flags are -1 for true and 0 for false. Double-cell values use the existing low-cell/high-cell stack order. These words are available without floating-point, file, graphics, or image support.

### Double-cell integers

A number with a `.` among its digits is a double-cell integer (128 bits). It is pushed as two cells, the low cell first and then the high cell. `123.` is 123, and `12345.123` is 12345123 (the position of the dot is not recorded).

```forth
1234567890000000000. 9876543210000000000. D+ D.   \ 11111111100000000000
-7 S>D DABS D.                                    \ 7
CREATE BIGNUM 2 CELLS ALLOT
12345678901234567890 1 BIGNUM 2!
BIGNUM 2@ D.                                      \ 30792422974944119506
```

| Use | Words |
| --- | --- |
| Conversion | `S>D`, `D>S`, `D>F`, `F>D` |
| Arithmetic | `D+`, `D-`, `DNEGATE`, `DABS` |
| Comparison | `D0=`, `D0<`, `D0<=`, `D0<>`, `D0>`, `D0>=`, `D=`, `D<`, `D<=`, `D<>`, `D>`, `D>=`, `DU<`, `DU<=`, `DU>`, `DU>=` |
| Output | `D.` |
| Mixed single and double multiplication and division | `M*` (( n1 n2 -- d )), `UM*` (( u1 u2 -- ud )), `UM/MOD` (( ud u -- rem quot ), unsigned), `FM/MOD` (( d n -- rem quot ), floored division), `SM/REM` (( d n -- rem quot ), rounding toward 0) |

`*/`, `*/MOD`, `UM/MOD`, `FM/MOD`, and `SM/REM` give `DIVISION BY ZERO !` when dividing by 0, and `RESULT OUT OF RANGE !` (exception code -11) when the quotient does not fit in one cell. This is the same as gforth.

| Use | Words | Description |
| --- | --- | --- |
| Memory and definitions | `2@`, `2!`, `2VARIABLE name`, `value 2CONSTANT name`, `value 2VALUE name`, `2LITERAL` | The name of a `2VALUE` pushes its value, and `value TO name` changes it. `2LITERAL` compiles a double-cell integer into a definition. |
| Others | `D2*`, `D2/`, `DMAX`, `DMIN`, `M+`, `M*/`, `DU<`, `2ROT`, `D.R` | `M*/` (( d1 n1 +n2 -- d2 )) computes d1×n1 in three cells and then divides by n2 (floored division; as in gforth, n2 is treated as unsigned, and the quotient wraps when it does not fit in two cells). `D2/` rounds toward negative infinity (arithmetic shift). `M+` adds a single-cell integer to a double-cell integer. `DU<` compares unsigned. `2ROT` moves the third pair of cells to the top. `D.R` (( d width -- )) prints right-aligned in width characters, without a space after it. |

### Pair storage and cell rotations

`2,` `( x1 x2 -- )` reserves 16 bytes at HERE and stores x2 first, then x1, using the same layout as 2!. It does not add alignment: an unaligned HERE stays unaligned. Both cells are reserved before either is written, so capacity failure leaves HERE and the original data unchanged. The pair is dictionary data reclaimed by FORGET/MARKER; raw values, even address-like values, are not automatically relocated by an appending dictionary load.

`ROL` and `ROR` `( u count -- u2 )` rotate a 64-bit cell left/right, treating the cell as an unsigned bit pattern. The count is reduced modulo 64, so 0/64/128 preserve the value; a raw negative count uses the same low six bits. For example, `1 65 ROL` gives 2 and `1 -1 ROR` gives 2. These boundary results match the designated 64-bit Gforth comparison build. Unlike shifts, rotated-out bits return at the other end.

## Defining words and the dictionary

A user-defined word is made with `: name ... ;`. Word names are matched by the whole name, without distinguishing upper and lower case of ASCII letters. Redefining an existing name prints a warning, but the new definition takes precedence. A definition with the same name as a built-in word also takes precedence over the built-in word.

```forth
: DOUBLE 2 * ;
21 DOUBLE . CR
```

`WORDS` lists the words registered in the current dictionary. `FORGET name` removes the named word and the user-defined words registered after it. So, if you add a definition with the same name later and then `FORGET` the newer one, the older definition is used again. Note that other words defined after the removed word are removed with it.

`IMMEDIATE` makes the word defined last an immediate word. `POSTPONE name` adds "compile name" to the word being defined. `RECURSE` calls the word being defined.

### Deferred words and compiling words

| Word | Stack | Description |
|---|---|---|
| `DEFER name` | ( -- ) | Make a word whose action is set later. |
| `xt IS name` | ( xt -- ) | Set the word that the DEFER word runs. Like `TO`, it can be used inside a definition and also works on a VALUE (the same as gforth). |
| `ACTION-OF name` | ( -- xt ) | Return the word that the DEFER word runs. |
| `DEFER!`, `DEFER@` | ( xt2 xt1 -- ), ( xt1 -- xt2 ) | Set, or fetch, the action of the DEFER word given by an execution token. |
| `DEFERS name` | ( -- ) | Inside a definition, compile the word that the DEFER word runs at that time. It is an error for a DEFER whose action has not been set (gforth compiles a word that prints a warning). |
| `COMPILE,` | ( xt -- ) | Append the execution of xt to the definition being compiled. |
| `[COMPILE] name` | ( -- ) | Append execution of an ordinary or immediate word. For TO/IS/+TO/ACTION-OF, select compilation behavior. Local variables and syntax absent from the dictionary remain unavailable. |
| `NAME>COMPILE` | ( nt -- xt1 xt2 ) | Running xt2 on xt1 compiles the name (xt2 is `COMPILE,`, or `EXECUTE` for an immediate word). |
| `value +TO name` | ( n -- ) | Add a value to a VALUE or a local variable (a floating-point number for an FVALUE or a floating-point local variable, a double-cell integer for a 2VALUE or a double-cell local variable). |
| `PERFORM`, `NOOP` | ( addr -- ), ( -- ) | `PERFORM` runs the execution token stored at addr (`@ EXECUTE`). `NOOP` does nothing. |

When the action of a DEFER word has not been set yet, it prints a warning (`WARNING: DEFERRED WORD name IS UNINITIALIZED`) and does nothing, as in gforth. `DEFER@` then gives -1 (gforth gives the execution token of a word that prints the warning). gforth compiles `COMPILE,` used outside a definition with a warning, but in Sigma it is an error (`COMPILE MODE ERROR !`). When a DEFER runs itself (also through other words), it gives `RETURN STACK OVER FLOW !` (gforth keeps running without stopping). A DEFER that runs a word removed by `FORGET` or `MARKER` returns to the state where its action is not set.

### Structures

```forth
BEGIN-STRUCTURE POINT
  FIELD: P.X
  FIELD: P.Y
END-STRUCTURE
CREATE ORIGIN POINT ALLOT
10 ORIGIN P.Y !   ORIGIN P.Y @ .
```

| Word | Stack | Description |
|---|---|---|
| `BEGIN-STRUCTURE name`, `END-STRUCTURE` | ( -- addr 0 ), ( addr n -- ) | Define a structure. The name becomes a VALUE that returns the size of the structure (the same as gforth). |
| `+FIELD name` | ( n1 n2 -- n3 ) | Make a field at offset n1 of n2 bytes. The name adds n1 to an address. |
| `FIELD:`, `CFIELD:`, `FFIELD:`, `SFFIELD:`, `DFFIELD:` | ( n1 -- n2 ) | Make a field for a cell, a character, a floating-point number, or a 32-bit or 64-bit floating-point number, aligned as needed. |
| `STRUCT`, `FIELD name`, `END-STRUCT name` | ( -- align size ), ( align1 offset1 align size -- align2 offset2 ), ( align size -- ) | The older structure notation of gforth. The name made by `END-STRUCT` returns two values, the alignment and the size. |
| `CELL%`, `CHAR%`, `FLOAT%`, `DOUBLE%`, `SFLOAT%`, `DFLOAT%` | ( -- align size ) | The alignment and size of a type. |
| `%SIZE`, `%ALIGNMENT` | ( align size -- size ), ( align size -- align ) | Extract the size, or the alignment. |
| `%ALIGN`, `%ALLOT` | ( align size -- ), ( align size -- addr ) | Align `HERE`. `%ALLOT` also allots the size and returns the address. |
| `%ALLOC`, `%ALLOCATE` | ( align size -- addr ), ( align size -- addr ior ) | Allocate on the heap. `%ALLOC` does `THROW` when it fails. |

`SEE` shows a field as `offset +FIELD name` (this differs from the output of gforth).

## Variables, constants, and arrays

```forth
VARIABLE COUNT
10 COUNT !
COUNT @ . CR
42 CONSTANT ANSWER
ANSWER . CR
5 VALUE LIMIT
8 TO LIMIT
4 ARRAY TABLE
CREATE BUF 16 ALLOT
```

`VARIABLE` (alias `VAR`) makes a variable, and `CONSTANT` (alias `CONST`) registers the top value of the stack as a constant. `VALUE` makes a word that returns a value, and `TO name` changes the value. `ARRAY` takes the number of elements and makes an array of 8 bytes per element. Array indexes start at 0; read and write with `index array A@` and `value index array A!`. `CREATE name` makes a word that returns the current position of the data area.

One cell is 8 bytes. `CELLS` converts a number of elements to a number of bytes. In memory operations, the user must manage addresses and ranges. Reading or writing outside the logical memory gives `INVALID MEMORY ADDRESS !`.

## Control structures

Control structures are used inside definitions.

```forth
: ABS-VALUE DUP 0 < IF NEGATE THEN ;
: COUNT-UP 5 0 DO I . LOOP ;
: GRADE CASE 1 OF ." ONE" ENDOF 2 OF ." TWO" ENDOF ." OTHER" ENDCASE ;
```

The available structures are as follows.

- `IF ... ELSE ... THEN`
- `BEGIN ... END` (`UNTIL` is an alias of `END`), `BEGIN ... AGAIN`, `BEGIN ... WHILE ... REPEAT`
- `CASE ... OF ... ENDOF ... ENDCASE` (gforth's `?OF`, `CONTOF`, and `NEXT-CASE` can also be used)
- `DO ... LOOP`, `DO ... +LOOP`, `?DO`

`IF ... ENDIF` can also be used (`ENDIF` is an alias of `THEN`). `DO` does not test whether the start value equals the limit: as in Forth 2012, the index then wraps through every cell value before the loop ends. `?DO` does not run the body when they are equal, so use `?DO` when the range can be empty. `LEAVE` leaves the loop immediately. To `EXIT` in the middle of a loop, first clean up the loop with `UNLOOP`. `?EXIT` (( flag -- )) does `EXIT` when the flag is true, and `?LEAVE` (( flag -- )) does `LEAVE` when the flag is true. `?OF` (( flag -- )) is an `OF` that selects by a flag instead of comparing with a value, `CONTOF` is an `ENDOF` that goes back to the start of the `CASE`, and `NEXT-CASE` is an `ENDCASE` that goes back to the start without dropping the selector (the same as gforth). `I`, `J`, and `K` return the index of the first, second, and third loop, counted from the innermost.

## Floating-point numbers

A version built with `zig build -Dfloat=false` has none of the words of this chapter (the words in the floating-point rows of the word list, `FVARIABLE`, `FCONSTANT`, `FVALUE`, `FLITERAL`, `>FLOAT`, `FFIELD:`, `SFFIELD:`, `DFFIELD:`, `FLOAT%`, `SFLOAT%`, `DFLOAT%`), no floating-point literals, and no `F:` or `F^` local variables. A number such as `1e` is treated as an undefined word, and `ENVIRONMENT?` returns false for `FLOATING-STACK` and `MAX-FLOAT`. When an image saved by a version with floating-point numbers is loaded, running a floating-point word gives the error `INVALID EXECUTION TOKEN`.

Floating-point numbers are 64-bit (double precision) and are pushed on a floating-point stack separate from the integers. In source, a number containing `e` or `E` is a floating-point number when the base is 10.

```forth
1E 2E F+ F.          \ 3.
1.5e0 F.             \ 1.5
3.1415926535E FCONSTANT PI
: AREA ( f: r -- f: area ) FDUP F* PI F* ;
5E AREA F.           \ 78.5398163375
10 S>F 4E F/ F>S .   \ 2
```

A number without `E`, such as `1.5`, is not treated as a floating-point number.

| Use | Words | Description |
| --- | --- | --- |
| Output | `F.`, `FE.`, `FS.`, `F.S`, `F?` | `F.` prints `PRECISION` digits (initially 15) without an exponent and appends a space (`3.`, `0.5`). `FS.` prints one leading digit, the point, and an exponent (`1.23456780000000E4`), and `FE.` makes the exponent a multiple of 3 (`12.3456780000000E3`); both print `PRECISION` digits, trailing zeros included. FE./FS. print infinity and NaN by name (`infinity`, `NaN`) without a trailing space; F. and FP. append a space even for these values. `F.S` prints the count and then up to MAXDEPTH-.S top items (initial limit 9), with width F.S-PRECISION (initially 14), initially the same form as `14 0 17 F.RDP` (`3.0000000000E0`). |
| Stack | `FDROP`, `FDUP`, `FSWAP`, `FOVER`, `FROT`, `F-ROT`, `FNIP`, `FTUCK`, `FPICK`, `FDEPTH` | The position for `FPICK` and the result of `FDEPTH` use the integer stack. |
| Arithmetic | `F+`, `F-`, `F*`, `F/`, `FNEGATE`/`FMINUS`, `FABS`, `FMAX`, `FMIN` | Dividing by 0 gives infinity or NaN. |
| Functions | `FSQRT`, `FEXP`, `FLN`, `FSIN`, `FCOS`, `FTAN`, `FSINCOS`, `FASIN`, `FACOS`, `FATAN`, `FATAN2`, `FSINH`, `FCOSH`, `FTANH`, `FASINH`, `FACOSH`, `FATANH`, `FEXPM1`, `FLNP1`, `FLOG`, `FALOG`, `F**` | Trigonometric functions use radians. `FSINCOS` is ( f: r -- sine cosine ), `FATAN2` is ( f: y x -- angle ), `F**` is ( f: x y -- x to the power y ), `FLOG` is the common logarithm, `FALOG` is 10 to the power r, `FEXPM1` is e^r - 1, and `FLNP1` is ln(1 + r). All except `FSQRT` give correctly rounded values, with the same results on every OS. |
| Rounding | `FLOOR`, `FTRUNC`, `FROUND` | Round to an integer. `FLOOR` rounds toward negative infinity, `FTRUNC` toward 0, and `FROUND` to the nearest integer (to even when exactly halfway). |
| Comparison | `F=`, `F<>`, `F<`, `F>`, `F<=`, `F>=`, `F0=`, `F0<>`, `F0<`, `F0>`, `F0<=`, `F0>=`, `F~` | The result (-1 or 0) is pushed on the integer stack. `F~` (( f: r1 r2 r3 -- ) ( -- flag )) checks, when r3 is positive, whether the absolute difference is less than r3; when r3 is 0, whether the values are the same down to the bits (`0e` and `-0e` differ, and the same NaN is equal); and when r3 is negative, whether the difference is less than \|r3\|×(\|r1\|+\|r2\|). |
| Memory | `F@`, `F!`, `F,`, `F+!`, `FLOATS`, `FLOAT+`, `DF@`, `DF!`, `DFLOATS`, `DFLOAT+`, `SF@`, `SF!`, `SFLOATS`, `SFLOAT+`, `FALIGN`, `FALIGNED`, `DFALIGN`, `DFALIGNED`, `SFALIGN`, `SFALIGNED` | One number is 8 bytes. The words with `DF` handle the same 8-byte values, and the words with `SF` handle 4-byte (single-precision) values (`SF!` rounds to single precision and gives infinity when the value is out of range). `FALIGN` and `DFALIGN` round HERE up to a multiple of 8, and `SFALIGN` to a multiple of 4. |
| Definitions | `FVARIABLE name`, `value FCONSTANT name`, `value FVALUE name`, `count FARRAY name`, `FA@`, `FA!` | The name of an `FVALUE` pushes its value on the floating-point stack, and `value TO name` changes it. `FARRAY` elements are read and written with `index array FA@` and `index array FA!`. |
| Conversion and input | `S>F`, `F>S`, `FINPUT` | `F>S` truncates toward 0. `FINPUT` reads one number from the terminal (the `E` may be omitted). |
| Extracting digits | `REPRESENT` | In the form ( addr u -- n flag1 flag2 ) ( f: r -- ), it writes u significant digits of r at addr (rounded exactly from the binary value) and returns the exponent n (r = 0.digits × 10 to the power n), whether r is negative, and whether r is finite. Infinity and NaN are written as their names cut to u characters (the same as gforth). |
| Output digits | `PRECISION`, `SET-PRECISION` | Return, or set, the number of digits of `F.`, `FE.`, and `FS.`. Output uses 1 to 1000 digits (gforth prints up to 1000 digits and ends abnormally for 0 or less, or for 4000). `PRECISION` returns the value that was set, unchanged. |
| Formatted output | `F.RDP`, `F>STR-RDP`, `F>BUF-RDP` | In the form ( r width places min-digits -- ), they print right-aligned in width characters (`F.RDP`), return a string (`F>STR-RDP` is ( -- addr u ); the string is overwritten by the next number formatting), or write into a given buffer (`F>BUF-RDP` is ( r addr width places min-digits -- )). Example: `12345.6789E 10 2 7 F.RDP` gives `  12345.68`, and with a minimum of 8 significant digits it gives `1.234568E4`. When fixed-point notation would show too few significant digits, or the integer part does not fit in the width, exponential notation is used; when that does not fit either, the field is filled with `*`. The results are the same as gforth. |

## Input, output, and number base

| Use | Words | Description |
| --- | --- | --- |
| Number output | `.`, `U.`, `C.`, `?`, `.S`, `.R`, `U.R` | All except `.R` and `U.R` append a space after the number. `.R` (( n width -- )) and `U.R` (( u width -- )) print right-aligned in width characters, without a space. A number longer than the width is printed as it is. `U.` prints unsigned, `C.` the low 8 bits, `?` the contents of an address, and `.S` the count and up to MAXDEPTH-.S top items (initial limit 9) (`<depth> value ...`). No zero padding is done. |
| Character output | `ECHO`/`EMIT`, `XEMIT` | `EMIT` outputs the low 8 bits of the top of the stack as one byte; `XEMIT` outputs a character in UTF-8 (see [Characters (UTF-8)](#characters-utf-8)). |
| String output | `TYPE`, `."..."` | `TYPE` takes an address and a character count and outputs the string. `."..."` is an extension of the port. |
| Line breaks and spaces | `CR`, `SPACE`, `SPCES`/`SPACES`, `BL` | Output a line break, one space, or the given number of spaces. `BL` pushes the character code of a space. |
| Character codes | `CHAR char`, `[CHAR] char`, `'c'` | Push the code point of the first character of the next word (UTF-8, so `CHAR 日` is 26085). Inside a definition, it is compiled as a literal. `'c'` (or `'c`) is the code point of one character. |
| Number input | `INPUT` | Read one integer from the terminal and push it on the stack. |
| Changing the base | `HEX`, `DEC`/`DECIMAL`, `OCT` | Switch the base of number input and output to hexadecimal, decimal, or octal. The initial base is decimal. |
| Referring to the base | `BASE` | Push the address in logical memory that holds the base (2 to 36). |

`"..."`, which comes from the book, is a string word that is compiled and used inside a definition. When it runs, it pushes the address and then the character count, so the result can be passed to `TYPE` directly.

## Strings

```forth
S" Hello, Forth!" TYPE CR
S\" Hello\tWorld!" TYPE CR
.\" Welcome,\nthe entire land" CR
.( printed at once, even inside a definition )
CREATE BUF 20 ALLOT
S" Forth" TUCK BUF SWAP MOVE BUF SWAP TYPE
```

| Word | Stack | Description |
| --- | --- | --- |
| `S" ..."` | ( -- addr u ) | Push the address and length of the string. A string used interactively gets its own place in the heap, as in gforth, which stays valid (it is not freed, so making strings this way again and again uses up the heap). Inside a definition, it is stored in the data area. At most 255 characters. |
| `S\" ..."` | ( -- addr u ) | Interpret escapes such as `\n` (line feed), `\t` (tab), `\"`, `\\`, and `\xHH`. |
| `.\" ..."` | ( -- ) | Print the string, interpreting escapes. |
| `.( ... )` | ( -- ) | Print the text up to `)` at once. |
| `COUNT` | ( c-addr -- addr u ) | Convert a string whose first byte is its length into an address and a length. |
| `PAD` | ( -- addr ) | The address of a 4096-byte scratch area. |
| `ACCEPT` | ( addr u -- u2 ) | Read a line from the terminal, store at most u characters at addr, and return the number of characters. |
| `EVALUATE` | ( addr u -- ) | Interpret a string as Forth input. |
| `KEY` | ( -- c ) | Read one byte (a character other than ASCII comes as its UTF-8 bytes; `XKEY` reads it whole). |
| `KEY?` | ( -- flag ) | Return whether a character can be read. On an interactive terminal it waits for input. |
| `EMIT?` | ( -- flag ) | Whether `EMIT` can go on without waiting. It is always true. |
| `EKEY`, `EKEY?`, `EKEY>CHAR`, `EKEY>FKEY` | ( -- u ), ( -- flag ), ( u -- u false \| c true ), ( u -- u false \| fkey true ) | EKEY returns a UTF-8 code point or a standard special key. EKEY? polls without waiting. EKEY>CHAR recognizes 0..255; EKEY>FKEY recognizes special keys, retaining modifier masks. KEY remains byte input. |
| `>NUMBER` | ( ud addr u -- ud2 addr2 u2 ) | Convert digits, returning the part that could not be converted. |
| `S>NUMBER?` | ( addr u -- d flag ) | Convert a string to an integer (double cell) and return whether it succeeded. |
| `>FLOAT` | ( addr u -- flag ) ( f: -- r ) | Convert a string to a floating-point number. The `E` may be omitted. The number is pushed on the floating-point stack only on success. |

## Characters (UTF-8)

Strings are bytes, and characters other than ASCII are kept in them as UTF-8, as in gforth: `S" 日本語"` has the length 9, and `TYPE`, `/STRING`, `COMPARE`, and the other string words work on the bytes. `KEY` gives one byte. `CHAR`, `[CHAR]`, and character literals such as `'日'` give the code point of the first character (`CHAR 日` is 26085), and the words below handle one character at a time.

```forth
S" 日本語" X-WIDTH .            \ 6 (columns on a terminal)
S" 日本語" +X/STRING TYPE        \ 本語
26085 XEMIT                      \ 日
```

| Word | Stack | Description |
| --- | --- | --- |
| `XC-SIZE` | ( xc -- u ) | The number of bytes of xc in UTF-8. |
| `X-SIZE` | ( addr u -- u2 ) | The number of bytes of the first character of the string (1 for an empty string, as in gforth). |
| `XC@+`, `XC@` | ( addr -- addr2 xc ), ( addr -- xc ) | Fetch the character at addr (and the address after it). |
| `XC!+`, `XC!+?` | ( xc addr -- addr2 ), ( xc addr u -- addr2 u2 flag ) | Store xc in UTF-8. `XC!+?` stores it only if it fits in u bytes and returns whether it did. |
| `XC,` | ( xc -- ) | Append xc in UTF-8 to the data space. |
| `XCHAR+`, `XCHAR-` | ( addr -- addr2 ) | The address of the next or of the previous character. |
| `XEMIT` | ( xc -- ) | Display xc. `EMIT` still writes the low 8 bits as one byte. |
| `XKEY`, `XKEY?` | ( -- xc ), ( -- flag ) | Read one character (its bytes from `KEY`), and whether one can be read. A byte that does not continue the character is left for the next read of the input (`KEY`, `ACCEPT`, `READ-LINE`, `INKEY`, ...). |
| `X-WIDTH`, `XC-WIDTH` | ( addr u -- n ), ( xc -- n ) | The columns a string or a character takes on a terminal. `XC-WIDTH` is 0, 1, or 2, or -1 for a character that is not shown (a control or a code point with no character); `X-WIDTH` counts those as 0. |
| `+X/STRING`, `X\STRING-` | ( addr u -- addr2 u2 ), ( addr u -- addr u2 ) | Remove the first or the last character from the string. |
| `-TRAILING-GARBAGE` | ( addr u -- addr u2 ) | Remove an incomplete character from the end of the string. |
| `X@+/STRING` | ( addr u -- addr2 u2 xc ) | Take the first character of the string. |
| `XHOLD` | ( xc -- ) | Add xc to the start of the pictured numeric output. |
| `EKEY>XCHAR` | ( u -- u false \| xc true ) | True for a Unicode scalar character event, false for special keys. |

Standard keyboard constants live in `EKEYS`, searched after FORTH and before ROOT at startup. Use `ONLY FORTH ALSO EKEYS` to restore them after ONLY. EKEYS is also visible in Root, so `ONLY ALSO EKEYS` selects the constants directly. `ALSO GRAPHICS` selects the existing GRAPHICS key values. Standard modifier masks: Shift `0x10000000`, Alt `0x20000000`, Ctrl `0x40000000`. A lone Esc waits up to 50 ms for a recognized sequence; unknown or incomplete sequences preserve their remaining bytes.

Well-formed UTF-8 gives the same values as in gforth, and so do overlong forms and surrogates. Anything else follows one rule: a byte that cannot start a character, a character cut short (by a byte that does not continue it or by the end of the string), or a value above U+10FFFF is U+FFFD, and only the start byte and the bytes that continue it are taken (one byte for a byte that cannot start a character). A code point above U+10FFFF is written as U+FFFD (3 bytes). The widths come from the Unicode Character Database 15.1.0 and are the same as gforth's on Linux (glibc 2.39) for every code point.

On Windows, a console shows and reads UTF-8 while Sigma runs: the output code page is set to UTF-8 (65001) and put back at the end, also after Ctrl+C, and the keys typed are read as UTF-8. Programs started with `SYSTEM` run with the code page the console had before, so they show their messages and their files as without Sigma. File names and `SYSTEM` commands are UTF-8, also on Windows (where they are passed on as UTF-16).

## Number formatting (pictured numeric output)

Between `<<#` and `#>>`, a number is turned into a string one digit at a time from the right end.

```forth
: dollars-and-cents ( u -- )
  0 <<# # # [CHAR] . HOLD #S [CHAR] $ HOLD #> TYPE SPACE #>> ;
1234 dollars-and-cents   \ $12.34
: my-. ( n -- ) S>D SWAP OVER DABS <<# #S ROT SIGN #> TYPE SPACE #>> ;
-123 my-.                \ -123
```

| Word | Stack | Description |
| --- | --- | --- |
| `<#` | ( -- ) | Start a conversion, emptying every hold area, nested ones included. |
| `<<#` | ( -- ) | Start a conversion that can be nested (up to 16 levels). Pair it with `#>>`. |
| `#` | ( ud -- ud2 ) | Convert the lowest digit. |
| `#S` | ( ud -- 0 0 ) | Convert all remaining digits. |
| `HOLD`, `HOLDS` | ( c -- ), ( addr u -- ) | Add a character or a string to the front. |
| `SIGN` | ( n -- ) | Add `-` if n is negative. |
| `#>` | ( ud -- addr u ) | End the conversion and return the string. |
| `#>>` | ( -- ) | Release the hold area started by `<<#`. |

## Other words

```forth
5 0 10 WITHIN .                    \ -1
S" hello" PAD PLACE PAD COUNT TYPE  \ hello
S" abc" S" abd" COMPARE .          \ -1
S" hello world" S" wor" SEARCH . TYPE  \ -1 world
S" hello" 2 /STRING TYPE           \ llo
S" hi   " -TRAILING TYPE           \ hi
S" a,b,c" CHAR , SCAN TYPE         \ ,b,c
S" hello" S" he" STRING-PREFIX? .  \ -1
: GREETING [ S" hi there" ] SLITERAL ;
:NONAME DUP * ; CONSTANT SQUARE
7 SQUARE EXECUTE .                  \ 49
S" HOME" GETENV TYPE
S" dir" SYSTEM
```

| Word | Stack | Description |
| --- | --- | --- |
| `WITHIN` | ( n lo hi -- flag ) | True if lo ≦ n < hi. The range is checked with unsigned differences, so when the upper and lower limits are reversed, the range is treated as one that wraps around. |
| `2>R`, `2R>` | ( x1 x2 -- ), ( -- x1 x2 ) | Move two cells to or from the return stack, keeping their order. |
| `2R@` | ( -- x1 x2 ) | Copy the two cells moved by `2>R`, leaving them on the return stack. |
| `N>R`, `NR>` | ( x1 … xn n -- ), ( -- x1 … xn n ) | Move n cells and their count n to or from the return stack, keeping their order. |
| `ALIGN`, `UNUSED` | ( -- ), ( -- u ) | `ALIGN` rounds HERE up to a multiple of the cell size. `UNUSED` is the number of bytes left in the data area. |
| `PLACE` | ( addr u c-addr -- ) | Store a string at c-addr with its length in the first byte. At most 255 characters. |
| `C" ..."` | ( -- c-addr ) | Used inside a definition; push the address of a string with its length in the first byte (outside a definition, `COMPILE MODE ERROR !`). |
| `BUFFER: name` | ( u -- ) | Allot u bytes of data area; the name pushes its address. The contents are not initialized. |
| `DUMP` | ( addr u -- ) | Show u bytes from addr, 16 bytes to a line, in hexadecimal and as characters (characters other than 32 to 126 show as `.`). Addresses are logical memory addresses. |
| `COMPARE` | ( addr1 u1 addr2 u2 -- n ) | Compare two strings byte by byte from the start, unsigned; return -1 if the first sorts before, 0 if equal, and 1 if after. If one is the start of the other, the shorter one sorts before. |
| `SEARCH` | ( addr1 u1 addr2 u2 -- addr3 u3 flag ) | Find the second string in the first. If found, return the rest of the string from the match and true; if not, the first string and false. An empty second string is found at the start. |
| `/STRING` | ( addr u n -- addr+n u-n ) | Drop the first n characters of a string. It does not check whether n exceeds u (the same as gforth). |
| `-TRAILING` | ( addr u -- addr u' ) | Remove the spaces at the end of a string. Tabs are not removed. |
| `CHAR+`, `CHARS` | ( addr -- addr+1 ), ( n -- n ) | Add one character (1 byte). `CHARS` returns the number of bytes of n characters (n itself). |
| `BOUNDS` | ( addr u -- addr+u addr ) | Turn a string into the end and start of a `DO ... LOOP` (`BOUNDS ?DO I C@ ... LOOP`). |
| `BLANK` | ( addr u -- ) | Set u bytes to spaces. |
| `CMOVE>` | ( from to u -- ) | Copy u bytes one at a time, from the highest address down to the lowest. |
| `SCAN` | ( addr u c -- addr' u' ) | Find the character c and return the rest of the string from there. If it is not found, the length is 0. A space does not match a tab. |
| `SKIP` | ( addr u c -- addr' u' ) | Pass the c's at the start of a string and return the rest. |
| `STR=` | ( addr1 u1 addr2 u2 -- flag ) | True if the two strings are the same. |
| `STRING-PREFIX?` | ( addr1 u1 addr2 u2 -- flag ) | True if the first string starts with the second string. |
| `REPLACES` | ( addr1 u1 addr2 u2 -- ) | Create/update an owned value in case-sensitive MACROS-WORDLIST; warn and retain hard-coded callbacks. |
| `SUBSTITUTE` | ( addr1 u1 addr2 u2 -- addr2 u3 n ) | Execute each macro occurrence once, capturing its output and returned string into the bounded buffer; clip with -78 on overflow. Callback THROW propagates. |
| `UNESCAPE` | ( addr1 u1 addr2 -- addr2 u2 ) | Copy the text into the buffer at addr2 with each `%` doubled, so that `SUBSTITUTE` gives the text back. |
| `+PLACE` | ( addr u c-addr -- ) | Append a string to a counted string. It stops at 255 bytes in all. |
| `SLITERAL` | compile time ( addr u -- ), run time ( -- addr u ) | Used inside a definition; compile a string (up to 255 bytes) into the definition. |
| `STATE` | ( -- addr ) | The address of a cell that holds -1 while compiling and 0 while interpreting. Writing to it does not change the state. |
| `:NONAME ... ;` | ( -- xt ) | Make a definition without a name and push its execution token. |
| `ABORT` | ( -- ) | Empty the stacks and go back to waiting for input. No message is printed. |
| `QUIT` | ( -- ) | Stop what is running and the file being loaded, and go back to waiting for input. The data stack and the floating-point stack are kept. `CATCH` does not catch it (the same as gforth). |
| `ENVIRONMENT?` | ( addr u -- false \| value true ) | Return the value of this system for queries such as `MAX-N`, `MAX-D`, `/HOLD`, `/PAD`, `STACK-CELLS`, `RETURN-STACK-CELLS`, `FLOATING-STACK`, `#LOCALS`, `WORDLISTS`, `MAX-FLOAT`, `ADDRESS-UNIT-BITS`, `FLOORED`, `MAX-CHAR`, and `/COUNTED-STRING`. Any other name (including names of word sets) gives false. |
| `ABORT" ..."` | ( flag -- ) | Used inside a definition; if flag is not 0, print the string and abort (`THROW` of -2). When caught by `CATCH`, it returns -2 and prints nothing. |
| `MS` | ( n -- ) | Wait n milliseconds. |
| `UTIME` | ( -- ud ) | Return the time since January 1, 1970, in microseconds, as a double-cell integer. |
| `TIME&DATE` | ( -- second minute hour day month year ) | Return the local date and time. The month is 1 to 12, and the year is the year of the Common Era. |
| `PAGE` | ( -- ) | Clear the screen and move the cursor to the top left. |
| `AT-XY` | ( x y -- ) | Move the cursor to column x and row y (both from 0). It outputs the same escape sequence as gforth. |
| `ARGC` | ( -- addr ) | A variable holding the number of command-line arguments left, the program's name (argument 0) included. |
| `ARGV` | ( -- addr ) | A variable holding the address of the vector of arguments: one cell per argument, each the address of a string that ends with a NUL byte. |
| `ARG` | ( u -- addr count ) | Command-line argument `u` (0 is the program's name). `0 0` when `u` is not less than `ARGC @`. |
| `SHIFT-ARGS` | ( -- ) | Remove argument 1 from the arguments; argument 0 stays. Nothing happens when only argument 0 is left. |
| `NEXT-ARG` | ( -- addr count ) | Argument 1, removed from the arguments (`1 ARG SHIFT-ARGS`). `0 0` when none is left. |
| `GETENV` | ( addr u -- addr2 u2 ) | Return the value of an environment variable. When it is not set, `0 0`. The result is valid until the next `GETENV`, and a value longer than 3072 bytes gives `STRING TOO LONG !`. |
| `SYSTEM` | ( addr u -- ) | Run the string as a shell command (`cmd.exe` on Windows). The exit code of the command is not returned (it can be fetched with `$?`). When the command cannot be started, `HOST FUNCTION ERROR !` (-265) follows and `$?` keeps its value. On macOS a shell that cannot be run is not an error: the C library reports it as a shell that ended with exit code 127, so `$?` is 32512, as for a command that was not found. |
| `$?` | ( -- n ) | The status of the last `SYSTEM`. On Linux and macOS it is the value returned by `system` (256 times the exit code), as in gforth; on Windows it is the exit code. |
## Local variables

```forth
: SUM3 { a b c -- sum } a b + c + ;
1 2 3 SUM3 .                          \ 6
: COUNTDOWN { n -- } BEGIN n . n 1- TO n n 0= UNTIL ;
5 COUNTDOWN                           \ 5 4 3 2 1
: AREA { F: w F: h -- F: a } w h F* ;
2E 3E AREA F.                         \ 6.
: SWAP2 { W^ a W^ b } b @ a @ ;       \ W^ pushes an address
```

Names written between `{` and `}` let you use the values on the stack by those names. The last name receives the value on the top of the stack.

| Notation | Meaning |
| --- | --- |
| `{ a b -- c }` | Take a and b from the stack. The part from `--` to `}` is a comment. |
| `{ a \| b c }` | b and c after `\|` start at 0 and are not taken from the stack. |
| `W:` (may be omitted), `D:`, `F:`, `C:` | Writing the name pushes a cell, a double-cell integer, a floating-point number, or a character value, respectively. `TO name` changes the value. |
| `XT:` | Writing the name runs the execution token it received. |
| `W^`, `D^`, `F^`, `C^`, `XT^` | Writing the name pushes the address of the place that holds the value. Read and write it with `@`, `!`, `F@`, and so on. |
| `{: a b :}` | The standard Forth notation. The same as `{ }`. |
| `LOCALS\| a b \|` | The older standard Forth notation. The first name (a) receives the top of the stack. |
| `(LOCAL)` | The standard word under these notations, ( addr u -- ): while compiling, it declares a local variable of that name, and `0 0` ends the declarations. The first name declared receives the top of the stack. |

Local variables can also be declared in the middle of a definition or inside a control structure. A name can be used only where every path reaches it through its declaration (the same as gforth). For example, a name declared inside `IF` cannot be used in the `ELSE` part or after `THEN`. A name declared in the body of `BEGIN ... UNTIL` or `DO ... LOOP` can be used after the loop too (a name declared after `?DO` or `WHILE` cannot). In recursive calls, each call has its own values. An address obtained from an address type becomes invalid when the definition is left. Local variables cannot be used outside a definition.

## Files and exceptions

```forth
: MAKE-FILE
  S" data.txt" W/O CREATE-FILE THROW >R
  S" line 1" R@ WRITE-LINE THROW
  S" line 2" R@ WRITE-LINE THROW
  R> CLOSE-FILE THROW ;
: SHOW-FILE ( addr u -- )
  R/O OPEN-FILE THROW
  BEGIN PAD 80 2 PICK READ-LINE THROW
  WHILE CR PAD SWAP TYPE
  REPEAT DROP CLOSE-FILE THROW ;
MAKE-FILE S" data.txt" SHOW-FILE
```

File words push an **ior** (0 for success, an error number otherwise) in addition to their results. Passing it to `THROW` interrupts the processing and prints a message only when there is an error (example: `NO SUCH FILE OR DIRECTORY !`).

| Word | Stack | Description |
| --- | --- | --- |
| `R/O`, `W/O`, `R/W` | ( -- fam ) | The access methods read-only, write-only, and read-write. |
| `OPEN-FILE` | ( addr u fam -- fileid ior ) | Open an existing file. Opening it with `W/O` does not erase its contents. |
| `CREATE-FILE` | ( addr u fam -- fileid ior ) | Create a new file. If it already exists, its contents are emptied. |
| `CLOSE-FILE` | ( fileid -- ior ) | Close a file. |
| `READ-LINE` | ( addr u fileid -- u2 flag ior ) | Read a line of at most u characters and return the number of characters. The line break at the end is not included. At the end of the file, flag is false. |
| `READ-FILE` | ( addr u fileid -- u2 ior ) | Read up to u bytes as they are, line breaks included. At the end of the file, u2 is 0. It can also read from `STDIN` (also on Windows, a pipe or redirection is read as it is; from the console, Enter gives a single line-feed character). |
| `WRITE-LINE` | ( addr u fileid -- ior ) | Write a string and a line break (CR LF on Windows, LF elsewhere). |
| `WRITE-FILE` | ( addr u fileid -- ior ) | Write a string without a line break. |
| `FILE-SIZE` | ( fileid -- ud ior ) | Return the size of the file (in bytes, as a double-cell integer). |
| `REPOSITION-FILE` | ( ud fileid -- ior ) | Move the read and write position. Passing the result of `FILE-SIZE` moves to the end, so you can append. |
| `FILE-POSITION` | ( fileid -- ud ior ) | Return the read and write position. |
| `RESIZE-FILE` | ( ud fileid -- ior ) | Cut the file to ud bytes, or extend it with zero bytes. The read and write position does not change. |
| `FLUSH-FILE` | ( fileid -- ior ) | Write what is buffered to the file. Output to `STDOUT` is kept and written when input is read, before `MS`, `SYSTEM`, and output to `STDERR`, at the end of each line on a terminal, when the buffer fills, and at normal exit. For progress text without a newline (including updates using `13 EMIT`), use `STDOUT FLUSH-FILE THROW` to display it immediately. Forced termination or a crash can lose buffered output. To make an open file's contents available to a command run by `SYSTEM`, explicitly flush that file first. |
| `DELETE-FILE` | ( addr u -- ior ) | Delete the named file. |
| `RENAME-FILE` | ( addr1 u1 addr2 u2 -- ior ) | Rename the file of the first name to the second name. If a file of the second name exists, it is replaced (also on Windows). |
| `FILE-STATUS` | ( addr u -- x ior ) | If the named file exists, ior is 0 and x is the way it can be opened (`R/O`, `W/O`, `R/W`). If not, ior is -514. |
| `BIN` | ( fam -- fam' ) | Ask for a binary file. Files are always read and written as bytes, so the behavior does not change. |
| `INCLUDE-FILE` | ( fileid -- ) | Interpret the open file, then close it. In error messages, the file name is shown as `*file*`. |
| `SLURP-FILE` | ( addr u -- addr' u' ) | Read all of the named file as it is, line breaks included, into an area allocated with `ALLOCATE`. Free it with `FREE` when you are done. If the file cannot be opened, it does `THROW`. |
| `STDIN`, `STDOUT`, `STDERR` | ( -- fileid ) | The file numbers of standard input, standard output, and standard error. |
| `THROW` | ( n -- ) | If n is 0, do nothing. If -1, the same as `ABORT`. Otherwise, unless `CATCH` catches it, it is reported as an error and Sigma goes back to waiting for input. |
| `CATCH` | ( xt -- 0 \| n ) | Run xt; push 0 if it ends normally, or the number of a `THROW` or an error that occurred. On an exception, the stack depth is restored to that at the time of CATCH. Stack underflow is -4, division by zero is -10, and an undefined word is -13. |

Up to 64 files can be open at once. Files still open at exit are closed. `CATCH` can catch `THROW` (see the table above).

## Dynamic memory and dynamic strings

```forth
VARIABLE MYSTRING
S" Hello, World!" MYSTRING $!
7 MYSTRING $!LEN  S" land" MYSTRING $+!  '!' MYSTRING C$+!
MYSTRING $.                     \ Hello, land!
VARIABLE NAMES
S" Alice" 0 NAMES $[]!  S" Bob" 1 NAMES $[]!
NAMES $[].                      \ prints Alice and Bob, one per line
100 CELLS ALLOCATE THROW  FREE THROW
```

A string variable is made with `VARIABLE`. Its contents are placed on the heap and are allocated and freed automatically to fit the length.

| Word | Stack | Description |
| --- | --- | --- |
| `ALLOCATE` | ( u -- addr ior ) | Allocate an area of u bytes. If there is not enough memory, ior is -524. |
| `FREE` | ( addr -- ior ) | Free an area allocated with `ALLOCATE`. |
| `RESIZE` | ( addr u -- addr2 ior ) | Change the size of an area. The contents are kept, and the address may change. |
| `$!` | ( addr u $var -- ) | Store a string in a string variable. |
| `$@`, `$@LEN` | ( $var -- addr u ), ( $var -- u ) | Return the string, or its length. For an empty variable, `0 0` and `0`. |
| `$!LEN` | ( u $var -- ) | Change the length. The added part is 0. |
| `$+!`, `C$+!` | ( addr u $var -- ), ( c $var -- ) | Append a string, or one character, to the end. |
| `$.` | ( $var -- ) | Print the string. |
| `$INS`, `$OVER` | ( addr u $var off -- ) | Insert at, or overwrite from, character position off. |
| `$DEL` | ( $var off u -- ) | Delete u characters from character position off. |
| `$FREE`, `$INIT` | ( $var -- ) | Free the string and set the variable to 0, or make it an empty string. |
| `$SPLIT` | ( addr u c -- addr u1 addr2 u2 ) | Split a string before and after the first character c. |
| `$ITER` | ( $var c xt -- ) | Run xt on each part ( addr u ) separated by the character c. |
| `$TMP` | ( xt -- addr u ) | Run xt and return what it printed as a string. |
| `$SUBSTITUTE` | ( addr1 u1 -- addr2 u2 n ) | `SUBSTITUTE` into a string of its own, one of those `$TMP` uses in turn. |
| `$UNESCAPE` | ( addr1 u1 -- addr2 u2 ) | `UNESCAPE` into a string of its own, one of those `$TMP` uses in turn. |
| `$EXEC` | ( xt $var -- ) | Run xt and append what it prints to the end of the dynamic string. The output goes back to where it was even if xt does `THROW`. |
| `$+!LEN` | ( u $var -- addr ) | Lengthen the string by u bytes and return the address of the added part. |
| `$OFF` | ( $var -- ) | The same as `$FREE` (the old name in gforth). |
| `$VARIABLE name`, `$[]VARIABLE name` | ( -- ) | Make a variable for a dynamic string or a string array. The same as `VARIABLE`. |
| `$[]!`, `$[]@` | ( addr u n $[]var -- ), ( n $[]var -- addr u ) | Store into, or fetch, element n of a string array. |
| `$[]#`, `$[].` | ( $[]var -- n ), ( $[]var -- ) | Return the number of elements, or print every element, one per line. |
| `$[]MAP` | ( $[]var xt -- ) | Run xt on each element ( addr u ). |
| `$[]FREE` | ( $[]var -- ) | Free every element and the array. |
| `$[]SLURP`, `$[]SLURP-FILE` | ( fileid $[]var -- ), ( addr u $[]var -- ) | Read a file into an array, one line per element. |
| `$[]+!`, `$+[]!` | ( addr u n $[]var -- ), ( addr u $[]var -- ) | Append to the end of string n of an array. `$+[]!` places the string as a new last element. |
| `$SLURP-FILE` | ( addr u $var -- ) | Read all of the named file into a dynamic string, replacing its previous contents. |
| `$+SLURP-FILE` | ( addr u $var -- ) | Append all of the named file to the end of a dynamic string. |
| `$SLURP`, `$+SLURP` | ( fileid $var -- ) | Read an open file from the current position to the end, replacing the dynamic string (`$+SLURP` appends to it). The file is not closed. |
| `$SLURP-LINE` | ( fileid $var -- flag ) | Read the next line (without its line break) into a dynamic string. At the end of the file, flag is 0 and the string is empty. |

The heap is as large as the `-m` size, 32 MiB by default (see [Memory and stack sizes](#memory-and-stack-sizes)). An executable made with `SAVESYS` also keeps the contents of the heap, but `LOAD-DICTIONARY` does not carry them over.

## Dictionary search and input parsing

```forth
: SQUARE ( n -- n^2 ) DUP * ;
SEE SQUARE                         \ shows : SQUARE / DUP * / ;
S" DUP" FIND-NAME NAME>STRING TYPE \ DUP
: SHOW BL WORD FIND IF EXECUTE . ELSE COUNT TYPE ." ?" THEN ;
42 CONSTANT ANSWER
SHOW ANSWER                        \ 42
```

When exchanging saved images with versions from before short-call inlining, `SEE` can display the same executable definition differently. An older version reading a newer image may show extra `BRANCH` operations or an empty `ELSE`. The current version reading an older image may omit an empty `ELSE` or a forward branch to the next operation. These display differences do not by themselves indicate changed execution; `SEE` is not a source backup.

In a definition, `0<>` `0>` `<=` `>=` `U<` `MIN` `MAX` `ABS` `?DUP` `-ROT` are compiled as several fast operations instead of a call. `SEE`, the debugger, and the backtrace show the word itself. Compiled this way, `MIN` and `MAX` need two free places on the data stack, and `U<`, `0>`, `ABS`, and `?DUP` need one; without them they give STACK OVER FLOW. A definition also uses more of the code area (0.2 to 3.2% in six programs). `INLINE-OFF` of EXTENSION compiles them as calls ([extension manual](EXTENSION.md)).

| Word | Stack | Description |
| --- | --- | --- |
| `SEE name` | ( -- ) | Show the contents of a definition. A colon definition is rebuilt from its operation stream, so it does not match the source exactly. |
| `FIND-NAME` | ( addr u -- nt \| 0 ) | Find a name in the dictionary and return its name token. If it is not found, 0. |
| `NAME>INT` | ( nt -- xt ) | Get the execution token from a name token. |
| `NAME>STRING` | ( nt -- addr u ) | Return the name as a string. The result stays valid for up to 8 calls. |
| `WORD` | ( c -- c-addr ) | Read the next word delimited by the character c from the input, and return it as a counted string. |
| `SYNONYM new old` | ( -- ) | Make another name for the old word. If the old word is immediate, the new name is immediate too, and `TO` and `>BODY` also act on the old word. |
| `TRAVERSE-WORDLIST` | ( xt wid -- ) | Run xt ( nt -- flag ) for each word of the word list, newest first, passing its name token. It stops when false is returned. |
| `NAME>INTERPRET` | ( nt -- xt ) | The same as `NAME>INT`. |
| `LATEST` | ( -- nt ) | The name token of the newest word; 0 when the newest definition has no name. |
| `LATESTXT` | ( -- xt ) | The execution token of the newest definition, with or without a name. |
| `>NAME` | ( xt -- nt \| 0 ) | The name token of the word with that execution token; 0 when it has no name. |
| `ID.`, `.NAME` | ( nt -- ) | Show the name of the word, and a space. The two are the same. |
| `ALIAS` | ( xt "name" -- ) | Define name to do what xt does; `' name` gives xt. The new word is not immediate. |
| `FIND` | ( c-addr -- c-addr 0 \| xt 1 \| xt -1 ) | Find the name given as a counted string. 1 for an immediate word, -1 for others. TO, IS, +TO and ACTION-OF are searchable dictionary words with immediate flag1. |
| `PARSE` | ( c -- addr u ) | Return the rest of the input up to the character c. |
| `SOURCE` | ( -- addr u ) | The address and length of the current input line (the string for `EVALUATE`, the full 1024-byte buffer for block input). |
| `>IN` | ( -- addr ) | The address of the cell that holds the position to read next in the input line (bytes from the start). Changing it moves the reading position (a value at or beyond the length of the line skips the rest of the line, and a negative value gives `STRING TOO LONG !`). |
| `SOURCE-ID` | ( -- n ) | 0 for the terminal, -1 for `EVALUATE`, 2 for block input, or the loaded file ID. |
| `REFILL` | ( -- flag ) | Read the next line from the terminal or from the file being loaded, make it the input, and return true. False at EOF and inside `EVALUATE`. Block input selects the next block; an invalid next block throws. |
| `SAVE-INPUT`, `RESTORE-INPUT` | ( -- x1 ... xn n ), ( x1 ... xn n -- flag ) | Save and restore input position: block input uses block-number cursor 2; other sources use source-id cursor mark line-number 4. flag is false when it could go back. For a file, the saved line is read again; for the terminal and `EVALUATE`, it can go back only within the same line. |
| `PARSE-NAME` | ( "name" -- addr u ) | Pass spaces and tabs, and return the next name in the input. At the end of the line, the length is 0. |

`WORD`, `PARSE`, and `PARSE-NAME` read the rest of the line on which the word is written. They do not cross source buffers; for block input the buffer is the entire 1024-byte block.

## Word lists and conditional compilation

```forth
VOCABULARY MY-WORDS
ONLY FORTH ALSO MY-WORDS DEFINITIONS
: HELLO ." Hello, My Words!" ;
ORDER                \ MY-WORDS Forth Root     MY-WORDS
ONLY FORTH DEFINITIONS
HELLO                \ HELLO ? (no longer visible)
WORDLIST CONSTANT UTIL
UTIL SET-CURRENT : TWICE 2 * ; FORTH DEFINITIONS
UTIL >ORDER 5 TWICE .   \ 10
1 [IF] ." yes" [ELSE] ." no" [THEN]
```

Words belong to word lists, and they are looked up in the word lists arranged in the search order. New words go into the current word list (the word list for definitions). At start-up, the search order is `Forth Forth Root`, and the current word list is `Forth`.

| Word | Stack | Description |
| --- | --- | --- |
| `VOCABULARY name` | ( -- ) | Make a word list. Running the name replaces the first entry of the search order with that word list. |
| `WORDLIST` | ( -- wid ) | Make an unnamed word list and return its number. |
| `FORTH`, `FORTH-WORDLIST` | ( -- ), ( -- wid ) | Make Forth the first entry of the search order, or return the number of Forth. |
| `ONLY` | ( -- ) | Reduce the search order to the minimum (`Root Root`). It is usually followed by `FORTH`. |
| `ALSO`, `PREVIOUS` | ( -- ) | Duplicate the first entry of the search order, or remove the first entry. |
| `>ORDER` | ( wid -- ) | Put a word list first in the search order. |
| `DEFINITIONS` | ( -- ) | Make the first word list of the search order the current word list. |
| `GET-CURRENT`, `SET-CURRENT` | ( -- wid ), ( wid -- ) | Get, or change, the current word list. |
| `GET-ORDER`, `SET-ORDER` | ( -- wid... n ), ( wid... n -- ) | Get, or set, the search order. `-1 SET-ORDER` is the same as `ONLY`. |
| `ORDER` | ( -- ) | Show the search order and, after some spaces, the current word list. |
| `SEARCH-WORDLIST` | ( addr u wid -- 0 \| xt 1 \| xt -1 ) | Find a name in one word list only. |
| `[IF]`, `[ELSE]`, `[THEN]` | ( flag -- ), ( -- ), ( -- ) | If flag is 0, skip the input up to `[ELSE]` or `[THEN]`. They also work across lines. |
| `[DEFINED] name`, `[UNDEFINED] name` | ( -- flag ) | Return whether the name is found in the search order. |
| `[IFDEF] name`, `[IFUNDEF] name`, `[ENDIF]` | ( -- ) | The same as `[DEFINED] name [IF]` and `[UNDEFINED] name [IF]`. `[ENDIF]` is the same as `[THEN]`. |
| `[DO]` … `[LOOP]`, `[?DO]`, `[+LOOP]`, `[I]` | ( limit start -- ), ( n -- ), ( -- n ) | Repeat a range of the input while interpreting (the same as gforth). `[?DO]` does not run at all when limit and start are equal. `[I]` is the index of the innermost `[DO]` or `[FOR]`. In a file they also work across lines. |
| `[BEGIN]` … `[UNTIL]`, `[AGAIN]`, `[WHILE]` … `[REPEAT]` | ( flag -- ) and so on | Indefinite loops while interpreting. |
| `[FOR]` … `[NEXT]` | ( n -- ) | Repeat n+1 times, with the index going down from n to 0. |

The search order has up to 16 entries. `WORDS` shows only the words of the first word list in the search order. Even after `ONLY`, `FORTH`, `ONLY`, `ALSO`, `ORDER`, and the like can be used. TO, IS, +TO and ACTION-OF follow the search order and can be shadowed by new definitions.

## Loading source files

```forth
INCLUDE mylib.fs          \ loads and runs the file
REQUIRE mylib.fs          \ loads the file if it has not been loaded yet
S" mylib.fs" INCLUDED? .  \ -1 (already loaded)
LOCATE SQUARE             \ shows mylib.fs:2 and the lines of the definition
MARKER SAFE  : TEMP ." Hello" ;  SAFE   \ TEMP is removed
```

| Word | Stack | Description |
| --- | --- | --- |
| `INCLUDE filename` | ( -- ) | Load the file line by line and run it. |
| `INCLUDED` | ( addr u -- ) | Load the file named by the string. |
| `REQUIRE filename`, `NEEDS filename` | ( -- ) | Load the file only if it has not been loaded yet. |
| `REQUIRED` | ( addr u -- ) | The string version of `REQUIRE`. |
| `INCLUDED?` | ( addr u -- flag ) | True if the file has been loaded. |
| `SOURCEFILENAME` | ( -- addr u ) | The name of the file being loaded. At the terminal, `*the terminal*`. |
| `SOURCELINE#` | ( -- u ) | The number of the line being loaded. At the terminal, 0. |
| `LOCATE name` | ( -- ) | Show the file and line where the word was defined, and the contents of the definition. |
| `WHERE name` | ( -- ) | List the places in the loaded files where the word was used, in the form `file:line:column: text of the line` (as in gforth, each line is 80 columns wide, with a serial number at the right end). This includes places where the name was looked up by `'` or `[DEFINED]`. Uses at the terminal or in an `EVALUATE` string are not recorded. |
| `MARKER name` | ( -- ) | Running the name removes that word and the definitions after it, and marks the files loaded after it as not loaded. |

`FPATH` is set at startup (see below), so this paragraph applies after `FPATH CLEAR-PATH`. With empty `FPATH`, file names are relative to the current directory and `REQUIRE` compares raw names, so `./a.fs` and `a.fs` are distinct. When an error occurs while loading, it is shown with the file name and line number, as in `mylib.fs:3: ...`. A definition started in a file must be finished in the same file. Nesting goes up to 8 levels, and up to 64 files can be recorded.

`FPATH ( -- owner )` returns a dynamic-string owner for optional source search. For example, `FPATH PATH= ~+|lib` searches cwd then `lib`; use `FPATH .PATH` to display it, `FPATH PATH+ other` to append, and `FPATH CLEAR-PATH` to restore legacy loading. At startup `FPATH` is `~+`, then `include` in the directory of the executable (started through a symbolic link to the executable, the directory the link points into), so `REQUIRE nes-apu.fs` loads the library in `include` wherever Sigma starts. An executable made by `SAVESYS` keeps the `FPATH` saved in its image instead, and a build without the file words (`-Dfiles=false`) sets nothing. No environment variable sets it. `zig build` copies `include` to `zig-out/bin/include`. A nonempty configuration uses the same lookup as `OPEN-PATH-FILE`: `./` is relative to the current source file (cwd outside files), ordinary names follow configured order, an empty component ends search, and there is no extra fallback.

Configured `REQUIRE` opens first and compares the returned lexically normalized spelling. A duplicate handle is closed; a removed file can therefore cause an error even when previously loaded. No symlink, inode or case-fold identity is used, and relative/absolute spellings can remain distinct. `INCLUDED?` queries the exact recorded spelling. Source names remain limited to255 bytes. `SAVE`/full restoration retains the setting; `LOAD-DICTIONARY` preserves the destination setting, including for imported words referring to `FPATH`.

## Graphics and sound

The graphics words (`REQUIRE-GRAPHICS`: an image in memory, more images to copy between, image files, text, Tcl/Tk, keys, the mouse, and animation; `REQUIRE-GUI`: buttons, fields, lists, menus, and dialogs; `REQUIRE-GAME`: sprites, tile maps, palettes, and effects on rows) and the sound words (`REQUIRE-AUDIO`: MSX BASIC's `PLAY`, `SOUND`, and `BEEP`, sound chips, recorded sound, and modules) are extensions of this port. They are described in the [graphics and sound manual](GRAPHICS_AND_SOUND.md).

Drawing updates an image in memory. `SHOW` selects a native Windows, Linux/X11 or macOS AppKit window, then Tk, then terminal output; see [backend availability](GRAPHICS_AND_SOUND.md#where-the-display-and-window-words-work). Sound runs on a separate audio worker; PCM streams feed the same mixer as music and effects. Load with `REQUIRE-GRAPHICS ALSO GRAPHICS` or `REQUIRE-AUDIO ALSO AUDIO`. See the [graphics examples](GRAPHICS_AND_SOUND.md#graphics) and [PCM stream example](GRAPHICS_AND_SOUND.md#pcm-streams).

On a terminal, Ctrl+C during EKEY/EKEY? raises `UserInterrupt` (THROW -28), as selected by the user after comparison with Gforth. A byte 3 from a pipe/file remains character value 3. GRAPHICS input behavior is unchanged.

## Standard block storage

`LOAD` executes a numbered block; dictionary images use `LOAD-DICTIONARY filename`.

| Words | Stack effect | Behavior |
|---|---|---|
| `BLOCK`, `BUFFER` | `( u -- addr )` | Read 1024 bytes into one of 32 buffers; BUFFER also reads existing contents. |
| `UPDATE` | `( -- )` | Mark the most recently selected buffer modified. |
| `SAVE-BUFFERS`, `FLUSH`, `EMPTY-BUFFERS` | `( -- )` | Save changes; save and unassign; discard without saving. |
| `BLK`, `SCR` | `( -- addr )` | Current input block (zero otherwise); last block shown by LIST. |
| `LOAD`, `THRU`, `LIST` | `( u -- )`, `( first last -- )`, `( u -- )` | Execute one block; execute an inclusive range; display 16 numbered lines of 64 characters. |

The default file is `blocks.fb` in the working directory, opened or created on first access. Missing bytes at EOF are filled with spaces. Existing filesystem holes contain NUL bytes, as in Gforth; they are not executable blank blocks. Initialize a block explicitly with `1 BLOCK 1024 BL FILL UPDATE` before using it as blank source. Existing read-only block files can be read; saving modifications throws a permission error. BLOCK/BUFFER accept 0 through 0x1fffff; LOAD/THRU require 1 through 0x1fffff. Invalid numbers throw -35. A reversed THRU range executes no blocks. Buffers share a slot when their numbers have the same remainder modulo 32; replacing a modified buffer saves it first. Call UPDATE after editing. File errors propagate as ior throws, retaining dirty buffers when saving fails.

During LOAD, SOURCE-ID is 2 and SOURCE contains 1024 bytes. Backslash comments end at the next 64-character boundary. REFILL selects the next block. SAVE-INPUT returns `( blk cursor 2 )`; RESTORE-INPUT accepts that form during block input. Nested LOAD and THROW restore the caller's input and BLK. EVALUATE temporarily sets BLK to zero.

BYE and normal EOF termination save changes, including executables made with SAVESYS. Writeback failures are reported; a batch process exits with status 1. Unsaved changes are not guaranteed after abnormal termination, including an uncaught error in `-e` or a source file, or termination by a signal. Runtime block buffers and source snapshots are excluded from dictionary images; dictionary restore within a process preserves that process's unsaved buffers. The reserved runtime area is 40 KiB before dictionary data. USE and other Gforth-specific block extensions remain unimplemented.

## Saving the dictionary and stand-alone executables

`SAVE` and `LOAD-DICTIONARY` of this port handle a dictionary image of the user-defined words. They differ from the edit-buffer operations of the book.

```forth
SAVE words.sigma
LOAD-DICTIONARY words.sigma
```

`LOAD-DICTIONARY` adds the saved user-defined words to the end of the current dictionary. For words with the same name, the newly loaded definitions take precedence. Dictionary images in the earlier formats (`SIGIMG44` and earlier) and damaged dictionary images cannot be loaded (`INVALID IMAGE !`): the input area moved in front of the dictionary, which changed the layout of the memory. This version saves `SIGIMG45`. A dictionary that has loaded the graphics words with `REQUIRE-GRAPHICS` is saved as `SIGIMG46`; this stays so even after the graphics words are removed with `FORGET` or a `MARKER`. A dictionary that has loaded the audio words with `REQUIRE-AUDIO` is saved as `SIGIMG47`, with or without the graphics words. Versions up to 0.8.0 cannot load any of them. An image records the `-m` and `-l` sizes it was saved with; `LOAD-DICTIONARY` also reads an image saved by a Sigma with other sizes. A dictionary image has a checksum, so accidental damage is found before loading. Load only files made by `SAVE` or `SAVESYS` of Sigma. Execution tokens stored in constants or variables (such as the result of `:NONAME`), and execution tokens or addresses compiled into a definition with `LITERAL` (such as `[ ' X ] LITERAL`), may point to another word or place after `LOAD-DICTIONARY` into a dictionary that already has user-defined words. Execution tokens compiled with `['] X` are relocated correctly. SAVESYS preserves word IDs, but does not guarantee preservation of raw heap addresses.

Images created before the S01 builtin and memory-layout changes are rejected; recreate them with this build. Explicitly typed references and reachable heap objects are persisted and relocated by SIGIMG45/46/47; raw cells are not inferred to be addresses. See [P03 implementation and validation](../development/P03_IMPLEMENTATION.md).

`SAVESYS` makes a stand-alone executable for the running environment that contains the current dictionary, the compiled definitions, and the data.

```forth
SAVESYS demo.exe
```

Without an APP-ENTRY! registration, the generated file starts with that dictionary and takes the same command-line arguments as Sigma (see [Starting and input](#starting-and-input)): without arguments it opens the interactive prompt. With a registered entry, see [Saved application autostart](#saved-application-autostart). The generated file is for the same runtime environment as the one that made it. It starts with the `-m` and `-l` sizes it was saved with: the stack sizes (`-d`, `-r`, `-f`) can be given, but `-m` or `-l` ends it with exit status 1 and `A SAVED PROGRAM KEEPS ITS MEMORY LAYOUT !`.

## Registered words

For individual stack effects, behavior descriptions, syntax and optional-library words, see the [complete word reference](../word-reference/WORD_REFERENCE.md) and its [reading guide and examples](../word-reference/WORD_REFERENCE_GUIDE.md).

The following table lists the built-in words registered at start-up and listed by `WORDS`. Usage forms for parsing words also appear under "Syntax and defining forms" below. User definitions are not included.

| Category | Registered words |
| --- | --- |
| Stack operations | `DROP`, `DUP`, `SWAP`, `OVER`, `ROT`, `-ROT`, `NIP`, `TUCK`, `PICK`, `ROLL`, `2DUP`, `2DROP`, `2SWAP`, `2OVER`, `DEPTH`, `>R`, `R>`, `R@`, `2>R`, `2R>`, `2R@`, `?DUP`, `2ROT`, `N>R`, `NR>`, `2NIP`, `2TUCK`, `THIRD`, `FOURTH`, `RDROP`, `2RDROP` |
| Arithmetic | `+`, `-`, `*`, `/`, `MOD`, `/MOD`, `*/`, `*/MOD`, `MINUS`, `NEGATE`, `ABS`, `1+`, `1-`, `2*`, `2/`, `MAX`, `MIN`, `UNDER+` |
| Comparison, logic, and bits | `=`, `<>`, `<`, `>`, `<=`, `>=`, `NOT`, `0=`, `0<`, `0>`, `0>=`, `0<=`, `0<>`, `AND`, `OR`, `XOR`, `COM`, `INVERT`, `NAND`, `NOR`, `SWAB`, `LSHIFT`, `RSHIFT`, `ROL`, `ROR`, `TRUE`, `FALSE`, `U<`, `U>`, `U<=`, `U>=`, `UMAX`, `UMIN` |
| Constants and address arithmetic | `BL`, `CELL`, `CELLS`, `CELL+`, `ALIGNED`, `ALIGN`, `UNUSED`, `WITHIN`, `BUFFER:`, `DUMP` |
| Memory and arrays | `@`, `!`, `,`, `C,`, `C@`, `C!`, `+!`, `1+!`, `1-!`, `OSET`, `ON`, `OFF`, `?`, `A@`, `A!`, `ERASE`, `FILL`, `MOVE`, `CMOVE`, `HERE`, `ALLOT`, `CELL-` |
| Loops | `I`, `J`, `K`, `LEAVE`, `UNLOOP` |
| Input and output | `.`, `U.`, `.R`, `U.R`, `C.`, `.S`, `ECHO`, `EMIT`, `CR`, `SPACE`, `SPCES`, `SPACES`, `TYPE`, `INPUT`, `EMIT?` |
| Number base | `HEX`, `DEC`, `DECIMAL`, `OCT`, `BASE` |
| Definition helpers, dictionary, and execution | `<BUILDS`, `CREATE`, `IMMEDIATE`, `WORDS`, `BYE`, `LOAD-DICTIONARY`, `SAVE`, `SAVESYS`, `APP-ENTRY!`, `APP-ENTRY@`, `APP-ENTRY-OFF`, `EXECUTE`, `SEE`, `FIND`, `FIND-NAME`, `NAME>INT`, `NAME>STRING`, `MARKER`, `LOCATE`, `WHERE`, `PERFORM`, `NOOP`, `DEFER`, `DEFER!`, `DEFER@`, `DEFERS`, `COMPILE,`, `[COMPILE]`, `NAME>COMPILE`, `COMP'`, `[COMP']`, `POSTPONE,`, `COMPILE-ONLY`, `RESTRICT`, `EXECUTE-EXIT`, `SELECT`, `[NOOP]`, `+DO`, `U+DO`, `-DO`, `U-DO`, `-[DO`, `U-[DO`, `-LOOP`, `FOR`, `NEXT`, `MEM+DO`, `MEM-DO`, `ARRAY>MEM`, `I'`, `DELTA-I`, `CS-DROP`, `DONE`, `?DUP-IF`, `?DUP-0=-IF`, `[:`, `;]`, `NONAME`, `IN-COLON-DEF?`, `]]`, `TO`, `IS`, `+TO`, `ACTION-OF`, `BEGIN-STRUCTURE`, `END-STRUCTURE`, `+FIELD`, `FIELD:`, `CFIELD:`, `FFIELD:`, `SFFIELD:`, `DFFIELD:`, `STRUCT`, `FIELD`, `END-STRUCT`, `CELL%`, `CHAR%`, `FLOAT%`, `DOUBLE%`, `SFLOAT%`, `DFLOAT%`, `%SIZE`, `%ALIGNMENT`, `%ALIGN`, `%ALLOT`, `%ALLOC`, `%ALLOCATE`, `LATEST`, `LATESTXT`, `>NAME`, `ID.`, `.NAME`, `ALIAS` |
| Control structures (immediate words) | `IF`, `ELSE`, `AHEAD`, `THEN`, `CS-PICK`, `CS-ROLL`, `ENDIF`, `BEGIN`, `END`, `UNTIL`, `AGAIN`, `WHILE`, `REPEAT`, `DO`, `?DO`, `LOOP`, `+LOOP`, `DOES>`, `CASE`, `OF`, `?OF`, `ENDOF`, `CONTOF`, `ENDCASE`, `NEXT-CASE`, `EXIT`, `?EXIT`, `?LEAVE`, `RECURSE` |
| Floating-point stack | `FDROP`, `FDUP`, `FSWAP`, `FOVER`, `FROT`, `F-ROT`, `FNIP`, `FTUCK`, `FPICK`, `FDEPTH`, `F.S` |
| Floating-point arithmetic and functions | `F+`, `F-`, `F*`, `F/`, `FNEGATE`, `FMINUS`, `FABS`, `FMAX`, `FMIN`, `FSQRT`, `FEXP`, `FLN`, `FSIN`, `FCOS`, `FTAN`, `FSINCOS`, `FASIN`, `FACOS`, `FATAN`, `FATAN2`, `FSINH`, `FCOSH`, `FTANH`, `FASINH`, `FACOSH`, `FATANH`, `FEXPM1`, `FLNP1`, `FLOG`, `FALOG`, `F**`, `FLOOR`, `FTRUNC`, `FROUND` |
| Floating-point comparison | `F=`, `F<>`, `F<`, `F>`, `F<=`, `F>=`, `F0=`, `F0<>`, `F0<`, `F0>`, `F0<=`, `F0>=`, `F~` |
| Floating-point memory, conversion, and input/output | `F@`, `F!`, `F,`, `FA@`, `FA!`, `F+!`, `F?`, `FLOATS`, `FLOAT+`, `DF@`, `DF!`, `DFLOATS`, `DFLOAT+`, `SF@`, `SF!`, `SFLOATS`, `SFLOAT+`, `FALIGN`, `FALIGNED`, `DFALIGN`, `DFALIGNED`, `SFALIGN`, `SFALIGNED`, `S>F`, `F>S`, `F.`, `FE.`, `FS.`, `REPRESENT`, `PRECISION`, `SET-PRECISION`, `FINPUT`, `F.RDP`, `F>STR-RDP`, `F>BUF-RDP` |
| Double-cell integers | `S>D`, `D>S`, `D+`, `D-`, `DNEGATE`, `DABS`, `D0=`, `D0<`, `D0<=`, `D0<>`, `D0>`, `D0>=`, `D=`, `D<`, `D<=`, `D<>`, `D>`, `D>=`, `DU<`, `DU<=`, `DU>`, `DU>=`, `DMAX`, `DMIN`, `D2*`, `D2/`, `M+`, `M*/`, `D.`, `D.R`, `M*`, `UM*`, `UM/MOD`, `FM/MOD`, `SM/REM`, `2@`, `2!`, `2VALUE`, `2LITERAL`, `D>F`, `F>D` |
| Strings and input | `COUNT`, `PAD`, `ACCEPT`, `EVALUATE`, `KEY`, `KEY?`, `>NUMBER`, `S>NUMBER?`, `>FLOAT`, `WORD`, `PARSE`, `PARSE-NAME`, `SOURCE`, `>IN`, `SOURCE-ID`, `REFILL`, `SAVE-INPUT`, `RESTORE-INPUT`, `EKEY`, `EKEY?`, `EKEY>CHAR`, `XC-SIZE`, `X-SIZE`, `XC@+`, `XC@`, `XC!+`, `XC!+?`, `XC,`, `XCHAR+`, `XCHAR-`, `XEMIT`, `XKEY`, `XKEY?`, `X-WIDTH`, `XC-WIDTH`, `+X/STRING`, `X\STRING-`, `-TRAILING-GARBAGE`, `X@+/STRING`, `XHOLD`, `EKEY>XCHAR` |
| Number formatting | `<#`, `<<#`, `#`, `#S`, `#>`, `#>>`, `HOLD`, `HOLDS`, `SIGN` |
| String storage, comparison, state, and abort | `PLACE`, `+PLACE`, `COMPARE`, `SEARCH`, `/STRING`, `-TRAILING`, `CHAR+`, `CHARS`, `BOUNDS`, `BLANK`, `CMOVE>`, `SCAN`, `SKIP`, `STR=`, `STRING-PREFIX?`, `SLITERAL`, `STATE`, `ABORT`, `SUBSTITUTE`, `REPLACES`, `UNESCAPE` |
| Time, screen, and OS | `MS`, `UTIME`, `TIME&DATE`, `PAGE`, `AT-XY`, `GETENV`, `ARGC`, `ARGV`, `ARG`, `SHIFT-ARGS`, `NEXT-ARG`, `SYSTEM`, `ENVIRONMENT?`, `QUIT` |
| Word lists and conditional compilation | `ONLY`, `ALSO`, `PREVIOUS`, `FORTH`, `DEFINITIONS`, `SYNONYM`, `TRAVERSE-WORDLIST`, `NAME>INTERPRET`, `ORDER`, `GET-ORDER`, `SET-ORDER`, `>ORDER`, `GET-CURRENT`, `SET-CURRENT`, `VOCABULARY`, `WORDLIST`, `FORTH-WORDLIST`, `SEARCH-WORDLIST`, `[IF]`, `[ELSE]`, `[THEN]`, `[DEFINED]`, `[UNDEFINED]`, `[IFDEF]`, `[IFUNDEF]`, `[ENDIF]`, `[DO]`, `[?DO]`, `[LOOP]`, `[+LOOP]`, `[I]`, `[BEGIN]`, `[UNTIL]`, `[AGAIN]`, `[WHILE]`, `[REPEAT]`, `[FOR]`, `[NEXT]` |
| Loading source | `INCLUDE`, `INCLUDED`, `REQUIRE`, `REQUIRED`, `NEEDS`, `INCLUDED?`, `SOURCEFILENAME`, `SOURCELINE#` |
| Files and exceptions | `THROW`, `CATCH`, `R/O`, `W/O`, `R/W`, `STDIN`, `STDOUT`, `STDERR`, `OPEN-FILE`, `CREATE-FILE`, `CLOSE-FILE`, `READ-LINE`, `READ-FILE`, `FILE-POSITION`, `RESIZE-FILE`, `FLUSH-FILE`, `DELETE-FILE`, `RENAME-FILE`, `FILE-STATUS`, `BIN`, `INCLUDE-FILE`, `WRITE-LINE`, `WRITE-FILE`, `FILE-SIZE`, `SLURP-FILE`, `REPOSITION-FILE` |
| Defining words and compilation | `:`, `;`, `VARIABLE`, `VAR`, `FVARIABLE`, `2VARIABLE`, `CONSTANT`, `CONST`, `FCONSTANT`, `2CONSTANT`, `VALUE`, `FVALUE`, `ARRAY`, `FARRAY`, `'`, `>BODY`, `LITERAL`, `FLITERAL`, `(LOCAL)` |
| Constants and help | `PI`, `HELP`, `LICENSE` |
| Dynamic memory and dynamic strings | `ALLOCATE`, `FREE`, `RESIZE`, `$!`, `$@`, `$@LEN`, `$!LEN`, `$+!`, `C$+!`, `$.`, `$DEL`, `$INS`, `$OVER`, `$FREE`, `$INIT`, `$SPLIT`, `$ITER`, `$TMP`, `$SLURP-FILE`, `$[]`, `$[]!`, `$[]@`, `$[]#`, `$[].`, `$[]MAP`, `$[]FREE`, `$[]SLURP`, `$[]SLURP-FILE`, `$SLURP`, `$+SLURP`, `$+SLURP-FILE`, `$SLURP-LINE`, `$+!LEN`, `$[]+!`, `$+[]!`, `$EXEC`, `$OFF`, `$VARIABLE`, `$[]VARIABLE`, `$?`, `$SUBSTITUTE`, `$UNESCAPE` |
| Debugging | `~~`, `(~~)`, `ASSERT(`, `(ASSERT)`, `~~BT`, `(~~BT)`, `~~1BT`, `ONCE`, `(ONCE)`, `~~VALUE`, `(~~TO)`, `~~VARIABLE`, `+LTRACE`, `-LTRACE`, `DBG`, `BREAK:`, `(BREAK:)`, `BREAK"`, `(BREAK")`, `WATCH`, `UNWATCH`, `.COVER-RAW`, `COV%`, `.COVERAGE` |
| Additional | `FPATH`, `LOAD` |
| P01c | `2,` |
| P02a | `*/F`, `*/MODF`, `*/MODS`, `*/S`, `/F`, `/MODF`, `/MODS`, `/S`, `>POW2`, `ARSHIFT`, `CTZ`, `DARSHIFT` |
| P02a | `DLSHIFT`, `DROL`, `DROR`, `DRSHIFT`, `DU/MOD`, `LOG2`, `LROL`, `LROR`, `MODF`, `MODS`, `MUX`, `POW2?` |
| P02a | `U*/`, `U*/MOD`, `U/`, `U/MOD`, `UD/MOD`, `UMOD`, `WROL`, `WROR` |
| P02b | `-INF`, `-INFINITY`, `1/F`, `F*+`, `F2*`, `F2/`, `FAXPY`, `FCOPYSIGN`, `FFOURTH`, `FTHIRD`, `F~ABS`, `F~REL` |
| P02b | `INF`, `INFINITY`, `NAN`, `V*` |
| P02c | `>FLOAT1`, `BASE-EXECUTE`, `CONVERT`, `DEC.`, `DEC.R`, `DPL`, `E.`, `E.EXACT`, `E.P`, `FP.`, `H.`, `HEX.` |
| P02c | `RANDOM`, `RND`, `SEED!`, `UD.`, `UD.R` |
| P03a | `!@`, `*ALIGN`, `*ALIGNED`, `+!@`, `/L`, `/W`, `/X`, `C>S`, `CELL/`, `CHAR-`, `DFLOAT/`, `FLOAT` |
| P03a | `FLOAT/`, `L!`, `L>S`, `L@`, `LALIGN`, `LALIGNED`, `LBE`, `LLE`, `MAXALIGNED`, `SFLOAT/`, `TH`, `TH!` |
| P03a | `TH@`, `W!`, `W>S`, `W@`, `WALIGN`, `WALIGNED`, `WBE`, `WLE`, `X!`, `X>S`, `X@`, `XALIGN` |
| P03a | `XALIGNED`, `XBE`, `XD!`, `XD>S`, `XD@`, `XDBE`, `XDLE`, `XLE` |
| P03b | `->HERE`, `2FIELD:`, `A,`, `ACONSTANT`, `AVARIABLE`, `L,`, `LFIELD:`, `MAXALIGN`, `MEM,`, `SAVE-MEM-DICT`, `W,`, `WFIELD:` |
| P03b | `X,`, `XD,`, `XFIELD:` |
| P03c | `ADJUST-BUFFER`, `BUFFER%`, `EXTEND-MEM`, `FREE-MEM-VAR`, `INIT-BUFFER`, `SAVE-MEM` |
| P04a | `#BELL`, `#BS`, `#CR`, `#DEL`, `#EOF`, `#ESC`, `#FF`, `#LF`, `#TAB`, `APPEND`, `CAPSCOMPARE`, `CAPSSEARCH` |
| P04a | `CAPSSTRING-PREFIX?`, `CSTRING>SSTRING`, `DELETE`, `INSERT`, `INVALID-CHAR`, `NEWLINE`, `NOSPLIT?`, `S+`, `SAFE/STRING`, `SCAN-BACK`, `STR<`, `STRING,` |
| P04a | `STRING-SUFFIX?`, `TOUPPER`, `TYPEWHITE`, `XC@+?` |
| P04b | `$VALUE`, `.SUBSTITUTE`, `MACRO:`, `MACROS-WORDLIST`, `REPLACER:` |
| P05a | `+FMODE`, `.INCLUDED`, `.PATH`, `ABSOLUTE-FILE?`, `ALSO-PATH`, `CLEAR-PATH`, `EMIT-FILE`, `FILE-EOF?`, `FILE>PATH`, `KEY-FILE`, `KEY?-FILE`, `OPEN-PATH-FILE` |
| P05a | `PATH+`, `PATH=`, `SLURP-FID`, `\\\` |
| P05b | `=MKDIR`, `>TIME&DATE&TZ`, `BASENAME`, `CLOSE-DIR`, `CPUTIME`, `DIRNAME`, `FILENAME-MATCH`, `GET-DIR`, `MKDIR-PARENTS`, `NS`, `NTIME`, `OPEN-DIR` |
| P05b | `READ-DIR`, `SET-DIR` |
| P06a | `>STRING-EXECUTE`, `INFILE-EXECUTE`, `INFILE-ID`, `OUTFILE-EXECUTE`, `OUTFILE-ID` |
| P06b | `.QUOTED-CSV`, `BROKEN-PIPE-ERROR`, `CLOSE-PIPE`, `CSV-QUOTE`, `CSV-SEPARATOR`, `OPEN-PIPE`, `READ-CSV`, `SH`, `SH-GET` |
| P06c | `AT-DELTAXY`, `FKEY.`, `FORM`, `KEY-IOR`, `SIMPLE-FKEY-STRING` |
| P07d | `.UNRESOLVED`, `EXECUTE-PARSING`, `EXECUTE-PARSING-FILE`, `FORWARD`, `NAME`, `PARSE-WORD`, `RECURSIVE`, `STRING-PARSE`, `(`, `CHAR` |
| P08a | `.ID`, `.VOC`, `COMPILE-ONLY?`, `CONTEXT`, `CS-VOCABULARY`, `CS-WORDLIST`, `CURRENT`, `FIND-NAME-IN`, `IN`, `IN-WORDLIST`, `LATESTNT`, `MAP-VOCS` |
| P08a | `MWORDS`, `NAME>LINK`, `NEXTNAME`, `OBSOLETE?`, `ROOT`, `SEAL`, `TABLE`, `VLIST`, `VOCS`, `WORDLIST-WORDS`, `XT>NAME` |
| P08b | `:IS`, `ADDR`, `ADDRESSABLE:`, `AVALUE`, `PRESERVE`, `WRAP-XT` |
| P09a | `)`, `?ERRNO-THROW`, `?IOR`, `ASSERT-LEVEL`, `ASSERT0(`, `ASSERT1(`, `ASSERT2(`, `ASSERT3(`, `CATCH-NOBT`, `EXCEPTION`, `EXCEPTIONS`, `FAST-THROW` |
| P09a | `NOTHROW`, `WARNING"`, `WARNINGS` |
| P09b | `...`, `AFTER-LOCATE`, `B`, `BEFORE-LOCATE`, `BROWSE`, `BT`, `BW`, `CLEARSTACK`, `CLEARSTACKS`, `EDIT`, `EXPAND-WHERE`, `F.S-PRECISION` |
| P09b | `FANCY-AFTER-L`, `FCLEARSTACK`, `G`, `GG`, `L`, `LL`, `MAXDEPTH-.S`, `N`, `NT`, `NW`, `PREPEND-WHERE`, `SHORT-WHERE` |
| P09b | `TT`, `UNUSED-WORDS`, `WHEREG`, `WW`, `XT-LOCATE`, `\G` |
| P09c | `F>R`, `FR>`, `FR@`, `R'@`, `RPICK` |
| S01a | `EKEY>FKEY` |
| S01b | `BLK`, `BLOCK`, `BUFFER`, `EMPTY-BUFFERS`, `FLUSH`, `LIST`, `SAVE-BUFFERS`, `SCR`, `THRU`, `UPDATE` |

In a build with all features enabled, the Forth word list starts with **955** built-in names (aliases such as `MINUS`/`NEGATE` each count separately), plus the `EKEYS` vocabulary entry. `WORDS` therefore lists 956 entries before user definitions or libraries are loaded. Root also repeats 13 names such as `FORTH` and `ONLY`. Feature-excluded builds omit the affected names.

### Vocabulary overview

The following counts match the complete word reference: namespace/name pairs, including private helpers. FORTH has 961 entries: 956 at startup and five vocabulary names added by the loaders. Syntax describes input forms rather than a vocabulary. Follow the links for full word lists.

| Group | Entries | Load and select | Guide | All entries |
| --- | ---: | --- | --- | --- |
| FORTH | 961 | At startup | [Guide](USER_MANUAL.md) | [List](../word-reference/WORD_REFERENCE.md#namespace-forth) |
| Root | 14 | `ONLY` | [Guide](USER_MANUAL.md) | [List](../word-reference/WORD_REFERENCE.md#namespace-root) |
| EKEYS | 35 | `ALSO EKEYS` | [Guide](USER_MANUAL.md) | [List](../word-reference/WORD_REFERENCE.md#namespace-ekeys) |
| EXTENSION | 157 | `REQUIRE-EXTENSION ALSO EXTENSION` | [Guide](EXTENSION.md) | [List](../word-reference/WORD_REFERENCE.md#namespace-extension) |
| GRAPHICS | 529 | `REQUIRE-GRAPHICS ALSO GRAPHICS` | [Guide](GRAPHICS_AND_SOUND.md#graphics) | [List](../word-reference/WORD_REFERENCE.md#namespace-graphics) |
| AUDIO | 118 | `REQUIRE-AUDIO ALSO AUDIO` | [Guide](GRAPHICS_AND_SOUND.md#sound) | [List](../word-reference/WORD_REFERENCE.md#namespace-audio) |
| GUI | 135 | `REQUIRE-GUI ALSO GUI` | [Guide](GRAPHICS_AND_SOUND.md#gui) | [List](../word-reference/WORD_REFERENCE.md#namespace-gui) |
| GAME | 59 | `REQUIRE-GAME ALSO GAME` | [Guide](GRAPHICS_AND_SOUND.md#sprites-and-tile-maps) | [List](../word-reference/WORD_REFERENCE.md#namespace-game) |
| Syntax | 39 | No loader | [Guide](USER_MANUAL.md) | [List](../word-reference/WORD_REFERENCE.md#namespace-syntax) |

### Syntax and defining forms

The following are usage forms in Forth input, including registered parsing words such as TO, IS, +TO and ACTION-OF.

| Kind | Words and forms | Description |
| --- | --- | --- |
| Definitions | `: name ... ;`, `:NONAME ... ;` | Make a compiled user-defined word. `:NONAME` makes a definition without a name and pushes its execution token. |
| Definition and removal | `VARIABLE name`, `VAR name`, `CONSTANT name`, `CONST name`, `value VALUE name`, `FORGET name` | Register a variable, a constant, or a value, or remove words up to the end of the dictionary. |
| Changing a value | `TO name` | Change the value of a word made by `VALUE`. It can also be used inside a definition. |
| Deferred words | `xt IS name`, `ACTION-OF name` | Set, and get, the word that a word made by `DEFER` runs. See the section "Deferred words and compiling words". |
| Floating-point definitions | `FVARIABLE name`, `FCONSTANT name` | Register a floating-point variable or constant. |
| Double-cell definitions | `2VARIABLE name`, `2CONSTANT name`, `2VALUE name` | Register a double-cell variable, constant, or value. |
| Arrays | `count ARRAY name`, `count FARRAY name` | Take the number of elements from the stack and register an array. |
| Local variables | `{ ... }`, `{: ... :}`, `LOCALS\| ... \|` | See the section "Local variables". |
| Compilation control | `[`, `]`, `' name`, `['] name`, `POSTPONE name`, `LITERAL`, `FLITERAL` | Used to stop and resume compilation, get an execution token, add compile behavior, and compile values into a definition. `'` reads the next name when it runs; written inside a definition, it reads the name when that definition runs. `[']` reads the name when the definition is compiled and compiles its execution token. `LITERAL` and `FLITERAL` compile a value from the stack into the definition during compilation. |
| Data area | `xt >BODY` | Push the address of the data area of a word made by VARIABLE, VALUE, CREATE, and so on. For CONSTANT, FCONSTANT, colon definitions, and built-in words, it gives `INVALID EXECUTION TOKEN !`. `'` returns the number of the word, so the value of `' name` cannot be used as an address as in gforth. Word numbers overlap the low addresses (where the system variables such as `BASE` are), so writing to the place given by `' name +` may destroy system variables (`BASE ERROR !` and so on). For the data area, use `' name >BODY` (example: `10 0 CELLS ' DATA >BODY + !`). This is also the correct way in standard Forth. |
| Characters | `CHAR char`, `[CHAR] char` | Push a character code. |
| Comments | `( ... )`, `\` | A comment within a line, and a comment to the end of the line. |
| Strings | `"..."`, `."..."` | A compile-time string, and the string output extension of the port. |
| gforth strings | `S" ..."`, `S\" ..."`, `.\" ..."`, `.( ... )` | See the section "Strings". |
| Graphics | `REQUIRE-GRAPHICS` | Load the graphics words into the `GRAPHICS` vocabulary. See the [graphics and sound manual](GRAPHICS_AND_SOUND.md). |
| GUI | `REQUIRE-GUI` | Load the GUI words into the `GUI` vocabulary, after the graphics words. See the [graphics and sound manual](GRAPHICS_AND_SOUND.md). |
| Games | `REQUIRE-GAME` | Load the game words into the `GAME` vocabulary, after the graphics words. See the [graphics and sound manual](GRAPHICS_AND_SOUND.md). |
| Sound | `REQUIRE-AUDIO` | Load the sound words into the `AUDIO` vocabulary. See the [graphics and sound manual](GRAPHICS_AND_SOUND.md). |
| S01a | `EKEY>FKEY` |
| S01b | `BLK`, `BLOCK`, `BUFFER`, `EMPTY-BUFFERS`, `FLUSH`, `LIST`, `SAVE-BUFFERS`, `SCR`, `THRU`, `UPDATE` |

## Features not implemented

The book-specific edit-buffer operations, CP/M file operations, PC-8001 monitor functions, and Z80 machine-code execution remain unsupported. Standard block LOAD and LIST are available. P09 `EDIT` invokes an external source editor and is different from the book's edit-buffer operation.

Gforth extensions such as `TRY` … `ENDTRY` remain deferred. P07 `]]` … `[[` is implemented with the parsing restrictions described below. See the [compatibility list](../spec/COMPATIBILITY.md).

## Numeric extensions (P02)

The following words are built in; the floating-point words require a build with floats. HELP gives each stack effect. Floating operands use the separate F stack. [Implementation details and validation](../development/P02_IMPLEMENTATION.md) (Japanese) record the boundary rules and reference differences.

- **Integer division and bits**: `*/F`, `*/MODF`, `*/MODS`, `*/S`, `/F`, `/MODF`, `/MODS`, `/S`, `>POW2`, `ARSHIFT`, `CTZ`, `DARSHIFT`, `DLSHIFT`, `DROL`, `DROR`, `DRSHIFT`, `DU/MOD`, `LOG2`, `LROL`, `LROR`, `MODF`, `MODS`, `MUX`, `POW2?`, `U*/`, `U*/MOD`, `U/`, `U/MOD`, `UD/MOD`, `UMOD`, `WROL`, `WROR`.
- **Floating-point operations**: `-INF`, `-INFINITY`, `1/F`, `F*+`, `F2*`, `F2/`, `FAXPY`, `FCOPYSIGN`, `FFOURTH`, `FTHIRD`, `F~ABS`, `F~REL`, `INF`, `INFINITY`, `NAN`, `V*`.
- **Conversion, output and randoms**: `RANDOM`, `RND`, `SEED!`, `>FLOAT1`, `BASE-EXECUTE`, `CONVERT`, `DEC.`, `DEC.R`, `DPL`, `E.`, `E.EXACT`, `E.P`, `FP.`, `H.`, `HEX.`, `UD.`, `UD.R`.

F division rounds toward minus infinity; S division truncates toward zero. Remainders precede quotients. Zero divisors throw -10, oversized cell quotients -11. DU/MOD takes a signed double and unsigned divisor; UD/MOD returns a double unsigned quotient.

Shift counts at or above the width (64/128) produce zero for logical shifts, sign fill for arithmetic shifts. Rotations reduce counts modulo their width; W/L rotations clear upper bits. These choices differ from some Gforth boundary results.

F*+ computes r1+r2*r3 with fused f64 rounding. F~ABS and F~REL use strict tolerances; relative tolerance scales by abs(r1)+abs(r2). V* and FAXPY take signed byte strides, permit negative/zero strides, and access no memory for zero elements. FAXPY validates both vectors before writing; overlapping elements are processed sequentially.

BASE-EXECUTE restores BASE on success or THROW. DEC. is signed decimal; DEC.R is unsigned decimal, following the reference documentation rather than its negative-cell runtime result. H./HEX. include a $ prefix. These explicit-base words preserve BASE. UD./UD.R display the full unsigned 128-bit range. Right-aligned integer output has no trailing space. CONVERT skips the first byte; DPL reports the number of places after the latest integer conversion's final decimal point, or -1.

>FLOAT1 takes a decimal separator character. E. prints a compact round-trip value; E.EXACT prints its exact decimal value; E.P takes 1..1000 significant digits (otherwise -11). These three leave no trailing space. FP. uses engineering notation and SI prefixes with a trailing space.

SEED! sets the VM's raw 64-bit seed, including zero. RND returns a raw cell, RANDOM an unsigned result below its bound (zero for bound zero). Equal seeds reproduce Sigma's sequence; Gforth sequence compatibility is not required. Random state is not saved in dictionary images.

P02 review notes: the initial random seed comes from the host clock, falling back to zero when unavailable. RND exposes a raw LCG state with weak low bits; use RANDOM for a bounded choice. In debug-enabled builds, long V*/FAXPY and DEC.R/UD.R loops also obey --max-steps (one unit per at most 256 iterations). The default zero remains unlimited; changes before interruption are not rolled back. FP. also appends a space after NaN/infinity. Under HEX, write $E./$DEC. when those tokens are intended as numbers.

## Fixed-width memory operations (P03a)

`!@`, `*ALIGN`, `*ALIGNED`, `+!@`, `/L`, `/W`, `/X`, `C>S`, `CELL/`, `CHAR-`, `DFLOAT/`, `FLOAT`, `FLOAT/`, `L!`, `L>S`, `L@`, `LALIGN`, `LALIGNED`, `LBE`, `LLE`, `MAXALIGNED`, `SFLOAT/`, `TH`, `TH!`, `TH@`, `W!`, `W>S`, `W@`, `WALIGN`, `WALIGNED`, `WBE`, `WLE`, `X!`, `X>S`, `X@`, `XALIGN`, `XALIGNED`, `XBE`, `XD!`, `XD>S`, `XD@`, `XDBE`, `XDLE`, `XLE`

W/L/X access 16/32/64-bit little-endian logical memory, including unaligned addresses. Fetches zero-extend; stores truncate and validate the entire range before writing. XD@/XD! also access only eight bytes, using a double-cell stack value. XD>S sign-extends one cell to a double. BE reverses the low unit bytes; LE is identity. !@/+!@ return the old cell before replacement/addition; they are not atomic operations. TH words use base+index*8. W/L/X alignment is 2/4/8 bytes, with maximum alignment 8; explicit alignment requires a nonzero power of two. HELP gives stack effects; see [P03 details](../development/P03_IMPLEMENTATION.md) (Japanese) for boundaries and validation.

### Dictionary data placement (implemented P03b subset)

W,/L,/X, append the low 16/32/64 bits without alignment. XD, consumes a double and appends only its low 64 bits, eight bytes. WFIELD:/LFIELD:/XFIELD: define naturally aligned 2/4/8-byte fields; 2FIELD: defines a 16-byte field with 8-byte alignment. MAXALIGN aligns HERE to eight bytes.

MEM, ( addr u -- ) copies bytes to HERE with overlap handling; SAVE-MEM-DICT ( addr1 u -- addr2 u ) also returns the destination. ->HERE ( addr -- ) sets HERE inside data space without deleting dictionary entries; do not use it to reclaim named words. Capacity, input and range failures preserve HERE and input operands. Raw numbers are never inferred to be addresses; explicitly typed references preserve reachable heap objects on save, restore and append. See [P03 details](../development/P03_IMPLEMENTATION.md) (Japanese).

### Explicit address types (P03b)

A, ( addr -- ), ACONSTANT ( addr "name" -- ), and AVARIABLE ( "name" -- ) explicitly register addresses. AVARIABLE starts at zero. Raw numerical cells are never inferred to be addresses. Full-cell updates retain the type; partial writes damage it. MOVE words transfer types for complete registered cells, except to the input area and local variables, which images do not keep and which receive the value only; FREE, shrinking, FORGET/MARKER and HERE rollback track lifetimes. Reusing an address does not revive a stale reference. The per-VM registration limit is 2,048.

Explicitly typed references are saved, restored and appended in SIGIMG45/46/47. Only reachable heap objects are included; raw cells are never inferred to be addresses. Damaged/invalid references fail with -9; malformed images or conflicting fixed-system registrations with -264. Formats through SIGIMG44 are rejected. See [format](../spec/IMAGE_FORMAT45.md) and [P03 record](../development/P03_IMPLEMENTATION.md).

### Heap copies and growing buffers (P03c)

SAVE-MEM ( addr1 u -- addr2 u ) returns an owned heap copy. EXTEND-MEM ( addr1 u1 u -- addr addr2 u2 ) grows it by u and returns the appended region, new block and total length. Use the returned address after growth and release the owned block with FREE.

BUFFER% ( -- alignment size ) returns 8 and 24. Its three cells hold length, address and capacity. INIT-BUFFER ( descriptor -- ) initializes a fresh descriptor; ADJUST-BUFFER ( u descriptor -- ) changes its length. Growth preserves contents; shortening keeps the allocation and capacity. The address cell is explicitly typed for image persistence.

FREE-MEM-VAR ( descriptor -- ) frees the block in the first two cells and clears them; a NULL address is a no-op. It leaves a third capacity cell untouched, so reinitialize a buffer before reuse. INIT-BUFFER does not free old storage. Allocation failures THROW the allocator IOR while preserving the original block and descriptor.

The 2,048 registration limit is shared by the whole VM. String arrays consume one outer owner and one entry per initialized element, normally allowing at most 2,047 elements without other registrations. Temporary strings also consume entries. Exhaustion raises MemoryExhausted; types are never silently dropped. Moving a heap block transfers registrations without temporarily requiring twice as many.

Raw heap addresses from interpreted `S" hello" 2CONSTANT G`, or ALLOCATE results stored in ordinary variables, comma cells or numeric literals, do not remain valid across SAVE/SAVESYS. Their object may be omitted and their old address may coincide with a different compacted object. Register persistent addresses explicitly, for example `S" hello" SWAP ACONSTANT G CONSTANT G-LENGTH`.

A,/ACONSTANT may register invalid values, but saving rejects them. A complete ! can repair an A, cell. A full-cell MOVE into an existing typed cell retains its type like ! and revalidates the value, including when the source is raw. Partial writes damage the type even if bytes are identical. LOAD-DICTIONARY validates all destination registrations because it retains them; SAVE checks only the reachable graph and omits isolated heap registrations.

### P04a basic characters and borrowed strings

#BELL/#BS/#CR/#DEL/#EOF/#ESC/#FF/#LF/#TAB return 7/8/13/127/4/27/12/10/9. INVALID-CHAR returns U+FFFD. NEWLINE returns a borrowed one-byte LF string.

TOUPPER folds ASCII a-z only. CAPSCOMPARE and CAPSSTRING-PREFIX? compare with ASCII folding; CAPSSEARCH returns the first matching borrowed suffix, or the original string and false. STR< and STRING-SUFFIX? compare bytes. SAFE/STRING clamps its skip; SCAN-BACK returns the prefix through the last matching byte. NOSPLIT? retains both descriptors and tests the empty suffix at the end. TYPEWHITE replaces each byte by a space while keeping TAB. These operations do not allocate owned strings. See [P04 details](../development/P04_IMPLEMENTATION.md).

### P04a owned and editing strings

S+ allocates an owned concatenation, released with FREE. APPEND resizes its first owned string; use its returned address after possible movement. It preserves a source that aliases the first block. CSTRING>SSTRING returns a borrowed NUL-terminated string without the terminator, or InvalidAddress if none exists in logical memory.

INSERT shifts its fixed-size destination right, then copies the clipped source prefix; an aliased source observes the shift. DELETE removes a clipped prefix and blank-fills the fixed buffer's tail. STRING, stores the low-byte count followed by all bytes, without alignment; counts above 255 wrap while all bytes are still copied. Compound metadata checks precede destination changes. XC@+? is implemented (see below). [Details](../development/P04_IMPLEMENTATION.md).

XC@+? ( addr u -- addr2 u2 xc ) decodes the first bounded UTF-8 character like X@+/STRING. Empty input reads no memory, returns U+FFFD, advances the address by one and returns remaining length -1 (user-selected Sigma behavior). A negative remaining length is not a valid input string. Input range and output capacity errors preserve the operands. The designated Gforth agrees on nonempty inputs, including the tested malformed forms, but returns code point 0 for empty input.

### String values (P04b)

S" initial" $VALUE NAME defines an owned copy. NAME returns borrowed addr/u; S" new" TO NAME replaces it and S" more" +TO NAME appends, including inside compiled definitions. MACRO: is an alias of $VALUE in the current wordlist. TO/+TO failures retain the previous owner and contents; replacement invalidates explicit references into the old block.

' NAME >BODY gives the owner cell, which can be passed to $FREE. FORGET/MARKER remove dictionary storage and its persistence root; free owned storage first if it is no longer needed. Explicitly reachable heap objects survive images and repeated loads. MACROS-WORDLIST, REPLACER: and .SUBSTITUTE are also available (below). [Details](../development/P04_IMPLEMENTATION.md).


### Substitution macros

`MACROS-WORDLIST ( -- wid )` gives the case-sensitive macro namespace. `REPLACER: NAME ... ;` defines a callback `( -- addr u )` there, restoring the caller's CURRENT before compiling the body. `REPLACES` creates/updates owned macro values; hard-coded callbacks are retained with a warning if REPLACES tries to update them. To create a MACRO: value there directly, save CURRENT, set it to MACROS-WORDLIST, define the value and restore CURRENT. Include this list in the search order to use TO/+TO on its values. Names follow Sigma's dictionary limit of 1–255 bytes.

`.SUBSTITUTE ( addr u -- n )` prints the substituted text and returns the replacement count. `%%` emits a literal percent; unknown or unclosed names remain literal. Each occurrence executes once. Callback THROW propagates through all three substitution APIs. Streaming output preceding an exception remains visible; owned/bounded output is committed only on success. `$SUBSTITUTE` and `SUBSTITUTE` also capture callback output (TYPE, etc.), support nested `$TMP`, and snapshot the input before callbacks. Bounded output returns -78 when clipped, but still executes all occurrences; it temporarily holds the complete result in VM heap memory. Macro definitions, owned values and callbacks survive dictionary save/restore and repeated loads.

Callbacks must preserve existing caller stack values and keep the SUBSTITUTE destination alive. Runtime checks cover stack depth and returned ranges; they do not isolate existing stack cells from arbitrary Forth code. Names containing % may exist in the dictionary, but cannot be referenced by the %name% delimiter syntax. Raw writes may alias owner cells; image validation does not guarantee exclusive ownership.


### P05a file-stream helpers

`EMIT-FILE ( c fileid -- ior )` writes the low eight bits as one byte and returns the host error, without newline, flush or close. `SLURP-FID ( fileid -- addr u )` reads from the current position through EOF into a new owned heap block, leaving the file open. FREE addr afterwards; even empty input returns a FREE-able block. Size/seek support is unnecessary, and positive short reads are accumulated. Errors THROW and release partial allocations; file-position changes already made are not rolled back. Both words are excluded with -Dfiles=false. [P05 record](../development/P05_IMPLEMENTATION.md).


### File input and EOF (P05a)

`KEY-FILE ( fileid -- c )` reads a byte0..255, returns -1 at EOF, and throws on I/O errors. STDIN reads without Enter; terminal Ctrl+C interrupts like EKEY. Redirected byte3 remains ordinary data. Windows console characters are UTF-8 bytes; extended non-character events are skipped (use EKEY for those).

`KEY?-FILE ( fileid -- flag )` queries without waiting or consuming input, including unread/libc-buffered bytes. It preserves the EOF indication, correcting the designated Gforth buffered-readiness mismatch. `FILE-EOF? ( fileid -- flag )` reports EOF observed by a read, not an offset/size comparison: reading the last byte alone does not set it. Successful REPOSITION-FILE clears it; FILE-SIZE and zero-length reads preserve it. STDIN tracks shared input/lookahead state.

All three belong to the files feature group. Custom hosts supply optional FileOps key/ready/eof hooks; missing hooks raise FileUnavailable instead of a blocking/position-based approximation. The main host retains ordinary-file buffering and uses special stdio settings only for Windows pipes. Readiness on other Windows character devices apart from STDIN can return an unsupported I/O error. [Implementation and validation](../development/P05_IMPLEMENTATION.md).


### Creation modes, included names and source termination (P05a)

`+FMODE ( fam mode -- fam2 )` attaches nine rwxrwxrwx bits to R/O, R/W or W/O (BIN may be combined). For example384 decimal (0600 octal) means owner read/write. CREATE-FILE applies the POSIX umask during creation and does not replace an existing file's permissions with the requested mode. OPEN-FILE ignores permission fields. Windows maps CRT owner read/write, not POSIX group/execute permissions or ACLs. Custom hosts supply FileOps.create_mode for nondefault creation modes.

`.INCLUDED ( -- )` prints each currently loaded registered name once, in registration order, with a newline before each name and no extra trailing newline. Existing MARKER/image history controls visibility. Unlike Gforth, repeated INCLUDE occurrences do not repeat a name in this list.

The immediate three-backslash word skips the rest of the current source file, including its current line; the caller resumes. Embedded files are supported. Terminal, EVALUATE and block sources are no-ops with unchanged stacks. Size/seek failures on nonseekable files propagate. Existing checks requiring definitions to finish within their source file remain. [P05 record](../development/P05_IMPLEMENTATION.md).

```forth
\\\  ( source-file terminator )
```


### Path descriptors (P05a)

Use a dynamic-string owner such as VARIABLE P. P CLEAR-PATH empties it, P PATH= one|two replaces it, and P PATH+ three or S" a dir" P ALSO-PATH appends. Internal separators are NUL; P $@ returns borrowed bytes invalidated by later changes. Release owned storage with P $FREE. PATH= preserves source text.

P .PATH prints each component followed by a space, stopping at the first empty component. ABSOLUTE-FILE? ( addr u -- flag ) is Gforth's syntactic classifier for leading /, ~, ./ or a second-character colon in names longer than two bytes, not OS canonicalization. Empty spans are false without a read. OPEN-PATH-FILE/FILE>PATH are described below; INCLUDE/REQUIRE use this lookup only with nonempty FPATH. [Details](../development/P05_IMPLEMENTATION.md).

### Searching a path

`S" name" P OPEN-PATH-FILE` returns `( fid addr u 0 )` on success or only an ior on failure. The file is opened read-only; close it with CLOSE-FILE. Search stops at the first success or empty component. An empty path returns -37 only for a relative name; explicit names described below bypass it. `S" name" P FILE>PATH` returns `( addr u )`, closes the file and throws on open/close failure.

Leading /, ~, ./ and drive forms bypass the path list. ./ is relative to the current physical source file's directory (working directory in terminal/EVALUATE); ~+/ selects the working directory. ~/ is expanded through HOME when opening, and POSIX ~user uses the host user database. Returned text keeps the tilde spelling. The native host follows Gforth's writable-home selection. Windows uses HOME, then HOMEDRIVE+HOMEPATH, TEMP or TMP; named-user lookup is unsupported there. Lexical compaction does not resolve symlinks.

The result borrows a 1,024-byte system buffer until the next path lookup; reset/image restoration also invalidates it. Copy it for longer retention and do not FREE it. Overlong candidates raise StringTooLong; NUL-containing filenames are rejected. Nonempty FPATH connects this lookup to INCLUDE/REQUIRE; empty FPATH keeps legacy loading. [Details](../development/P05_IMPLEMENTATION.md).

### Filename components

`BASENAME ( addr u -- addr2 u2 )` returns the suffix after the last forward slash. `DIRNAME ( addr u -- addr u2 )` returns the prefix including that slash. Both borrow the original bytes without changing or allocating them; keep the source alive while using the result. For `a/b`, the results are `b` and `a/`; for `a/`, they are empty and `a/`; for `file`, they are `file` and empty. No normalization is performed. Backslash is ordinary text even on Windows, following Gforth's definitions.

### Filename patterns

`FILENAME-MATCH ( name u pattern u2 -- flag )` tests a whole filename without accessing the filesystem. It is case sensitive. `*` matches zero or more UTF-8 codepoints and `?` matches one, including slash and a leading dot. Brackets accept members, ranges such as `[a-z]`, leading `!`/`^` negation, and ASCII POSIX classes such as `[[:digit:]]`. Backslash escapes a literal wildcard or bracket. A trailing backslash, unclosed bracket, unknown class or unsupported locale collation/equivalence construct does not match. Escape `[` when it is literal.

The twelve ASCII classes are alnum, alpha, blank, cntrl, digit, graph, lower, print, punct, space, upper and xdigit. Ranges use codepoint order, independent of OS locale. `日本語` matches `???`; `é` matches `?` but not `[[:alpha:]]`. Combining marks count separately; no normalization or case folding is performed. Each invalid UTF-8 byte is one separate unit. NUL in either argument throws an invalid-argument error. No heap allocation or host service is needed; enabled execution budgets also bound matching work.

### Working directory

`GET-DIR ( addr capacity -- addr u | 0 0 )` writes the current process directory into a caller-provided byte buffer with a final NUL; u excludes NUL. Allocate at least the path's byte length plus1. Short capacity, zero capacity or host errors return0 0. `PAD 1024 GET-DIR TYPE` prints cwd when it fits.

`SET-DIR ( addr u -- ior )` changes process cwd. Relative names (including ./) use cwd, even inside a source file. ~/ and ~user expand as in path lookup; ~+/ selects cwd-relative text. Native symlink/.. behavior is retained. Subsequent relative file, INCLUDE and image operations use the new cwd; existing open streams remain open. The existing path helper limits the expanded name to1,024 bytes; overlong text raises StringTooLong. NUL returns an invalid-argument ior. No VM heap allocation is needed. Both words need the host's directory capabilities; missing hooks throw FileUnavailable. Cwd is an OS resource and is not restored from a dictionary image.

### Creating directories

`=MKDIR ( addr u mode -- ior )` creates a single directory. `MKDIR-PARENTS ( addr u mode -- ior )` creates forward-slash-separated parent components first, using the same mode at each attempt. Supply nine rwxrwxrwx bits, for example decimal493 (octal0755); POSIX applies umask at creation. Existing permissions are preserved. Windows _wmkdir uses native inherited permissions and ignores mode.

Intermediate EEXIST is tolerated; the last mkdir result is returned unchanged, so an existing final directory returns EEXIST. A trailing slash can create the leaf as an intermediate component, then return EEXIST. This is Gforth behavior. Other failures stop further attempts and leave previously created parents. Files are never removed to make room. Home expansion and the1,024-byte path limit follow SET-DIR; ./, .. and symlinks retain native cwd-relative behavior. Prefix splitting uses / rather than backslash even on Windows. On Windows, a leading drive (the C: of C:/a/b) is not attempted; creation starts with the next component. =MKDIR accepts ~+/child; MKDIR-PARENTS may fail at its bare ~+ prefix, which expands to empty. Neither word allocates VM heap or returns a persistent resource.

### Listing directories

`OPEN-DIR ( addr u -- dir ior )` opens an iterator with the same home expansion and1,024-byte name limit as SET-DIR. `READ-DIR ( addr capacity dir -- length flag ior )` writes a name without NUL. A complete name returns length/true/0. A truncated name is consumed and returns capacity/true/ENAMETOOLONG, even with zero capacity. Copying is byte-based and may split UTF-8. EOF returns0/false/0 without modifying the buffer; the handle stays open. Entries, dot names and ordering follow the native OS.

`CLOSE-DIR ( dir -- ior )` invalidates the handle even on a native close error. Do not retry a closed ID. Stale or file-resource IDs return EBADF. Native hosts allow64 simultaneous directory iterators and release leftovers at process exit. Close iterators explicitly on your application's exit/error paths; normal Forth errors do not implicitly close them. Names and paths belong to caller buffers; no VM heap allocation is required. Dictionary images do not save iterator resources or positions: close before persisting state, then reopen by name. Numeric IDs are process-scoped resources, not portable saved values.

### Wall time and CPU time

`NTIME ( -- dtime )` returns Unix epoch nanoseconds as a double cell. It shares UTIME's wall clock and can jump when system time changes; the nanosecond unit does not guarantee nanosecond precision. `CPUTIME ( -- duser dsystem )` returns cumulative process user and system CPU microseconds as two double cells. All process threads are included, child processes are excluded, and startup CPU is included. It measures CPU consumption, not time spent asleep.

Both words are available without file or floating-point features. Hosts without the respective clock hook throw HostUnavailable; host failures throw HostFailed without adding partial results. No heap allocation is needed. Use D. for each double-cell value; the top pair from CPUTIME is the system counter.

### Nanosecond wait

`NS ( dnanoseconds -- )` consumes signed double-cell nanoseconds. Zero/negative values return immediately. `1000000. NS` waits at least1ms, subject to OS scheduling. Positive requests use a monotonic relative deadline and bounded sleeps, with terminal Ctrl+C reported as UserInterrupt(-28). Other input stays in its existing queues; NS does not read stdin or pump events. It restores prior terminal/console modes and handlers, and MS keeps its existing behavior.

The maximum is(2^63-1) seconds plus999,999,999ns; larger values throw ResultOutOfRange(-11). Actual timer resolution varies, especially on Windows where positive Sleep chunks round up to milliseconds. A positive wait needs the host sleep_ns hook; otherwise it throws HostUnavailable. Native waits are process-global and reject concurrent/nested waits with HostFailed. Existing canonical editing remains in effect; newly enabled raw-mode signal characters other than Ctrl+C are disabled temporarily to preserve those keys. Already-buffered input, including an earlier raw byte3, is not consumed. NS is available without file/float features and requires no VM heap.

### Converting Unix seconds to local date and timezone

`>TIME&DATE&TZ ( dseconds -- second minute hour day month year dst offset addr u )` converts signed Unix seconds, for example `0. >TIME&DATE&TZ` for the epoch. Divide NTIME's nanoseconds by1,000,000,000 first. Months are1..12 and year is the full year. dst is a Forth flag from the OS DST classification. offset is seconds east of UTC, including DST; Tokyo is normally32400, New York normally-18000 or-14400.

addr/u borrows up to256 bytes of available OS/CRT zone text until the next successful conversion/reset/image restoration. Copy it for longer retention; do not FREE it or assume NUL termination. Labels may be abbreviations or display names, and an unavailable name can be empty. The dedicated buffer is separate from GETENV and path lookup. Supported dates and TZ environment syntax depend on the OS/CRT. Out-of-range input/native-calendar failure throws ResultOutOfRange; other host failures throw HostFailed, and missing hooks throw HostUnavailable. Errors leave input cells and previous zone text unchanged. The word needs eight extra stack slots, no VM heap, and remains available without file/float features. Existing TIME&DATE is unchanged.

FPATH is an ordinary dynamic-string owner: raw writes that corrupt its pointer are outside its ownership contract. CLEAR-PATH is for a valid owner, not a repair operation for corrupted memory. Relative source names remain cwd-dependent after SET-DIR, including LOCATE/WHERE reopening; no load-time cwd is stored. KEY?-FILE retains ordinary input bytes, but terminal Ctrl+C is consumed as an interrupt (UserInterrupt/-28), including during readiness checks.

Source display (LOCATE/WHERE) expands stored tilde names using the current home provider; it does not capture HOME or cwd at inclusion time. A literal tilde directory loaded in legacy mode can therefore display different source text. Missing or failed home expansion suppresses source text just like an unreadable file.


### Owned output capture (P06a)

`>STRING-EXECUTE ( xt -- addr u )` runs xt once and returns its printed output in an independent allocation. Release it with `FREE addr`, including empty output. Example: `: OUT S" hello" TYPE ; ' OUT >STRING-EXECUTE OVER >R TYPE R> FREE THROW`. Callback results remain below addr/u. Nested capture restores the enclosing output destination; THROW and allocation/result-stack errors free private output and restore capture state. Callback side effects remain. One extra stack slot is required before execution, and two return slots after the callback. [Details](../development/P06_IMPLEMENTATION.md).


### Output-file selection (P06a)

`OUTFILE-ID ( -- fileid )` returns the selected file, normally STDOUT. `OUTFILE-EXECUTE ( xt fileid -- )` runs xt once with normal output sent to the borrowed file and restores the previous destination on success or exception. It does not close/flush the file; callback results and already-written bytes remain. Nested selection/capture restores enclosing scopes. Write errors THROW at the output word, including compiled dot-quote, so a callback CATCH can handle them. Explicit WRITE-FILE keeps its own file argument. Both words require the files feature. [Details](../development/P06_IMPLEMENTATION.md).

### Input-file selection (P06a)

`INFILE-ID ( -- fileid )` returns the selected input, normally STDIN. `INFILE-EXECUTE ( xt fileid -- )` runs xt with borrowed input and restores the previous selection/pending keys on success or exception. It neither closes the file nor rewinds consumed input. KEY/XKEY/EKEY/readiness, ACCEPT, numeric INPUT and terminal REFILL use the selection; INCLUDE and EVALUATE keep their parser-source rules. These two words require files support.

File ACCEPT retains Sigma's no-echo line read: drain LF/CRLF/CR through line end and clip to the requested capacity and internal4096-byte limit. File EKEY treats escape bytes literally and uses Sigma Unicode decoding. First-byte KEY EOF raises InputUnavailable(-262); EKEY returns K-EOF, readiness is false and ACCEPT returns0. These intentionally differ from the designated Gforth's editing/echo, Unicode quirk and EOF result. Pushback remains in the borrowed file for later reads. Custom FileOps hosts supply key/ready and, when lookahead must be returned, unread; missing capabilities throw FileUnavailable. [Details](../development/P06_IMPLEMENTATION.md).


### CSV settings and field output (P06b)

`CSV-QUOTE` and `CSV-SEPARATOR` return VALUEs, initially34 (double quote) and44 (comma). Change them with TO, including in definitions. `.QUOTED-CSV ( addr u -- )` encloses a field in quote characters and doubles matching quotes inside. It adds no separator/newline and preserves binary/UTF-8 bytes. Example: `S" hello" .QUOTED-CSV`. These three words require files support. Full images preserve settings; dictionary append retains destination settings. Output capture supports aliased input; ordinary output needs no heap allocation. [Details](../development/P06_IMPLEMENTATION.md).


### CSV input (P06b)

`READ-CSV ( filename-addr filename-u xt -- )` calls xt `( field-addr field-u column row -- )` for each decoded field. Columns start0; logical record numbers start1. Field bytes are borrowed only during the callback: copy them for retention and do not FREE them. The reader closes its file and restores the parser source on success/exception. Nested readers preserve outer field storage. CSV settings changed by callbacks persist.

Empty FPATH uses raw cwd-relative lookup; configured FPATH uses source search. Physical lines are limited to4096 bytes and source names to255 bytes. The data file is recorded as a source without marking it REQUIRE-loaded. Blank lines yield an empty field; a trailing separator adds no final empty field. Quoted multiline boundaries become LF. For compatibility, malformed quoting is permissive, including a final LF in an unterminated quoted field at EOF; this is not strict RFC validation. Callbacks must consume their four inputs, preserve caller data and leave active CSV parser buffers intact. [Details](../development/P06_IMPLEMENTATION.md).


### Shell command line (P06b)

`SH command...` prints a newline and executes the remaining source as a shell command using SYSTEM. `$?` holds the returned platform status (POSIX wait status; Windows command processor exit code). A compiled wrapper parses its caller's source at runtime. A NUL ends the command like `0 PARSE`. Host failure preserves the previous status; failure to print the newline prevents execution. Shell output uses host streams; OUTFILE/capture applies only to the VM newline. Existing SYSTEM command limits and terminal handoff apply. [Details](../development/P06_IMPLEMENTATION.md).


### One-way shell pipes (P06b)

`OPEN-PIPE ( addr u fam -- fileid ior )` opens a command for R/O or W/O (BIN accepted; R/W rejected). Use file read/write/key APIs or INFILE/OUTFILE with the result. `CLOSE-PIPE ( fileid -- status ior )` closes it and waits for the command, returning native status without changing `$?`. Close with CLOSE-PIPE, not CLOSE-FILE; mismatched closes return an error and retain ownership. Size/seek/resize are unavailable. Live pipes are not saved in images; shutdown closes remaining owned pipes.

Pipe commands share the process terminal state: OPEN-PIPE and SH-GET do not hand terminal ownership to the child. After KEY/EKEY/KEY-IOR, an inherited terminal input may remain raw. Use SYSTEM/SH for foreground interactive commands; a live pipe does not coordinate competing reads from the terminal.

`BROKEN-PIPE-ERROR` returns Sigma's EPIPE ior-544. This intentionally differs from Gforth's-2049. Windows CRT can return EINVAL (-534) for a write to a closed pipe; the constant does not guarantee that every closed-pipe write returns -544. Pipe writes do not terminate Sigma on SIGPIPE; native writer pipes report write failures without stdio buffering. Native commands support up to4095 UTF-8 bytes, without NUL. Pipe operations require files support and custom FileOps open_pipe/close_pipe hooks. [Details](../development/P06_IMPLEMENTATION.md).


### Borrowed shell output (P06b)

`SH-GET ( addr u -- addr2 u2 )` runs a command, reads complete stdout and returns a borrowed byte string. Do not FREE it. Copy it for retention beyond the next SH-GET attempt or full image restore/reset. Binary bytes and trailing newlines are preserved; an empty result is valid. `$?` receives the native exit status after successful read/close, including nonzero exits. I/O/allocation failures close the owned pipe, free partial output and retain the previous status. Preflight failures preserve the old borrow; after open begins a new attempt can invalidate it even if that attempt fails. The previous result can be used as the next command. Dictionary append retains the destination borrow; it is not an implicit image root. Files support and pipe hooks are required. [Details](../development/P06_IMPLEMENTATION.md).


### Standard terminal keys and geometry (P06c)

EKEYS adds K-ENTER, K-WINCH, K-PAUSE, K-MUTE, K-VOLUP, K-VOLDOWN, K-BACKSPACE, K-TAB, K-SEL and K-EOF with standard event codes. They classify as function keys, including modifier masks. GRAPHICS encodings stay independent; plain Enter/Tab/Backspace remain ordinary bytes. Shift+Tab gives K-TAB K-SHIFT-MASK OR. Supported terminal resize events give K-WINCH; query FORM for current dimensions. Media-key events depend on the host.

| Word | Stack | Behavior |
|---|---|---|
| KEY-IOR | `( -- byte-or-ior )` | Raw byte, negative I/O error or -512 at EOF; terminal Ctrl+C still THROWs -28. |
| SIMPLE-FKEY-STRING | `( simple-event -- addr u )` | Stable read-only lower-case name, borrowed until reset/restore. Modifiers/unknown codes THROW -24. |
| FKEY. | `( event -- )` | Name followed by shift/ctrl/alt mask expressions; no final newline/space. Unknown codes THROW -24. |
| FORM | `( -- rows columns )` | Physical stdout dimensions, fallback24/80; string capture uses1/max-signed-cell. Redirected files use24/80. |
| AT-DELTAXY | `( dx dy -- )` | ANSI relative movement, horizontal then vertical; string capture THROWs -21. |

EKEY now returns K-EOF at EOF; KEY keeps its existing -262 error and EKEY? stays false. Unicode and file/pipe byte3 behavior are unchanged. Names require no heap allocation and must not be modified or FREEd. POSIX resize handling preserves sigaction and restarts ordinary byte/line reads; native Windows/Linux checks remain deferred. [Details](../development/P06_IMPLEMENTATION.md).

## P07 prework: dictionary assignment words

TO, IS, +TO and ACTION-OF are dictionary words supporting lookup, SYNONYM, redefinition and search order. Tokens from tick, bracket-tick and NAME>INTERPRET always execute interpretation, even during compilation. POSTPONE, NAME>COMPILE and [COMPILE] select compilation actions. COMPILE, directly compiles execution of the supplied interpretation token.

Existing Sigma IS assignments to FVALUE, 2VALUE and $VALUE and existing error codes are retained; ACTION-OF remains DEFER-only. Image framing remains SIGIMG45/46/47, but the builtin ABI changes: recreate images made with the previous ABI. [Implementation and validation](../development/P07_IMPLEMENTATION.md).

## P07a: compilation tokens

COMP' parses a name and returns its compilation token `( xt1 xt2 )`. [COMP'] parses during compilation and emits that pair for runtime. POSTPONE, appends the pair's compilation semantics to an open definition. EXECUTE-EXIT compiles execution of a runtime xt followed by exit from the current definition; callers still need UNLOOP when leaving a loop.

COMPILE-ONLY and RESTRICT mark the latest named user definition. Ordinary interpretation throws-14; compilation and explicit token acquisition/execution remain available. SYNONYM inherits the restriction. Existing body-level execution guards remain. [COMP'] and EXECUTE-EXIT require compile state; POSTPONE, is invalid outside a definition. These Sigma errors intentionally replace cases where Gforth warns and continues.

SELECT `( u1 u2 flag -- u )` selects u1 for any nonzero flag, otherwise u2. [NOOP] does nothing and does not push an xt; it is non-immediate. The new compile_only attribute changes the Word ABI: recreate images from previous ABIs. [Validation](../development/P07_IMPLEMENTATION.md).

## P07b: quotations and macros

`[: ... ;]` creates an anonymous execution token, at runtime within a definition or immediately in interpretation. Up to16 nested levels are supported. Locals, controls and RECURSE are isolated; outer locals are not captured. A malformed quotation discards the unfinished enclosing definition and its nested entries.

NONAME makes the next defining operation omit name parsing. Obtain its xt through LATESTXT; LATEST returns0. IN-COLON-DEF? reports an unfinished colon definition even during temporary interpretation with [.

`]] ... [[` postpones compilation semantics inside an open definition. Numeric literals and cell/float/double local values compile into the target; XT locals compile their stored word. Parsing strings read input when the macro runs, for example `: M ]] S" [[ ; IMMEDIATE : T M text" ;`. [[ is only a postponing delimiter, not a dictionary word. ]] outside a definition and unfinished quotations are errors.

Completed bodies/macros support saving and dictionary append. An internal Word attribute changes the ABI: recreate images from earlier ABIs. Active quotation/postponing compiler state is not saved. [Validation](../development/P07_IMPLEMENTATION.md).

## P07c: counted loops and control stack

+DO/U+DO test start<limit; -DO/U-DO test start>limit, with signed/unsigned comparisons. -[DO/U-[DO also admit an equal initial bound. Negative +LOOP includes the lower bound; -LOOP takes an unsigned decrement and excludes it. FOR/NEXT visit n through0 (n+1 bodies). I' returns the innermost limit and DELTA-I returns limit-index; both work through helper calls using VM frames.

MEM+DO/MEM-DO end with LOOP and require positive stride. Zero/negative stride or wrapped addr+bytes throws-24 before consuming the arguments. MEM-DO skips bytes<stride. With bytes5/stride2 the offsets are0,2,4 upward and3,1 downward. Actual reads/writes retain their usual VM address checks. ARRAY>MEM multiplies count by size modulo cell width.

?DUP-IF and ?DUP-0=-IF compose with ELSE/THEN. CS-PICK/CS-ROLL/CS-DROP work in an open definition, including [ ... ]; MEM control entries cannot be picked/rolled. DONE resolves LEAVEs; its destination needs explicit UNLOOP cleanup. Existing work limits still interrupt zero-step loops and bypass CATCH. Native EOF rejects unfinished colon definitions.

The new operation/builtin tags change the ABI; recreate earlier-ABI images. Full restore, both dictionary append routes and SAVESYS are verified. [Details](../development/P07_IMPLEMENTATION.md).

## P07d: scoped parsing and forward references

| Word | Stack effect and behavior |
| --- | --- |
| NAME / PARSE-WORD | `( -- addr u )`; PARSE-NAME aliases. |
| STRING-PARSE | `( delim-addr delim-u -- addr u )`; return source before the first byte-string delimiter and consume it. Missing delimiter consumes the rest; empty delimiter returns empty without advancing. |
| EXECUTE-PARSING | `( ... addr u xt -- ... )`; execute xt once with a temporary string source, without interpreting the string automatically. |
| EXECUTE-PARSING-FILE | `( ... fid xt -- ... )`; execute xt with an initially empty file source; REFILL reads lines. Available with file support. |
| FORWARD | `( "name" -- )`; declare a colon definition to be supplied later in the same wordlist. |
| .UNRESOLVED | `( -- )`; diagnose unresolved forward declarations. |
| RECURSIVE | `( -- )`; compile-only. Makes the definition being compiled findable by its own name. Without it the name means the earlier word of that name, as in Forth 2012; use `RECURSE` or `RECURSIVE` for recursion. |

Scoped parsing restores SOURCE, raw >IN, source kind, BLK and source position on success or THROW. String storage is borrowed and must remain valid during the callback. File execution takes ownership after validation and closes once on success or error; the callback must not close/reuse the handle. Callback errors take priority over close errors.

Unresolved execution throws -259. A matching completed colon definition binds FORWARD; duplicate declarations and non-colon replacements are errors. Previously obtained xts retain their identity and execute the bound definition. FORGET of the target makes surviving references unresolved so they can bind again. RECURSIVE outside compilation throws -14. New builtin/WordKind tags change the ABI; recreate earlier-ABI images. [Details](../development/P07_IMPLEMENTATION.md).

P07 review clarifications: EXECUTE-PARSING-FILE requires an exclusively owned, open readable ordinary file. It rejects invalid ids, standard streams, active include sources and current input/output redirects before running the callback; those rejections retain caller ownership. An empty read validates the handle without consuming bytes or changing EOF/pushback. Read access and other aliases remain the caller's responsibility; pipes require their own close protocol. If CATCH changes an unfinished quotation context, the unfinished enclosing definition is abandoned; inner locals/controls are never restored into its parent. Completed top-level quotations remain valid.

Inside `]]`, Sigma supports dictionary compilation tokens, literals, locals, `[`/`]` and the documented string forms. Parser-only syntax such as `[']`, `[CHAR]`, `CHAR`, `POSTPONE`, locals declarations, `:NONAME`, `FORGET` and `REQUIRE-*` is unsupported there and gives an undefined-word error. This is a compatibility limitation relative to Gforth. SEE and stepping display names for internal compiler helpers; coverage includes the extended P07c controls. [Review](../reviews/P07_REVIEW.md).

## P08a: name tokens and wordlists

| Word | Stack effect | Meaning |
| --- | --- | --- |
| `.ID` | `( nt -- )` | Print a valid name token's name. |
| `.VOC` | `( wid -- )` | Print a valid wordlist's name. |
| `COMPILE-ONLY?` | `( nt -- flag )` | Test a name token's compile-only flag. |
| `CONTEXT` | `( -- addr )` | Address of the first-searched wordlist cell. |
| `CS-VOCABULARY` | `( "name" -- )` | Create a case-sensitive vocabulary. |
| `CS-WORDLIST` | `( -- wid )` | Allocate a case-sensitive wordlist. |
| `CURRENT` | `( -- addr )` | Address of the compilation wordlist cell. |
| `FIND-NAME-IN` | `( addr u wid -- nt\|0 )` | Find a name token in one wordlist. |
| `IN` | `( "vocabulary" "word" -- )` | Execute the next word with a vocabulary as one-shot compilation destination. |
| `IN-WORDLIST` | `( wid "word" -- )` | Execute the next word with wid as one-shot compilation destination. |
| `LATESTNT` | `( -- nt )` | Name token of the latest definition, including anonymous definitions. |
| `MAP-VOCS` | `( ... xt -- ... )` | Call xt with each wordlist from a snapshot of allocated ids. |
| `MWORDS` | `( "pattern" -- )` | List oldest-first names containing the optional pattern in the first wordlist. |
| `NAME>LINK` | `( nt -- previous-nt\|0 )` | Previous named entry in the same wordlist, or zero. |
| `NEXTNAME` | `( addr u -- )` | Copy a one-shot name for the next defining operation without parsing a name. |
| `OBSOLETE?` | `( nt -- flag )` | Test obsolescence; Sigma currently marks no definitions obsolete. |
| `ROOT` | `( -- )` | Replace the first search-order entry with Root. |
| `SEAL` | `( -- )` | Keep only the first search-order entry. |
| `TABLE` | `( -- wid )` | Allocate a case-sensitive wordlist without redefinition warnings. |
| `VLIST` | `( -- )` | Alias of Sigma WORDS. |
| `VOCS` | `( -- )` | List allocated wordlists and the fixed Macros namespace. |
| `WORDLIST-WORDS` | `( wid -- )` | List names from the specified wordlist in Sigma order. |
| `XT>NAME` | `( xt -- nt )` | Convert a valid execution token to a name token, including anonymous words. |

NEXTNAME copies up to255 bytes and replaces any pending NONAME/name; NONAME replaces it with an anonymous definition. Neither parses a new name when the defining operation runs. :NONAME and quotations do not consume the pending choice. Empty NEXTNAME is treated as anonymous in Sigma (LATEST returns0). CATCH restores the pending copied name; a full image restore clears it.

IN and IN-WORDLIST parse and execute one dictionary word with a temporary compilation destination. The old CURRENT is restored when that word returns or throws, even if it only starts a colon definition. IN requires a vocabulary; a constant holding a wid is not a vocabulary. Neither operation adds the destination to the search order.

CONTEXT addresses the first-search cell; CURRENT addresses the compilation-list cell. Store valid wids only. ROOT replaces the first search entry; SEAL keeps only that entry and rejects an empty order. CS-WORDLIST/CS-VOCABULARY distinguish exact byte spelling; TABLE also suppresses redefinition warnings. Ordinary lists retain ASCII case-insensitive search. Up to64 allocated lists are supported, plus the fixed Macros namespace.

COMPILE-ONLY? reads registered restrictions; control-word metadata is populated. A false result does not guarantee that a word can execute without an open compiler: body-specific guards still apply. Sigma leaves ]] unmarked so its existing use during temporary interpretation inside a definition remains available. OBSOLETE? validates nt and returns false: Sigma currently marks no words obsolete.

MWORDS uses case-sensitive substring matching and reads its optional pattern only from the current line. VLIST and WORDLIST-WORDS retain Sigma's oldest-first listing. MAP-VOCS visits a snapshot in descending allocated-id order, then Macros; callbacks receive wid and may use the stack below it. VOCS includes unnamed allocated lists. System list sets and display spacing differ from Gforth.

Name/execute tokens are valid only while their dictionary entries survive. NAME>LINK skips anonymous entries; LATESTNT and XT>NAME can identify anonymous definitions. Old numeric tokens must not be reused after FORGET or dictionary replacement. Vocabulary targets and case/table policy bits relocate on dictionary append; raw wid values stored as ordinary cells/constants are not automatically relocated. Earlier-builtin-ABI images must be recreated. [Implementation and validation](../development/P08_IMPLEMENTATION.md).

## P08b: addressable values and deferred actions

| Word | Stack effect | Behavior |
| --- | --- | --- |
| AVALUE | `( addr "name" -- )` | Define a VALUE with explicitly tracked logical-address storage. |
| ADDRESSABLE: | `( -- )` | Compatibility annotation; Sigma values already have stable backing storage. |
| ADDR | `( "name" -- addr )` | Address a value or, during compilation, a value-flavoured local. |
| :IS | `( "deferred" -- )` | Begin an anonymous definition assigned to the DEFER at successful semicolon. |
| PRESERVE | `( compilation: "deferred" -- ; runtime: -- )` | Restore the action captured at compilation, not the action present on entry. |
| WRAP-XT | `( ... action deferred callback -- ... )` | Temporarily install action, execute callback and restore the entry action. |

AVALUE does not allocate/free its target. TO, +TO and full-cell stores refresh its typed address record; partial writes damage it and prevent image saving until repaired by a full-cell update. Use logical data addresses, not xt/wid handles. Invalid address values can be held at runtime but cannot be serialized as valid addresses.

ADDR supports VALUE/AVALUE, FVALUE, 2VALUE, $VALUE and DEFER; it rejects constants, variables and variable-flavoured locals. Ordinary Sigma values need no annotation and produce no Gforth-style addressability warning. Compiled ADDR uses a relocatable word reference; its explicit interpretation token still returns an address immediately during compilation. Local addresses last only for that invocation's frame. To persist a raw returned address, use explicit address storage such as AVALUE, ACONSTANT or A!.

:IS accepts only DEFER (including synonyms). Its old action remains available to DEFERS until the definition completes. An error leaves the old action intact. An active :IS compiler cannot be saved/imported; completed definitions survive images normally.

PRESERVE requires compilation and captures a fixed action, including the uninitialized sentinel. WRAP-XT restores on normal return, THROW, interruption and work-limit errors; callback errors retain priority. Nested scopes are supported up to64. If FORGET/MARKER or successful full image restoration invalidates its target, cleanup never writes into the removed/reused cell; normal callback return then gives InvalidExecutionToken(-261), while an existing callback error is propagated. Forgetting unrelated later words does not invalidate the target. Runtime wrapper guards are not serialized; saving inside a valid scope snapshots the currently installed action.

Six public words and one hidden ADDR compilation action change builtin ABI/count. Recreate earlier-ABI images. [Implementation and validation](../development/P08_IMPLEMENTATION.md).

P08 review follow-up: lazy REQUIRE-* loading preserves NEXTNAME/NONAME on success and failure, and failed loading rolls back its case/table masks while retaining successful prerequisites. A successful full dictionary restore inside IN/IN-WORDLIST keeps the restored CURRENT; failed restore preflight still restores the previous CURRENT. MAP-VOCS stops with -261 if its callback handle is removed/reused, including on the final Macros callback. MAP-VOCS and WRAP-XT share a64-level guarded callback limit. If a WRAP-XT entry action is forgotten while its target survives, the target becomes uninitialized and normal return throws-261; a callback error retains priority. [Review and evidence](../reviews/P08_REVIEW.md).

## P09a exception diagnostics

`CATCH-NOBT ( xt -- 0 | n )` runs like CATCH while suppressing backtrace capture; `FAST-THROW ( n -- )` throws without capture (0 does nothing), and `NOTHROW ( -- )` clears pending trace information. `?IOR ( n -- )` checks host errno only for-1; `?ERRNO-THROW ( flag -- )` checks it for a nonzero flag. A nonzero errno maps to-512-errno.

`ASSERT-LEVEL ( -- addr )` initially contains1. `ASSERT0(` through `ASSERT3(` parse a current-line body through matching `)` and enable it when its level is no greater than ASSERT-LEVEL at compilation. ASSERT( uses level1; false assertions throw-2. Bodies are limited to512 bytes, nesting to16. New assertion controls require the debug group; legacy ASSERT( stays available.

`EXCEPTION ( addr u -- code )` copies a message (maximum4096 bytes). `EXCEPTIONS ( xt count -- first-code )` allocates a consecutive descending range; xt receives a zero-based index and returns addr u. Message records follow dictionary lifetime; removed codes are never reused during that VM lifetime. Images preserve records and rebase callback references; appending overlapping code ranges fails. Formatter errors retain the original numeric exception. Negative ALLOT that would truncate a live message record is rejected with -259 before changing HERE; use FORGET/MARKER to remove records with their dictionary entries.

`WARNINGS ( -- addr )` contains-1 initially;0 suppresses warnings and-4 makes them throw-281. `WARNING" text"` is compile-only and consumes a runtime flag: true emits the text to stderr under the current warning policy. Redefinition warnings retain their existing output channel; with-4 the old definition is preserved. [Policies and validation](../development/P09_IMPLEMENTATION.md).

## P09b stack display and source browsing

`CLEARSTACK`, `FCLEARSTACK` and `CLEARSTACKS` clear data, floating-point, or both stacks; return/call/loop/local state stays intact. `MAXDEPTH-.S ( -- addr )` initially holds9 and limits .S/F.S/`...`; negative limits give-24. `F.S-PRECISION ( -- width )` is a VALUE initially14, changed with TO (display widths1..4096). F.S keeps Sigma's field formatting. `...` prints cells as #decimal regardless of BASE, quotes live VM text pairs with escaped control characters and an80-byte preview, and shows compact floats without changing either stack. Untyped ordinal xts remain numeric.

`LOCATE name` and `XT-LOCATE ( xt -- )` select a definition. `L`, `N` and `B` show the current, next or previous source window. `BEFORE-LOCATE`/`AFTER-LOCATE` are VALUEs initially3/12, set with TO; a window has before+1+after lines, at most256, counting physical lines from1. `FANCY-AFTER-L` is the plain-browser presentation hook and adds no output. `\G` is an immediate comment through the current line; following lines in EVALUATE still run. In LOAD blocks the comment ends at the next 64-column boundary.

`WHERE name` lists recorded file uses. `BROWSE pattern` lists case-sensitive substring matches in the first search wordlist, oldest first. `WW ( u -- )`, `NW` and `BW` select and immediately display a result; indices start at0, and each boundary passes through no selection before wrapping. Results exclude later additions and are invalidated by dictionary deletion/full restore. `SHORT-WHERE` prints recorded names on each row, `EXPAND-WHERE` fully qualifies file names (relative paths need host cwd support), and `PREPEND-WHERE` groups rows under file headings. `UNUSED-WORDS` lists named entries in CURRENT without recorded file uses; terminal/indirect use is not inferred. A saturated use table gives-259. Missing locations follow WARNINGS.

`EDIT name` opens the definition; `G` opens the selected line or the start of the last N/B window. Set EDITOR to a command accepting `+line file`; configure a wait option or wrapper where needed. Unset/blank EDITOR gives-21; a failed command gives a host error. `GG` sends the next result/trace selection to the editor; `LL` sends it to Forth output. Repeat either twice to set the default. Explicit L/G/EDIT do not consume a pending choice. `WHEREG name` opens expanded uses in a private temporary file. Embedded source is also opened as a temporary copy. Edits to temporary copies are not imported, and the files are removed after the command returns. Editing a real source file does not automatically reload its definitions; include/reload it explicitly. Native Windows cmd paths containing quote, percent, exclamation or line breaks are unsupported.

`TT ( u -- )`, `NT` and `BT` select an absolute, next or previous saved exception frame. Up to32 VM/inline frames survive reporting so their source can be browsed or opened through GG. New VM traces replace the saved trace; browser errors without a new trace preserve it. NOTHROW, dictionary deletion and full restore invalidate it. Caught/suppressed errors do not create saved traces. These three words require debug and tools; other source/editor words require tools. Display/clear words remain available independently, except the float-specific ones. [Exact policies and verification](../development/P09_IMPLEMENTATION.md).

## P09c user return-stack extensions

| Word | Stack effect | Behavior |
|---|---|---|
| `F>R` | `( F: r -- R:r )` | Move all64 float bits to one user return cell. |
| `FR>` | `( R:r -- F:r )` | Move a return cell back to the float stack. |
| `FR@` | `( R:r -- R:r F:r )` | Copy the top return cell as a float. |
| `R'@` | `( R:x1 x2 -- R:x1 x2 x1 )` | Copy the second return item to the data stack. |
| `RPICK` | `( u -- x )` | Copy the zero-based user return item;0 is R@. |

Integer/float values share untyped64-bit return cells. VM call addresses, loop frames and locals are separate and cannot be read with these words. Invalid RPICK indices give-6 without consuming u. Transfers check capacity before consuming input. Signed zero and NaN payloads are preserved. The floating trio is omitted with-Dfloat=false; R'@/RPICK remain. Recreate old-ABI dictionary images after these builtin additions.

A dictionary capacity smaller than the builtin table (including hidden slots, Root copies and keyboard constants) is rejected at build time with the required minimum, rather than failing at startup.

Starting the editor was checked on Windows, Linux (WSL) and macOS on 2026-11-17. On Windows and Linux, `EDIT` and `G` passed `+line` and the file to a recording stand-in editor in three forms of EDITOR: a command found on PATH, a quoted executable path with a space in it, and that path followed by an option. Real editors were started with a quoted executable path too, without a terminal, and reported the line they opened: Neovim and the vim of Git under `C:\Program Files` on Windows, `/usr/bin/vim` on Linux. So EDITOR may begin with a quoted executable path (for example under Program Files) on Windows. Editing in the editor's screen after `EDIT` from the interactive prompt was checked on macOS (vim) and Linux (vim and nano, on a pseudo terminal, 2026-12-08); the check on Windows was omitted.

## Terminal presentation extension

Load `REQUIRE-EXTENSION ALSO EXTENSION` to control the alternate screen, cursor visibility and mouse reporting. Clear presentation requests when finished.

```forth
REQUIRE-EXTENSION ALSO EXTENSION
0 TERM-MODE! THROW
TERM-MODE@ . CR
PREVIOUS
```

This resets requests and prints `0`. See [Extension Manual, chapter 2](EXTENSION.md#2-terminal-display-and-standard-events) for masks and terminal requirements.

Presentation needs terminal stdin/stdout and VT support; POSIX also needs a nonempty TERM other than dumb. An unsupported nonzero request returns -21, an invalid mask -24, and a host failure -265. Windows ignores paste and retains native input records. Paste/mouse reports run only during raw input; the getter still retains their accepted requests. Controls bypass VM output capture. KEY/ACCEPT retain the alternate screen; REPL and SYSTEM temporarily restore normal presentation. Uncaught diagnostics and normal termination clear requests. Caught THROW retains them. See [the detailed design](../design/TERMINAL_CONTROL_DESIGN.md) for interruption limits, ownership and platform acceptance.

## Standard event waiting

After `REQUIRE-EXTENSION ALSO EXTENSION`, use `EKEY-WAIT` to wait for character, mouse, paste and EOF events with a deadline. Timeout differs from EOF. See [Extension Manual, chapter 2](EXTENSION.md#2-terminal-display-and-standard-events) for a selected-file example and result handling. Custom embedded hosts need typed input and Clock callbacks; legacy EKEY callbacks remain supported.

EKEY-WAIT also supports files selected by INFILE-EXECUTE when the host provides FileOps.event_wait. File input decodes UTF-8; ESC and byte 3 remain literal characters. Partial bytes belong to the host file slot and remain available through KEY-FILE/READ-FILE after scope exit. Embedded hosts without this optional callback throw -21 before consuming selected-file input. See [the file wait design](../design/FILE_INPUT_WAIT_DESIGN.md).

## Unicode grapheme boundaries

After `REQUIRE-EXTENSION ALSO EXTENSION`, `X-GRAPHEME` and `X-GRAPHEME-LAST` return the UTF-8 byte length of the first or last grapheme cluster. They use Unicode 18.0.0 boundaries, not display widths. See [Extension Manual, Grapheme boundaries](EXTENSION.md#grapheme-boundaries) for an example, validation scope and backward-scanning cost. Each supplied slice is independent text: cutting inside a cluster need not preserve its original boundaries.

## Filesystem extension

Load `REQUIRE-EXTENSION ALSO EXTENSION` for lexical path compaction, existing-path resolution, regular-file size and modification time, and OS synchronization of writes. These are distinct operations. See [Extension Manual, chapter 5](EXTENSION.md#5-filesystem-paths-and-unicode-text) for examples and limits.

`COMPACT-FILENAME` uses temporary storage proportional to input length, without a fixed 1024-byte limit. Negative metadata times use floor decomposition. `FLUSH-FILE` retains its existing meaning. Invalid ranges/negative lengths throw -9; missing files support or required host callbacks throw -21.

## ZIP files and compressed data

After `REQUIRE-EXTENSION ALSO EXTENSION`, the `ZIP-*` words read and make ZIP files, and `INFLATE`, `DEFLATE` and `CRC32` work on data in memory. ZIP64 and encryption are not supported, and each entry is held in memory as a whole. A program that makes files with the names in a ZIP must itself refuse absolute paths and `..` parts. See [Extension Manual, chapter 9](EXTENSION.md#9-compressed-data-and-zip-files) for examples, limits and errors.

## Execution budgets and interrupts (652)

After `REQUIRE-EXTENSION ALSO EXTENSION`, `EXEC-LIMITED` bounds work in the calling VM; debug support is also required. Budget exhaustion returns -280 and does not undo side effects or provide a continuation. See [Extension Manual, chapter 6](EXTENSION.md#6-execution-budgets-and-interruption) for a minimal example, units, nesting and interrupt limits. OS interrupts have a separate latch; pasted byte 3 in raw input remains text. Missing host support throws -21.

## Saved application autostart

Register a completed colon definition with `APP-ENTRY!` to run it once at startup of a SAVESYS executable. These are image-group words; selecting EXTENSION is unnecessary. See [Extension Manual, chapter 8](EXTENSION.md#8-saved-applications-and-runtime-resources) for registration/clearing examples and runtime resources. Audio, graphics, extension, debug and files are independent. Additional argument, exit and publication details follow. Invalid-target or defining-time registration errors retain the arguments and previous setting.

SAVE preserves registration too. LOAD-DICTIONARY preserves the receiving setting, including absence, and never autostarts merely on import. Redefining a name does not retarget registration; FORGET/MARKER deletion clears it. Recreate images using an older Builtin ABI.

A registered executable treats all ordinary arguments as application data, retaining empty, Japanese, spaced, -e, --format and -- strings. It does not automatically execute them as Forth or include them as files. argv0 is the current supplied name. The existing limit is 256 arguments including argv0, and strings plus NUL terminators must fit the argument area.

Only a leading `--sigma` enables host options; `--` separates them from application arguments. `app --sigma -- --sigma` passes literal --sigma as the first app argument. `app --sigma --no-app -- -e "WORDS BYE"` bypasses autostart without clearing registration and uses ordinary Forth processing. App format/lint requires this bypass and the debug feature. Host -m/-l options are rejected for saved executables.

Normal return and BYE exit through common block writeback and cleanup, without entering the REPL. QUIT retains the existing -e behavior: no diagnostic, status1. Ordinary THROW and cooperative interruption return status1. No new interrupt polling is added to the normal VM: Ctrl+C during computation without checkpoints follows OS termination, without guaranteed cleanup.

The executable must be readable. Recognized embedded-image read/CRC/ABI/entry/restore failure exits with status1; --no-app cannot bypass corrupt images. Arbitrary corruption that removes the footer marker cannot always be distinguished from a plain executable. SAVESYS writes a complete exclusive temporary in the same directory before atomic replacement; ordinary failures preserve an existing output. It rejects the running file identity, final symlinks/Windows reparse points and nonregular outputs. A writable destination directory is required. See [design](../design/SAVED_APPLICATION_STARTUP_DESIGN.md).

On Windows, a SAVESYS executable can be signed with Authenticode (for example `signtool sign` or `Set-AuthenticodeSignature`). The signature is added after the saved image, and the signed executable still finds its image and runs its APP-ENTRY. Signing changes the file, so sign it after SAVESYS, as the last step. SAVESYS always writes an unsigned executable: it leaves out the certificate of a signed Sigma or of a signed saved executable it starts from, and clears the certificate entry and the checksum in the PE header. Sign each new executable again. An executable saved by Sigma 0.15.2 or earlier from a signed Sigma keeps that Sigma's certificate inside it and cannot be signed correctly; start it with this version as `app --sigma --no-app -- -e "SAVESYS app.exe BYE"` to save it again, then sign the new file. Sigma finds the certificate by its place in the file; it does not check whether the signature can be trusted, which Windows does.


## Nonblocking I/O

Use `WAIT-FILES`/`WAIT-WRITABLE` for readiness and `READ-AVAILABLE`/`WRITE-AVAILABLE` for partial transfers. Distinguish partial progress, EOF and timeout. Load `REQUIRE-EXTENSION ALSO EXTENSION`. See [the Extension Manual](EXTENSION.md#3-nonblocking-file-io) for runnable examples, ownership and error handling.

## Child processes and pipes

`PROC-*` starts a child with explicit arguments and manages stdin/stdout/stderr pipes and termination. It does not invoke a shell implicitly. Drain large output while the child runs. Existing `OPEN-PIPE`/`CLOSE-PIPE` also provide one-way shell pipes. Load `REQUIRE-EXTENSION ALSO EXTENSION`. See [the Extension Manual](EXTENSION.md#4-child-processes-and-pipes) for runnable examples, ownership and error handling.

## Binary standard output and diagnostics

`STDOUT-BINARY ( flag -- ior )` writes out pending output and then makes standard output binary (true) or text (false, the default); on Windows, text output turns LF into CR LF and binary output writes every byte as it is. `DIAGNOSTICS-TO-STDERR ( flag -- )` sends error messages, backtraces and warnings to standard error, so that standard output carries only the data of the program. An image does not hold either setting. Load `REQUIRE-EXTENSION ALSO EXTENSION`. See [the Extension Manual](EXTENSION.md#4-child-processes-and-pipes) for a runnable example.

## Tasks and combined waits

Run calculations in an isolated worker from a dictionary snapshot, with copied input and results. Release tasks and snapshots separately. Combined waits cover task, I/O and paint conditions; a wait timeout does not cancel work. Load `REQUIRE-EXTENSION ALSO EXTENSION`. See [the Extension Manual](EXTENSION.md#7-tasks-and-combined-waits) for runnable examples, ownership and error handling.
