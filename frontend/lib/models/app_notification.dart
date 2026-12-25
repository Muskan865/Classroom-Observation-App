import 'package:flutter/material.dart';

enum NotificationType {
  taskAssigned(
    apiValue: 'task_assigned',
    icon: Icons.assignment_outlined,
    tint: Color(0xFFE9F0FF),
    accent: Color(0xFF2F5FD0),
  ),
  observationSubmitted(
    apiValue: 'observation_submitted',
    icon: Icons.description_outlined,
    tint: Color(0xFFF1ECFF),
    accent: Color(0xFF6B4FD0),
  ),
  observationAcknowledged(
    apiValue: 'observation_acknowledged',
    icon: Icons.check_circle_outline,
    tint: Color(0xFFE7F7EF),
    accent: Color(0xFF1E7A4F),
  ),
  commentAdded(
    apiValue: 'comment_added',
    icon: Icons.chat_bubble_outline,
    tint: Color(0xFFFDF3D9),
    accent: Color(0xFF9A7412),
  );

  const NotificationType({
    required this.apiValue,
    required this.icon,
    required this.tint,
    required this.accent,
  });

  final String apiValue;
  final IconData icon;
  final Color tint;
  final Color accent;

  static NotificationType fromApiValue(Object? value) {
    for (final type in NotificationType.values) {
      if (type.apiValue == value) return type;
    }
    return NotificationType.taskAssigned;
  }
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    required this.observationId,
    required this.taskId,
    required this.isRead,
    required this.createdAt,
  });

  final String id;
  final NotificationType type;
  final String title;
  final String message;
  final String? observationId;
  final String? taskId;
  final bool isRead;
  final DateTime? createdAt;

  /// "2 hours ago", "Yesterday", then "Jun 15" once it is older than a week.
  String get timeAgo {
    final created = createdAt;
    if (created == null) return '';

    final difference = DateTime.now().difference(created);

    if (difference.inMinutes < 1) return 'Just now';
    if (difference.inMinutes < 60) {
      final n = difference.inMinutes;
      return '$n ${n == 1 ? 'minute' : 'minutes'} ago';
    }
    if (difference.inHours < 24) {
      final n = difference.inHours;
      return '$n ${n == 1 ? 'hour' : 'hours'} ago';
    }
    if (difference.inDays == 1) return 'Yesterday';
    if (difference.inDays < 7) return '${difference.inDays} days ago';

    final local = created.toLocal();
    final sameYear = local.year == DateTime.now().year;
    final date = '${_months[local.month - 1]} ${local.day}';
    return sameYear ? date : '$date, ${local.year}';
  }

  AppNotification copyWith({bool? isRead}) => AppNotification(
        id: id,
        type: type,
        title: title,
        message: message,
        observationId: observationId,
        taskId: taskId,
        isRead: isRead ?? this.isRead,
        createdAt: createdAt,
      );

  factory AppNotification.fromJson(Map<String, dynamic> json) => AppNotification(
        id: json['id'] as String,
        type: NotificationType.fromApiValue(json['type']),
        title: json['title'] as String? ?? '',
        message: json['message'] as String? ?? '',
        observationId: json['observationId'] as String?,
        taskId: json['taskId'] as String?,
        isRead: json['isRead'] as bool? ?? false,
        createdAt: DateTime.tryParse('${json['createdAt']}')?.toLocal(),
      );
}

class NotificationFeed {
  const NotificationFeed({required this.notifications, required this.unreadCount});

  final List<AppNotification> notifications;
  final int unreadCount;

  factory NotificationFeed.fromJson(Map<String, dynamic> json) => NotificationFeed(
        notifications: (json['notifications'] as List<dynamic>? ?? const [])
            .map((e) => AppNotification.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
        unreadCount: json['unreadCount'] as int? ?? 0,
      );
}
