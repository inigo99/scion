/* geocode.m: CLGeocoder against a Nominatim-like server on the loopback interface (a thread of this program). Without
 * SCION_GEOCODER a request ends with "no result" and nothing is sent; with it, the address and reverse lookups make
 * placemarks, an empty answer is "no result", a server error is a network error, and requests start a second apart.
 * Prints GEOCODE OK. */
#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>
#include <arpa/inet.h>
#include <math.h>
#include <netinet/in.h>
#include <pthread.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

#define CHECK(c, ...) do { if (!(c)) { printf("FAIL line %d: %s ", __LINE__, #c); printf("" __VA_ARGS__); printf("\n"); exit(1); } } while (0)

static volatile int requests, saw_ua, saw_format;

static void reply(int c, const char *status, const char *body) {
    char h[256];
    int k = snprintf(h, sizeof h, "HTTP/1.1 %s\r\nContent-Type: application/json\r\nContent-Length: %zu\r\nConnection: close\r\n\r\n", status, strlen(body));
    send(c, h, k, 0); send(c, body, strlen(body), 0);
}
static void *serve(void *arg) {
    int c = (int)(intptr_t)arg;
    char req[4096]; size_t got = 0;
    while (got < sizeof req - 1) {
        ssize_t r = recv(c, req + got, sizeof req - 1 - got, 0);
        if (r <= 0) break;
        got += r; req[got] = 0;
        if (strstr(req, "\r\n\r\n")) break;
    }
    req[got] = 0;
    char path[512] = ""; sscanf(req, "%*s %511s", path);
    requests++;
    if (strcasestr(req, "\r\nUser-Agent: Scion")) saw_ua = 1;
    if (strstr(path, "format=jsonv2") && strstr(path, "addressdetails=1")) saw_format = 1;
    if (!strncmp(path, "/search?", 8) && strstr(path, "q=Plaza")) reply(c, "200 OK",
        "[{\"lat\":\"40.4154\",\"lon\":\"-3.7074\",\"name\":\"Plaza Mayor\",\"display_name\":\"Plaza Mayor, Madrid, Spain\","
        "\"address\":{\"square\":\"Plaza Mayor\",\"suburb\":\"Sol\",\"city\":\"Madrid\",\"state\":\"Comunidad de Madrid\",\"postcode\":\"28012\","
        "\"country\":\"España\",\"country_code\":\"es\"}}]");
    else if (!strncmp(path, "/search?", 8) && strstr(path, "q=Nowhere")) reply(c, "200 OK", "[]");
    else if (!strncmp(path, "/reverse?", 9)) reply(c, "200 OK",
        "{\"lat\":\"41.3874\",\"lon\":\"2.1686\",\"display_name\":\"7, Carrer de Pelai, Barcelona\","
        "\"address\":{\"house_number\":\"7\",\"road\":\"Carrer de Pelai\",\"town\":\"Barcelona\",\"county\":\"Barcelonès\",\"country\":\"España\",\"country_code\":\"es\"}}");
    else reply(c, "500 Internal Server Error", "{}");
    close(c);
    return NULL;
}
static void *server(void *arg) {
    int s = (int)(intptr_t)arg;
    for (;;) { int c = accept(s, NULL, NULL); if (c < 0) continue; pthread_t t; pthread_create(&t, NULL, serve, (void *)(intptr_t)c); pthread_detach(t); }
    return NULL;
}
static void spin(BOOL (^done)(void)) {
    for (int i = 0; i < 400 && !done(); i++) [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
}
/* one request, waited for */
static NSArray *ask(CLGeocoder *g, NSString *addr, CLLocation *loc, NSError **err) {
    __block NSArray *p = nil; __block NSError *e = nil; __block BOOL done = NO;
    CLGeocodeCompletionHandler h = ^(NSArray *placemarks, NSError *error) { p = placemarks; e = error; done = YES; };
    if (addr) [g geocodeAddressString:addr completionHandler:h]; else [g reverseGeocodeLocation:loc completionHandler:h];
    spin(^{ return done; });
    CHECK(done, "the geocoder answers");
    if (err) *err = e;
    return p;
}

int main(void) {
    @autoreleasepool {
        signal(SIGPIPE, SIG_IGN);
        int s = socket(AF_INET, SOCK_STREAM, 0), one = 1;
        setsockopt(s, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
        struct sockaddr_in a = {0}; a.sin_family = AF_INET; a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
        socklen_t l = sizeof a;
        CHECK(bind(s, (struct sockaddr *)&a, sizeof a) == 0 && getsockname(s, (struct sockaddr *)&a, &l) == 0 && listen(s, 16) == 0);
        pthread_t t; pthread_create(&t, NULL, server, (void *)(intptr_t)s);
        CLGeocoder *g = [CLGeocoder new];
        NSError *e;

        /* not asked for: no result, and nothing leaves the program */
        unsetenv("SCION_GEOCODER");
        CHECK(ask(g, @"Plaza Mayor, Madrid", nil, &e) == nil && e.code == kCLErrorGeocodeFoundNoResult, "off by default (%ld)", (long)e.code);
        setenv("SCION_GEOCODER", "off", 1);
        CHECK(ask(g, @"Plaza Mayor, Madrid", nil, &e) == nil && e.code == kCLErrorGeocodeFoundNoResult && requests == 0, "off sends nothing (%d)", requests);
        setenv("SCION_GEOCODER", "ftp://example.com", 1);
        CHECK(ask(g, @"Plaza Mayor, Madrid", nil, &e) == nil && e.code == kCLErrorGeocodeFoundNoResult && requests == 0, "only http(s) servers");

        char url[64]; snprintf(url, sizeof url, "http://127.0.0.1:%d/", ntohs(a.sin_port));   /* a trailing slash is fine */
        setenv("SCION_GEOCODER", url, 1);
        NSDate *start = [NSDate date];

        NSArray *p = ask(g, @"Plaza Mayor, Madrid", nil, &e);
        CLPlacemark *m = p.firstObject;
        CHECK(p.count == 1 && !e, "an address finds a place (%lu, %s)", (unsigned long)p.count, e.description.UTF8String);
        CHECK([m.name isEqualToString:@"Plaza Mayor"] && [m.locality isEqualToString:@"Madrid"] && [m.subLocality isEqualToString:@"Sol"], "name, locality, sublocality");
        CHECK([m.administrativeArea isEqualToString:@"Comunidad de Madrid"] && [m.postalCode isEqualToString:@"28012"], "area and postal code");
        CHECK([m.country isEqualToString:@"España"] && [m.ISOcountryCode isEqualToString:@"ES"], "country and its code in capitals");
        CHECK(fabs(m.location.coordinate.latitude - 40.4154) < 1e-9 && fabs(m.location.coordinate.longitude + 3.7074) < 1e-9, "the coordinates");
        CHECK(saw_ua && saw_format, "an identifying User-Agent, jsonv2 with address details");

        p = ask(g, nil, [[CLLocation alloc] initWithLatitude:41.3874 longitude:2.1686], &e);
        m = p.firstObject;
        CHECK(p.count == 1 && [m.thoroughfare isEqualToString:@"Carrer de Pelai"] && [m.subThoroughfare isEqualToString:@"7"], "a position finds an address");
        CHECK([m.locality isEqualToString:@"Barcelona"] && [m.subAdministrativeArea isEqualToString:@"Barcelonès"] && [m.name isEqualToString:@"Carrer de Pelai 7"], "town, county, name");

        CHECK(ask(g, @"Nowhere", nil, &e) == nil && e.code == kCLErrorGeocodeFoundNoResult, "an empty answer is no result (%ld)", (long)e.code);
        CHECK(ask(g, @"Broken", nil, &e) == nil && e.code == kCLErrorNetwork, "a server error is a network error (%ld)", (long)e.code);
        CHECK(!g.isGeocoding, "idle again");

        /* four requests above: they started a second apart */
        double took = -[start timeIntervalSinceNow];
        CHECK(took >= 2.9, "requests are a second apart (%.1f s for 4)", took);

        /* canceled before the answer */
        __block NSError *ce = nil; __block BOOL done = NO;
        [g geocodeAddressString:@"Plaza Mayor, Madrid" completionHandler:^(NSArray *pl, NSError *er) { ce = er; done = YES; }];
        CHECK(g.isGeocoding, "busy");
        [g cancelGeocode];
        spin(^{ return done; });
        CHECK(ce.code == kCLErrorGeocodeCanceled, "cancelGeocode (%ld)", (long)ce.code);
        printf("GEOCODE OK\n");
    }
    return 0;
}
