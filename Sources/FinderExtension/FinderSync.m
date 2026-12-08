#import <AppKit/AppKit.h>
#import <FinderSync/FinderSync.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <pwd.h>
#import <string.h>
#import <unistd.h>

extern int NSExtensionMain(int argc, const char *argv[]);

@interface FinderSync : FIFinderSync
@property(nonatomic, copy) NSArray<NSDictionary *> *fileTypes;
@property(nonatomic, copy) NSSet<NSString *> *enabledTypeIDsCache;
@property(nonatomic, copy) NSDictionary<NSString *, NSData *> *fileTypeIconData;
@end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc == 2 && strcmp(argv[1], "--benchmark-menu") == 0) {
            FinderSync *sync = [[FinderSync alloc] init];
            const NSInteger iterations = 200;
            CFAbsoluteTime started = CFAbsoluteTimeGetCurrent();
            for (NSInteger index = 0; index < iterations; index++) {
                @autoreleasepool {
                    [sync menuForMenuKind:FIMenuKindContextualMenuForContainer];
                }
            }
            double averageMilliseconds =
                (CFAbsoluteTimeGetCurrent() - started) * 1000.0 / (double)iterations;
            printf("%.3f\n", averageMilliseconds);
            return 0;
        }
        return NSExtensionMain(argc, argv);
    }
}

@implementation FinderSync

- (instancetype)init {
    self = [super init];
    if (self) {
        self.fileTypes = [self loadFileTypes];
        self.fileTypeIconData = [self loadFileTypeIconData];
        [self reloadMenuCache];
        [FIFinderSyncController defaultController].directoryURLs = [NSSet setWithObject:[self homeURL]];
        [[NSDistributedNotificationCenter defaultCenter]
            addObserver:self
               selector:@selector(settingsDidChange:)
                   name:@"DesktopNewFileSettingsChanged"
                 object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSDistributedNotificationCenter defaultCenter] removeObserver:self];
}

- (NSURL *)homeURL {
    struct passwd *entry = getpwuid(getuid());
    if (entry && entry->pw_dir) {
        return [NSURL fileURLWithPath:[NSString stringWithUTF8String:entry->pw_dir] isDirectory:YES];
    }
    return [NSURL fileURLWithPath:NSHomeDirectory() isDirectory:YES];
}

- (NSURL *)desktopURL {
    return [[self homeURL] URLByAppendingPathComponent:@"Desktop" isDirectory:YES];
}

- (NSArray<NSDictionary *> *)loadFileTypes {
    NSURL *url = [[NSBundle bundleForClass:self.class] URLForResource:@"FileTypes" withExtension:@"json"];
    NSData *data = url ? [NSData dataWithContentsOfURL:url] : nil;
    id value = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    return [value isKindOfClass:NSArray.class] ? value : @[];
}

- (NSDictionary<NSString *, NSData *> *)loadFileTypeIconData {
    NSMutableDictionary<NSString *, NSData *> *icons = [NSMutableDictionary dictionary];
    for (NSDictionary *type in self.fileTypes) {
        NSString *typeID = type[@"id"];
        NSString *extension = type[@"extension"];
        if (!typeID.length || !extension.length) continue;
        UTType *contentType = [UTType typeWithFilenameExtension:extension];
        NSImage *icon = contentType ? [[NSWorkspace sharedWorkspace] iconForContentType:contentType] : nil;
        if (icon) {
            NSRect rect = NSMakeRect(0, 0, 16, 16);
            CGImageRef image = [icon CGImageForProposedRect:&rect context:nil hints:nil];
            if (!image) continue;
            NSBitmapImageRep *representation = [[NSBitmapImageRep alloc] initWithCGImage:image];
            representation.size = NSMakeSize(16, 16);
            NSData *data = [representation representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
            if (data) icons[typeID] = data;
        }
    }
    return icons;
}

- (NSSet<NSString *> *)loadEnabledTypeIDs {
    NSMutableSet<NSString *> *all = [NSMutableSet set];
    for (NSDictionary *type in self.fileTypes) {
        NSString *typeID = type[@"id"];
        if (typeID) [all addObject:typeID];
    }

    NSURL *settingsURL = [[self desktopURL] URLByAppendingPathComponent:@".desktop-new-file-settings.json"];
    NSData *data = [NSData dataWithContentsOfURL:settingsURL];
    NSDictionary *settings = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    NSArray *enabled = [settings[@"enabledTypeIDs"] isKindOfClass:NSArray.class] ? settings[@"enabledTypeIDs"] : nil;
    return enabled ? [NSSet setWithArray:enabled] : all;
}

- (void)settingsDidChange:(NSNotification *)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self reloadMenuCache];
    });
}

- (void)reloadMenuCache {
    self.enabledTypeIDsCache = [self loadEnabledTypeIDs];
}

- (NSMenu *)buildMenu {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"桌面右键新建文件工具"];
    NSMenuItem *root = [[NSMenuItem alloc] initWithTitle:@"新建文件" action:nil keyEquivalent:@""];
    root.image = [NSImage imageWithSystemSymbolName:@"doc.badge.plus" accessibilityDescription:@"新建文件"];
    NSMenu *submenu = [[NSMenu alloc] initWithTitle:@"新建文件"];

    for (NSDictionary *type in self.fileTypes) {
        NSString *typeID = type[@"id"];
        if (![self.enabledTypeIDsCache containsObject:typeID]) continue;

        NSString *name = type[@"name"] ?: typeID;
        NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:name action:@selector(createFile:) keyEquivalent:@""];
        item.target = self;
        item.representedObject = typeID;
        NSData *iconData = self.fileTypeIconData[typeID];
        item.image = iconData ? [[NSImage alloc] initWithData:iconData] : nil;
        [submenu addItem:item];
    }

    if (submenu.numberOfItems == 0) {
        NSMenuItem *empty = [[NSMenuItem alloc] initWithTitle:@"没有启用的文件类型" action:nil keyEquivalent:@""];
        empty.enabled = NO;
        [submenu addItem:empty];
    }

    root.submenu = submenu;
    [menu addItem:root];
    return menu;
}

- (NSMenu *)menuForMenuKind:(FIMenuKind)menuKind {
    if (menuKind != FIMenuKindContextualMenuForContainer && menuKind != FIMenuKindContextualMenuForItems) return nil;
    // Finder requires a fresh menu instance for each callback. The expensive
    // settings and icon work is cached, so this only allocates the menu items.
    return [self buildMenu];
}

- (void)createFile:(NSMenuItem *)sender {
    NSString *typeID = [sender.representedObject isKindOfClass:NSString.class] ? sender.representedObject : nil;
    if (!typeID) {
        for (NSDictionary *type in self.fileTypes) {
            if ([type[@"name"] isEqualToString:sender.title]) {
                typeID = type[@"id"];
                break;
            }
        }
    }
    if (!typeID) return;

    NSURL *directory = [self desktopURL];
    NSURLComponents *components = [[NSURLComponents alloc] init];
    components.scheme = @"desktopnewfile";
    components.host = @"create";
    components.queryItems = @[
        [NSURLQueryItem queryItemWithName:@"type" value:typeID],
        [NSURLQueryItem queryItemWithName:@"directory" value:directory.path]
    ];
    if (components.URL) [[NSWorkspace sharedWorkspace] openURL:components.URL];
}

@end
