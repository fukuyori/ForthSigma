# LOGO and turtle graphics specification

English · [日本語](SPECIFICATION.ja.md) · [Index](../README.md)

Created on 2026-11-28
Parent task 1475 (turtle implementation 1476, LOGO implementation 1477)

## 1. Scope and sources

This is an external Forth script running on the full-featured ForthSigma build.
It stays outside the Sigma core.
It supports UCBLogo turtle commands and a subset of procedures, control flow and arithmetic.
Full compatibility with UCBLogo is outside the scope.

The user decisions of 2026-11-28 in the section on LOGO and turtle graphics specifications in `docs/design/DECISIONS.md` take precedence.
Only the facts recorded in section 2.4 of `docs/design/LOGO_TURTLE_STUDY.md` serve as evidence of UCBLogo behavior.
Throughout this document, “design choice” identifies a detail this specification settles where those decisions leave it open.
Such choices make no claim about verified UCBLogo behavior.
Chapter 12 lists the choices and their rationale.

## 2. Files and startup

| File | Contents |
| --- | --- |
| `emu/logo/turtle.fs` | `TURTLE` vocabulary, state, drawing to images, display and input |
| `emu/logo/logo.fs` | `LOGO` vocabulary, lexical analysis, two-pass translation, execution and startup entry point |
| `emu/logo/test-turtle.fs` | Headless state and pixel checks |
| `emu/logo/test-logo.fs` | Headless translation, execution, error and cleanup checks |
| `emu/logo/examples/*.lg` | Original LOGO programs |
| `docs/emu/logo/README.md`, `docs/emu/logo/README.ja.md` | English and Japanese usage instructions, including how to create a saved executable |
| `docs/emu/logo/SPECIFICATION.md` | This specification |

This task produces only the specification.
Subsequent tasks will supply the implementations, tests and READMEs in the table.
Use the repository root as the working directory.

```powershell
sigma emu/logo/logo.fs prog.lg
zig-out/bin/sigma.exe emu/logo/logo.fs prog.lg
sigma emu/logo/logo.fs --emit-forth generated.fs prog.lg
LOGO.EXE prog.lg
LOGO.EXE --emit-forth generated.fs prog.lg
```

By design, `--emit-forth output` saves the Forth to be executed as UTF-8 with LF line endings, then runs it.
Translation alone is not an option.
Report an error before writing if the input and output spellings match or `FILE>REALPATH` returns identical normalized paths.
The check excludes different hard link names for the same file.
Sigma's public API has no word for comparing file IDs.
Never specify a hard link alias as the output.
The option may appear only once, before the input file.
Exactly 1 input file is required.
Unknown options, missing input and extra arguments are usage errors.
Consume arguments with `NEXT-ARG ( -- addr u )` so Sigma never treats the LOGO file as Forth input.

With no arguments or Sigma's `-e` as the first argument, `logo.fs` only loads the library.
The saved application's entry point `LOGO-MAIN ( -- )` treats missing arguments as a usage error.
This supports both the following save procedure and loading without arguments for testing.

```forth
INCLUDE emu/logo/logo.fs
ALSO LOGO
' LOGO-MAIN APP-ENTRY!
PREVIOUS
SAVESYS LOGO.EXE
BYE
```

For example, run the above interactively in Sigma.
No launcher script, executable or installer is distributed.
Before saving, avoid executing a LOGO program and leave no program `MARKER` in the dictionary.
Register a completed colon definition with `APP-ENTRY! ( xt -- )`.
A saved executable with a registered entry point exits when the entry point returns normally, without entering the Forth prompt.
Ordinary arguments to the saved executable become application data.
Chapter 8 of `docs/manual/EXTENSION.ja.md` supersedes the older startup description in the study for this behavior.
Retain the `-m` and `-l` settings used when saving.
Testing starts with the defaults of 32 MiB and 64 KiB. The specification gives no capacity guarantee for deep general recursion.

## 3. Turtle state and coordinates

| State | Initial value | Representation |
| --- | --- | --- |
| Position x, y | 0, 0 | Floating point |
| Heading | 0 degrees | Floating point, normalized to [0, 360) |
| Pen | Down | Boolean |
| Pen color | 7, white | 24-bit RGB |
| Pen width | 1 | Integer pixels |
| Background color | 0, black | 24-bit RGB |
| Turtle | Visible | Boolean |
| Edge mode | `WRAP` | One of 3 internal constants |
| Speed | 10 | Integer 0–1000 |
| Image dimensions | 640×480 | Integers |

The origin is at the center of the image.
Positive x points right and positive y points up.
Each unit corresponds to 1 image pixel.
A heading of 0 degrees points up. Positive angles run clockwise.
For a move of distance d, the displacement is `dx = d sin(h)` and `dy = d cos(h)`.
Convert angles to radians before calling trigonometric functions.
`FSINCOS ( F: rad -- sin cos )` is available.

By design, pixel centers span `-(w-1)/2` to `(w-1)/2` on x and `-(h-1)/2` to `(h-1)/2` on y.
Set `X-RANGE` and `Y-RANGE` to these bounds and use `MLINE`.
Both range words have the stack effect `( F: lo hi -- )`.
`MLINE` takes `( F: x1 y1 x2 y2 -- )`.
This makes the scale factor 1 along both axes.
Round to pixels as Sigma's `FROUND` does.
Round exact ties to the even integer.
When both dimensions are even, the origin lies between the central 4 pixels.
By design, resizing the window leaves the canvas dimensions unchanged.
Pass 0 to `WINDOW-FIT ( n -- )` to preserve the aspect ratio.
The 1-unit-to-1-pixel rule applies to the canvas. Physical pixel counts depend on OS DPI and display scaling.

### 3.1 Edge handling

By design, the geometric region is `[-w/2,w/2) × [-h/2,h/2)`.
Test the turtle's center independently of pen width or turtle shape.

| Mode | Behavior |
| --- | --- |
| `WINDOW` | Retain positions outside the region. Clip lines at the image edges. |
| `WRAP` | Move on a plane with periods w and h. Normalize positions to the half-open intervals above. |
| `FENCE` | If the endpoint lies outside the region, issue `-4200 THROW` with the message `turtle out of bounds`. |

On `FENCE` failure, leave the drawing and position unchanged for that move.
Check even with the pen up.
Switching from `WINDOW` to `WRAP` normalizes only the position and draws no connecting line.
If the current position is outside the region when switching to `FENCE`, raise the same error and leave the state unchanged.

