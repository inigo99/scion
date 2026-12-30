/* NSFileManager with links, copies and what is already there: nothing outside what is asked for is touched. Prints "FILEMANAGER OK" */
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/statvfs.h>
#include <sys/time.h>
#include <unistd.h>
#define OK(...) do { if (!(__VA_ARGS__)) { printf("FAILED line %d: %s\n", __LINE__, #__VA_ARGS__); return 1; } } while (0)
int main(void) { @autoreleasepool {
    NSFileManager *f = NSFileManager.defaultManager; NSError *e = nil; NSString *d = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"scion-fm-%d", getpid()]];
    char to[10] = {0}; NSString *(^at)(NSString *) = ^(NSString *n) { return [d stringByAppendingPathComponent:n]; };
    [f removeItemAtPath:d error:NULL]; OK([f createDirectoryAtPath:at(@"real/in") withIntermediateDirectories:YES attributes:nil error:&e]); OK([@"x" writeToFile:at(@"real/keep") atomically:YES encoding:NSUTF8StringEncoding error:&e]);
    struct stat l; if (!symlink("real", at(@"link").fileSystemRepresentation) && !lstat(at(@"link").fileSystemRepresentation, &l)) {   /* (Windows may not let a program make one, and Wine says it did) */
        OK([[f attributesOfItemAtPath:at(@"link") error:&e][NSFileType] isEqual:NSFileTypeSymbolicLink]);
        OK([f copyItemAtPath:at(@"link") toPath:at(@"link2") error:&e] && !strcmp((readlink(at(@"link2").fileSystemRepresentation, to, 9), to), "real"));
        OK([f removeItemAtPath:at(@"link") error:&e] && [f removeItemAtPath:at(@"link2") error:&e]); OK([f fileExistsAtPath:at(@"real/keep")] && ![f fileExistsAtPath:at(@"link")]);   // the link goes, what it leads to stays
        OK(!symlink("nowhere", at(@"real/lost").fileSystemRepresentation) && [f removeItemAtPath:at(@"real/lost") error:&e]);
    }
    // a copy keeps the time and, where there are such things, the permissions
    OK([f setAttributes:@{NSFileModificationDate: [NSDate dateWithTimeIntervalSince1970:1000000000], NSFilePosixPermissions: @0755} ofItemAtPath:at(@"real/keep") error:&e]);
    NSNumber *mode = [f attributesOfItemAtPath:at(@"real/keep") error:&e][NSFilePosixPermissions]; OK([f copyItemAtPath:at(@"real") toPath:at(@"copy") error:&e]); NSDictionary *a = [f attributesOfItemAtPath:at(@"copy/keep") error:&e];
    OK([a[NSFileModificationDate] timeIntervalSince1970] == 1000000000 && [a[NSFilePosixPermissions] isEqual:mode] && [f fileExistsAtPath:at(@"copy/in")]);
    // what is there is not replaced, and the error says so
    OK([@"mine" writeToFile:at(@"there") atomically:YES encoding:NSUTF8StringEncoding error:&e]); OK(![f copyItemAtPath:at(@"real/keep") toPath:at(@"there") error:&e] && [e.domain isEqual:NSCocoaErrorDomain] && e.code == NSFileWriteFileExistsError);
    OK(![f moveItemAtPath:at(@"real/keep") toPath:at(@"there") error:&e] && e.code == NSFileWriteFileExistsError && [[NSString stringWithContentsOfFile:at(@"there") encoding:NSUTF8StringEncoding error:&e] isEqual:@"mine"]);
    OK([f moveItemAtPath:at(@"there") toPath:at(@"THERE") error:&e] && [f fileExistsAtPath:at(@"THERE")]);
    OK(![f removeItemAtPath:at(@"no") error:&e] && e.code == NSFileNoSuchFileError); OK(![f attributesOfItemAtPath:at(@"no") error:&e] && e.code == NSFileReadNoSuchFileError);
    struct timeval t[2] = {{1100000000, 0}, {1200000000, 0}}; struct stat s; OK(!utimes(at(@"THERE").fileSystemRepresentation, t) && !stat(at(@"THERE").fileSystemRepresentation, &s) && s.st_mtime == 1200000000);
    struct statvfs v; OK(!statvfs(d.fileSystemRepresentation, &v) && v.f_blocks && v.f_bavail <= v.f_blocks);
    OK([f removeItemAtPath:d error:&e] && ![f fileExistsAtPath:d]); puts("FILEMANAGER OK"); return 0;
} }
