// Mac'e takılı USB aygıtını QEMU'nun usb-redir aygıtına aktarır (macOS 27).
//
// Aygıtı uygulamaya kullanıcı verir: menü çubuğundaki "Virtual Machine Accessories" simgesinden. Bu parça verilenleri
// listeler, seçileni açar ve soketten usbredir 0.7 konuşur. Eşzamanlı (isochronous) uçlar aktarılmaz.
#import <AccessoryAccess/AccessoryAccess.h>
#import <Foundation/Foundation.h>
#import <IOKit/usb/IOUSBLib.h>
#import <IOUSBHost/IOUSBHost.h>
#include <dlfcn.h>
#include <poll.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>

enum { MERHABA, BAGLAN, KOPAR, SIFIRLA, ARAYUZ, UCLAR, KUR, KURULU, KUR_CEVAP, SECIM, SECILI, SECIM_CEVAP,
       ISO_BASLA, ISO_DUR, ISO_DURUM, KESME_BASLA, KESME_DUR, KESME_DURUM, VAZGEC = 21, DENETIM = 100, TOPLU, ISO, KESME };
enum { TAMAM, IPTAL, GECERSIZ, BOZUK, TAKILDI, GECIKTI, TASTI };
// Sürüm alanı, uç boyları, 64 bit numara, 32 bit uzunluk.
static const uint32_t YETENEK = 1 << 1 | 1 << 4 | 1 << 5 | 1 << 6, GEREKEN = 1 << 5 | 1 << 6;
static const uint32_t EN_COK = 64 << 20;
static const int KESME_SIRASI = 4;

static uint16_t d16(const uint8_t *b) { return b[0] | b[1] << 8; }
static uint32_t d32(const uint8_t *b) { return d16(b) | (uint32_t)d16(b + 2) << 16; }
static int yer(int uc) { return (uc & 0x80) >> 3 | (uc & 15); }

static uint8_t durum(IOReturn s) {
    switch (s) {
        case kIOReturnSuccess: case kIOReturnUnderrun: return TAMAM;
        case kIOReturnAborted: return IPTAL;
        case kIOUSBPipeStalled: return TAKILDI;
        case kIOReturnTimeout: case kIOUSBTransactionTimeout: return GECIKTI;
        case kIOReturnOverrun: return TASTI;
        case kIOReturnBadArgument: case kIOReturnUnsupported: return GECERSIZ;
        default: return BOZUK;
    }
}

static BOOL oku(int fd, void *v, size_t n) {
    for (uint8_t *p = v; n;) {
        ssize_t k = read(fd, p, n);
        if (k < 0 && errno == EINTR) continue;
        if (k <= 0) return NO;
        p += k, n -= k;
    }
    return YES;
}

@class SPUsbAygit;
/// Kaydı listeden düşürür.
static void kaldir(SPUsbAygit *y);

/// Yanıt bekleyen toplu aktarım.
@interface SPUsbIstek : NSObject {
@public
    uint64_t id; int uc; uint32_t akis; NSMutableData *veri; BOOL vazgecildi;
}
@end
@implementation SPUsbIstek
@end

@interface SPUsbAygit : NSObject {
@public
    AAUSBAccessory *aygit;
    NSString *ad, *makine, *sorun;
    NSData *tanim;
    int fd, dinle;
    /// `tazele`: aygıt sıfırlanıyor; kopması ve yeniden gelmesi beklenir.
    BOOL bitti, tazele;
}
@end

@implementation SPUsbAygit {
    IOUSBHostDevice *ac;
    NSMutableArray<IOUSBHostInterface *> *arayuzler;
    NSMutableDictionary<NSNumber *, IOUSBHostPipe *> *borular;
    NSMutableDictionary<NSNumber *, SPUsbIstek *> *bekleyen;
    /// Kesme uçlarının dinlenme sırası: değişince eski istekler yenilenmez.
    NSMutableDictionary<NSNumber *, NSNumber *> *dinlenen;
    NSLock *yaz;
    int sira;
    /// Aygıt isteklere yanıt vermiyor; son toplu aktarımdan yarıda vazgeçildi. İkisi de gerçek sıfırlama ister.
    BOOL suskun, kesik;
}

