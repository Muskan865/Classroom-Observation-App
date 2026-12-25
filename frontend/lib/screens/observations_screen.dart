import 'dart:async';

import 'package:flutter/material.dart';

import '../models/managed_user.dart';
import '../models/observation_summary.dart';
import '../services/observation_task_service.dart';
import '../services/user_management_service.dart';
import '../theme.dart';

const _ink = Color(0xFF1A1D26);
const _border = Color(0xFFE8EAF1);

class ObservationsScreen extends StatefulWidget {
  const ObservationsScreen({super.key});

  @override
  State<ObservationsScreen> createState() => _ObservationsScreenState();
}

class _ObservationsScreenState extends State<ObservationsScreen> {
  final _searchController = TextEditingController();
  Timer? _debounce;

  late Future<List<ObservationSummary>> _future = _load();
  late final Future<List<Branch>> _branches =
      UserManagementService.instance.branches();

  String _search = '';
  String? _branchId;
  ObservationStatus? _status;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<List<ObservationSummary>> _load() => ObservationTaskService.instance
      .list(search: _search, branchId: _branchId, status: _status);

  void _reload() {
    final future = _load();
    setState(() {
      _future = future;
    });
  }

  Future<void> _refresh() {
    final future = _load();
    setState(() {
      _future = future;
    });
    return future.then<void>((_) {}, onError: (Object _) {});
  }

  /// Typing hits the API, so wait for a pause before querying. The immediate
  /// setState is what shows and hides the clear button.
  void _onSearchChanged(String value) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted || value == _search) return;
      _search = value;
      _reload();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _TopBar(
          controller: _searchController,
          onChanged: _onSearchChanged,
          branches: _branches,
          branchId: _branchId,
          status: _status,
          onBranchSelected: (id) {
            setState(() => _branchId = id);
            _reload();
          },
          onStatusSelected: (status) {
            setState(() => _status = status);
            _reload();
          },
        ),
        Expanded(
          child: RefreshIndicator(
            color: kNavy,
            onRefresh: _refresh,
            child: FutureBuilder<List<ObservationSummary>>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (snapshot.hasError) {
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

                final results = snapshot.data ?? const <ObservationSummary>[];
                if (results.isEmpty) {
                  return const _Scrollable(
                    child: Text(
                      'No observations match these filters.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: kLabelGrey),
                    ),
                  );
                }

                return ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  itemCount: results.length + 1,
                  itemBuilder: (context, i) {
                    if (i == 0) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          '${results.length} '
                          '${results.length == 1 ? 'result' : 'results'}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: kLabelGrey,
                          ),
                        ),
                      );
                    }

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _ObservationCard(observation: results[i - 1]),
                    );
                  },
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.controller,
    required this.onChanged,
    required this.branches,
    required this.branchId,
    required this.status,
    required this.onBranchSelected,
    required this.onStatusSelected,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final Future<List<Branch>> branches;
  final String? branchId;
  final ObservationStatus? status;
  final ValueChanged<String?> onBranchSelected;
  final ValueChanged<ObservationStatus?> onStatusSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: EdgeInsets.fromLTRB(
          16, MediaQuery.of(context).padding.top + 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Observations',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: controller,
            onChanged: onChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search teacher, grade or subject...',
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
                        onChanged('');
                      },
                    ),
            ),
          ),
          const SizedBox(height: 12),
          FutureBuilder<List<Branch>>(
            future: branches,
            builder: (context, snapshot) {
              final campuses = snapshot.data ?? const <Branch>[];
              return _ChipRow(
                chips: [
                  (label: 'All Campuses', selected: branchId == null, onTap: () => onBranchSelected(null)),
                  for (final branch in campuses)
                    (
                      label: branch.name.replaceAll(' Campus', ''),
                      selected: branchId == branch.id,
                      onTap: () => onBranchSelected(branch.id),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          _ChipRow(
            chips: [
              (label: 'All', selected: status == null, onTap: () => onStatusSelected(null)),
              // No Draft chip: an unsubmitted write-up is the observer's own
              // work in progress, and this list never returns one.
              for (final value in ObservationStatus.values)
                if (value != ObservationStatus.draft)
                  (
                    label: value.label,
                    selected: status == value,
                    onTap: () => onStatusSelected(value),
                  ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChipRow extends StatelessWidget {
  const _ChipRow({required this.chips});

  final List<({String label, bool selected, VoidCallback onTap})> chips;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final chip in chips)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: GestureDetector(
                onTap: chip.onTap,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: chip.selected ? kNavy : Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: chip.selected ? kNavy : _border,
                    ),
                  ),
                  child: Text(
                    chip.label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: chip.selected ? Colors.white : kLabelGrey,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ObservationCard extends StatelessWidget {
  const _ObservationCard({required this.observation});

  final ObservationSummary observation;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 36,
            width: 36,
            decoration: const BoxDecoration(
              color: Color(0xFFEFF1F6),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.person_outline, size: 18, color: kLabelGrey),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        observation.teacherName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: kNavy,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _StatusBadge(status: observation.status),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  observation.classLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, color: _ink),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.event_outlined, size: 13, color: kLabelGrey),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        '${observation.dateCaption} ${observation.dateLabel}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, color: kLabelGrey),
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Icon(Icons.place_outlined, size: 13, color: kLabelGrey),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        observation.branchName.replaceAll(' Campus', ''),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, color: kLabelGrey),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Observer · ${observation.observerName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, color: kLabelGrey),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final ObservationStatus status;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: status.tint,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: status.accent,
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
