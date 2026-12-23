/* uia.h — uia.cpp's side of ui.cpp: UI Automation for the app's windows */
#pragma once
#include <windows.h>
#include <stdint.h>
#include <string>
bool mw_uia_object(uint32_t win, HWND h, WPARAM wp, LPARAM lp, LRESULT *r);   /* WM_GETOBJECT: true when it was for UI Automation */
void mw_uia_tree(uint32_t win, HWND h, const std::string &text);              /* UI_AX */
void mw_uia_closed(uint32_t win, HWND h);
void mw_uia_focus(uint32_t win);
void mw_uia_say(const std::string &s);
void mw_ax_request(uint32_t win, uint32_t what, uint64_t id, const std::string *text);   /* ui.cpp: UI_EV_AX to the guest */
