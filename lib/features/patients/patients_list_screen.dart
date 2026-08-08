import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:medsync/core/db/database_provider.dart';
import 'package:medsync/core/search/smart_search_parser.dart';

// ---------------------------------------------------------------------------
// Providers
// ---------------------------------------------------------------------------

/// Search query string — updated as the user types.
final _searchQueryProvider = NotifierProvider<_SearchQueryNotifier, String>(
  _SearchQueryNotifier.new,
);

class _SearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void set(String query) => state = query;
}

/// Reactive patient list — dispatches to the correct DAO based on the
/// parsed [SearchIntent], or falls back to plain name/phone search.
/// Uses [StreamProvider] so the list updates in real time when patients
/// are inserted or deleted without any manual refresh.
final _filteredPatientsProvider =
    StreamProvider.autoDispose.family<List<Patient>, String>((ref, query) {
  final db = ref.watch(databaseProvider);
  final intent = SmartSearchParser.parse(query.trim());

  return switch (intent) {
    PlainSearchIntent(query: final q) when q.isEmpty =>
      db.patientsDao.watchAllPatients(),
    PlainSearchIntent(query: final q) =>
      db.patientsDao.watchSearchByNameOrPhone(q),
    // Complex AI-driven queries don't have stream variants — wrap as one-shot
    // stream so the type stays consistent. These refresh whenever the query
    // string changes (e.g. user re-types), which is sufficient.
    ConditionSearchIntent(condition: final c) =>
      Stream.fromFuture(db.patientsDao.searchByCondition(c)),
    DiabeticWithBpIntent(threshold: final t) =>
      Stream.fromFuture(db.patientsDao.searchDiabeticWithBpAbove(t)),
    HypertensiveIntent() =>
      Stream.fromFuture(db.patientsDao.searchHypertensive()),
  };
});

// ---------------------------------------------------------------------------
// Screen
// ---------------------------------------------------------------------------

class PatientsListScreen extends ConsumerStatefulWidget {
  const PatientsListScreen({super.key});

  @override
  ConsumerState<PatientsListScreen> createState() =>
      _PatientsListScreenState();
}

class _PatientsListScreenState extends ConsumerState<PatientsListScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final searchQuery = ref.watch(_searchQueryProvider);
    final patientsAsync = ref.watch(_filteredPatientsProvider(searchQuery));
    final theme = Theme.of(context);

    final intent = SmartSearchParser.parse(searchQuery.trim());
    final filterLabel = SmartSearchParser.activeFilterLabel(intent);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Patients'),
        centerTitle: false,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back to Home',
          onPressed: () => context.go('/home'),
        ),
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(filterLabel != null ? 112 : 64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('patient_search_field'),
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    hintText:
                        'Search by name, phone, or "diabetic patients"…',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchCtrl.clear();
                              ref
                                  .read(_searchQueryProvider.notifier)
                                  .set('');
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: theme.colorScheme.surfaceContainerHighest,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  onChanged: (v) =>
                      ref.read(_searchQueryProvider.notifier).set(v),
                ),
                // ── Active smart-filter chip ─────────────────────────────
                if (filterLabel != null) ...[
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Chip(
                      avatar: Icon(
                        Icons.auto_awesome_rounded,
                        size: 16,
                        color: theme.colorScheme.primary,
                      ),
                      label: Text(
                        filterLabel,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      backgroundColor: theme.colorScheme.primaryContainer,
                      padding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('patient_list_fab'),
        onPressed: () => context.push('/patients/new'),
        icon: const Icon(Icons.person_add_rounded),
        label: const Text('New Patient'),
      ),
      body: patientsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline_rounded,
                    size: 48,
                    color: Theme.of(context).colorScheme.error),
                const SizedBox(height: 12),
                Text(
                  'Could not load patients',
                  style: Theme.of(context).textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  'Please restart the app or contact support.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
        data: (patients) {
          if (patients.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.people_outline,
                    size: 64,
                    color:
                        theme.colorScheme.onSurfaceVariant.withAlpha(100),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    searchQuery.isEmpty
                        ? 'No patients yet.\nTap + to register one.'
                        : 'No patients found.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            itemCount: patients.length,
            separatorBuilder: (ctx, idx) => const SizedBox(height: 4),
            itemBuilder: (context, index) {
              final p = patients[index];
              return _PatientTile(patient: p);
            },
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Patient list tile
// ---------------------------------------------------------------------------

class _PatientTile extends StatelessWidget {
  const _PatientTile({required this.patient});

  final Patient patient;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtitle = [
      if (patient.age != null) '${patient.age} yrs',
      if (patient.village != null && patient.village!.isNotEmpty)
        patient.village!,
    ].join(' · ');

    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.push('/patients/${patient.id}'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: theme.colorScheme.primaryContainer,
                child: Text(
                  patient.name.isNotEmpty
                      ? patient.name[0].toUpperCase()
                      : '?',
                  style: TextStyle(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      patient.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  color: theme.colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
