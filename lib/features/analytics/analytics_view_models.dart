/// One figure as the page shows it: its name, its count in words or a dash,
/// and what it counts.
class AnalyticsFigureData {
  const AnalyticsFigureData({
    required this.metricId,
    required this.title,
    required this.value,
    required this.description,
  });

  final String metricId;
  final String title;
  final String value;
  final String description;
}

/// Something that stands out: a strong sentence and one under it.
class AnalyticsInsightData {
  const AnalyticsInsightData({required this.title, required this.description});

  final String title;
  final String description;
}

class AnalyticsComparisonData {
  const AnalyticsComparisonData({
    required this.label,
    required this.currentValue,
    required this.previousValue,
  });

  final String label;
  final String currentValue;
  final String previousValue;
}
