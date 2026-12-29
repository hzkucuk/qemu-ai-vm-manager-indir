// Windows programlarini ayri Mac pencerelerinde gosterir.
//
// Windows'taki yardimci (cekirdek/src/pencereler/pencereler.cs) acik pencerelerin yerini, sirasini ve adini bildirir.
// Her biri icin cercevesiz bir Mac penceresi acilir; icinde makine ekraninin o parcasi gorunur. Makinenin ekrani
// Mac ekraninin kullanilabilir alaniyla ust uste durur: bir nokta iki tarafta da ayni yerdedir. Bu yuzden tasima ve
// boyutlandirmayi Windows yapar, pencere bir kare geri kalsa da goruntu kaymaz.
//
// Satirlar (UTF-8). Windows -> Mac: "P no x y en boy kose tur ad", liste bitince "S"; "K" guvenli ekran (kilit, yonetici
// onayi), "C" yasiyorum. Mac -> Windows: "basla", "dur", "on no" (one getir), "c" yasiyorum.
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <sys/socket.h>
#import <sys/un.h>
#import <sys/stat.h>

#define SOKET "pencereler.sock"
#define EN_COK 256
enum { TUR_PENCERE, TUR_ACILIR, TUR_CUBUK };

typedef struct { long no; int x, y, w, h, kose, tur; } Yer;

@interface SPGoruntu : NSView
@end
@interface SPPencere : NSWindow
@property Yer yer;
@property (strong) CALayer *imlec;
@end

static NSView *ana;                 // QEMU'nun goruntusu
static bool acik;                   // ayri pencereler gosteriliyor
static bool istenen;                // kullanici boyle istiyor; yardimci baglaninca kendiliginden acilir
static NSRect eskiYer;
static NSString *eskiAd;
static NSMutableDictionary<NSNumber *, SPPencere *> *pencereler;
static NSArray<NSNumber *> *sira;   // onden arkaya
static int kanal = -1;              // yalniz ana is parcaciginda
static double sonSes;
static bool dugmeBasili;

static id al(NSString *ad) { return [ana valueForKey:ad]; }
static bool tutuk(void) { return [al(@"isMouseGrabbed") boolValue]; }
static void cagir(const char *ad) { ((void (*)(id, SEL))objc_msgSend)(ana, sel_registerName(ad)); }
static double simdi(void) { return NSProcessInfo.processInfo.systemUptime; }
static NSScreen *ekran(void) { return ana.window.screen ?: NSScreen.screens.firstObject; }
bool pencereler_acik(void) { return acik; }

static void yolla(NSString *s) {
    if (kanal < 0) return;
    const char *u = [s stringByAppendingString:@"\n"].UTF8String;
    // Tikanan makine pencereyi dondurmasin.
    send(kanal, u, strlen(u), MSG_DONTWAIT);
}

// ---- Yerler ----

static NSRect alan(void) { return ekran().visibleFrame; }
static NSSize konuk(void) { return ana.bounds.size; }
static double kat(void) {
    NSSize k = konuk(), a = alan().size;
    return k.width > 0 && k.height > 0 ? MIN(a.width / k.width, a.height / k.height) : 1;
}
static NSRect macYeri(Yer y) {
    NSRect a = alan(); double k = kat();
    return NSMakeRect(a.origin.x + y.x * k, NSMaxY(a) - (y.y + y.h) * k, y.w * k, y.h * k);
}

static void imlecKoy(SPPencere *p) {
    CALayer *k = al(@"cursorLayer");
    double o = kat(); Yer y = p.yer;
    p.imlec.contents = k.contents;
    p.imlec.bounds = CGRectMake(0, 0, k.bounds.size.width * o, k.bounds.size.height * o);
    p.imlec.position = CGPointMake(([al(@"mouseX") intValue] - y.x) * o, (y.h - ([al(@"mouseY") intValue] - y.y)) * o);
    p.imlec.hidden = ![al(@"mouseOn") boolValue];
}

