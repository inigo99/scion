/* icu_init.c — ICU's data (icudt78l.dat) lies next to Scion's libraries, wherever Scion is; ICU_DATA, when set, comes first */
#include <stdlib.h>
extern char scion_lib_dir[];   /* libsystem.c, filled by the host */
extern void u_setDataDirectory(const char *);
__attribute__((constructor)) static void data_dir(void) { if (!getenv("ICU_DATA") && *scion_lib_dir) u_setDataDirectory(scion_lib_dir); }
