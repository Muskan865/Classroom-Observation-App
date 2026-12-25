import '../models/observation_summary.dart';

/// Observer-facing wording for the four real states.
///
/// The shared [ObservationStatus.label] is rendered on the Coordinator and
/// Teacher screens too, so it is deliberately left alone — an observer reads
/// the same states from a different side of the exchange. `submitted` is the
/// one that genuinely differs: to an observer their part is done and the wait
/// is on the teacher, which "Pending Review" says and "Submitted" does not.
extension ObserverStatusLabel on ObservationStatus {
  String get observerLabel => switch (this) {
        ObservationStatus.notStarted => 'Not started',
        ObservationStatus.draft => 'Draft',
        ObservationStatus.submitted => 'Pending Review',
        ObservationStatus.acknowledged => 'Acknowledged',
      };

  /// True once the write-up has left the observer's hands — the point after
  /// which the backend rejects any further edit.
  bool get isLockedForObserver =>
      this == ObservationStatus.submitted ||
      this == ObservationStatus.acknowledged;

  /// The line shown on a locked write-up, in place of the save/submit buttons.
  String get observerLockNote => switch (this) {
        ObservationStatus.submitted =>
          'Submitted — waiting for the teacher to review.',
        ObservationStatus.acknowledged =>
          'The teacher has reviewed and acknowledged this observation.',
        _ => '',
      };
}
