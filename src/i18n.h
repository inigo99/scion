/* i18n.h — the texts of Scion's own windows and dialogs (the library, its message boxes) in Spanish.
 * tr(english) gives the Spanish text when the system's language is Spanish (or SCION_LANG=es), the English text
 * otherwise and for anything not in the table. "%s" in a text stands for a name, filled in by trf(). Everything the
 * host prints to a terminal, and what it logs, stays in English: those are what bug reports and searches are made of. */
#pragma once
#include <string>
#include <map>
#include <vector>
#include <utility>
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
        else {   /* the language of messages, as gettext finds it */
            const char *l = nullptr;
            for (const char *v : {"LC_ALL", "LC_MESSAGES", "LANG"}) if ((l = getenv(v)) && *l) break;
            s = l && !strncmp(l, "es", 2);
        }
#endif
    }
    return s;
}

inline const std::map<std::wstring, std::wstring> &table() {
    static const std::map<std::wstring, std::wstring> t = {
        {L" - your macOS apps", L" - tus apps de macOS"},
        /* the window of apps (library.h) */
        {L"Add an app", L"Añadir una app"}, {L"Run a file once", L"Ejecutar un archivo una vez"}, {L"Updates", L"Actualizaciones"}, {L"Settings", L"Ajustes"}, {L"Glass look", L"Aspecto de cristal"}, {L"Buttons, bars and side panels like glass, in every app", L"Botones, barras y paneles laterales de cristal, en todas las apps"},
        {L"With the glass look", L"Con aspecto de cristal"}, {L"Without the glass look", L"Sin aspecto de cristal"}, {L"More", L"Más"}, {L"(selected)", L"(seleccionado)"},
        {L"Version %s", L"Versión %s"}, {L"Version that opens", L"Versión que se abre"}, {L"Automatic", L"Automática"}, {L"Not tried yet", L"Sin probar"},
        {L"Nobody has said yet how it goes with Scion. Open it and see.", L"Nadie ha contado aún qué tal va con Scion. Ábrela y verás."},
        {L"There is no problem with it that we know of.", L"No le conocemos ningún problema."},
        {L"It needs something Scion does not have yet. A report helps to add it.", L"Necesita algo que Scion todavía no tiene. Un informe ayuda a añadirlo."},
        {L"Drop a Mac app here", L"Suelta aquí una app de Mac"}, {L"A .dmg, an .app or a .zip, and Scion adds it to your menu of apps. Have none? Get one of those that work.", L"Un .dmg, un .app o un .zip, y Scion la añade a tu menú de aplicaciones. ¿No tienes ninguna? Consigue una de las que funcionan."},
        {L"Get apps", L"Conseguir apps"}, {L"Get", L"Conseguir"},
        {L"They work with Scion. Each one comes from its author, in the version that was tried, and is checked before it is added.", L"Funcionan con Scion. Cada una viene de su autor, en la versión que se ha probado, y se comprueba antes de añadirla."},
        {L"Keeps what you copy, to find it and paste it again", L"Guarda lo que copias, para encontrarlo y volver a pegarlo"}, {L"Opens any file, however large, byte by byte", L"Abre cualquier archivo, por grande que sea, byte a byte"},
        {L"A cup next to the clock: one click and the computer does not go to sleep", L"Una taza junto al reloj: un clic y el equipo no se duerme"},
        {L"Choose a file", L"Elegir un archivo"}, {L"See which apps work", L"Ver qué apps funcionan"},
        {L"From %s to %s", L"De la %s a la %s"}, {L"Everything is up to date", L"Todo está al día"}, {L"No answer", L"Sin respuesta"}, {L"Updated", L"Actualizado"}, {L"Nothing was updated", L"No se ha actualizado nada"},
        {L"Downloading %s %s...", L"Descargando %s %s..."}, {L"Downloading Scion %s...", L"Descargando Scion %s..."},
        {L"Your documents and settings stay, and the version of an app that you have is kept, to go back to it.", L"Tus documentos y ajustes se conservan, y de cada app se guarda la versión que tienes, para poder volver a ella."},
        {L"Remove", L"Quitar"}, {L"Report a problem", L"Informar de un problema"},
        {L"Scion could not start the app.", L"Scion no pudo iniciar la app."},
        {L"Choose a macOS program or App.app to run once", L"Elige un programa de macOS o un App.app para ejecutarlo una vez"},
        {L"Scion could not add it:\n\n", L"Scion no pudo añadirla:\n\n"},
        /* the Linux window (library_linux.cpp) */
        {L"OK", L"Aceptar"}, {L"Cancel", L"Cancelar"}, {L"Close", L"Cerrar"}, {L"Open the page", L"Abrir la página"},
        {L"What do you want to add?", L"¿Qué quieres añadir?"}, {L"An App.app folder", L"Una carpeta App.app"},        {L"What do you want to run?", L"¿Qué quieres ejecutar?"},        {L"Choose an App.app folder to add to your apps", L"Elige una carpeta App.app para añadirla a tus apps"},
        {L"Choose an App.app folder to run once", L"Elige una carpeta App.app para ejecutarla una vez"},
        {L"Remove %s from your application menu?\n\nThe app itself stays in its folder.", L"¿Quitar %s del menú de aplicaciones?\n\nLa app en sí se queda en su carpeta."},
        {L"Checking for updates...", L"Buscando actualizaciones..."},
        {L"The app stopped right after it started:\n\n%s", L"La app se detuvo nada más empezar:\n\n%s"},
        {L"A report with Scion's version, the checks of \"scion doctor\", your apps and the latest logs is copied to the clipboard and saved as\n%s"
         L"\n\nIt includes folder paths (and so your user name): read it before you post it.\n\nOpen the page to report a problem, to paste it there?",
         L"Se ha copiado al portapapeles, y guardado como\n%s\nun informe con la versión de Scion, las comprobaciones de \"scion doctor\", tus apps y los últimos registros."
         L"\n\nIncluye rutas de carpetas (y por tanto tu nombre de usuario): léelo antes de publicarlo.\n\n¿Abrir la página para informar del problema y pegarlo allí?"},
        {L"Remove %s from the Start menu and Windows' installed apps?\n\nThe app itself stays in its folder.",
         L"¿Quitar %s del menú Inicio y de las aplicaciones instaladas de Windows?\n\nLa app en sí se queda en su carpeta."},
        {L"Could not reach GitHub to look for a new version. Check your connection and try again.",
         L"No se pudo conectar con GitHub para buscar una versión nueva. Comprueba tu conexión e inténtalo de nuevo."},
        {L"Scion %s is up to date (the newest release is %s).", L"Scion %s está al día (la versión más reciente es la %s)."},
        {L"Scion %s is out (you have %s).\n\nUpdate it the way you installed it (your package manager, or the download page).", L"Ya está Scion %s (tienes la %s).\n\nActualízalo como lo instalaste (tu gestor de paquetes o la página de descarga)."},
        {L"Update", L"Actualizar"}, {L"Downloading...", L"Descargando..."},
        {L"Scion is now %s. Apps that are open go on with the old one until you close them.\n\nOpen this window again with the new one?", L"Scion ya es el %s. Las apps abiertas siguen con el anterior hasta que las cierres.\n\n¿Volver a abrir esta ventana con el nuevo?"},
        {L"The update could not be saved: is the disk full?", L"No se pudo guardar la actualización: ¿está lleno el disco?"},
        {L"The file that arrived is not the one GitHub has. Nothing was changed.", L"El archivo recibido no es el que tiene GitHub. No se ha cambiado nada."},
        {L"The download stopped half way. Check your connection and try again.", L"La descarga se cortó a medias. Comprueba tu conexión e inténtalo de nuevo."},
        {L"Windows did not start the installer.", L"Windows no abrió el instalador."}, {L"This copy of Scion cannot update itself.", L"Esta copia de Scion no puede actualizarse sola."},
        /* new versions of the apps */
        {L"New versions", L"Versiones nuevas"},
        {L"%s is now %s.", L"%s ya es la versión %s."},
        {L"signed by its author", L"firmada por su autor"}, {L"checked with GitHub", L"comprobada con GitHub"}, {L"its author gives nothing to check the file with", L"su autor no da nada con que comprobar el archivo"},
        {L"not signed by its author, as it should be: it is left out", L"sin la firma de su autor, que debería tener: no se instala"},
        {L"Your apps that are up to date: %s.", L"Apps tuyas que están al día: %s."}, {L"No answer about: %s.", L"Sin respuesta sobre: %s."}, {L"These do not say where their updates are: %s.", L"No dicen dónde están sus actualizaciones: %s."},
        {L"Updating Scion closes the Mac apps that are open: save your work first.", L"Al actualizar Scion se cierran las apps de Mac abiertas: guarda antes tu trabajo."},
        {L"Apps that are open go on with the version before until you close them. If one does not work as it did, a right click on it goes back.", L"Las apps abiertas siguen con la versión anterior hasta que las cierres. Si alguna no va como antes, el clic derecho sobre ella permite volver atrás."},
        {L"Go back to %s", L"Volver a la %s"}, {L"Go back", L"Volver"}, {L"Go back to %s %s?\n\nYour documents and settings stay. The version you have now is kept too.", L"¿Volver a %s %s?\n\nTus documentos y ajustes se conservan. La versión que tienes ahora también se guarda."},
        {L"The file that arrived is not signed by the app's author. Nothing was changed.", L"El archivo recibido no está firmado por el autor de la app. No se ha cambiado nada."},
        {L"The file that arrived is another app. Nothing was changed.", L"El archivo recibido es otra app. No se ha cambiado nada."}, {L"The file that arrived has an older version. Nothing was changed.", L"El archivo recibido trae una versión más antigua. No se ha cambiado nada."},
        {L"The file that arrived has no app inside. Nothing was changed.", L"El archivo recibido no contiene ninguna app. No se ha cambiado nada."}, {L"The update is too large.", L"La actualización es demasiado grande."},
        {L"Could not write the report.", L"No se pudo escribir el informe."},
        {L"What do you want to report?\n\nIf %s does not work, Scion can run it for a few seconds and list what it is missing.",
         L"¿Qué quieres comunicar?\n\nSi %s no funciona, Scion puede ejecutarla unos segundos y listar lo que le falta."},
        {L"Works", L"Funciona"}, {L"With problems", L"Con problemas"}, {L"Does not start yet", L"Aún no arranca"},
        {L"It opens a shell on Linux. On Windows it does not.", L"Abre una consola en Linux. En Windows no."},
        {L"It keeps text, not images or files.", L"Guarda texto, no imágenes ni archivos."},
        {L"It does not type passwords into other apps.", L"No escribe contraseñas en otras apps."},
        {L"It opens and asks for permissions, but there is no Mac menu bar for it to tidy.", L"Se abre y pide permisos, pero aquí no hay barra de menús de Mac que ordenar."},
        {L"It edits, saves and its settings work on Linux with WebKitGTK or Chromium. On Windows, with Edge, it opens and shows documents; the rest is not tested yet.", L"Edita, guarda y sus ajustes funcionan en Linux con WebKitGTK o Chromium. En Windows, con Edge, abre y muestra documentos; el resto, sin probar aún."},
        {L"Its icons and panels show. It reads no temperatures, fans or processes.", L"Sus iconos y paneles salen. No lee temperaturas, ventiladores ni procesos."},
        {L"It opens, colors, edits, finds and saves, and its panels and settings work on Linux. On Windows it is not tested yet.", L"Abre, colorea, edita, busca y guarda, y sus paneles y ajustes funcionan en Linux. En Windows no está probado todavía."},
        {L"It opens, but it does not reach the brightness of a display yet.", L"Se abre, pero todavía no llega al brillo de la pantalla."},
        {L"It opens, but there are no apps in a Mac's folders for it to clean.", L"Se abre, pero no hay apps en las carpetas de un Mac que pueda limpiar."},
        {L"It keeps the text that is copied and shows it in its menu. Pictures from other programs do not reach it yet.", L"Guarda el texto que se copia y lo muestra en su menú. Las imágenes de otros programas todavía no le llegan."},
        {L"It starts, but it reads no temperatures.", L"Se inicia, pero no lee temperaturas."},
        {L"It moves and resizes the windows of any program on Linux with X11; on Windows it is not tested yet. On Wayland no program may do that.", L"Mueve y cambia de tamaño las ventanas de cualquier programa en Linux con X11; en Windows no está probado todavía. En Wayland ningún programa puede hacerlo."},
        {L"It edits with its colors. The preview shows on Linux with WebKitGTK or Chromium, and on Windows with Edge.", L"Edita con sus colores. La vista previa sale en Linux con WebKitGTK o Chromium, y en Windows con Edge."},
        {L"It shows the keys pressed in any program, once you allow it, on Linux with X11; on Windows it is not tested yet. Unlike on a Mac, it sees passwords too. On Wayland no program may do that.", L"Enseña las teclas que pulsas en cualquier programa, si se lo permites, en Linux con X11; en Windows aún no está probado. A diferencia de un Mac, ve también las contraseñas. En Wayland ningún programa puede."},
        {L"It asks once for each folder it writes to, as on a Mac.", L"Pregunta una vez por cada carpeta en la que escribe, como en un Mac."},
        {L"Feeds and lists work. The articles show on Linux with WebKitGTK or Chromium, and on Windows with Edge.", L"Los canales y las listas funcionan. Los artículos salen en Linux con WebKitGTK o Chromium, y en Windows con Edge."},
        {L"Its settings open but stay empty: a service of its own keeps them, and Scion does not start those yet.", L"Sus ajustes se abren, pero vacíos: los guarda un servicio suyo, y Scion todavía no arranca esos servicios."},
        {L"Its setup and its panel work; some details of the list are out of place.", L"Su configuración y su panel funcionan; algunos detalles de la lista están fuera de sitio."},
        {L"It opens, but there is no Reminders app to read from.", L"Se abre, pero no hay una app Recordatorios de la que leer."},
        {L"It shows no temperatures or fans.", L"No muestra temperaturas ni ventiladores."},
        {L"It opens, but what it manages only runs on a Mac.", L"Se abre, pero lo que gestiona solo funciona en un Mac."},
        {L"It opens, but what it cleans is a Mac's.", L"Se abre, pero lo que limpia es de un Mac."},
        {L"It opens, but it controls other Mac apps and there are none here.", L"Se abre, pero controla otras apps de Mac y aquí no las hay."},
        {L"It opens, but it needs a Mac's lsof.", L"Se abre, pero necesita el lsof de un Mac."}, {L"It does not start yet.", L"Aún no arranca."},
        {L"Try with fixes", L"Probar con arreglos"}, {L"Try with fixes...", L"Probar con arreglos..."}, {L"Remove the fixes", L"Quitar los arreglos"},
        {L"Open the Intel version", L"Abrir la versión de Intel"}, {L"Open the Apple Silicon version", L"Abrir la versión de Apple Silicon"},
        {L"Show its log", L"Ver su registro"}, {L"Open its folder", L"Abrir su carpeta"}, {L"Remove...", L"Quitar..."}, {L"Reset", L"Restablecer"},
        {L"Reset its settings...", L"Restablecer sus ajustes..."},
        {L"Reset the settings of %s?\n\nIt starts as if it were new. Close it first. Its documents stay.", L"¿Restablecer los ajustes de %s?\n\nEmpezará como si fuera nueva. Ciérrala antes. Sus documentos se conservan."},
        {L"Remove %s?\n\nScion's copy of the app is deleted. Its documents and settings stay.", L"¿Quitar %s?\n\nSe borra la copia de la app que guarda Scion. Sus documentos y ajustes se conservan."},
        {L"It has not been opened from Scion yet: there is no log.", L"Aún no se ha abierto desde Scion: no hay registro."},
        {L"%s asks for %s things Scion does not have.\n\nScion can start it telling it that they are not there, instead of stopping: it may work in part. Nothing in the app changes, and the fixes can be removed from this menu.\n\nThe report is copied to the clipboard and saved as\n%s",
         L"%s pide %s cosas que Scion no tiene.\n\nScion puede abrirla diciéndole que no están, en vez de pararla: puede que funcione en parte. La app no cambia, y los arreglos se pueden quitar desde este menú.\n\nEl informe se ha copiado al portapapeles y guardado como\n%s"},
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
        /* the notice of an app that stopped, and what a drop does */
        {L"%s stopped unexpectedly.\n\nIt probably needs something Scion does not have yet. A report helps to add it.", L"%s se ha cerrado de forma inesperada.\n\nProbablemente necesita algo que Scion todavía no tiene. Un informe ayuda a añadirlo."},
        {L"Open again", L"Reabrir"},
        {L"Report...", L"Informar..."},
        {L"Scion could not run %s:\n\n%s\nDetails: %s", L"Scion no pudo ejecutar %s:\n\n%s\nDetalles: %s"},
        {L"Scion stopped while starting.\n", L"Scion se detuvo al arrancar.\n"},
        {L"Windows did not let Scion start (error %s): %s\n\nIf an antivirus stopped it, tell us at github.com/inigo99/scion/issues", L"Windows no dejó arrancar Scion (error %s): %s\n\nSi lo paró un antivirus, avísanos en github.com/inigo99/scion/issues"},
        {L"Scion could not start: scion.exe should be next to scionw.exe, in %s\n\nIf you moved scionw.exe, put it back or install Scion again.", L"Scion no pudo arrancar: scion.exe debería estar junto a scionw.exe, en %s\n\nSi moviste scionw.exe, devuélvelo a su sitio o vuelve a instalar Scion."},
        {L"The report is copied to the clipboard. It includes folder paths (and so your user name): read it before you post it.\n\nOpen the page to tell what happened, and paste it there?", L"El informe está en el portapapeles. Incluye rutas de carpetas (y por tanto tu nombre de usuario): léelo antes de publicarlo.\n\n¿Abrir la página para contar qué ha pasado y pegarlo allí?"},
        {L"It is running already: its icon is next to the clock.", L"Ya está abierta: su icono está junto al reloj."},
        {L"%s is not responding.\n\nClose it and open it again? What you did not save in it is lost.", L"%s no responde.\n\n¿Cerrarla y volver a abrirla? Se perderá lo que no hayas guardado en ella."},
        {L"Another program uses the shortcut %s, so it does nothing here. Choose another one in the settings of %s, or close that program.", L"Otro programa usa el atajo %s, así que aquí no hace nada. Elige otro en los ajustes de %s o cierra ese programa."},
        {L"Another program uses the shortcut %s. Press %s instead.", L"Otro programa usa el atajo %s. Pulsa %s en su lugar."},
        {L"%s is in your apps now.\n\nOpen it?", L"%s ya está en tus apps.\n\n¿Abrirla?"},
        {L"Open", L"Abrir"},
        {L"Not now", L"Ahora no"},
        {L"(no output; see %s)", L"(sin mensajes; mira %s)"},
        {L"Choose an App.app folder, or a .dmg, .zip or .pkg that has one, to add to your apps", L"Elige una carpeta App.app, o un .dmg, .zip o .pkg que la contenga, para añadirla a tus apps"},
        {L"A .dmg, .zip or .pkg file", L"Un archivo .dmg, .zip o .pkg"},
        {L"A program or a .dmg, .zip or .pkg file", L"Un programa o un archivo .dmg, .zip o .pkg"},
        {L"Choose a .dmg, .zip or .pkg that has an App.app, to add to your apps", L"Elige un .dmg, .zip o .pkg que tenga una App.app, para añadirla a tus apps"},
        {L"Choose a macOS program, or a .dmg, .zip or .pkg that has an App.app, to run once", L"Elige un programa de macOS, o un .dmg, .zip o .pkg que tenga una App.app, para ejecutarlo una vez"},
    };
    return t;
}

