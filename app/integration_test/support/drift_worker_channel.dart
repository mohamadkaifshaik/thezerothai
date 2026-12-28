// The platform part of integration_test/drift_worker_channel_test.dart: the
// checked-in drift worker as the file worker of `opfsLocks`, driven from the
// page. Web only; elsewhere everything throws.
export 'drift_worker_channel_io.dart'
    if (dart.library.js_interop) 'drift_worker_channel_web.dart';