static void parcaKoy(SPPencere *p) {
    NSSize k = konuk(); Yer y = p.yer;
    if (k.width < 1 || k.height < 1) return;
    CALayer *l = p.contentView.layer;
    l.contents = ana.layer.contents;
    l.contentsRect = CGRectMake(y.x / k.width, 1 - (y.y + y.h) / k.height, y.w / k.width, y.h / k.height);
    l.magnificationFilter = ana.layer.magnificationFilter;
    l.minificationFilter = ana.layer.minificationFilter;
}

static void hepsi(void (^is)(SPPencere *)) {
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    for (NSNumber *n in pencereler) is(pencereler[n]);
    [CATransaction commit];
}

// ---- Fare ----

static bool ustunde(void) {
    NSInteger n = [NSWindow windowNumberAtPoint:NSEvent.mouseLocation belowWindowWithWindowNumber:0];
    for (NSNumber *k in pencereler) if (pencereler[k].windowNumber == n) return true;
    return false;
}

static void birak(void) { if (tutuk() && !dugmeBasili && !ustunde()) cagir("ungrabMouse"); }

@implementation SPGoruntu
- (BOOL)isOpaque { return NO; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    for (NSTrackingArea *t in self.trackingAreas) [self removeTrackingArea:t];
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect options:NSTrackingActiveInActiveApp | NSTrackingMouseEnteredAndExited | NSTrackingMouseMoved | NSTrackingInVisibleRect owner:self userInfo:nil]];
}
// Olayi makine ekranindaki yerine cevirip QEMU'nun goruntusune verir.
- (void)ilet:(NSEvent *)e yontem:(SEL)s {
    if (!tutuk()) cagir("grabMouse");
    NSPoint m = [self.window convertPointToScreen:e.locationInWindow];
    NSRect a = alan(); NSSize k = konuk(), g = ana.frame.size; double o = kat();
    double d = k.height / g.height;
    double x = MIN(MAX((m.x - a.origin.x) / o, 0), k.width - 1), y = MIN(MAX((NSMaxY(a) - m.y) / o, 0), k.height - 1);
    NSEvent *y2 = [NSEvent mouseEventWithType:e.type location:NSMakePoint(x / d, (k.height - y) / d) modifierFlags:e.modifierFlags timestamp:e.timestamp windowNumber:ana.window.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1];
    if (y2) ((void (*)(id, SEL, NSEvent *))objc_msgSend)(ana, s, y2);
}
- (void)mouseEntered:(NSEvent *)e { if (!tutuk()) cagir("grabMouse"); }
- (void)mouseExited:(NSEvent *)e { birak(); }
- (void)mouseMoved:(NSEvent *)e { [self ilet:e yontem:_cmd]; }
- (void)mouseDragged:(NSEvent *)e { [self ilet:e yontem:_cmd]; }
- (void)rightMouseDragged:(NSEvent *)e { [self ilet:e yontem:_cmd]; }
- (void)otherMouseDragged:(NSEvent *)e { [self ilet:e yontem:_cmd]; }
- (void)bas:(NSEvent *)e yontem:(SEL)s { dugmeBasili = true; [self ilet:e yontem:s]; }
- (void)kaldir:(NSEvent *)e yontem:(SEL)s { [self ilet:e yontem:s]; dugmeBasili = NSEvent.pressedMouseButtons != 0; birak(); }
- (void)mouseDown:(NSEvent *)e { [self bas:e yontem:_cmd]; }
- (void)rightMouseDown:(NSEvent *)e { [self bas:e yontem:_cmd]; }
- (void)otherMouseDown:(NSEvent *)e { [self bas:e yontem:_cmd]; }
- (void)mouseUp:(NSEvent *)e { [self kaldir:e yontem:_cmd]; }
- (void)rightMouseUp:(NSEvent *)e { [self kaldir:e yontem:_cmd]; }
- (void)otherMouseUp:(NSEvent *)e { [self kaldir:e yontem:_cmd]; }
@end

