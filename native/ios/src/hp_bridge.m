// Haptics Pro for Godot: iOS haptics bridge (UIKit feedback generators + Core Haptics). See hp_bridge.h.
//
// API shape informed by kyoz/godot-haptics and toniqat/godot-haptics (both MIT); no code copied.
#import "hp_bridge.h"

#include <TargetConditionals.h>
#include <stdio.h>
#include <string.h>

static size_t hp_copy_utf8(const char *src, char *buf, size_t size) {
	size_t len = src ? strlen(src) : 0;
	if (buf != NULL && size > 0) {
		size_t n = len < size - 1 ? len : size - 1;
		if (n > 0) {
			memcpy(buf, src, n);
		}
		buf[n] = '\0';
	}
	return len;
}

#if TARGET_OS_IOS

#import <CoreHaptics/CoreHaptics.h>
#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKit.h>

#include <sys/sysctl.h>

#import "hp_patterns.h"

// ------------------------------------------------------------------------------------------------- signal sink

static hp_signal_fn hp_sink_fn = NULL; // main thread only
static void *hp_sink_ctx = NULL;

void hp_set_signal_handler(hp_signal_fn fn, void *context) {
	if ([NSThread isMainThread]) {
		hp_sink_fn = fn;
		hp_sink_ctx = context;
	} else {
		dispatch_sync(dispatch_get_main_queue(), ^{
			hp_sink_fn = fn;
			hp_sink_ctx = context;
		});
	}
}

// Delivers on the main queue (Core Haptics handlers run on private queues). The sink is re-read there, so a detach
// on deinit wins over signals that are still in flight.
static void hp_emit(int kind, NSString *message) {
	NSString *msg = [message copy] ?: @"";
	dispatch_async(dispatch_get_main_queue(), ^{
		if (hp_sink_fn != NULL) {
			hp_sink_fn(kind, msg.UTF8String, hp_sink_ctx);
		}
	});
}

// ----------------------------------------------------------------------------------------------- capabilities

static BOOL hp_core_haptics_hw(void) {
	static BOOL value = NO;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		value = CHHapticEngine.capabilitiesForHardware.supportsHaptics;
	});
	return value;
}

static BOOL hp_phone_idiom(void) {
	static BOOL value = NO;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		value = UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPhone;
	});
	return value;
}

static NSString *hp_model(void) {
#if TARGET_OS_SIMULATOR
	NSString *sim = NSProcessInfo.processInfo.environment[@"SIMULATOR_MODEL_IDENTIFIER"];
	if (sim.length > 0) {
		return sim;
	}
#endif
	char buf[64] = { 0 };
	size_t size = sizeof(buf) - 1;
	if (sysctlbyname("hw.machine", buf, &size, NULL, 0) == 0) {
		return [NSString stringWithUTF8String:buf] ?: @"?";
	}
	return @"?";
}

// ---------------------------------------------------------------------------------------------------- bridge

typedef NS_ENUM(NSInteger, HPEngineState) {
	HPEngineStateNone = 0, // not created yet
	HPEngineStateStarting, // async start in flight
	HPEngineStateRunning,
	HPEngineStateStopped, // stopped / reset / backgrounded: restarted lazily
	HPEngineStateFailed, // could not be created: Core Haptics unusable for this session
};

@interface HPActivePlayer : NSObject
@property(nonatomic, strong) id<CHHapticPatternPlayer> player;
@property(nonatomic, assign) CFTimeInterval endTime;
@end

@implementation HPActivePlayer
@end

// Owns the UIKit generators, the CHHapticEngine and the running players. Main thread only.
@interface HPBridge : NSObject
@property(nonatomic, strong) NSArray<UIImpactFeedbackGenerator *> *impacts; // LIGHT, MEDIUM, HEAVY, SOFT, RIGID
@property(nonatomic, strong) UISelectionFeedbackGenerator *selectionGen;
@property(nonatomic, strong) UINotificationFeedbackGenerator *notifyGen;
@property(nonatomic, strong) CHHapticEngine *engine;
@property(nonatomic, assign) HPEngineState state;
@property(nonatomic, assign) BOOL wantEngine; // prepare() or a Core Haptics call happened: restart on foreground
@property(nonatomic, assign) BOOL backgrounded;
@property(nonatomic, strong) NSMutableArray<HPActivePlayer *> *players;
@end

