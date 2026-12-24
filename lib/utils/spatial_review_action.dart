/// Whether a spatial submission can be updated from its existing review.
///
/// A missing submission is a first submission. `information_required` is the
/// only existing submission state whose review form remains editable.
bool spatialReviewCanSubmitAgain(Map<String, dynamic>? submission) =>
    submission == null || submission['state'] == 'information_required';