Split a `WRAP` line in increasing order of the parameter t from start to finish.
For each segment, find the smallest t at which it reaches the x or y boundary in the direction of travel.
Draw up to the boundary, then shift both ends of the remaining move to the opposite side by one period on that axis.
When both boundaries are reached at a corner, shift both axes together.
Draw no line across the image to the opposite side.
Repeat until no distance remains. The rule covers any number of wraps in 1 command.
When starting on a boundary and heading outward, shift that axis first to avoid repeating a zero-length segment.
Normalize a final point exactly on the positive boundary to the negative boundary as well.
Clip segments along a boundary to the image.
Draw and clip each piece of a thick line separately. If only the pen width crosses an edge, its overhang does not appear on the opposite side.
The splitting algorithm and atomicity on failure are design choices.

### 3.2 Clearing, arcs, text and thick lines

`HOME` moves to the origin with the pen in its current state, then sets the heading to 0 degrees.
`CS` clears the entire canvas to the background color and sets position and heading to 0.
`CLEAN` only clears the entire canvas.
Both clearing commands preserve colors, pen width, pen up/down state, turtle visibility, edge mode and speed.
`SETBG` changes the background color and performs `CLEAN`.
`SETSCREENSIZE` recreates the image and resets all state except dimensions to its initial values.
These preservation rules are design choices.

`ARC angle radius` draws an arc centered on the current position.
It leaves the position and heading unchanged.
These properties follow the UCBLogo semantics recorded in the study.
The study gives no starting direction.
By design, the arc starts at the point reached by moving radius units from the center along the current heading.
Positive angle values sweep clockwise.
The radius must be at least 0. Draw nothing if the pen is up.
An angle of 0 also draws nothing.
Approximate the arc with a polyline of `max(1,ceil(abs(angle) × pi/180 × max(radius,1)))` segments.
Each segment spans the same angle.
Apply the edge mode to each chord without changing the turtle position.
In `FENCE` mode, check all chord endpoints first. If even 1 lies outside the region, fail without drawing any part of the arc.

By design, a line of pen width s is the union of s×s squares placed at each pixel of Sigma's 1-pixel `LINE`.
The square's offsets on each axis range from `-floor((s-1)/2)` through `ceil((s-1)/2)`.
The implementation may draw s² parallel `LINE` strokes at these offsets.
Even widths extend 1 pixel farther in the positive pixel direction.
Endpoints have the same square shape.
Use no antialiasing.

`LABEL "word` calls `TEXT ( addr u x y -- )` in the current pen color, with the turtle at the top left of the text line.
By design, text always runs horizontally toward the right edge of the image.
Pen up/down state, heading and pen width have no effect.
Position and heading remain unchanged.
Clip text outside the image without wrapping.
The input may be 1 UTF-8 word containing Japanese. The available glyphs depend on Sigma's font.

### 3.3 Colors

The names for the numbered colors follow the UCBLogo entries in the study.
The following RGB values are design choices for this implementation. Compatibility of the RGB values has yet to be established.
LOGO color arguments do not accept the names themselves.

| Number | Name | RGB (hex) |
| ---: | --- | --- |
| 0 | black | `000000` |
| 1 | blue | `0000FF` |
| 2 | green | `00FF00` |
| 3 | cyan | `00FFFF` |
| 4 | red | `FF0000` |
| 5 | magenta | `FF00FF` |
| 6 | yellow | `FFFF00` |
| 7 | white | `FFFFFF` |
| 8 | brown | `A52A2A` |
| 9 | tan | `D2B48C` |
| 10 | forest | `228B22` |
| 11 | aqua | `7FFFD4` |
| 12 | salmon | `FA8072` |
| 13 | purple | `800080` |
| 14 | orange | `FFA500` |
| 15 | grey | `808080` |

`SETPC` and `SETBG` accept an integer index from 0 to 15 or a literal `[r g b]` of 3 percentages.
The range of 0 through 100 includes 100 by design.
Convert each component to an integer using `floor(p × 255/100 + 0.5)`.
Reject out-of-range values before rounding.
These brackets are syntax specific to color arguments and produce no list value.
Each component is a numeric literal with at most 1 optional unary sign.
Component expressions are invalid.
Check the range of 0 through 100 after applying the sign.

### 3.4 Display and speed

Draw persistent lines and text on the canvas image.
To display, select `SCREEN DRAW-TO` and copy the canvas with `0 0 PUT-IMAGE`.
Use copy mode at scale 1 without a transparent color or flipping.
Overlay the turtle triangle in the current pen color with 1-pixel lines.
By design, its 3 vertices lie 10 units ahead of the turtle and 6 units behind it at offsets of 5 to the left and right.
Keep the turtle off the canvas.
If the turtle lies outside the region, clip it on screen and omit copies across the edges.
Restore the canvas as the drawing target after composing the screen.
Exclude the turtle from saved images and pixel checks.

By design, speeds from 1 through 1000 specify the display interval in milliseconds.
At the default of 10, compose the screen after each state-changing command and display it with `FRAME ( ms -- )`.
`FRAME` waits until the specified time since the previous frame has elapsed, then displays the result.
Each step represents 1 turtle command. Movement is not animated at intervals of 1 distance unit.
`ARC` presents 1 frame after all chords have been drawn.
At speed 0, skip intermediate composition and display. Compose and display once when the program finishes normally.
Changing speed from 0 to a positive value displays the result when that command finishes.
Always check input regardless of speed.
Check for cancellation after each segment of a long split line or arc and after each parallel stroke of a thick line.

Execute `GFX-INIT ( w h -- )` and `NEW-IMAGE ( w h -- img )` at startup.
Image handles do not survive `SAVESYS`.
At startup, set any saved handle to an invalid value without freeing it, then create a new image.
Recreate heap buffers, file IDs and input state at startup too.
By design, headless initialization and execution with a display are separate.
Headless mode never calls `SHOW` or `FRAME`.

## 4. Public words in `TURTLE`

Values marked `F:` use the floating-point stack.
Integers, addresses and flags use the data stack.
Aliases on the same line have the same effect.
The following list is the complete public interface.
State variables and implementation helpers remain private.

