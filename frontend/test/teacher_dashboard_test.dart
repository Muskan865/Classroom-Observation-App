import 'package:flutter_test/flutter_test.dart';

import 'package:classroom_observation_app/models/observation_summary.dart';
import 'package:classroom_observation_app/models/teacher_dashboard.dart';

/// A real `GET /api/dashboard/teacher` response, trimmed of ids.
Map<String, dynamic> payload() => {
      'campusName': 'Early Years Campus (PG – Gr 3)',
      'gradeRange': 'PG – Grade 3',
      'stats': {'total': 2, 'pending': 1, 'reviewed': 1},
      'pendingReview': [
        {
          'id': 'task-1',
          'observationId': 'obs-1',
          'observerName': 'Tariq Hassan',
          'subject': 'English',
          'gradeLevel': 'Grade 3',
          'academicYear': '2025-2026',
          'observationDate': '2025-10-03',
          'status': 'submitted',
        },
      ],
      'subjects': [
        {
          'id': 'post-1',
          'subject': 'English Literacy',
          'gradeLevel': 'Grade 2',
          'academicYear': '2025-2026',
          'observations': 1,
          'lastObservationDate': '2025-09-19',
        },
        {
          'id': 'post-2',
          'subject': 'English',
          'gradeLevel': 'Grade 3',
          'academicYear': '2025-2026',
          'observations': 0,
          'lastObservationDate': null,
        },
      ],
    };

