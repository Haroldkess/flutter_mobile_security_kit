package org.vigortech.flutter_mobile_security_kit;

import android.os.Build;
import android.view.Window;
import android.view.WindowManager;
import java.io.File;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.embedding.engine.plugins.activity.ActivityAware;
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding;
import io.flutter.plugin.common.MethodChannel;

public final class FlutterMobileSecurityKitPlugin implements FlutterPlugin, ActivityAware {
    private MethodChannel channel;
    private Window window;
    private boolean requested, owned;
    private static final int SECURE = WindowManager.LayoutParams.FLAG_SECURE;

    private void apply() {
        if (window == null) return;
        if (requested && (window.getAttributes().flags & SECURE) == 0) {
            window.addFlags(SECURE);
            owned = true;
        } else if (!requested && owned) {
            window.clearFlags(SECURE);
            owned = false;
        }
    }

    @Override public void onAttachedToEngine(FlutterPluginBinding binding) {
        channel = new MethodChannel(binding.getBinaryMessenger(), "org.vigortech/security");
        channel.setMethodCallHandler((call, result) -> {
            try {
                switch (call.method) {
                    case "shield":
                        if (window == null) {
                            result.error("unavailable", "No foreground window", null);
                            return;
                        }
                        requested = Boolean.TRUE.equals(call.arguments);
                        apply();
                        result.success(null);
                        break;
                    case "risk":
                        boolean risk = Build.TAGS != null && Build.TAGS.contains("test-keys");
                        for (String path : new String[]{"/system/bin/su", "/system/xbin/su", "/sbin/su"}) {
                            risk |= new File(path).exists();
                        }
                        result.success(risk);
                        break;
                    default: result.notImplemented();
                }
            } catch (RuntimeException error) {
                result.error("unavailable", "Native check failed", null);
            }
        });
    }
    @Override public void onDetachedFromEngine(FlutterPluginBinding binding) {
        requested = false;
        apply();
        channel.setMethodCallHandler(null);
    }
    @Override public void onAttachedToActivity(ActivityPluginBinding binding) {
        window = binding.getActivity().getWindow();
        owned = false;
        apply();
    }
    @Override public void onDetachedFromActivity() { window = null; owned = false; }
    @Override public void onDetachedFromActivityForConfigChanges() { onDetachedFromActivity(); }
    @Override public void onReattachedToActivityForConfigChanges(ActivityPluginBinding binding) {
        onAttachedToActivity(binding);
    }
}
