/// The key directory's numeric limits, in one file with no imports so the
/// service and its records share them without an import cycle.
library;

/// One-time key packages uploaded at first registration, and the level a
/// top-up restores. A private package takes about 10 KiB of device state
/// (the hybrid cipher suite), so a full pool is about 212 KiB: below
/// [kKeyPruneFrom], and a batch added just under [kDeviceStateSoftLimit]
/// still fits the 1 MiB seal.
const int kKeyPackagePoolTarget = 20;

/// A top-up runs when the server reports fewer than this many.
const int kKeyPackageTopUpBelow = 8;

/// The most one-time key packages the directory stores per device (the
/// backend's `keys.MaxPoolSize`).
const int kMaxKeyPackagePool = 100;

/// The largest key package (and last-resort package) the directory
/// accepts: the backend's `keys.MaxKeyPackageBytes`
/// (backend/internal/keys/model.go).
const int kMaxKeyPackageBytes = 4096;

/// The most key package batches generated per IST day (ruling E): the prune
/// waits [kKeyPruneAfter], and a server that keeps the outcome of
/// uploads unknown while the pool count moves must not grow the device
/// state without limit. An honest, flaky network rarely needs more than 4.
/// Cost: a pool that is truly drained can stay empty until the next IST day;
/// the last-resort package still answers claims. When the server reports
/// none (a re-registered device), a last-resort-only batch is still
/// generated and counted past the cap, up to [kMaxLastResortOnlyPerDay]
/// more: otherwise the device would be unreachable until IST midnight.
///
/// The bound per IST day is therefore at most 4 batches of 21 packages
/// (20 one-time + 1 last-resort) plus 24 single last-resort packages:
/// 4 * 21 + 24 = 108 private packages a day.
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
/// private part stays in it until it is pruned, [kKeyPruneAfter])
/// is sealed as one value, and the seal takes at most 1 MiB. Past this
/// soft limit no one-time packages are generated any more, only a
/// last-resort package when the server has none, so the state stops
/// growing well before the seal would refuse it. Peers then join through
/// the last-resort package, which answers any number of claims.
///
/// One whole batch (about 211 KiB) added just under it stays under
/// [kDeviceStateHardLimit].
const int kDeviceStateSoftLimit = 720 * 1024;

/// Past this, nothing is generated at all, a last-resort package included:
/// the margin left under the seal's 1 MiB is kept for the group and
/// approval writes the device still has to make.
const int kDeviceStateHardLimit = 960 * 1024;

/// Below this the device state is not looked at for packages to delete (a full
/// pool is about 212 KiB; each private package takes about 10 KiB): the
/// check costs the server one read per stored package.
const int kKeyPruneFrom = 256 * 1024;

/// How often a device above [kKeyPruneFrom] asks what the directory still
/// holds, and above [kDeviceStateSoftLimit], where it gets no new packages.
const Duration kKeyPruneEvery = Duration(days: 7);
const Duration kKeyPruneEveryWhenFull = Duration(days: 1);

/// A private package is deleted once the directory has not listed it for this
/// long. It may have been claimed just before it was first missed; the Welcome
/// made with it waits on the server for 30 days, and its sender may be offline
/// for some days first.
const Duration kKeyPruneAfter = Duration(days: 45);
