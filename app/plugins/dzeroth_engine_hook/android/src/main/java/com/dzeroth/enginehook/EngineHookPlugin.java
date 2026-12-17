package com.dzeroth.enginehook;

import android.content.Context;
import androidx.annotation.NonNull;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.BinaryMessenger;

/**
 * Runs the app's {@link Hook} on every Flutter engine this plugin is attached to: the UI engine and the
 * firebase_messaging background engine alike. The app sets the hook once, in Application.onCreate, before any engine
 * starts. Without a hook it does nothing.
 */
public final class EngineHookPlugin implements FlutterPlugin {
    /** What the hook returned for one engine; disposed when the engine detaches. */
    public interface Attachment {
        void dispose();
    }

    /** Attaches the app's channels to one engine's messenger. */
    public interface Hook {
        @NonNull
        Attachment attach(@NonNull Context applicationContext, @NonNull BinaryMessenger messenger);
    }

    private static volatile Hook hook;

    /** Sets the hook for engines attached from now on. Call from Application.onCreate. */
    public static void setHook(Hook h) {
        hook = h;
    }

    private Attachment attachment;

    @Override
    public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {
        Hook h = hook;
        if (h != null) {
            attachment = h.attach(binding.getApplicationContext(), binding.getBinaryMessenger());
        }
    }

    @Override
    public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
        if (attachment != null) {
            attachment.dispose();
            attachment = null;
        }
    }
}