| Word | Stack | Behavior |
| --- | --- | --- |
| `FD`, `FORWARD` | `( F: d -- )` | Move forward |
| `BK`, `BACK` | `( F: d -- )` | Move backward without changing heading |
| `RT`, `RIGHT` | `( F: a -- )` | Turn clockwise |
| `LT`, `LEFT` | `( F: a -- )` | Turn counterclockwise |
| `PU`, `PENUP` | `( -- )` | Raise the pen |
| `PD`, `PENDOWN` | `( -- )` | Lower the pen |
| `HOME` | `( -- )` | Move to the origin and face 0 degrees |
| `SETXY` | `( F: x y -- )` | Move to the given position |
| `SETH`, `SETHEADING` | `( F: a -- )` | Set the heading |
| `CS`, `CLEARSCREEN` | `( -- )` | Clear, return to the origin and face 0 degrees |
| `CLEAN` | `( -- )` | Clear only |
| `SETPC`, `SETPENCOLOR` | `( n -- )` | Pen color index |
| `SETPENCOLOR-RGB` | `( F: r g b -- )` | RGB percentages |
| `SETBG`, `SETBACKGROUND` | `( n -- )` | Background color index |
| `SETBACKGROUND-RGB` | `( F: r g b -- )` | Background RGB percentages |
| `SETPENSIZE` | `( n -- )` | Width 1–64 |
| `ST`, `SHOWTURTLE` | `( -- )` | Show the turtle |
| `HT`, `HIDETURTLE` | `( -- )` | Hide the turtle |
| `WRAP`, `WINDOW`, `FENCE` | `( -- )` | Set edge mode |
| `SETSPEED` | `( n -- )` | Speed 0–1000 |
| `SETSCREENSIZE` | `( w h -- )` | Each dimension 2–4096 |
| `LABEL` | `( addr u -- )` | UTF-8 text |
| `ARC` | `( F: angle radius -- )` | Draw an arc |
| `TURTLE-INIT` | `( w h -- )` | Initialize all state without a window |
| `TURTLE-PAINT` | `( -- )` | Compose only, without opening a window |
| `TURTLE-RUN` | `( xt -- )` | Run xt with display and keep the window open after it finishes |
| `TURTLE-SAVE-PNG` | `( addr u -- )` | Save the canvas |
| `TURTLE-IMAGE` | `( -- img )` | Canvas handle for inspection. Never free it. |
| `TURTLE-DISPOSE` | `( -- )` | Free the owned image. Repeated calls are safe. |

`TURTLE-INIT` is the startup entry point. It invalidates a stale handle from the saved dictionary without freeing it, then creates an image.
Before calling it again in the same process, the caller must release the current image with `TURTLE-DISPOSE`.
`TURTLE-RUN` uses the initialized image.
Outside a display run, the words change only the image and state.
Inside `TURTLE-RUN`, integer settings, clearing and heading changes also trigger the display behavior in section 3.4.
The upper bounds on dimensions, width and speed are design choices to limit resource consumption.
NaNs and infinities in real inputs or computed results raise `-4201`.
Movement distances, coordinates, arc angles and radii must have absolute values at most 1000000.
This bound limits the work involved in drawing split lines by design.
With `TURTLE` first in the search order, `FORWARD` refers to turtle movement.
Remove `TURTLE` from the search order while making Sigma forward declarations.
Since `PREVIOUS` leaves the compilation wordlist unchanged, specify it with `SET-CURRENT` too.
The translator binds turtle calls to internal aliases and keeps `TURTLE` out of the search order for generated code.
This coexistence rule was tested in Sigma (chapter 11).

## 5. LOGO tokens and values

### 5.1 Lexical rules

Input uses UTF-8.
Remove at most 1 leading BOM.
Treat LF and CRLF as newlines and number lines from 1.
Spaces and tabs separate tokens.
A comment starts with `;` and runs to the end of the line.
An identifier starts with an ASCII letter or `_`. Subsequent characters may be letters, digits, `_` and `?`.
ASCII letters in identifiers, commands, procedures and variables are case-insensitive.
Preserve the original spelling for diagnostics.

`:name` references a variable.
`"word` represents a nonempty word starting after the quote and ending immediately before the next whitespace, newline, `;`, `[`, `]`, `(` or `)`.
There is no closing quote or escape syntax.
A quoted word representing a name must follow the identifier rules.
Only a quoted word for `LABEL` may contain arbitrary UTF-8 text.
Allow `"word` only as a direct input to `MAKE`, `THING`, `LABEL` or `LOCAL`.
It cannot be stored in variables, passed as a procedure argument or returned.

Numbers are decimal `digits[.digits]` or `.digits`, optionally followed by `e` or `E` and a signed decimal exponent.
At least one side of the decimal point must contain a digit.
Reject hexadecimal numbers and spellings of NaN and infinity.
Parse signs as unary operations.
Only the sign within an exponent belongs to the number token.
`[`, `]`, `(`, `)`, `+`, `-`, `*`, `/`, `=`, `<>`, `<`, `>`, `<=` and `>=` are distinct tokens.
Recognize 2-character operators first.

Minus follows the whitespace rules in the study.
It is unary if preceded by whitespace and immediately followed by a non-whitespace character.
Unary minus is also allowed at the beginning of input and after an opening delimiter.
Where an expression is expected, allow unary minus even with whitespace after it.
Elsewhere minus is binary.
For example, `FD :A - 10` subtracts.
`FD :A -10` is an error because an unused value follows `FD :A`.
`FD - 10` supplies negative 10.
Unary plus is allowed only where an input is expected.

Newlines separate statements at top level and in procedure bodies.
Inside parentheses and square brackets they count as whitespace.
A line may contain multiple commands.
Missing arguments cannot carry over to the next line.
`TO name :p ...` occupies an entire declaration line. Put `END` on its own line.
Comments may appear on either line.
Reject nested `TO`, duplicate procedures and procedures named after built-in commands or operations.
Variable names may include names such as `IF` and `EXIT`.
These rules for identifiers, newlines and duplicate names are design choices.

### 5.2 Values and operations

Numbers are Sigma floating-point values.
By design, true is numerically identical to `-1e` and false to `0e`.
`TRUE` and `FALSE` are operations with 0 inputs.
Convert Sigma cell flags from comparisons to floating-point numbers with `S>F`.
Accept only 0 and -1 as conditions. Other values raise a type or value error.
Arithmetic treats the Boolean values as -1 and 0 respectively.
They have no separate type tag.
This allows all procedure arguments, variables and the single `OUTPUT` value to pass on the floating-point stack.
Division by zero and nonfinite results are runtime errors.

| Precedence (highest first) | Operations | Associativity |
| --- | --- | --- |
| 1 | Parentheses, variables, literals and operations with 0 inputs | Innermost first |
| 2 | Unary `+`, `-` | Right |
| 3 | `*`, `/` | Left |
| 4 | `+`, `-` | Left |
| 5 | `=`, `<>`, `<`, `>`, `<=`, `>=` | No chaining |

