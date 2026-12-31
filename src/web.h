/* web.h — web pages (WKWebView) on Linux are shown by WebKitGTK, in a process of its own: `scion --web-view`, web_linux.cpp, with a socket as
 * descriptor 3. The guest's WebKit (appkit/webkit.m) talks to it through UI_WEB; the host only carries the messages.
 * A message is a uint32_t with its length and then its fields, each a uint32_t length and its bytes. The first is what it is and the second the view's
 * number, in decimal, as all the numbers. What there is, and the fields of each, is in web_linux.cpp */
#pragma once
#include <stdint.h>
enum { WEB_OPEN = 0, /* -> 1 there is WebKitGTK, 0 not, -1 not and it is Windows */ WEB_SEND, /* message, bytes -> 1 */ WEB_NEXT /* void **out (UI_FREE) -> bytes of the next message, waits; 0: there is no more */ };
int web_view_main(void);   /* the process that shows them */
int64_t web_op(int op, uint64_t a, uint64_t b);
int64_t cdp_op(int op, uint64_t a, uint64_t b);   /* the same with Edge or Chromium (web_cdp.cpp): Windows, and Linux with no WebKitGTK */
