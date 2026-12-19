import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/repositories/programs_repository.dart';
import 'package:noa/features/programs/providers/published_programs_provider.dart';

/// Serves [pages] (1-based) and records each call.
class _FakeRepo implements ProgramsRepository {
  _FakeRepo(this.pages);

  final Map<String, List<List<String>>> pages;
  final calls = <({int page, String search})>[];

  @override
  Future<ProgramListPage> listPublishedProgramsPage({
    required int page,
    int pageSize = ProgramsRepository.storePageSize,
    String search = '',
  }) async {
    calls.add((page: page, search: search));
    final all = pages[search] ?? const [];
    final ids = page <= all.length ? all[page - 1] : const <String>[];
    return ProgramListPage(
      items: [
        for (final id in ids) {'id': id, 'name': 'App $id'},
      ],
      hasMore: page < all.length,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('ProgramListPage.fromResponse', () {
    test('a paged body', () {
      final page = ProgramListPage.fromResponse({
        'count': 3,
        'next': 'http://x/?page=2',
        'results': [
          {'id': 'a'},
          'junk',
        ],
      });
      expect(page.items.map((e) => e['id']), ['a']);
      expect(page.hasMore, isTrue);
      expect(page.count, 3);
    });

    test('a bare list from a server without paging is one last page', () {
      final page = ProgramListPage.fromResponse([
        {'id': 'a'},
        {'id': 'b'},
      ]);
      expect(page.items, hasLength(2));
      expect(page.hasMore, isFalse);
    });
  });

  group('store catalog', () {
    late _FakeRepo repo;
    late ProviderContainer container;

    setUp(() {
      repo = _FakeRepo({
        '': [
          ['1', '2'],
          ['2', '3'],
          ['4'],
        ],
        'sign': [
          ['9'],
        ],
      });
      container = ProviderContainer(
        overrides: [programsRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
    });

    List<String> ids() => [
      for (final p
          in container.read(publishedProgramsCatalogProvider).requireValue)
        p.id,
    ];

    test('loads page by page without repeats, then stops', () async {
      await container.read(publishedProgramsCatalogProvider.future);
      expect(ids(), ['1', '2']);
      expect(container.read(storePagingProvider).hasMore, isTrue);

      final catalog = container.read(publishedProgramsCatalogProvider.notifier);
      await catalog.loadMore();
      expect(ids(), ['1', '2', '3']);
      await catalog.loadMore();
      expect(ids(), ['1', '2', '3', '4']);
      expect(container.read(storePagingProvider).hasMore, isFalse);

      await catalog.loadMore();
      expect(repo.calls, hasLength(3));
    });

    test('search asks the server and starts again from page 1', () async {
      await container.read(publishedProgramsCatalogProvider.future);
      final catalog = container.read(publishedProgramsCatalogProvider.notifier);
      await catalog.setSearch('  sign ');
      expect(ids(), ['9']);
      expect(repo.calls.last, (page: 1, search: 'sign'));
      expect(container.read(storePagingProvider).hasMore, isFalse);

      await catalog.setSearch('');
      expect(ids(), ['1', '2']);
    });
  });
}