Prefix operations and procedures take their declared number of input expressions, parsed from left to right according to the table.
A binary operator after an operation's result may continue the enclosing expression.
To avoid ambiguity, enclose the entire call in parentheses as `(operation inputs...)`.
For example, `FD (RANDOM 10) + 1` uses an upper bound of 10, while `FD RANDOM 10 + 1` uses 11.
Parentheses also group ordinary expressions.
They leave the input count unchanged.
Variable input counts such as `(SUM 1 2 3)` are outside the scope.
Precedence and fixed-input parsing are design choices.

## 6. LOGO commands and procedures

This table lists every accepted command and operation.
Input counts include command blocks and name syntax.
An `RGB` bracket group counts as 1 input.
Unlisted commands and aliases are errors.
Forth-only words such as `SETPENCOLOR-RGB` are unavailable as LOGO commands.
Register full turtle names and abbreviations in the `LOGO` vocabulary too, with the same Forth stack effects as in chapter 4.
The LOGO translator parses control syntax. The `LOGO` vocabulary leaves Sigma's `IF` and other control words intact.

| Command or operation | Inputs | Returns a value | Meaning |
| --- | ---: | --- | --- |
| `FD`, `FORWARD`, `BK`, `BACK` | 1 | No | Distance |
| `RT`, `RIGHT`, `LT`, `LEFT` | 1 | No | Angle |
| `PU`, `PENUP`, `PD`, `PENDOWN` | 0 | No | Raise or lower pen |
| `HOME`, `CS`, `CLEARSCREEN`, `CLEAN` | 0 | No | Movement and clearing as in chapter 3 |
| `SETXY` | 2 | No | x, y |
| `SETH`, `SETHEADING` | 1 | No | Heading |
| `SETPC`, `SETPENCOLOR`, `SETBG`, `SETBACKGROUND` | 1 | No | Index or RGB literal |
| `SETPENSIZE`, `SETSPEED` | 1 | No | Integer. Fractional values are errors. |
| `SETSCREENSIZE` | 2 | No | Integer width and height |
| `ST`, `SHOWTURTLE`, `HT`, `HIDETURTLE` | 0 | No | Visibility |
| `WRAP`, `WINDOW`, `FENCE` | 0 | No | Edge mode |
| `ARC` | 2 | No | Angle, radius |
| `LABEL` | 1 | No | Quoted word only |
| `TO`, `END` | Declaration syntax | No | Fixed number of required arguments only |
| `REPEAT` | 2 | No | Count, `[commands]` |
| `REPCOUNT` | 0 | Yes | Lexical iteration number |
| `IF` | 2 | No | Condition, `[commands]` |
| `IFELSE` | 3 | Depends on context | Condition, true block, false block |
| `STOP` | 0 | No | Exit the current procedure |
| `OUTPUT` | 1 | Exits as a control operation | Return 1 value and exit the procedure |
| `MAKE` | 2 | No | `"name`, value |
| `LOCAL` | 1 | No | Declare a local using `"name` |
| `THING` | 1 | Yes | Read the variable named by `"name` |
| `TRUE`, `FALSE` | 0 | Yes | -1, 0 |
| `RANDOM` | 1 | Yes | Integer from 0 up to but excluding n, the truncated positive upper bound |
| Unary `+`, `-` | 1 | Yes | Sign |
| `+`, `-`, `*`, `/` | 2 | Yes | Arithmetic |
| `=`, `<>`, `<`, `>`, `<=`, `>=` | 2 | Yes | Numeric comparisons |
| User procedure | Declared count | Rules below | Fixed inputs |

For `RANDOM`, n must be in the range 1–2147483647.
Check finiteness, truncate toward 0 and apply the upper bound to the integer.
For example, `RANDOM 2147483647.9` is accepted with n = 2147483647.
Reject negative values and values that truncate to 0.
Use Sigma's `RANDOM ( u1 -- u2 )`, `F>S` and `S>F`.
The random sequence may differ from UCBLogo's.
The upper bound and rejection rules are design choices.

### 6.1 Variables

Formal parameters and variables declared with `LOCAL "name` are visible only inside the declaring procedure.
The caller's locals are invisible.
If there is no local of that name, look up the global variable.
`MAKE` uses the same name resolution.
`THING "X` and `:X` reference the same variable.
Reading an existing but unassigned variable or a global that has yet to be created raises a runtime error.

By design, gather all `LOCAL "name` declarations in advance for the entire procedure, wherever they appear in its body.
The declaration does nothing at its execution point.
The local starts unassigned on each call.
Even a `MAKE` before the `LOCAL` assigns to that local.
This also applies to declarations inside conditional branches.
Duplicate declarations and redeclarations of formal parameters are translation errors.
Reject `LOCAL` at top level.
As in UCBLogo, `LOCAL` takes a quoted word as the name.
Only 1 quoted word is allowed. Lists of names are unsupported.
Collect global names throughout the source and allocate storage in advance, but treat each global as nonexistent until execution reaches a `MAKE` for it.

### 6.2 Loops, branches and exits

The `REPEAT` count must be finite.
Truncate fractions toward 0 and treat negative values as 0 iterations.
By design, exceeding the upper limit of 2147483647 is an error.
Apply the limit to the integer after checking finiteness, truncating toward 0 and changing negative counts to 0.
For example, `REPEAT 2147483647.9` requests 2147483647 iterations.
Use Forth's `?DO` to support 0 iterations. Avoid `DO` here.

`REPCOUNT` returns the iteration number, starting at 1, of the innermost lexically enclosing `REPEAT`.
Without an enclosing `REPEAT`, it returns -1.
A called procedure does not inherit the caller's iteration number.
`REPCOUNT` outside `REPEAT` in a called procedure is -1.
Inside the procedure's own `REPEAT` it returns that loop's number.
A `REPCOUNT` in the count expression of a `REPEAT` refers to the outer loop because the new loop has yet to start.
The translator can emit `I 1+ S>F` inside a loop body and `-1e` outside it.
UCBLogo differs by looking up the caller's iteration number dynamically.

Use `IF` only as a command.
In command position, `IFELSE` executes the commands in the chosen branch.
In value position, each block must contain exactly 1 value expression. Evaluate only the chosen expression.
These value blocks cannot contain command sequences, `OUTPUT` or expressions with multiple values.
`IFELSE TRUE [7] [9]` returns 7.
Using `IF` in value position is a translation error.
This restriction is a design choice.

