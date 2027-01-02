# A study of turtle graphics in LOGO

English · [日本語](LOGO_TURTLE_STUDY.ja.md) · [Index](README.md)

Created on 2026-11-19. **This study explores a specification. No implementation had been chosen.** It describes ways to build a LOGO interpreter with turtle graphics in Forth on FORTH/Sigma, the decisions required and potential problems.

- File names identify the Sigma code and documentation behind verified statements. Open questions and conjectures are marked separately.
- [Section 2.4](#24-logo-specification-findings) records how Codex checked LOGO behavior on 2026-11-19 against primary web sources including the UCBLogo user manual and implementation notes and the FMSLogo manual. These findings come from documents. Neither interpreter was run.
- The text incorporates two Codex reviews covering Sigma facts and document structure, then the LOGO specification.
- The proposed approach alone does not establish adoption. Section 1 records the user's decisions on placement and shared infrastructure. [Section 4](#4-decisions) lists the remaining choices. Record adopted choices in [Decisions](DECISIONS.md).

## 1. Assumptions chosen by the user

| Topic | Decision |
|---|---|
| Language | Implement in Forth without an external interpreter such as Python. |
| Placement of LOGO | Keep the language, turtle and UI in an external Forth application. Keep LOGO-specific features out of the Sigma core (Zig, embedded `.fs` and build settings). |
| Shared startup | Task 1066 under 1003 adjusts the Sigma core to launch saved applications. Other Forth applications can use the same facility. See the [plan](../plans/SAVED_APPLICATION_STARTUP_PLAN.md). |
| Usage | Load the script with `INCLUDE`. The executable created with `SAVESYS` interprets LOGO programs and draws the result. |
| Launch | Use shared SAVESYS startup. LOGO input, UI and behavior after drawing remain open ([section 4.6](#46-launch)). |

## 2. Existing facilities

### 2.1 Drawing (`src/graphics/graphics.fs`, `src/graphics/graphics_float.fs`)

| Word | Purpose |
|---|---|
| `LINE ( x1 y1 x2 y2 -- )` | Draw in pixel coordinates and clip at the image edges. |
| `MLINE ( F: x1 y1 x2 y2 -- )` | Draw in mathematical coordinates with y increasing upward. Set the range with `X-RANGE` and `Y-RANGE`. Width and height determine the two scale factors independently (see `(M>PX)` and `(M>PY)` in `graphics_float.fs`). |
| `COLOR ( r g b -- )`, `COLOR! ( rgb -- )` | Set the drawing color. |
| `CLS`, `PSET`, `CIRCLE`, `TEXT` | Clear, plot a point, draw a circle or render text. |
| `SHOW`, `FRAME ( ms -- )` | Present the image. `FRAME` waits before presenting for animation. |
| `NEW-IMAGE`, `DRAW-TO`, `PUT-IMAGE`, `TRANSPARENT` | Draw and composite offscreen images (256 images, up to 1 GiB combined). See Images in `graphics.fs`. |

The division of drawing responsibilities in `docs/design/DECISIONS.md` assigns `LINE`, `RECT`, `CIRCLE`, `PLOT`, the turtle and similar features to Forth.

`REQUIRE-GRAPHICS` registers words in the `GRAPHICS` vocabulary and restores the previous search order, current definition vocabulary and `BASE` after loading (start of `graphics.fs`).

### 2.2 Forth words and rules

The following registrations appear in `src/core/help_text.zig`.

`FSIN`, `FCOS`, `FSINCOS`, `EVALUATE`, `INCLUDED`, `OPEN-FILE`, `READ-LINE`, `>FLOAT`, `FVALUE`, `:NONAME`, `SLITERAL`, `POSTPONE`, `WORDLIST`, `SEARCH-WORDLIST`, `EXECUTE-PARSING`, `ALLOCATE`, `REFILL`, `SOURCE`, `RECURSE`, `RECURSIVE`, `FORWARD`, `UNLOOP`, `MARKER`, `CS-VOCABULARY`. The file `graphics_float.fs` uses `F:` locals.

The following rules affect translator design.

| Rule | Source |
|---|---|
| During definition, the word's name refers to the preceding definition of the same name. Use `RECURSE` or `RECURSIVE` for self-calls. | `RECURSIVE` in `docs/manual/USER_MANUAL.ja.md` and `lookupIn` in `src/core/wordlists.zig`, which excludes the current definition from lookup. |
| Use `FORWARD` for a later colon definition in the same vocabulary. Executing an unresolved declaration gives -259. | `FORWARD` in `docs/manual/USER_MANUAL.ja.md` |
| During compilation, local names take priority over every dictionary word. | `handleToken` in `src/forth.zig` |
| Local names ignore ASCII case. | `src/core/local_variables.zig` |
| Ordinary vocabularies ignore case. Use `CS-VOCABULARY` for case-sensitive vocabularies. | `lookupIn` in `src/core/wordlists.zig` and `CS-VOCABULARY` in `help_text.zig` |
| Each definition has at most 64 locals. | `max_locals` in `src/core/memory_map.zig` |
| Control structures such as `IF` and `DO` are compile-only. | `handleToken` in `src/forth.zig` (`error.CompileOnly`) |
| Before `EXIT` inside a loop, use `UNLOOP`. | `UNLOOP` in `help_text.zig` |
| `F>S` truncates toward zero, saturates out-of-range inputs and returns zero for NaN. | `F>S` in `help_text.zig` |
| Executing a word created with `MARKER` removes all later words and files loaded after it. | `MARKER` in `help_text.zig` |
| During `EVALUATE`, `SOURCE` covers the entire string. The input name is `*evaluated string*`. | `SOURCE` in `help_text.zig` and `evaluate_source_name` in `src/core/memory_map.zig` |

### 2.3 SAVESYS findings

- A `SAVESYS` executable starts with its saved dictionary (dictionary saving and standalone executables in `docs/manual/USER_MANUAL.ja.md`).
- The dictionary excludes the framebuffer. Recreate it with `GFX-INIT` after startup (`docs/manual/GRAPHICS_MODES.ja.md`).
- Image handles created before `SAVE` or `SAVESYS` become invalid (Images in `graphics.fs`).
- An address returned by `ALLOCATE` and kept in an ordinary variable does not remain valid across `SAVE` or `SAVESYS` (`docs/manual/USER_MANUAL.ja.md`).
- The executable starts with the `-m` and `-l` sizes in effect when saved (`docs/manual/USER_MANUAL.ja.md`).

### 2.4 LOGO specification findings

Sources include the UCBLogo user manual (<https://people.eecs.berkeley.edu/~bh/usermanual>, HTML <https://people.eecs.berkeley.edu/~bh/docs/html/usermanual.html>), the UCBLogo implementation notes (<https://github.com/jrincayc/ucblogo-code/blob/master/plm>) and the FMSLogo manual (<https://fmslogo.sourceforge.io/manual/>).

**Commands.** UCBLogo includes all commands listed in section 4.

| Command | Meaning in UCBLogo |
|---|---|
| `FD` / `BK` | Move forward or backward. `BK` preserves heading. |
| `RT` / `LT` | Turn clockwise or counterclockwise. |
| `PU` / `PD` | Raise or lower the pen. |
| `HOME` | Return to the origin and set heading to 0 degrees. |
| `SETXY` | Set position using two inputs. |
| `SETH` | Set heading. |
| `CS` | Clear the drawing and reset position and heading. |
| `SETPC` | Set pen color. |
| `ST` / `HT` | Show or hide the turtle. |
| `ARC` | Draw an arc centered on the turtle without moving it. The starting point differs in FMSLogo. |
| `LABEL` | Draw text starting at the turtle. |
| `FILL` | Fill the enclosed region containing the turtle. The manual describes platform differences. FMSLogo has a separate fill color (`FLOODCOLOR`). |
| `SETPENSIZE` | Specify pen width with an integer or a two-element list. |
| `LOCAL` | Create a procedure-local variable with no initial value. |
| `THING` | Return the value of a named variable. `:X` is equivalent to `THING "X`. |
| `WINDOW` | Allow movement beyond the drawing area. |
| `WRAP` | Reappear on the opposite side after crossing an edge. **The UCBLogo default.** |
| `FENCE` | Raise an error on attempted crossing. |

**Control and variables**

| Command | Findings |
|---|---|
| `TO` / `END` | A `TO` line, a body and a line containing only `END`. Optional and rest parameters are possible. |
| `REPEAT` | Repeat the specified number of times. |
| `REPCOUNT` | Count from 1 in the innermost active `REPEAT` or `FOREVER`. Return -1 outside both. Called procedures can also read it. |
| `IF` / `IFELSE` | Test `TRUE` or `FALSE`. `IFELSE` can also return the selected value. |
| `STOP` | End the enclosing procedure without a value, even inside a loop. |
| `OUTPUT` | Return a value to the caller and end the procedure. |
| `MAKE` | Update an existing variable of that name or create a global. |

**Coordinates and heading.** UCBLogo places `[0 0]` at the center of the graphics window. Positive x points right, positive y up. Angles increase clockwise from the positive y axis. FMSLogo uses the same convention around the center of the drawing surface, which may differ from the visible center after scrolling.

**Tail calls.** UCBLogo optimizes tail calls beyond self-recursion. It treats the input expression to `OUTPUT` as a tail position too (implementation notes, sections 2.2, 3.1 and 3.2).

**Dynamic scope.** In UCBLogo and FMSLogo, procedures can see their callers' locals.

**Minus sign.** Whitespace immediately before a minus sign with no whitespace after it makes the sign unary.

| Expression | Meaning |
|---|---|
| `FD :A - 10` | Move forward by the value of `:A` minus 10. |
| `FD :A -10` | The argument to `FD` ends at `:A`, leaving `-10` as a separate expression. |
| `FD - 10` | Unary minus. Move forward by -10. |

**Arity with parentheses.** `(SUM 1 2 3)` yields 6. Each procedure specifies minimum and maximum argument counts even with parentheses.

**Color numbers**

| Number | UCBLogo | FMSLogo |
|---:|---|---|
| 0 | black | Black |
| 1 | blue | Blue |
| 2 | green | Lime |
| 3 | cyan | Cyan |
| 4 | red | Red |
| 5 | magenta | Magenta |
| 6 | yellow | Yellow |
| 7 | white | White |
| 8 | brown | Brown |
| 9 | tan | Tan |
| 10 | forest | Olive |
| 11 | aqua | Sky Blue |
| 12 | salmon | Salmon |
| 13 | purple | Medium Purple |
| 14 | orange | Orange |
| 15 | grey | Dark Gray |

- UCBLogo provides colors 0–7 across platforms. Colors 8–15 are initial settings where supported. The study did not compare RGB values between the two systems.
- UCBLogo takes RGB as a list of three percentages. FMSLogo uses 0–255 per component.
- UCBLogo defaults to a white pen on black. FMSLogo defaults to black on white.

**Licensing.** The upstream README and the start of the UCBLogo manual specify GPL version 3 or later. Brian Harvey makes *Computer Science Logo Style* available on his website for personal use and prohibits resale and redistribution (<https://people.eecs.berkeley.edu/~bh/logo.html>).

## 3. Proposed approaches

### 3.1 Components

Use two external `.fs` files.

| Tentative file name | Contents |
|---|---|
| `turtle.fs` | Turtle library. Define `FD`, `BK`, `RT`, `LT`, `PU`, `PD`, `HOME`, `SETXY`, `SETH`, `CS`, `SETPC` and related words using `MLINE`, `FSINCOS` and other primitives. Forth code can call these words directly. |
| `logo.fs` | LOGO-to-Forth translator. |

### 3.2 Translation steps

1. Place LOGO source from a string or file into a buffer allocated at runtime.
2. Tokenize words, numbers, `:variable`, `"word`, `[`, `]` and operators. Use the whitespace rules in section 2.4 to distinguish unary and binary minus.
3. Pass 1 collects `TO … END` definitions and builds a table of required, optional and rest parameters per procedure.
4. Pass 2 parses the program and builds a Forth source string.
   - Map all LOGO procedure names, arguments, locals and globals to internal Forth names to prevent collisions (8-2).
   - Before emitting definitions, declare every internal procedure name with `FORWARD` to support later definitions and mutual recursion (8-6).
   - Wrap commands outside procedures in `:NONAME … ;`, compile and then execute them because control structures are compile-only (7-7).
5. Pass the completed string to `EVALUATE`.

Example translation. The internal forms `L.TREE` and `l.len` are tentative pending 8-2.

```logo
TO TREE :LEN
  IF :LEN < 5 [STOP]
  FD :LEN LT 30 TREE :LEN * 0.7
  RT 60 TREE :LEN * 0.7
  LT 30 BK :LEN
END
```

```forth
FORWARD L.TREE
: L.TREE { F: l.len -- }
   l.len 5e0 F< IF EXIT THEN
   l.len FD  30e0 LT  l.len 0.7e0 F* RECURSE
   60e0 RT  l.len 0.7e0 F* RECURSE
   30e0 LT  l.len BK ;
```

Neither call to `TREE` is in tail position because both have subsequent operations. The code compiled as written in Sigma 0.15.10. With `:LEN` set to 100, it drew a tree with 1022 lines and restored the original position and heading (verified on 2026-12-31).

| LOGO | Forth translation | Considerations |
|---|---|---|
| `TO name :a :b … END` | `: internal-name { F: a F: b -- } … ;` | Repeat `F:` for each parameter because it applies only to the next name. Decide how to handle optional and rest parameters (7-1). |
| `REPEAT n [ … ]` | Convert the count to an integer and use `0 ?DO … LOOP`. | Handle negative and fractional values, NaN and excessive counts. A loop index alone cannot expose `REPCOUNT` to called procedures (7-6). |
| `IF condition [ … ]`, `IFELSE condition [ … ] [ … ]` | `IF … THEN`, `IF … ELSE … THEN` | Boolean representation (2-4) and value-producing `IFELSE`. |
| `STOP` | `EXIT` | Issue one `UNLOOP` per enclosing loop being left before `EXIT`. |
| `OUTPUT value` | Return the value and use `EXIT`. | Handle `UNLOOP` inside loops and check that the caller uses the result (2-4). |
| `MAKE "X 10` | Assign to an existing variable of that name or create a global. | Distinguish locals from globals (7-2). |

Build the translator around a word that accepts LOGO source, interprets it and draws. Add the code that invokes it once the launch method is settled.

### 3.3 Comparing execution models

| Method | Advantage | Disadvantage |
|---|---|---|
| Translate into Forth source and use `EVALUATE` | Readable output and straightforward named locals. | This proposal omits building and executing lists at runtime with operations such as `RUN`. |
| Execute directly in a Forth interpreter for LOGO | Can support `RUN` and lists. | Larger implementation. |

There are no comparative timings. Translation may be faster (conjecture). `EVALUATE` can interpret strings at runtime. Omitting `RUN` is a scope choice in this proposal.

## 4. Decisions

Claude Code proposed the recommendations below. They await a decision. The last column lists related questions.

### 4.1 LOGO dialect and scope

| ID | Topic | Options | Recommendation | Related |
|---|---|---|---|---|
| 1-1 | Dialect | UCBLogo, FMSLogo or custom | UCBLogo | Section 2.4 |
| 1-2 | Scope | ① Turtle commands only. ② Add `REPEAT`, `IF`, `TO`, arithmetic and variables. ③ Also add list processing and `RUN`. | ② | 7-1 |
| 1-3 | Unsupported commands | Stop with an error or ignore | Stop with an error | |

### 4.2 Language details

| ID | Topic | Options | Recommendation | Related |
|---|---|---|---|---|
| 2-1 | Numbers | Floating point or integers | Floating point | 9-1 |
| 2-2 | Variable visibility | Dynamic scope as in LOGO or lexical scope as in Forth | Lexical scope | 7-2, issue 2 |
| 2-3 | Case | Insensitive or sensitive | Ignore case, as Sigma does for ordinary vocabularies and locals (section 2.2). | |
| 2-4 | Values and results | Represent numbers, booleans (`TRUE`/`FALSE`) and words (`"word`) in Forth. Distinguish procedures with and without results. Detect missing arguments, unused values and attempts to use results of procedures that return none. | Open. Decide the extent of nonnumeric support alongside 1-2. | Section 3.2, issue 20 |

### 4.3 Turtle movement

| ID | Topic | Options | Recommendation | Related |
|---|---|---|---|---|
| 3-1 | Coordinates | Origin at center, y upward (UCBLogo), or pixel units from top left | Origin at center | |
| 3-2 | Screen size | Fixed or programmable | Fixed default and a command to change it | 3-5 |
| 3-3 | Heading | Clockwise from up (UCBLogo) or counterclockwise from right | Clockwise from 0 degrees at the top | |
| 3-4 | Edges | Go beyond (`WINDOW`), wrap to the opposite edge (`WRAP`, UCBLogo default) or raise an error (`FENCE`) | Open. Use `WRAP` by default for compatibility. Existing `LINE` clipping makes `WINDOW` easier, but this would change the default. | Section 2.4 |
| 3-5 | Units and pixels | Pixels per unit, aspect ratio and window resizing | Open. Consider one pixel per unit with a fixed aspect ratio. `MLINE` scales width and height independently, so ranges affect the aspect ratio. | Section 2.1 |

### 4.4 Display

| ID | Topic | Options | Recommendation | Related |
|---|---|---|---|---|
| 4-1 | Turtle | Show it (`ST`/`HT`) or hide it | Hide initially | Issue 12 |
| 4-2 | Drawing progress | Present after every step or once at completion | Both, with configurable speed | |
| 4-3 | Colors | UCBLogo indexes 0–15, RGB (UCBLogo percentages or FMSLogo 0–255) or both. Choose default background and pen colors. | Both. Follow 1-1 for scale and defaults. | Section 2.4 |
| 4-4 | Pen width | One pixel or adjustable with `SETPENSIZE` | One pixel initially | |

### 4.5 Forth structure

| ID | Topic | Options | Recommendation | Related |
|---|---|---|---|---|
| 5-1 | Files | Separate `turtle.fs` and `logo.fs` or a single file | Separate | |
| 5-2 | Names | LOGO abbreviations such as `FD` or different names | Abbreviations | 9-1 |
| 5-3 | Vocabulary | Dedicated or `FORTH` | Dedicated | 8-2, 8-7 |
| 5-4 | Execution | Translation and `EVALUATE` or direct interpretation | Translate and use `EVALUATE` for easy inspection. | Section 3.3 |
| 5-5 | Location | `examples/logo/` or a new `lib/` | Open | |

### 4.6 Launch

Decide how the executable produced by `SAVESYS` starts and receives LOGO programs.

| ID | Topic | Details | Related |
|---|---|---|---|
| 6-1 | Startup | What starts with the executable and where does the LOGO program come from? Options include a LOGO prompt, a loading word at the Forth prompt or input in a window. | 7-3 |
| 6-2 | Startup word | Use registration and automatic launch in shared facility 1066. The LOGO application supplies a Forth startup word. The shared API was scheduled for design in 1067. Alternatives at this stage include `logo.exe -e "startup-word"` or a startup `.fs` file. | [Shared startup](../plans/SAVED_APPLICATION_STARTUP_PLAN.md) |
| 6-3 | After drawing | Keep the window open and wait or exit. | |
| 6-4 | Initialization | Recreate images with `GFX-INIT`, handles for the canvas and turtle, and translator tables and buffers after startup (section 2.3). | Issue 12 |

On 2026-11-19 the user chose to keep LOGO outside Sigma and develop shared application startup under 1003. See [Decisions](DECISIONS.md). The following observations predate shared startup and establish only the behavior available at that time.

- A `SAVESYS` executable handles command-line arguments like Sigma. After restoring the dictionary, it processes files from left to right with `INCLUDED` and runs the string in `-e string` as Forth. With no arguments it enters the interactive prompt. See the argument loop in `src/main.zig` and the startup/input and saving/standalone executable sections of `docs/manual/USER_MANUAL.ja.md`.
- A program can access arguments using `ARGC`, `ARGV`, `ARG`, `SHIFT-ARGS` and `NEXT-ARG`. An argument consumed by `NEXT-ARG` in a file is no longer processed as another file (`docs/manual/USER_MANUAL.ja.md`).

### 4.7 Translator behavior

| ID | Topic | Options | Recommendation | Related |
|---|---|---|---|---|
| 7-1 | Command list | After 1-2, decide individually on `FD`, `ARC`, `LABEL`, `FILL`, `MAKE`, `LOCAL`, `THING`, optional and rest arguments to `TO` and other operations. Dialects differ on `ARC` and `FILL`. | Open. Start with section 2.4. | 1-2 |
| 7-2 | Variables | Translate globals, uninitialized `LOCAL` and `MAKE` inside procedures (update an existing name or create a global). A Forth local declaration may be invalid at the position of `LOCAL`. Decide how to group declarations and initialize them. | Open | 2-2 |
| 7-3 | Interactive input | Handle multiline `TO … END` and lines referring to undefined procedures (issue 5). | Open | 6-1 |
| 7-4 | Output | Optionally save generated Forth to a file. | Support this for inspection. | |
| 7-5 | Diagnostics | Specify message format, language and LOGO positions for translation, compilation and execution errors. | Show LOGO file name and line. Language remains open. | Issue 13 |
| 7-6 | `REPEAT` and `REPCOUNT` | Decide whether to allow negative, fractional, NaN or excessive counts. `F>S` truncates, saturates and maps NaN to zero. Choose where to keep `REPCOUNT` state. | Open | Section 3.2 |
| 7-7 | Top-level commands | Compile and execute inside `:NONAME … ;`. Choose one line or a group of commands per wrapper. | Open | Issue 18 |

### 4.8 Strategies for specific issues

These issues from section 5 require a policy decision.

| ID | Topic | Options | Recommendation |
|---|---|---|---|
| 8-1 | Tail calls (issue 1) | Turn only self-tail calls into loops, also handle other tail calls, or handle neither. | Convert self-tail calls into loops. Other tail calls remain open. |
| 8-2 | Name collisions (issue 4) | Map LOGO procedures, parameters, locals and globals to internal Forth names using prefixes or numbers. | Use a dedicated vocabulary and internal names. Naming format remains open. |
| 8-3 | Stopping runaway programs (issue 9) | A key, closing the window or Sigma's interrupt handling. | Open. First test interrupts during drawing. |
| 8-4 | Dictionary growth (issue 14) | Decide whether to discard previous definitions with `MARKER` on every load. It removes every later word, so keep resident libraries and user definitions safe. | Discard earlier definitions and decide the layout at the same time. |
| 8-5 | Build variants (issue 15) | Full builds only or also variants such as `-Dfloat=false`. | Full builds only. |
| 8-6 | Recursion and forward references (issue 5) | Use `RECURSE` for self-calls and `FORWARD` for later definitions and mutual recursion. | Use this approach. |
| 8-7 | Search order and restoration (issue 4) | Order `FORTH`, `GRAPHICS` and the dedicated vocabulary for library loading, translation and compilation. Restore search order, current vocabulary and `BASE` on success and error. | Order open. Restore as `REQUIRE-GRAPHICS` does. |
| 8-8 | Error cleanup (issue 14) | Clean up definitions, tables and buffers after compilation failure and decide what survives runtime errors. | Open |

### 4.9 Forth words and runtime

| ID | Topic | Options | Recommendation |
|---|---|---|---|
| 9-1 | Turtle words for Forth callers | Names and stack effects. Accept integers (`( n -- )`) or floating-point values (`( F: r -- )`). | Floating-point values, consistent with 2-1. |
| 9-2 | Memory size at `SAVESYS` | The executable starts with the saved `-m` and `-l` sizes. Choose sizes for deep recursion and large programs. | Open pending issue 10. |

### 4.10 Validation and publication

| ID | Topic | Options | Recommendation |
|---|---|---|---|
| 10-1 | Validation method | LOGO test programs, expected results such as image comparisons, and comparison against UCBLogo, which would require obtaining it. | Open. Write original tests (issue 17). |
| 10-2 | Speed target | Decide the required speed. | Open. Check with the user before timing. |
| 10-3 | Documentation | Decide whether to provide a manual in English and Japanese. | Provide both. |
| 10-4 | Distribution | Decide whether to distribute the executable. Distribution would require release build and installer scripts. | Open. |

### 4.11 Decisions to make first

These choices determine the size and structure of the translator.

- 1-2 (scope)
- 2-1 (numbers) and 2-4 (values and results)
- 2-2 (variable scope)
- 6-1 (launch)

## 5. Issues

The issues appear in descending order of impact.

### 5.1 Changed behavior or failure to run

| ID | Issue | Details | Related |
|---|---|---|---|
| 1 | Tail calls | LOGO programs can loop indefinitely by calling themselves last, as when `SPIRAL` performs `FD :N RT 90` then calls `SPIRAL :N + 2`. UCBLogo optimizes tail calls (section 2.4). A direct translation to Forth grows the return stack until it overflows. | 8-1 |
| 2 | Dynamic scope | Under lexical scope a program relying on the caller's variables can read a different value or fail. | 2-2, 7-2 |
| 3 | Lists as programs | This proposal handles only literal `[ ]` and omits `RUN`, executing lists in variables and executing lists built at runtime. | 1-2 |
| 4 | Name collisions | Generated Forth uses `IF`, `DO`, `LOOP`, `I`, `EXIT` and other words. Depending on search order, a LOGO procedure named `LOOP` or `I` may take precedence. Locals precede dictionary words, so parameters named `IF` or `EXIT` can hide control words. Both kinds of collision ignore case. Sigma already uses `FORWARD` for forward declarations. | 8-2, 8-7 |
| 18 | Top-level control | Because `IF` and `DO` are compile-only, simply passing translated top-level `REPEAT` or `IF` text to `EVALUATE` fails. | 7-7 |
| 19 | Leaving loops | Inside a loop, `STOP` and `OUTPUT` must perform `UNLOOP` before `EXIT`. | Section 3.2 |
| 20 | Value types | Even with floating-point numbers throughout, translating `IF` conditions and `OUTPUT` requires a representation for booleans and words and a convention for procedures that return values. | 2-4 |

### 5.2 Parsing

| ID | Issue | Details | Related |
|---|---|---|---|
| 5 | Arity and resolution | Parsing `TREE :LEN * 0.7` requires the arity of `TREE`, including optional and rest parameters. Use a two-pass approach or a different parsing strategy. With line-at-a-time input the argument boundary is unknown for an undefined procedure. Forth looks up names during compilation, so later definitions and mutual recursion need forward declarations. | 7-3, 8-6 |
| 6 | Minus sign | `FD :A - 10`, `FD :A -10` and `FD - 10` mean different things (section 2.4). Follow UCBLogo whitespace rules. | Section 3.2 |
| 7 | Arity in parentheses | Parentheses can change the argument count as in `(SUM 1 2 3)`. Each procedure sets its own limits. | 7-1 |
| 8 | Dialects | LOGO has no single standard. UCBLogo and FMSLogo differ in the start of `ARC`, the color for `FILL`, RGB scales and default backgrounds. | 1-1 |

### 5.3 Runtime

| ID | Issue | Details | Related |
|---|---|---|---|
| 9 | Stopping runaway programs | Users need a way to stop them. Sigma interrupts such as Ctrl+C during drawing were checked later. | 8-3 |
| 10 | Deep recursion | A definition can have 64 locals (section 2.2). The capacity of the return stack and local storage for deeply recursive fractals was checked later. Use `-r` to set the return stack size. | 9-2 |
| 11 | Speed | `LINE` implements Bresenham in Forth. Very large numbers of lines may be slow (conjecture without timing data). Presenting every step adds overhead. | 10-2 |
| 12 | Turtle display | Drawing the turtle directly on the display requires restoring the lines beneath it when erasing. One option is to draw lines on a canvas (`NEW-IMAGE`), copy it to the screen and draw the turtle on top each time. Recreate handles at startup because `SAVESYS` invalidates them. | 4-1, 6-4 |
| 13 | Error locations | Translation, compilation and runtime provide different information. During `EVALUATE`, `SOURCE` covers the whole string and the source name is `*evaluated string*` (section 2.2). Determine how to map positions in generated text to LOGO procedures and lines. | 7-5 |
| 14 | Dictionary growth and cleanup | Every reload adds definitions through `EVALUATE`. Position `MARKER` so removing all later words preserves resident libraries. Also handle partial compilation failure. | 8-4, 8-8 |

### 5.4 Environment and licensing

| ID | Issue | Details | Related |
|---|---|---|---|
| 15 | Build variants | `-Dfloat=false` omits floating-point words and `graphics_float.fs`. `-Dfiles=false` prevents reading LOGO files. `-Dgraphics=false` prevents drawing. | 8-5 |
| 16 | Case | Ordinary Sigma vocabularies and locals ignore case (section 2.2), matching LOGO. Name collisions also ignore case (issue 4). | 2-3 |
| 17 | Licensing | UCBLogo uses GPL v3 or later. As with gforth, project policy permits studying behavior but excludes incorporating the code. Usage terms vary among manuals and textbook example programs (section 2.4). Check each before including it in tests or examples. | 10-1 |

## 6. Checks

| Question | Method |
|---|---|
| Does section 2.4 match actual UCBLogo and FMSLogo behavior? | Obtain and run both systems. |
| How does FMSLogo handle a two-element list for `SETPENSIZE`? The manual's `SETPENSIZE` and `PENSIZE` entries disagree. | Run FMSLogo. |
| Does UCBLogo accept exactly 100 for an RGB component? What are the RGB values of indexed colors in both systems? | Consult the documentation or run the systems. |
| Does the example in section 3.2 compile and run in Sigma? | Yes, verified on 2026-12-31 with 0.15.10. |
| Do interrupts work during drawing? | Try in Sigma. |
| Is there enough return stack and local storage for deep recursion? | Try in Sigma. |
| How fast is drawing with many lines? | Ask the user before measuring. |
| How should a fixed word run at startup (6-2 in section 4.6)? | Develop shared Sigma startup in 1066 under 1003. The external Forth application will supply the LOGO startup word using the API designed in 1067. |
