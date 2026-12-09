#import <AppKit/AppKit.h>
#import <FinderSync/FinderSync.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <os/log.h>
#import <pwd.h>
#import <string.h>
#import <unistd.h>

extern int NSExtensionMain(int argc, const char *argv[]);

static os_log_t DNFLog(void) {
    static os_log_t logger;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        logger = os_log_create("com.fengqiao.desktopnewfile.finder", "FinderSync");
    });
    return logger;
}

@interface FinderSync : FIFinderSync
@property(nonatomic, copy) NSArray<NSDictionary *> *fileTypes;
@property(nonatomic, copy) NSSet<NSString *> *enabledTypeIDsCache;
@property(nonatomic, copy) NSDictionary<NSString *, NSData *> *fileTypeIconData;
@property(nonatomic, copy) NSData *rootIconData;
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
        self.rootIconData = [self loadRootIconData];
        [self reloadMenuCache];

        NSURL *rootURL = [NSURL fileURLWithPath:@"/" isDirectory:YES];
        [FIFinderSyncController defaultController].directoryURLs = [NSSet setWithObject:rootURL];
        os_log_info(DNFLog(), "FinderSync initialized, monitoring directoryURLs=%{public}@", [FIFinderSyncController defaultController].directoryURLs);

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

- (void)beginObservingDirectoryAtURL:(NSURL *)url {
    os_log_info(DNFLog(), "beginObservingDirectoryAtURL: %{public}@", url.path);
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

- (NSData *)loadRootIconData {
    NSURL *url = [[NSBundle bundleForClass:self.class] URLForResource:@"MenuIcon" withExtension:@"png"];
    return url ? [NSData dataWithContentsOfURL:url] : nil;
}

- (NSImage *)makeRootIconWithSize:(CGFloat)points {
    if (self.rootIconData) {
        NSImage *img = [[NSImage alloc] initWithData:self.rootIconData];
        if (img) {
            img.size = NSMakeSize(points, points);
            img.template = NO;
            return img;
        }
    }
    return [NSImage imageWithSystemSymbolName:@"doc.badge.plus" accessibilityDescription:@"新建文件"];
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

- (NSMenu *)buildTypeSubmenu {
    NSMenu *submenu = [[NSMenu alloc] initWithTitle:@"新建文件"];

    for (NSDictionary *type in self.fileTypes) {
        NSString *typeID = type[@"id"];
        if (![self.enabledTypeIDsCache containsObject:typeID]) continue;

        NSString *name = type[@"name"] ?: typeID;
        NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:name action:@selector(createFile:) keyEquivalent:@""];
        item.target = self;
        item.representedObject = typeID;
        NSData *iconData = self.fileTypeIconData[typeID];
        if (iconData) {
            NSImage *icon = [[NSImage alloc] initWithData:iconData];
            icon.size = NSMakeSize(16, 16);
            item.image = icon;
        }
        [submenu addItem:item];
    }

    if (submenu.numberOfItems == 0) {
        NSMenuItem *empty = [[NSMenuItem alloc] initWithTitle:@"没有启用的文件类型" action:nil keyEquivalent:@""];
        empty.enabled = NO;
        [submenu addItem:empty];
    }

    return submenu;
}

- (NSMenu *)buildContextMenu {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"桌面右键新建文件工具"];
    NSMenuItem *root = [[NSMenuItem alloc] initWithTitle:@"新建文件" action:nil keyEquivalent:@""];
    root.image = [self makeRootIconWithSize:16.0];
    root.submenu = [self buildTypeSubmenu];
    [menu addItem:root];
    return menu;
}

- (NSString *)toolbarItemName {
    return @"新建文件";
}

- (NSString *)toolbarItemToolTip {
    return @"在当前目录快速新建常用文件";
}

- (NSImage *)toolbarItemImage {
    return [self makeRootIconWithSize:18.0];
}

- (NSMenu *)menuForMenuKind:(FIMenuKind)menuKind {
    os_log_info(DNFLog(), "menuForMenuKind: %ld target=%{public}@", (long)menuKind, [FIFinderSyncController defaultController].targetedURL.path);
    if (menuKind == FIMenuKindToolbarItemMenu) {
        return [self buildTypeSubmenu];
    }
    if (menuKind == FIMenuKindContextualMenuForContainer || menuKind == FIMenuKindContextualMenuForItems) {
        // Finder requires a fresh menu instance for each callback. The expensive
        // settings and icon work is cached, so this only allocates the menu items.
        return [self buildContextMenu];
    }
    return nil;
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

    NSURL *directory = [FIFinderSyncController defaultController].targetedURL;
    if (!directory || !directory.isFileURL) {
        directory = [self desktopURL];
    }

    os_log_info(DNFLog(), "createFile: type=%{public}@ dir=%{public}@", typeID, directory.path);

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