`STOP` and `OUTPUT` are valid only inside procedures.
Both are translation errors at top level.
Generate an `UNLOOP` for each open `?DO` level in the current definition, then `EXIT`.
Leave the caller's loops intact.
Evaluate the value for `OUTPUT` before unwinding loops.

### 6.3 Value-returning procedures and misuse

By design, a procedure is classified as value-returning if its body contains at least 1 `OUTPUT`.
Even unreachable branches count.
Ignore occurrences of `OUTPUT` inside called procedures.
Procedures without `OUTPUT` are command procedures.
If a value-returning procedure reaches the end of its body or executes `STOP`, raise `-4204`.
Allow paths with and without values to coexist. Detect errors along the path actually taken.
Placing a command procedure in value position is a translation error.
Placing a value-returning procedure or numeric expression in command position raises an unused-value translation error.
If fewer inputs than declared are supplied, report missing inputs at the closing delimiter, end of line, `END` or end of file.
Never silently discard extra values.

## 7. Translation to Forth

### 7.1 Two passes and naming

The first pass tokenizes the entire source and collects declarations.
Record procedure names, input counts, body spans, presence of `OUTPUT`, formal parameters, local names and global names.
The second pass parses the bodies and top level using fixed input counts, checks value positions and generates Forth.
Knowing all declarations before processing bodies allows later definitions and mutual recursion.

By design, use category-specific decimal numbering, such as `LG@P0` for procedures, `LG@A0` for parameters, `LG@L0` for locals and `LG@G0` for global storage.
Use distinct categories for unassigned flags and temporary values for tail updates.
Never emit user names directly as Forth definition or local names.
LOGO identifiers cannot contain `@`.
Reserve the `LG@` prefix for the library. At startup, reject collisions with any name to be generated.
Use other reserved names such as `LG@AT`, `LG@POLL` and `LG@FD` for helpers.
Locals take precedence over the dictionary, so always use translated names for them too.
Do not rely on differences in case to distinguish names from `IF`, `DO`, `EXIT`, `FORWARD` and similar words.

First generate a Sigma `FORWARD` for every procedure in the same compilation wordlist.
Use `RECURSE` for ordinary self-recursion.
Refer to other procedures by their numbered names.
Combine all top-level commands into 1 `:NONAME ... ;` and `EXECUTE` it once all procedures are complete.
Concatenate top-level commands before and after procedure declarations in their original source order.
This design choice allows compile-only control words at top level.

### 7.2 Locals, globals and tail calls

Receive formal parameters with `{ F: LG@A0 ... -- }`.
At entry, initialize each local's value slot to 0 and keep an unassigned flag in a separate cell local.
This 0 has no meaning as an initial LOGO value.
Check the flag before pushing a referenced value.
Translate `MAKE` into `TO` and an update to the assignment flag.
Give each global an `FVARIABLE` and a cell flag recording existence. Access the value with `F@` and `F!`.
Report a translation error if parameters, locals, flags and temporaries together exceed Sigma's limit of 64 locals per definition.
Clear globals at the end of each program. They do not persist into the next run.

When a self-call is the final operation in a command procedure, return to the procedure's `BEGIN ... AGAIN`.
Each branch of a final `IF` or `IFELSE` inherits tail position.
This also covers `OUTPUT self inputs...` in a value-returning procedure.
Exclude expressions with operations after the call and calls partway through a `REPEAT` body.
Tail calls to other procedures use ordinary calls.
Evaluate all inputs to the recursive call from left to right and save them in temporary storage before assigning all formal parameters simultaneously.
This allows later inputs to refer to earlier parameter values before updating them.
Reset local unassigned flags to their entry state.
The outer tail loop uses `BEGIN` and requires no `UNLOOP`.
On paths that reach the end naturally, emit `EXIT` for command procedures or `-4204 THROW` for value-returning procedures.
The exact scope of these optimizations is a design choice.

### 7.3 Vocabularies and lifetimes

First load all resident `TURTLE` and `LOGO` definitions and the drawing and translation helpers.
At the start of library loading, save `GET-ORDER`, `GET-CURRENT` and `BASE @`.
On both success and exception, restore them with `SET-ORDER`, `SET-CURRENT` and `BASE !`.
Put the result of `GET-ORDER ( -- wid... n )` in dedicated storage. Keep it off the data stack during execution.

Save the caller's environment again at program startup.
Use the search order `LOGO`, `FORTH`, `Root` in descending priority, compile into `LOGO` and set decimal base.
Keep `TURTLE` and `GRAPHICS` out of the search order for generated code.
Bind turtle helper aliases to the correct execution targets when loading the resident library.
The public `FORWARD` in `LOGO` also conflicts. For forward declarations only, use `FORTH`, `Root` as the search order while retaining `LOGO` as the compilation wordlist.
After the declarations, restore `LOGO` to the front of the search order to compile the bodies.
Separately check at load time that the resident `LOGO` vocabulary has not overridden control word names.

Create `MARKER LG@PROGRAM` immediately before each program's definitions.
Place ownership of translation tables and buffers and all error handling in resident definitions that precede the marker.
Load no additional libraries during program execution.
On success, cancellation or a translation, compilation or runtime error, leave the program frames before executing the marker.
Never execute the marker from within the program's own definitions.
This prevents definitions from accumulating across runs.
Concurrent definition of words by external Forth users is outside the scope.
These environment and lifetime rules are design choices.

### 7.4 Translation example

The following is an original LOGO program.

```logo
TO BOX :SIDE
  REPEAT 4 [FD :SIDE RT 90]
END

BOX 3
```

The helper `LG@AT ( line -- )` stores the current LOGO line number.
`LG@POLL ( -- )` checks for cancellation.
`LG@FD ( F: d -- )` and `LG@RT ( F: a -- )` are helpers bound to the turtle.
After saving the environment and creating the marker, generate a body of the following form.
This representative example omits repeated location settings on the same line, checks of constant counts and duplicate cancellation checks.
Actual output includes the location settings in chapter 8 and cancellation checks in chapter 9 with equivalent semantics. Its bytes differ from this example.
The entry for section 7.4 in `docs/emu/logo/IMPLEMENTATION-1477.md` shows the actual output used for test comparison.
Evaluate only the forward declaration line with the search order for forward declarations in section 7.3.

```forth
FORWARD LG@P0
: LG@P0 { F: LG@A0 -- }
  2 LG@AT LG@POLL
  4 0 ?DO LG@A0 LG@FD 90e LG@RT LOOP ;
:NONAME 5 LG@AT LG@POLL 3e LG@P0 ; EXECUTE
```

