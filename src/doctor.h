/* `scion doctor`: checks what Scion needs on this machine and says what to do about what is missing, in plain words.
   Header only, shared by the Windows host (install.cpp) and the Linux one (install_linux.cpp). */
#pragma once
#include <stdio.h>
#include <string.h>
#include <string>
#include <vector>
#ifdef _WIN32
#include <windows.h>
#include "utf8win.h"
#else
#include <dlfcn.h>
#include <sys/stat.h>
#include <sys/utsname.h>
#include <unistd.h>
#endif

namespace doctor {

inline bool exists(const std::string &p) {
#ifdef _WIN32
    return GetFileAttributesW(u8w(p).c_str()) != INVALID_FILE_ATTRIBUTES;
#else
    struct stat st; return !stat(p.c_str(), &st);
#endif
}

/* Vulkan, loaded by hand (no SDK needed): the version of the loader and the name and version of each GPU. The structs
   are the first fields of Vulkan's own (sType 0 = VkApplicationInfo, 1 = VkInstanceCreateInfo). */
struct AppInfo { int sType; const void *pNext; const char *name; unsigned appVer; const char *engine; unsigned engineVer; unsigned apiVersion; };
struct InstInfo { int sType; const void *pNext; unsigned flags; const AppInfo *app; unsigned nLayers; const char *const *layers; unsigned nExt; const char *const *ext; };
typedef void *(*GetProc)(void *, const char *);
typedef int (*CreateInstance)(const InstInfo *, const void *, void **);
typedef void (*DestroyInstance)(void *, const void *);
typedef int (*EnumDevices)(void *, unsigned *, void **);
typedef void (*DevProps)(void *, void *);

/* one entry per GPU: "name (Vulkan 1.3.280)"; false when there is no working Vulkan loader or driver */
inline bool vulkan(std::vector<std::string> &gpus, std::vector<bool> &ok13) {
#ifdef _WIN32
    HMODULE m = LoadLibraryW(L"vulkan-1.dll");
    GetProc gp = m ? (GetProc)GetProcAddress(m, "vkGetInstanceProcAddr") : nullptr;
#else
    void *m = dlopen("libvulkan.so.1", RTLD_NOW | RTLD_LOCAL);
    GetProc gp = m ? (GetProc)dlsym(m, "vkGetInstanceProcAddr") : nullptr;
#endif
    if (!gp) return false;
    auto create = (CreateInstance)gp(nullptr, "vkCreateInstance");
    if (!create) return false;
    AppInfo app = {0, nullptr, "scion doctor", 1, nullptr, 0, 1u << 22 /* Vulkan 1.0 */};
    InstInfo ci = {1, nullptr, 0, &app, 0, nullptr, 0, nullptr};
    void *inst = nullptr;
    if (create(&ci, nullptr, &inst) != 0 || !inst) return false;
    auto enumerate = (EnumDevices)gp(inst, "vkEnumeratePhysicalDevices");
    auto props = (DevProps)gp(inst, "vkGetPhysicalDeviceProperties");
    unsigned n = 0;
    void *dev[16];
    if (enumerate && props && enumerate(inst, &n, nullptr) == 0 && n) {
        if (n > 16) n = 16;
        if (enumerate(inst, &n, dev) >= 0) {
            for (unsigned i = 0; i < n; i++) {
                alignas(8) unsigned char p[2048] = {};   /* VkPhysicalDeviceProperties is 824 bytes: apiVersion at 0, deviceName at 20 */
                props(dev[i], p);
                unsigned v = *(unsigned *)p;
                char name[257] = {}; memcpy(name, p + 20, 256);
                gpus.push_back(std::string(name) + " (Vulkan " + std::to_string(v >> 22) + "." + std::to_string((v >> 12) & 0x3ff) + ")");
                ok13.push_back((v >> 22) > 1 || ((v >> 22) == 1 && ((v >> 12) & 0x3ff) >= 3));
            }
        }
    }
    auto destroy = (DestroyInstance)gp(inst, "vkDestroyInstance");
    if (destroy) destroy(inst, nullptr);
    return true;
}

inline void line(const char *tag, const std::string &what, const char *hint = nullptr) {
    printf("%s %s\n", tag, what.c_str());
    if (hint) printf("     %s\n", hint);
}

/* What a person should hear when Scion opens, in a sentence or two, without running `scion doctor`: what is missing from the
 * folder (always worth saying), and apart, what only Metal apps need (Vulkan 1.3; said once). "" when there is nothing to say. */
inline std::string first_run_problem(const std::string &dir) {
#ifdef _WIN32
    const std::string libsys = dir + "\\lib\\libSystem.B.dylib";
#else
    const std::string libsys = dir + "/lib/libSystem.B.dylib";
#endif
    if (!exists(libsys)) return "Scion's libraries (the lib folder) are not next to scion.\n\nUnzip the whole release into one folder and run scion from there, or use the installer; do not move scion alone.";
    return "";
}
inline std::string first_run_vulkan_note() {
    std::vector<std::string> gpus; std::vector<bool> ok13;
    if (!vulkan(gpus, ok13) || gpus.empty())
        return "No working Vulkan driver was found. Most apps run without it, but apps that use Metal (games, 3D) need one.\n\nInstall or update your GPU driver (NVIDIA, AMD or Intel), then run \"scion doctor\" to check.";
    for (bool b : ok13) if (b) return "";
    return "Your GPU does not support Vulkan 1.3, which apps that use Metal need. Other apps are not affected.\n\nUpdate your GPU driver; older GPUs may not support it.";
}

/* dir: the folder of the scion executable. Returns 0 when everything Scion needs is there, 1 otherwise. */
inline int run(const std::string &dir) {
    int bad = 0;
    printf("Scion doctor\n\n");
#ifdef _WIN32
    typedef LONG(WINAPI * RtlGetVersionFn)(OSVERSIONINFOW *);
    OSVERSIONINFOW vi = {sizeof vi};
    if (auto f = (RtlGetVersionFn)GetProcAddress(GetModuleHandleW(L"ntdll.dll"), "RtlGetVersion")) f(&vi);
    line("[ok]", "Windows " + std::to_string(vi.dwMajorVersion) + "." + std::to_string(vi.dwMinorVersion) + " (build " + std::to_string(vi.dwBuildNumber) + ")");
    const std::string libsys = dir + "\\lib\\libSystem.B.dylib";
    const char *metal[] = {"scion-metal.dll", "scion-msl.dll"};
    const char *sep = "\\";
#else
    struct utsname u; uname(&u);
    line("[ok]", std::string(u.sysname) + " " + u.release + " (" + u.machine + ")");
    const std::string libsys = dir + "/lib/libSystem.B.dylib";
    const char *metal[] = {"scion-metal.so", "scion-msl.so"};
    const char *sep = "/";
#endif
    if (exists(libsys)) line("[ok]", "Scion's libraries are next to scion (" + dir + ")");
    else { bad = 1; line("[!!]", "lib/libSystem.B.dylib is missing next to scion", "Unzip the whole release into one folder and run scion from there; do not move scion alone."); }

#ifdef _WIN32
    const std::string data = u8env(L"LOCALAPPDATA") + "\\scion";
    CreateDirectoryW(u8w(data).c_str(), nullptr);
    const std::wstring probe = u8w(data) + L"\\.doctor";
    HANDLE h = CreateFileW(probe.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_TEMPORARY | FILE_FLAG_DELETE_ON_CLOSE, nullptr);
    if (h != INVALID_HANDLE_VALUE) { CloseHandle(h); line("[ok]", "Scion can write its data folder (" + data + ")"); }
    else { bad = 1; line("[!!]", "Scion cannot write " + data, "Check that the folder exists and that your account (or an antivirus) is not blocking it."); }
#endif

    std::vector<std::string> gpus; std::vector<bool> ok13;
    if (!vulkan(gpus, ok13)) line("[--]", "No working Vulkan driver found. Only Metal apps need it; the rest runs without it", "Install or update your GPU driver (NVIDIA, AMD or Intel). On Linux: the mesa-vulkan-drivers package, or your vendor's driver.");
    else if (gpus.empty()) line("[--]", "Vulkan is installed but reports no GPU. Only Metal apps need one", "Update your GPU driver.");
    else {
        bool any13 = false;
        for (size_t i = 0; i < gpus.size(); i++) { any13 |= ok13[i]; line(ok13[i] ? "[ok]" : "[--]", "GPU: " + gpus[i]); }
        if (!any13) line("[--]", "No GPU supports Vulkan 1.3, which Metal apps need", "Update your GPU driver; older GPUs may not support it.");
    }

    for (const char *f : metal) {
        if (exists(dir + sep + f)) line("[ok]", std::string("Metal: ") + f);
        else line("[--]", std::string("Metal: ") + f + " is missing, so Metal apps will not run", "It is part of the release archive: unzip the whole thing.");
    }
#ifndef _WIN32
    if (dlopen("libwebkit2gtk-4.1.so.0", RTLD_LAZY | RTLD_LOCAL) || dlopen("libwebkit2gtk-4.0.so.37", RTLD_LAZY | RTLD_LOCAL)) line("[ok]", "Web pages: WebKitGTK");
    else line("[--]", "WebKitGTK is not installed. Only apps that show web pages (previews, articles) need it", "Install libwebkit2gtk-4.1-0 (Debian, Ubuntu), webkit2gtk4.1 (Fedora) or webkit2gtk-4.1 (Arch).");
#endif
    printf("\n%s\n", bad ? "Something Scion needs is missing (the lines marked [!!])." : "Scion is ready. [--] lines only matter for what they say.");
    return bad;
}

}   // namespace doctor
