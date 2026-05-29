#import <Foundation/Foundation.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>

// ---- Singleton state (all guarded by @synchronized on the class) ----
@interface Recorder : NSObject <SCStreamOutput, SCStreamDelegate>
@property SCStream      *stream;
@property AVAssetWriter *writer;
@property AVAssetWriterInput *input;
@property AVAssetWriterInputPixelBufferAdaptor *adaptor;
@property BOOL    recording;
@property BOOL    stopping;
@property BOOL    sessionStarted;
@property int64_t frames;
@property NSDate *startDate;
@property NSString *lastError;
@property dispatch_queue_t frameQ;
@end

@implementation Recorder

+ (instancetype)shared {
    static Recorder *r; static dispatch_once_t once;
    dispatch_once(&once, ^{ r = [[Recorder alloc] init];
        r.frameQ = dispatch_queue_create("rec.frames", DISPATCH_QUEUE_SERIAL); });
    return r;
}

// ---- Frame callback (runs on frameQ, serial — safe to touch state) ----
- (void)handleBuffer:(CMSampleBufferRef)buf {
    // Check state — no lock needed, BOOL is atomic, frameQ is serial
    if (!self.recording || self.stopping || !self.writer) return;
    if (!CMSampleBufferIsValid(buf) || !CMSampleBufferGetImageBuffer(buf)) return;

    CMTime pts = CMSampleBufferGetPresentationTimeStamp(buf);

    if (!self.sessionStarted) {
        [self.writer startSessionAtSourceTime:pts];
        self.sessionStarted = YES;
    }
    if (self.writer.status == AVAssetWriterStatusWriting && self.input.isReadyForMoreMediaData) {
        if ([self.adaptor appendPixelBuffer:CMSampleBufferGetImageBuffer(buf) withPresentationTime:pts])
            self.frames++;
    }
}

- (void)stream:(SCStream *)s didOutputSampleBuffer:(CMSampleBufferRef)b type:(SCStreamOutputType)t {
    if (t == SCStreamOutputTypeScreen) [self handleBuffer:b];
}
- (void)stream:(SCStream *)s didOutputSampleBuffer:(CMSampleBufferRef)b ofType:(SCStreamOutputType)t {
    if (t == SCStreamOutputTypeScreen) [self handleBuffer:b];
}
- (void)stream:(SCStream *)s didStopWithError:(NSError *)e {
    if (!self.stopping) { self.recording = NO; self.lastError = e.localizedDescription; }
}

// ---- Start ----
- (BOOL)startToPath:(NSString *)path bitrate:(int)bitrate error:(NSString **)errOut {
    @synchronized (self) {
        if (self.recording) { *errOut = @"Already recording"; return NO; }
    }

    // Get displays
    __block SCShareableContent *content = nil;
    __block NSError *shareErr = nil;
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    [SCShareableContent getShareableContentWithCompletionHandler:^(SCShareableContent *c, NSError *e) {
        content = c; shareErr = e; dispatch_semaphore_signal(sem);
    }];
    dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, 10*NSEC_PER_SEC));

    if (shareErr || !content) { *errOut = shareErr.localizedDescription ?: @"no content"; return NO; }
    NSArray<SCDisplay *> *displays = content.displays;
    if (!displays.count) { *errOut = @"no displays"; return NO; }

    SCDisplay *d = displays[0];
    SCContentFilter *filter = [[SCContentFilter alloc] initWithDisplay:d excludingWindows:@[]];
    SCStreamConfiguration *cfg = [[SCStreamConfiguration alloc] init];
    cfg.width=(int)d.width; cfg.height=(int)d.height;
    cfg.minimumFrameInterval=CMTimeMake(1,30);
    cfg.capturesAudio=NO; cfg.showsCursor=YES; cfg.scalesToFit=YES;

    // Writer
    NSURL *url = [NSURL fileURLWithPath:path];
    [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
    NSError *wErr;
    AVAssetWriter *w = [[AVAssetWriter alloc] initWithURL:url fileType:AVFileTypeMPEG4 error:&wErr];
    if (!w) { *errOut = wErr.localizedDescription; return NO; }

    NSDictionary *vs = @{AVVideoCodecKey:AVVideoCodecTypeH264,
        AVVideoWidthKey:@((int)d.width), AVVideoHeightKey:@((int)d.height),
        AVVideoCompressionPropertiesKey:@{AVVideoAverageBitRateKey:@(bitrate)}};
    AVAssetWriterInput *inp = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo outputSettings:vs];
    inp.expectsMediaDataInRealTime = YES;

    NSDictionary *px = @{(NSString*)kCVPixelBufferPixelFormatTypeKey:@(kCVPixelFormatType_32BGRA),
        (NSString*)kCVPixelBufferWidthKey:@((int)d.width), (NSString*)kCVPixelBufferHeightKey:@((int)d.height)};
    AVAssetWriterInputPixelBufferAdaptor *adp =
        [AVAssetWriterInputPixelBufferAdaptor assetWriterInputPixelBufferAdaptorWithAssetWriterInput:inp sourcePixelBufferAttributes:px];

    if (![w canAddInput:inp]) { *errOut = @"cant add input"; return NO; }
    [w addInput:inp];
    if (![w startWriting]) { *errOut = w.error.localizedDescription ?: @"startWriting failed"; return NO; }

    // Stream
    NSError *sErr;
    SCStream *st = [[SCStream alloc] initWithFilter:filter configuration:cfg delegate:self];
    [st addStreamOutput:self type:SCStreamOutputTypeScreen sampleHandlerQueue:self.frameQ error:&sErr];
    if (sErr) { *errOut = sErr.localizedDescription; [w cancelWriting]; return NO; }

    @synchronized (self) {
        self.writer=w; self.input=inp; self.adaptor=adp; self.stream=st;
        self.stopping=NO; self.sessionStarted=NO; self.frames=0; self.lastError=nil;
    }

    // Start capture (sync wait)
    __block NSError *startErr = nil;
    dispatch_semaphore_t startSem = dispatch_semaphore_create(0);
    [st startCaptureWithCompletionHandler:^(NSError *e) { startErr = e; dispatch_semaphore_signal(startSem); }];
    dispatch_semaphore_wait(startSem, dispatch_time(DISPATCH_TIME_NOW, 10*NSEC_PER_SEC));

    if (startErr) {
        [w cancelWriting];
        @synchronized (self) { self.writer=nil; self.input=nil; self.adaptor=nil; self.stream=nil; }
        *errOut = startErr.localizedDescription;
        return NO;
    }

    @synchronized (self) { self.recording = YES; self.startDate = [NSDate date]; }
    return YES;
}