// ---- Gönderme ----

- (void)yolla:(uint32_t)tur no:(uint64_t)id bas:(const void *)bas boy:(size_t)n veri:(const void *)veri boy:(size_t)m {
    NSMutableData *d = [NSMutableData dataWithCapacity:16 + n + m];
    uint32_t boy = (uint32_t)(n + m);
    [d appendBytes:&tur length:4]; [d appendBytes:&boy length:4]; [d appendBytes:&id length:8];
    if (n) [d appendBytes:bas length:n];
    if (m) [d appendBytes:veri length:m];
    [yaz lock];
    const uint8_t *p = d.bytes;
    for (size_t k = d.length; k && fd >= 0;) {
        ssize_t y = write(fd, p, k);
        if (y < 0 && errno == EINTR) continue;
        if (y <= 0) { shutdown(fd, SHUT_RDWR); break; }
        p += y, k -= y;
    }
    [yaz unlock];
}
- (void)yolla:(uint32_t)tur no:(uint64_t)id bas:(const void *)bas boy:(size_t)n { [self yolla:tur no:id bas:bas boy:n veri:NULL boy:0]; }

- (void)toplu:(SPUsbIstek *)i durum:(uint8_t)s boy:(NSUInteger)n {
    BOOL giris = i->uc & 0x80;
    uint8_t b[10] = {i->uc, s, n, n >> 8, i->akis, i->akis >> 8, i->akis >> 16, i->akis >> 24, n >> 16, n >> 24};
    [self yolla:TOPLU no:i->id bas:b boy:10 veri:i->veri.bytes boy:giris ? n : 0];
}

// ---- Aygıtın hâli ----

/// Yarıda kesilen aktarım varsa EVET; aygıt onu beklerken donabilir.
- (BOOL)birak {
    BOOL yarim;
    @synchronized(self) {
        yarim = bekleyen.count > 0;
        [dinlenen removeAllObjects];
        [borular removeAllObjects];
    }
    // Bekleyen aktarımların hepsi "iptal" ile biter.
    for (IOUSBHostInterface *i in arayuzler) [i destroy];
    [arayuzler removeAllObjects];
    return yarim;
}

- (void)borulariBul {
    NSMutableDictionary *b = [NSMutableDictionary new];
    for (IOUSBHostInterface *i in arayuzler) {
        const IOUSBConfigurationDescriptor *c = i.configurationDescriptor;
        const IOUSBInterfaceDescriptor *a = i.interfaceDescriptor;
        const IOUSBEndpointDescriptor *u = NULL;
        while ((u = IOUSBGetNextEndpointDescriptor(c, a, (const IOUSBDescriptorHeader *)u)))
            if ((u->bmAttributes & 3) != 1) {
                IOUSBHostPipe *p = [i copyPipeWithAddress:u->bEndpointAddress error:nil];
                if (p) b[@(u->bEndpointAddress)] = p;
            }
    }
    @synchronized(self) { borular = b; }
}

/// Arayüzleri açar; ayar seçildikten sonra ortaya çıkmaları biraz sürebilir.
- (void)arayuzleriAc {
    const IOUSBConfigurationDescriptor *c = ac.configurationDescriptor;
    NSMutableSet *acilan = [NSMutableSet new];
    for (int deneme = 0; c && deneme < 20 && acilan.count < c->bNumInterfaces; deneme++) {
        if (deneme) usleep(50000);
        io_iterator_t it = 0;
        if (IORegistryEntryGetChildIterator(ac.ioService, kIOServicePlane, &it)) break;
        for (io_service_t s; (s = IOIteratorNext(it)); IOObjectRelease(s)) {
            uint64_t kimlik = 0;
            IORegistryEntryGetRegistryEntryID(s, &kimlik);
            if (!IOObjectConformsTo(s, "IOUSBHostInterface") || [acilan containsObject:@(kimlik)]) continue;
            IOUSBHostInterface *i = [[IOUSBHostInterface alloc] initWithIOService:s options:IOUSBHostObjectInitOptionsNone queue:nil error:nil interestHandler:nil];
            if (i) { [arayuzler addObject:i]; [acilan addObject:@(kimlik)]; }
        }
        IOObjectRelease(it);
    }
    [self borulariBul];
}

