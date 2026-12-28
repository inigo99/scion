// A preference is on disk soon after it is set, not only when the program ends well.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <unistd.h>
int main(void) {
    @autoreleasepool {
        NSUserDefaults *d = [NSUserDefaults standardUserDefaults]; NSString *v = [[NSUUID UUID] UUIDString]; BOOL kept = NO;
        [d setObject:v forKey:@"kept"];
        NSString *dir = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Preferences"];
        for (int i = 0; i < 50 && !kept; i++) {
            usleep(100000);
            for (NSString *f in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:dir error:nil])
                if ([f containsString:@"defaults_kept"] && [[NSDictionary dictionaryWithContentsOfFile:[dir stringByAppendingPathComponent:f]][@"kept"] isEqual:v]) kept = YES;
        }
        puts(kept ? "KEPT" : "LOST");
        return !kept;
    }
}
