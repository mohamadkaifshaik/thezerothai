# dzeroth_engine_hook

Android plugin glue for the app (not published). Flutter registers plugins on every engine it starts, including the
engine `firebase_messaging` starts for `onBackgroundMessage`; channels the app creates in `MainActivity` exist on the UI
engine only. The app's `DzerothApplication` calls `EngineHookPlugin.setHook(...)` once, and this plugin runs that hook
for each engine it is attached to (and disposes what it returned on detach).

The hook attaches two channels: `dzeroth/local_notifications`, without which the background isolate could not post Android
message notifications (audit P0-1), and `dzeroth/vault_key`, which that isolate needs to read a message's text when the
user asked for it in the notification.