- (BOOL)kur:(int)deger {
    [self birak];
    NSError *h = nil;
    if (![ac configureWithValue:deger matchInterfaces:NO error:&h]) return NO;
    if (deger) [self arayuzleriAc];
    return YES;
}

- (BOOL)aygitiAc {
    dispatch_semaphore_t s = dispatch_semaphore_create(0);
    AAUSBAccessory *a;
    @synchronized(self) { a = aygit; }
    if (!a) return NO;
    [a openWithServiceQueue:nil completionHandler:^(IOUSBHostDevice *c, NSError *h) {
        self->ac = c;
        if (!c) self->sorun = [NSString stringWithFormat:@"Aygıt açılamadı: %@", h.localizedDescription];
        dispatch_semaphore_signal(s);
    }];
    dispatch_semaphore_wait(s, DISPATCH_TIME_FOREVER);
    return ac != nil;
}

- (BOOL)bekle:(BOOL)gelsin sure:(int)ms {
    for (int i = 0; i < ms / 20; i++) {
        @synchronized(self) { if ((aygit != nil) == gelsin) return YES; }
        usleep(20000);
    }
    return NO;
}

/// Aygıtı gerçekten sıfırlar. macOS onu bu sırada çıkarıp yeniden taktırır.
- (BOOL)yenidenTak {
    [self birak];
    @synchronized(self) { tazele = YES; }
    [ac resetWithError:nil];
    // Kopmadıysa sıfırlama aygıtı yerinde bırakmıştır.
    BOOL oldu = ![self bekle:NO sure:2000] || ([self bekle:YES sure:6000] && [self aygitiAc]);
    @synchronized(self) { tazele = NO; }
    suskun = kesik = NO;
    if (!oldu) {
        sorun = @"Aygıt yanıt vermiyor; çıkarıp yeniden tak";
        if (!aygit) kaldir(self);
    }
    return oldu;
}

/// Uçları ve arayüzleri bildirir.
- (void)tanit {
    uint8_t uc[32 * 5], ar[4 + 32 * 4] = {0};
    memset(uc, 255, 32); memset(uc + 32, 0, sizeof uc - 32);
    uc[0] = uc[16] = 0;
    uc[96] = uc[128] = ac.deviceDescriptor->bMaxPacketSize0;
    int n = 0;
    for (IOUSBHostInterface *i in arayuzler) {
        const IOUSBInterfaceDescriptor *a = i.interfaceDescriptor;
        if (n < 32) { ar[4 + n] = a->bInterfaceNumber; ar[36 + n] = a->bInterfaceClass; ar[68 + n] = a->bInterfaceSubClass; ar[100 + n] = a->bInterfaceProtocol; n++; }
        const IOUSBEndpointDescriptor *u = NULL;
        while ((u = IOUSBGetNextEndpointDescriptor(i.configurationDescriptor, a, (const IOUSBDescriptorHeader *)u))) {
            int y = yer(u->bEndpointAddress);
            uc[y] = u->bmAttributes & 3; uc[32 + y] = u->bInterval; uc[64 + y] = a->bInterfaceNumber;
            memcpy(uc + 96 + y * 2, &u->wMaxPacketSize, 2);
        }
    }
    ar[0] = n;
    [self yolla:ARAYUZ no:0 bas:ar boy:sizeof ar];
    [self yolla:UCLAR no:0 bas:uc boy:sizeof uc];
}

- (uint8_t)hiz {
    NSNumber *h = CFBridgingRelease(IORegistryEntryCreateCFProperty(ac.ioService, CFSTR("Device Speed"), NULL, 0));
    return h ? MIN(h.intValue, 3) : 2;
}

// ---- Aktarımlar ----

