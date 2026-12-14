import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/utils/program_publish_review.dart';

void main() {
  group('publishStatusFromApiMap', () {
    test('reads camelCase only (no snake_case legacy)', () {
      expect(publishStatusFromApiMap({'publishStatus': 'pending'}), 'pending');
      // Legacy snake_case keys are intentionally ignored.
      expect(publishStatusFromApiMap({'publish_status': 'pending'}), '');
    });
  });

  group('parseProgramStoreReviewPhase', () {
    test(
      'approved means live on store (backend sets published on approve)',
      () {
        expect(
          parseProgramStoreReviewPhase(
            published: false,
            publishStatus: 'approved',
          ),
          ProgramStoreReviewPhase.published,
        );
        expect(
          parseProgramStoreReviewPhase(
            published: true,
            publishStatus: 'approved',
          ),
          ProgramStoreReviewPhase.published,
        );
      },
    );

    test('pending is shown before published flag', () {
      expect(
        parseProgramStoreReviewPhase(
          published: false,
          publishStatus: 'pending',
        ),
        ProgramStoreReviewPhase.pending,
      );
    });
  });

  group('programLibraryReviewChipFor', () {
    test('shows In review for pending owned app', () {
      const program = Program(id: 'p1', name: 'Test', publishStatus: 'pending');
      final chip = programLibraryReviewChipFor(program);
      expect(chip?.label, 'Wait for review');
      expect(programShowsLibraryReviewChip(program), isTrue);
    });

    test('hides chip for approved live apps', () {
      const approved = Program(
        id: 'p2',
        name: 'Test',
        published: true,
        publishStatus: 'approved',
      );
      expect(programLibraryReviewChipFor(approved), isNull);
      expect(programShowsLibraryReviewChip(approved), isFalse);
    });

    test('hides chip for draft and live published apps', () {
      const draft = Program(id: 'p1', name: 'Test', publishStatus: 'draft');
      const live = Program(
        id: 'p3',
        name: 'Test',
        published: true,
        publishStatus: 'approved',
      );
      expect(programLibraryReviewChipFor(draft), isNull);
      expect(programLibraryReviewChipFor(live), isNull);
    });

    test('hides chip for forked installs', () {
      const program = Program(
        id: 'p1',
        name: 'Test',
        forkedFromId: 'store1',
        publishStatus: 'pending',
      );
      expect(programLibraryReviewChipFor(program), isNull);
    });
  });
}
