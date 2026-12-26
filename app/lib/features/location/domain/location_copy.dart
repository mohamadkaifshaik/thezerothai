/// The version of the rationale text below. Sent with the consent; the server
/// refuses a grant older than its minimum (`required_copy_version`). Bump it
/// together with the text.
const kLocationConsentCopyVersion = 2;

const kLocationSettingsTitle = 'Location';
const kLocationExplainer =
    "We only know the area you picked. DZEROTH never reads your device's "
    'location.';
const kLocationChooseArea = 'Choose your area';
const kLocationAreaTitle = 'Your area';
const kLocationAreaUse = 'Used for plans here and in Explore';
const kLocationChangeArea = 'Change';
const kLocationWhoTitle = 'Who can see it';
const kLocationWhoValue = 'Only you';
const kLocationAgreedTitle = 'What you agreed to';
const kLocationClearArea = 'Clear my area';
const kLocationClearNote = 'Nearby plans will be hidden';
const kLocationCleared = 'Location cleared';
const kLocationNotSet = 'Not set';
const kLocationOffTitle = 'Location is not available';
const kLocationOffBody = 'There is no area stored for your account.';
const kLocationOffStoredNote =
    'Location is switched off for now. Your stored area stays private to '
    'you, and you can clear it here.';

/// The consent page: its title, its headline and the notice in short, as
/// (title, body). The notice itself is below, word for word, one tap away.
const kLocationConsentTitle = 'Your area';
const kLocationConsentHeadline = 'See plans near you';
const kLocationConsentFacts = <(String, String)>[
  (
    'We store the one area you pick',
    "No coordinates, and never your device's location.",
  ),
  (
    'Only you see it',
    "Other people don't see your area, unless you add one to a plan you host.",
  ),
  (
    'Clear it any time',
    "It's removed at once. A backup can hold it for up to 14 days.",
  ),
];
const kLocationReadNotice = 'Read the full notice';
const kLocationNotNow = 'Not now';

/// Over the notice of today, for a person who agreed to version [agreed].
String locationOlderNotice(int agreed) =>
    'You agreed to version $agreed. This is the notice today.';

const kLocationRationaleTitle = 'Before you choose an area';
const kLocationRationaleStored =
    'What is stored: the one area you pick (a neighbourhood or a city); that '
    'you confirmed you are 18 or older, and when; the time you agreed and the '
    'version of this text; and a record of each time you agree or withdraw, '
    'which we keep until you delete your account. No coordinates, no device '
    'location.';
const kLocationRationaleWhy =
    'Why: so plans in or near your area can be shown to you.';
const kLocationRationaleWho =
    'Who sees it: no other user. Your area is not shown on your profile or to '
    'anyone you follow. It is kept in our database, which Google Cloud runs '
    'for us, and a backup can hold a copy for up to 14 days after you clear '
    'it.';
const kLocationRationalePlans =
    'Plans: if you organise a plan you can give it an area. That area belongs '
    'to the plan, not to you. Everyone who can see the plan sees it, it shows '
    'in Nearby, and it stays until you delete the plan or your account. Pick '
    'where the plan meets, never where you live.';
const kLocationRationaleWithdraw =
    'Withdraw any time: Settings > Location > Clear my area removes your '
    'area at once. We keep a record that you withdrew until you delete your '
    'account. Clearing it does not change the area of a plan you organised.';
const kLocationAdultTick = 'I am 18 or older';
const kLocationContinue = 'Agree and continue';

const kLocationPickerTitle = 'Choose an area';
const kLocationSearchHint = 'Neighbourhood or city';
const kLocationPickerEmptyTitle = 'No areas match';
const kLocationPickerEmptyBody =
    'Try another spelling or a nearby city. Areas are in India for now.';

const kExploreSettingsTitle = 'Explore settings';
const kExploreSettingsAreaRow = 'Your area';

/// "All of [city]" row of the picker.
String locationAllOf(String city) => 'All of $city';