- (void)basla:(SPUsbIstek *)i {
    IOUSBHostPipe *p;
    @synchronized(self) { p = borular[@(i->uc)]; if (p) bekleyen[@(i->id)] = i; }
    if (!p) { [self toplu:i durum:TAKILDI boy:0]; return; }
    NSError *h = nil;
    BOOL oldu = [p enqueueIORequestWithData:i->veri.length ? i->veri : nil completionTimeout:0 error:&h completionHandler:^(IOReturn s, NSUInteger n) {
        BOOL yeniden;
        @synchronized(self) {
            [self->bekleyen removeObjectForKey:@(i->id)];
            // Vazgeçme, uçtaki bütün istekleri düşürür; vazgeçilmeyen ve hiç ilerlememiş olan yeniden verilir.
            if (s == kIOReturnSuccess) self->kesik = NO;
            yeniden = s == kIOReturnAborted && !n && !i->vazgecildi && self->borular[@(i->uc)] == p;
        }
        if (yeniden) [self basla:i]; else [self toplu:i durum:s == kIOReturnAborted && n && !i->vazgecildi ? TAMAM : durum(s) boy:n];
    }];
    if (!oldu) {
        @synchronized(self) { [bekleyen removeObjectForKey:@(i->id)]; }
        [self toplu:i durum:durum((IOReturn)h.code) boy:0];
    }
}

- (void)denetim:(uint64_t)id ileti:(const uint8_t *)v boy:(uint32_t)n {
    IOUSBDeviceRequest q = {.bRequest = v[1], .bmRequestType = v[2], .wValue = d16(v + 4), .wIndex = d16(v + 6), .wLength = d16(v + 8)};
    BOOL giris = v[2] & 0x80;
    NSData *bas = [NSData dataWithBytes:v length:10];
    void (^cevap)(uint8_t, NSUInteger, NSData *) = ^(uint8_t s, NSUInteger k, NSData *veri) {
        if (s == TAMAM || s == GECIKTI) self->suskun = s == GECIKTI;
        uint8_t b[10]; memcpy(b, bas.bytes, 10);
        b[3] = s; b[8] = k; b[9] = k >> 8;
        [self yolla:DENETIM no:id bas:b boy:10 veri:veri.bytes boy:giris ? k : 0];
    };
    if (!giris && n - 10 < q.wLength) { cevap(GECERSIZ, 0, nil); return; }
    // Uçtaki takılmayı Mac'in de bilmesi gerekir; isteği aygıta kendisi yollar.
    if (q.bmRequestType == 2 && q.bRequest == 1 && !q.wValue && (q.wIndex & 15)) {
        IOUSBHostPipe *p; NSError *h = nil;
        @synchronized(self) { p = borular[@(q.wIndex & 0xff)]; }
        cevap(!p ? TAKILDI : [p clearStallWithError:&h] ? TAMAM : durum((IOReturn)h.code), 0, nil);
        return;
    }
    NSMutableData *d = q.wLength ? giris ? [NSMutableData dataWithLength:q.wLength] : [NSMutableData dataWithBytes:v + 10 length:q.wLength] : nil;
    NSError *h = nil;
    if (![ac enqueueDeviceRequest:q data:d completionTimeout:4 error:&h completionHandler:^(IOReturn s, NSUInteger k) { cevap(durum(s), k, d); }])
        cevap(durum((IOReturn)h.code), 0, nil);
}

- (void)kesmeDurumu:(uint64_t)id uc:(int)uc durum:(uint8_t)s {
    [self yolla:KESME_DURUM no:id bas:(uint8_t[]){s, uc} boy:2];
}

/// Kesme ucunu bir kez dinler; gelince yollar ve yeniden dinler.
- (void)dinle:(int)uc boru:(IOUSBHostPipe *)p sira:(NSNumber *)no {
    NSMutableData *d = [NSMutableData dataWithLength:MAX(1, p.descriptors->descriptor.wMaxPacketSize & 0x7ff) * (1 + (p.descriptors->descriptor.wMaxPacketSize >> 11 & 3))];
    NSError *h = nil;
    BOOL oldu = [p enqueueIORequestWithData:d completionTimeout:0 error:&h completionHandler:^(IOReturn s, NSUInteger n) {
        @synchronized(self) { if (![self->dinlenen[@(uc)] isEqual:no]) return; }
        if (durum(s) == TAMAM) {
            uint8_t b[4] = {uc, TAMAM, n, n >> 8};
            [self yolla:KESME no:0 bas:b boy:4 veri:d.bytes boy:n];
        } else if (s != kIOUSBPipeStalled || ![p clearStallWithError:nil]) {
            @synchronized(self) { if (![self->dinlenen[@(uc)] isEqual:no]) return; [self->dinlenen removeObjectForKey:@(uc)]; }
            [self kesmeDurumu:0 uc:uc durum:durum(s)];
            return;
        }
        [self dinle:uc boru:p sira:no];
    }];
    if (oldu) return;
    @synchronized(self) { if (![dinlenen[@(uc)] isEqual:no]) return; [dinlenen removeObjectForKey:@(uc)]; }
    [self kesmeDurumu:0 uc:uc durum:BOZUK];
}