@implementation HPBridge

+ (instancetype)shared {
	static HPBridge *bridge = nil;
	if (bridge == nil) {
		bridge = [[HPBridge alloc] init];
	}
	return bridge;
}

- (instancetype)init {
	self = [super init];
	if (self) {
		_players = [NSMutableArray array];
		_backgrounded = UIApplication.sharedApplication.applicationState == UIApplicationStateBackground;
		NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
		[nc addObserver:self
				selector:@selector(didEnterBackground:)
					name:UIApplicationDidEnterBackgroundNotification
				  object:nil];
		[nc addObserver:self
				selector:@selector(willEnterForeground:)
					name:UIApplicationWillEnterForegroundNotification
				  object:nil];
	}
	return self;
}

- (void)error:(NSString *)what err:(NSError *)err {
	hp_emit(HP_SIGNAL_ERROR, [NSString stringWithFormat:@"HapticsProIOS: %@: %@", what,
											   err.localizedDescription ?: @"unknown error"]);
}

// ---- generators

- (void)ensureGenerators {
	if (self.impacts != nil) {
		return;
	}
	self.impacts = @[
		[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight],
		[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium],
		[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleHeavy],
		[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleSoft],
		[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleRigid],
	];
	self.selectionGen = [[UISelectionFeedbackGenerator alloc] init];
	self.notifyGen = [[UINotificationFeedbackGenerator alloc] init];
}

- (void)prepareGenerators {
	[self ensureGenerators];
	for (UIImpactFeedbackGenerator *g in self.impacts) {
		[g prepare];
	}
	[self.selectionGen prepare];
	[self.notifyGen prepare];
}

// ---- engine lifecycle

// Creates the engine once. NO when Core Haptics is unavailable or creation failed (then never retried).
- (BOOL)ensureEngineCreated {
	if (!hp_core_haptics_hw() || self.state == HPEngineStateFailed) {
		return NO;
	}
	if (self.engine != nil) {
		return YES;
	}
	NSError *err = nil;
	CHHapticEngine *engine = [[CHHapticEngine alloc] initAndReturnError:&err];
	if (engine == nil) {
		self.state = HPEngineStateFailed;
		[self error:@"CHHapticEngine init" err:err];
		return NO;
	}
	// Haptics only: the engine never touches the app's audio session (Godot owns audio). Auto shutdown lets the
	// hardware idle between effects; the engine restarts itself when a player starts.
	engine.playsHapticsOnly = YES;
	engine.autoShutdownEnabled = YES;
	__weak HPBridge *weakSelf = self;
	engine.stoppedHandler = ^(CHHapticEngineStoppedReason reason) {
		dispatch_async(dispatch_get_main_queue(), ^{
			[weakSelf engineStopped:reason];
		});
	};
	engine.resetHandler = ^{
		dispatch_async(dispatch_get_main_queue(), ^{
			[weakSelf engineReset];
		});
	};
	self.engine = engine;
	self.state = HPEngineStateStopped;
	return YES;
}

- (void)engineStopped:(CHHapticEngineStoppedReason)reason {
	if (self.state != HPEngineStateFailed) {
		self.state = HPEngineStateStopped;
	}
	[self.players removeAllObjects]; // players die with the engine
	if (reason == CHHapticEngineStoppedReasonSystemError) {
		hp_emit(HP_SIGNAL_ERROR, @"HapticsProIOS: haptic engine stopped (system error), restarting on next use");
	}
}