/* Errors are written in English where they happen, and that is what a terminal and a log show. A window shows err(text):
 * the Spanish of the pattern the text fits ("%s" is any text), and of the reason after a "file: ". */
inline const std::vector<std::pair<std::wstring, std::wstring>> &errors() {
    static const std::vector<std::pair<std::wstring, std::wstring>> t = {
        {L"\"%s\" does not exist. Give scion a macOS program or an App.app folder.", L"\"%s\" no existe. Dale a Scion un programa de macOS o una carpeta App.app."},
        {L"\"%s\" has no program inside (Contents/MacOS is missing or empty). Is the app complete?", L"\"%s\" no tiene ningún programa dentro (Contents/MacOS falta o está vacía). ¿Está completa la app?"},
        {L"Version %s asks for macOS %s, and Scion is as macOS %s. Nothing was changed.", L"La versión %s pide macOS %s, y Scion es como macOS %s. No se ha cambiado nada."},
        {L"\"%s\" is a folder, not an App.app. Give scion the App.app folder itself.", L"\"%s\" es una carpeta, no una App.app. Dale a Scion la propia carpeta App.app."},
        {L"\"%s\" is an archive that Scion does not open. Unpack it and give scion the App.app inside; a .dmg, .zip or .pkg works as it is.", L"\"%s\" es un archivo comprimido que Scion no abre. Descomprímelo y usa la App.app que contiene; los .dmg, .zip y .pkg sirven tal cual."},
        {L"\"%s\" is a Windows program: run it directly. scion runs macOS programs.", L"\"%s\" es un programa de Windows: ejecútalo directamente. Scion ejecuta programas de macOS."},
        {L"\"%s\" cannot run here: %s.", L"\"%s\" no se puede ejecutar aquí: %s."},
        {L"\"%s\" is not a macOS program. scion runs 64-bit macOS programs (x86_64 or arm64, Mach-O) and App.app folders.", L"\"%s\" no es un programa de macOS. Scion ejecuta programas de macOS de 64 bits (x86_64 o arm64, Mach-O) y carpetas App.app."},
        {L"%s (an ARM machine runs Apple Silicon programs, not Intel-only ones)", L"%s (un equipo ARM ejecuta programas para Apple Silicon, no los que son solo para Intel)"},
        {L"x86_64 programs need an x86_64 machine: this one runs arm64 (Apple Silicon) programs", L"Los programas x86_64 necesitan un equipo x86_64: este ejecuta programas arm64 (Apple Silicon)"},
        {L"lib/libSystem.B.dylib is missing next to scion", L"Falta lib/libSystem.B.dylib junto a Scion"},
        {L"Library not loaded: %s", L"Falta una biblioteca: %s"},
        {L"cannot read %s", L"no se puede leer %s"},
        {L"cannot write %s (is the disk full?)", L"no se puede escribir %s (¿está lleno el disco?)"},
        {L"cannot write %s", L"no se puede escribir %s"},
        {L"there is no App.app inside", L"no contiene ninguna App.app"},
        {L"this disk image has no HFS+ or APFS volume", L"esta imagen de disco no tiene ningún volumen HFS+ o APFS"},
        {L"this disk image is damaged", L"esta imagen de disco está dañada"},
        {L"this disk image is encrypted with a password", L"esta imagen de disco está cifrada con contraseña"},
        {L"this disk image is in an old format Scion does not read", L"esta imagen de disco tiene un formato antiguo que Scion no lee"},
        {L"this disk image is too large", L"esta imagen de disco es demasiado grande"},
        {L"this disk image uses a compression Scion does not know", L"esta imagen de disco usa una compresión que Scion no conoce"},
        {L"the archive is too large", L"el archivo es demasiado grande"},
        {L"zip64 archives are not supported yet", L"Scion todavía no abre archivos zip64"},
        {L"no Payload in this .pkg (is it a product archive that downloads its parts?)", L"este .pkg no contiene la app (¿es un instalador que la descarga?)"},
        {L"damaged data (%s)", L"los datos están dañados (%s)"},
        {L"the compressed data ends too soon", L"el archivo está incompleto"},
        {L"the cpio data ends too soon", L"el archivo está incompleto"},
        {L"the zip is cut short at %s", L"el zip está incompleto, a partir de %s"},
        {L"the .pkg is cut short", L"el .pkg está incompleto"},
        {L"not a zip file (no end record)", L"no es un archivo zip, o está incompleto"},
        {L"not a .pkg (xar) file", L"no es un instalador .pkg, o está dañado"},
        {L"unsupported compression in %s", L"%s usa una compresión que Scion no conoce"},
        {L"this .pkg uses a compression Scion cannot read yet (%s)", L"este .pkg usa una compresión que Scion todavía no lee (%s)"},
        {L"a file in this disk image is compressed in a way Scion does not know", L"un archivo de esta imagen de disco usa una compresión que Scion no conoce"},
        {L"bad %s", L"el archivo está dañado (%s)"},
        {L"truncated %s", L"el archivo está incompleto (%s)"},
        {L"refusing the name \"%s\"", L"contiene un nombre de archivo que no es seguro: \"%s\""}
    };
    return t;
}