// ---- Stop (synchronous — blocks until file is fully written) ----
- (void)stop {
    SCStream *s = nil;
    @synchronized (self) {
        if (!self.recording || self.stopping) return;
        self.recording = NO; self.stopping = YES;
        s = self.stream; self.stream = nil;
    }
    if (!s) return;

    dispatch_semaphore_t doneSem = dispatch_semaphore_create(0);

    [s stopCaptureWithCompletionHandler:^(NSError *e) {
        AVAssetWriter     *w   = self.writer;
        AVAssetWriterInput *inp = self.input;
        BOOL started = self.sessionStarted;

        if (w) {
            @try {
                if (started && w.status == AVAssetWriterStatusWriting) {
                    [inp markAsFinished];
                    dispatch_semaphore_t finSem = dispatch_semaphore_create(0);
                    [w finishWritingWithCompletionHandler:^{
                        @synchronized (self) {
                            self.writer=nil; self.input=nil; self.adaptor=nil;
                            self.stopping=NO; self.sessionStarted=NO; self.frames=0;
                        }
                        dispatch_semaphore_signal(finSem);
                    }];
                    dispatch_semaphore_wait(finSem, dispatch_time(DISPATCH_TIME_NOW, 5*NSEC_PER_SEC));
                } else {
                    [w cancelWriting];
                    @synchronized (self) {
                        self.writer=nil; self.input=nil; self.adaptor=nil;
                        self.stopping=NO; self.sessionStarted=NO; self.frames=0;
                    }
                }
            } @catch (NSException *ex) {
                @try { [w cancelWriting]; } @catch (id i) {}
                @synchronized (self) {
                    self.writer=nil; self.input=nil; self.adaptor=nil;
                    self.stopping=NO; self.sessionStarted=NO; self.frames=0;
                }
            }
        } else {
            @synchronized (self) { self.stopping = NO; }
        }
        dispatch_semaphore_signal(doneSem);
    }];

    dispatch_semaphore_wait(doneSem, dispatch_time(DISPATCH_TIME_NOW, 8*NSEC_PER_SEC));
}
@end

// ---- C interface ----
// Forward declaration
int recorder_start_with_bitrate(const char *p, int bitrate);

int recorder_start(const char *p) {
    return recorder_start_with_bitrate(p, 6000000);
}
void recorder_stop(void) { @autoreleasepool { [[Recorder shared] stop]; } }
int recorder_is_recording(void) { return [Recorder shared].recording ? 1 : 0; }
double recorder_get_duration_seconds(void) {
    Recorder *r = [Recorder shared];
    return (r.recording && r.startDate) ? -[r.startDate timeIntervalSinceNow] : 0;
}
char *recorder_get_error(void) {
    NSString *e = [Recorder shared].lastError; return e ? strdup([e UTF8String]) : NULL;
}
void recorder_free_string(char *s) { if (s) free(s); }
int recorder_check_permission(void) { return 1; }
int recorder_request_permission(void) { return CGRequestScreenCaptureAccess() ? 1 : 0; }

// ---- Bitrate-aware start ----
int recorder_start_with_bitrate(const char *p, int bitrate) {
    @autoreleasepool {
        NSString *err = nil;
        Recorder *r = [Recorder shared];
        BOOL ok = [r startToPath:[NSString stringWithUTF8String:p] bitrate:bitrate error:&err];
        if (!ok && err) r.lastError = err;
        return ok ? 0 : -1;
    }
}