- (void)engineReset {
	// The haptic server restarted: all players are invalid. Restart now if we were in use, then let GDScript
	// re-prepare (API.md 4.2 optional signal engine_reset).
	[self.players removeAllObjects];
	if (self.state != HPEngineStateFailed) {
		self.state = HPEngineStateStopped;
	}
	if (self.wantEngine && !self.backgrounded) {
		[self startEngineAsync];
	}
	hp_emit(HP_SIGNAL_ENGINE_RESET, @"");
}

// Non-blocking start (prepare / foreground).
- (void)startEngineAsync {
	if (![self ensureEngineCreated] || self.state == HPEngineStateRunning || self.state == HPEngineStateStarting) {
		return;
	}
	self.state = HPEngineStateStarting;
	__weak HPBridge *weakSelf = self;
	[self.engine startWithCompletionHandler:^(NSError *err) {
		dispatch_async(dispatch_get_main_queue(), ^{
			HPBridge *s = weakSelf;
			if (s == nil || s.state != HPEngineStateStarting) {
				return; // stopped / reset meanwhile
			}
			if (err != nil) {
				s.state = HPEngineStateStopped;
				[s error:@"CHHapticEngine start" err:err];
			} else {
				s.state = HPEngineStateRunning;
			}
		});
	}];
}

// Synchronous start right before playing (a few ms, only when the engine was not running).
- (BOOL)ensureEngineRunning {
	self.wantEngine = YES;
	if (![self ensureEngineCreated]) {
		return NO;
	}
	if (self.state == HPEngineStateRunning) {
		return YES;
	}
	NSError *err = nil;
	if (![self.engine startAndReturnError:&err]) {
		self.state = HPEngineStateStopped;
		[self error:@"CHHapticEngine start" err:err];
		return NO;
	}
	self.state = HPEngineStateRunning;
	return YES;
}

- (void)didEnterBackground:(NSNotification *)note {
	self.backgrounded = YES;
	if (self.engine != nil && self.state != HPEngineStateFailed) {
		[self stopPlayers];
		self.state = HPEngineStateStopped;
		[self.engine stopWithCompletionHandler:nil];
	}
}

- (void)willEnterForeground:(NSNotification *)note {
	self.backgrounded = NO;
	if (self.wantEngine) {
		[self startEngineAsync];
	}
	if (self.impacts != nil) {
		[self prepareGenerators];
	}
}

// ---- playback

- (void)prunePlayers {
	CFTimeInterval now = CACurrentMediaTime();
	NSIndexSet *done = [self.players indexesOfObjectsPassingTest:^BOOL(HPActivePlayer *p, NSUInteger i, BOOL *stop) {
		return p.endTime < now;
	}];
	[self.players removeObjectsAtIndexes:done];
}

- (BOOL)playPattern:(CHHapticPattern *)pattern what:(NSString *)what {
	if (pattern == nil || self.backgrounded || ![self ensureEngineRunning]) {
		return NO;
	}
	NSError *err = nil;
	id<CHHapticPatternPlayer> player = [self.engine createPlayerWithPattern:pattern error:&err];
	if (player == nil) {
		[self error:[what stringByAppendingString:@" createPlayer"] err:err];
		return NO;
	}
	if (![player startAtTime:CHHapticTimeImmediate error:&err]) {
		// The engine may have stopped / reset before its handler ran: restart once and retry.
		self.state = HPEngineStateStopped;
		err = nil;
		if (![self ensureEngineRunning] || ![player startAtTime:CHHapticTimeImmediate error:&err]) {
			if (err != nil) {
				[self error:[what stringByAppendingString:@" start"] err:err];
			}
			return NO;
		}
	}
	[self prunePlayers];
	HPActivePlayer *active = [[HPActivePlayer alloc] init];
	active.player = player;
	active.endTime = CACurrentMediaTime() + pattern.duration + 0.1;
	[self.players addObject:active];
	return YES;
}

- (void)stopPlayers {
	for (HPActivePlayer *p in self.players) {
		[p.player stopAtTime:CHHapticTimeImmediate error:nil];
	}
	[self.players removeAllObjects];
}