// ---- Pencereler ----

@implementation SPPencere
- (BOOL)canBecomeKeyWindow { return self.yer.tur == TUR_PENCERE; }
- (BOOL)canBecomeMainWindow { return self.yer.tur == TUR_PENCERE; }
- (NSRect)constrainFrameRect:(NSRect)r toScreen:(NSScreen *)e { return r; }
- (void)becomeKeyWindow {
    [super becomeKeyWindow];
    // Tiklamayla one geldiyse Windows bunu tiklamadan anlar; yeniden one getirmek acik menuyu kapatir.
    NSEventType t = NSApp.currentEvent.type;
    if (acik && t != NSEventTypeLeftMouseDown && t != NSEventTypeRightMouseDown && t != NSEventTypeOtherMouseDown) yolla([NSString stringWithFormat:@"on %ld", self.yer.no]);
}
@end

static SPPencere *yeniPencere(Yer y) {
    SPPencere *p = [[SPPencere alloc] initWithContentRect:macYeri(y) styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    p.yer = y;
    p.releasedWhenClosed = NO; p.hidesOnDeactivate = NO;
    p.opaque = NO; p.backgroundColor = NSColor.clearColor;
    p.animationBehavior = NSWindowAnimationBehaviorNone;
    p.acceptsMouseMovedEvents = YES;
    p.collectionBehavior = y.tur == TUR_PENCERE ? NSWindowCollectionBehaviorManaged | NSWindowCollectionBehaviorParticipatesInCycle | NSWindowCollectionBehaviorFullScreenNone
                                                : NSWindowCollectionBehaviorTransient | NSWindowCollectionBehaviorIgnoresCycle | NSWindowCollectionBehaviorFullScreenNone;
    SPGoruntu *g = [[SPGoruntu alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)];
    g.wantsLayer = YES;
    g.layerContentsRedrawPolicy = NSViewLayerContentsRedrawNever;
    g.layer.contentsGravity = kCAGravityResize; g.layer.masksToBounds = YES;
    p.contentView = g;
    p.imlec = [CALayer layer]; p.imlec.anchorPoint = CGPointMake(0, 1);
    [g.layer addSublayer:p.imlec];
    return p;
}

static void sirala(NSArray<NSNumber *> *yeni) {
    NSMutableArray *simdiki = [NSMutableArray array];
    for (NSWindow *w in NSApp.orderedWindows) if ([w isKindOfClass:SPPencere.class] && w.visible) [simdiki addObject:@(((SPPencere *)w).yer.no)];
    if ([simdiki isEqual:yeni] || !yeni.count) return;
    SPPencere *ilk = pencereler[yeni[0]];
    // Mac'te baska program ondeyse Windows'ta acilan pencere onun onune atlamaz.
    if (NSApp.active || !ilk.visible) [ilk orderFront:nil];
    NSInteger ust = ilk.windowNumber;
    for (NSUInteger i = 1; i < yeni.count; i++) {
        SPPencere *p = pencereler[yeni[i]];
        [p orderWindow:NSWindowBelow relativeTo:ust];
        ust = p.windowNumber;
    }
}

static void goster(const Yer *l, NSArray<NSString *> *adlar, NSUInteger adet) {
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    NSMutableArray *yeni = [NSMutableArray array];
    for (NSUInteger i = 0; i < adet; i++) {
        NSNumber *n = @(l[i].no);
        if ([yeni containsObject:n]) continue;
        [yeni addObject:n];
        SPPencere *p = pencereler[n];
        if (p && p.yer.tur != l[i].tur) { [p orderOut:nil]; [pencereler removeObjectForKey:n]; p = nil; }
        if (!p) pencereler[n] = p = yeniPencere(l[i]);
        p.yer = l[i];
        NSRect r = macYeri(l[i]);
        bool boy = !NSEqualSizes(r.size, p.frame.size);
        if (!NSEqualRects(r, p.frame)) [p setFrame:r display:NO];
        if (![p.title isEqual:adlar[i]]) p.title = adlar[i];
        p.contentView.layer.cornerRadius = l[i].kose * kat();
        // Ipucu ve Baslat'in arama satiri gibi kucuk parcalar golgesiz.
        p.hasShadow = l[i].tur == TUR_PENCERE || (l[i].tur == TUR_ACILIR && l[i].kose >= 8);
        parcaKoy(p); imlecKoy(p);
        if (boy) [p invalidateShadow];
    }
    for (NSNumber *n in pencereler.allKeys) if (![yeni containsObject:n]) { [pencereler[n] orderOut:nil]; [pencereler removeObjectForKey:n]; }
    [CATransaction commit];
    sira = yeni;
    sirala(yeni);
    // One gecen program Mac'te de etkin pencere olsun: kisayollar ve pencere degistirme onu izler.
    if (NSApp.active) for (NSNumber *n in yeni) {
        SPPencere *p = pencereler[n];
        if (p.yer.tur != TUR_PENCERE) continue;
        if (!p.keyWindow && !dugmeBasili) { acik = false; [p makeKeyWindow]; acik = true; }
        break;
    }
}

// ---- Acma, kapama ----

static void yerles(void) {
    // Makinenin ekrani bu boyuta uyar; pencere gizli olsa da QEMU boyutu buradan bildirir.
    NSRect a = alan();
    if (!NSEqualSizes(ana.frame.size, a.size)) [ana.window setFrame:[ana.window frameRectForContentRect:a] display:NO];
}

static NSString *anahtar(void) { return [@"AyriPencereler " stringByAppendingString:ana.window.frameAutosaveName.length ? ana.window.frameAutosaveName : (eskiAd ?: @"")]; }

static void ac(void) {
    if (acik || kanal < 0 || !ana || (ana.window.styleMask & NSWindowStyleMaskFullScreen)) return;
    NSWindow *w = ana.window;
    eskiYer = w.frame; eskiAd = w.frameAutosaveName;
    [w setFrameAutosaveName:@""];
    acik = true;
    yolla(@"basla");
}

static void kapat(void) {
    if (!acik) return;
    acik = false; dugmeBasili = false;
    yolla(@"dur");
    for (NSNumber *n in pencereler) [pencereler[n] orderOut:nil];
    [pencereler removeAllObjects]; sira = nil;
    if (tutuk()) cagir("ungrabMouse");
    NSWindow *w = ana.window;
    [w setFrame:eskiYer display:YES];
    if (eskiAd.length) [w setFrameAutosaveName:eskiAd];
    if (NSApp.active) [w makeKeyAndOrderFront:nil]; else [w orderFront:nil];
}

// Ilk liste gelince: once pencereler cikar, sonra tek pencere gizlenir.
static void liste(NSData *d, NSArray *adlar) {
    sonSes = simdi();
    if (!acik) return;
    bool ilk = ana.window.visible;
    goster(d.bytes, adlar, d.length / sizeof(Yer));
    if (ilk) { [ana.window orderOut:nil]; yerles(); }
}

static void guvenli(void) {
    NSSize k = konuk();
    Yer y = { -1, 0, 0, (int)k.width, (int)k.height, 0, TUR_PENCERE };
    liste([NSData dataWithBytes:&y length:sizeof y], @[ana.window.title]);
}

@interface SPKomut : NSObject <NSMenuItemValidation>
@end
@implementation SPKomut
- (void)degistir:(id)s {
    if (acik) { istenen = false; kapat(); }
    else if (kanal < 0) {
        NSAlert *a = [NSAlert new];
        a.messageText = @"Windows'taki yardımcı çalışmıyor";
        a.informativeText = @"QEMU AI VM Manager'da makinenin ayarlarından \"Programlar ayrı pencerede\" anahtarını aç ve oradaki satırı Windows'ta bir kez çalıştır.";
        [a runModal];
        return;
    } else { istenen = true; ac(); }
    [NSUserDefaults.standardUserDefaults setBool:istenen forKey:anahtar()];
}
- (BOOL)validateMenuItem:(NSMenuItem *)m { m.state = acik; return YES; }
@end
static SPKomut *komut;
static NSMenuItem *oge(void) {
    NSMenuItem *m = [[NSMenuItem alloc] initWithTitle:@"Programları Ayrı Pencerelerde Göster" action:@selector(degistir:) keyEquivalent:@""];
    m.target = komut;
    return m;
}
static NSMenu *dockMenusu(id s, SEL c, NSApplication *a) { NSMenu *m = [NSMenu new]; [m addItem:oge()]; return m; }

// ---- Kanal ----

static void satir(const char *s, NSMutableData *d, NSMutableArray *adlar) {
    if (s[0] == 'P') {
        Yer y; int n = 0;
        if (sscanf(s, "P %ld %d %d %d %d %d %d %n", &y.no, &y.x, &y.y, &y.w, &y.h, &y.kose, &y.tur, &n) != 7 || !n) return;
        // Makineye guvenilmez: degerler sinirlanir.
        if (adlar.count >= EN_COK || y.no <= 0 || y.w < 1 || y.h < 1 || y.w > 16384 || y.h > 16384 || abs(y.x) > 32768 || abs(y.y) > 32768 || y.kose < 0 || y.kose > 32 || y.tur < 0 || y.tur > TUR_CUBUK) return;
        NSString *ad = [NSString stringWithUTF8String:s + n] ?: @"";
        [d appendBytes:&y length:sizeof y];
        [adlar addObject:ad.length > 200 ? [ad substringToIndex:200] : ad];
    } else if (s[0] == 'S') {
        NSData *k = [d copy]; NSArray *a = [adlar copy];
        d.length = 0; [adlar removeAllObjects];
        dispatch_async(dispatch_get_main_queue(), ^{ liste(k, a); });
    } else if (s[0] == 'K') dispatch_async(dispatch_get_main_queue(), ^{ guvenli(); });
    else if (s[0] == 'C') dispatch_async(dispatch_get_main_queue(), ^{ sonSes = simdi(); });
}

static void oku(int f) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (kanal >= 0) shutdown(kanal, SHUT_RDWR);
        kanal = f; sonSes = simdi();
        if (acik) yolla(@"basla"); else if (istenen) ac();
    });
    FILE *g = fdopen(dup(f), "r");
    static const size_t SINIR = 4096;
    char *b = malloc(SINIR);
    NSMutableData *d = [NSMutableData data]; NSMutableArray *adlar = [NSMutableArray array];
    while (g && fgets(b, SINIR, g)) @autoreleasepool { b[strcspn(b, "\r\n")] = 0; satir(b, d, adlar); }
    free(b); if (g) fclose(g);
    dispatch_async(dispatch_get_main_queue(), ^{ if (kanal == f) kanal = -1; close(f); });
}

