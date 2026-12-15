import 'dart:js_interop';
import 'dart:js_interop_unsafe';

String? pageSetting(String name) {
  final v = globalContext.getProperty<JSAny?>(name.toJS);
  return v.isA<JSString>() ? (v as JSString).toDart : null;
}
