/// The key directory's numeric limits, in one file with no imports so the
/// service and its records share them without an import cycle.
library;

/// One-time key packages uploaded at first registration, and the level a
/// top-up restores.
const int kKeyPackagePoolTarget = 50;

/// A top-up runs when the server reports fewer than this many.
const int kKeyPackageTopUpBelow = 20;

/// The most one-time key packages the directory stores per device (the
/// backend's `keys.MaxPoolSize`).
const int kMaxKeyPackagePool = 100;

/// The largest key package (and last-resort package) the directory
/// accepts: the backend's `keys.MaxKeyPackageBytes`
/// (backend/internal/keys/model.go).
const int kMaxKeyPackageBytes = 4096;

/// The most key package batches generated per IST day (ruling E): until the
/// core prune exists (Open question 9), a server that keeps the outcome of
/// uploads unknown while the pool count moves must not grow the device
/// state without limit. An honest, flaky network rarely needs more than 4.
/// Cost: a pool that is truly drained can stay empty until the next IST day;
/// the last-resort package still answers claims. When the server reports
/// none (a re-registered device), a last-resort-only batch is still
/// generated and counted past the cap, up to [kMaxLastResortOnlyPerDay]
/// more: otherwise the device would be unreachable until IST midnight.
///
/// The bound per IST day is therefore at most 4 batches of 51 packages
/// (50 one-time + 1 last-resort) plus 24 single last-resort packages:
/// 4 * 51 + 24 = 228 private packages a day.
const int kMaxKeyBatchesPerDay = 4;

/// The single last-resort packages generated per IST day once the stored
/// counter has reached [kMaxKeyBatchesPerDay] (a server that reports no
/// last-resort package, or a saved batch that needs one). The runs that
/// can trigger them (vault ready, the flag turning on, a failed sign-out,
/// any run after a capped one) are not throttled, so this is a ceiling of
/// its own: once the counter reaches `kMaxKeyBatchesPerDay +
/// kMaxLastResortOnlyPerDay`, nothing more is generated that day. 24
/// covers one per hourly run.
const int kMaxLastResortOnlyPerDay = 24;

/// Keys audit K-3: the device state (every unused one-time package's
/// private part stays in it until the core prune exists, Open question 9)
/// is sealed as one value, and the seal takes at most 1 MiB. Past this
/// soft limit no one-time packages are generated any more, only a
/// last-resort package when the server has none, so the state stops
/// growing well before the seal would refuse it. Peers then join through
/// the last-resort package, which answers any number of claims.
const int kDeviceStateSoftLimit = 768 * 1024;

/// Past this, nothing is generated at all, a last-resort package included:
/// the margin left under the seal's 1 MiB is kept for the group and
/// approval writes the device still has to make.
const int kDeviceStateHardLimit = 960 * 1024;
