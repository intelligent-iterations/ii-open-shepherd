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
@import ImageIO;
@import PhotosUI;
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

// A JPEG that a camera stored sideways, with a location and a description.
static NSData *SidewaysPhoto(void) {
  UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
  format.scale = 1;
  UIImage *image = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(6, 4) format:format]
      imageWithActions:^(UIGraphicsImageRendererContext *context) {
    [UIColor.systemBlueColor setFill];
    [context fillRect:CGRectMake(0, 0, 6, 4)];
  }];
  NSMutableData *data = [NSMutableData data];
  CGImageDestinationRef destination = CGImageDestinationCreateWithData(
      (__bridge CFMutableDataRef)data, CFSTR("public.jpeg"), 1, NULL);
  if (!destination) return nil;
  NSDictionary *properties = @{
    (__bridge id)kCGImagePropertyOrientation: @6,
    (__bridge id)kCGImagePropertyTIFFDictionary:
        @{(__bridge id)kCGImagePropertyTIFFImageDescription: @"open-shepherd-metadata"},
    (__bridge id)kCGImagePropertyGPSDictionary: @{
      (__bridge id)kCGImagePropertyGPSLatitude: @43.6532,
      (__bridge id)kCGImagePropertyGPSLatitudeRef: @"N",
      (__bridge id)kCGImagePropertyGPSLongitude: @79.3832,
      (__bridge id)kCGImagePropertyGPSLongitudeRef: @"W",
    },
  };
  CGImageDestinationAddImage(destination, image.CGImage, (__bridge CFDictionaryRef)properties);
  BOOL written = CGImageDestinationFinalize(destination);
  CFRelease(destination);
  return written ? data : nil;
}

// Choose a photo in the system picker the app presented. PHPickerResult has no
// public initializer, and the picker's delegate getter returns a PhotosUI
// forwarding object, so the app's picker is reached through its app delegate.
static NSString *PickPhoto(UIWindow *window) {
  UIViewController *picker = window.rootViewController.presentedViewController;
  if (![picker isKindOfClass:PHPickerViewController.class]) return @"photo picker is not open";
  id app = UIApplication.sharedApplication.delegate;
  id owner = [app respondsToSelector:NSSelectorFromString(@"photoPicker")] ? [app valueForKey:@"photoPicker"] : nil;
  SEL deliver = NSSelectorFromString(@"deliver:");
  NSData *jpeg = SidewaysPhoto();
  NSData *marker = [@"open-shepherd-metadata" dataUsingEncoding:NSUTF8StringEncoding];
  NSString *failure = nil;
  if (!jpeg || [jpeg rangeOfData:marker options:0 range:NSMakeRange(0, jpeg.length)].location == NSNotFound) {
    failure = @"photo fixture lacks metadata";
  } else if (![owner respondsToSelector:deliver]) {
    failure = @"photo picker has no delivery";
  }
  if (failure) {
    // Leave no picker over the app for the scenarios that follow.
    [picker dismissViewControllerAnimated:NO completion:nil];
    return failure;
  }
  NSItemProvider *item = [[NSItemProvider alloc] initWithItem:jpeg typeIdentifier:@"public.jpeg"];
  [picker dismissViewControllerAnimated:NO completion:^{
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
    [owner performSelector:deliver withObject:@[item]];
#pragma clang diagnostic pop
  }];
  return @"delivered";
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
      if ([call.method isEqualToString:@"pickPhoto"]) {
        result(PickPhoto(window)); return;
      }
      NSItemProvider *item;
      NSString *delivered = @"delivered";
      if ([call.method isEqualToString:@"pasteImage"]) {
        UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
        format.scale = 1;
        UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(6, 4)
                                                                                   format:format];
        NSData *png = [renderer PNGDataWithActions:^(UIGraphicsImageRendererContext *context) {
          [UIColor.systemRedColor setFill];
          [context fillRect:CGRectMake(0, 0, 6, 4)];
        }];
        item = [[NSItemProvider alloc] initWithItem:png typeIdentifier:@"public.png"];
        delivered = [NSString stringWithFormat:@"delivered %lu", (unsigned long)png.length];
      } else {
        item = [[NSItemProvider alloc] initWithObject:(NSString *)call.arguments];
      }
      if (@available(iOS 16.0, *)) {
        UIPasteControl *button = (UIPasteControl *)FindControl(window, @"terminalPaste");
        if ([button isKindOfClass:UIPasteControl.class] && button.window && !button.hidden && button.target) {
          NSLog(@"Relay QA paste control natural size %@ in bounds %@",
                NSStringFromCGSize(button.intrinsicContentSize), NSStringFromCGRect(button.bounds));
          if ([button.target canPasteItemProviders:@[item]]) {
            [button.target pasteItemProviders:@[item]];
            result(delivered);
            return;
          }
        }
      }
      result(@"paste control is not yet attached or cannot accept the item");
    }];
  }];
}
@end
