import 'package:flutter_test/flutter_test.dart';
import 'package:kaam/database/firestore_database_service.dart';

void main() {
  test('deterministic chat id is stable and order-independent for two UIDs', () {
    final a = FirestoreDatabaseService.deterministicChatIdForParticipants(['uidB', 'uidA']);
    final b = FirestoreDatabaseService.deterministicChatIdForParticipants(['uidA', 'uidB']);
    final c = FirestoreDatabaseService.deterministicChatIdForParticipants([' uidA ', 'uidB', 'uidA']);
    expect(a, 'chat_uidA_uidB');
    expect(b, a);
    expect(c, a);
  });
}
