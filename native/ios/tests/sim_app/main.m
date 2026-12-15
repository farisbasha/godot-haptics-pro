// Haptics Pro for Godot: iOS simulator harness for the native bridge (src/hp_bridge.m + src/hp_patterns.m), without
// Godot (official Godot templates ship no arm64 simulator slice). Exercises every hp_* call with normal and hostile
// values, from the main thread and a background queue, plus app background / foreground transitions, then exits with
// the number of failures. Built and run by native/ios/smoke/run_sim.sh. Lines start with "HPSIM".
#import <UIKit/UIKit.h>

#include <math.h>

#import "hp_bridge.h"

static int failures = 0;
static int errors = 0;

static void check(BOOL cond, NSString *what) {
	if (!cond) {
		failures++;
	}
	printf("HPSIM %s %s\n", cond ? "ok  " : "FAIL", what.UTF8String);
	fflush(stdout);
}

static void on_signal(int kind, const char *message, void *context) {
	(void)context;
	check([NSThread isMainThread], @"signal delivered on main thread");
	if (kind == HP_SIGNAL_ERROR) {
		errors++;
	}
	printf("HPSIM signal kind=%d message=%s\n", kind, message);
	fflush(stdout);
}

static void hammer(void) {
	hp_prepare();
	for (int s = -1; s <= 5; s++) {
		hp_impact(s, 0.7f);
	}
	hp_impact(1, NAN);
	hp_selection();
	for (int t = -1; t <= 3; t++) {
		hp_notify(t);
	}
	hp_transient(1.0f, 0.5f);
	hp_transient(INFINITY, NAN);
	hp_continuous(0.2f, 0.8f, 0.3f);
	hp_continuous(1e9f, -1.0f, 2.0f);
	const float q[] = { 0.0f, 1.0f, 0.5f, 0.0f, 0.1f, 0.6f, 0.2f, 0.3f };
	hp_play_pattern(q, 8);
	hp_play_pattern(q, 3);
	hp_play_pattern(NULL, 8);
	hp_stop();
}

@interface HPSimDelegate : UIResponder <UIApplicationDelegate>
@property(nonatomic, strong) UIWindow *window;
@end

@implementation HPSimDelegate

- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts {
	self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
	self.window.rootViewController = [[UIViewController alloc] init];
	[self.window makeKeyAndVisible];
	dispatch_async(dispatch_get_main_queue(), ^{
		[self run];
	});
	return YES;
}

- (void)run {
	hp_set_signal_handler(on_signal, NULL);
	char info[256];
	char os[48];
	hp_info(info, sizeof(info));
	hp_os_version(os, sizeof(os));
	printf("HPSIM info %s\nHPSIM os %s supported=%d core_haptics=%d simulator=%d\n", info, os, hp_is_supported(),
			hp_has_core_haptics(), hp_is_simulator());
	check(hp_is_simulator(), @"hp_is_simulator");
	check(strlen(os) > 0, @"os version");
	check(strstr(info, "(simulator)") != NULL, @"info mentions simulator");
	check(hp_is_supported() == (hp_has_core_haptics() || UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPhone),
			@"is_supported = core haptics OR iPhone idiom");
	char tiny[4];
	size_t full = hp_info(tiny, sizeof(tiny));
	check(full == strlen(info) && strlen(tiny) == 3, @"hp_info truncates safely");

	hammer();
	const char *good = "{\"Pattern\":[{\"Event\":{\"Time\":0,\"EventType\":\"HapticTransient\"}}]}";
	check(hp_play_ahap(good, strlen(good)) == hp_has_core_haptics(), @"play_ahap(valid) == core haptics");
	check(!hp_play_ahap("{ nope", 6), @"play_ahap(invalid) false");
	check(!hp_play_ahap(NULL, 0), @"play_ahap(NULL) false");

	// Same calls from a background queue (must hop to main, never crash).
	dispatch_group_t g = dispatch_group_create();
	for (int i = 0; i < 4; i++) {
		dispatch_group_async(g, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
			hammer();
			hp_play_ahap(good, strlen(good));
			hp_play_ahap("[]", 2);
		});
	}
	dispatch_group_wait(g, DISPATCH_TIME_FOREVER);

	// App lifecycle as the bridge sees it.
	NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
	[nc postNotificationName:UIApplicationDidEnterBackgroundNotification object:UIApplication.sharedApplication];
	hammer();
	[nc postNotificationName:UIApplicationWillEnterForegroundNotification object:UIApplication.sharedApplication];
	hammer();
	check(YES, @"all calls returned without crashing");

	// Let queued main-thread work and deferred signals drain, then finish.
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
		if (!hp_has_core_haptics()) {
			check(errors == 0, @"no haptics_error without Core Haptics (expected-case calls are silent)");
		}
		hp_set_signal_handler(NULL, NULL);
		printf("HPSIM errors=%d\nHPSIM done failures=%d\n", errors, failures);
		fflush(stdout);
		exit(failures);
	});
}

@end

int main(int argc, char *argv[]) {
	@autoreleasepool {
		return UIApplicationMain(argc, argv, nil, NSStringFromClass([HPSimDelegate class]));
	}
}
