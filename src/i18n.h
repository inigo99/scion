/* i18n.h — the texts of Scion's own windows and dialogs (the library, its message boxes) in Spanish.
 * tr(english) gives the Spanish text when the Windows display language is Spanish (or SCION_LANG=es), the English text
 * otherwise and for anything not in the table. "%s" in a text stands for a name, filled in by trf(). Everything the
 * host prints to a terminal, and what it logs, stays in English: those are what bug reports and searches are made of. */
#pragma once
#include <string>
#include <map>
#include <stdlib.h>
#include <string.h>
#ifdef _WIN32
#include <windows.h>
#endif

namespace i18n {

inline bool spanish() {
    static int s = -1;
    if (s < 0) {
        const char *e = getenv("SCION_LANG");
        if (e && *e) s = !strncmp(e, "es", 2);
#ifdef _WIN32
        else s = PRIMARYLANGID(GetUserDefaultUILanguage()) == LANG_SPANISH;
#else
        else s = 0;
#endif
    }
    return s;
}

inline const std::map<std::wstring, std::wstring> &table() {
    static const std::map<std::wstring, std::wstring> t = {
        {L" - your macOS apps", L" - tus apps de macOS"},
        {L"Run", L"Ejecutar"}, {L"Add an app...", L"Añadir una app..."}, {L"Run a file once...", L"Ejecutar un archivo una vez..."},
        {L"Remove", L"Quitar"}, {L"Check for updates", L"Buscar actualizaciones"}, {L"Report a problem", L"Informar de un problema"},
        {L"No apps yet.\n\nChoose \"Add an app...\" and pick an App.app folder: it gets a Start menu entry and shows up here.\n"
         L"Or \"Run a file once...\" to run a program without adding it.\nYou can also drop an App.app on this window.",
         L"Todavía no hay apps.\n\nElige \"Añadir una app...\" y selecciona una carpeta App.app: tendrá una entrada en el menú Inicio y aparecerá aquí.\n"
         L"O \"Ejecutar un archivo una vez...\" para ejecutar un programa sin añadirlo.\nTambién puedes soltar un App.app sobre esta ventana."},
        {L"Scion could not start the app.", L"Scion no pudo iniciar la app."},
        {L"Choose an App.app folder, or a .zip or .pkg that has one, to add to your apps", L"Elige una carpeta App.app, o un .zip o .pkg que la contenga, para añadirla a tus apps"},
        {L"Choose a macOS program or App.app to run once", L"Elige un programa de macOS o un App.app para ejecutarlo una vez"},
        {L"Scion could not add it:\n\n", L"Scion no pudo añadirla:\n\n"},
        /* the Linux window (library_linux.cpp) */
        {L"OK", L"Aceptar"}, {L"Cancel", L"Cancelar"}, {L"Close", L"Cerrar"}, {L"Open the page", L"Abrir la página"},
        {L"What do you want to add?", L"¿Qué quieres añadir?"}, {L"An App.app folder", L"Una carpeta App.app"}, {L"A .zip or .pkg file", L"Un archivo .zip o .pkg"},
        {L"What do you want to run?", L"¿Qué quieres ejecutar?"}, {L"A program or a .zip or .pkg file", L"Un programa o un archivo .zip o .pkg"},
        {L"Choose an App.app folder to add to your apps", L"Elige una carpeta App.app para añadirla a tus apps"},
        {L"Choose a .zip or .pkg that has an App.app, to add to your apps", L"Elige un .zip o .pkg que tenga una App.app, para añadirla a tus apps"},
        {L"Choose a macOS program, or a .zip or .pkg that has an App.app, to run once", L"Elige un programa de macOS, o un .zip o .pkg que tenga una App.app, para ejecutarlo una vez"},
        {L"Choose an App.app folder to run once", L"Elige una carpeta App.app para ejecutarla una vez"},
        {L"Remove %s from your application menu?\n\nThe app itself stays in its folder.", L"¿Quitar %s del menú de aplicaciones?\n\nLa app en sí se queda en su carpeta."},
        {L"Checking for updates...", L"Buscando actualizaciones..."},
        {L"The app stopped right after it started:\n\n%s", L"La app se detuvo nada más empezar:\n\n%s"},
        {L"A report with Scion's version, the checks of \"scion doctor\", your apps and the latest logs is copied to the clipboard and saved as\n%s"
         L"\n\nIt includes folder paths (and so your user name): read it before you post it.\n\nOpen the page to report a problem, to paste it there?",
         L"Se ha copiado al portapapeles, y guardado como\n%s\nun informe con la versión de Scion, las comprobaciones de \"scion doctor\", tus apps y los últimos registros."
         L"\n\nIncluye rutas de carpetas (y por tanto tu nombre de usuario): léelo antes de publicarlo.\n\n¿Abrir la página para informar del problema y pegarlo allí?"},
        {L"No apps yet.\n\nChoose \"Add an app...\" and pick an App.app folder (or a .zip or .pkg): it gets an application menu entry and shows up here.\n"
         L"Or \"Run a file once...\" to run a program without adding it.\nYou can also drop an App.app on this window.",
         L"Todavía no hay apps.\n\nElige \"Añadir una app...\" y selecciona una carpeta App.app (o un .zip o .pkg): tendrá una entrada en el menú de aplicaciones y aparecerá aquí.\n"
         L"O \"Ejecutar un archivo una vez...\" para ejecutar un programa sin añadirlo.\nTambién puedes soltar un App.app sobre esta ventana."},
        {L"Remove %s from the Start menu and Windows' installed apps?\n\nThe app itself stays in its folder.",
         L"¿Quitar %s del menú Inicio y de las aplicaciones instaladas de Windows?\n\nLa app en sí se queda en su carpeta."},
        {L"Could not reach GitHub to look for a new version. Check your connection and try again.",
         L"No se pudo conectar con GitHub para buscar una versión nueva. Comprueba tu conexión e inténtalo de nuevo."},
        {L"Scion %s is up to date (the newest release is %s).", L"Scion %s está al día (la versión más reciente es la %s)."},
        {L"Scion %s is out (you have %s).\n\nOpen the download page? Download only from there, and check the file against SHA256SUMS.",
         L"Ya está Scion %s (tienes la %s).\n\n¿Abrir la página de descarga? Descarga solo desde ahí y comprueba el archivo con SHA256SUMS."},
        {L"Could not write the report.", L"No se pudo escribir el informe."},
        {L"What do you want to report?\n\nIf %s does not work, Scion can run it for a few seconds and list what it is missing.",
         L"¿Qué quieres comunicar?\n\nSi %s no funciona, Scion puede ejecutarla unos segundos y listar lo que le falta."},
        {L"This app does not work", L"Esta app no funciona"}, {L"Something else", L"Otra cosa"},
        {L"Running %s for 20 seconds to see what it is missing...\n\nThe app opens by itself and is closed afterwards.",
         L"Ejecutando %s durante 20 segundos para ver qué le falta...\n\nLa app se abre sola y se cierra después."},
        {L"The report is copied to the clipboard and saved as\n%s\n\nIt lists what the app asks for and Scion lacks, and a shims.conf to try (docs/shims.md). "
         L"It includes folder paths: read it before you post it.\n\nOpen the page to tell how it went, to paste it there?",
         L"El informe se ha copiado al portapapeles y guardado como\n%s\n\nLista lo que la app pide y Scion no tiene, y un shims.conf para probar (docs/shims.md). "
         L"Incluye rutas de carpetas: léelo antes de publicarlo.\n\n¿Abrir la página para contar cómo ha ido y pegarlo allí?"},
        {L"A report with Scion's version, the checks of \"scion doctor\", your apps and the latest logs is copied to the clipboard and saved as\n%s"
         L"\n\nIt includes folder paths (and so your Windows user name): read it before you post it.\n\nOpen the page to report a problem, to paste it there?",
         L"Se ha copiado al portapapeles, y guardado como\n%s\nun informe con la versión de Scion, las comprobaciones de \"scion doctor\", tus apps y los últimos registros."
         L"\n\nIncluye rutas de carpetas (y por tanto tu nombre de usuario de Windows): léelo antes de publicarlo.\n\n¿Abrir la página para informar del problema y pegarlo allí?"},
        {L"Scion's libraries (the lib folder) are not next to scion.\n\nUnzip the whole release into one folder and run scion from there, or use the installer; do not move scion alone.",
         L"Las bibliotecas de Scion (la carpeta lib) no están junto a scion.\n\nDescomprime la versión entera en una carpeta y ejecuta scion desde ahí, o usa el instalador; no muevas scion solo."},
        {L"No working Vulkan driver was found. Most apps run without it, but apps that use Metal (games, 3D) need one.\n\nInstall or update your GPU driver (NVIDIA, AMD or Intel), then run \"scion doctor\" to check.",
         L"No se encontró ningún controlador Vulkan que funcione. La mayoría de las apps funcionan sin él, pero las que usan Metal (juegos, 3D) lo necesitan.\n\nInstala o actualiza el controlador de tu GPU (NVIDIA, AMD o Intel) y ejecuta \"scion doctor\" para comprobarlo."},
        {L"Your GPU does not support Vulkan 1.3, which apps that use Metal need. Other apps are not affected.\n\nUpdate your GPU driver; older GPUs may not support it.",
         L"Tu GPU no admite Vulkan 1.3, que necesitan las apps que usan Metal. Las demás no se ven afectadas.\n\nActualiza el controlador de tu GPU; las GPU antiguas pueden no admitirlo."},
    };
    return t;
}

inline std::wstring tr(const std::wstring &en) {
    if (!spanish()) return en;
    auto it = table().find(en);
    return it == table().end() ? en : it->second;
}
/* the text with each "%s" replaced by the next argument */
inline std::wstring trf(const std::wstring &en, std::initializer_list<std::wstring> args = {}) {
    std::wstring s = tr(en); auto a = args.begin();
    for (size_t p; a != args.end() && (p = s.find(L"%s")) != std::wstring::npos; ++a) s.replace(p, 2, *a);
    return s;
}

}   // namespace i18n
