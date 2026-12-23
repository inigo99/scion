# Shims and profiles: making an app run without rebuilding Scion

Many apps stop at a call they do not really need: a method of some Apple class that Scion does not have, called for a
detail (is low-power mode on? is the screen in HDR?). A **shim** says what that call returns, in a text file, so the app
goes on. No C, no compiling, no Scion source. Most "almost works" apps need a handful.

## Try it

```sh
scion diagnose "Some App.app"          # runs it 20 seconds and lists what it is missing, with a shims.conf to try
mkdir -p ~/.config/scion               # Windows: %APPDATA%\scion
$EDITOR ~/.config/scion/shims.conf     # paste the shim lines, change the values that matter
scion "Some App.app"
```

Run it again after each change: the list shrinks.

Without a terminal: right-click the app in Scion's window, **Try with fixes...**. Scion runs the check and, if you agree,
writes those lines as the app's profile (`profiles/<bundle id>.conf` in the same folder) and opens it. **Remove the fixes**, in the same menu, deletes
the file. `scion diagnose --fix "Some App.app"` does the same. A profile you wrote is never changed.

## The file

```
# comments start with #
shim -[NSProcessInfo isLowPowerModeEnabled] = NO     # an instance method (the class or any subclass of it)
shim +[NSFoo sharedFoo] = nil                        # a class method
shim -[* hasHDR] = 0                                 # any class
shim -[NSScreen maximumExtendedDynamicRange] = 1
env SCION_ARCH=arm64                                 # only SCION_* variables: see environment.md
plugin plugins/mine.dylib                            # a library to load first: plugins.md
```

- The value is `nil`, `NO`, `YES`, `0`, or an integer (`7`, `-1`, `0x20`). It is what the method returns: an object
  (`nil` or a pointer value), a `BOOL`, or an integer of any size. A method that returns a floating-point number or a
  struct answers 0 (and for a struct, zeros).
- A shim answers only a message **nothing implements**. A method that exists is never replaced, so a shim cannot break
  something that worked, and it stops mattering the day Scion implements the method.
- A line that cannot be read is reported on stderr with its text, and skipped.
- `SCION_TRACE_MSG=1` logs each answered message as `[shim] -sel to Class`.

## Where the files are

Scion reads, for the app it opens, in this order (the first file to set a variable wins; the shims of all files are used,
in this order):

1. `profiles/<bundle id>.conf` in your config folder: your profile of that app. The bundle identifier is what
   `scion library --list` prints in parentheses.
2. `shims.conf` in your config folder: your shims for every program.
3. `profiles/<bundle id>.conf` next to the `scion` executable (or in `../share/scion/profiles`): the profiles that ship
   with Scion, [`profiles/`](../profiles) in the repository.

The config folder is `%APPDATA%\scion` on Windows and `$XDG_CONFIG_HOME/scion` (`~/.config/scion`) elsewhere;
`SCION_CONFIG_DIR` overrides it. `SCION_SHIMS=file|file` and `SCION_PLUGINS=lib|lib` in the environment add files by
hand (that is how the tests use them).

## Sharing what you found

A profile that makes an app work is the cheapest contribution there is: move the lines you needed into
`profiles/<bundle id>.conf`, add the app to [compatibility.md](compatibility.md#known-to-work), open a pull request
([profiles/README.md](../profiles/README.md)). If an answer of 0 is only a stopgap, say so in a comment, and open an issue
or implement the method ([porting-an-app.md](porting-an-app.md)).

## What shims cannot do

They answer methods. A missing C function (`scion diagnose` lists the imports no library exports), a missing *class*
(the app gets `nil`), or a method whose result the app really uses (a screenshot, a file) needs real code: a
[plugin](plugins.md) or a change to Scion.