- (void)prepare {
	self.wantEngine = YES;
	[self prepareGenerators];
	if (!self.backgrounded) {
		[self startEngineAsync];
	}
}

- (void)impact:(int)style intensity:(float)intensity {
	[self ensureGenerators];
	UIImpactFeedbackGenerator *g = self.impacts[(NSUInteger)HPClampImpactStyle(style)];
	CGFloat i = (CGFloat)HPClamp01(intensity);
	if (i > 0.0) {
		[g impactOccurredWithIntensity:i];
	}
	[g prepare]; // keep the Taptic Engine warm for the next one
}

- (void)selection {
	[self ensureGenerators];
	[self.selectionGen selectionChanged];
	[self.selectionGen prepare];
}

- (void)notify:(int)type {
	[self ensureGenerators];
	UINotificationFeedbackType t = type == 1 ? UINotificationFeedbackTypeWarning
			: type == 2						 ? UINotificationFeedbackTypeError
											 : UINotificationFeedbackTypeSuccess;
	[self.notifyGen notificationOccurred:t];
	[self.notifyGen prepare];
}

- (void)transient:(float)intensity sharpness:(float)sharpness {
	if (!hp_core_haptics_hw() || self.state == HPEngineStateFailed) {
		// API.md 4.2 fallback: nearest UIKit impact by sharpness.
		[self impact:HPFallbackImpactStyle(sharpness) intensity:intensity];
		return;
	}
	NSError *err = nil;
	CHHapticPattern *p = HPTransientPattern(intensity, sharpness, &err);
	if (p == nil) {
		[self error:@"transient" err:err];
		return;
	}
	[self playPattern:p what:@"transient"];
}

- (void)continuous:(float)duration intensity:(float)intensity sharpness:(float)sharpness {
	if (!hp_core_haptics_hw()) {
		return; // API.md 4.2: nothing without Core Haptics
	}
	NSError *err = nil;
	CHHapticPattern *p = HPContinuousPattern(duration, intensity, sharpness, &err);
	if (p == nil) {
		[self error:@"continuous" err:err];
		return;
	}
	[self playPattern:p what:@"continuous"];
}

- (void)playQuadruples:(NSData *)data {
	if (!hp_core_haptics_hw()) {
		return;
	}
	NSError *err = nil;
	CHHapticPattern *p = HPPatternFromQuadruples((const float *)data.bytes, (NSInteger)(data.length / sizeof(float)), &err);
	if (p == nil) {
		[self error:@"play_pattern" err:err];
		return;
	}
	[self playPattern:p what:@"play_pattern"];
}

@end

// ------------------------------------------------------------------------------------------------- C facade

// Runs on the main thread: inline when already there (Godot's iOS main loop runs on it), else async.
static void hp_main(void (^block)(HPBridge *)) {
	if ([NSThread isMainThread]) {
		block([HPBridge shared]);
	} else {
		dispatch_async(dispatch_get_main_queue(), ^{
			block([HPBridge shared]);
		});
	}
}

bool hp_is_supported(void) {
	return hp_core_haptics_hw() || hp_phone_idiom();
}

bool hp_has_core_haptics(void) {
	return hp_core_haptics_hw();
}

bool hp_is_simulator(void) {
#if TARGET_OS_SIMULATOR
	return true;
#else
	return false;
#endif
}

size_t hp_os_version(char *buf, size_t size) {
	NSOperatingSystemVersion v = NSProcessInfo.processInfo.operatingSystemVersion;
	char tmp[48];
	snprintf(tmp, sizeof(tmp), "%ld.%ld.%ld", (long)v.majorVersion, (long)v.minorVersion, (long)v.patchVersion);
	return hp_copy_utf8(tmp, buf, size);
}

size_t hp_info(char *buf, size_t size) {
	char os[48];
	hp_os_version(os, sizeof(os));
	NSString *info = [NSString stringWithFormat:@"HapticsProIOS bridge 1 | iOS %s | %@%@ | core_haptics=%@ | idiom=%@",
							   os, hp_model(), hp_is_simulator() ? @" (simulator)" : @"",
							   hp_core_haptics_hw() ? @"yes" : @"no", hp_phone_idiom() ? @"phone" : @"other"];
	return hp_copy_utf8(info.UTF8String, buf, size);
}

