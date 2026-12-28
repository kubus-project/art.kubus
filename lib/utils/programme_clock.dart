/// Browsers use the board's 24-hour clock; installed apps follow device choice.
bool programmeUses24HourClock({
  required bool isBrowser,
  required bool devicePreference,
}) =>
    isBrowser || devicePreference;
