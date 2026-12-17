package cn.crossdesk.mobile;

import android.app.Application;
import android.content.Context;

/** Initialize localization before any activity, background service or model. */
public final class CrossDeskApplication extends Application {
    @Override protected void attachBaseContext(Context base) { super.attachBaseContext(L10n.localized(base)); }
    @Override public void onCreate() {
        super.onCreate();
        L10n.initialize(this);
    }
}