void hp_prepare(void) {
	hp_main(^(HPBridge *b) {
		[b prepare];
	});
}

void hp_impact(int style, float intensity) {
	hp_main(^(HPBridge *b) {
		[b impact:style intensity:intensity];
	});
}

void hp_selection(void) {
	hp_main(^(HPBridge *b) {
		[b selection];
	});
}

void hp_notify(int type) {
	hp_main(^(HPBridge *b) {
		[b notify:type];
	});
}

void hp_transient(float intensity, float sharpness) {
	hp_main(^(HPBridge *b) {
		[b transient:intensity sharpness:sharpness];
	});
}

void hp_continuous(float duration, float intensity, float sharpness) {
	hp_main(^(HPBridge *b) {
		[b continuous:duration intensity:intensity sharpness:sharpness];
	});
}

void hp_play_pattern(const float *values, int count) {
	if (values == NULL || count < 4) {
		return;
	}
	// Copied so the block owns the values even when it runs later on the main queue.
	NSData *data = [NSData dataWithBytes:values length:(NSUInteger)count * sizeof(float)];
	hp_main(^(HPBridge *b) {
		[b playQuadruples:data];
	});
}

bool hp_play_ahap(const char *json_utf8, size_t length) {
	if (!hp_core_haptics_hw()) {
		return false; // GDScript checks has_core_haptics() first; no error noise for an expected case
	}
	NSData *data = json_utf8 != NULL ? [NSData dataWithBytes:json_utf8 length:length] : nil;
	NSError *err = nil;
	// Parsing / validation is pure and thread-safe, so it runs on the caller's thread.
	CHHapticPattern *pattern = HPPatternFromAhapData(data, &err);
	if (pattern == nil) {
		hp_emit(HP_SIGNAL_ERROR, [NSString stringWithFormat:@"HapticsProIOS: play_ahap: %@",
												   err.localizedDescription ?: @"invalid AHAP"]);
		return false;
	}
	if ([NSThread isMainThread]) {
		return [[HPBridge shared] playPattern:pattern what:@"play_ahap"];
	}
	dispatch_async(dispatch_get_main_queue(), ^{
		[[HPBridge shared] playPattern:pattern what:@"play_ahap"];
	});
	return true;
}

void hp_stop(void) {
	hp_main(^(HPBridge *b) {
		[b stopPlayers];
	});
}

#else // ----------------------------------------------------------- not iOS: macOS editor / headless stub

void hp_set_signal_handler(hp_signal_fn fn, void *context) {
	(void)fn;
	(void)context;
}
bool hp_is_supported(void) {
	return false;
}
bool hp_has_core_haptics(void) {
	return false;
}
bool hp_is_simulator(void) {
	return false;
}
size_t hp_os_version(char *buf, size_t size) {
	return hp_copy_utf8("", buf, size);
}
size_t hp_info(char *buf, size_t size) {
	return hp_copy_utf8("HapticsProIOS bridge 1 | stub (not iOS): no haptics", buf, size);
}
void hp_prepare(void) {}
void hp_impact(int style, float intensity) {
	(void)style;
	(void)intensity;
}
void hp_selection(void) {}
void hp_notify(int type) {
	(void)type;
}
void hp_transient(float intensity, float sharpness) {
	(void)intensity;
	(void)sharpness;
}
void hp_continuous(float duration, float intensity, float sharpness) {
	(void)duration;
	(void)intensity;
	(void)sharpness;
}
void hp_play_pattern(const float *values, int count) {
	(void)values;
	(void)count;
}
bool hp_play_ahap(const char *json_utf8, size_t length) {
	(void)json_utf8;
	(void)length;
	return false;
}
void hp_stop(void) {}

#endif
