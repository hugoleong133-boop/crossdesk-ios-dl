package cn.crossdesk.mobile;

import android.app.Activity;
import android.hardware.biometrics.BiometricManager;
import android.hardware.biometrics.BiometricPrompt;
import android.os.Build;
import android.os.CancellationSignal;

import java.util.concurrent.Executor;

/** Fingerprint-only authentication (BIOMETRIC_STRONG) for auto-unlock. */
final class FingerprintUnlock {
    interface Success { void run(); }
    interface Failure { void run(String reason); }

    private FingerprintUnlock() { }

    static void authenticate(Activity activity, String title, Success success, Failure failure) {
        if (Build.VERSION.SDK_INT < 28) { failure.run("系统不支持指纹接口"); return; }
        Executor executor = activity.getMainExecutor();
        BiometricPrompt.Builder builder = new BiometricPrompt.Builder(activity)
                .setTitle(title)
                .setNegativeButton("取消", executor, (dialog, which) -> failure.run("已取消"));
        if (Build.VERSION.SDK_INT >= 30) {
            builder.setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG);
        }
        BiometricPrompt prompt = builder.build();
        prompt.authenticate(new CancellationSignal(), executor,
                new BiometricPrompt.AuthenticationCallback() {
                    @Override public void onAuthenticationSucceeded(BiometricPrompt.AuthenticationResult result) {
                        success.run();
                    }
                    @Override public void onAuthenticationError(int code, CharSequence message) {
                        failure.run(message == null ? "指纹验证失败" : message.toString());
                    }
                });
    }
}
