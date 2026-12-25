import 'package:flutter/material.dart';

import '../models/managed_user.dart';
import '../models/user_role.dart';
import '../services/user_management_service.dart';
import '../theme.dart';
import '../widgets/teacher_classes_sheet.dart';
import '../widgets/user_form_sheet.dart';

const _ink = Color(0xFF1A1D26);
const _border = Color(0xFFE8EAF1);

/// Tabs in display order. The label is the product wording, the role is what
/// the backend stores — the UI's "Observer" is the backend's `supervisor`.
const _tabs = [
  (label: 'Teachers', role: UserRole.teacher),
  (label: 'Observers', role: UserRole.supervisor),
  (label: 'Coordinators', role: UserRole.coordinator),
];

class UserManagementScreen extends StatefulWidget {
  const UserManagementScreen({super.key});

  @override
  State<UserManagementScreen> createState() => _UserManagementScreenState();
}

class _UserManagementScreenState extends State<UserManagementScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _controller =
      TabController(length: _tabs.length, vsync: this);

  final _searchController = TextEditingController();

  /// Bumped after any change so every tab rebuilds with a fresh request.
  int _version = 0;

  /// Search text and the active/deactivated choice live here rather than per
  /// tab, so switching tabs keeps whatever the coordinator was looking for.
  String _search = '';
  bool _showActive = true;

  @override
  void dispose() {
    _controller.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _reload() => setState(() => _version++);

  Future<void> _addUser() async {
    final saved = await showUserFormSheet(
      context,
      initialRole: _tabs[_controller.index].role,
    );
    if (saved != true) return;

    // A new account is always active, so show the list it landed in.
    setState(() => _showActive = true);
    _reload();
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('User added')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        foregroundColor: _ink,
        title: const Text(
          'User Management',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: _addUser,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add User'),
              style: FilledButton.styleFrom(
                backgroundColor: kNavy,
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(19),
                ),
                textStyle:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Container(
            color: Colors.white,
            child: TabBar(
              controller: _controller,
              labelColor: kNavy,
              unselectedLabelColor: kLabelGrey,
              indicatorColor: kNavy,
              indicatorSize: TabBarIndicatorSize.tab,
              labelStyle:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              unselectedLabelStyle:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              tabs: [for (final tab in _tabs) Tab(text: tab.label)],
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          _Toolbar(
            controller: _searchController,
            onSearchChanged: (value) => setState(() => _search = value),
            showActive: _showActive,
            onShowActiveChanged: (value) => setState(() => _showActive = value),
          ),
          Expanded(
            child: TabBarView(
              controller: _controller,
              children: [
                for (final tab in _tabs)
                  _UserList(
                    key: ValueKey('${tab.role.apiValue}-$_version'),
                    role: tab.role,
                    search: _search,
                    showActive: _showActive,
                    onChanged: _reload,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UserList extends StatefulWidget {
  const _UserList({
    super.key,
    required this.role,
    required this.search,
    required this.showActive,
    required this.onChanged,
  });

  final UserRole role;
  final String search;

  /// True shows the active accounts, false the deactivated ones.
  final bool showActive;
  final VoidCallback onChanged;

  @override
  State<_UserList> createState() => _UserListState();
}

class _UserListState extends State<_UserList> {
  late Future<List<ManagedUser>> _future = _load();

  /// Both halves are fetched once and split below, so flipping the switch or
  /// typing never costs a request.
  Future<List<ManagedUser>> _load() => UserManagementService.instance
      .list(widget.role.apiValue, includeInactive: true);

  /// The loaded accounts narrowed to the switch and the search text.
  List<ManagedUser> _visible(List<ManagedUser> users) {
    final query = widget.search.trim().toLowerCase();

    return users.where((user) {
      if (user.isActive != widget.showActive) return false;
      if (query.isEmpty) return true;
      return user.name.toLowerCase().contains(query) ||
          user.email.toLowerCase().contains(query) ||
          (user.phone ?? '').toLowerCase().contains(query) ||
          user.subtitle.toLowerCase().contains(query);
    }).toList(growable: false);
  }

  String get _emptyMessage {
    final plural = '${widget.role.label.toLowerCase()}s';
    final query = widget.search.trim();
    if (query.isNotEmpty) return 'No $plural match “$query”.';
    return widget.showActive ? 'No $plural yet.' : 'No deactivated $plural.';
  }

  Future<void> _refresh() {
    final future = _load();
    setState(() {
      _future = future;
    });
    return future.then<void>((_) {}, onError: (Object _) {});
  }

  Future<void> _edit(ManagedUser user) async {
    final saved = await showUserFormSheet(context, user: user);
    if (saved != true) return;

    widget.onChanged();
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('User updated')));
    }
  }

  /// Which classes a teacher holds. Nothing else in the app can set these,
  /// so this is the only route from a new teacher to an observable class.
  Future<void> _editClasses(ManagedUser user) async {
    final saved = await showTeacherClassesSheet(context, teacher: user);
    if (saved != true) return;

    widget.onChanged();
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Classes updated')));
    }
  }

  /// Puts a deactivated account back in service. The reverse of the
  /// deactivation `_delete` falls back to, so it is offered in that action's
  /// place while the account is off.
  Future<void> _reactivate(ManagedUser user) async {
    try {
      await UserManagementService.instance.update(user.id, isActive: true);
      widget.onChanged();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${user.name} was reactivated')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _delete(ManagedUser user) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove user?'),
        content: Text(
          '${user.name} will be removed. If they already appear in '
          'observation records, the account is deactivated instead so the '
          'history stays intact.',
          style: const TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFC0392B)),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      final message = await UserManagementService.instance.remove(user.id);
      widget.onChanged();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: kNavy,
      onRefresh: _refresh,
      child: FutureBuilder<List<ManagedUser>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return _Centered(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off_outlined,
                      size: 32, color: kLabelGrey),
                  const SizedBox(height: 12),
                  Text(
                    '${snapshot.error}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, color: kLabelGrey),
                  ),
                  const SizedBox(height: 12),
                  TextButton(onPressed: _refresh, child: const Text('Try again')),
                ],
              ),
            );
          }

          final users = _visible(snapshot.data ?? const <ManagedUser>[]);
          if (users.isEmpty) {
            return _Centered(
              child: Text(
                _emptyMessage,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: kLabelGrey),
              ),
            );
          }

          return ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            itemCount: users.length,
            itemBuilder: (context, i) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _UserCard(
                user: users[i],
                onEdit: () => _edit(users[i]),
                onDelete: () => _delete(users[i]),
                onReactivate: () => _reactivate(users[i]),
                onClasses: () => _editClasses(users[i]),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Search box and the active/deactivated switch, shared by all three tabs.
class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.controller,
    required this.onSearchChanged,
    required this.showActive,
    required this.onShowActiveChanged,
  });

  final TextEditingController controller;
  final ValueChanged<String> onSearchChanged;
  final bool showActive;
  final ValueChanged<bool> onShowActiveChanged;

  static const _options = [
    (label: 'Active', active: true),
    (label: 'Deactivated', active: false),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        children: [
          TextField(
            controller: controller,
            onChanged: onSearchChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search name, email or campus...',
              prefixIcon: const Icon(Icons.search, size: 20),
              fillColor: kPageBg,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              suffixIcon: controller.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        controller.clear();
                        onSearchChanged('');
                      },
                    ),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFFE6E9F2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                for (final option in _options)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => onShowActiveChanged(option.active),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        decoration: BoxDecoration(
                          color:
                              showActive == option.active ? Colors.white : null,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          option.label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: showActive == option.active
                                ? kNavy
                                : kLabelGrey,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UserCard extends StatelessWidget {
  const _UserCard({
    required this.user,
    required this.onEdit,
    required this.onDelete,
    required this.onReactivate,
    required this.onClasses,
  });

  final ManagedUser user;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onReactivate;
  final VoidCallback onClasses;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          Container(
            height: 40,
            width: 40,
            decoration: const BoxDecoration(
              color: Color(0xFFEFF1F6),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.person_outline, size: 20, color: kLabelGrey),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: kNavy,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  user.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: kLabelGrey),
                ),
              ],
            ),
          ),
          if (user.role != UserRole.coordinator.apiValue) ...[
            Text(
              '${user.observationCount} obs',
              style: const TextStyle(fontSize: 12, color: kLabelGrey),
            ),
            const SizedBox(width: 10),
          ],
          if (user.role == UserRole.teacher.apiValue) ...[
            _IconAction(
              icon: Icons.menu_book_outlined,
              tint: const Color(0xFFF1ECFF),
              accent: const Color(0xFF6B4FD0),
              tooltip: 'Classes',
              onPressed: onClasses,
            ),
            const SizedBox(width: 8),
          ],
          _IconAction(
            icon: Icons.edit_outlined,
            tint: const Color(0xFFEAF0FF),
            accent: const Color(0xFF2F5FD0),
            tooltip: 'Edit',
            onPressed: onEdit,
          ),
          const SizedBox(width: 8),
          if (user.isActive)
            _IconAction(
              icon: Icons.delete_outline,
              tint: const Color(0xFFFDECEC),
              accent: const Color(0xFFE04B4B),
              tooltip: 'Remove',
              onPressed: onDelete,
            )
          else
            _IconAction(
              icon: Icons.restore,
              tint: const Color(0xFFE7F7EF),
              accent: const Color(0xFF1E7A4F),
              tooltip: 'Reactivate',
              onPressed: onReactivate,
            ),
        ],
      ),
    );
  }
}

class _IconAction extends StatelessWidget {
  const _IconAction({
    required this.icon,
    required this.tint,
    required this.accent,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final Color tint;
  final Color accent;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: tint,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(9),
          child: SizedBox(
            height: 34,
            width: 34,
            child: Icon(icon, size: 17, color: accent),
          ),
        ),
      ),
    );
  }
}

class _Centered extends StatelessWidget {
  const _Centered({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Kept scrollable so pull-to-refresh works on an empty or failed list.
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 80),
      children: [child],
    );
  }
}
