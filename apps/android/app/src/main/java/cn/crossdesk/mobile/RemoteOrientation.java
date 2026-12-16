package cn.crossdesk.mobile;

import android.app.Activity;
import android.content.SharedPreferences;
import android.content.pm.ActivityInfo;
import android.content.res.Configuration;

final class RemoteOrientation {
    private static final String AUTO_ROTATE = "autoRotate";
    private static final String LOCKED_LANDSCAPE = "lockedLandscape";

    static boolean enabled(SharedPreferences profile, SharedPreferences global) {
        // Older versions only stored a global landscape lock, including for device profiles.
        return profile.getBoolean(AUTO_ROTATE, !global.getBoolean("autoLandscape", false));
    }

    private static boolean lockedLandscape(SharedPreferences profile, SharedPreferences global) {
        // A saved autoRotate=false had no direction. Only the older explicit landscape option implies landscape.
        return profile.getBoolean(LOCKED_LANDSCAPE,
                !profile.contains(AUTO_ROTATE) && global.getBoolean("autoLandscape", false));
    }

    static void copyDefaults(SharedPreferences global, SharedPreferences.Editor profile) {
        profile.putBoolean(AUTO_ROTATE, enabled(global, global))
                .putBoolean(LOCKED_LANDSCAPE, lockedLandscape(global, global));
    }

    private static boolean isLandscape(Activity activity) {
        return activity.getResources().getConfiguration().orientation == Configuration.ORIENTATION_LANDSCAPE;
    }

    static void setEnabled(Activity activity, SharedPreferences profile, boolean enabled) {
        SharedPreferences.Editor edit = profile.edit().putBoolean(AUTO_ROTATE, enabled);
        if (!enabled) edit.putBoolean(LOCKED_LANDSCAPE, isLandscape(activity));
        edit.apply();
    }

    static void apply(Activity activity, SharedPreferences profile, SharedPreferences global, boolean fullScreenPhone) {
        int orientation = ActivityInfo.SCREEN_ORIENTATION_FULL_USER;
        if (fullScreenPhone) {
            if (enabled(profile, global)) {
                orientation = ActivityInfo.SCREEN_ORIENTATION_FULL_SENSOR;
            } else if (isLandscape(activity)) {
                orientation = ActivityInfo.SCREEN_ORIENTATION_LOCKED;
            } else {
                orientation = ActivityInfo.SCREEN_ORIENTATION_LANDSCAPE;
            }
        }
        if (activity.getRequestedOrientation() != orientation) activity.setRequestedOrientation(orientation);
    }
}
