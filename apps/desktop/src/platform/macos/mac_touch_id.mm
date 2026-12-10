#include "mac_touch_id.h"

#import <Foundation/Foundation.h>
#import <LocalAuthentication/LocalAuthentication.h>

#include <dispatch/dispatch.h>

namespace crossdesk {

bool AuthenticateTouchId(const std::string& reason) {
  @autoreleasepool {
    LAContext* context = [[LAContext alloc] init];
    NSError* error = nil;
    if (![context canEvaluatePolicy:LAPolicyDeviceOwnerAuthenticationWithBiometrics
                              error:&error]) {
      return false;
    }
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block BOOL ok = NO;
    NSString* text = [NSString stringWithUTF8String:reason.c_str()];
    [context evaluatePolicy:LAPolicyDeviceOwnerAuthenticationWithBiometrics
            localizedReason:(text.length ? text : @"解锁电脑")
                      reply:^(BOOL success, NSError* authError) {
                        (void)authError;
                        ok = success;
                        dispatch_semaphore_signal(done);
                      }];
    dispatch_semaphore_wait(
        done, dispatch_time(DISPATCH_TIME_NOW, static_cast<int64_t>(20) * NSEC_PER_SEC));
    return ok == YES;
  }
}

}  // namespace crossdesk