- (void)kesmeYaz:(uint64_t)id ileti:(const uint8_t *)v boy:(uint32_t)n {
    int uc = v[0]; IOUSBHostPipe *p;
    @synchronized(self) { p = borular[@(uc)]; }
    NSMutableData *d = [NSMutableData dataWithBytes:v + 4 length:n - 4];
    void (^cevap)(uint8_t, NSUInteger) = ^(uint8_t s, NSUInteger k) { [self yolla:KESME no:id bas:(uint8_t[]){uc, s, k, k >> 8} boy:4]; };
    NSError *h = nil;
    if (!p || (uc & 0x80)) cevap(TAKILDI, 0);
    else if (![p enqueueIORequestWithData:d completionTimeout:0 error:&h completionHandler:^(IOReturn s, NSUInteger k) { cevap(durum(s), k); }]) cevap(durum((IOReturn)h.code), 0);
}

// ---- İletiler ----

- (BOOL)ileti:(uint32_t)tur no:(uint64_t)id veri:(const uint8_t *)v boy:(uint32_t)n {
    uint32_t enAz = tur == DENETIM || tur == TOPLU ? 10 : tur == KESME ? 4 : tur == SECIM ? 2 : tur == KUR || tur == SECILI || tur == KESME_BASLA || tur == KESME_DUR || tur == ISO_BASLA || tur == ISO_DUR ? 1 : 0;
    if (n < enAz) return NO;
    switch (tur) {
        case SIFIRLA:
            if (suskun || kesik) {
                const IOUSBConfigurationDescriptor *c = ac.configurationDescriptor;
                int ayar = c ? c->bConfigurationValue : 0;
                return [self yenidenTak] && [self kur:ayar];
            }
            // Çalışan aygıtı gerçekten sıfırlamak gereksiz yere Mac'ten koparır. Makine ardından ayarı yeniden seçer.
            @synchronized(self) { [dinlenen removeAllObjects]; }
            for (IOUSBHostPipe *p in borular.allValues) {
                @synchronized(self) { for (SPUsbIstek *i in bekleyen.allValues) i->vazgecildi = YES; }
                [p abortWithError:nil];
            }
            return YES;
        case KUR: {
            BOOL oldu = [self kur:v[0]];
            [self tanit];
            const IOUSBConfigurationDescriptor *c = ac.configurationDescriptor;
            [self yolla:KUR_CEVAP no:id bas:(uint8_t[]){oldu ? TAMAM : BOZUK, oldu ? v[0] : c ? c->bConfigurationValue : 0} boy:2];
            return YES;
        }
        case KURULU: {
            const IOUSBConfigurationDescriptor *c = ac.configurationDescriptor;
            [self yolla:KUR_CEVAP no:id bas:(uint8_t[]){TAMAM, c ? c->bConfigurationValue : 0} boy:2];
            return YES;
        }
        case SECIM: case SECILI: {
            IOUSBHostInterface *a = nil;
            for (IOUSBHostInterface *i in arayuzler) if (i.interfaceDescriptor->bInterfaceNumber == v[0]) a = i;
            BOOL oldu = a != nil;
            if (a && tur == SECIM) {
                @synchronized(self) { [dinlenen removeAllObjects]; }
                oldu = [a selectAlternateSetting:v[1] error:nil];
                [self borulariBul];
                [self tanit];
            }
            [self yolla:SECIM_CEVAP no:id bas:(uint8_t[]){oldu ? TAMAM : TAKILDI, v[0], a ? a.interfaceDescriptor->bAlternateSetting : 0} boy:3];
            return YES;
        }
        case ISO_BASLA: case ISO_DUR:
            [self yolla:ISO_DURUM no:id bas:(uint8_t[]){tur == ISO_DUR ? TAMAM : GECERSIZ, v[0]} boy:2];
            return YES;
        case KESME_BASLA: {
            IOUSBHostPipe *p; NSNumber *no = @(++sira);
            @synchronized(self) { p = v[0] & 0x80 ? borular[@(v[0])] : nil; if (p) dinlenen[@(v[0])] = no; }
            [self kesmeDurumu:id uc:v[0] durum:p ? TAMAM : TAKILDI];
            for (int k = 0; p && k < KESME_SIRASI; k++) [self dinle:v[0] boru:p sira:no];
            return YES;
        }
        case KESME_DUR: {
            IOUSBHostPipe *p;
            @synchronized(self) { p = borular[@(v[0])]; [dinlenen removeObjectForKey:@(v[0])]; }
            [p abortWithError:nil];
            [self kesmeDurumu:id uc:v[0] durum:TAMAM];
            return YES;
        }
        case VAZGEC: {
            IOUSBHostPipe *p = nil;
            // Yanıtı az önce gitmiş olsa da makine işi yarıda bırakmıştır.
            @synchronized(self) { kesik = YES; SPUsbIstek *i = bekleyen[@(id)]; if (i) { i->vazgecildi = YES; p = borular[@(i->uc)]; } }
            [p abortWithOption:IOUSBHostAbortOptionAsynchronous error:nil];
            return YES;
        }
        case DENETIM: [self denetim:id ileti:v boy:n]; return YES;
        case KESME: [self kesmeYaz:id ileti:v boy:n]; return YES;
        case TOPLU: {
            SPUsbIstek *i = [SPUsbIstek new];
            i->id = id; i->uc = v[0]; i->akis = d32(v + 4);
            uint32_t boy = (uint32_t)d16(v + 8) << 16 | d16(v + 2);
            if (boy > EN_COK || (!(i->uc & 0x80) && boy != n - 10)) return NO;
            i->veri = i->uc & 0x80 ? [NSMutableData dataWithLength:boy] : [NSMutableData dataWithBytes:v + 10 length:boy];
            [self basla:i];
            return YES;
        }
        default: return YES;
    }
}