inline std::wstring tr(const std::wstring &en) {
    if (!spanish()) return en;
    auto it = table().find(en);
    return it == table().end() ? en : it->second;
}
/* the same in UTF-8 (the texts have no character past U+FFFF) */
inline std::string tr8(const char *en) {
    std::string s;
    for (wchar_t c : tr(std::wstring(en, en + strlen(en)))) {
        if (c < 0x80) s += (char)c;
        else if (c < 0x800) { s += (char)(0xC0 | c >> 6); s += (char)(0x80 | (c & 63)); }
        else { s += (char)(0xE0 | c >> 12); s += (char)(0x80 | (c >> 6 & 63)); s += (char)(0x80 | (c & 63)); }
    }
    return s;
}
/* the text with each "%s" replaced by the next argument */
inline std::wstring trf(const std::wstring &en, std::initializer_list<std::wstring> args = {}) {
    std::wstring s = tr(en); auto a = args.begin();
    for (size_t p; a != args.end() && (p = s.find(L"%s")) != std::wstring::npos; ++a) s.replace(p, 2, *a);
    return s;
}

inline bool fits(const std::wstring &s, const std::wstring &pat, std::vector<std::wstring> &args) {
    size_t at = 0, p = 0; args.clear();
    for (;;) {
        size_t q = pat.find(L"%s", p); const std::wstring lit = pat.substr(p, q == std::wstring::npos ? q : q - p);
        if (q == std::wstring::npos) {   /* the end of the pattern is the end of the text */
            if (args.empty()) return s == lit;
            if (s.size() < at + lit.size() || s.compare(s.size() - lit.size(), lit.size(), lit)) return false;
            args.back() = s.substr(at, s.size() - lit.size() - at); return true;
        }
        size_t f = args.empty() ? (s.compare(0, lit.size(), lit) ? std::wstring::npos : 0) : s.find(lit, at);
        if (f == std::wstring::npos) return false;
        if (!args.empty()) args.back() = s.substr(at, f - at);
        args.push_back(L""); at = f + lit.size(); p = q + 2;
    }
}
inline std::wstring err(const std::wstring &en) {
    if (!spanish()) return en;
    if (size_t nl = en.find(L'\n'); nl != std::wstring::npos) return err(en.substr(0, nl)) + L"\n" + (nl + 1 < en.size() ? err(en.substr(nl + 1)) : L"");
    std::vector<std::wstring> a;
    for (auto &[from, to] : errors()) if (fits(en, from, a)) {
        std::wstring s = to; size_t p = 0;
        for (auto &x : a) if ((p = s.find(L"%s", p)) != std::wstring::npos) { std::wstring v = err(x); s.replace(p, 2, v); p += v.size(); }
        return s;
    }
    if (size_t c = en.rfind(L": "); c != std::wstring::npos) return en.substr(0, c + 2) + err(en.substr(c + 2));
    return en;
}

}   // namespace i18n
