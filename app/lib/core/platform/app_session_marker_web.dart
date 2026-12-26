import 'dart:js_interop';
import 'dart:js_interop_unsafe';

void writeCookie(String cookie) => globalContext
    .getProperty<JSObject>('document'.toJS)
    .setProperty('cookie'.toJS, cookie.toJS);
