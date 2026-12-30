import 'package:intl/intl.dart';

/// India launch pricing used for the preview and INR product validation.
/// Prices are in paise, monthly, inclusive of GST.
class PremiumPlan {
  const PremiumPlan({required this.name, required this.pricePaise});

  final String name;

  /// Monthly price in paise (1 rupee = 100 paise), inclusive of GST.
  final int pricePaise;
}

/// The single paid launch plan in India.
const kPremiumPlans = <PremiumPlan>[
  PremiumPlan(name: 'Plus', pricePaise: 9900),
];

/// Name of the verified-ticks flag in `GetMeResponse.enabled_features`
/// (`FEATURE_VERIFIED_TICKS`). While it is off for the caller no tick is shown,
/// so the Plus card does not promise one.
const kFeatureVerifiedTicks = 'verified_ticks';

/// What Plus gives, in the order the card says it. The Terms promise what the
/// checkout lists, so a line stands only while the ability is on for the
/// reader: [scheduling] is the `scheduled_posts` flag, [ticks] is
/// [kFeatureVerifiedTicks].
List<String> plusCardLines({required bool scheduling, required bool ticks}) => [
  'Posts up to 15,000 characters',
  'Write and publish articles',
  if (scheduling) 'Schedule posts up to 60 days ahead',
  if (ticks) 'A teal tick by your name',
  'Everything in Free',
];

/// Formats [paise] as rupees in the `en_IN` format with a "₹" sign: no
/// decimals for whole rupees, two otherwise ("₹99", "₹1,000", "₹99.50").
String formatRupees(int paise) {
  final whole = paise % 100 == 0;
  return NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: whole ? 0 : 2,
  ).format(paise / 100);
}
