/* known.h — what is known of an app before it is tried: shown under its name in the library window. Only apps that somebody
 * has run with Scion (docs/compatibility.md); an app that is not here says nothing. */
#pragma once
#include <string>

namespace known {
enum State { UNKNOWN, WORKS, PROBLEMS, NO };
struct App { const char *id; State state; const char *note; };   /* note: English, translated by i18n.h; "" when there is nothing to add */
inline const App *find(const std::string &id) {
    static const char mac[] = "It opens, but it controls other Mac apps and there are none here.", not_yet[] = "It does not start yet.";
    static const App apps[] = {
        {"com.mowglii.ItsycalApp", WORKS, ""},
        {"com.ridiculousfish.HexFiend", WORKS, ""},
        {"info.marcel-dierkes.KeepingYouAwake", WORKS, ""},
        {"org.p0deje.Maccy", WORKS, "It keeps text, not images or files."},
        {"br.com.damascenorafael.reminders-menubar", PROBLEMS, "It opens, but there is no Reminders app to read from."},
        {"com.gaosun.eul", PROBLEMS, "It shows no temperatures or fans."},
        {"com.isaacmarovitz.Whisky", PROBLEMS, "It opens, but what it manages only runs on a Mac."},
        {"com.puremac.app", PROBLEMS, "It opens, but what it cleans is a Mac's."},
        {"com.github.ivoronin.TomatoBar", WORKS, ""},
        {"com.hicknhacksoftware.MacPass", WORKS, "It does not type passwords into other apps."},
        {"com.abhishek.Clocker", PROBLEMS, "Its setup and its panel work; some details of the list are out of place."},
        {"org.alacritty", PROBLEMS, "It opens a shell on Linux. On Windows it does not."},
        {"com.knollsoft.Rectangle", PROBLEMS, "It moves and resizes the windows of any program on Linux with X11; on Windows it is not tested yet. On Wayland no program may do that."}, {"com.lujjjh.LinearMouse", PROBLEMS, mac},
        {"com.uranusjr.macdown", PROBLEMS, "It edits with its colors. The preview shows on Linux with WebKitGTK or Chromium, and on Windows with Edge."},
        {"io.github.keycastr", PROBLEMS, "It shows the keys pressed in any program, once you allow it, on Linux with X11; on Windows it is not tested yet. Unlike on a Mac, it sees passwords too. On Wayland no program may do that."},
        {"com.okatbest.boop", WORKS, ""},
        {"com.coteditor.CotEditor", PROBLEMS, "It opens, colors, edits, finds and saves, and its panels and settings work on Linux. On Windows it is not tested yet."},
        {"com.aone.keka", WORKS, "It asks once for each folder it writes to, as on a Mac."},
        {"com.sequel-ace.sequel-ace", WORKS, ""},
        {"com.ranchero.NetNewsWire-Evergreen", PROBLEMS, "Feeds and lists work. The articles show on Linux with WebKitGTK or Chromium, and on Windows with Edge."},
        {"org.sbarex.SourceCodeSyntaxHighlight", PROBLEMS, "Its settings open but stay empty: a service of its own keeps them, and Scion does not start those yet."},
        {"org.sveinbjorn.Sloth", PROBLEMS, "It opens, but it needs a Mac's lsof."},
        {"com.alienator88.Pearcleaner", PROBLEMS, "It opens, but there are no apps in a Mac's folders for it to clean."}, {"com.amethyst.Amethyst", NO, not_yet}, {"com.clipy-app.Clipy", PROBLEMS, "It keeps the text that is copied and shows it in its menu. Pictures from other programs do not reach it yet."},
        {"com.objective-see.lulu.app", NO, not_yet},
        {"com.utmapp.UTM", NO, not_yet}, {"com.xs-labs.Hot", PROBLEMS, "It starts, but it reads no temperatures."},
        {"app.monitorcontrol.MonitorControl", PROBLEMS, "It opens, but it does not reach the brightness of a display yet."},
        {"com.jordanbaird.Ice", PROBLEMS, "It opens and asks for permissions, but there is no Mac menu bar for it to tidy."},
        {"app.cyan.markedit", PROBLEMS, "It edits, saves and its settings work on Linux with WebKitGTK or Chromium. On Windows, with Edge, it opens and shows documents; the rest is not tested yet."},
        {"eu.exelban.Stats", PROBLEMS, "Its icons and panels show. It reads no temperatures, fans or processes."},
    };
    for (auto &a : apps) if (id == a.id) return &a;
    return nullptr;
}
inline const char *label(State s) { return s == WORKS ? "Works" : s == PROBLEMS ? "With problems" : s == NO ? "Does not start yet" : ""; }
}   // namespace known
