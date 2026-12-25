// Loaded into every Wine process by start_wine in lib/common.sh.
//
// A window that already fills the screen keeps its frame when the green button
// takes it to full screen. Wine then misses that the title bar is gone and
// shrinks the window to its old content, which leaves a black strip at the top.
// Reporting the frame as soon as macOS is done keeps the full height.
#import <Foundation/Foundation.h>

// Most Wine processes have no window, so AppKit is not linked.
@interface NSObject (WineWindow)
- (void)windowDidResize:(NSNotification *)notification;
@end

__attribute__((constructor)) static void reportFullScreenFrames(void) {
  @autoreleasepool {
    [NSNotificationCenter.defaultCenter addObserverForName:@"NSWindowDidEnterFullScreenNotification"
                                                    object:nil
                                                     queue:nil
                                                usingBlock:^(NSNotification *notification) {
      NSObject *window = notification.object;
      if (![window isKindOfClass:NSClassFromString(@"WineWindow")]) return;
      if ([window respondsToSelector:@selector(windowDidResize:)]) [window windowDidResize:notification];
    }];
  }
}