void main() {
  group('TeacherDashboardData', () {
    test('parses the dashboard payload', () {
      final data = TeacherDashboardData.fromJson(payload());

      expect(data.stats.total, 2);
      expect(data.stats.pending, 1);
      expect(data.stats.reviewed, 1);

      expect(data.pendingReview, hasLength(1));
      expect(data.pendingReview.single.subject, 'English');
      expect(data.pendingReview.single.status, ObservationStatus.submitted);
      expect(data.pendingReview.single.dateLabel, 'Oct 3, 2025');

      expect(data.subjects.map((s) => s.subject),
          ['English Literacy', 'English']);
    });

    test('tolerates an empty response', () {
      final data = TeacherDashboardData.fromJson(const {});

      expect(data.campusName, isNull);
      expect(data.stats.total, 0);
      expect(data.pendingReview, isEmpty);
      expect(data.subjects, isEmpty);
      expect(data.campusLabel, 'Classroom Observation');
    });
  });

  group('campusLabel', () {
    test('leaves a campus that already states its range alone', () {
      // The name abbreviates ("Gr 3") where the derived range spells it out
      // ("Grade 3"), so this must not be caught by matching on the range.
      final data = TeacherDashboardData.fromJson(payload());
      expect(data.campusLabel, 'Early Years Campus (PG – Gr 3)');
    });

    test('appends the range when the campus name carries none', () {
      final data = TeacherDashboardData.fromJson({
        ...payload(),
        'campusName': 'Early Years Campus',
      });
      expect(data.campusLabel, 'Early Years Campus (PG – Grade 3)');
    });

    test('falls back to the campus name when there are no classes', () {
      final data = TeacherDashboardData.fromJson({
        ...payload(),
        'campusName': 'Early Years Campus',
        'gradeRange': null,
      });
      expect(data.campusLabel, 'Early Years Campus');
    });
  });

  group('TeacherSubject', () {
    test('reads the observation count and the latest date', () {
      final data = TeacherDashboardData.fromJson(payload());
      final withObservations = data.subjects.first;

      expect(withObservations.observationsLabel, '1 obs');
      expect(withObservations.lastObservationLabel, 'Sep 19, 2025');
    });

    test('says so when a class has never been observed', () {
      final data = TeacherDashboardData.fromJson(payload());
      final untouched = data.subjects.last;

      expect(untouched.observationsLabel, '0 obs');
      expect(untouched.lastObservationDate, isNull);
      expect(untouched.lastObservationLabel, 'No observations');
    });
  });

  test('an unparseable date is shown as-is rather than crashing', () {
    expect(formatObservationDate('not-a-date'), 'not-a-date');
  });

  group('TeacherObservationDetail', () {
    /// A real `GET /observations/:id` response.
    Map<String, dynamic> detail() => {
          'id': 'task-1',
          'observationId': 'obs-1',
          'observerName': 'Dr. Emily Brown',
          'subject': 'Mathematics',
          'gradeLevel': 'Grade 1',
          'academicYear': '2025-2026',
          'observationDate': '2026-06-18',
          'status': 'submitted',
          'teacherName': 'Nour Al-Amin',
          'campusName': 'Early Years Campus (PG – Gr 3)',
          'strengths': 'Excellent use of worked examples.',
          'areasForImprovement': 'Formative checks were limited.',
          'actionItems': 'Use mini-whiteboards for mid-lesson checks.',
          'overallSummary': 'Purposeful teaching throughout.',
          'acknowledgedAt': null,
          'comments': [
            {
              'id': 'c1',
              'authorId': 'u1',
              'authorName': 'Nour Al-Amin',
              'authorRole': 'teacher',
              'createdAt': '2026-06-19T09:30:00.000Z',
              'content': 'Thank you for the thorough feedback.',
            },
            {
              'id': 'c2',
              'authorId': 'u2',
              'authorName': 'Dr. Emily Brown',
              'authorRole': 'supervisor',
              'createdAt': '2026-06-20T11:00:00.000Z',
              'content': 'Glad to hear it — I will look in again next term.',
            },
          ],
        };

    test('parses the write-up and the chain', () {
      final data = TeacherObservationDetail.fromJson(detail());

      expect(data.id, 'obs-1');
      expect(data.teacherName, 'Nour Al-Amin');
      expect(data.classLabel, 'Grade 1 — Mathematics');
      expect(data.observation.observerName, 'Dr. Emily Brown');
      expect(data.actionItems, 'Use mini-whiteboards for mid-lesson checks.');
      expect(data.comments, hasLength(2));
    });

    test('is not acknowledged while it is still submitted', () {
      final data = TeacherObservationDetail.fromJson(detail());

      expect(data.status, ObservationStatus.submitted);
      expect(data.isAcknowledged, isFalse);
      expect(data.acknowledgedAt, isNull);
    });

    test('reads as acknowledged once the teacher has reviewed it', () {
      final data = TeacherObservationDetail.fromJson({
        ...detail(),
        'status': 'acknowledged',
        'acknowledgedAt': '2026-06-19T09:30:00.000Z',
      });

      expect(data.isAcknowledged, isTrue);
    });

    test('sections the observer left empty come through as null', () {
      final data = TeacherObservationDetail.fromJson({
        ...detail(),
        'actionItems': null,
        'overallSummary': null,
      });

      expect(data.actionItems, isNull);
      expect(data.overallSummary, isNull);
      // The ones that were filled in are untouched.
      expect(data.strengths, isNotNull);
    });

    test('labels each entry in the chain by its author', () {
      final data = TeacherObservationDetail.fromJson(detail());

      expect(data.comments.first.isTeacher, isTrue);
      expect(data.comments.first.roleLabel, 'Teacher Response');
      expect(data.comments.last.isTeacher, isFalse);
      expect(data.comments.last.roleLabel, 'Observer');
    });
  });

  group('TeacherObservation as a list entry', () {
    /// An entry from `GET /observations?classAssignmentId=…`, which carries the
    /// card previews the plain dashboard payload does not.
    Map<String, dynamic> listEntry() => {
          'id': 'task-1',
          'observationId': 'obs-1',
          'classAssignmentId': 'post-1',
          'observerName': 'Tariq Hassan',
          'subject': 'English Literacy',
          'gradeLevel': 'Grade 2',
          'academicYear': '2025-2026',
          'observationDate': '2026-06-18',
          'status': 'submitted',
          'strengthsPreview': 'Excellent use of phonics-based read-aloud…',
          'actionItemsPreview': 'Introduce a reading accountability card…',
          'latestComment': {
            'id': 'comment-1',
            'authorId': 'user-1',
            'authorName': 'Ayesha Noor',
            'authorRole': 'teacher',
            'createdAt': '2026-06-20T08:15:00.000Z',
            'content': 'The accountability cards are already prepared.',
          },
        };

    test('carries the class posting it belongs to', () {
      final observation = TeacherObservation.fromJson(listEntry());

      expect(observation.classAssignmentId, 'post-1');
      expect(observation.dateLabel, 'Jun 18, 2026');
    });

    test('parses the card previews and the latest reply', () {
      final observation = TeacherObservation.fromJson(listEntry());

      expect(observation.strengthsPreview, startsWith('Excellent use'));
      expect(observation.actionItemsPreview, startsWith('Introduce a'));
      expect(observation.latestComment?.isTeacher, isTrue);
      expect(
        observation.latestComment?.content,
        'The accountability cards are already prepared.',
      );
    });

    test('an entry with nothing to preview leaves the fields null', () {
      final observation = TeacherObservation.fromJson({
        ...listEntry(),
        'strengthsPreview': null,
        'actionItemsPreview': null,
        'latestComment': null,
      });

      expect(observation.strengthsPreview, isNull);
      expect(observation.actionItemsPreview, isNull);
      expect(observation.latestComment, isNull);
    });

    test('a dashboard entry, which carries no previews, still parses', () {
      // `pendingReview` entries come from the dashboard payload and stop at
      // the observation itself — the card fields are simply absent.
      final data = TeacherDashboardData.fromJson(payload());
      final observation = data.pendingReview.single;

      expect(observation.strengthsPreview, isNull);
      expect(observation.latestComment, isNull);
      expect(observation.classAssignmentId, '');
    });
  });
}
