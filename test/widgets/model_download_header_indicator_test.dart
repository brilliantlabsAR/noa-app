import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/providers/model_download_ring_provider.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_ui_provider.dart';
import 'package:noa/features/ai_models/services/model_prefetch_progress.dart';
import 'package:noa/services/voice/session_connect_model_gate.dart';
import 'package:noa/widgets/model_download_header_indicator.dart';

class _FakeUi extends Notifier<ModelPrefetchUiState> {
  @override
  ModelPrefetchUiState build() => const ModelPrefetchUiState();

  void set(ModelPrefetchUiState next) => state = next;
}

final _fakeUiProvider = NotifierProvider<_FakeUi, ModelPrefetchUiState>(
  _FakeUi.new,
);

ModelPrefetchUiState _ui({
  int voice = 0,
  int vision = 0,
  bool visionActive = false,
}) {
  return ModelPrefetchUiState(
    voiceDetail: PrefetchProgressDetail(aggregatePercent: voice),
    visionDetail: PrefetchProgressDetail(aggregatePercent: vision),
    visionActive: visionActive,
  );
}

/// The ring's number for the fake UI state: vision's once vision is in play,
/// else voice's. The real per-model rule is covered by
/// session_connect_model_gate_split_test; here only show / hide / check.
ModelDownloadRingState _ring(ModelPrefetchUiState ui) {
  final visionInPlay = ui.visionActive || ui.visionDetail.aggregatePercent > 0;
  final percent = visionInPlay
      ? ui.visionDetail.aggregatePercent
      : ui.voiceDetail.aggregatePercent;
  return ModelDownloadRingState(
    percent: percent,
    split: ConnectUiSplit(
      voiceShare: 1,
      voiceFill: percent / 100,
      visionFill: 0,
    ),
  );
}

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  bool allowVoicePhase = true,
  ModelPrefetchUiState? initial,
}) async {
  final container = ProviderContainer(
    overrides: [
      modelPrefetchUiProvider.overrideWith((ref) => ref.watch(_fakeUiProvider)),
      modelDownloadRingProvider.overrideWith(
        (ref) => _ring(ref.watch(_fakeUiProvider)),
      ),
    ],
  );
  addTearDown(container.dispose);
  if (initial != null) {
    container.read(_fakeUiProvider.notifier).set(initial);
  }
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Scaffold(
          body: ModelDownloadHeaderIndicator(allowVoicePhase: allowVoicePhase),
        ),
      ),
    ),
  );
  return container;
}

void main() {
  testWidgets('voice ring runs to 100, shows a check, then hides', (
    tester,
  ) async {
    final container = await _pump(tester);
    container.read(_fakeUiProvider.notifier).set(_ui(voice: 64));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('64'), findsOneWidget);

    container.read(_fakeUiProvider.notifier).set(_ui(voice: 100));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byIcon(Icons.check_rounded), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('voice ring hidden while connected; no check when it ends', (
    tester,
  ) async {
    final container = await _pump(tester, allowVoicePhase: false);
    container.read(_fakeUiProvider.notifier).set(_ui(voice: 64));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(CircularProgressIndicator), findsNothing);

    container.read(_fakeUiProvider.notifier).set(_ui(voice: 100));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byIcon(Icons.check_rounded), findsNothing);
  });

  testWidgets('vision ring holds through a short gap between models', (
    tester,
  ) async {
    final container = await _pump(tester, allowVoicePhase: false);
    container
        .read(_fakeUiProvider.notifier)
        .set(_ui(voice: 100, vision: 57, visionActive: true));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('57'), findsOneWidget);

    // Next model not started yet: still showing.
    container.read(_fakeUiProvider.notifier).set(_ui(voice: 100, vision: 57));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('57'), findsOneWidget);

    // Resumes before the grace runs out.
    container
        .read(_fakeUiProvider.notifier)
        .set(_ui(voice: 100, vision: 80, visionActive: true));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('80'), findsOneWidget);

    container.read(_fakeUiProvider.notifier).set(_ui(voice: 100, vision: 100));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byIcon(Icons.check_rounded), findsNothing);
  });

  testWidgets('vision that stalls for good hides after the grace, no check', (
    tester,
  ) async {
    final container = await _pump(tester, allowVoicePhase: false);
    container
        .read(_fakeUiProvider.notifier)
        .set(_ui(voice: 100, vision: 40, visionActive: true));
    await tester.pump(const Duration(milliseconds: 300));
    container.read(_fakeUiProvider.notifier).set(_ui(voice: 100, vision: 40));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('40'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('40'), findsNothing);
    expect(find.byIcon(Icons.check_rounded), findsNothing);
  });

  testWidgets('already done at launch: nothing shows, no check', (
    tester,
  ) async {
    await _pump(tester, initial: _ui(voice: 100));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byIcon(Icons.check_rounded), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
