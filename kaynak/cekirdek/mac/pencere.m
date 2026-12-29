// QEMU'nun Mac penceresi icin kucuk ek:
//  - pencereyi Windows'un oranina kilitlemez, istenen bicime cekilebilir
//  - son boyutu ve yeri hatirlar
//  - ekran olceklenirken degisen parca degil butun goruntu cizilir; yoksa parcalarin kenarinda ince cizgiler kalir
//  - Retina ekranda konuk cozunurlugu pencere boyunda kalir (QEMU 11.2 iki katina cikariyor)
//  - ayar.conf'ta PANO=konuga ya da PANO=disari varsa pano tek yonlu calisir
//  - makine pano istegine 1,5 sn icinde cevap vermezse panoyu bosaltir; yoksa QEMU sonsuza dek bekler, pencere donar
// Derleme: clang -dynamiclib -fobjc-arc -framework AppKit -framework QuartzCore -o pencere.dylib pencere.m pencereler.m
#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#import <spawn.h>
#import <fcntl.h>
#import <stdatomic.h>
// pencereler.m
bool pencereler_acik(void);
void pencereler_kirlendi(void);
void pencereler_kur(void);
static NSDate *bas;
static NSSize (*asil)(id, SEL, NSSize);
static void bos(id s, SEL c, NSSize z) {}
static NSSize oran(id s, SEL c, NSSize z) {
    // Acilistaki gecici 800x600 pencereyi bozmasin; sonra elle secilen cozunurlugun oranina uyulur.
    return -[bas timeIntervalSinceNow] < 120 || pencereler_acik() ? z : asil(s, c, z);
}
static void (*asilPano)(id, SEL, NSPasteboard *, NSString *);
static atomic_int sira, biten;
static void pano(id s, SEL c, NSPasteboard *p, NSString *t) {
    int n = atomic_fetch_add(&sira, 1) + 1;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC / 2), dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        if (atomic_load(&biten) >= n) return;
        // Pano ayri bir surecten degisince QEMU beklemeyi birakir.
        posix_spawn_file_actions_t f; posix_spawn_file_actions_init(&f);
        posix_spawn_file_actions_addopen(&f, 0, "/dev/null", O_RDONLY, 0);
        char *a[] = {"pbcopy", NULL}, *e[] = {NULL}; pid_t k;
        if (!posix_spawn(&k, "/usr/bin/pbcopy", &f, NULL, a, e)) waitpid(k, NULL, 0);
        posix_spawn_file_actions_destroy(&f);
    });
    asilPano(s, c, p, t);
    atomic_store(&biten, n);
}
static void (*asilCiz)(id, SEL, NSRect);
static void ciz(NSView *s, SEL c, NSRect r) {
    pencereler_kirlendi();
    NSSize b = s.bounds.size, g = [s convertRectToBacking:s.bounds].size;
    // Birebir boyutta ek yeri olusmaz, yalniz degisen parca yeter. (Denendi: 2 katta bile iz kaliyor.)
    double k = b.width > 0 ? g.width / b.width : 1, m = b.height > 0 ? g.height / b.height : 1;
    if (fabs(k - 1) < 1e-4 && fabs(m - 1) < 1e-4) asilCiz(s, c, r); else asilCiz(s, c, s.bounds);
}
// QEMU 11.2 Retina ekranda konuk cozunurlugunu 2 katina cikarir, yazilar yari boya iner.
// Cozunurluk bildirilirken olcek 1 gosterilir; boylece 10.2'deki gibi pencere boyu kadar kalir.
static _Thread_local bool bildiriyor;
static void (*asilBildir)(id, SEL);
static void bildir(id s, SEL c) { bildiriyor = true; asilBildir(s, c); bildiriyor = false; }
static CGFloat (*asilOlcek)(id, SEL);
static CGFloat olcek(id s, SEL c) { return bildiriyor ? 1 : asilOlcek(s, c); }
// Gizli pencerenin ekrani yoktur; QEMU yenileme hizini ondan okur.
static NSScreen *(*asilEkran)(id, SEL);
static NSScreen *ekran(id s, SEL c) { return asilEkran(s, c) ?: (bildiriyor ? NSScreen.screens.firstObject : nil); }
static void yerlestir(void) {
    NSArray *a = NSProcessInfo.processInfo.arguments;
    NSUInteger i = [a indexOfObject:@"-name"];
    NSString *ad = [@"QEMU " stringByAppendingString:(i != NSNotFound && i + 1 < a.count) ? a[i + 1] : @"makine"];
    for (NSWindow *w in NSApp.windows) {
        if (![w.contentView isKindOfClass:NSClassFromString(@"QemuCocoaView")] || !(w.styleMask & NSWindowStyleMaskResizable)) continue;
        w.contentMinSize = NSMakeSize(640, 400);
        if (![w setFrameUsingName:ad force:YES]) {
            NSSize e = w.screen.visibleFrame.size;
            [w setContentSize:NSMakeSize(MIN(1440, e.width * 0.9), MIN(810, e.height * 0.9))];
            [w center];
        }
        [w setFrameAutosaveName:ad];
    }
}
// Pano yonu. QEMU degisikligi sayactan anlar ve konugun kopyaladigini declareTypes ile Mac'e bildirir.
static NSInteger (*asilSayac)(id, SEL);
static NSInteger (*asilBildirim)(id, SEL, NSArray *, id);
static NSInteger sabitSayac(id s, SEL c) { return -1; }
static NSInteger sabitBildirim(id s, SEL c, NSArray *t, id sahip) { asilBildirim(s, c, t, sahip); return -1; }
static NSInteger bildirme(id s, SEL c, NSArray *t, id sahip) {
    // Konugun kopyaladigi Mac'e gecmez; baska pencerelerin kopyalamasi etkilenmez.
    if ([sahip isKindOfClass:NSClassFromString(@"QemuCocoaPasteboardTypeOwner")]) return asilSayac(s, @selector(changeCount));
    return asilBildirim(s, c, t, sahip);
}
static void panoYonu(void) {
    NSString *a = [NSString stringWithContentsOfFile:@"ayar.conf" encoding:NSUTF8StringEncoding error:nil];
    NSArray *l = [a componentsSeparatedByString:@"\n"];
    // Isaretler C dizgisi kalmali: uygulama, ekin yonu bilip bilmedigine bunlara bakarak karar verir.
    BOOL konuga = [l containsObject:@("PANO=konuga")], disari = [l containsObject:@("PANO=disari")];
    if (!konuga && !disari) return;
    Class k = object_getClass(NSPasteboard.generalPasteboard);
    Method sayac = class_getInstanceMethod(k, @selector(changeCount)), bildirim = class_getInstanceMethod(k, @selector(declareTypes:owner:));
    asilSayac = (NSInteger (*)(id, SEL))method_getImplementation(sayac);
    asilBildirim = (NSInteger (*)(id, SEL, NSArray *, id))method_getImplementation(bildirim);
    if (konuga) method_setImplementation(bildirim, (IMP)bildirme);
    else { method_setImplementation(sayac, (IMP)sabitSayac); method_setImplementation(bildirim, (IMP)sabitBildirim); }
}
__attribute__((constructor)) static void kur(void) {
    bas = [NSDate date];
    panoYonu();
    method_setImplementation(class_getInstanceMethod(NSWindow.class, @selector(setContentAspectRatio:)), (IMP)bos);
    Method m = class_getInstanceMethod(NSClassFromString(@"QemuCocoaView"), NSSelectorFromString(@"fixAspectRatio:"));
    if (m) asil = (NSSize (*)(id, SEL, NSSize))method_setImplementation(m, (IMP)oran);
    m = class_getInstanceMethod(NSClassFromString(@"QemuCocoaPasteboardTypeOwner"), @selector(pasteboard:provideDataForType:));
    if (m) asilPano = (void (*)(id, SEL, NSPasteboard *, NSString *))method_setImplementation(m, (IMP)pano);
    Class g = NSClassFromString(@"QemuCocoaView");
    m = class_getInstanceMethod(g, @selector(setNeedsDisplayInRect:));
    if (m) {   // yontem NSView'den gelir; yalniz QEMU'nun goruntusune eklenir
        asilCiz = (void (*)(id, SEL, NSRect))method_getImplementation(m);
        class_addMethod(g, @selector(setNeedsDisplayInRect:), (IMP)ciz, method_getTypeEncoding(m));
    }
    m = class_getInstanceMethod(g, NSSelectorFromString(@"updateUIInfoLocked"));
    if (m) {
        asilBildir = (void (*)(id, SEL))method_setImplementation(m, (IMP)bildir);
        asilOlcek = (CGFloat (*)(id, SEL))method_setImplementation(class_getInstanceMethod(NSWindow.class, @selector(backingScaleFactor)), (IMP)olcek);
        asilEkran = (NSScreen *(*)(id, SEL))method_setImplementation(class_getInstanceMethod(NSWindow.class, @selector(screen)), (IMP)ekran);
    }
    [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidFinishLaunchingNotification object:nil queue:nil usingBlock:^(NSNotification *n) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 2), dispatch_get_main_queue(), ^{ yerlestir(); pencereler_kur(); });
    }];
}
