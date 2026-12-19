import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/repositories/programs_repository.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/providers/program_index_provider.dart';
import 'package:noa/features/programs/providers/program_provider.dart';
import 'package:noa/features/programs/providers/programs_catalog_loader.dart';

/// No disk: starts empty.
class _EmptyPrograms extends ProgramsNotifier {
  @override
  ProgramsState build() => const ProgramsState(
    programsById: {},
    mapping: TriggerMapping(
      doubleTapProgramId: null,
      longPressProgramId: null,
      holdProgramId: null,
      patternMaxIntervalMs: 400,
      patterns: <PatternBinding>[],
    ),
  );
}

Map<String, dynamic> _row(String id, [String? name]) => {
  'id': id,
  'name': name ?? 'App $id',
  'description': '',
};

/// [index] null = a server without `/index/`; [pages] are 1-based.
class _FakeRepo implements ProgramsRepository {
  _FakeRepo({this.index, this.pages = const [], this.fullList = const []});

  final List<Map<String, dynamic>>? index;
  final List<List<Map<String, dynamic>>> pages;
  final List<Map<String, dynamic>> fullList;
  final pageCalls = <int>[];
  var fullListCalls = 0;

  @override
  Future<List<Map<String, dynamic>>?> listProgramIndex() async => index;

  @override
  Future<ProgramListPage> listProgramsPage({
    required int page,
    String search = '',
  }) async {
    pageCalls.add(page);
    return ProgramListPage(
      items: page <= pages.length ? pages[page - 1] : const [],
      hasMore: page < pages.length,
    );
  }

  @override
  Future<List<Map<String, dynamic>>> listPrograms() async {
    fullListCalls++;
    return fullList;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ProviderContainer _container(_FakeRepo repo) {
  final c = ProviderContainer(
    overrides: [
      programsRepositoryProvider.overrideWithValue(repo),
      programsNotifierProvider.overrideWith(_EmptyPrograms.new),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

Set<String> _loadedIds(ProviderContainer c) =>
    c.read(programsNotifierProvider).programsById.keys.toSet();

Set<String> _allIds(ProviderContainer c) => {
  for (final e in c.read(allProgramEntriesProvider)) e.id,
};

void main() {
  test('loads the whole index but only the first page of full rows', () async {
    final repo = _FakeRepo(
      index: [for (var i = 1; i <= 4; i++) _row('$i')],
      pages: [
        [_row('1'), _row('2')],
        [_row('3'), _row('4')],
      ],
    );
    final c = _container(repo);
    await c.read(programsCatalogLoaderProvider.future);

    expect(_loadedIds(c), {'1', '2'});
    expect(_allIds(c), {'1', '2', '3', '4'});
    expect(c.read(ownProgramsPagerProvider).hasMore, isTrue);
    expect(repo.fullListCalls, 0);

    await c.read(ownProgramsPagerProvider.notifier).loadMore();
    expect(_loadedIds(c), {'1', '2', '3', '4'});
    expect(c.read(ownProgramsPagerProvider).hasMore, isFalse);
    expect(repo.pageCalls, [1, 2]);
  });

  test('a server without the index gets the full list as before', () async {
    final repo = _FakeRepo(fullList: [_row('a'), _row('b')]);
    final c = _container(repo);
    await c.read(programsCatalogLoaderProvider.future);

    expect(_loadedIds(c), {'a', 'b'});
    expect(_allIds(c), {'a', 'b'});
    expect(c.read(ownProgramsPagerProvider).hasMore, isFalse);
    expect(repo.pageCalls, isEmpty);
  });

  test(
    'a refresh keeps loaded apps and drops ones deleted elsewhere',
    () async {
      final repo = _FakeRepo(
        index: [_row('1'), _row('2')],
        pages: [
          [_row('1')],
        ],
      );
      final c = _container(repo);
      final programs = c.read(programsNotifierProvider.notifier);
      programs.mergeProgramsFromRemote([
        parseProgramFromMap(_row('2'), '2'),
        parseProgramFromMap(_row('gone'), 'gone'),
      ]);
      await c.read(programsCatalogLoaderProvider.future);

      expect(_loadedIds(c), {'1', '2'});
    },
  );

  test('deleting an app takes it out of the voice list too', () async {
    final repo = _FakeRepo(
      index: [_row('1'), _row('2')],
      pages: [
        [_row('1')],
      ],
    );
    final c = _container(repo);
    await c.read(programsCatalogLoaderProvider.future);
    c.read(programsNotifierProvider.notifier).removeProgram('2');
    expect(_allIds(c), {'1'});
  });

  test(
    'name check sees apps not loaded yet, and a loaded rename wins',
    () async {
      final repo = _FakeRepo(
        index: [_row('1', 'Sign Reader'), _row('2', 'Weather')],
        pages: [
          [_row('1', 'Sign Reader')],
        ],
      );
      final c = _container(repo);
      await c.read(programsCatalogLoaderProvider.future);
      final programs = c.read(programsNotifierProvider.notifier);

      expect(programs.isNameDuplicate('weather'), isTrue);
      // Renamed on this phone: the old index name is free again.
      programs.mergeProgramsFromRemote([
        parseProgramFromMap(_row('1', 'Text Reader'), '1'),
      ]);
      expect(programs.isNameDuplicate('Sign Reader'), isFalse);
      expect(programs.isNameDuplicate('Text Reader'), isTrue);
    },
  );
}
