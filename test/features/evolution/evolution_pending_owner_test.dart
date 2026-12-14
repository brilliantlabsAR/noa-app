import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/evolution/services/evolution_pending_store.dart';

void main() {
  const record = {'question_id': 7, 'evolution_level': 2, 'submitted': false};

  test("another account's pending question is ignored", () {
    final json = {...record, evolutionRecordOwnerKey: 'user_a'};
    expect(evolutionRecordForUser(json, 'user_b'), isNull);
    expect(evolutionRecordForUser(json, null), isNull);
  });

  test('own pending question is restored', () {
    final json = {...record, evolutionRecordOwnerKey: 'user_a'};
    expect(evolutionRecordForUser(json, 'user_a')?.questionId, 7);
  });

  test('record from before the owner field is kept', () {
    expect(evolutionRecordForUser(record, 'user_a')?.questionId, 7);
  });
}
