@import XCTest;
@import integration_test;

@interface RunnerTests : XCTestCase
@end

@implementation RunnerTests
- (void)testTerminalScenarios {
  // Run the idle and recovery scenarios inside the test. XCTest limits discovery to a few minutes.
  self.executionTimeAllowance = 30 * 60;
  FLTIntegrationTestRunner *runner = [[FLTIntegrationTestRunner alloc] init];
  __block NSUInteger scenarios = 0;
  [runner testIntegrationTestWithResults:^(SEL selector, BOOL success, NSString *failure) {
    scenarios++;
    XCTAssertTrue(success, @"%@: %@", NSStringFromSelector(selector), failure);
  }];
  XCTAssertGreaterThan(scenarios, 0u);
}
@end

// Exercise the installed system paste control with an item provider in the simulator.
// The bridge belongs to the XCTest bundle and is absent from the distributed app.
@import Flutter;
@import UIKit;
@import Security;

// Inspect only attributes and booleans. Never return secret or key material.
static NSDictionary *InspectStorage(void) {
  NSURL *support = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory
      inDomains:NSUserDomainMask].firstObject;
  NSURL *root = [support URLByAppendingPathComponent:@"RelayDevice"];
  NSMutableDictionary *checks = [NSMutableDictionary dictionary];
  for (NSString *name in @[@"preferences", @"connections"]) {
    NSURL *url = [root URLByAppendingPathComponent:name];
    NSNumber *excluded = nil;
    [url getResourceValue:&excluded forKey:NSURLIsExcludedFromBackupKey error:nil];
    checks[[name stringByAppendingString:@"Excluded"]] = @([excluded boolValue]);
    NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:url.path error:nil];
    NSString *protection = attrs[NSFileProtectionKey];
    NSLog(@"Relay QA %@ file protection %@", name, protection ?: @"unavailable");
#if TARGET_OS_SIMULATOR
    // An iOS simulator can omit the hardware-backed protection class entirely.
    if (protection != nil)
#endif
    {
      checks[[name stringByAppendingString:@"Protected"]] =
          @([protection isEqual:NSFileProtectionComplete]);
    }
    NSData *bytes = [NSData dataWithContentsOfURL:url];
    BOOL encrypted = bytes.length > 28;
    for (NSString *text in @[@"relaysim", @"127.0.0.1", @"fixture-key", @"PRIVATE KEY", @"bplist00"]) {
      NSData *needle = [text dataUsingEncoding:NSUTF8StringEncoding];
      encrypted &= [bytes rangeOfData:needle options:0 range:NSMakeRange(0, bytes.length)].location == NSNotFound;
    }
    checks[[name stringByAppendingString:@"Opaque"]] = @(encrypted);
  }
  NSDictionary *query = @{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
      (__bridge id)kSecAttrService: @"relay.connection-vault.v1",
      (__bridge id)kSecAttrSynchronizable: @NO, (__bridge id)kSecReturnAttributes: @YES};
  CFTypeRef attributes = NULL;
  OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &attributes);
  NSDictionary *item = CFBridgingRelease(attributes);
  checks[@"DeviceOnly"] = status == errSecSuccess &&
      [item[(__bridge id)kSecAttrAccessible] isEqual:(__bridge id)kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
      ? @YES : @NO;
  BOOL migrated = YES;
  for (NSString *key in NSUserDefaults.standardUserDefaults.dictionaryRepresentation) {
    if ([key hasPrefix:@"flutter."]) migrated = NO;
  }
  checks[@"NoPlainPreferences"] = @(migrated);
  return checks;
}

static UIView *FindControl(UIView *view, NSString *identifier) {
  if ([view.accessibilityIdentifier isEqualToString:identifier]) return view;
  for (UIView *child in view.subviews) {
    UIView *match = FindControl(child, identifier);
    if (match) return match;
  }
  return nil;
}

// Apple supplies these phrases after recognition. Only the speech recognizer is simulated.
@interface RelayTestPhrase : UIDictationPhrase
@end
@implementation RelayTestPhrase
- (NSString *)text { return @" printf 'VOICE-%s' draft"; }
- (NSArray<NSString *> *)alternativeInterpretations { return @[]; }
@end

@interface RelayPasteFixture : NSObject
@end
@implementation RelayPasteFixture
+ (void)load {
  [NSNotificationCenter.defaultCenter addObserverForName:UIWindowDidBecomeKeyNotification
      object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
    UIWindow *window = note.object;
    UIViewController *root = window.rootViewController;
    if (![root isKindOfClass:FlutterViewController.class]) return;
    FlutterViewController *controller = (FlutterViewController *)root;
    FlutterMethodChannel *channel = [FlutterMethodChannel methodChannelWithName:@"relay/tests/paste"
        binaryMessenger:controller.binaryMessenger];
    [channel setMethodCallHandler:^(FlutterMethodCall *call, FlutterResult result) {
      if ([call.method isEqualToString:@"storage"]) {
        result(InspectStorage()); return;
      }
      if ([call.method isEqualToString:@"keyboard"]) {
        UITextView *field = (UITextView *)FindControl(window, @"relayTerminalKeyboard");
        if (![field isKindOfClass:UITextView.class] || !field.isFirstResponder) {
          result(@"no keyboard responder"); return;
        }
        if ([call.arguments isEqual:@"status"]) { result(@"keyboard is active"); return; }
        if ([call.arguments isEqual:@"dictate"]) {
          [field insertDictationResult:@[[RelayTestPhrase new]]];
          result(field.text); return;
        }
        if ([call.arguments isEqual:@"revise"]) {
          NSRange suffix = [field.text rangeOfString:@"draft" options:NSBackwardsSearch];
          if (suffix.location == NSNotFound) { result(@"phrase missing"); return; }
          UITextPosition *start = [field positionFromPosition:field.beginningOfDocument offset:suffix.location];
          [field replaceRange:[field textRangeFromPosition:start toPosition:field.endOfDocument] withText:@"revised"];
          result(field.text); return;
        }
        if ([call.arguments isEqual:@"return"]) {
          [field insertText:@"\n"]; result(@"returned"); return;
        }
      }
      if (@available(iOS 16.0, *)) {
        UIPasteControl *button = (UIPasteControl *)FindControl(window, @"terminalPaste");
        if ([button isKindOfClass:UIPasteControl.class] && button.window && !button.hidden && button.target) {
          NSItemProvider *item = [[NSItemProvider alloc] initWithObject:(NSString *)call.arguments];
          if ([button.target canPasteItemProviders:@[item]]) {
            [button.target pasteItemProviders:@[item]];
            result(@"delivered");
            return;
          }
        }
      }
      result(@"paste control is not yet attached or cannot accept the item");
    }];
  }];
}
@end