static void dinle(void) {
    struct sockaddr_un a = { .sun_family = AF_UNIX, .sun_path = SOKET };
    int s = socket(AF_UNIX, SOCK_STREAM, 0);
    if (s < 0) return;
    fcntl(s, F_SETFD, FD_CLOEXEC);
    unlink(SOKET);
    mode_t m = umask(0177);
    int h = bind(s, (struct sockaddr *)&a, sizeof a);
    umask(m);
    if (h || listen(s, 4)) { close(s); return; }
    [NSThread detachNewThreadWithBlock:^{
        for (;;) {
            int f = accept(s, NULL, NULL);
            if (f < 0) { if (errno == EINTR || errno == ECONNABORTED) continue; return; }
            int bir = 1; setsockopt(f, SOL_SOCKET, SO_NOSIGPIPE, &bir, sizeof bir); fcntl(f, F_SETFD, FD_CLOEXEC);
            [NSThread detachNewThreadWithBlock:^{ oku(f); }];
        }
    }];
}

// ---- QEMU'ya baglanma ----

static void (*asilGuncelle)(id, SEL);
static void guncelle(id s, SEL c) { asilGuncelle(s, c); if (acik) hepsi(^(SPPencere *p) { p.contentView.layer.contents = ana.layer.contents; }); }
static void (*asilFare)(id, SEL, int, int, bool);
static void fare(id s, SEL c, int x, int y, bool a) { asilFare(s, c, x, y, a); if (acik) hepsi(^(SPPencere *p) { imlecKoy(p); }); }
static void (*asilImlec)(id, SEL, void *);
static void imlec(id s, SEL c, void *i) { asilImlec(s, c, i); if (acik) hepsi(^(SPPencere *p) { imlecKoy(p); }); }