- (void)konus {
    uint8_t m[80] = {0};
    // İlk ileti 32 bit numaralıdır.
    memcpy(m + 4, &(uint32_t){68}, 4);
    strlcpy((char *)m + 12, "qemu-ai-vm-manager", 64);
    memcpy(m + 76, &YETENEK, 4);
    uint8_t b[16];
    if (write(fd, m, 80) != 80 || !oku(fd, b, 12) || d32(b) != MERHABA || d32(b + 4) < 68 || d32(b + 4) > 1024) return;
    NSMutableData *v = [NSMutableData dataWithLength:d32(b + 4)];
    if (!oku(fd, v.mutableBytes, v.length) || (d32((uint8_t *)v.bytes + 64) & GEREKEN) != GEREKEN) return;

    const IOUSBConfigurationDescriptor *c = ac.configurationDescriptor ?: [ac configurationDescriptorWithIndex:0 error:nil];
    if (!c || ![self kur:c->bConfigurationValue]) { sorun = @"Aygıt açılamadı; çıkarıp yeniden tak"; return; }
    [self tanit];
    const IOUSBDeviceDescriptor *d = ac.deviceDescriptor;
    uint8_t t[10] = {[self hiz], d->bDeviceClass, d->bDeviceSubClass, d->bDeviceProtocol};
    memcpy(t + 4, &d->idVendor, 6);
    [self yolla:BAGLAN no:0 bas:t boy:10];
    while (oku(fd, b, 16)) @autoreleasepool {
        uint32_t n = d32(b + 4); uint64_t id;
        memcpy(&id, b + 8, 8);
        if (n > EN_COK + 10) break;
        NSMutableData *v = [NSMutableData dataWithLength:n];
        if (!oku(fd, v.mutableBytes, n) || ![self ileti:d32(b) no:id veri:v.bytes boy:n]) break;
    }
}