Line 2 contains multiple commands. Setting the same line number again between them is unnecessary.
The translator also emits `LG@POLL` at the start of each loop iteration.
The example above omits that duplicate check in the constant-count loop of 4 iterations because input polling in `LG@FD` performs the same check on each iteration.
The experiment in chapter 11 substituted counting helpers for drawing helpers.
It verified the structure of generated definitions, calls, floating-point locals and control flow.
The experiment predates the parser and did not use output from a working LOGO parser.

## 8. Errors and cleanup

Normally use a single line of the form `filename:line: category: message`.
Use English for category and message.
For example, `prog.lg:8: runtime: turtle out of bounds (-4200)`.
Use `?` for an unknown line number.
Show the specified input filename even if opening it fails.

| Category | What it detects |
| --- | --- |
| `lexical` | Invalid UTF-8, illegal characters, malformed numbers and unclosed delimiters |
| `translation` | Unknown commands, duplicate declarations, missing inputs, unused values, procedures without values and syntax restrictions |
| `forth-compile` | Sigma compilation failure during `EVALUATE`, insufficient resources |
| `runtime` | Out-of-bounds position, value range, unassigned variable, missing output, arithmetic, drawing and file failures |
| `usage` | Command-line errors |

| LOGO-specific code | Message |
| ---: | --- |
| -4200 | `turtle out of bounds` |
| -4201 | `invalid input` |
| -4202 | `translation failed` |
| -4203 | `variable has no value` |
| -4204 | `procedure did not output` |
| -4205 | `drawing cancelled` |

Vocabulary collisions and exceeding 64 locals also count as `translation` errors.
Preserve Sigma and OS error numbers, appending them in the same format as needed.
When used directly from Forth, the turtle uses `THROW` with the same codes.
Use `<turtle>:?` if there is no LOGO filename.

By design, insert `LG@AT` immediately before each potentially failing operation in generated code.
After evaluating input expressions, reset the command's line number immediately before executing the command body.
On entry to a called procedure, update the position to its location.
After a normal return, update the position on the caller's next operation.
For missing output checks, set the line of the procedure's `END` or `STOP`.
This reports the innermost active LOGO position.
Also maintain a mapping from generated fragments to LOGO starting lines.
When `EVALUATE` provides no position inside a fragment, `forth-compile` reports the first line of the fragment and the span of the generated definition.
Sigma's `*evaluated string*` alone cannot serve as a LOGO line number.
Use `?` for the line number during startup, waiting or any other period with no current LOGO operation.

In the resident code, wrap translation and execution in `CATCH ( xt -- 0 | n )`.
Record ownership of open input and generated output files and close them on success and failure alike.
Free translation tables and buffers on the heap.
Release owned images and close the window if running with a display.
Execute the marker, then restore the search order, compilation wordlist and `BASE`.
Apply the saved caller state last even if the marker itself restores the search environment.
Retain the first error. A cleanup error must never overwrite it.
If there was no prior error, report the cleanup error.
`LOGO-MAIN` catches all failures, including usage errors. It suppresses duplicate diagnostics.
Except for cancellation, print a LOGO diagnostic and call `QUIT` from the command-line entry point. `LOGO-HEADLESS` rethrows the original error.
`CATCH` restores stack depths. Do not assume full restoration of stack contents.
Keep saved bookkeeping values independent of those stacks.
A failed image or partially written generated output is invalid.
Cleanup on forced termination or process termination by the OS is outside the guarantees.

## 9. Windows and termination

At startup with a display, request a window size equivalent to `640 480 WINDOW-SIZE`.
Save the initial value of `WINDOW-CLOSES ( -- n )` and detect a close request when it changes.
Read `INKEY ( -- key | -1 )` until the queue is empty. Cancel on 27.
Check again immediately before displaying to prevent the next `SHOW` from reopening a closed window.
Check at program startup, on each command, on each loop iteration, at every procedure entry and on every pass through a tail loop.
Keep checking at speed 0, during recursion without drawing and in computation-only loops.
Cancellation returns `-4205` to the resident code for cleanup without a normal error diagnostic.
Esc and window close both give exit status 0.

On normal completion, compose and show the final state regardless of speed.
Then check `INKEY` and `WINDOW-CLOSES` repeatedly with `1 MS` between checks.
Exit on Esc or window close.
On a runtime error, report the error and clean up without keeping the window open.
Usage, loading, translation, compilation and runtime failures give exit status 1.
The command-line entry point `LOGO-MAIN` catches failures both when run from source and in the saved application.
After cleanup, print the LOGO diagnostic once and use `QUIT` to exit with status 1.
For usage errors, also print the usage text. Suppress Sigma's standard error output and backtrace.
After reporting the error and cleaning up, `LOGO-HEADLESS` uses `THROW` to return the original error to the Forth caller.
Cancellation with `-4205` produces no diagnostic and gives exit status 0.
On success when run from source, finish with `BYE`.
Library API calls either return normally or pass the original exception back to the caller.
Tests on physical hardware of window behavior, speed and cancellation were outside this task.

## 10. Tests

`test-turtle.fs` checks initial state, full names and abbreviations, negative distances, heading normalization, pen up/down, colors, width, state preserved on clearing, `LABEL`, `ARC` and all 3 edge modes.
For `WRAP`, test crossing 1 edge, corners, multiple wraps, movement starting at a boundary and negative directions.
For `FENCE`, check that failures leave the position and pixels unchanged.
Also verify that composing a frame leaves canvas pixels unchanged.

By design, headless reference image tests compare every pixel in a small image exactly against a hand-calculated color array.
Exclude compressed PNG bytes and other expected images produced by the implementation from this comparison.
Read RGB with `GFX-PIXEL ( img x y -- rgb | -1 )`.
The `LOGO` test entry point `LOGO-HEADLESS ( addr u -- )` translates and runs the specified file from the initial state.
This entry point skips all intermediate, final and waiting displays.
On success, reclaim generated definitions and translation buffers, retaining only the canvas for pixel checks.
The caller releases the image with `TURTLE-DISPOSE`.
On failure, release the image too and return the original exception.
Expose only `LOGO-MAIN ( -- )` and this entry point from the translation API.
This design choice applies the headless checks of S15 to the actual translator.
On a black 9×9 image, draw in white from the origin to y=2, then to x=2. The only 5 white pixels should be `(4,4)`, `(4,3)`, `(4,2)`, `(5,2)` and `(6,2)`.
Compare all 81 pixels against these expectations.
Test half-pixel rounding separately with even dimensions.
For arcs, use small radii following the polyline rule.
For text, test fixed glyphs in the initial ASCII font.
Check other fonts and Japanese glyphs manually in a separate step.

