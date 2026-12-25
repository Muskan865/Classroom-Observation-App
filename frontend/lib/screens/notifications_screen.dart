import 'dart:async';

import 'package:flutter/material.dart';

import '../models/app_notification.dart';
import '../services/notification_service.dart';
import '../theme.dart';

const _ink = Color(0xFF1A1D26);
const _border = Color(0xFFE8EAF1);
const _unreadTint = Color(0xFFF5F7FF);
const _unreadBorder = Color(0xFFDCE4FA);

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, this.onUnreadChanged, this.onOpen});

  /// Reports the unread count whenever it changes, so a shell showing a badge
  /// can stay in step without polling. Optional — a shell that shows no badge
  /// passes nothing and behaves exactly as before.
  final ValueChanged<int>? onUnreadChanged;

  /// Opens whatever a tapped notification refers to. Optional, and for the
  /// same reason: a role whose alerts have nowhere to go passes nothing, and
  /// tapping stays mark-as-read only.
  final ValueChanged<AppNotification>? onOpen;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late Future<NotificationFeed> _future = _load();

  List<AppNotification>? _items;
  int _unreadCount = 0;

  /// Single place the count changes, so the badge callback cannot be missed
  /// by one of the three paths that move it.
  void _setUnread(int value) {
    _unreadCount = value;
    widget.onUnreadChanged?.call(value);
  }

  Future<NotificationFeed> _load() async {
    final feed = await NotificationService.instance.fetch();
    if (mounted) {
      setState(() {
        _items = [...feed.notifications];
        _setUnread(feed.unreadCount);
      });
    }
    return feed;
  }

  Future<void> _refresh() {
    final future = _load();
    setState(() {
      _future = future;
    });
    return future.then<void>((_) {}, onError: (Object _) {});
  }

  Future<void> _markRead(AppNotification notification) async {
    if (notification.isRead) return;

    final items = _items;
    if (items == null) return;

    final index = items.indexWhere((n) => n.id == notification.id);
    if (index == -1) return;

    setState(() {
      items[index] = notification.copyWith(isRead: true);
      _setUnread((_unreadCount - 1).clamp(0, items.length));
    });

    try {
      await NotificationService.instance.markRead(notification.id);
    } catch (_) {
      await _refresh();
    }
  }

  Future<void> _markAllRead() async {
    final items = _items;
    if (items == null || _unreadCount == 0) return;

    setState(() {
      for (var i = 0; i < items.length; i++) {
        items[i] = items[i].copyWith(isRead: true);
      }
      _setUnread(0);
    });

    try {
      await NotificationService.instance.markAllRead();
    } catch (_) {
      await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _Header(unreadCount: _unreadCount, onMarkAllRead: _markAllRead),
        Expanded(
          child: RefreshIndicator(
            color: kNavy,
            onRefresh: _refresh,
            child: FutureBuilder<NotificationFeed>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting &&
                    _items == null) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (snapshot.hasError && _items == null) {
                  return _Scrollable(
                    child: Column(
                      children: [
                        const Icon(Icons.cloud_off_outlined,
                            size: 32, color: kLabelGrey),
                        const SizedBox(height: 12),
                        Text(
                          '${snapshot.error}',
                          textAlign: TextAlign.center,
                          style:
                              const TextStyle(fontSize: 13, color: kLabelGrey),
                        ),
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: _refresh,
                          child: const Text('Try again'),
                        ),
                      ],
                    ),
                  );
                }

                final items = _items ?? const <AppNotification>[];
                if (items.isEmpty) {
                  return const _Scrollable(
                    child: Column(
                      children: [
                        Icon(Icons.notifications_none,
                            size: 32, color: kLabelGrey),
                        SizedBox(height: 12),
                        Text(
                          'No notifications yet.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: kLabelGrey),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  itemCount: items.length,
                  itemBuilder: (context, i) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _NotificationCard(
                      notification: items[i],
                      // Marking read is optimistic, so opening does not wait
                      // on the round trip that records it.
                      onTap: () {
                        final notification = items[i];
                        unawaited(_markRead(notification));
                        widget.onOpen?.call(notification);
                      },
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.unreadCount, required this.onMarkAllRead});

  final int unreadCount;
  final VoidCallback onMarkAllRead;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: EdgeInsets.fromLTRB(
          16, MediaQuery.of(context).padding.top + 12, 8, 12),
      child: Row(
        children: [
          const Text(
            'Notifications',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          if (unreadCount > 0) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: kNavy,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '$unreadCount',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ],
          const Spacer(),
          if (unreadCount > 0)
            TextButton(
              onPressed: onMarkAllRead,
              style: TextButton.styleFrom(
                foregroundColor: kNavy,
                textStyle:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
              child: const Text('Mark all read'),
            ),
        ],
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({required this.notification, required this.onTap});

  final AppNotification notification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final unread = !notification.isRead;

    return Material(
      color: unread ? _unreadTint : Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: unread ? _unreadBorder : _border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 34,
                width: 34,
                decoration: BoxDecoration(
                  color: notification.type.tint,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  notification.type.icon,
                  size: 17,
                  color: notification.type.accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      notification.title,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.35,
                        fontWeight: unread ? FontWeight.w700 : FontWeight.w600,
                        color: unread ? _ink : kLabelGrey,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      notification.timeAgo,
                      style: const TextStyle(fontSize: 11.5, color: kLabelGrey),
                    ),
                  ],
                ),
              ),
              if (unread) ...[
                const SizedBox(width: 10),
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  height: 8,
                  width: 8,
                  decoration: const BoxDecoration(
                    color: kNavy,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Scrollable extends StatelessWidget {
  const _Scrollable({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Kept scrollable so pull-to-refresh still works when there is no list.
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 64),
      children: [child],
    );
  }
}