/// Aygıtı açar, soketi bekler, konuşur. Aygıt sonra açık kalır: kapatılıp yeniden açılan aygıtı macOS çıkarıp
/// yeniden taktırır ve yeni bağlantı kopar.
- (void)calis:(NSString *)yol {
    arayuzler = [NSMutableArray new]; borular = [NSMutableDictionary new]; bekleyen = [NSMutableDictionary new]; dinlenen = [NSMutableDictionary new]; yaz = [NSLock new];
    if (!ac) [self aygitiAc];
    struct pollfd p = {.fd = dinle, .events = POLLIN};
    int k = -1;
    for (int i = 0; ac && !bitti && i < 300 && k < 0; i++) if (poll(&p, 1, 100) > 0) k = accept(dinle, NULL, NULL);
    @synchronized(self) { close(dinle); dinle = -1; if (bitti && k >= 0) { close(k); k = -1; } fd = k; }
    unlink(yol.fileSystemRepresentation);
    if (k >= 0) {
        setsockopt(k, SOL_SOCKET, SO_NOSIGPIPE, &(int){1}, sizeof(int));
        [self konus];
        if (bitti) [self yolla:KOPAR no:0 bas:NULL boy:0];
        BOOL yarim = [self birak];
        [yaz lock]; @synchronized(self) { close(fd); fd = -1; } [yaz unlock];
        if ((yarim || suskun || kesik) && !bitti) [self yenidenTak];
    }
    @synchronized(self) { makine = nil; bitti = NO; }
}

/// Makineden ayırır; okuyan taraf uyanıp aygıtı kapatır.
- (void)dur {
    @synchronized(self) { if (makine) { bitti = YES; if (fd >= 0) shutdown(fd, SHUT_RD); } }
}
@end

// ---- Verilen aygıtlar ----

@interface SPUsb : NSObject <AAUSBAccessoryListener>
@end
static NSMutableDictionary<NSNumber *, SPUsbAygit *> *aygitlar;
static NSString *hata;

static void kaldir(SPUsbAygit *y) {
    @synchronized(SPUsb.class) { [aygitlar removeObjectsForKeys:[aygitlar allKeysForObject:y]]; }
}

/// Bu Mac nesnesini tutan ya da sıfırlandığı için onu bekleyen kayıt.
static SPUsbAygit *bul(AAUSBAccessory *a, BOOL bekleyen) {
    for (SPUsbAygit *y in aygitlar.allValues) {
        @synchronized(y) {
            if (bekleyen ? y->tazele && !y->aygit && [y->tanim isEqual:a.deviceDescriptorData] : y->aygit.registryID == a.registryID) return y;
        }
    }
    return nil;
}

@implementation SPUsb
- (void)usbAccessoryDidConnect:(AAUSBAccessory *)a {
    @synchronized(SPUsb.class) {
        SPUsbAygit *y = bul(a, YES);
        if (y) @synchronized(y) { y->aygit = a; return; }
    }
    SPUsbAygit *y = [SPUsbAygit new];
    y->aygit = a; y->tanim = a.deviceDescriptorData; y->fd = y->dinle = -1;
    io_service_t s = IOServiceGetMatchingService(kIOMainPortDefault, IORegistryEntryIDMatching(a.registryID));
    if (s) {
        NSString *ad = CFBridgingRelease(IORegistryEntryCreateCFProperty(s, CFSTR("USB Product Name"), NULL, 0));
        NSString *firma = CFBridgingRelease(IORegistryEntryCreateCFProperty(s, CFSTR("USB Vendor Name"), NULL, 0));
        y->ad = !ad.length ? firma : !firma.length || [ad localizedCaseInsensitiveContainsString:firma] ? ad : [NSString stringWithFormat:@"%@ %@", firma, ad];
        IOObjectRelease(s);
    }
    @synchronized(SPUsb.class) { aygitlar[@(a.registryID)] = y; }
}
- (void)usbAccessoryDidDisconnect:(AAUSBAccessory *)a {
    SPUsbAygit *y;
    @synchronized(SPUsb.class) {
        y = bul(a, NO);
        if (!y) return;
        @synchronized(y) {
            y->aygit = nil;
            // Sıfırlanan aygıt birazdan yeniden gelir.
            if (y->tazele) return;
        }
        [aygitlar removeObjectsForKeys:[aygitlar allKeysForObject:y]];
    }
    [y dur];
}
@end

