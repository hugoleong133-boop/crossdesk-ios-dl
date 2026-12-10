#ifndef _MAC_TOUCH_ID_H_
#define _MAC_TOUCH_ID_H_

#include <string>

namespace crossdesk {

// Prompts Touch ID / device biometrics on the local Mac. Returns true only when
// the user authenticates successfully within the timeout.
bool AuthenticateTouchId(const std::string& reason);

}  // namespace crossdesk

#endif