// Gizli pencere kendiliginden cizilmez; yazilimla cizilen goruntu burada tazelenir.
void pencereler_kirlendi(void) {
    static bool bekliyor;
    if (!acik || ana.window.visible || bekliyor) return;
    bekliyor = true;
    dispatch_async(dispatch_get_main_queue(), ^{ bekliyor = false; if (acik) cagir("updateLayer"); });
}

static IMP degistir(NSString *ad, IMP yeni) {
    Method m = class_getInstanceMethod(NSClassFromString(@"QemuCocoaView"), NSSelectorFromString(ad));
    return m ? method_setImplementation(m, yeni) : NULL;
}

// `yerlestir`den sonra cagrilir.
void pencereler_kur(void) {
    NSArray *a = NSProcessInfo.processInfo.arguments;
    NSUInteger i = [a indexOfObjectPassingTest:^BOOL(NSString *s, NSUInteger k, BOOL *d) { return [s containsString:@"--pencereler"]; }];
    if (i == NSNotFound) return;
    for (NSWindow *w in NSApp.windows) if ([w.contentView isKindOfClass:NSClassFromString(@"QemuCocoaView")]) ana = w.contentView;
    if (!ana) return;
    pencereler = [NSMutableDictionary dictionary];
    komut = [SPKomut new];
    asilGuncelle = (void (*)(id, SEL))degistir(@"updateLayer", (IMP)guncelle);
    asilFare = (void (*)(id, SEL, int, int, bool))degistir(@"setMouseX:y:on:", (IMP)fare);
    asilImlec = (void (*)(id, SEL, void *))degistir(@"setCursor:", (IMP)imlec);
    if (!asilGuncelle || !asilFare || !asilImlec) return;
    istenen = [NSUserDefaults.standardUserDefaults boolForKey:anahtar()];

    NSMenu *g = nil;
    for (NSMenuItem *m in NSApp.mainMenu.itemArray) if ([m.submenu.title isEqual:@"View"]) g = m.submenu;
    if (g) { [g addItem:NSMenuItem.separatorItem]; [g addItem:oge()]; }
    class_addMethod([NSApp.delegate class], @selector(applicationDockMenu:), (IMP)dockMenusu, "@@:@");

    NSNotificationCenter *m = NSNotificationCenter.defaultCenter;
    [m addObserverForName:NSApplicationDidResignActiveNotification object:nil queue:nil usingBlock:^(NSNotification *n) {
        if (!acik) return;
        dugmeBasili = false;
        if (tutuk()) cagir("ungrabMouse");
        cagir("raiseAllKeys");
    }];
    [m addObserverForName:NSApplicationDidChangeScreenParametersNotification object:nil queue:nil usingBlock:^(NSNotification *n) { if (acik && !ana.window.visible) yerles(); }];
    [NSTimer scheduledTimerWithTimeInterval:2 repeats:YES block:^(NSTimer *t) {
        yolla(@"c");
        // Makine kapaniyor ya da yeniden basliyor: yardimci susunca butun ekran geri gelir. Duraklatilan makinede de boyledir.
        if (acik && simdi() - sonSes > 8) kapat();
        else if (!acik && istenen && kanal >= 0 && simdi() - sonSes < 3) ac();
    }];
    dinle();
}