/// Verilen aygıtları dinlemeye başlar. macOS menü çubuğundaki simgeyi bundan sonra gösterir.
static void basla(void) {
    static dispatch_once_t bir;
    dispatch_once(&bir, ^{
        aygitlar = [NSMutableDictionary new];
        dlopen("/System/Library/Frameworks/AccessoryAccess.framework/AccessoryAccess", RTLD_LAZY);
        AAUSBAccessoryManager *y = [NSClassFromString(@"AAUSBAccessoryManager") sharedManager];
        if (!y) { hata = @"USB aygıtı vermek için macOS 27 gerekir"; return; }
        static SPUsb *dinleyen;
        dinleyen = [SPUsb new];
        [y registerListener:dinleyen withMatchingCriteria:@[] completionHandler:^(NSArray<AAUSBAccessory *> *l, NSError *h) {
            for (AAUSBAccessory *a in l) [dinleyen usbAccessoryDidConnect:a];
            if (h) @synchronized(SPUsb.class) { hata = @"Uygulamanın bu kopyasında Apple'ın USB izni yok"; }
        }];
    });
}

/// JSON: {"hata": metin ya da null, "aygitlar": [{kimlik, ad, satici, urun, makine, sorun}]}. `free` ile bırakılır.
char *sp_usb_liste(void) {
    basla();
    @autoreleasepool {
        NSMutableArray *l = [NSMutableArray new];
        NSString *h;
        @synchronized(SPUsb.class) {
            h = hata;
            for (NSNumber *k in [aygitlar.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
                SPUsbAygit *y = aygitlar[k];
                const IOUSBDeviceDescriptor *d = y->tanim.bytes;
                BOOL tam = y->tanim.length >= sizeof *d;
                @synchronized(y) {
                    [l addObject:@{@"kimlik": k.stringValue, @"ad": y->ad ?: @"USB aygıtı", @"satici": @(tam ? d->idVendor : 0), @"urun": @(tam ? d->idProduct : 0), @"makine": y->makine ?: NSNull.null, @"sorun": y->sorun ?: NSNull.null}];
                }
            }
        }
        NSData *j = [NSJSONSerialization dataWithJSONObject:@{@"hata": h ?: NSNull.null, @"aygitlar": l} options:0 error:nil];
        return strndup(j.bytes, j.length);
    }
}

/// Aygıtı bu soketten bekleyen QEMU'ya sunar. 0: oldu, 1: aygıt yok, 2: kullanılıyor, 3: soket açılamadı.
int sp_usb_ver(uint64_t kimlik, const char *soket, const char *makine) {
    @autoreleasepool {
        SPUsbAygit *y;
        @synchronized(SPUsb.class) { y = aygitlar[@(kimlik)]; }
        if (!y) return 1;
        struct sockaddr_un a = {.sun_family = AF_UNIX};
        if (strlcpy(a.sun_path, soket, sizeof a.sun_path) >= sizeof a.sun_path) return 3;
        @synchronized(y) {
            if (y->makine) return 2;
            unlink(soket);
            int d = socket(AF_UNIX, SOCK_STREAM, 0);
            if (d < 0 || bind(d, (struct sockaddr *)&a, sizeof a) || chmod(soket, 0600) || listen(d, 1)) { close(d); return 3; }
            y->dinle = d; y->sorun = nil; y->makine = @(makine);
        }
        NSString *yol = @(soket);
        [NSThread detachNewThreadWithBlock:^{ @autoreleasepool { [y calis:yol]; } }];
        return 0;
    }
}

void sp_usb_al(uint64_t kimlik) {
    @autoreleasepool {
        SPUsbAygit *y;
        @synchronized(SPUsb.class) { y = aygitlar[@(kimlik)]; }
        [y dur];
    }
}