`test-logo.fs` checks all commands and aliases, tokens, whitespace and unary minus, precedence, parentheses, missing inputs and unused values.
Test forward references, mutual recursion, conflicting parameter and local names, unassigned variables, `MAKE` on globals and lexical `REPCOUNT`.
Test nested `STOP` and `OUTPUT`, paths with and without output, `IFELSE` as a value and simultaneous updates of multiple tail-call arguments.
Repeat successes and failures within one process and check the search order, compilation wordlist, base, dictionary usage, stack depths, open files and image lifetimes.
Compare diagnostic filenames and line numbers as well.
Re-evaluate the Forth emitted by the actual translator and compare the result with direct execution.
Check that random numbers are integers below the upper bound. The UCBLogo sequence is outside the comparison.

Provide original examples `square.lg` (iteration), `spiral.lg` (self-tail calls), `branches.lg` (recursion), `colours.lg` (color and width), `edges.lg` (edges) and `values.lg` (values and variables).
`spiral.lg` must finish after a finite number of iterations.
There is no performance target.
Automated tests must never call `SHOW` or `FRAME`.
Print the name, expected value and actual value for each failure and finish with `passed N failed M`.
If any checks fail, raise an uncaught error for exit status 1.

## 11. Experiments during specification work and limits of testing

The following experiments ran on 2026-11-28 using the existing `zig-out/bin/sigma.exe`.
The experimental Forth sources were in `.work/1475/`.
None called `SHOW` or `FRAME`.

| Experiment | Output | Verified behavior |
| --- | --- | --- |
| Square in `translation.fs` | `square 4 12.` | The definition and anonymous top level in section 7.4 compile and pass distance 3 a total of 4 times. |
| Mutual recursion in the same file | `mutual -1. 0.` | Later colon definitions resolve 2 `FORWARD` declarations. Recursion runs for 10 and 9 calls. |
| Tail-recursive spiral in the same file | `spiral 5000 25005000.` | The self-tail transformation runs for 5000 iterations, passing distances from 2 through 10000 in steps of 2. |
| Loop exit in the same file | `stop 2` | `UNLOOP EXIT` exits the procedure on iteration 3. |
| Value branch in the same file | `ifelse 7. 9.` | `IF ELSE THEN` leaves 1 value for either condition. |
| Final depths in the same file | `stacks 0 0` | The data and floating-point stacks are empty. |
| `forward.fs` | `2. forward 42`, `3. resolved 42` | The search order distinguishes `TURTLE FORWARD` from Sigma forward declarations. |
| `pixels.fs` | `pixels 16777215 16777215 16777215 16777215 16777215 0` | The 5 white pixels and 1 adjacent black pixel in chapter 10 match. |
| All pixels in the same file | `pixel-mismatches 0` | All 81 pixels matched the hand calculation of 5 white and 76 black. |
| Composition in the same file | `screen 16777215` | `DRAW-TO` and `PUT-IMAGE` copy the canvas to the screen. |
| Trigonometry in the same file | `trig 1. 0.` | For `FSINCOS` at 0 radians, cos is on top and sin is below it. |

`pixels.fs` also saved `.work/1475/lines.png` successfully.
No display window opened.
A further experiment in `drawing.fs` replaced `LG@FD` and `LG@RT` in the same translated body with actual coordinate calculations and `MLINE` drawing.
It drew movement computed with `FSINCOS` on a 101×101 image. Output matched the rows from `square` through `stacks` in the table.
Saving `.work/1475/spiral.png` also succeeded.
This helper used only clipping equivalent to `WINDOW`. It lacked the `WRAP` mode planned for the complete `TURTLE` implementation.
The final runs of all 4 programs exited with status 0.
`forward.fs` prints `WARNING: SAME NAME WORD EXISTS` twice.
These warnings occur when defining the same name `FORWARD` in both `TURTLE` and `LOGO`.
We also checked forward declarations with `LOGO` removed from the search order but retained as the compilation wordlist.
The first attempt assumed `PREVIOUS` alone would restore the compilation wordlist. The subsequent definition `LOGO` was unavailable and produced `LOGO ?`.
Adding `FORTH DEFINITIONS` to restore the compilation wordlist produced the output in the table.
This failure also supports the rule for restoring the compilation wordlist in section 7.3.

In the mutual recursion experiment, one procedure returns true at 0 and the other returns false at 0. Otherwise, they call each other with the input reduced by 1.
The original spiral program executes `STOP` if the input exceeds 10000. Otherwise it executes `FD :N RT 90` and calls itself with `:N + 2`.
`translation.fs` replaces drawing commands with counters and distance totals.
`drawing.fs` actually draws, but the resulting image was never compared against an expected image.
These experiments therefore cannot establish the correctness of recursively drawn images.

The following items were outside the experiments.

- The complete LOGO parser and turtle API. They had yet to be written.
- Actual UCBLogo execution results. The study's recorded semantics were the only reference.
- Agreement of the `ARC` starting direction and palette RGB values with UCBLogo. This specification makes independent choices.
- Pixels from the complete implementations of `WRAP` splitting, thick lines, triangles, arcs and text.
- Rounding for even dimensions, full pixel comparisons and failure paths for image creation and release.
- Actual windows, Esc, closing, speed, DPI and display on each backend.
- `SAVESYS` of the completed application and LOGO startup from the saved executable. This task produced no such artifact.
- Nested exits, simultaneous tail updates of multiple arguments, local unassigned flags and integrated cleanup with `CATCH` and `MARKER`.
- Limits and performance of general recursion. Success over 5000 tail loop iterations gives no guarantee for general recursion.

## 12. Design choices

The table lists choices left open by the user decisions and the reason for each.

