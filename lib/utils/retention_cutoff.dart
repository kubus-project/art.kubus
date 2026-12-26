/// The server's formula for activity history: everything older than [days]
/// whole days of 24 hours before [now], in UTC.
DateTime retentionCutoff(int days, DateTime now) =>
    now.toUtc().subtract(Duration(days: days));
