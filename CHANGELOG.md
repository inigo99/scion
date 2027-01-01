# Changelog

## Unreleased

- **Long texts, large lists and Swift apps are much quicker.** A key in a text of 8000 lines took 420 ms and takes 3, and opening it is five times as fast on Linux. Weak tables, styled text,
  notifications, sets of indexes and searches no longer slow down with the square of what they hold, and Swift reads the strings of Objective-C where they are
  ([docs/performance.md](docs/performance.md#what-was-done)). An app at rest wakes the processor less than half as often.
- **Things are dragged inside an app**: rows of lists, tables, outlines and collections to another place, and views to other views or windows, in AppKit (`beginDraggingSession`, tables' `pasteboardWriterForRow`) and SwiftUI
  (`draggable`, `onDrag`, `dropDestination`, `onMove`). What is dragged follows the pointer, a line shows where it would go, lists scroll at their edges and Esc cancels.
- **Files and texts are dragged from a Mac app to other programs** (the file manager, a browser, an editor), and back: on Windows through OLE, on Linux through XDND. Views light up while files from
  other programs are over them, and they take texts too.
- SwiftUI: **text can be selected and copied** (`textSelection`), the Delete key and the menus reach views (`onDeleteCommand`, `onCommand`, `copyable`, `onModifierKeysChanged`), and text has its slant, all its weights,
  its spacing and baseline, and digits of one width. Also `symbolVariant`, `contentMargins`, `defaultScrollAnchor` (a chat that stays at its end), `scrollDisabled`, `alternatingRowBackgrounds`, radio buttons in a row
  and the folder, message and button of file dialogs.
- The clipboard and drags carry an app's own classes (`NSPasteboardWriting`, `NSPasteboardReading`) and several things at once, and `NSItemProvider` gives any data that an app registers.
- **Windows are drawn two to five times as fast** where they fill, blend, write text or draw gradients, pictures and long lines: a page of text takes 8 ms instead of 17.
- **Shadows and blur are drawn**, in SwiftUI, in AppKit (`NSShadow`, a view's or a layer's) and in Core Graphics, and what is half transparent is so as one picture: its parts do not show through each other.
- **SwiftUI**: shapes that an app draws from 0, 0 are where their view is (they went to the corner of the window). `zIndex` puts views in front, a click on a column's title sorts a table, the dividers of split views
  are dragged, and label styles of the app's own, sliders with labels, and popovers for an item are there.
- **Swift Charts**: bars, stacked or in groups, sectors, rectangles, rules, annotations and the legend.
- **The glass look of macOS 26, for any app.** Turn it on in Scion's window, in **Settings**, or for one app in its menu: its buttons, fields, tabs, menus, bars, side panels and popovers are made of glass that blurs and
  bends what is behind, and so is Scion's own window. On Windows 11 (22H2 or newer) the desktop shows through the windows. It is off by default. The glass that apps draw
  themselves (`NSGlassEffectView`, SwiftUI's `glassEffect` and `.glass` buttons) is real too, on or off; most ask first whether this is macOS 26, and Scion says 14.6: `SCION_MACOS=26.0` tells them it is.
- **Settings of SwiftUI apps are laid out as on a Mac**: a grouped form has a box for each section, with labels at the left and controls at the right, and the other one lines its labels up. Labels and controls share
  their line of text, and the chosen row of a list is in white letters.
- **Fixed: symbols were drawn mirrored** in most views (the magnifying glass, `sidebar.left`), and some fifty more are drawn instead of a dot.
- **Fixed**: a popover that the app does not keep closed at once, an alert was not over its window, `NSBox` made in code had no title, and the titles of groups in a list were out of line with their triangles.
- **Fixed: on Windows the local time was UTC**, and nowhere was there summer time. The time is the machine's now, time zones go by their names with their rules (`NSTimeZone`, `TZ`, `localtime`, `mktime`), and all of them are known.
- **Windows: the menu bar and the menus are dark in dark mode**, and with the glass look the bar goes on with the window's color.
- **Long lists open at once**: a table made of views makes those in sight, not all (NetNewsWire took seven seconds with four hundred articles). Long titles are cut with an ellipsis where their lines end, not written over what is below.
- **Dates can be picked**: `NSDatePicker` and SwiftUI's `DatePicker`, as a field with its stepper, a calendar and a clock, in the order and the week of each place.
- **Web pages on Windows**, with the Edge that comes with it, or Chrome, Brave, Opera or Chromium, or the system's WebView2 where Edge was removed: `WKWebView` and the older `WebView`, scripts both ways, the app's own schemes, typing, the clipboard, menus. On Linux the same is used, with Chromium, where there is no WebKitGTK. With none of them, the page's place says what to install, with a button to get it on Windows.
- **Fixed**: views that an app places itself were sometimes given another size, and the pages of a wizard could be left empty (Stats' first one).
- In a light window, AppKit's buttons, pop-ups and check boxes are white, as SwiftUI's were. Web pages know when the app is dark.
- **JavaScriptCore**: apps that run scripts of their own work, Boop's 72 among them. It is there whole for Objective-C, Swift and C, on QuickJS-ng.
- **Core Image**: some thirty filters, transforms, compositing and QR codes.
- **Rectangle moves the windows of your other programs.** Apps that arrange windows on a Mac find them, read their titles, places and sizes and change them, on Windows and on Linux with X11 (on Wayland no program may do that).
  Scion asks once for each app before it may, as a Mac does. For it, too: tables whose one column follows the width of the window, rows that were cut off, and shortcuts of an app's own that were forgotten the first time it ran.
- **KeyCastr shows the keys you press in any program**, on Windows and on Linux with X11. Scion asks first, for each app, and does nothing unless you allow it: such an app sees passwords too, which a Mac would hide from it.
- **Clipy keeps what is copied, and MonitorControl, Pearcleaner and Hot open.** A constant that Scion lacks is a string with its own name now, so an app that only passes it on goes on; `open`, `sw_vers` and a few more
  programs of macOS answer when an app starts them, SQLite has the `uuid()` that macOS's has, and the clipboard offers text under its older name too. New: the times of Core Media, `Future` as a class, styles for group boxes,
  text underlined and struck through in SwiftUI, and what a display tells about itself.
- **Side panels, forms and grids of SwiftUI take the room they need**: an inspector opens at its width from its button in the toolbar, a frame with only a minimum does not grow past what is in it, long texts in a grid
  wrap, labels stand on the line of their control, and a check box's second text goes under the first, smaller. Settings of apps such as CotEditor look as they do on a Mac.
- **RTF and HTML are read and written as text with its looks** (`NSAttributedString`): notes, licenses, previews and credits, which stayed empty. The About panel has the app's icon and its credits.
- Bold and italic from the font manager: italic did nothing, and bold left what it had.
- **An app's own services run** (XPC: `NSXPCConnection` to what is in its `XPCServices`): each in a process of its own, started again if it ends. Syntax Highlight has its settings and themes with it.
- A program started by a relative path knows its folder and its own file (`NSBundle.mainBundle`).
- A window without a title shows the app's name, in the bar and in the task bar.
- **Files that an app opens with secure decoding cannot make it create objects it did not ask for** (`NSSecureCoding`): a class of the app that is not in its list, or is not ready for that, is refused before it is made.
- **Spelling**: apps that check it underline what is wrong as you type, and the right button gives the words it could be. It uses the languages of Windows, or the dictionaries of your Linux (enchant, with hunspell's).
- **More of what apps ask for**: progress made of parts (`NSProgress` with children), everything `NSOrderedSet` does, `CADisplayLink` for a view, `CGLayer`, paths reversed and flattened, a grid's rows and columns moved.
- **Work that an app divides among processors is divided** (`DispatchQueue.concurrentPerform`, `dispatch_apply`): it was done by one alone.
- **Fixed**: `printf` with a long precision (`%.300d`) and `calloc` with a size that does not fit wrote where they should not, and `@synchronized` was slower with each object it had ever locked. Found by going through samuelrubiodev's fork.
- **Fixed: on Linux an app could crash, seldom, as it started or put its icon in the tray**: a thread told another it was ready through memory that could be gone.
- **Fixed: a view laid out by its safe area could crash the app**, and `NSMenu`'s font was missing, which stopped apps that measure their menus.
- **CotEditor opens, colors, edits, finds and saves.** For it, and for other code editors: text views use the layout manager that the app makes, with colors over the text, line numbers in a ruler, lines that are not wrapped, two views of
  one text, and long texts of which only what is in sight is drawn.
- **Undo in every text view**: typing is undone by words of typing, not letter by letter, and an app's own replacements too.
- **Fixed: Swift classes that are observed by key crashed** when a method of theirs was called, and a class method that asked for `super`'s could be told it did not exist.
- **Fixed**: what a panel is asked (find next, fonts) reaches the main window, menu items are what Swift apps expect when they look at who called, and the first window is told that it has the keys.
- **Newer Swift APIs, up to macOS 26**: some four hundred that apps built today ask for as they start, CotEditor's among them. Styles of the app's own, rows and sections in tables, tabs, `TimelineView`, `Transferable`, notifications as messages, JSON5, attributes by key path, Network by types, and a StoreKit that says there is no store.
- **More of Swift**: numbers, dates, durations, sizes and lists in the format and language of the place (`formatted()`), Markdown and `AttributedString`, `UTType` whole, `Mutex` and `Atomic`,
  `OSSignposter`. Apps built with today's Xcode ask for them as they start.
- **Fixed, and important: removing a symbolic link to a folder removed what was in that folder** (`NSFileManager`), and copying or moving onto a file replaced it without a word. A link goes alone now, what is
  there is kept and the app gets the error macOS gives. Copies keep links, permissions and times.
- **Fixed: a file saved from Swift could be left empty** (data that comes to `NSData` as a class of Swift's), and a file is now written whole or not at all: one that fails half way leaves the old one.
- **MarkEdit** edits, saves and shows its settings (on Linux, with WebKitGTK), and **Ice** opens (#229). For them, and for many others: some 40 operators of Combine (`zip`, `scan`, `collect`, `catch`,
  `switchToLatest`, `share`, `tryMap`, `decode`...), the images and colors that Xcode names in code, SwiftUI's views that lay out their children themselves, and settings windows with their tabs in the toolbar.
- Pickers of apps built with Xcode 16 or newer show the value that is chosen.
- The free space that apps see is the disk's, and the times they set on files are kept.
- **Stats** and **Dozer** start (#229): the measures of `NSUnit`, `CFSocket`, `CFHost`, Disk Arbitration, catalog images kept as runs. Sensors and other hardware that is not there are answered as such.
- **Web pages, on Linux** (`WKWebView` and the older `WebView`): MacDown's preview, which follows the editor, and NetNewsWire's articles. They are WebKitGTK's, in a process of its own, and it is
  loaded only when an app shows one: without it (`libwebkit2gtk-4.1-0`, which the .deb and the .rpm recommend) their place stays empty. On Windows it does too, for now.
- **Keka** compresses and extracts, and **NetNewsWire** reads its feeds and lists their articles.
- **Sequel Ace** works: it connects to MySQL and MariaDB, shows the tables and what is in them, and runs queries.
- **Images kept as drawings are drawn**: PDF and SVG, loose or in an asset catalog, an app's own symbols too. Many apps have all their icons so (IINA, MacPass, Boop, CotEditor), and showed dots.
  `CGPDFDocument` and `NSPDFImageRep` are there; text in a PDF is not drawn yet.
- SwiftUI: context menus, for a view and for the chosen rows of a list or a table; several rows chosen with Ctrl or Shift; a double click's action; sections that fold, trees (`OutlineGroup`), fields with a prompt and a label.
  Combine: `flatMap`, `setFailureType`, `map` of a key path, a `Result`'s publisher.
- Old archives of `NSArchiver` are read, in which apps from before keep colors and fonts. Threads made by hand (`NSThread`) can be started, cancelled and given work.
- A window that an app keeps for a larger screen opens inside the one there is. A pop-up button's shortcuts work without opening it, and a list without the focus has its chosen row in dark letters, not white on gray.
- **Apps know that there is a network.** `getifaddrs` gave the loopback alone, so those that ask first (`NWPathMonitor`) took the computer for one without a connection, and did not try.
- CryptoKit: `AES.GCM`, SHA-384, and MD5 and SHA-1 as `Insecure`.
- Search fields have their magnifying glass and the button that clears them, a button given an image shows only it, and every text field has its cell (apps measure text with it).
- `NSRuleEditor`: the rows of conditions with which some apps search and filter. Run loops watch file descriptors (`CFFileDescriptor`), and `CFRunLoopRunInMode` says why it returned.
- Paths can be made of a line's outline or its dashes, wide strings and streams in memory are there for command line tools, and what is set in another domain of the preferences is read back at once.
- **An alert shows the app's own buttons.** It showed OK, or Yes, No and Cancel, whatever the app had asked for: in "Save, Cancel, Don't Save", Cancel was taken as Don't Save, and
  the changes were lost. Alerts also show their icon, their check box and what the app puts in them (a field for a password, say).
- **Windows: apps open in your language** when they are translated to it. They were not told which one it is, and opened in English.
- Dates are written, read and named in the language and the order of each place (`NSDateFormatter`, `NSCalendar`), and in the other calendars; the week starts on its day.
- Linux: an app open for long could stop for lack of memory with plenty of it free: of each block given back a piece stayed taken, and a program can have 65530 of them.
- Linux: a program for Apple Silicon that started another (`fork`) while one of its threads was at work could leave it stopped for ever.
- Return presses a window's default button, and Esc the one for it.
- The window of a menu bar icon has no title bar, and closes with a click outside it.
- Gradients fill with all their colors in SwiftUI, and some 110 more SF Symbols have a drawing; they were painted with the first color, and as a dot.
- **SwiftUI apps do much more of what they do on a Mac**:
  - Alerts and confirmation dialogs show the buttons, the message and the fields of the app (they had an OK that did nothing).
  - `dismiss()` closes sheets, popovers and windows, and an open sheet follows the changes of what it shows. `openWindow` opens the app's other windows.
  - Views hear when they go (`onDisappear`), and their tasks stop with them. They hear of the mouse over them (`onHover`), and `@FocusState` moves the focus.
  - Grids with adaptive columns have as many as fit; they had one. Popovers close with a click outside and take keys.
  - Commands that an app adds to File, Edit, View or Help are in the menus, and follow its state. Files are chosen with `fileImporter`.
  - The button that Return presses is in the accent color, and steppers have a Mac's size. TomatoBar looks as it should.
- **Apps with their interface in compiled nibs look as designed.** Every yes or no in the format that Xcode has written for years was read the other way round: Auto Layout was off in them,
  among other things. The standard space between two views, centered text and the cells designed inside a table are read too.
- **Auto Layout gives the sizes a Mac gives.** Constraints are solved with the simplex method, as AppKit does: a priority of 251 beats one of 250, where the space was shared out between them.
  Stack views (`NSStackView`) take part in it, nested ones too, with their gravity areas and distributions; so do layout guides. Text lines up by its baseline.
  A window shrinks to what is left in it: the question about updates that many apps ask (Sparkle's) looks as on a Mac.
- **View controllers do their part**: they hear when their view appears, goes and is laid out, answer the menus and keys of what is in it, and open as a sheet, a window or a popover.
  The arrows between scenes of a storyboard (segues) work.
- **More of what is designed in Interface Builder is read**: sliders, steppers, switches, date pickers, grids, formatters, styled text, text views, box titles, the colors and margins of controls.
  Panes of a split view keep their least size, and make the window larger when they do not fit.
- **Windows open where they were left**, with the size they had, when the app asks for it.
- **MacDown**, **Boop**, **KeyCastr** and **Syntax Highlight** open; what works in each is in the list of apps.
- Apps built for old versions of macOS start (their classes named a table that is no longer there), and a message with no answer that returns a structure gives zeros.
- **Check boxes and radio buttons of today's Interface Builder are drawn as such**: they looked like plain buttons. Images go where the app puts them (over the text, after it, alone), and disclosure triangles are triangles.
- **Layers that an app adds to its views are drawn** (`CALayer`, `CAShapeLayer`, `CAGradientLayer`, `CATextLayer`, with masks and transforms): panels with a drawn background were see-through.
- With a toolbar, a window that changed its content kept drawing the old one behind.
- **Cocoa bindings work**: array, tree and dictionary controllers, tables, outlines, pop-up buttons, tabs and fields that show the model and change it. Changes anywhere along a key path are seen.
- **AppKit toolbars are shown**, under the menus: they were kept, not drawn. Tables have their headers, which sort by a click, and scroll views their scroll bars.
- Sidebars and lists made of views (`outlineView:viewForTableColumn:item:`) show their rows, and a click on a row's text selects it.
- **Preferences are on disk at once.** They were written when the app ended, and lost if it ended badly.
- AppKit's own images (`NSActionTemplate`, `NSAddTemplate`, the lock, the folder...) have a drawing.
- **MacPass** opens KeePass databases. **Clocker** shows its panel, with the calendar and the places.
- Numbers are read and written exactly (`strtod`, `printf`): 0.3 was read a hair above, and very large ones were written wrong. `scanf` keeps to widths, sizes and sets, and `strtol` to its limits.
- CommonCrypto encrypts and decrypts with AES and RC4, and has HMAC and PBKDF2: it answered that it could not.
- `sysctl` names the machine (`hw.model`, `hw.machine`, `kern.osversion`...). SQLite takes `file:` addresses, as macOS's does.
- A sheet opens over its window, which takes no clicks until it ends. A piece of an image (`drawInRect:fromRect:`) is that piece, not all of it.
- GIF files are read and written with all their frames; on Linux none was read. FancyTool shows its animated icons.
- Windows: a Go program that recovered from a nil pointer could stop later, with its memory damaged. Windows writes on the stack that faults, and Go leaves room for
  it only in its Windows programs: Scion now makes that room in the ones for a Mac.
- **Command-line programs**: 37 popular ones do their job (gh, ripgrep, fd, bat, fzf, jq, deno, bun, uv, pandoc, restic, caddy...), for Intel and Apple Silicon; 16 did before. `tests/cli.sh` tries them.
- **iTerm2** and **TextMate** open and do their work on Linux. iTerm2: a shell, colors, tabs, split panes, its Metal renderer. TextMate: opens, edits, undoes and saves.
- The open-source libraries that macOS ships are there, built from their sources: **ICU** 78 (Unicode: comparing, sorting and splitting text in every language), SQLite, zlib,
  bzip2 and libxml2. The download grows by about 13 MB, most of it ICU's data. bun and what else needs them start.
- When an Objective-C class of Scion's lacks a message, or an app names a class that Scion does not have, it says so once and the app goes on: it stopped before.
- Swift: objects of an app's class with a `URL` or another such field in it were given too little memory, which damaged that of others. Any app in Swift could stop from this.
- A `Network` framework (connections and listeners over TCP and UDP, addresses, the state of the network; no TLS), and more of CryptoKit: Curve25519 signatures and key agreement,
  ChaCha20-Poly1305, HMAC, HKDF and SHA-512.
- Sums with `NSDecimalNumber` and `Decimal` are exact, to 38 digits: they went through floating point.
- A Metal view that is only a part of its window is drawn in its place, and a window can have several; each took the whole window.
- Dispatch queues can be suspended, or start inactive. Descriptors pass from one process to another (`SCM_RIGHTS`, on Linux).
- Split views, tab views, combo boxes, token fields, the place of each glyph (`NSLayoutManager`), key paths with operators (`@sum.price`), a window's own undo, the terminal
  database (`setupterm`), and some hundreds of other calls that editors and terminals make.
- Storyboards open their windows; matrices of cells, collection views, rulers, gradients, dashed lines, tiled images, and text files in the encodings of before Unicode.
- CoreFoundation's arrays, dictionaries and sets can hold what is not an object, with the caller's own functions or with none; a number used as a key stopped the program.
- Dispatch queues keep the order that programs count on: on a concurrent queue a barrier runs alone, after those before it, and a queue runs its items in its target
  queue. Barriers ran together with the rest, which could damage the data they protect.
- `cancelPreviousPerformRequestsWithTarget:` cancels; it did nothing. A weak reference copied while its object ended, in another thread, could be left pointing at nothing.
- Linux: threads have more room on their stack, and a long text in an alert is cut in lines: it was one, wider than the screen.
- App Shortcuts and enumerations of App Intents, so that apps with them load.
- What a program stores in its preferences is kept as it was then, though it changes it later. Property lists written by hand, with comments in the middle, are read.
- More of the Carbon calls that older apps still make: pasteboards, regions, text encodings, Apple events.
- **CalendarX** (#220) and **FancyTool** (#221) open and do their work on Linux: the calendar, its lunar dates and its settings; the menu, the settings and the animated icon.
- SwiftUI: `Canvas`, `ImageRenderer`, `ColorPicker`, masks, blend modes, button, toggle and progress styles of the app's own, and what apps built with Xcode 26 ask for. Charts draw areas.
  A click goes through what is fully transparent, as on a Mac.
- The Chinese, Hebrew, Islamic, Japanese and other calendars (`NSCalendar`), with ICU.
- `Measurement` and the units of information storage, `NotificationCenter.notifications(named:)`, Combine's `prepend`, `append` and `Merge3`.
- The window of a menu bar icon keeps the size that its view asks for and stays inside the screen. An action on a right click finds the event it expects.
- Large images in a compiled asset catalog, and small ones packed in another way, are read. An app finds its own icon.
- An error of Swift's own gives its text; asking for it read the wrong memory.
- Screen capture, Wi-Fi and Core Image are not there: apps that ask are told so, with the error macOS gives, instead of stopping.
- An app can ask whether another copy of itself is open while it starts (CalendarX, #220), and give a layer a clock of its own (FancyTool, #221).
- When a program needs a function that Scion does not have, it says which; it ended with no word, or with a crash at address 0.
- bun for Intel runs on Windows too: it reads the thread from a place that is another thing there.
- **HTTPS from Go programs** (gh, rclone, restic, opentofu...), and from any that asks `SecTrust`: the certificate is checked by Windows, or by OpenSSL on Linux.
- A `kqueue` can watch a pipe on Windows, which pandoc and other Haskell programs need.
- Aligned memory (`posix_memalign`) can be freed: many Rust programs stopped, or damaged their memory, when they did.
- Rust programs on tokio start: a `kqueue` can be duplicated. SQLite in WAL mode no longer waits 30 seconds: `F_GETLK` says that nobody has the file.
- About 130 POSIX, BSD and Mach calls more in libSystem, `iconv` and `strptime` among them; symbolic links can be read on Linux.
- Maccy: its About opens (`setAlignment:range:`). The standard About box of an app shows its version, credits and copyright.
- Apps with Sparkle, such as Maccy and Whisky, no longer stop when they are asked to look for updates, nor the second time they are opened.
- `pthread_join` gives what the thread returned; it always gave 0.
- What Scion reads from outside is now read in Rust: .zip and .pkg, the lists of new versions, the signatures and SHA-256 of what is downloaded, and the fonts apps bring.
  A font made for it could make Scion read outside the file; it is now refused.
- **Get apps**: a page of Scion's window, and `scion get`, with apps that work, for who has none at hand. One click brings each from its author, in the version that was
  tried, and only if it is that very file (SHA-256).
- **OpenGL with shaders**, up to 3.3, on the computer's own driver. **Alacritty** opens on Linux, with its shell; **TomatoBar** (a Pomodoro timer) opens on both.
- Linux: programs can `fork`, open pseudo-terminals and get `SIGCHLD`.
- Programs in Rust that make their classes at run time (winit, objc2) work: ivars added to a class are found.
- CoreFoundation's run loop has sources, timers and observers of its own; `NSDataAsset` reads the files kept in Assets.car.
- When Windows does not let Scion start, it says why, an antivirus for instance, instead of that a file is missing.
- A GitHub Action, `inigo99/scion`: a Linux or Windows job runs Mac programs, and checks that a Mac app opens ([docs/for-developers.md](docs/for-developers.md)).
- [Does my app work?](https://inigo99.github.io/scion/apps.html): the web has a page to look an app up.
- Scion's window is new, and the same on Windows and Linux: your apps at the left and, for the one you choose, a page on the color of its icon, with a large **Open**, how
  it goes with Scion, the version that opens (Intel or Apple Silicon), its fixes and its log. The sprout of the logo tells how an app goes: two leaves, it works; one, it has
  problems. What was in dialogs, such as the new versions, has a page of its own. It is light or dark as your system is, sharp on screens with a scale, and works from the
  keyboard.
- **Updates** (Check for updates, before) looks for new versions of your Mac apps too, not only of Scion, and lists them to choose from. An app says where they are (its Sparkle appcast);
  for KeepingYouAwake, eul and PureMac it is their GitHub repository. Only https, only when you ask, and what arrives has to be the same app, not older, and one that
  runs on the macOS Scion is. It is checked with the author's signature (Ed25519) when the app carries the key, or with the SHA-256 GitHub has of the file. With neither
  it says so and leaves the box empty; one that should be signed and is not is refused. Also `scion update apps`.
- The version of an app that an update (or a newer `.dmg`) replaces is kept, one of them: a right click, **Go back to...** Documents and settings stay in both directions.
- "Open at login" and, on Windows, a shortcut pinned to the taskbar go on opening an app after it is updated.
- The color panel works: a click on a color well opens it, with sliders for red, green, blue and opacity, and the app hears of the color. It was an empty window. From
  HenkPoley's fork.
- Windows: a signal that reached a thread of an x86_64 program in the middle of a system call or an exception could leave it with wrong registers (Go programs get many).
  It now waits. From samuelrubiodev's fork.
- arm64 programs can read the virtual counter (`CNTVCT_EL0`). A Go program that did so stopped with "unsupported arm64 instruction", once in every forty runs of its test.

## 0.6.3 (2026-12-24)

- A panel (`NSPanel`) can be shown again after it is closed, as on a Mac; it was gone. Maccy opened its history once, and then neither its shortcut nor opening it again did
  anything.
- Windows: an app that runs already comes to the front when it is opened again from Scion's window or its shortcut (Maccy shows its history). Windows did not let it, and it
  looked as if nothing opened.
- Windows: when an app hangs and it is opened again, Scion offers to close it and open it anew. Nothing happened.
- Windows: that another program has an app's shortcut is said in a box the first time, with the keys to press instead; the notification is easily missed. It is said too
  when the Ctrl+Alt one is taken as well.
- Windows: the Start menu entry has an icon file of its own, and the taskbar goes by it: Windows went on showing the blank icon of 0.6.1.
- Windows: an app's log has what Scion says as it happens; it was empty until the app ended.
- winget installs Scion with its installer, and so with the Start menu entry, `.dmg` files on a double click and the right-click entry; it unpacked the zip.

## 0.6.2 (2026-12-24)

- Windows: Scion has its icon, in its window, the Start menu, the taskbar and the installer, and `scion.exe` says its version in the Explorer. The files carried none.
- An app whose window was closed goes on running, as on a Mac, and opening it again (a double click in Scion's window, its shortcut) showed nothing: a document app such as
  Hex Fiend now gets a new window. One with only an icon next to the clock says that it is running there.
- Windows: a double click on a `.dmg` opens its app with Scion and keeps it in Scion's window (a task of the installer), and so does "Open with Scion", the right-click entry of
  `.app` folders, which only ran them. Neither asks first. Scion's window opens once: a second one brings it to the front.
- Windows: when another program has an app's global shortcut, Ctrl+Alt takes the place of the Windows key (Win+Shift+C becomes Ctrl+Alt+Shift+C), and a notification says so.
  The app's log says which shortcut it got.
- Scrolling: steps of the wheel that wait are handled before the window is drawn again. It was drawn once for each, so that a large window (Hex Fiend) was left behind and
  looked hung (#165).
- `-[NSView fittingSize]` is the smallest size that a view's constraints allow; it was its frame. Itsycal's About page was blank (#164).
- Maccy ended when a color code (`#FF8800`) had been copied: `-[NSColor drawSwatchInRect:]` (#137).

## 0.6.1 (2026-12-24)

- Security: an archive could carry links that lead out of the folder it is unpacked in. On Windows, what they pointed at was copied into the app; on Linux the links
  were made. They are left out now, in `.dmg`, `.zip` and `.pkg` files (`Applications -> /Applications` too), and so are links made through another link. Windows
  device names, encrypted zips and compression bombs are refused with a reason. Bounds checks in the `.pkg` and cpio readers are fixed (one found by the new
  `fuzz_unpack` target). From abzisama (#181).
- Archives: the format is told by content (a renamed `.zip` opens). Every App.app in one is found: the window adds each, and `scion Foo.zip` runs the first and names the
  others. One is unpacked again when its content changes, not only its size. From abzisama (#181).

## 0.6.0 (2026-12-23)

- Mac apps open as they are downloaded: a `.dmg` (HFS+ and APFS volumes; zlib, bzip2, LZFSE, xz and ADC blocks), as well as a `.zip` or a `.pkg`, now also with an
  xz ("pbzx") payload. From the command line, `scion install`, **Add an app...** and a drop on the window. The reader is Rust (`scion-readers`) and fuzzed. An
  image protected with a password is refused with that reason.
- The library window: what you drop on it is added and Scion offers to open it (it only ran, whatever the README said); several files at once on Windows. The
  installer can offer Scion for `.dmg` files, and so do the Linux packages. Buttons are as wide as their text in Spanish.
- The library window says what is known of each app (works, with problems, does not start yet), under its name and when you add it.
- **Try with fixes...**: Scion runs an app for 20 seconds, sees what it lacks and offers to start it answering those calls with nothing. It can be undone. Also
  `scion diagnose --fix`. `scion diagnose` works on Windows too.
- A right click on an app in the window: open its Intel or Apple Silicon version, try it with fixes, see its log, open its folder, reset its settings, remove it.
- An `App.app` folder added from the window is copied to Scion's folder, so it goes on working when you empty your downloads. Removing the app, or updating it,
  deletes Scion's copy (the ones unpacked from a `.dmg`, `.zip` or `.pkg` stayed there for good). What is in your own folders is never deleted.
- Files dragged from the desktop onto an app's window: the view under them gets them (`NSDraggingDestination`), and where none takes them the app opens them.
  SwiftUI's `onDrop` works too, with `NSItemProvider` to load them. Nothing lights up while they are over it yet.
- Light and dark: apps follow the system's appearance, when they start and when it changes (Windows' app mode; the desktop portal's color scheme on Linux, light
  where there is no portal). They were always dark. An app's own choice is respected: `NSApp.appearance`, a window's or a view's, `preferredColorScheme`,
  `colorScheme`, colors with two variants (the system's, an asset catalog's, `NSColor(name:dynamicProvider:)`). The title bar on Windows, the menus and the library
  window on Linux follow too. `SCION_APPEARANCE=light|dark` sets it.
- An app is opened once, as on a Mac: from a menu, a file or a link, the one that runs gets it and comes to the front, instead of a second one starting. From a
  terminal, `scion App.app` still starts another; `scion open App.app` does not.
- An app's own links (`myapp://`) open it: `scion install` registers its schemes. Delegates, Apple event handlers and SwiftUI's `onOpenURL` get them. A scheme that
  another program has is left alone, and so are the web's and mail's.
- "Open at login" in apps works (`SMAppService`, `SMLoginItemSetEnabled`): it is in Windows' startup apps, or the desktop's autostart. Removing the app removes it.
- **Check for updates** updates Scion: the installed one on Windows and the AppImage on Linux (apps that are open go on with the old one). What is downloaded
  is checked against the SHA-256 GitHub has of it, and nothing changes if it is another file. Copies from a package manager or the `.zip` get the page, as before.
  Also `scion update`.
- Screen readers: the windows of an app tell Narrator, NVDA and the rest (UI Automation, on Windows) or Orca (AT-SPI, on Linux) what is in them: texts, buttons,
  boxes, fields, sliders, lists, with their names, values and state, in AppKit and SwiftUI; `accessibilityLabel`, `accessibilityHidden` and the like are respected.
  They can press, focus and write. Nothing is gathered unless one is in use. A first version: menus, custom elements that are not views, and reading a field by
  character on Windows are missing.
- When an app crashes, the Start menu shortcuts and the library window say so and offer to open it again or to report it. Until now they were silent, or showed a trace.
- Errors shown in a window are in English, or in Spanish when the system is; on Linux the language comes from the locale. Terminals and logs stay in English.
- Two scions that open the same archive at once no longer see each other's half-unpacked copy.
- Maccy 2.8 works: its history of what you copy (text), search, preferences and global shortcut (#137). For it, and for the apps like it:
  - SwiftData: models, relationships, predicates, sorting, saving and autosave, in a store of Scion's own. App Intents load, and are never run.
  - Global shortcuts (`RegisterEventHotKey`), on Windows and X11. Command is the Windows (Super) key in them: Maccy's is Win+Shift+C.
  - The clipboard tells when another program has copied something (`changeCount`), and has items and an app's own types.
  - Foundation: `Predicate`, `SortDescriptor`, attributes in `AttributedString`, `URL.applicationSupportDirectory` and the like.
  - SwiftUI: `.onKeyPress`, `$items` as a collection, one line of text ends in "..." instead of wrapping, a spacer only takes what is left, taps inside
    a draggable view, materials behind the content. Nested stacks are laid out once, not 3 times per level: typing in Maccy took seconds.
- KeepingYouAwake 1.6.8 works: `/usr/bin/caffeinate` keeps the computer awake, on Windows and on Linux (with systemd).
- Menu bar utilities start further: the accessibility, event tap, keychain and window list functions exist and answer as a Mac does without the permission;
  `NSTabViewController`, `NSCache`, `NSCountedSet`, `NSDateComponentsFormatter`, `NSTouchBar`, `NSPathControl`, `NSHost`, `getpwuid`, `getfsstat`. An updater can
  tell that its app is signed; a signature is still never reported as valid, so nothing unverified is installed.
- Asset catalogs: icons compressed with LZVN, and gray and multi-size images, that came out empty.
- `SCION_TRACE=1` shows what an app writes to the unified log (`os_log`).
- Keyboard: text comes from the system's keyboard layout. Dead keys compose (´ then a is á), AltGr types its characters (@, #, €), and on Linux the shifted
  numbers and symbols are those of your layout, not of the US one. Text without a key of its own (an input method's, the emoji panel's) reaches the app too.
  What an input method is still composing is not shown in the field yet.
- AppKit: text fields are edited as on a Mac, through the window's field editor (they could only append and delete the last character): a caret where you
  click, selection with the mouse and Shift, Home, End, Ctrl+arrows and Ctrl+Backspace by word, copy, cut and paste (also in apps without an Edit menu, and
  from a right-click menu), Tab and Shift+Tab between fields, a long text that scrolls, passwords that are not copied. SwiftUI's `TextField` and
  `SecureField` are these fields. `-[NSControl currentEditor]`, `controlTextDidBeginEditing:`, `controlTextDidEndEditing:` and
  `control:textView:doCommandBySelector:` work; a search field sends its action while you type and Escape clears it.
- AppKit: text views move and select by word, line, page and document, and scroll to the caret while you type.
- Foundation: number and date formatters read a string back (`getObjectValue:forString:errorDescription:`).
- From HenkPoley (#157, #177): opaque, window-wide OpenGL views are presented directly by the host, on Windows (buffer swaps) and on Linux (EGL); the OpenGL test is reported as skipped on hosts that cannot run it.
- Loader and runtime fixes, found while trying Telegram 13.5 for macOS (which does not open yet):
  - an rpath into Apple's system (`/usr/lib/swift`) now means Scion's own Swift runtime, in that rpath's turn. Apps that
    also run on macOS 10.13 list it before their Frameworks, where they ship an old runtime that refuses newer systems
    ("This copy of libswiftCore.dylib requires an OS version prior to 10.14.4");
  - export names longer than 4096 bytes (Swift's mangled names of deep generics reach 16 KB) no longer stop the reading
    of a library's exports: one long name had lost thousands of symbols after it;
  - `/System/Library/CoreServices/SystemVersion.plist` exists (macOS 14.6, as `operatingSystemVersion` says), and
    `CFDataCreate`, `CFDataCreateWithBytesNoCopy`, `CFDataGetBytePtr`, `CFDataGetLength`, `CFPropertyListCreateWithData`
    and `CFStringCreateWithCStringNoCopy`: Rust's standard library reads the macOS version with them in every Rust program;
  - `-[NSFileManager containerURLForSecurityApplicationGroupIdentifier:]` (`~/Library/Group Containers/<group>`) and
    IOSurface's property keys and alignment functions.

## 0.5.4 (2026-12-23)

- AppKit: the pop-up cell of a table column has its items (Hex Fiend 2.18.1 quit on opening a file, #165); `-[NSScrollView setScrollerStyle:]`.
- Foundation: `NSUserDefaults` tells key-value observers about new values only (Itsycal's About ran out of stack, #164).

## 0.5.3 (2026-12-22)

- The Windows and Linux packages now carry the Metal and Swift libraries of the sources they are built from. 0.5.2 was built with older ones, so the
  SwiftUI entries listed under 0.5.2 (Maccy 2.8, #137) arrive with this release. The release workflow now fails instead of packaging stale libraries.
- Drawing: opaque fills and image copies at whole pixels use native pixel operations instead of the rasterizer.
- Linux: characters the chosen font lacks (arrows, symbols, other scripts) come from another installed font instead of showing as boxes.
- Linux: a titled window's top no longer opens above the screen.
- Windows: a title bar stays in the work area when a menu appears above the content.
- AppKit: scroll views of a nib show their document (tables in old nibs were missing); a table's image cells keep their scaling and alignment,
  and its text is dark on a light background; `editColumn:row:withEvent:select:` edits a cell in place with `-[NSWindow fieldEditor:forObject:]`.
- AppKit: named pasteboards (drag, find...) hold data of any type and no longer share the clipboard; drags with `dragImage:at:...` between
  views of one window; `beginSheet:modalForWindow:modalDelegate:didEndSelector:contextInfo:`, `-[NSImage compositeToPoint:operation:]`,
  `convertBaseToScreen:`, `NSDragPboard`, `NSShowAnimationEffect`; nib windows with a close or minimize button get their title bar.
- AppKit: a window gives keyboard focus to its initial responder when it opens, unless the app chose another; nib windows without a style mask get
  the standard frame; the notification of a new backing scale carries the previous scale also when a move or resize comes first.
- AppKit: pop-up buttons keep the enabled state of each menu item. A selection updates the bound index or tag before the button sends its action.
- AppKit: an application can reopen a closed window when `releasedWhenClosed` is `NO`.
- Foundation: empty dictionary literals link with recent Clang versions (`__NSDictionary0__struct`).
- Build: the Linux host compiles with GCC 16.
- Thanks to HenkPoley for most of these changes.

## 0.5.2 (2026-12-22)

- From samuelrubiodev's fork: the GCD overcommit watchdog starts only when the pool is saturated and sleeps while there is nothing queued (less idle CPU); the run loop no longer copies its timers and blocks on every pass, and notification centers drop observers whose object is gone.
- SwiftUI: `onGeometryChange(for:of:action:)` (the action runs once, when the view appears), `background(_:in:fillStyle:)` of any `Shape`, `Text.LineStyle`, `Color.cgColor` and
  `ShapeStyle.fill` (#137).
- SwiftUI: more of the API that apps import (Maccy 2.8, #137): `onKeyPress(phases:action:)`, `onDrop`, `onDrag(_:preview:)` and `DropDelegate`, `ControlGroup`, `contentMargins`,
  `confirmationDialog` without a message, `fileImporter`, `UnevenRoundedRectangle`, `CoordinateSpaceProtocol` (`.local`, `.global`), `imageScale`, accessibility actions and others. The
  ones that need the host (key presses, drag and drop, file importers) are accepted and do nothing yet.
- SwiftUI: `MenuBarExtra(_:isInserted:content:)` (and the `systemImage:` and `StringProtocol` forms) exist; the item is only inserted while the binding is true. Apps that
  use it (Maccy 2.8, #137) crashed on the missing import with a call to address 0.
- Foundation: `-[NSUndoManager undoActionName]` and `redoActionName` return "" when there is nothing to undo or redo, instead of crashing. Every
  menu click in Hex Fiend (and any app that validates its Undo/Redo items before the first edit) stopped Scion on Windows and Linux (#136).
- Linux: in the library window, **Report a problem** with an app selected offers **This app does not work**: Scion runs the app for 20
  seconds with the diagnosing switches on (`scion diagnose`), copies the report (what the app asks for and Scion lacks, and a `shims.conf` to
  try) and opens the compatibility form with the app's name. Spanish with `SCION_LANG=es`.
- Linux: `scripts/deb-rpm.sh` builds a `.deb` and an `.rpm` of the native host (installed in `/usr/lib/scion`, `scion` in the `PATH`, an
  application menu entry and its icon), with the libraries it needs from the system as dependencies. CI builds them and installs the .deb.
- Security: `scion install` and `scion uninstall` no longer trust the app. A `CFBundleIdentifier` outside `[A-Za-z0-9._-]` (or with `..`) is
  refused; `CFBundleExecutable` and `CFBundleIconFile` must resolve inside the bundle; names and paths cannot inject lines into the
  `.desktop` entry; values in the MIME XML are escaped; and the Linux helpers (`update-mime-database` and the like) run without a
  shell, so a quote in `XDG_DATA_HOME` can no longer run a command. Windows got the same checks. Found by samuelrubiodev's audit.
- AppKit: `NSBezierPath relativeCurveToPoint:controlPoint1:controlPoint2:` and the `NSViewController` child hierarchy
  (`childViewControllers`, `setChildViewControllers:`, `insertChildViewController:atIndex:`, `removeChildViewControllerAtIndex:`,
  `transitionFromViewController:...`), plus `NSWindow layoutIfNeeded`; Itsycal's drawing and its preferences window need them (#135).
  Based on work by samuelrubiodev.
- Making an app work without rebuilding Scion: **shims** (`shim -[Class selector] = value` in `~/.config/scion/shims.conf`: what a
  message nothing implements returns, docs/shims.md), **app profiles** (`profiles/<bundle id>.conf`, yours or shipped with
  Scion: env switches, shims and plugins, applied when the app opens) and **plugins** (Mach-O libraries loaded before the
  app, `SCION_PLUGINS`, to add classes and methods, docs/plugins.md). `scion diagnose APP` (Linux) runs an app and lists what
  it lacks with a shims.conf to try; `scripts/new-api.py` adds the stub of a method to its class; `scripts/wanted.py` ranks
  what the reports ask for most and can open issues for it. `[tolerant]` log lines now mark class methods with `+`.
  There is a devcontainer for a first build in a few minutes.
- Metal: the AIR → SPIR-V translator is deterministic. It laid out program-scope constants and threadgroup variables in the
  order of a set of pointers, so the same shader came out differently from one run to the next (4 of 300 sampled corpus
  shaders; the same program, with its memory in another order). They now follow the order the module uses them. `scripts/air-corpus.sh`
  translates a sample twice and fails if the two differ.
- Metal: the translation of a `.metallib` from AIR to SPIR-V is kept on disk (`~/.cache/scion/air2spv`, `%LOCALAPPDATA%\scion\air2spv`), so an app that
  loads the same shaders at every launch translates them once. A translation is read back only for the same bytes and the same
  translator (a hash of its sources goes into the key); a damaged file is translated again. `SCION_AIR_NOCACHE=1` turns it off,
  `SCION_METAL_INFO=1` reports each hit and miss. Builds made outside `src/build_metal.sh` keep nothing.
- Linux: `scion library` opens a window with your installed macOS apps and their icons, as on Windows: double click (or
  Enter) runs one, **Add an app...** installs an App.app (or a `.zip` or `.pkg` that holds one) with its application menu
  entry, **Remove** undoes it, an App.app dropped on the window runs, and **Check for updates** and **Report a problem**
  work as on Windows. If an app stops right after it starts, the window shows why. It is drawn by Scion itself (SDL2),
  so it needs nothing from the desktop but a window; Spanish with `SCION_LANG=es`. It is also what the application menu
  entry of Scion opens (the Flatpak's, `scion open` without an app, and a double click on the AppImage or on `scion`
  from a file manager); from a terminal, `scion` with no arguments still prints the usage.
- The icon of the AppImage and the AUR package (`packaging/scion.png`) was a broken-image placeholder; it is the sprout now.

## 0.5.1 (2026-12-18)

- CoreLocation: heading is reported as on a Mac without a compass: `+headingAvailable` is NO, `heading` is nil and `startUpdatingHeading`
  does nothing. `CLHeading`, the heading filter and orientation and the delegate methods exist, so apps that name them load (#85).
- CoreLocation geocoding, opt-in: `SCION_GEOCODER=nominatim` (the public OpenStreetMap server, one request a second, as its policy asks) or a
  URL of your own Nominatim-compatible server makes `CLGeocoder` answer (`geocodeAddressString:`, `reverseGeocodeLocation:`, and
  placemarks with street, town, area, postal code and country). Unset, nothing is sent anywhere and every lookup is "no result",
  as before (#85).
- Metal: programmable blending. A fragment function can read its color attachment (`[[color(n)]]` input, framebuffer
  fetch): the translator reads it as a Vulkan input attachment, and the Indium patch makes every render pass's color
  attachments input attachments too, with a barrier between draws. Overlapping fragments of one draw are not ordered.
  The MSL compiler accepts the attribute, and the corpus reaches 2,729 entry points.

## 0.5.0 (2026-12-18)

- Objective-C runtime: object maps no longer grow without bound under churn, and autorelease pools give back their
  memory after a spike or when their thread ends (Samuel Rubio, #100).
- Windows: a user name or install folder with accents or other non-ASCII characters (`C:\Users\Íñigo`, a Scoop install
  under it) no longer breaks the host. It read `%LOCALAPPDATA%` and some paths with the ANSI Windows APIs while keeping them
  as UTF-8; they now use the wide APIs (`src/utf8win.h`). Covered by a regression test that runs from such a folder.
- When scion cannot run what it was given it says why in plain words (a `.dmg` or `.pkg` is not a program, a folder is not
  an App.app, the path does not exist), and `scionw.exe` (the Start menu shortcuts) shows it in a message box instead of
  failing silently.
- A Windows installer, `scion-<version>-windows-x64-setup.exe` (Inno Setup, per user, no administrator): installs to
  `%LOCALAPPDATA%\Programs\Scion`, adds a Start menu entry that asks which app to run, optionally adds Scion to the
  PATH, and uninstalls cleanly. The release workflow builds it, tries it (silent install into a non-ASCII folder,
  `scion doctor`, PATH, uninstall) and adds it to the release; the zip stays.
- `scion library` (and double-clicking `scion.exe`, and the installer's Start menu entry) opens a window with your
  installed macOS apps and their icons: double click or **Run** starts one, **Add an app...** installs an App.app (Start
  menu entry, as `scion install`), **Run a file once...** runs a program without adding it, **Remove** undoes the install.
  An App.app dropped on the window runs. `scion library --list` prints the installed apps (also on Linux).
- Double-clicking `scion.exe` opened a dialog to choose the app (now the library window) and ran it through
  `scionw.exe`, so there is no console window and errors show in a message box. Dropping an App.app on `scion.exe`
  already worked. From a terminal, `scion` with no arguments still prints the usage.
- The library window shows, on opening, what would stop an app from running (a missing library, no Vulkan driver) in plain
  words. The installer adds a right-click entry "Run with Scion" on any `.app` folder (optional task).
- `scion version` prints the version; the library window shows it and has **Check for updates** (asks GitHub for the
  newest release and offers to open the page; it never downloads anything) and **Report a problem** (`scion report`
  writes `scion-report.txt` with the version, `scion doctor`, the installed apps and the last log lines, and copies it).
- The library window speaks Spanish when Windows is in Spanish (or `SCION_LANG=es`); `SCION_LANG=en` forces English.
- `scion` and **Add an app...** open a `.zip` or an installer `.pkg` that holds an App.app: it is unpacked once into the
  user's data folder (names that would escape it are refused). `.dmg` files and `.pkg` payloads packed with xz/pbzx are
  not read yet; scion says so.
- `scion doctor` checks the libraries, the data folder, the Vulkan driver and the Metal libraries, and says what to do about
  what is missing (Windows and Linux).
- Releases publish a `SHA256SUMS` file for all their files, and the README says to download only from Releases.
- Windows: a guest signal handler (Go's preemption, for example) no longer loses the upper halves of the interrupted
  code's AVX registers. The handler's frame now keeps the whole XSAVE state, and an injected signal changes only the
  thread's control and integer registers. This is the likely cause of the intermittent "Go: signals, preemption"
  crash in `runtime.stackpoolalloc` on Windows.
- Metal: the AIR translator handles `gather` (and compare gathers), `is_function_constant_defined` (the runtime now
  tells the shader which constants it set), sample masks in and out, and narrow integer texels; 2,565 entry points of
  the corpus translate.
- The Mach-O reader is now Rust (`src/readers`, `scion-readers`): universal slices, load commands, the export trie and the
  rebase, bind and chained fixups are read in safe Rust, so a malformed or hostile file is refused instead of read or
  written out of bounds. It is a `no_std` static library with no system libraries of its own; building the host now
  needs cargo (`scripts/rust-targets.sh`). The Mach-O fuzzer instruments it too.
- `scion install` reads Info.plist (XML and binary) and .icns icons with the same Rust crate. One difference from the
  C++ reader: an XML comment that holds a NUL byte no longer cuts the file short.
- air2spv reads `.metallib` containers with the same crate. The C++ reader could be sent past the file by a crafted
  header, tag list or bitcode offset, and looped for minutes on a list of empty functions; both are refused now. A new
  fuzz target (`fuzz_metallib.cpp`) covers it.
- CI measures the AIR → SPIR-V translator on metal2vulkan's corpus of about 3,800 Apple-compiled shader entry points
  (`scripts/air-corpus.sh`) and fails when one that translated stops; today 1,856 translate to valid SPIR-V.
- Metal: the AIR translator reads Xcode 26's texture calls (with a read sampler and offset), depth textures, array
  slices, 16-bit coordinates and texture buffers, and samples with explicit levels, biases, gradients and offsets;
  2,207 corpus entry points now translate (from 1,856).
- Metal: the AIR translator also handles macOS 26's simdgroup-matrix loads and stores, `fmod`, `sincos`, `sinpi`/`cospi`/
  `tanpi`, `mul_hi`, texture fences, null checks, sample counts and LOD queries, 64-bit and narrow `popcount`, and bool
  stage inputs and outputs; 2,407 corpus entry points translate.

## 0.4.1 (2026-12-17)

**Highlights:** a Flatpak for x86_64 and ARM, the desktop's own open and save dialogs and notifications on Linux,
`scion open` to pick an app to run, and lower memory use on Windows. Downloads: the Windows zip, Linux tarballs,
AppImages and Flatpaks for x86_64 and aarch64, and the Swift SDK.

- Linux: open and save dialogs are the desktop's own, through xdg-desktop-portal (in a Flatpak too); zenity where
  there is no portal. Notifications go to the desktop's notification service on D-Bus (notify-send without one).
- A Flatpak, `io.github.inigo99.Scion` (`packaging/flatpak`): the AppImage in the freedesktop.org runtime, added to
  each release as `scion-<version>-<arch>.flatpak`; CI builds it on each pull request and runs macOS programs in its
  sandbox. `scion install` from the Flatpak writes menu entries that start it, and `scion open` (its launcher) asks for
  an app to run.
- From samuelrubiodev's fork: the loader lets go of a Mach-O file once the image is linked (on Windows it kept a heap
  copy of every library), and the Swift libraries are built without their local symbols (smaller).

## 0.4.0 (2026-12-16)

**Highlights:** a Swift SDK: SwiftPM and the open-source Swift toolchain build Mac apps on Linux against Scion's own
libraries, with no Apple SDK, and `scion bundle` makes an `.app` of them; SwiftUI apps get Observation
(`@Observable`), Regex and the macros of Apple's SwiftUI (`#Preview`, `@Entry`). Scion has a logo, a website and
packages for Scoop, winget and the AUR. Downloads: the Windows zip, Linux tarballs and AppImages for x86_64 and
aarch64, and the Swift SDK.

- `scion bundle`: puts an executable (a SwiftPM build with the Swift SDK) in an `.app` with an `Info.plist`, an
  icon and its resource bundles, ready for `scion install`; on Windows and Linux.
- Releases: `release.yml` can be run by hand for an existing tag, adds its files to a release made on GitHub's site,
  and falls back to the previous release's Metal and Swift libraries by name (not the newest, which may be this one).
- `heavy.yml` builds the Swift libraries with Ubuntu's CMake, as `swift.yml` does (the runner's newer CMake handed C
  linker flags to `swiftc`).
- CI takes the Metal and Swift libraries from the newest release that has its files, not from a release just made on
  GitHub's site (without them, the Swift apps cannot run).
- A logo and an icon; the README opens with a recorded demo of real apps on the Linux host (`scripts/demo.sh`,
  `demo.yml`) and says "Windows and Linux" from its first line; the app report asks where the app was run.
- Packages: a Scoop manifest (`scoop install` from its URL), winget manifests and an AUR package (`scion-macos-bin`)
  in `packaging/`, each installed and run in CI by `packages.yml`.
- A website, https://inigo99.github.io/scion/ (`site/`, published by `pages.yml`): the demo, the apps that run, how to
  install it on each system and how to help.
- `docs/xtool.md`: building a Mac app on Linux with xtool 2.0 and running it with Scion; the roadmap adds a Scion SDK
  for the open-source Swift toolchain, with OpenAppleMacros for Apple's framework macros.
- A Swift SDK (`docs/swift-sdk.md`, `scripts/swift-sdk.sh`): SwiftPM and the open-source Swift 6.1.3 toolchain build
  Mac apps on Linux against Scion's own libraries, with no Apple SDK; `examples/hello-swiftui` is built with it for
  x86_64 and arm64 and opened with Scion in CI, and releases include it.
- The C++ test uses a temporary folder per process (its two architectures run in parallel).
- The Swift SDK expands the macros of Apple's SwiftUI that source code uses (`#Preview`, `@Previewable`, `@Entry`):
  Scion's SwiftUI declares them, and the SDK runs OpenAppleMacros (built from source by `scripts/build-macros.sh`) as
  its macOS platform's plugin server.
- SwiftOnoneSupport and Observation (`src/build_swift_extra.sh`): debug builds of Mac apps and apps that use
  `@Observable` find the libraries they link; SwiftUI redraws a view when an `@Observable` model it read changes, with
  `@Bindable`, `.environment(_:)` and `@Environment(Model.self)`. The Swift SDK builds unoptimized again.
- Regex: `_RegexParser`, `_StringProcessing` and `RegexBuilder`, from swift-experimental-string-processing 6.1.3; apps
  that use `Regex` find their libraries, and the Swift SDK imports `_StringProcessing` implicitly, as on macOS.

## 0.3.0 (2026-12-13)

**Highlights:** the Linux host grows up (menu bar, tray with D-Bus menus, HiDPI with a scale per screen, AppImages)
and runs on ARM Linux with Metal; real SwiftUI apps (Whisky, PureMac, eul) open their windows; networking (sockets,
`URLSession`), child processes, notifications, CoreLocation and ImageIO; arm64 guests start about twice as fast and
the runtime is faster (`malloc`, locks, `retain`/`release`). Downloads: the Windows zip, Linux tarballs and AppImages
for x86_64 and aarch64.

- Linux: a scale per screen. `SCION_SCALE` takes `name=scale` entries (`DP-1=2,HDMI-1=1`: RandR's names, SDL's or the
  index) besides a scale for all; a window moved to a screen of another scale keeps its size in points, and the app
  gets `NSWindowDidChangeBackingPropertiesNotification`, as on Windows. The menu bar and menus follow their window's
  screen.
- Linux: status items' menus go to the desktop's tray as D-Bus menus (`com.canonical.dbusmenu`), drawn in the desktop's
  own style; the menu's delegate updates it as it opens (`menuNeedsUpdate:`, `menuWillOpen:`), and the chosen item runs
  its action. Hosts that cannot (Windows, no tray) open them as before.
- Linux: an AppImage, `scion-<version>-<arch>.AppImage` for x86_64 and aarch64 (`scripts/appimage.sh`), with the
  libraries Scion loads from the system, so it runs without installing them. `scion install` from it makes menu entries
  that start the AppImage.
- Linux: HiDPI. The screens' scale comes from `SCION_SCALE`, `GDK_SCALE` or the X server's `Xft.dpi`; apps get it as
  their backing scale factor (windows, text and images at the screen's resolution), and the menu bar and menus scale
  with it.
- Linux: windows with a Metal layer (`MTKView`, `CAMetalLayer`) have the menu bar too: the layer draws into a child X
  window under it.
- Faster: `malloc` keeps per-thread caches of freed blocks (no lock for most calls); objects from
  `class_createInstance` count their references in their `malloc` header with atomics instead of the runtime's locked
  side table (arena chunks are aligned and know which blocks hold objects); libSystem finds the current thread through
  `%gs` / `TPIDRRO_EL0` instead of a host call. On x86_64 `malloc`+`free` is 3–4x faster and `retain`+`release` 1.4x.
- ARM Linux host: arm64 code reaches all 48 bits of the host's addresses directly (fastmem), as Vulkan's mapped buffers
  live above 2^47 there; before, each access to them went through the JIT's slow path and its check of the memory map
  (a rare crash in the Metal modern AIR test on the ARM runner).
- Linux: status items show in the tray. Each is a StatusNotifierItem on the session bus (libgio, loaded when needed),
  registered with the desktop's StatusNotifierWatcher; a click (Activate) or a right click (ContextMenu) reaches the
  app as on Windows, and its menu opens as a context menu of Scion's. New test: `NSStatusItem in the tray` (through
  D-Bus; `tests/run.sh` starts a session bus when there is none).
- Linux: the menu bar. Scion draws it at the top of each titled window (the window grows by it; the app's content and
  coordinates do not change) and opens its menus, submenus and context menus in windows of their own, with the pointer
  and the keyboard (arrows, Return, Escape). Items are validated before a menu opens, as on Windows. Windows with a
  Metal layer have no bar yet. New test: `menu bar` (real pointer input through XTest).

- Faster: mutexes, condition variables and `malloc`'s lock are taken with atomics in the guest, with no host call
  unless a thread has to sleep or be woken; arm64 code runs the ARMv8.1 LSE atomics (CAS, LDADD, SWP...) and LDAPR in
  the JIT instead of leaving it for each one (`patches/dynarmic-lse.patch`), with exclusives done as an inline host
  compare-and-swap (`SCION_EXCLUSIVE_MONITOR=1` for dynarmic's global monitor); `NSString` hashing and equality no
  longer copy the string; GCD no longer reads the CPU count from `/sys` on every `dispatch_async`. Retain/release is
  about 1.4x (x86_64) and 1.8x (arm64) faster, `dispatch_group_async` 10x. New: `docs/performance.md`, a
  micro-benchmark (`tests/bench`) and the `atomics` test.

- CoreLocation on Windows: the location comes from Windows' location service (the WinRT `Geolocator`), when the
  privacy settings let desktop apps use it. New test: `CoreLocation host service` (whatever the host answers, it must
  be consistent).

- Releases add `scion-<version>-linux-aarch64.tar.xz`: the ARM Linux host and its Metal libraries, built on an ARM
  runner, with the same guest libraries.

- Metal on ARM (aarch64) Linux: `scion-metal.so` and `scion-msl.so` build there unchanged, and CI's `linux-arm64` job
  now runs every arm64 test (Metal, the windowed AppKit tests, audio, input) on its ARM runner: 49 cases.

- Android: the host builds with the Android NDK (`ANDROID=<ndk> src/build.sh` → `bin/scion-android`, one static
  arm64 executable) and runs command-line arm64 programs; CI builds it and runs the arm64 command-line tests with it on
  an ARM runner. Bionic's tagged heap pointers are turned off (the guest gets those pointers), and `localhost` always
  resolves.

- CoreLocation: `CLLocationManager` (authorization, `requestLocation`, continuous updates with the distance filter,
  delegate callbacks on the main queue) and `CLLocation` (distances, archiving), with the host's location: GeoClue on
  Linux (through libgio when it is installed), or `SCION_LOCATION="lat,lon[,accuracy[,altitude]]"` on any host (`off`:
  denied). `CLGeocoder` answers "no result". Tests: `CoreLocation` and `CoreLocation denied`.

- eul 1.6.2 (a SwiftUI system monitor in the menu bar) shows its icon on x86_64 and arm64: two test cases, run by the
  Swift workflow. What it needed:
  - Main storyboards: `NSMainStoryboardFile` loads the storyboard's main menu nib, which holds the app delegate.
  - IOKit: an empty I/O Registry and real power sources, from the host's battery (`/sys/class/power_supply` on Linux,
    `GetSystemPowerStatus` on Windows).
  - libSystem: `getloadavg`, `host_info`, processor sets, `pid_for_task`, `sysctlnametomib`.
  - Small frameworks: CoreBluetooth (unsupported), IOBluetooth (no paired devices), SpriteKit's
    `SKKeyframeSequence`, Intents' base classes, WidgetKit's `WidgetCenter` and timeline types.
  - SwiftUI: `GestureState`, `position`, `zIndex`, `rotation3DEffect`, `focusable`, `minimumScaleFactor`, and blur,
    brightness and shadow effects that draw nothing.
  - Combine: `CombineLatest3`. Foundation: `willChangeValue(for:)` / `didChangeValue(for:)`.
  - `NSFileHandle`: background reads and the throwing methods. `NSMenu`: `appearance` and `size`.
  - A status item's window counts as visible.
- Fixes found on the way:
  - `NSNotificationCenter.removeObserver` released objects while holding its lock (a deinit that removes its own
    observers deadlocked).
  - Weak references to Swift objects were loaded through the root's reference count and freed them a release early.
  - Windows released when closed were released once too often under ARC.
  - `free()` now stops at a double free, with a backtrace.
  - On the Linux host, guest reads of host memory that its malloc had opened since faulted.
  - `SMCopyAllJobDictionaries` returns an empty array.

- The native Linux host builds and runs on ARM (aarch64) machines: dynarmic's arm64 backend runs arm64 programs and
  the arm64 half of universal ones (`HOST_ONLY=1 src/build.sh`, with the guest libraries of any build). CI runs the
  arm64 tests on GitHub's ARM runners (37 cases; windowed AppKit and Metal are skipped there). dynarmic's arm64
  backend, patched (`patches/dynarmic-arm64-unimplemented.patch`): 64-bit vector min and max, the `Interpret`
  terminal (Scion runs the ARMv8.1 atomics and pointer-authentication instructions itself) and assertions that name
  the operation they stop on. Not there yet: Metal, the JIT code cache on disk, Intel-only programs.

- Real memory and CPU figures: `host_statistics(64)` (`HOST_VM_INFO64`, `HOST_VM_INFO`, `HOST_CPU_LOAD_INFO`,
  `HOST_LOAD_INFO`), `host_processor_info`, `task_info` (`MACH_TASK_BASIC_INFO`, `TASK_VM_INFO`, thread times),
  `proc_pidinfo(PROC_PIDTASKINFO)` for this process, `getrusage` and `sysctl` `hw.memsize` (so
  `NSProcessInfo.physicalMemory` is the machine's). New host call `PROC_STATS`: `/proc` on Linux, Windows'
  `GlobalMemoryStatusEx`, `GetSystemTimes` and process counters.

- `NSSound` plays WAV files (PCM 8/16/24/32-bit and float, any rate and channel count) through the host's audio
  output: `initWithContentsOfFile:`/`URL:`/`initWithData:`, `soundNamed:` (the app's resources), `play`, `stop`,
  `pause`, `resume`, `loops`, `volume`, `duration`, `isPlaying` and the delegate's `sound:didFinishPlaying:`. Closes #7.
- `NSWorkspace` opens URLs and documents with the host's default program and shows files in its file manager
  (`openURL:`, `openFile:`, `selectFile:inFileViewerRootedAtPath:`, `activateFileViewerSelectingURLs:`): Windows'
  shell (`ShellExecuteW`, Explorer `/select`) and `xdg-open` on Linux. New host call `UI_OPEN`. Closes #6.
- README: running on Linux is the native host's; the Wine instructions are gone (Wine stays a way to test the Windows
  build, see docs/testing.md).

- Notifications appear on the desktop: a delivered `UNNotificationRequest` is shown by the host (Windows: a balloon,
  a toast on Windows 10/11, from an icon of the app's in the notification area; Linux: `notify-send`, when libnotify is
  installed), with the app's name. New host call `UI_NOTIFY`.

- Foundation's async `URLSession.data(for:delegate:)` and `data(from:delegate:)`: the Foundation overlay is built once
  more after `_Concurrency` (`FOUNDATION_ONLY=1 src/build_swift_overlays.sh`), with `src/swift/FoundationAsync.swift`.
  PureMac's update check uses it; PureMac now has no missing imports.

- UserNotifications: `UNUserNotificationCenter` (always authorized), notification content, sounds, time-interval
  triggers and requests; a notification is delivered when its trigger fires and written to the log (no system toast
  yet). `NSHapticFeedbackManager`, which does nothing. Apps that link UserNotifications.framework get them from
  AppKit.dylib.

- ImageIO reads images: `CGImageSourceCreateWithURL`/`WithData`, `CGImageSourceCopyPropertiesAtIndex` (pixel width and
  height), `CGImageSourceCreateImageAtIndex` and `CGImageSourceCreateThumbnailAtIndex` (scaled to
  `kCGImageSourceThumbnailMaxPixelSize`); `CGImageDestinationCreateWithData` and the JPEG quality option. Apps that link
  ImageIO.framework get it from AppKit.dylib. PureMac's image thumbnails use it.

- PureMac 3.4.0 (SwiftUI, Charts, CryptoKit; x86_64 and arm64) opens its main window: two test cases, run by the
  Swift workflow.

- What PureMac calls at launch: `NSApplication.servicesProvider`, `NSUpdateDynamicServices`,
  `attributesOfFileSystemForPath:` (`NSFileSystemSize`, `NSFileSystemFreeSize`...), the iCloud download states,
  `rewinddir`, `proc_listallpids` and `proc_pidpath` (this process only), and `vm_kernel_page_size`.
  `host_statistics`, `proc_pidinfo` and `getattrlist` fail cleanly instead of being missing.

- Foundation for PureMac: `Date.FormatStyle` (`.dateTime` with `year()`, `month()`, `day()`, `hour()`, `minute()`,
  `second()`; `formatted(date:time:)`, `formatted()`), percent formats with a precision, `BinaryInteger.formatted()`,
  `Locale.Language`, localized strings with interpolations (`"\(count) files"` looks up `"%lld files"`), and
  `CGContext.draw(_:in:byTiling:)`. `UTType` bridges to Objective-C. CryptoKit, a new framework: `SHA256`.
  Templates give two-digit minutes and seconds after an hour (`"jm"` -> `h:mm a`).

- SwiftUI for desktop apps (PureMac): `HSplitView`, `DisclosureGroup`, `ViewThatFits`, `Stepper`, `Gradient` and
  `LinearGradient` (painted with its first color for now), `FileDocument` with `fileExporter` (a save panel), a progress
  view with a label, `Text(_:format:)`, `task(id:)`, `alert(item:)`, `confirmationDialog`, `AccessibilityFocusState`,
  the inset table and unified toolbar styles, text selection, move and exit commands, `onDrag`, `openWindow`,
  `controlActiveState` and more environment values. `offset`, `aspectRatio`, `ignoresSafeArea`, `coordinateSpace`,
  `listRowBackground` and `onPreferenceChange` are now inlinable with Apple's modifier types, as apps expect. Apps that
  link `libswiftUniformTypeIdentifiers.dylib` get Scion's `UniformTypeIdentifiers`; Foundation has `NSItemProvider`.

- Swift Charts: a new framework, `Charts`, with Apple's names: `Chart`, `LineMark` and `PointMark` over numbers, dates
  or categories, series, `foregroundStyle`, `symbol`, `symbolSize`, `lineStyle`, the app's own axis marks (`AxisMarks`,
  `AxisGridLine`, `AxisTick`, `AxisValueLabel`) and `chartXScale`/`chartYScale` domains: what PureMac uses.

- Whisky 2.3.5 (a SwiftUI app for macOS 14, arm64) opens its main window: a test case, run by the Swift workflow.

- `NSFileManager.homeDirectoryForCurrentUser` and `homeDirectoryForUser:` (Whisky's settings read it at launch).

- `SCION_THREAD_DUMP` on Linux (arm64 guests): where each guest thread is, every few seconds (a thread that does not
  stop shows where it last was). `SCION_TRACE` lists the weak imports bound to NULL too. The Swift workflow's report
  of the real SwiftUI apps uses both: Whisky waited because it called `WindowGroup(id:title:lazyContent:)` (macOS 14.5,
  weakly imported), which SwiftUI now has.

- SwiftUI for real apps (Whisky), second part: `Table` and `TableColumn` (with a selection and sort comparators),
  `TextField(value:format:)`, `ContentTransition.symbolEffect`; in Foundation, `SortComparator`, `KeyPathComparator`,
  `String.StandardComparator`, format and parse styles (`FloatingPointFormatStyle`, `Date.ISO8601FormatStyle`),
  `Date.now`, `URL.DirectoryHint` and the file path APIs, `String.LocalizationValue`, `URLRequest`, key-path KVO
  (`observe`, `publisher(for:)`), the throwing `FileHandle` methods; `os.Logger`; two new
  frameworks, `UniformTypeIdentifiers` (`UTType`) and `Symbols` (symbol effects, accepted but not drawn).

- SwiftUI for real apps (Whisky), first part: `GroupBox`, `Section(isExpanded:)`, `List` with a set of selected rows,
  text field styles and formatters, `onSubmit`, `searchable`, `safeAreaInset`, `FocusState`, `Namespace`,
  `onChange(of:initial:)`, `StrokeShapeView`, optional `AppStorage` values; `WindowGroup`, `ProgressView(value:)`,
  `foregroundStyle`, `tint` and `CommandsBuilder` now match Apple's ABI.

- Two real SwiftUI window apps, Whisky 2.3.5 and PureMac 3.4.0, in `tests/apps/fetch.sh`; the Swift workflow runs
  them and reports what they print and the imports Scion lacks for them.

- SwiftUI `Animatable` views and modifiers written by an app: when their `animatableData` changes in an animated
  update, their body is evaluated on every frame with the data in between.

- SwiftUI animatable shapes: a shape's `animatableData` animates (an app's own shapes, `RoundedRectangle`'s corner
  size, `trim(from:to:)`, which now trims: `Path.trimmedPath(from:to:)`).

- SwiftUI's `Transition` protocol: `.transition(some Transition)` with the built-in transitions (opacity, move,
  offset, push, scale, slide, blurReplace, asymmetric, combined) and an app's own; a view that comes or goes is
  animated between its body at the identity phase and at willAppear / didDisappear. `CustomAnimation` drives an
  animation's progress.

- SwiftUI's macOS 14 animations: `PhaseAnimator` / `phaseAnimator` (repeating or run by a trigger), keyframes
  (`KeyframeAnimator` / `keyframeAnimator`, `KeyframeTimeline`, `KeyframeTrack` with linear, cubic, spring and move
  keyframes), `Spring`, `UnitCurve` and the animations built on them; `Double`, `CGFloat`, `CGPoint`, `CGSize` and
  `CGRect` are `Animatable`.

- SwiftUI toolbars: `.toolbar` with `ToolbarItem`, `ToolbarItemGroup`, `if`/`else` and plain views; the items of
  all a window's toolbars go in one bar above its content (navigation items leading, principal and status ones in
  the middle, the rest trailing).

- SwiftUI custom layouts: the `Layout` protocol (`sizeThatFits`, `placeSubviews`, caches, `LayoutSubview`s with
  their size, priority, spacing and `layoutValue(key:value:)`), `HStackLayout`, `VStackLayout`, `ZStackLayout` and
  `AnyLayout`, applied to views as `MyLayout { ... }`.

- SwiftUI animations: `withAnimation` (and its completion), `Transaction`, `withTransaction`, `transaction(_:)`,
  `animation(_:value:)`, `Binding.animation(_:)`; linear, eased and bezier curves, springs (`spring`, `smooth`,
  `snappy`, `bouncy`, `interpolatingSpring`), delay, speed and repeats. Frames, opacity, `rotationEffect` and
  `scaleEffect` (now drawn) move between the old and the new state; views that appear or go away do it with their
  transition (`opacity`, `move`, `slide`, `scale`, `offset`, `push`, `asymmetric`, `combined`).

- CI: `.github/workflows/swift.yml` builds Combine and SwiftUI with Swift 6.1.3 and runs the Swift tests on the native
  host and under Wine when Swift code changes; the Swift runtime and overlays are cached between runs.
- SwiftUI navigation: `NavigationStack` (its own path, a `NavigationPath` or a bound collection), `NavigationLink`
  (destinations, values, `isActive`, `tag`/`selection`), `navigationDestination(for:)`, `(isPresented:)` and
  `(item:)`, a back button (⌘[), `NavigationSplitView` with two or three columns and column widths, `NavigationView`
  as columns or a stack, their styles, and `navigationTitle` as the window's title.
- SwiftUI grids: `Grid` and `GridRow` (column widths, spans, column alignment, unsized cells), `LazyHGrid`, and
  `LazyVStack`/`LazyHStack` as their own types (they were aliases of `VStack`/`HStack`, a different ABI).
- SwiftUI fixes: `Text("n = \(n)")` with an `Int` showed a stray `d` (the `%lld` of `LocalizedStringKey`); a
  window's first `navigationTitle` was replaced by the `WindowGroup`'s title.
- `tests/swift/abi.sh` checks SwiftUI's exported symbols against Apple's names for the listed APIs.
- Networking: GCD read and write sources fire (on the kqueue, for sockets on both hosts and pipes on Linux; files count
  as always ready). `URLSession` keeps cookies (`NSHTTPCookie`, `NSHTTPCookieStorage`, saved between runs), follows
  redirects itself so cookies set on them are kept and the redirect delegate can stop them, and answers HTTP Basic
  challenges from the task's delegate or `NSURLCredentialStorage`. `NSURLCredential`, `NSURLProtectionSpace`,
  `NSURLAuthenticationChallenge` and `NSURLCache` (which keeps nothing) exist. With tests.
- CoreText and rich text: `NSAttributedString` keeps runs of attributes (it had one set for the whole string), with
  `CFAttributedString` on it. CoreText lays out lines, runs, typesetters, framesetters and frames with paragraph
  styles (alignment, indents, spacing, line heights, wrapping, truncation); attributed strings and `NSTextView` draw
  their runs (fonts, colors, underlines, backgrounds), and text views select, place the caret where clicked and move
  between lines. Fonts: families the system has are used by name, apps can register font files
  (`CTFontManagerRegisterFontsForURL`, `ATSApplicationFontsPath`), and font descriptors keep their attributes.
  `NSFontAttributeName` and the other attribute names are Apple's strings, and arm64 programs get arm64's
  `NSTextAlignment` values (center 1, right 2). With a test.
- Child processes: `posix_spawn` and `posix_spawnp` (file actions, working directory, environment), `waitpid`,
  `kill`, `system`, `popen`, and `NSTask` / Swift's `Process` with pipes, termination handlers and readability
  handlers (`src/proc.cpp`, on both hosts). A macOS program runs in a new scion, other programs natively; `exec*` run
  the new program as a child. With tests in C and Objective-C.
- Networking: BSD sockets (TCP, UDP, IPv4 and IPv6), `getaddrinfo` and `getnameinfo`, `poll`, `select`, and kqueue
  read and write filters on both hosts (`src/net.cpp`: Winsock on Windows, the kernel's sockets on Linux), with a test.
  `fcntl(F_SETFL, O_NONBLOCK)` and `FIONBIO` work.
- Networking: `URLSession` over HTTP and HTTPS (data, upload and download tasks; completion handlers or a delegate;
  cancel and timeouts), `NSURLConnection`, and `NSData`/`NSString` loading from http(s) URLs. Requests go through the
  host's HTTP stack (`src/http.cpp`: WinHTTP on Windows, libcurl on Linux, which the Linux host now needs), so system
  proxies and certificates apply. With a test against a local server.
- The LZFSE decoder (asset catalogs) no longer reads out of bounds on damaged data: initial FSE states are checked
  and the bit reader reads only the bytes it uses (found by the fuzzer, which made CI on main fail).
- arm64 guests start and warm up about twice as fast: dynarmic compiles guest code with half the CPU time
  (`patches/dynarmic-compile-speed.patch`). A small program starts in 10 ms instead of 80; Biome, esbuild and
  SwiftFormat use 40-55 % less CPU; each guest thread also needs 16 MB less memory.
- arm64 threads share translated code: a block one thread has compiled is copied and relocated by the others instead
  of compiled again (`patches/dynarmic-code-cache.patch`; `SCION_JIT_CACHE=0` turns it off). SwiftFormat runs 17 %
  faster and esbuild uses 11 % less CPU; single-threaded programs spend a few percent more to record their blocks.
- arm64 translated code is kept on disk for the next run of the same program (`%LOCALAPPDATA%\scion\jit`,
  `~/.cache/scion/jit`, 512 MB at most, safe to delete): from the second run Biome, esbuild and SwiftFormat start
  45-55 % faster with 50-60 % less CPU, and small programs use 40 % less; the first run spends a little more to save
  it. `SCION_JIT_CACHE=nodisk` keeps it in memory only. The files are mapped rather than read, and processes of the
  same program that run at the same time add up what they save instead of overwriting it.
- Windows: dylibs linked at address 0 load at the same address on every run instead of a random one.

## 0.2.0 (2026-11-25)

- **Native Linux host (preview)**, no Wine: `scion` for Linux runs command-line programs, AppKit and SwiftUI apps and
  Metal, x86_64 and arm64, with windows, input, controllers and audio through SDL2 and Metal on Vulkan
  (`scion-metal.so`, `scion-msl.so`); `scion install` adds freedesktop.org menu entries, icons and file types. Releases
  include `scion-<version>-linux-x86_64.tar.xz`. Under Wine, Linux paths given to `scion.exe` now work.
- Fixed: NSTableView column rectangles read `-width` through the wrong method signature (garbage column widths).
- Fixed: `-tableView:isGroupRow:` delegate answers could be misread; `+[NSString pathWithComponents:]` was missing
  (`+[NSURL fileURLWithPathComponents:]` raised).
- The core build is free of compiler warnings; `src/foundation/swift.m` is split into `calendar.m` and `url.m`.
- CI: a Windows test job, a manual heavy build (Metal host and Swift) and a release workflow on `v*` tags.
- CI: actions on Node 24; test and LLVM builds without warnings.
- Faster and lighter:
  - Mach-O images are mapped from their files instead of read and copied (native Linux host): large programs start
    several times faster (Biome: 120 → 15 ms) with half the memory.
  - arm64 guests no longer copy their registers on every host call (many threads: up to 2.5× faster), and the native
    Linux host re-reads its memory map only for the regions that changed.
  - Idle apps stay idle: `CFRunLoopRun` with nothing to run sleeps instead of spinning (Hex Fiend kept a core busy), a
    modal session no longer spins on a due timer of another mode, and `dispatch_main()`, the main run loop without
    AppKit and the Linux signal pump wait instead of polling every millisecond.
- Hardened readers: the loader checks every offset and size of a Mach-O file and names what it refuses; binary property
  lists can no longer expand exponentially or read past their end (Foundation and `scion install`). New libFuzzer
  targets in `tests/fuzz`, run by CI.
- Smaller releases: stripped host binaries and `scion-msl.so` without Clang's exported symbols; the Linux archive is a
  `.tar.xz` (19 MB).
- Build and CI: `src/build.sh`, `tests/build.sh` and `tests/run.sh` work in parallel (`JOBS`; the local suite takes
  6 → 3.5 minutes on two cores), and the input tests wait for their events instead of fixed delays. CI builds once,
  then runs the Wine, native, Windows and fuzzing jobs side by side.

## 0.1.0 (2026-11-24)

First public release.

- Runs macOS programs (Mach-O, x86_64 natively and arm64 through dynarmic) on Windows 10/11 x64, and under Wine on Linux.
- Scion's own libSystem, Objective-C runtime, Foundation, AppKit, Metal (on Vulkan, with AIR → SPIR-V translation and
  run-time MSL compilation), GameController, AudioToolbox, Swift runtime and overlays, Combine and SwiftUI.
- `scion install` / `scion uninstall` integrate app bundles with the Start menu, file types and installed apps.
- Third-party apps checked by the test suite: esbuild, Biome, SwiftFormat, class-dump, Hex Fiend, Itsycal and
  Reminders MenuBar.
- Regression suite runnable under Wine (`tests/run.sh`) and on Windows (`tests/run.ps1`).

Known issues in this release:

- `scion-metal.dll`, `scion-msl.dll` and the Swift libraries (`lib/libswift*.dylib`, `Combine.dylib`, `SwiftUI.dylib`)
  were built before the project took its current name and were renamed in place, not rebuilt. A few of their internal
  diagnostic messages may still appear in Spanish, and `SCION_SWIFTUI_DUMP=1` does not work (`=2` does). Building them
  from source ([docs/building.md](docs/building.md)) fixes both.