| ID | Choice and rationale |
| --- | --- |
| S01 | `--emit-forth` saves and then runs the translation so the user can inspect exactly what ran. |
| S02 | Source startup without arguments or with `-e` only loads the library. Starting the saved entry point without arguments is a usage error. This supports both saving and testing. |
| S03 | Start with default memory sizes and give no general recursion depth guarantee because capacity has yet to be measured. |
| S04 | Subtract 1 from width and height to define the pixel center ranges and give `MLINE` a scale of 1 on both axes. |
| S05 | Resizing preserves the image and aspect ratio so window operations leave LOGO coordinates unchanged. |
| S06 | Use half-open intervals and split `WRAP` at intersections to avoid duplicate positions and lines crossing the screen. |
| S07 | `FENCE` raises -4200 and leaves the entire move unapplied to give a predictable state after failure. |
| S08 | Specify preservation on clearing, clear when changing background and reinitialize all state on resizing the canvas to simplify the relationship between image and state. |
| S09 | Draw `ARC` as a clockwise polyline starting at the current heading. This supplies the missing starting direction and reuses line drawing. |
| S10 | Use a square brush for thick lines and bias even widths in the positive direction to define expected pixels exactly. |
| S11 | `LABEL` draws horizontally regardless of pen up/down state and width, allowing direct use of Sigma's `TEXT`. |
| S12 | Define RGB values for 16 colors, accept 100 percent and round to nearest with ties upward to avoid dependence on uncertain UCBLogo values. |
| S13 | Draw an outline triangle 10 ahead, 6 behind and 5 to either side, without duplicating it at edges, to display the turtle while preserving the canvas. |
| S14 | Use speeds 1–1000 as display intervals in ms, default 10. Each step covers 1 command to match `FRAME` semantics. |
| S15 | Separate headless initialization, composition and image access APIs to support pixel checks without a display. |
| S16 | Limit dimensions to 2–4096, width to 1–64 and absolute geometric values to 1000000. Reject nonfinite values to avoid scale singularities and excessive work. |
| S17 | Restrict UTF-8, identifiers, quoted words, fixed inputs, newlines and duplicate names to define what the two-pass parser accepts. |
| S18 | Equate Booleans to -1 and 0 and accept only those 2 values as conditions so all values can travel on the floating-point stack. |
| S19 | Fix precedence and the scope of expressions in prefix inputs to remove ambiguity in translation. |
| S20 | Collect `LOCAL "name` as a procedure-wide declaration because Forth locals must be declared together at the start of a definition. |
| S21 | Cap `RANDOM` and `REPEAT` at 2147483647 so integer conversion saturation cannot affect the specified behavior. |
| S22 | `REPCOUNT` uses only the innermost lexical loop. This specifies the requested lexical behavior even across calls. |
| S23 | In value position, require 1 expression per branch of `IFELSE`. Restrict `IF` to commands. This allows checking value counts at translation time. |
| S24 | Classify value procedures by the syntactic presence of `OUTPUT` and reject paths without output at runtime so signatures are available in advance even for mutual recursion. |
| S25 | Use numbered `LG@` names, forward declarations for every procedure and an anonymous definition for the entire top level to handle name collisions and compile-only syntax. |
| S26 | Optimize branches in self-tail position and direct self-calls in `OUTPUT`. Update inputs simultaneously to preserve self-loop semantics while leaving other recursion intact. |
| S27 | Track unassigned flags for locals and globals and enforce the 64-local limit to catch uninitialized values and resource exhaustion. |
| S28 | Specify the search order during generation, isolate declarations, and define marker and resident storage lifetimes to prevent damage from name collisions or cleanup. |
| S29 | Use English diagnostics, save line numbers before operations and report compilation locations by fragment to avoid claiming more precision than is available. |
| S30 | Give priority to the first error. On exit, release images and files, reclaim definitions and restore the environment to prevent errors from affecting the next run. |
| S31 | Normal exit, Esc and close give status 0. Other failures give status 1 and close the window. `LOGO-MAIN` uses `QUIT` after diagnostics to suppress Sigma's standard error display. `LOGO-HEADLESS` rethrows the original error. This distinguishes user cancellation from failure. |
| S32 | Compare every pixel of small images with hand-calculated arrays and provide 6 original examples to check correctness independently of other implementations. |

## 13. Out of scope

The language excludes list values, list processing, `RUN`, runtime program generation, dynamic scope and an interactive prompt.
It excludes variable, optional and rest inputs, changes in input count using parentheses and user redefinition of builtins.
It also excludes `FILL`, `FOREVER`, `SUM`, multiple turtles, eraser and reverse pens, and LOGO commands to load and save images.
Square brackets for color arguments and command blocks provide no list features.
Mutual tail calls receive no optimization.
The Forth-only inspection and save APIs remain outside the LOGO language.

## References

- ForthSigma, `docs/design/DECISIONS.md`, “LOGO and turtle graphics specification (2026-11-28, user decisions).”
- ForthSigma, `docs/design/LOGO_TURTLE_STUDY.md`, chapter 2 on usable existing features, section 2.4 on verified LOGO semantics and chapter 5 on issues. Facts from external sources were consulted through this record.
- ForthSigma, `docs/manual/GRAPHICS_AND_SOUND.ja.md`, sections on graphics, images, mathematical coordinates and display backends.
- ForthSigma, `docs/manual/USER_MANUAL.ja.md`, sections on startup and input, floating-point numbers, locals, files and exceptions, vocabularies, saving dictionaries and standalone executables, and automatic startup of saved applications.
- ForthSigma, `docs/word-reference/WORD_REFERENCE.ja.md`, stack effects of the Sigma words mentioned in this document, particularly `FORWARD`, `UNLOOP`, `CATCH`, `MARKER`, `:NONAME`, `EVALUATE`, `NEXT-ARG`, `APP-ENTRY!`, `RANDOM`, `F>S`, `FSINCOS` and `GFX-PIXEL`.
- ForthSigma, `docs/manual/EXTENSION.ja.md`, chapter 8 on automatic startup of saved applications and runtime resources.
- ForthSigma, `src/graphics/graphics.fs`, definitions and stack effects for `LINE`, `TEXT`, images, copying, windows, input and `FRAME`.
- ForthSigma, `src/graphics/graphics_float.fs`, `X-RANGE`, `Y-RANGE`, `MLINE` and conversion to pixels.
- ForthSigma, `emu/chip8/chip8.fs`, examples of the window loop, argument consumption, input, cancellation and cleanup with `CATCH`.
- ForthSigma, `docs/emu/chip8/SPECIFICATION.md`, reference for document structure and presentation.
- Brian Harvey, *UCBLogo User Manual*, https://people.eecs.berkeley.edu/~bh/usermanual . This task used only the record in section 2.4 of the study without accessing the manual directly. It carries a GPL version 3 or later notice.
- UCBLogo, *Program Logic Manual*, https://github.com/jrincayc/ucblogo-code/blob/master/plm . This task used only the study's account of tail calls without accessing the manual directly.

No code or manual prose was copied from UCBLogo.
The examples and experimental programs were written for this specification.
Only the recorded behavior informed the work. No external implementation was incorporated.
